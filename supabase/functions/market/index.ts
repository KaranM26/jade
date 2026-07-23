// ════════════════════════════════════════════════════════════
// FINLY — "market" Edge Function (finly Finance data layer)
// Serves the research surface in the Invest tab: 3-month price history and
// fundamentals (EPS, P/E, market cap, dividend yield, 52-week range, sector)
// per symbol, proxied from Alpha Vantage with the API key held SERVER-SIDE.
// Only PUBLIC ticker symbols are ever sent here — never any user financial data.
//
// Server-side cache (market_cache table, service-role only): the SAME symbol is
// fetched from AV at most once per TTL and shared across ALL users — the Nth Max
// user tracking VWCE costs zero AV calls. Built premium-ready (higher AV
// throughput) but caching keeps latency + cost low on any tier.
//
// Ops (POST body): { op:'history'|'fundamentals', symbols:[...] }
//   history      → { series:{ SYM:[{d,c}, ... ~90 daily closes] } }   (TTL 20h)
//   fundamentals → { fundamentals:{ SYM:{...} | null } }              (TTL 7d)
//     (null when AV has no OVERVIEW for the symbol — e.g. many ETFs/funds)
//
// Deploy:  supabase functions deploy market
// Needs:   migration_2026-07-22_market_cache.sql (run once)
// Secret:  ALPHAVANTAGE_API_KEY (already set)
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

const TTL = { history: 20 * 3600_000, fundamentals: 7 * 86400_000 }; // ms

// deno-lint-ignore no-explicit-any
type Db = any;

// pull the fresh cached rows for these symbols/kind; returns { SYM: data }
async function readCache(db: Db, kind: string, symbols: string[]): Promise<Record<string, unknown>> {
  const out: Record<string, unknown> = {};
  const { data } = await db.from("market_cache").select("symbol,data,updated_at").eq("kind", kind).in("symbol", symbols);
  const ttl = TTL[kind as keyof typeof TTL];
  for (const r of data ?? []) {
    if (Date.now() - new Date(r.updated_at).getTime() < ttl) out[r.symbol] = r.data;
  }
  return out;
}
async function writeCache(db: Db, kind: string, symbol: string, data: unknown) {
  try {
    await db.from("market_cache").upsert(
      { symbol, kind, data, updated_at: new Date().toISOString() },
      { onConflict: "symbol,kind" },
    );
  } catch (_e) { /* cache write is best-effort; never fail the request over it */ }
}

// ── Alpha Vantage fetchers (one symbol each) ──
async function fetchHistory(sym: string, key: string): Promise<{ d: string; c: number }[] | null> {
  try {
    const r = await fetch(`https://www.alphavantage.co/query?function=TIME_SERIES_DAILY&symbol=${encodeURIComponent(sym)}&outputsize=compact&apikey=${key}`);
    const j = await r.json() as { ["Time Series (Daily)"]?: Record<string, Record<string, string>> };
    const ts = j["Time Series (Daily)"];
    if (!ts) return null; // rate-limit note, invalid symbol, or empty
    const rows = Object.entries(ts)
      .map(([d, v]) => ({ d, c: parseFloat(v["4. close"] ?? "") }))
      .filter((x) => Number.isFinite(x.c) && x.c > 0)
      .sort((a, b) => a.d.localeCompare(b.d)); // ascending by date
    // keep ~last 90 calendar days so the client draws a clean 3-month line
    const cutoff = new Date(Date.now() - 95 * 86400_000).toISOString().slice(0, 10);
    const trimmed = rows.filter((x) => x.d >= cutoff);
    return trimmed.length ? trimmed : rows.slice(-65);
  } catch (_e) { return null; }
}

const num = (v: unknown): number | null => {
  const n = parseFloat(String(v ?? ""));
  return Number.isFinite(n) ? n : null;
};
// Returns: object = data; null = GENUINE no-OVERVIEW (real ETF/fund) → safe to cache;
// undefined = transient (rate limit / API note / network) → must NOT be cached, so a
// later request retries instead of the whole symbol being stuck as "no fundamentals".
async function fetchFundamentals(sym: string, key: string): Promise<Record<string, unknown> | null | undefined> {
  try {
    const r = await fetch(`https://www.alphavantage.co/query?function=OVERVIEW&symbol=${encodeURIComponent(sym)}&apikey=${key}`);
    if (!r.ok) return undefined; // transient HTTP error
    const o = await r.json() as Record<string, string>;
    // AV signals rate limit / problems via these keys (with no Symbol) — treat as transient
    if (!o || o.Information || o.Note || o["Error Message"]) return undefined;
    if (!o.Symbol) return null; // ETFs/funds have no OVERVIEW — a real, cacheable "no data"
    // curated subset the client renders — everything nullable, numbers coerced
    return {
      name: (o.Name || "").slice(0, 80),
      sector: (o.Sector || "").slice(0, 60),
      industry: (o.Industry || "").slice(0, 80),
      currency: (o.Currency || "").slice(0, 3),
      exchange: (o.Exchange || "").slice(0, 12),
      eps: num(o.EPS),
      pe: num(o.PERatio),
      peg: num(o.PEGRatio),
      pb: num(o.PriceToBookRatio),
      marketCap: num(o.MarketCapitalization),
      divYield: num(o.DividendYield),          // fraction, e.g. 0.0123
      profitMargin: num(o.ProfitMargin),        // fraction
      beta: num(o.Beta),
      wk52hi: num(o["52WeekHigh"]),
      wk52lo: num(o["52WeekLow"]),
      ma50: num(o["50DayMovingAverage"]),
      ma200: num(o["200DayMovingAverage"]),
      description: (o.Description || "").slice(0, 600),
    };
  } catch (_e) { return undefined; } // network/parse error → transient, don't cache
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    // verify the caller is a logged-in Finly user (no user data is read or stored)
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    // ── entitlement gate: finly Finance data is Max-only (tier check, no metering) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "market");
    if (!g.ok) return json(gateDenial(g, "market"));

    const key = Deno.env.get("ALPHAVANTAGE_API_KEY");
    if (!key) return json({ error: "Market data service not configured" }, 503);

    const body = await req.json().catch(() => ({}));
    const op = body.op === "fundamentals" ? "fundamentals" : "history";
    const symbols: string[] = Array.isArray(body.symbols)
      ? [...new Set(body.symbols.map((s: unknown) => String(s).trim().toUpperCase()).filter(Boolean))].slice(0, 25)
      : [];
    if (!symbols.length) return json(op === "history" ? { series: {} } : { fundamentals: {} });

    // 1) serve everything fresh from the shared cache first
    const cached = await readCache(db, op, symbols);
    const missing = symbols.filter((s) => !(s in cached));

    // 2) fetch only the cache-misses from AV, then persist them for the next caller
    if (missing.length) {
      const results = await Promise.all(missing.map(async (sym) => {
        const data = op === "history" ? await fetchHistory(sym, key) : await fetchFundamentals(sym, key);
        return { sym, data };
      }));
      for (const { sym, data } of results) {
        cached[sym] = data === undefined ? null : data; // client always gets a JSON value, never undefined
        // Cache genuine results only: a real ETF null (fundamentals) or a real series
        // (history). NEVER cache `undefined` (rate limit/error) or a null history — those
        // must retry next time, not stick around for the whole TTL.
        const cacheable = data !== undefined && (op === "fundamentals" ? true : data !== null);
        if (cacheable) await writeCache(db, op, sym, data);
      }
    }

    return json(op === "history" ? { series: cached } : { fundamentals: cached });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
