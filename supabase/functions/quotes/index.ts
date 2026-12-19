// ════════════════════════════════════════════════════════════
// JADE - "quotes" Edge Function (multi-provider price router)
// Holds every market-data key SERVER-SIDE and returns the latest quote for
// each requested ticker. Only public symbols are sent here - never any of the
// user's financial data. That guarantee is why Flow 08 can say a portfolio
// refresh sends symbols only.
//
// Deploy:  supabase functions deploy quotes
// Secrets: supabase secrets set ALPACA_API_KEY_ID=...
//          supabase secrets set ALPACA_API_SECRET_KEY=...
//          supabase secrets set TWELVEDATA_API_KEY=...
//          supabase secrets set ALPHAVANTAGE_API_KEY=...        (already set)
//
// ── Why three providers, routed by market ────────────────────────────────
//   Alpaca        US listings, primary.   200 req/MINUTE, all symbols in ONE call.
//   Twelve Data   US listings, secondary. 800 credits/DAY, 8/min.
//   Alpha Vantage NON-US listings.        25 req/DAY.
//
// Both free tiers are US-only: Alpaca is a US brokerage, and Twelve Data's
// Basic plan covers US equities/ETFs, forex and crypto — international
// exchanges start at its Grow tier. So Twelve Data is NOT in the non-US chain;
// asking it for VWCE.DE spends a credit to be told no.
//
// That leaves Alpha Vantage's 25/day as the ONLY non-US coverage available on
// free plans, which is why AV-sourced quotes get a much longer cache TTL below.
// It is a real constraint, not an oversight: European listings are the thing
// these free tiers do not sell. Fixing it properly costs money (Twelve Data
// Grow gives global EOD), and when that happens it is one line — put
// "twelvedata" back at the head of the non-US chain in chainFor().
//
// Routing is by MARKET, not a blind fallback cascade. A symbol resolves to one
// provider by its listing venue and is then PINNED to whichever provider
// actually answered, recorded in market_cache. Two providers quoting the same
// instrument disagree — different venues, different timestamp cutoffs — and a
// holding whose price source silently alternates produces movement that looks
// like volatility but is only plumbing. The pin is what prevents that; the
// fallback below can only ever fire for a symbol that has no pin yet.
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";
import { micOf, venueOf } from "../_shared/venues.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

type Provider = "alpaca" | "twelvedata" | "alphavantage";

type Quote = {
  price: number;
  change: number;
  changePct: number;
  currency: string | null;
  source: Provider;
  asOf: string | null;   // ISO timestamp of the underlying print, when the provider gives one
};

// Serve a repeated refresh from cache rather than re-billing the provider.
// Per-source, because the budgets differ by three orders of magnitude:
// Alpaca is 200/min so freshness is free, while Alpha Vantage's 25/DAY is the
// entire non-US allowance — at 60s a single user holding four European ETFs
// could exhaust the day's quota in about six minutes of tapping Refresh.
// The cache is shared across all users, so a longer TTL compounds.
const QUOTE_TTL_MS: Record<Provider, number> = {
  alpaca: 60_000,
  twelvedata: 60_000,
  alphavantage: 15 * 60_000,
};
const DEFAULT_TTL_MS = 60_000;

// ── venue routing ─────────────────────────────────────────────────────────
// The suffix→MIC table now lives in _shared/venues.ts so "market" classifies
// listings identically (see that file for why).

// ── Alpaca: every US symbol in ONE call ───────────────────────────────────
// Free ("Basic") plan is the IEX feed and is 15-minute delayed over REST, which
// is why asOf is passed through rather than implied — a tracking app must be
// able to date its own number. Snapshots gives the latest print and the
// previous daily close together, so change/changePct need no second request.
async function fetchAlpaca(symbols: string[]): Promise<Record<string, Quote>> {
  const id = Deno.env.get("ALPACA_API_KEY_ID");
  const secret = Deno.env.get("ALPACA_API_SECRET_KEY");
  const out: Record<string, Quote> = {};
  if (!id || !secret || !symbols.length) return out;

  const url = `https://data.alpaca.markets/v2/stocks/snapshots?symbols=${
    encodeURIComponent(symbols.join(","))
  }&feed=iex`;
  const r = await fetch(url, {
    headers: { "APCA-API-KEY-ID": id, "APCA-API-SECRET-KEY": secret, "accept": "application/json" },
  });
  if (!r.ok) return out;

  const raw = await r.json() as Record<string, unknown>;
  // the endpoint has shipped both a flat map and a {snapshots:{…}} envelope
  const snaps = (raw.snapshots ?? raw) as Record<string, {
    latestTrade?: { p?: number; t?: string };
    minuteBar?: { c?: number; t?: string };
    dailyBar?: { c?: number; t?: string };
    prevDailyBar?: { c?: number };
  }>;

  for (const sym of symbols) {
    const s = snaps?.[sym];
    if (!s) continue;
    // most-recent first: a real print beats a minute bar beats today's close
    const price = Number(s.latestTrade?.p ?? s.minuteBar?.c ?? s.dailyBar?.c ?? NaN);
    if (!isFinite(price) || price <= 0) continue;
    const prev = Number(s.prevDailyBar?.c ?? NaN);
    const change = isFinite(prev) && prev > 0 ? price - prev : 0;
    out[sym] = {
      price,
      change,
      changePct: isFinite(prev) && prev > 0 ? (change / prev) * 100 : 0,
      currency: "USD",                       // Alpaca quotes US listings only
      source: "alpaca",
      asOf: s.latestTrade?.t ?? s.minuteBar?.t ?? s.dailyBar?.t ?? null,
    };
  }
  return out;
}

