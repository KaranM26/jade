// ════════════════════════════════════════════════════════════
// JADE — "discover" Edge Function (watchlist-driven educational discovery)
// Given the PUBLIC tickers already on the user's watchlist, Claude suggests a
// short list of RELATED instruments to research — same theme, sector, or a
// broader/cheaper way to get similar exposure — each with balanced pros AND
// cons. This is discovery, NOT advice: every item is framed as information the
// user acts on at their own risk (see PLAN_investment_ai decision #2).
//
// Standalone + on-demand (a "Discover" button), NOT part of Portfolio Pulse:
// a watchlist-only user with no holdings can never reach a Pulse-derived list.
//
// PRIVACY: only the public watchlist tickers + their public names leave the
// device. No holdings, amounts, budget, or the user's private research notes.
//
// Deploy:  supabase functions deploy discover
// Secret:  ANTHROPIC_API_KEY (already set)
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (payload: unknown, status = 200) =>
  new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

const noDash = (v: unknown, n: number) => String(v ?? "").replace(/—/g, ", ").slice(0, n).trim();

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    const body = await req.json().catch(() => ({}));
    const wl = Array.isArray(body.watchlist) ? body.watchlist : [];
    const known = wl
      .map((w: { symbol?: string; name?: string }) => ({
        symbol: String(w?.symbol || "").trim().toUpperCase().slice(0, 8),
        name: String(w?.name || "").slice(0, 60),
      }))
      .filter((w: { symbol: string }) => w.symbol)
      .slice(0, 20);
    if (!known.length) return json({ error: "Empty watchlist" }, 400);

    // ── entitlement gate: Max-only, metered soft cap (an AI call, keep it bounded) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "discover");
    if (!g.ok) return json(gateDenial(g, "discover"));

    const lang = body.lang === "de" ? "de" : "en";
    const langLine = lang === "de"
      ? "Antworte auf Deutsch (informelles 'du'). Alle JSON-Schlüssel und der 'symbol'-Wert bleiben englisch/unverändert; nur die Textwerte (name, category, why, pros, cons) sind auf Deutsch.\n\n"
      : "";

    const wlText = known.map((w: { symbol: string; name: string }) => `${w.symbol}${w.name ? ` (${w.name})` : ""}`).join("\n");
    const knownSyms = known.map((w: { symbol: string }) => w.symbol).join(", ");

    const system =
      langLine +
      "You are Jade's discovery helper inside a personal budgeting app. The user is a retail saver, not a trader. " +
      "Given the instruments already on their watchlist, suggest 3 to 5 RELATED instruments they might research next: " +
      "same theme or sector, a competitor, or a broader/cheaper way to get similar exposure (e.g. a low-cost UCITS ETF that already contains a stock they watch). " +
      "Use only real, well-known, currently-listed tickers you are confident exist. Do NOT invent tickers. " +
      `Do NOT repeat anything already on the watchlist (${knownSyms}). Prefer instruments a European retail investor can realistically buy (UCITS ETFs where relevant). ` +
      "For EACH suggestion give a balanced picture: exactly 2 PROS and 2 CONS a beginner should understand, in plain language. " +
      "BE CONCISE to keep the response small: 'why' is ONE short sentence; each pro and con is at most about 8 words. " +
      "STRICT RULES: this is educational discovery, NOT a recommendation. Never say to buy, sell, or hold, and never call anything a good or bad investment. " +
      "Frame it as 'related to what you already track, for your own research'. No jargon without a one-line explanation. No em dashes. " +
      "Respond with STRICT JSON only, no prose or markdown fences:\n" +
      '{"discover":[{"symbol":"VUAA","name":"Vanguard S&P 500 UCITS ETF","category":"Broad US ETF","why":"1 sentence on how this relates to what they already watch","pros":["short pro","short pro"],"cons":["short con","short con"]}]}';

    const userMsg = `WATCHLIST:\n${wlText}\n\nSuggest related instruments to research and return the JSON.`;

    const resp = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: "claude-sonnet-5-5",
        max_tokens: 8000,
        output_config: { effort: "low" },   // Sonnet 5 thinks by default; keep room for the answer
        system,
        messages: [{ role: "user", content: userMsg }],
      }),
    });
    const data = await resp.json();
    if (data.error) return json({ error: data.error.message ?? "AI error" }, 502);

    const text = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
    let parsed: Record<string, unknown>;
    try {
      parsed = JSON.parse(text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1));
    } catch {
      return json({ error: "Could not parse discovery" }, 502);
    }
    const knownSet = new Set(known.map((w: { symbol: string }) => w.symbol));
    const list = (Array.isArray(parsed.discover) ? parsed.discover : [])
      .map((d: Record<string, unknown>) => {
        const cap = (v: unknown) => Array.isArray(v) ? v.map((x) => noDash(x, 120)).filter(Boolean).slice(0, 3) : [];
        return {
          symbol: String(d.symbol ?? "").trim().toUpperCase().slice(0, 8),
          name: noDash(d.name, 60),
          category: noDash(d.category, 40),
          why: noDash(d.why, 240),
          pros: cap(d.pros),
          cons: cap(d.cons),
        };
      })
      .filter((d: { symbol: string }) => d.symbol && !knownSet.has(d.symbol))
      .slice(0, 5);
    if (!list.length) return json({ error: "No suggestions" }, 502);
    return json({ discover: list });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
