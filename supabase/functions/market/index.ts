// ════════════════════════════════════════════════════════════
// JADE — "market" Edge Function (Jade Finance data layer)
// Serves the research surface in the Invest tab: 3-month price history,
// fundamentals (EPS, P/E, market cap, dividend yield, 52-week range, sector),
// and recent headlines per symbol, with every API key held SERVER-SIDE.
// Only PUBLIC ticker symbols are ever sent here — never any user financial data —
// plus, for op 'search', the name the user is typing (forwarded, never stored).
//
// THREE providers, routed by what each is cheap at (same policy as `quotes`):
//   history      → Alpaca → Twelve Data → Alpha Vantage   (US); AV only (non-US)
//   news         → Alpaca                                  (never AV)
//   fundamentals → Alpha Vantage                           (see below)
//
// The rule everywhere: Alpha Vantage is 25 requests per DAY and is the ONLY
// provider on these free tiers covering non-US listings, so its quota is the
// app's scarcest resource — it is what keeps European holdings priced at all.
// Nothing spends it that another provider can serve.
//
// Fundamentals is the one thing still AV-first, because there is no alternative
// on these plans: Alpaca is a brokerage data API with no fundamentals endpoint at
// all, and Twelve Data's /statistics and /profile are above its free Basic tier.
// It is at least the cheapest of the three to leave there — cached 7 DAYS and
// shared across all users, so a symbol costs one call a week rather than one per
// portfolio render, which is what history was doing before it was routed.
//
// Server-side cache (market_cache table, service-role only): the SAME symbol is
// fetched from AV at most once per TTL and shared across ALL users — the Nth Max
// user tracking VWCE costs zero AV calls. Built premium-ready (higher AV
// throughput) but caching keeps latency + cost low on any tier.
//
// Ops (POST body): { op:'history'|'fundamentals'|'news', symbols:[...] }
//   history      → { series:{ SYM:[{d,c}, ... ~90 daily closes] } }   (TTL 20h)
//   fundamentals → { fundamentals:{ SYM:{ type, ... } } }             (TTL 7d)
//   news         → { news:{ SYM:[{title,date,source,sentiment}] } }   (TTL 6h)
//   search       { op:'search', q:'apple' } → { results:[{symbol,name,exchange,type,currency}] }
//                Twelve Data, never cached here — see search.ts for why and what it filters
//
// 'news' exists so "Jade's read" can say WHY a stock moved instead of only that
// it moved. Without headlines the model has nothing to reason from and will
// either hedge uselessly or invent a cause — inventing a cause for a real
// holding is the worst failure this feature can have. Headlines are public
// market data about a public ticker; no user data is involved.
//
// ── Why fundamentals are TAGGED, not just present-or-null ────────────────
// AV's OVERVIEW endpoint covers US listings only. It answers an empty object for
// a real European stock (SAP.DE) exactly as it does for a real ETF, so reading
// "no OVERVIEW" as "this is a fund" filed every non-US equity in the ETF bucket
// and hid its stats behind "fundamentals aren't published for funds and ETFs".
// Silence from one endpoint is evidence about that endpoint's coverage, not
// about the instrument. So every symbol now resolves to an explicit type:
//   equity      full OVERVIEW stats (the object also carries eps/pe/sector/…)
//   etf | fund  POSITIVELY identified as a fund by SYMBOL_SEARCH
//   unsupported a real instrument AV publishes no per-share fundamentals for
//               (typically a non-US listing) — NOT a fund
//   unknown     AV has never heard of this ticker
// A symbol is OMITTED from the response entirely when the lookup failed
// transiently (rate limit / network), so the client retries instead of caching a
// wrong answer. Nothing is ever called an ETF without positive evidence.
//
// Deploy:  supabase functions deploy market
// Needs:   migration_2026-07-22_market_cache.sql (run once)
// Secrets: ALPHAVANTAGE_API_KEY, ALPACA_API_KEY_ID, ALPACA_API_SECRET_KEY,
//          TWELVEDATA_API_KEY — all already set, and all shared with `quotes`.
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";
import { micOf, venueOf } from "../_shared/venues.ts";
import { searchSymbols } from "./search.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

const TTL = { history: 20 * 3600_000, fundamentals: 7 * 86400_000, news: 6 * 3600_000 }; // ms

// deno-lint-ignore no-explicit-any
type Db = any;

