// ════════════════════════════════════════════════════════════
// JADE - "parse-statement" Edge Function
// Turns the raw text of a bank / credit-card statement (extracted from a PDF or OCR'd
// from an image on-device) into a clean list of transactions. Uses Sonnet 5 for accuracy.
//
// PRIVACY: the caller strips account identifiers BEFORE sending — see redactPII()
// in web/app.html. What arrives here should already carry [IBAN] / [CARD] /
// [ACCOUNT HOLDER] placeholders instead of the real values. redactBackstop()
// below is a second, narrower pass for clients that have not ported the
// device-side scrubber yet; it cannot un-send anything, it only keeps the
// forgotten case out of the request to Anthropic.
//
// Deploy:  supabase functions deploy parse-statement
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";
import { redactBackstop, REDACTION_NOTE } from "../_shared/redact.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError || !user) {
      return new Response(JSON.stringify({ error: "Not signed in" }), {
        status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { text, country } = await req.json();
    if (!text || String(text).trim().length < 15) {
      return new Response(JSON.stringify({ error: "No statement text provided" }), {
        status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── entitlement gate ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "parse");
    if (!g.ok) {
      return new Response(JSON.stringify(gateDenial(g, "parse")), {
        status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const loc = country ? ` The statement is from ${country}; interpret its date and number formats accordingly (e.g. 1.234,56 means 1234.56).` : "";
    // backstop only — the device is expected to have done this already
    const safeText = redactBackstop(String(text)).text;

    const system =
      "You extract transactions from the raw text of a bank or credit-card statement. The text may be messy, " +
      "reflowed, or OCR'd with small errors." + loc + "\n\n" +
      "Return EVERY real transaction line as JSON. For each: date as 'YYYY-MM-DD' (use the booking/transaction date; " +
      "if the year is missing infer it from context), merchant (the payee/description, cleaned up), amount as a POSITIVE " +
      "number, and direction: 'out' for a purchase/charge/debit, 'in' for a payment/refund/credit.\n\n" +
      "IGNORE non-transaction lines: opening/closing balance, totals, subtotals, 'amount due', interest-rate lines, " +
      "headers, page numbers, and the statement's own summary. Do not invent transactions. If a line's amount or date is " +
      "unreadable, skip it.\n\n" +
      REDACTION_NOTE + "\n\n" +
      "Respond with STRICT JSON only, no prose or markdown:\n" +
      '{"transactions":[{"date":"2026-03-14","merchant":"Billa","amount":23.90,"direction":"out"}]}';

    const resp = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: "claude-sonnet-5",
        max_tokens: 16000,
        system,
        messages: [{ role: "user", content: safeText.slice(0, 45000) }],
      }),
    });
    const data = await resp.json();
    if (data.error) {
      return new Response(JSON.stringify({ error: data.error.message ?? "AI error" }), {
        status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const out = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
    let parsed: { transactions?: { date: string; merchant: string; amount: number; direction: string }[] };
    try {
      parsed = JSON.parse(out.slice(out.indexOf("{"), out.lastIndexOf("}") + 1));
    } catch {
      return new Response(JSON.stringify({ error: "Could not parse the statement" }), {
        status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const transactions = (parsed.transactions ?? [])
      .map((t) => ({
        date: String(t.date ?? "").slice(0, 10),
        merchant: String(t.merchant ?? "").slice(0, 80),
        amount: Math.abs(Number(t.amount) || 0),
        direction: t.direction === "in" ? "in" : "out",
      }))
      // a row whose payee is only a placeholder is a redacted identifier the model
      // put back, not a transaction the user made
      .filter((t) => t.amount > 0 && t.merchant && !/^\[[A-Z ]+\]$/.test(t.merchant.trim()));

    return new Response(JSON.stringify({ transactions }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: (err as Error).message }), {
      status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
