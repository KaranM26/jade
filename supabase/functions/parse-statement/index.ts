// ════════════════════════════════════════════════════════════
// JADE - "parse-statement" Edge Function
// Turns the raw text of one or more bank / credit-card statement batches (extracted
// from a PDF or OCR'd from an image on-device) into a clean list of transactions.
// A single import may need several ~40k-char batches; ALL of them arrive in one
// request (`texts`) so the entitlement is gated exactly once per import, not once
// per batch. Free tier runs on Haiku (structured extraction, cheaper); paid tiers
// keep Sonnet. The model returns compact array rows, not objects, since output
// tokens are most of this call's cost.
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
import { redactBackstop } from "../_shared/redact.ts";
import { parseStatementSystem } from "../_shared/parse_prompt.ts";
import { logUsage } from "../_shared/usage.ts";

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

    const { text, texts, country } = await req.json();
    // one request carries every batch of one import so the entitlement is charged
    // once per import, not once per batch; 4 × 45k chars is the abuse ceiling.
    const list = (Array.isArray(texts) ? texts : [text])
      .map((t) => String(t ?? "").slice(0, 45000))
      .filter((t) => t.trim().length >= 15)
      .slice(0, 4);
    if (list.length === 0) {
      return new Response(JSON.stringify({ error: "No statement text provided" }), {
        status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── entitlement gate ── (once, before any model call)
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "parse");
    if (!g.ok) {
      return new Response(JSON.stringify(gateDenial(g, "parse")), {
        status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // free runs on Haiku (structured extraction; ~2.5x cheaper per statement), paid keeps Sonnet
    const model = g.tier === "free" ? "claude-haiku-5-5" : "claude-sonnet-5-5";
    // backstop only — the device is expected to have done this already
    const safeTexts = list.map((t) => redactBackstop(t).text);

    let results: { content?: { text?: string }[] }[];
    try {
      results = await Promise.all(safeTexts.map(async (content) => {
        const resp = await fetch("https://api.anthropic.com/v1/messages", {
          method: "POST",
          headers: {
            "content-type": "application/json",
            "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
            "anthropic-version": "2023-06-01",
          },
          body: JSON.stringify({
            model,
            max_tokens: 16000,
            output_config: { effort: "medium" },  // extraction accuracy matters; 5.5 models think by default
            system: parseStatementSystem(country),
            messages: [{ role: "user", content }],
          }),
        });
        const data = await resp.json();
        if (data.error) throw new Error(data.error.message ?? "AI error");
        logUsage("parse-statement", data);
        return data;
      }));
    } catch (err) {
      // no partial results: one failed batch fails the whole import — silent loss is worse than an error
      return new Response(JSON.stringify({ error: (err as Error).message }), {
        status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    let transactions: { date: string; merchant: string; amount: number; direction: string }[] = [];
    for (const data of results) {
      const out = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
      let parsed: {
        rows?: [string, string, number, string][];
        transactions?: { date: string; merchant: string; amount: number; direction: string }[];
      };
      try {
        parsed = JSON.parse(out.slice(out.indexOf("{"), out.lastIndexOf("}") + 1));
      } catch {
        return new Response(JSON.stringify({ error: "Could not parse the statement" }), {
          status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      // accept compact rows (current) and legacy transaction objects, for robustness
      const raw = (parsed.rows ?? []).filter(Array.isArray).map(([date, merchant, amount, direction]) => ({ date, merchant, amount, direction }))
        .concat(parsed.transactions ?? []);
      const batchTx = raw
        .map((t) => ({
          date: String(t.date ?? "").slice(0, 10),
          merchant: String(t.merchant ?? "").slice(0, 80),
          amount: Math.abs(Number(t.amount) || 0),
          direction: t.direction === "in" ? "in" : "out",
        }))
        // a row whose payee is only a placeholder is a redacted identifier the model
        // put back, not a transaction the user made
        .filter((t) => t.amount > 0 && t.merchant && !/^\[[A-Z ]+\]$/.test(t.merchant.trim()));
      transactions = transactions.concat(batchTx);
    }

    return new Response(JSON.stringify({ transactions }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: (err as Error).message }), {
      status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