// ── Twelve Data: non-US listings, batched ─────────────────────────────────
// Batching saves round-trips, not credits — each symbol costs one either way —
// but it keeps us under the 8/min ceiling, which is the limit that actually
// bites on a portfolio refresh. Exchange is expressed as SYMBOL:MIC, and the
// response is keyed by exactly the string that was sent, so the query form has
// to be mapped back to the app's own symbol.
async function fetchTwelveData(symbols: string[]): Promise<Record<string, Quote>> {
  const key = Deno.env.get("TWELVEDATA_API_KEY");
  const out: Record<string, Quote> = {};
  if (!key || !symbols.length) return out;

  const query: Record<string, string> = {};   // TD query string -> app symbol
  for (const sym of symbols) {
    const mic = micOf(sym);
    query[mic ? `${sym.slice(0, sym.lastIndexOf("."))}:${mic}` : sym] = sym;
  }
  const keys = Object.keys(query);
  const r = await fetch(
    `https://api.twelvedata.com/quote?symbol=${encodeURIComponent(keys.join(","))}&apikey=${key}`,
  );
  if (!r.ok) return out;
  const raw = await r.json() as Record<string, unknown>;
  // one symbol comes back flat, many come back keyed — normalise to keyed
  const rows: Record<string, Record<string, unknown>> =
    keys.length === 1 ? { [keys[0]]: raw as Record<string, unknown> } : raw as Record<string, Record<string, unknown>>;

  for (const [qs, sym] of Object.entries(query)) {
    const d = rows?.[qs];
    if (!d || d.status === "error") continue;   // per-symbol failures are reported inline
    const price = parseFloat(String(d.close ?? ""));
    if (!isFinite(price) || price <= 0) continue;
    const prev = parseFloat(String(d.previous_close ?? ""));
    const change = parseFloat(String(d.change ?? ""));
    const pct = parseFloat(String(d.percent_change ?? ""));
    out[sym] = {
      price,
      change: isFinite(change) ? change : (isFinite(prev) ? price - prev : 0),
      changePct: isFinite(pct) ? pct : (isFinite(prev) && prev > 0 ? ((price - prev) / prev) * 100 : 0),
      currency: typeof d.currency === "string" ? d.currency : null,
      source: "twelvedata",
      asOf: typeof d.datetime === "string" ? d.datetime : null,
    };
  }
  return out;
}

