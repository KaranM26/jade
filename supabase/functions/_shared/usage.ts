// ════════════════════════════════════════════════════════════
// JADE — AI usage logging (imported by the edge functions that call Anthropic)
//
// Why this exists: `scratchpad/model_unit_economics.py` prices every call from
// token estimates alone, and had NO term for server-side tool use. Web search
// bills $10 per 1,000 searches on top of tokens — a flat fee the token model
// cannot see. `analyze-portfolio` runs up to 4 searches per call, which can cost
// more than that call's entire modelled token spend. Until the real counts are
// known, the unit economics (and the break-even case built on them) are
// understated by an unknown amount.
//
// So this logs one line per call with the numbers needed to price it for real:
// token counts, cache hit/write split, and search count.
//
// PRIVACY: counts and model names only. Never the prompt, the answer, the
// user id, or anything derived from the user's financial data. These lines go
// to Supabase function logs, which are not the encrypted local store.
// ════════════════════════════════════════════════════════════

type AnthropicUsage = {
  input_tokens?: number;
  output_tokens?: number;
  cache_read_input_tokens?: number;
  cache_creation_input_tokens?: number;
  server_tool_use?: { web_search_requests?: number };
};

/**
 * Emit one greppable line per Anthropic call.
 *
 * Read them in the Supabase Dashboard → Edge Functions → ask-finly → Logs, searching JADE_USAGE
 * (the CLI has no `functions logs` subcommand in v2.105).
 *
 * `searches` is the field the cost model is missing; `cache_read` is how you
 * confirm prompt caching is actually working — if it stays 0 across repeated
 * requests with the same prefix, something volatile is leaking into the cached
 * block and the saving is silently gone.
 */
export function logUsage(fn: string, data: { model?: string; usage?: AnthropicUsage }, route?: string) {
  try {
    const u = data?.usage ?? {};
    console.log("JADE_USAGE " + JSON.stringify({
      fn,
      route: route ?? "-",  // a word (haiku|sonnet) saying which route served the call; never anything about the question
      model: data?.model ?? "?",
      in: u.input_tokens ?? 0,
      out: u.output_tokens ?? 0,
      cache_read: u.cache_read_input_tokens ?? 0,
      cache_write: u.cache_creation_input_tokens ?? 0,
      searches: u.server_tool_use?.web_search_requests ?? 0,
    }));
  } catch (_e) {
    // logging must never break a user's request
  }
}
