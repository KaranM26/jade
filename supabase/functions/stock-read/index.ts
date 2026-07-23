// ════════════════════════════════════════════════════════════
// FINLY — "stock-read" Edge Function (on-demand per-stock AI read)
// Given ONE instrument's PUBLIC market data (price, 3-month trend, fundamentals),
// Claude writes a short plain-language reading of what the numbers MEAN — the
// "Finly's read" shown in the stock-detail sheet. Works for any stock the user
// taps, held or watchlist; no Portfolio Pulse needed. Education only, never advice.
//
// Cheap by design: Haiku 4.5, no tools, ~2-3 sentences. Max-only, metered (soft cap).
// PRIVACY: only the public symbol + public market metrics are sent — never any user
// financial data (no holdings, amounts, budget). The client already fetched these
// numbers from the 'market' fn; we just have the model read them.
//
// Deploy:  supabase functions deploy stock-read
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

// build a compact, human-readable data block from whatever the client has
function dataBlock(b: Record<string, unknown>, cur: string): string {
  const lines: string[] = [];
  lines.push(`Instrument: ${String(b.symbol || "").slice(0, 8)}${b.name ? ` (${String(b.name).slice(0, 60)})` : ""}`);
  if (b.price != null) lines.push(`Latest price: ${Number(b.price).toFixed(2)} ${cur}`);
  if (b.change_3mo_pct != null) lines.push(`3-month change: ${Number(b.change_3mo_pct) >= 0 ? "+" : ""}${Number(b.change_3mo_pct)}%`);
  const f = b.fundamentals as Record<string, unknown> | null;
  if (f && typeof f === "object") {
    if (f.sector) lines.push(`Sector: ${String(f.sector).slice(0, 60)}${f.industry ? ` / ${String(f.industry).slice(0, 60)}` : ""}`);
    const kv: [string, unknown][] = [
      ["EPS", f.eps], ["P/E", f.pe], ["PEG", f.peg], ["P/B", f.pb],
      ["Market cap", f.marketCap], ["Dividend yield (fraction)", f.divYield],
      ["Profit margin (fraction)", f.profitMargin], ["Beta", f.beta],
      ["52-week high", f.wk52hi], ["52-week low", f.wk52lo],
    ];
    for (const [k, v] of kv) if (v != null && Number.isFinite(Number(v))) lines.push(`${k}: ${v}`);
  } else {
    lines.push("No per-share fundamentals published (this is a fund/ETF).");
  }
  return lines.join("\n");
}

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
    const symbol = String(body.symbol || "").trim().toUpperCase().slice(0, 8);
    if (!symbol) return json({ error: "No symbol" }, 400);

    // ── entitlement gate: Max-only, metered soft cap (cheap call, but not unlimited) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "stock_read");
    if (!g.ok) return json(gateDenial(g, "stock_read"));

    const cur = String(body.currency || "EUR").slice(0, 3);
    const lang = body.lang === "de" ? "de" : "en";
    const langLine = lang === "de"
      ? "Antworte auf Deutsch (informelles 'du'). Der JSON-Schlüssel bleibt englisch: {\"read\":\"...\"}.\n\n"
      : "";

    const system =
      langLine +
      "You are Finly's stock explainer inside a personal budgeting app. The user is a retail saver, not a trader. " +
      "You are given ONE instrument's public market data. Write a short, plain-language READING of what the numbers MEAN — " +
      "2 to 3 sentences, at most ~70 words. Translate metrics into meaning (e.g. 'a P/E of 30 means investors pay 30x current " +
      "earnings, high vs the ~18-20 typical for its sector'). For a fund/ETF with no per-share fundamentals, explain what it " +
      "tracks, its expense ratio if given, and its recent trend. " +
      "STRICT RULES: education only. Never tell the user to buy, sell, hold, or whether it is a good or bad investment. " +
      "No jargon without a one-line explanation. No em dashes. Note prices may be delayed if relevant. " +
      "Respond with STRICT JSON only, no prose or markdown fences: {\"read\":\"2-3 sentence plain-language reading\"}";

    const userMsg = `${dataBlock(body, cur)}\n\nWrite the reading now and return the JSON.`;

    const resp = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: "claude-haiku-4-5-20251001",
        max_tokens: 400,
        system,
        messages: [{ role: "user", content: userMsg }],
      }),
    });
    const data = await resp.json();
    if (data.error) return json({ error: data.error.message ?? "AI error" }, 502);

    const text = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
    let read = "";
    try {
      const parsed = JSON.parse(text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1));
      read = String(parsed.read ?? "");
    } catch {
      read = text; // fall back to the raw text if the model skipped the JSON wrapper
    }
    read = read.replace(/—/g, ", ").slice(0, 600).trim(); // strip em dashes, clamp
    if (!read) return json({ error: "Empty reading" }, 502);
    return json({ read });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
