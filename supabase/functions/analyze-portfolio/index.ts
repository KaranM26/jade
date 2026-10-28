// ════════════════════════════════════════════════════════════
// JADE CLOUD - "analyze-portfolio" Edge Function (Portfolio Pulse)
// Agentic portfolio review: Claude gets the user's holdings/watchlist,
// live market data via the Alpha Vantage MCP server, and web search,
// then returns a STRUCTURED report the app renders and stores locally.
// Education only - never buy/sell/hold advice.
//
// Deploy:  supabase functions deploy analyze-portfolio
// Secrets: ANTHROPIC_API_KEY (set), ALPHAVANTAGE_API_KEY (set)
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";
import { logUsage } from "../_shared/usage.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (payload: unknown, status = 200) =>
  new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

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

    const { holdings, watchlist, budget_context, prev_review, currency, lang } = await req.json();
    if (!Array.isArray(holdings) || !holdings.length) return json({ error: "No holdings to review" }, 400);

    // ── entitlement gate: Max only, 4 runs/mo (Pulse is the most expensive call we have) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "pulse");
    if (!g.ok) return json(gateDenial(g, "pulse"));

    const cur = String(currency || "EUR").slice(0, 3);
    const hList = holdings.slice(0, 25).map((h: { symbol: string; name?: string; qty: number; buy_price: number; current_price: number }) =>
      `${h.symbol} (${h.name || h.symbol}): ${h.qty} units, avg buy ${h.buy_price} ${cur}, last known price ${h.current_price} ${cur}`).join("\n");
    const wList = Array.isArray(watchlist) && watchlist.length
      ? watchlist.slice(0, 15).map((w: { symbol: string; name?: string; note?: string }) =>
          `${w.symbol} (${w.name || w.symbol})${w.note ? ` - user's note/thesis: ${w.note}` : ""}`).join("\n")
      : "";

    const avKey = Deno.env.get("ALPHAVANTAGE_API_KEY");
    const langLine = lang === "de"
      ? "LANGUAGE: Write every human-readable string VALUE in the JSON (summary, holdings notes, holdings fundamentals_read, concentration, currency_exposure, fees, watchlist notes, changes_since_last) in German, using the informal 'du'. Keep all JSON KEYS and non-text values (symbol, price, vs_cost_pct, attention, nothing_urgent) exactly as specified in English.\n\n"
      : "";
    const system =
      langLine +
      "You are Jade's portfolio review agent inside a personal budgeting app. The user is a retail saver, not a trader. " +
      "Perform a careful, factual review of their holdings using your tools:\n" +
      "- Use the Alpha Vantage tools for every NUMBER: latest quotes, recent performance, fundamentals. Never state a price or metric from memory. For each holding, look up its core fundamentals (EPS, P/E, margins; for a fund, its expense ratio and what it tracks) so you can write its fundamentals_read. Be economical: the data service is rate-limited, fetch only what the report needs.\n" +
      "- Use web search for NEWS and qualitative context (earnings, fund changes, notable events since the last review). At most a few searches for the most material items.\n\n" +
      "STRICT RULES: education only. Never tell the user to buy, sell, hold, or rebalance into a specific security. " +
      "You may describe concentration, currency exposure, fee drag, and what changed, and explain why those concepts matter generally. " +
      "Mention that prices may be delayed. Plain language, no jargon without a one-line explanation, no em dashes.\n\n" +
      (prev_review ? "A PREVIOUS review is provided. The most valuable part of your report is the DIFF: what actually changed since then, and what needs no attention. If nothing material changed for a holding, say so briefly, that is a good outcome.\n\n" : "") +
      "When your research is done, respond with STRICT JSON only (no prose before or after, no markdown fences):\n" +
      '{"summary":"2-3 sentence plain-language overview",' +
      '"holdings":[{"symbol":"VWCE","price":123.45,"vs_cost_pct":12.3,"note":"1-2 sentences: performance vs their cost, anything notable since last review","fundamentals_read":"1-2 sentences reading THIS holding\'s key fundamentals in plain language for a retail saver: what its EPS, P/E versus its sector, margins or (for a fund) its expense ratio and what it tracks actually MEAN. Translate the raw metrics into meaning (e.g. a P/E of 30 means investors pay 30x current earnings, high vs the ~18-20 typical for its sector). Explain the numbers, never whether to buy, sell or hold.","attention":false}],' +
      '"concentration":"1-2 sentences on how concentrated the portfolio is (top holding %, sector/region overlap) and why that matters, or empty string",' +
      '"currency_exposure":"1-2 sentences on FX exposure relative to their base currency, or empty string",' +
      '"fees":"1 sentence on ETF fee drag if relevant, or empty string",' +
      '"watchlist":[{"symbol":"NVDA","note":"1 sentence: anything relevant to the user\'s stated thesis since last time"}],' +
      '"changes_since_last":"2-3 sentences diffing against the previous review, or empty string if no previous review",' +
      '"nothing_urgent":true}\n' +
      '"attention" is true only when something genuinely warrants the user reading more (big move, major news), not routine fluctuation.';

    const userMsg =
      `Base currency: ${cur}\n\nHOLDINGS:\n${hList}\n\n` +
      (wList ? `WATCHLIST:\n${wList}\n\n` : "") +
      (budget_context ? `BUDGET CONTEXT (for framing only, do not repeat it back):\n${String(budget_context).slice(0, 1500)}\n\n` : "") +
      (prev_review ? `PREVIOUS REVIEW (${String(prev_review.date || "").slice(0, 10)}):\n${JSON.stringify(prev_review.report).slice(0, 4000)}\n\n` : "") +
      "Run the review now and return the JSON report.";

    const resp = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
        ...(avKey ? { "anthropic-beta": "mcp-client-2025-11-20" } : {}),
      },
      body: JSON.stringify({
        model: "claude-sonnet-5-5",
        max_tokens: 8000,
        output_config: { effort: "low" },  // 2026-10-29: 5.5 models think by default; effort set explicitly, cap sized for thinking + reply
        system,
        // Searches bill $10 per 1,000 ON TOP of tokens, which the token-based cost model in
        // scratchpad/model_unit_economics.py does not account for at all: 4 searches is ~€0.037,
        // against a modelled ~€0.028 of tokens for this whole call. So the count is scaled to
        // how much there actually is to research instead of always spending the maximum — a
        // two-holding portfolio never needed four searches. Big portfolios are unchanged.
        // _20260209 adds dynamic filtering (free code execution under the hood) so fewer
        // search-result tokens reach the context; do NOT also declare code_execution.
        tools: [{
          type: "web_search_20260209",
          name: "web_search",
          max_uses: Math.min(4, Math.max(2, Math.ceil((holdings.length + (Array.isArray(watchlist) ? watchlist.length : 0)) / 3))),
        }],
        ...(avKey ? { mcp_servers: [{ type: "url", name: "alphavantage", url: `https://mcp.alphavantage.co/mcp?apikey=${avKey}` }] } : {}),
        messages: [{ role: "user", content: userMsg }],
      }),
    });
    const data = await resp.json();
    if (data.error) return json({ error: data.error.message ?? "AI error" }, 502);
    logUsage("analyze-portfolio", data);

    const text = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
    let report: Record<string, unknown>;
    try {
      report = JSON.parse(text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1));
    } catch {
      return json({ error: "Could not parse the review" }, 502);
    }
    // sanitise the shape the client renders
    const s = (v: unknown, n: number) => String(v ?? "").slice(0, n);
    const out = {
      summary: s(report.summary, 600),
      holdings: (Array.isArray(report.holdings) ? report.holdings : []).slice(0, 25).map((h: Record<string, unknown>) => ({
        symbol: s(h.symbol, 8).toUpperCase(),
        price: Number(h.price) || null,
        vs_cost_pct: Number.isFinite(Number(h.vs_cost_pct)) ? Math.round(Number(h.vs_cost_pct) * 10) / 10 : null,
        note: s(h.note, 400),
        fundamentals_read: s(h.fundamentals_read, 400),
        attention: h.attention === true,
      })),
      concentration: s(report.concentration, 400),
      currency_exposure: s(report.currency_exposure, 400),
      fees: s(report.fees, 300),
      watchlist: (Array.isArray(report.watchlist) ? report.watchlist : []).slice(0, 15).map((w: Record<string, unknown>) => ({
        symbol: s(w.symbol, 8).toUpperCase(), note: s(w.note, 300),
      })),
      changes_since_last: s(report.changes_since_last, 600),
      nothing_urgent: report.nothing_urgent !== false,
    };
    return json({ report: out });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