// pull the fresh cached rows for these symbols/kind; returns { SYM: data }
async function readCache(db: Db, kind: string, symbols: string[], expired?: Record<string, unknown>): Promise<Record<string, unknown>> {
  const out: Record<string, unknown> = {};
  const { data } = await db.from("market_cache").select("symbol,data,updated_at").eq("kind", kind).in("symbol", symbols);
  const ttl = TTL[kind as keyof typeof TTL];
  for (const r of data ?? []) {
    // A cached JSON null is a row written by the pre-typing version of this
    // function, when "no OVERVIEW" was stored as null and read as "fund/ETF".
    // Treat it as a miss so those wrong answers re-resolve instead of sitting
    // out their 7-day TTL.
    if (r.data == null) continue;
    if (Date.now() - new Date(r.updated_at).getTime() < ttl) out[r.symbol] = r.data;
    else if (expired) expired[r.symbol] = { ...r.data, stale_as_of: r.updated_at };   // the apps say how old it is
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

// ══ 3-month daily history — routed Alpaca → Twelve Data → Alpha Vantage ══════
// This was AV-first, and it was the single worst use of the AV budget in the app:
// ensureMarketHistory() asks for up to 25 symbols at once and AV bills ONE CALL
// PER SYMBOL against a 25-per-DAY quota, so one portfolio render could spend the
// entire day's allowance — the same allowance that is the app's only way to price
// non-US holdings. Alpaca answers all 25 in a single call at 200/min.
//
// Same venue routing as `quotes`, and Twelve Data is again absent from the non-US
// chain: its free tier has no international exchanges, so asking only burns a
// credit to be told no. Non-US history therefore stays on AV — that is a real
// free-tier gap, not an oversight, and it is the reason to keep AV's quota clear.
//
// NO provider pinning here, deliberately, unlike `quotes`. Pinning exists there
// because two providers quoting one instrument disagree, and a price that
// alternates between sources looks like volatility that is not real. A history
// series is refetched WHOLE every 20h, so a provider change replaces the entire
// line at once rather than splicing two sources into one line — the artifact
// pinning prevents cannot arise.
type HistRow = { d: string; c: number };
const HIST_DAYS = 95; // ~3 months of calendar days; the client draws what it gets

// Trim to the 3-month window, ascending by date. Shared by all three providers so
// they cannot disagree about the shape they hand back.
function shapeHistory(rows: HistRow[]): HistRow[] | null {
  const clean = rows
    .filter((x) => x.d && Number.isFinite(x.c) && x.c > 0)
    .sort((a, b) => a.d.localeCompare(b.d));
  if (!clean.length) return null;
  const cutoff = new Date(Date.now() - HIST_DAYS * 86400_000).toISOString().slice(0, 10);
  const trimmed = clean.filter((x) => x.d >= cutoff);
  return trimmed.length ? trimmed : clean.slice(-65);
}

// ── Alpaca: every US symbol's daily bars in ONE call ──
// adjustment=all matters: without it a split shows up as a cliff in the middle of
// the chart and the 3-month change is simply wrong.
async function fetchHistoryAlpaca(symbols: string[]): Promise<Record<string, HistRow[]> | undefined> {
  const id = Deno.env.get("ALPACA_API_KEY_ID");
  const secret = Deno.env.get("ALPACA_API_SECRET_KEY");
  if (!id || !secret || !symbols.length) return undefined;
  try {
    const start = new Date(Date.now() - HIST_DAYS * 86400_000).toISOString().slice(0, 10);
    const url = `https://data.alpaca.markets/v2/stocks/bars?symbols=${
      encodeURIComponent(symbols.join(","))
    }&timeframe=1Day&start=${start}&adjustment=all&feed=iex&limit=10000`;
    const r = await fetch(url, {
      headers: { "APCA-API-KEY-ID": id, "APCA-API-SECRET-KEY": secret, "accept": "application/json" },
    });
    if (!r.ok) return undefined;
    const j = await r.json() as { bars?: Record<string, { t?: string; c?: number }[]> };
    if (!j?.bars || typeof j.bars !== "object") return undefined;
    const out: Record<string, HistRow[]> = {};
    for (const sym of symbols) {
      const bars = j.bars[sym];
      if (!Array.isArray(bars) || !bars.length) continue; // a miss, not a failure
      const shaped = shapeHistory(bars.map((b) => ({ d: String(b.t ?? "").slice(0, 10), c: Number(b.c) })));
      if (shaped) out[sym] = shaped;
    }
    return out;
  } catch (_e) { return undefined; }
}

// ── Twelve Data: batched, keyed by exactly the string that was sent ──
async function fetchHistoryTwelve(symbols: string[]): Promise<Record<string, HistRow[]> | undefined> {
  const key = Deno.env.get("TWELVEDATA_API_KEY");
  if (!key || !symbols.length) return undefined;
  try {
    const query: Record<string, string> = {}; // TD query string -> app symbol
    for (const sym of symbols) {
      const mic = micOf(sym);
      query[mic ? `${sym.slice(0, sym.lastIndexOf("."))}:${mic}` : sym] = sym;
    }
    const keys = Object.keys(query);
    const r = await fetch(
      `https://api.twelvedata.com/time_series?symbol=${encodeURIComponent(keys.join(","))}` +
      `&interval=1day&outputsize=90&order=ASC&apikey=${key}`,
    );
    if (!r.ok) return undefined;
    const raw = await r.json() as Record<string, unknown>;
    // one symbol comes back flat, many come back keyed — normalise to keyed
    const rows: Record<string, Record<string, unknown>> = keys.length === 1
      ? { [keys[0]]: raw as Record<string, unknown> }
      : raw as Record<string, Record<string, unknown>>;
    const out: Record<string, HistRow[]> = {};
    for (const [qs, sym] of Object.entries(query)) {
      const d = rows?.[qs];
      if (!d || d.status === "error") continue; // per-symbol failures report inline
      const vals = Array.isArray(d.values) ? d.values as Record<string, string>[] : null;
      if (!vals?.length) continue;
      const shaped = shapeHistory(vals.map((v) => ({ d: String(v.datetime ?? "").slice(0, 10), c: parseFloat(v.close ?? "") })));
      if (shaped) out[sym] = shaped;
    }
    return out;
  } catch (_e) { return undefined; }
}

// ── Alpha Vantage: last resort, one request per symbol ──
async function fetchHistoryAV(sym: string, key: string): Promise<HistRow[] | null> {
  try {
    const r = await fetch(`https://www.alphavantage.co/query?function=TIME_SERIES_DAILY&symbol=${encodeURIComponent(sym)}&outputsize=compact&apikey=${key}`);
    const j = await r.json() as { ["Time Series (Daily)"]?: Record<string, Record<string, string>> };
    const ts = j["Time Series (Daily)"];
    if (!ts) return null; // rate-limit note, invalid symbol, or empty
    return shapeHistory(Object.entries(ts).map(([d, v]) => ({ d, c: parseFloat(v["4. close"] ?? "") })));
  } catch (_e) { return null; }
}

// Router: bucket by venue, walk the chain, stop as soon as a symbol lands.
// Returns a map; symbols absent from it are unresolved and must NOT be cached.
async function fetchHistoryRouted(symbols: string[], key: string | undefined): Promise<Record<string, HistRow[]>> {
  const out: Record<string, HistRow[]> = {};
  const us = symbols.filter((s) => venueOf(s) === "us");
  const intl = symbols.filter((s) => venueOf(s) !== "us");

  for (const fetcher of [fetchHistoryAlpaca, fetchHistoryTwelve]) {
    const pending = us.filter((s) => !(s in out));
    if (!pending.length) break;
    const got = await fetcher(pending);
    if (got) Object.assign(out, got);
  }
  // AV mops up: every non-US symbol, plus any US one the other two could not answer
  if (key) {
    for (const sym of [...intl, ...us.filter((s) => !(s in out))]) {
      const rows = await fetchHistoryAV(sym, key);
      if (rows) out[sym] = rows;
    }
  }
  return out;
}

// ── news: the evidence behind "what happened?" ────────────────────────────
// ALPACA, not Alpha Vantage, and the quota table in `quotes` is the whole
// argument. AV is 25 requests per DAY and is the ONLY provider on these free
// tiers that covers non-US listings, so those 25 are the scarcest thing the app
// owns — they are what keeps European holdings priced at all. Spending them on
// headlines would starve the one job nothing else can do.
// Alpaca is 200/MINUTE, already keyed (same secrets as quotes), and takes every
// symbol in ONE call, so news is effectively free here.
//
// It is also the better SOURCE for this job: Alpaca tags each story with the
// tickers it is actually about, so relevance is an exact set-membership test
// rather than AV's fuzzy relevance_score. A headline about a different company
// is exactly what turns into a confident wrong explanation downstream, and this
// removes the guesswork from that filter.
//
// The gap, accepted deliberately: Alpaca's feed is Benzinga and US-focused, so a
// non-US listing typically returns nothing. That is the honest no-headlines path
// the prompt already handles ("nothing in the recent headlines explains this"),
// and it is strictly better than burning non-US PRICE coverage to fill it. Same
// upgrade path as the quotes router: a paid tier is where global news lives.
//
// Batched: one call answers every requested symbol, so this returns a MAP.
// undefined = transient failure (caller must not cache); an empty array for a
// symbol is a real answer and IS cached, so a quiet ticker costs nothing again.
type NewsItem = { title: string; date: string; source: string; sentiment: string };
async function fetchNewsBatch(symbols: string[]): Promise<Record<string, NewsItem[]> | undefined> {
  const id = Deno.env.get("ALPACA_API_KEY_ID");
  const secret = Deno.env.get("ALPACA_API_SECRET_KEY");
  if (!id || !secret || !symbols.length) return undefined;
  try {
    // ~45 days back matches the trend window the client computes, so every
    // headline the model sees can plausibly relate to a move it was shown.
    const start = new Date(Date.now() - 45 * 86400_000).toISOString();
    const url = `https://data.alpaca.markets/v1beta1/news?symbols=${
      encodeURIComponent(symbols.join(","))
    }&start=${encodeURIComponent(start)}&limit=50&sort=desc&exclude_contentless=true`;
    const r = await fetch(url, {
      headers: { "APCA-API-KEY-ID": id, "APCA-API-SECRET-KEY": secret, "accept": "application/json" },
    });
    if (!r.ok) return undefined;
    const j = await r.json() as { news?: Record<string, unknown>[] };
    if (!Array.isArray(j?.news)) return undefined;

    // every requested symbol gets an entry, so "asked and got nothing" is
    // recorded as [] rather than looking like a failed lookup
    const out: Record<string, NewsItem[]> = {};
    for (const s of symbols) out[s] = [];
    for (const it of j.news) {
      const title = String(it.headline ?? "").slice(0, 160);
      const created = String(it.created_at ?? "");           // RFC3339
      const date = created.slice(0, 10);
      if (!title || !/^\d{4}-\d{2}-\d{2}$/.test(date)) continue;
      const tagged = Array.isArray(it.symbols) ? (it.symbols as unknown[]).map((x) => String(x).toUpperCase()) : [];
      const row: NewsItem = {
        title,
        date,
        source: String(it.source ?? "").slice(0, 40),
        // Alpaca publishes no sentiment label; the field stays for shape
        // compatibility with the client and the demo shim.
        sentiment: "",
      };
      for (const s of symbols) if (tagged.includes(s) && out[s].length < 12) out[s].push(row);
    }
    for (const s of symbols) out[s].sort((a, b) => b.date.localeCompare(a.date));
    return out;
  } catch (_e) { return undefined; }
}

const num = (v: unknown): number | null => {
  const n = parseFloat(String(v ?? ""));
  return Number.isFinite(n) ? n : null;
};
const base = (s: string) => { const d = s.lastIndexOf("."); return d < 0 ? s : s.slice(0, d); };

// ── SYMBOL_SEARCH: the only endpoint that will actually tell us WHAT a ticker is ──
// Used solely when OVERVIEW gave us nothing, to separate "genuine fund" from
// "equity AV has no fundamentals for". Returns undefined on any transient failure
// so the caller can decline to cache. Never guesses "etf".
type Kind = { type: "etf" | "fund" | "unsupported" | "unknown"; name?: string; currency?: string; region?: string };
async function classifyInstrument(sym: string, key: string): Promise<Kind | undefined> {
  try {
    const r = await fetch(`https://www.alphavantage.co/query?function=SYMBOL_SEARCH&keywords=${encodeURIComponent(sym)}&apikey=${key}`);
    if (!r.ok) return undefined;
    const j = await r.json() as { bestMatches?: Record<string, string>[]; Information?: string; Note?: string; ["Error Message"]?: string };
    if (!j || j.Information || j.Note || j["Error Message"]) return undefined;
    const matches = Array.isArray(j.bestMatches) ? j.bestMatches : [];
    // AV answers a ".DE" query with its own ".DEX" spelling, so an exact hit is not
    // guaranteed — fall back to the same base ticker (SAP.DE ≈ SAP: same issuer,
    // and instrument type does not differ between listings of one instrument).
    const up = sym.toUpperCase();
    const hit = matches.find((m) => String(m["1. symbol"] || "").toUpperCase() === up)
      ?? matches.find((m) => base(String(m["1. symbol"] || "").toUpperCase()) === base(up) && parseFloat(m["9. matchScore"] || "0") >= 0.5);
    if (!hit) return { type: venueOf(sym) === "intl" ? "unsupported" : "unknown" };
    const raw = String(hit["3. type"] || "").toLowerCase();
    const type: Kind["type"] = raw === "etf" ? "etf" : raw.includes("fund") ? "fund" : "unsupported";
    return {
      type,
      name: String(hit["2. name"] || "").slice(0, 80),
      currency: String(hit["8. currency"] || "").slice(0, 3),
      region: String(hit["4. region"] || "").slice(0, 40),
    };
  } catch (_e) { return undefined; }
}

// ── cross-listing rescue ──────────────────────────────────────────────────
// Sector, P/E, margins and the like describe a COMPANY, not a venue, so the
// Frankfurt line of SAP can borrow them from the New York line. That is the
// difference between "we relabelled your stock correctly" and "you can see its
// numbers again", which is the point of the exercise.
//
// The hazard is ticker collision: MC.PA is LVMH, but a bare MC is Moelis & Co in
// the US, and showing Moelis's margins under LVMH is a worse failure than showing
// nothing. So the borrowed record is accepted ONLY if the two listings agree on
// the company name. Anything ambiguous is refused.
const LEGAL_SUFFIX = /\b(the|inc|incorporated|corp|corporation|co|company|ltd|limited|plc|ag|se|nv|n\.v|sa|s\.a|spa|ab|as|oyj|holding|holdings|group|adr|sponsored|class|a|b)\b/g;
const normName = (s: string) =>
  s.toLowerCase().replace(/[^a-z0-9 ]+/g, " ").replace(LEGAL_SUFFIX, " ").replace(/\s+/g, " ").trim();
function sameCompany(a: string, b: string): boolean {
  const x = normName(a), y = normName(b);
  if (!x || !y) return false;
  if (x === y || x.startsWith(y) || y.startsWith(x)) return true;
  return x.split(" ")[0] === y.split(" ")[0] && x.split(" ")[0].length >= 3;
}
// Figures that describe the LISTING rather than the company are dropped: a 52-week
// range or moving average from the US line is in USD and would sit directly under a
// EUR price in the detail sheet, which reads as a wrong number.
const LISTING_SPECIFIC = ["wk52hi", "wk52lo", "ma50", "ma200"];

// Returns: a typed record (see the header) → safe to cache;
// undefined = transient (rate limit / API note / network) → must NOT be cached, so a
// later request retries instead of the whole symbol being stuck as "no fundamentals".
async function fetchFundamentals(sym: string, key: string): Promise<Record<string, unknown> | undefined> {
  // AV's OVERVIEW is US-only. Asking it about SAP.DE spends one of 25 daily calls
  // to be told nothing, so skip straight to identifying the instrument.
  if (venueOf(sym) === "intl") {
    const kind = await classifyInstrument(sym, key);
    if (kind === undefined) return undefined;              // transient — retry later
    if (kind.type !== "unsupported" || !kind.name) return kind; // a real fund, or unnamed: nothing to borrow
    const twin = await fetchOverview(base(sym), key);
    if (!twin || !twin.Symbol || !sameCompany(kind.name, twin.Name || "")) return kind; // refuse on doubt
    const merged = shapeOverview(twin);
    for (const k of LISTING_SPECIFIC) delete merged[k];
    return { ...merged, name: kind.name, type: "equity", viaSymbol: base(sym).toUpperCase(), listedCurrency: kind.currency || "" };
  }
  const o = await fetchOverview(sym, key);
  if (o === undefined) return undefined;                  // transient — do not cache
  // Empty OVERVIEW proves only that OVERVIEW has nothing. Go ask what this is.
  if (!o || !o.Symbol) return await classifyInstrument(sym, key);
  return shapeOverview(o);
}

// raw OVERVIEW call. undefined = transient; null = AV answered but knows nothing.
async function fetchOverview(sym: string, key: string): Promise<Record<string, string> | null | undefined> {
  try {
    const r = await fetch(`https://www.alphavantage.co/query?function=OVERVIEW&symbol=${encodeURIComponent(sym)}&apikey=${key}`);
    if (!r.ok) return undefined; // transient HTTP error
    const o = await r.json() as Record<string, string>;
    // AV signals rate limit / problems via these keys (with no Symbol) — treat as transient
    if (!o || o.Information || o.Note || o["Error Message"]) {
      // a category only: Alpha Vantage's limit message can quote the API key
      const why = String(o?.Information ?? o?.Note ?? o?.["Error Message"] ?? "");
      console.warn("alphavantage overview refused:", /per day|daily/i.test(why) ? "daily_limit" : /per (second|minute)|sparingly|frequency|rate limit/i.test(why) ? "rate_limit" : /premium/i.test(why) ? "premium" : /invalid/i.test(why) ? "invalid" : "other");   // limits first: their messages also mention premium plans
      return undefined;
    }
    return o.Symbol ? o : null;
  } catch (_e) { return undefined; } // network/parse error → transient, don't cache
}

// curated subset the client renders — everything nullable, numbers coerced
function shapeOverview(o: Record<string, string>): Record<string, unknown> {
  return {
    type: "equity",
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

    // ── entitlement gate: Jade Finance data is Max-only (tier check, no metering) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "market");
    if (!g.ok) return json(gateDenial(g, "market"));

    // history/fundamentals are Alpha Vantage; news is Alpaca (see fetchNewsBatch).
    // Only require the AV key for the ops that actually spend it, so news keeps
    // working if AV is unset or exhausted.
    const key = Deno.env.get("ALPHAVANTAGE_API_KEY");

    const body = await req.json().catch(() => ({}));
    if (body.op === "search") {
      const results = await searchSymbols(String(body.q ?? ""), Deno.env.get("TWELVEDATA_API_KEY") || undefined);
      return results ? json({ results }) : json({ error: "Search unavailable" }, 502);
    }
    const op = body.op === "fundamentals" ? "fundamentals" : body.op === "news" ? "news" : "history";
    const symbols: string[] = Array.isArray(body.symbols)
      ? [...new Set<string>(body.symbols.map((s: unknown) => String(s).trim().toUpperCase()).filter(Boolean))].slice(0, 25)
      : [];
    const wrap = (v: Record<string, unknown>) => op === "history" ? { series: v } : op === "news" ? { news: v } : { fundamentals: v };
    if (!symbols.length) return json(wrap({}));
    // Only FUNDAMENTALS hard-requires Alpha Vantage now. History routes through
    // Alpaca/Twelve Data for US symbols and news never touches AV, so an unset or
    // exhausted AV key degrades coverage instead of failing the whole surface.
    if (op === "fundamentals" && !key) return json({ error: "Market data service not configured" }, 503);

    // 1) serve everything fresh from the shared cache first
    const expired: Record<string, unknown> = {};
    const cached = await readCache(db, op, symbols, op === "fundamentals" ? expired : undefined);
    const missing = symbols.filter((s) => !(s in cached));

    // 2) fetch only the cache-misses, then persist them for the next caller
    if (missing.length) {
      // News is ONE batched Alpaca call for every missing symbol, not one call
      // each — which is the whole reason it can be done at all on a free tier.
      const results = op === "news"
        ? await (async () => {
          const batch = await fetchNewsBatch(missing);
          // undefined = the whole call failed; omit every symbol so they retry
          return missing.map((sym) => ({ sym, data: batch ? batch[sym] : undefined }));
        })()
        : op === "history"
        ? await (async () => {
          // routed + batched across providers; a symbol missing from the map is
          // unresolved, which the loop below turns into "omit, so it retries"
          const batch = await fetchHistoryRouted(missing, key);
          return missing.map((sym) => ({ sym, data: batch[sym] }));
        })()
        : await Promise.all(missing.map(async (sym) => {
          const data = await fetchFundamentals(sym, key!);
          return { sym, data };
        }));
      for (const { sym, data } of results) {
        // A transient failure must not reach the client as a value. Sending null
        // here was the second half of the ETF bug: the client stored that null and
        // rendered a rate-limited stock as a fund for the rest of the session.
        // Omitting the symbol is what tells it to try again.
        if (data === undefined || data === null) {
          // Company figures barely move, and Alpha Vantage's free tier often says no: an
          // expired record beats a blank sheet. Not re-cached, so the next ask tries again.
          // Fundamentals only: an old chart or old headlines would be wrong, not just dated.
          if (expired[sym] !== undefined) cached[sym] = expired[sym];
          continue;
        }
        cached[sym] = data;
        await writeCache(db, op, sym, data);
      }
    }

    return json(wrap(cached));
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
