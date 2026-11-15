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
import { ASK_MODEL, buildBody, CHEAP_MODEL, langLineFor } from "./prompt.ts";
import { cleanHistory, MAX_BODY_CHARS, settle, trimToSentence } from "./guard.ts";
import { routeFor, wantsResearch as isResearchy } from "./route.ts";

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

    // body cap before parsing: a 50 MB JSON would otherwise be read in full (HTTP 200 + error, like the gates: supabase-js mangles non-2xx bodies)
    const tooBig = () => new Response(JSON.stringify({ error: "That message is too long." }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
    if (Number(req.headers.get("content-length") ?? 0) > MAX_BODY_CHARS * 4) return tooBig();   // chars can be up to 4 bytes
    const raw = await req.text();
    if (raw.length > MAX_BODY_CHARS) return tooBig();
    const body = JSON.parse(raw);
    const { question, context, kind, lang } = body;
    const history = cleanHistory(body.history);
    if (typeof question !== "string" || typeof context !== "string" || !question || !context) {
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
    const wantsResearch = isResearchy(question);
    // Free never searches: the $10/1,000 search fee is flat, and the free tier's whole cost case
    // rests on not paying it. Paid tiers research as before.
    const research = wantsResearch && g.tier !== "free";
    const avKey = Deno.env.get("ALPHAVANTAGE_API_KEY");
    // Haiku first, Sonnet for research questions (route.ts); a Haiku reply that fumbles its action block is redone on Sonnet by settle()
    const route = routeFor(question);
    const firstModel = route === "haiku" ? CHEAP_MODEL : ASK_MODEL;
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
    logUsage(research ? "ask-finly:research" : "ask-finly:chat", data, route);

    const joinText = (d: { content?: { text?: string }[] }) =>
      (d.content ?? []).map((b) => b.text ?? "").join("\n").trim();
    let text = joinText(data);
    // a cut-off reply: paid tiers get ONE continuation call (no tools); the free tier does not pay for a second call,
    // so its reply is trimmed back to the last full sentence (D-security-10)
    if (data.stop_reason === "max_tokens" && text && g.tier === "free") text = trimToSentence(text);
    else if (data.stop_reason === "max_tokens" && text) {
      try {
        const resp2 = await callAnthropic(false, [
          { role: "assistant", content: text },
          { role: "user", content: "Your previous reply was cut off. Continue it from EXACTLY where it stopped, without repeating anything, and finish the answer." },
        ]);
        const data2 = await resp2.json();
        if (!data2.error) {
          logUsage("ask-finly:continuation", data2, route);  // a second billed call — must be counted
          const more = joinText(data2);
          if (more) text = (text + " " + more).trim();
        }
      } catch (_e) { /* keep the partial text rather than failing the request */ }
    }
    // guard: bare action JSON gets its fence back; a cheap reply with a missing or broken block is redone on Sonnet
    const done = await settle(text, firstModel !== ASK_MODEL, async () => {
      const d3 = await (await callAnthropic(false, [], ASK_MODEL)).json();
      if (d3.error) throw new Error("escalation failed");
      logUsage("ask-finly:escalation", d3, "sonnet");
      return joinText(d3);
    });
    text = done.text;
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
