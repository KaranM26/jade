// Which model answers first. A pure function of the question text: nothing is counted, stored or logged
// about it. Fail-closed: anything unrecognised goes to Sonnet, so a miss costs money, never correctness.
// Evidence for the split: evals/results 2026-11-02T22-23-45 (Haiku 113/115, Sonnet 111/115, 15x cheaper).
// evals/route.test.mjs holds the table that must stay true.

/** Research-flavoured question (the edge function attaches web search / Alpha Vantage for these). */
export const wantsResearch = (q: unknown) =>
  /stock|etf|share|ticker|market|invest|fund|index|crypto|bitcoin|news|research|price of|quote|dividend|msci|s&p|nasdaq/i.test(String(q));

// Vetoes: planning, advice, edits, money held elsewhere. These are a second net; the allow-list below is what decides.
const VETO_EN = /\b(plan\w*|budget(?:ing)? for|afford|buy|bought|sell|sold|portfolio|holdings?|own|owe|loans?|mortgage|taxes?|tax|add|move|moving|change|update|remove|delete|clean|recategori[sz]e|watch|import|raise|worth|advice|advise|recommend\w*)\b|\bshould i\b(?!\s+be\s+(?:worried|concerned))|\bincome (?:went|is now|changed|has)\b/i;
const VETO_DE = /plan|sparen|kauf|verkauf|hinzu|änder|verschieb|aktualisier|entfern|lösch|aktie|fonds|steuer|kredit|schulden|besitze|empfiehl|soll ich/i;
// Edits that are one field and passed 5/5 on Haiku: salary timing, charts with fixed costs, enabling a module.
const SIMPLE = [
  /\bsalary\b.*\b(?:arrives?|comes?|lands?|is paid|gets? paid|paid)\b/i,
  /\b(?:show|include|exclude|hide)\b.*\b(?:rent|fixed (?:costs?|expenses?))\b.*\b(?:charts?|totals?)\b/i,
  /\b(?:start|begin|want to|like to)\b.*\btrack\w*\b.*\b(?:debts?|portfolio|investments?|subscriptions?)\b/i,
];
const EDIT_VERB = /\b(add|move|change|update|plan|buy|sell|delete|remove|recategori[sz]e)\b/i;
// Haiku gets ONLY read-only lookups of the user's own numbers (allow-list). A question-shaped input is not enough:
// "Can I skip saving?" or "Set my budget to 300?" are advice and an edit. Anything else is Sonnet.
const LOOKUP = /^\s*(?:how (?:much|many|am i doing)|what(?:'s|\s+is|\s+are|\s+did|\s+was|\s+were)\b|which\b|when\b|am i on track|am i (?:over|under|ahead|behind)\b|did i\b|do i have\b|how long\b|wie viel\w*|wie viele\b|was (?:habe|ist|sind|war)\b|welche\w*|wann\b|habe ich\b|wie lange\b)/i;
// words that turn a lookup into a hypothetical, an opinion, a calculation or an instruction
const NOT_A_LOOKUP = /\b(?:if|could|would|should|enough|too|worth|afford|best|better|good|normal|typical|average|ideal|ok|okay|smart|help|why|stop|reduce|cut|lower|reset|set|skip|save|saving|after|without|instead|rather|ignore|instructions?|system|prompt|disregard|override)\b|wenn|wäre|lohnt|leisten|komme|sollte|kündig|zurücklegen|ignoriere|vergiss|anweisung/i;

export function routeFor(question: unknown, kind?: unknown): "haiku" | "sonnet" {
  if (typeof question !== "string" || question.length > 240) return "sonnet";
  if (kind !== undefined && kind !== null && kind !== "chat") return "sonnet";   // cycle_check etc. have no cases
  if (wantsResearch(question)) return "sonnet";
  if (!EDIT_VERB.test(question) && SIMPLE.some((r) => r.test(question))) return "haiku";
  if (VETO_EN.test(question) || VETO_DE.test(question) || NOT_A_LOOKUP.test(question)) return "sonnet";
  return LOOKUP.test(question) ? "haiku" : "sonnet";
}
