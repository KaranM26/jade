// ════════════════════════════════════════════════════════════
// JADE - country education knowledge base: types
//
// A sourced, dated, human-ratified corpus of "how money works here" per
// country. Read by ask-finly, analyze-portfolio and the client Learn page.
//
// THE RULE THIS SCHEMA EXISTS TO ENFORCE: the model may never state a
// country-specific rate, threshold, allowance, product rule or deadline that is
// not present, verbatim and dated, in a KBEntry. No entry -> "I don't have a
// verified figure for your country, here is the official source."
//
// Two conventions do the heavy lifting - keep them:
//   1. NUMBERS LIVE ONLY IN `figures[]`, never inline in `body`. Review is then
//      a short table of dated values, not a prose re-read.
//   2. SOURCES ARE PRIMARY ONLY (ministry / authority / official portal). No
//      blogs, no broker marketing, no news articles.
// ════════════════════════════════════════════════════════════

// The same 7 topics in every country, so coverage gaps are visible as a matrix
// rather than hiding as an absence. See kbCoverage() in select.ts.
export const KB_TOPICS = [
  "investing_basics",  // how retail investing works locally: accounts, broker vs bank, domestic vs foreign
  "capital_gains",     // tax on gains and dividends: who withholds, what the user declares
  "holdings_tax",      // ongoing taxation of holdings: funds vs shares, distributing vs accumulating
  "savings",           // deposit products, deposit guarantee, emergency-fund practice
  "gov_bonds",         // government / retail bonds for individuals: how to buy, how taxed
  "tax_advantaged",    // state-backed or tax-privileged instruments, their conditions and lock-ins
  "pensions",          // statutory + occupational + private pillars, treatment of contributions
] as const;
export type KBTopic = typeof KB_TOPICS[number];

// Signals derived from the user's own data, used to break keyword ties and to
// drive the offline monthly-check-in card. Never sent anywhere - computed locally.
export const KB_SIGNALS = ["has_holdings", "has_savings_buffer", "has_debt", "has_pension"] as const;
export type KBSignal = typeof KB_SIGNALS[number];

export type KBSource = {
  name: string;  // e.g. "BMF - Bundesministerium für Finanzen"
  url: string;   // primary source only; must be a stable, citable page
};

// Every number in the corpus is one of these: dated, and pointing at the source
// it was read from. `source` indexes into the entry's own sources[].
//
// `source_quote` is the anti-hallucination mechanism, and it is REQUIRED: an
// agent (or a human) that cannot find a number will otherwise produce a
// plausible one, and a bare URL is not checkable at review time. The quote makes
// rejection mechanical (validateEntry) and makes re-verification cheap forever,
// not just on the pull request that introduced the figure.
export type KBFigure = {
  label: string;         // "Rate on securities gains"
  value: string;         // "27.5%" - a STRING: rates, ranges, "none", "varies" all live here
  as_of: string;         // ISO date the figure was true at the named source
  source: number;        // index into KBEntry.sources
  source_quote: string;  // the sentence at that source containing the number, verbatim
};

export type KBEntry = {
  id: string;                 // 'at.capital_gains.securities' - stable, never reused
  country: string;            // ISO-3166-1 alpha-2, uppercase
  topic: KBTopic;
  title: string;
  term_local?: string;        // the term the user will actually meet: "Kapitalertragsteuer (KESt)"
  body: string;               // 120-200 words, plain language, MECHANISM only - no numbers
  figures: KBFigure[];
  applies_when?: KBSignal[];  // ties this entry to a user situation, for selection
  sources: KBSource[];
  as_of: string;              // ISO date the entry's facts were true
  reviewed_at: string;        // ISO date a human last ratified it
  review_every_days: number;  // 180 default; 365 for slow-moving concepts
};

// One country's corpus. `notes` records deliberate gaps so a missing topic is a
// decision on the record, not an oversight.
export type KBCountry = {
  country: string;
  entries: KBEntry[];
  notes?: Partial<Record<KBTopic, string>>;
};

export type KBRegistry = Record<string, KBCountry>;

// What the selector hands back. `stale` is computed at selection time, never stored.
export type KBSelection = KBEntry & { stale: boolean };
