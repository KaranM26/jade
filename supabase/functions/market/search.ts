// ── op 'search': "apple" → AAPL, "vwce" → VWCE.DE ─────────────────────────────
// Twelve Data's /symbol_search is free (no credits) and covers US and European
// venues, but its order is noise: "microsoft" lists thirty leveraged ETPs and
// warrants before MSFT. So the raw list is filtered to what the app can actually
// price, re-spelt in the app's own suffix convention, and ranked here.
//
// PRIVACY (signed off by Karan, 2026-10-23): the typed query is the one thing this
// op receives that is not a ticker. It is forwarded to Twelve Data and NEVER
// stored: no market_cache row, no log line. The phone caches results for its
// session instead.
import { EXCHANGE_MIC } from "../_shared/venues.ts";

export type Hit = { symbol: string; name: string; exchange: string; type: string; currency: string };
type Raw = { symbol?: string; instrument_name?: string; exchange?: string; mic_code?: string; instrument_type?: string; currency?: string };

// US venues quote as a bare ticker; OTC is left out — no provider here prices it.
const US = new Set(["XNGS", "XNAS", "XNCM", "XNMS", "XNYS", "ARCX", "BATS", "XASE"]);
// MIC → the app's suffix. The first suffix in EXCHANGE_MIC wins (XLON → .L, not .IL).
const SUFFIX: Record<string, string> = {};
for (const [s, m] of Object.entries(EXCHANGE_MIC)) if (!(m in SUFFIX)) SUFFIX[m] = s;
// where a European saver most likely buys, best first; anything else after these
const PREFER = ["XETR", "XLON", "XAMS", "XPAR", "XMIL", "XSWX", "XWBO", "XMAD", "XBRU", "XSTO", "XCSE", "XHEL", "XOSL"];
const TYPES = new Set(["Common Stock", "ETF", "REIT", "American Depositary Receipt"]);
// leveraged/short trackers, notes and warrants: not what someone typing a company name means
const NOISE = /\b-?\d+x\b|leverage|\bETN\b|\bETP\b|\bETC\b|warrant|turbo|knock|yield shares|\bCW\d|\bultra|\bshort\s(?!-?term|duration|maturity)|high income|option income|yield premium|weeklypay|adrhedged/i;
// Germany's regional floors and Milan's digit-prefixed cross-listings repeat a home listing
// at worse liquidity: kept, but only after every main venue
const MINOR = new Set(["XFRA", "XBER", "XDUS", "XHAM", "XHAN", "XMUN", "XSTU"]);
// a saver in Europe rarely means the Seoul or São Paulo listing; after Europe and North America
const FAR = new Set(["XKRX", "XSHG", "XSHE", "BVMF", "XMEX", "XBUE", "XASX", "XNZE", "XNSE", "XBOM", "XTAI", "XSES", "XHKG", "XTKS"]);
const fold = (s: string) => s.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase();

export function appSymbol(r: Raw): string | null {
  const sym = String(r.symbol || "").trim().toUpperCase(), mic = String(r.mic_code || "");
  if (!/^[A-Z0-9][A-Z0-9.\-]{0,7}$/.test(sym)) return null;
  if (US.has(mic)) return sym;
  const s = SUFFIX[mic];
  if (!s) return null;
  // LSE's international order book ("0QYP" = Microsoft) — the home listing is the one to track
  if (mic === "XLON" && /^0[A-Z0-9]{3}$/.test(sym)) return null;
  return `${sym}.${s}`.slice(0, 12);
}

/** The query as Twelve Data wants it: trimmed, capped, and an app suffix dropped ("VWCE.DE" → "VWCE"). */
export function cleanQuery(q: unknown): string {
  let s = String(q ?? "").replace(/\s+/g, " ").trim().slice(0, 40);
  const d = s.lastIndexOf(".");
  if (d > 0 && !s.includes(" ") && s.slice(d + 1).toUpperCase() in EXCHANGE_MIC) s = s.slice(0, d);
  return s;
}

/** Filter, re-spell, rank; at most two listings of one instrument and `limit` in all. */
export function rankSearch(raw: Raw[], query: string, limit = 8): Hit[] {
  const q = query.trim().toUpperCase(), ql = fold(query.trim());
  const seen = new Set<string>(), perName: Record<string, number> = {};
  const scored: { h: Hit; score: number }[] = [];
  for (const r of raw) {
    // some feeds pad the name and append a stray share-class letter: "Microsoft Corp.      R"
    const type = String(r.instrument_type || ""), name = String(r.instrument_name || "").replace(/\s{2,}.*$/, "").trim();
    if (!TYPES.has(type) || !name || NOISE.test(name)) continue;
    // a "name" that is only the ticker again ("BRK", "ASML34Q") says nothing about what it is
    if (name.toUpperCase() === String(r.symbol || "").toUpperCase()) continue;
    const symbol = appSymbol(r);
    if (!symbol || seen.has(symbol)) continue;
    seen.add(symbol);
    const mic = String(r.mic_code || ""), bare = String(r.symbol || "").toUpperCase();
    const minor = MINOR.has(mic) || (mic === "XMIL" && /^\d/.test(bare));
    const venue = US.has(mic) ? 0 : minor ? 60 : FAR.has(mic) ? 45 : PREFER.includes(mic) ? 1 + PREFER.indexOf(mic) : 20;
    const lname = fold(name);
    const score = (bare === q ? 0 : bare.startsWith(q) ? 100 : 300)
      + (lname.startsWith(ql) ? 0 : lname.includes(ql) ? 40 : 80)
      + (type === "American Depositary Receipt" ? 30 : 0)
      + venue;
    scored.push({ h: { symbol, name: name.slice(0, 80), exchange: String(r.exchange || "").slice(0, 12), type, currency: String(r.currency || "").slice(0, 3) }, score });
  }
  scored.sort((a, b) => a.score - b.score);
  const out: Hit[] = [];
  for (const { h } of scored) {
    const k = h.name.toLowerCase();
    if ((perName[k] = (perName[k] || 0) + 1) > 2) continue;
    out.push(h);
    if (out.length >= limit) break;
  }
  return out;
}

/** undefined on a transient failure, so the client can say "try again" rather than "no matches". */
export async function searchSymbols(query: string, key?: string): Promise<Hit[] | undefined> {
  const q = cleanQuery(query);
  if (!q) return [];
  try {
    const r = await fetch(`https://api.twelvedata.com/symbol_search?symbol=${encodeURIComponent(q)}&outputsize=120${key ? `&apikey=${key}` : ""}`);
    if (!r.ok) return undefined;
    const j = await r.json() as { data?: Raw[]; status?: string };
    if (j.status !== "ok" || !Array.isArray(j.data)) return undefined;
    return rankSearch(j.data, q);
  } catch (_e) { return undefined; }
}
