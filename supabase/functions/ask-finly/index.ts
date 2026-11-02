// ════════════════════════════════════════════════════════════
// JADE CLOUD - "ask-finly" Edge Function (v2: pantry actions)
// Holds the Anthropic API key SERVER-SIDE so it never reaches
// the browser. Verifies the caller is a logged-in Jade user.
//
// Redeploy after changes:  supabase functions deploy ask-finly
// Secret (already set):    supabase secrets set ANTHROPIC_API_KEY=sk-ant-...
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";
import { logUsage } from "../_shared/usage.ts";
import { ASK_MODEL, buildBody, langLineFor } from "./prompt.ts";
import { claimsDoneWithoutBlock, rewrap } from "./guard.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // ── verify the caller's JWT ──
    const authHeader = req.headers.get("Authorization") ?? "";
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError || !user) {
      return new Response(JSON.stringify({ error: "Not signed in" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { question, context, history, kind, lang } = await req.json();
    if (!question || !context) {
      return new Response(JSON.stringify({ error: "Missing question or context" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── entitlement gate: the inline Cycle check meters separately from chat ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const feature = kind === "cycle_check" ? "cycle_check" : "chat";
    const g = await gate(db, user.id, feature);
    if (!g.ok) {
      return new Response(JSON.stringify(gateDenial(g, feature)), {
        status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // language: translate the prose the user reads; the fenced json action block stays English
    const langLine = langLineFor(lang);

    // ── call Anthropic with the server-held key ──
    // attach web search only for research-flavoured questions (keeps cost + latency down)
    const wantsResearch = /stock|etf|share|ticker|market|invest|fund|index|crypto|bitcoin|news|research|price of|quote|dividend|msci|s&p|nasdaq/i.test(String(question));
    // Free never searches: the $10/1,000 search fee is flat, and the free tier's whole cost case
    // rests on not paying it. Paid tiers research as before.
    const research = wantsResearch && g.tier !== "free";
    const avKey = Deno.env.get("ALPHAVANTAGE_API_KEY");
    const firstModel = ASK_MODEL;  // the chat model; a cheaper first route would be set here, with Sonnet as the escalation below
    const callAnthropic = (withSearch: boolean, extra: { role: string; content: string }[] = [], model = firstModel) => {
      // For research questions, also connect Alpha Vantage's MCP server so Claude can
      // pull live quotes, fundamentals and indicators itself. Only attached when an AV
      // key is set, and only on research-flavoured questions (keeps the free tier safe).
      const useMcp = withSearch && !!avKey;
      return fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
        ...(useMcp ? { "anthropic-beta": "mcp-client-2025-11-20" } : {}),
      },
      body: JSON.stringify(buildBody({ question, context, history, langLine, withSearch, research, avKey, extra, model })),
    });
    };

    let resp = await callAnthropic(research);
    let data = await resp.json();
    // graceful fallback if the search tool is ever rejected for this model/account
    if (data.error && research && /tool|web_search/i.test(data.error.message ?? "")) {
      resp = await callAnthropic(false);
      data = await resp.json();
    }
    if (data.error) {
      return new Response(JSON.stringify({ error: data.error.message ?? "Anthropic API error" }), {
        status: 502,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    logUsage(research ? "ask-finly:research" : "ask-finly:chat", data);

    const joinText = (d: { content?: { text?: string }[] }) =>
      (d.content ?? []).map((b) => b.text ?? "").join("\n").trim();
    let text = joinText(data);
    // never ship a truncated answer: if the cap was hit, ask the model to finish
    // (one continuation, no tools - cheap, and the user sees a complete reply)
    if (data.stop_reason === "max_tokens" && text) {
      try {
        const resp2 = await callAnthropic(false, [
          { role: "assistant", content: text },
          { role: "user", content: "Your previous reply was cut off. Continue it from EXACTLY where it stopped, without repeating anything, and finish the answer." },
        ]);
        const data2 = await resp2.json();
        if (!data2.error) {
          logUsage("ask-finly:continuation", data2);  // a second billed call — must be counted
          const more = joinText(data2);
          if (more) text = (text + " " + more).trim();
        }
      } catch (_e) { /* keep the partial text rather than failing the request */ }
    }
    // guard: bare action JSON gets its fence back; "I have done X" with no block on a cheaper first model is redone on Sonnet
    text = rewrap(text);
    if (firstModel !== ASK_MODEL && claimsDoneWithoutBlock(text)) {
      try {
        const resp3 = await callAnthropic(false, [], ASK_MODEL);
        const data3 = await resp3.json();
        if (!data3.error) { logUsage("ask-finly:escalation", data3); const t3 = rewrap(joinText(data3)); if (t3) text = t3; }
      } catch (_e) { /* keep the first reply */ }
    }
    if (!text) {
      // HTTP 200 like the gates: the client reads `error` from the body (supabase-js mangles non-2xx bodies)
      return new Response(JSON.stringify({ error: "Jade's reply came back empty. Please try again." }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    return new Response(JSON.stringify({ text }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: (err as Error).message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