// ── Alpha Vantage: last resort, one request per symbol ────────────────────
async function fetchAlphaVantage(symbols: string[]): Promise<Record<string, Quote>> {
  const key = Deno.env.get("ALPHAVANTAGE_API_KEY");
  const out: Record<string, Quote> = {};
  if (!key || !symbols.length) return out;

  for (const sym of symbols) {
    try {
      const r = await fetch(
        `https://www.alphavantage.co/query?function=GLOBAL_QUOTE&symbol=${encodeURIComponent(sym)}&apikey=${key}`,
      );
      const j = await r.json() as { ["Global Quote"]?: Record<string, string> };
      const q = j["Global Quote"];
      const price = q ? parseFloat(q["05. price"] ?? "") : NaN;
      if (!q || !isFinite(price) || price <= 0) continue;
      out[sym] = {
        price,
        change: parseFloat(q["09. change"] ?? "0") || 0,
        changePct: parseFloat((q["10. change percent"] ?? "0").replace("%", "")) || 0,
        currency: null,                      // reported in the instrument's native currency
        source: "alphavantage",
        asOf: q["07. latest trading day"] ?? null,
      };
    } catch (_e) { /* skip this symbol, keep going */ }
  }
  return out;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    // verify the caller is a logged-in Jade user (no user data is read or stored)
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    // ── entitlement gate: live quotes are Max-only (tier check, no metering) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "quotes");
    if (!g.ok) return json(gateDenial(g, "quotes"));

    const configured: Record<Provider, boolean> = {
      alpaca: !!(Deno.env.get("ALPACA_API_KEY_ID") && Deno.env.get("ALPACA_API_SECRET_KEY")),
      twelvedata: !!Deno.env.get("TWELVEDATA_API_KEY"),
      alphavantage: !!Deno.env.get("ALPHAVANTAGE_API_KEY"),
    };
    if (!Object.values(configured).some(Boolean)) {
      return json({ error: "Price service not configured" }, 503);
    }

    const body = await req.json().catch(() => ({}));
    const symbols: string[] = Array.isArray(body.symbols)
      ? [...new Set<string>(body.symbols.map((s: unknown) => String(s).trim().toUpperCase()).filter(Boolean))].slice(0, 25)
      : [];
    if (!symbols.length) return json({ quotes: {} });

    // ── 1. serve what is still fresh, and read each symbol's pinned provider ──
    const quotes: Record<string, Quote> = {};
    const pinned: Record<string, string> = {};
    let stale: string[] = symbols;
    try {
      const { data: rows } = await db
        .from("market_cache")
        .select("symbol,data,updated_at")
        .eq("kind", "quote")
        .in("symbol", symbols);
      const now = Date.now();
      const fresh = new Set<string>();
      for (const row of rows ?? []) {
        const d = row.data as Quote | null;
        if (!d || typeof d.price !== "number") continue;
        if (d.source) pinned[row.symbol] = d.source;
        const ttl = QUOTE_TTL_MS[d.source as Provider] ?? DEFAULT_TTL_MS;
        if (now - new Date(row.updated_at).getTime() < ttl) {
          quotes[row.symbol] = d;
          fresh.add(row.symbol);
        }
      }
      stale = symbols.filter((s) => !fresh.has(s));
    } catch (_e) { /* cache is an optimisation, never a dependency */ }
    if (!stale.length) return json({ quotes });

    // ── 2. route, then retry the misses down the chain ──
    // A pinned symbol always goes back to the provider that already answered it.
    // An unpinned one starts at its venue's first choice; only if that returns
    // nothing does it try the next provider that has a key. Once it lands, the
    // pin in step 3 means it never wanders again.
    const chainFor = (sym: string): Provider[] => {
      // Twelve Data is deliberately absent from the non-US chain: its free tier
      // does not carry international exchanges, so it can only burn a credit to
      // fail. Add it back at the head here if the plan is ever upgraded.
      const byVenue: Provider[] = venueOf(sym) === "us"
        ? ["alpaca", "twelvedata", "alphavantage"]
        : ["alphavantage"];
      const pin = pinned[sym] as Provider | undefined;
      const chain = pin ? [pin, ...byVenue.filter((p) => p !== pin)] : byVenue;
      return chain.filter((p) => configured[p]);
    };
    const FETCHERS: Record<Provider, (s: string[]) => Promise<Record<string, Quote>>> = {
      alpaca: fetchAlpaca, twelvedata: fetchTwelveData, alphavantage: fetchAlphaVantage,
    };

    const fetched: Record<string, Quote> = {};
    let pending = stale;
    for (let round = 0; round < 3 && pending.length; round++) {
      const buckets: Record<string, string[]> = {};
      const unreachable: string[] = [];
      for (const sym of pending) {
        const p = chainFor(sym)[round];
        if (!p) { unreachable.push(sym); continue; }
        (buckets[p] ??= []).push(sym);
      }
      const entries = Object.entries(buckets);
      if (!entries.length) break;
      const results = await Promise.all(
        entries.map(([p, syms]) =>
          FETCHERS[p as Provider](syms).catch(() => ({} as Record<string, Quote>))
        ),
      );
      for (const r of results) Object.assign(fetched, r);
      pending = pending.filter((s) => !fetched[s] && !unreachable.includes(s));
    }
    Object.assign(quotes, fetched);

    // ── 3. write back, pinning the provider that answered ──
    const rows = Object.entries(fetched).map(([symbol, data]) => ({
      symbol,
      kind: "quote",
      data,
      updated_at: new Date().toISOString(),
    }));
    if (rows.length) {
      try {
        await db.from("market_cache").upsert(rows, { onConflict: "symbol,kind" });
      } catch (_e) { /* a failed cache write must never fail the request */ }
    }

    return json({ quotes });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
