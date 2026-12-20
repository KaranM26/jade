// Which model answers first. Haiku for every Ask question except research mode, which stays on Sonnet (web
// search / Alpha Vantage were never tested on Haiku). A Haiku reply that drops or breaks its action block is
// redone once on Sonnet by guard.ts settle(). Pure function of the question: nothing is counted or stored.
// Decision D-security-7 (Karan, 2026-11-03). Evidence: evals/results 2026-11-02T22-23-45 regraded at the 170-word
// cap: Haiku 115/115, Sonnet 115/115; Haiku is ~15x cheaper per question. evals/route.test.mjs holds the table.

/** Research-flavoured question (the edge function attaches web search / Alpha Vantage for these). */
export const wantsResearch = (q: unknown) =>
  /stock|etf|share|ticker|market|invest|fund|index|crypto|bitcoin|news|research|price of|quote|dividend|msci|s&p|nasdaq/i.test(String(q));

export function routeFor(question: unknown): "haiku" | "sonnet" {
  return typeof question !== "string" || wantsResearch(question) ? "sonnet" : "haiku";
}
