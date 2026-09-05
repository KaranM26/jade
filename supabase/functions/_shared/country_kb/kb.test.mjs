// Tests for the country education KB selector. Runs the real .ts sources under
// Node's type stripping - no build step, no Deno.
//   node supabase/functions/_shared/country_kb/kb.test.mjs
// Must be green before any country content is merged, and re-run on every
// refresh-pipeline run (PLAN_country_education.md).
import { selectKB, kbCoverage, isStale, renderKBBlock } from
  "./select.ts";
import { KB_TOPICS } from
  "./types.ts";
import { validateEntry, validateCountry } from
  "./validate.ts";

let pass = 0, fail = 0;
const ok = (name, cond, detail) => {
  if (cond) { pass++; console.log("✔", name); }
  else { fail++; console.log("✘", name, detail !== undefined ? `\n    → ${detail}` : ""); }
};
const eq = (name, got, want) => ok(name, JSON.stringify(got) === JSON.stringify(want), `got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`);

// ── fixture: a synthetic country. Deliberately NOT real content - these tests
// prove routing and staleness, never facts. Real content is gated on human review.
const entry = (topic, over = {}) => ({
  id: `xx.${topic}`,
  country: "XX",
  topic,
  title: `Title ${topic}`,
  body: "Mechanism prose without numbers.",
  figures: [{ label: "Rate", value: "9%", as_of: "2026-01-01", source: 0, source_quote: "The rate is nine per cent." }],
  sources: [{ name: "Ministry of XX", url: "https://example.gov.xx/page" }],
  as_of: "2026-01-01",
  reviewed_at: "2026-01-01",
  review_every_days: 180,
  ...over,
});

const REG = {
  XX: { country: "XX", entries: KB_TOPICS.map((t) => entry(t)) },
  // a country missing two topics: one explained, one not
  YY: {
    country: "YY",
    entries: KB_TOPICS.filter((t) => t !== "gov_bonds" && t !== "pensions").map((t) => ({ ...entry(t), country: "YY", id: `yy.${t}` })),
    notes: { gov_bonds: "No retail government bond programme exists in YY." },
  },
};
const TODAY = "2026-07-27";
const sel = (q, extra = {}) => selectKB("XX", { question: q, today: TODAY, registry: REG, ...extra });

// ── 1. routing ──
eq("routes a capital-gains question (EN)", sel("how are my capital gains taxed?").map((e) => e.topic), ["capital_gains"]);
eq("routes a capital-gains question (DE compound)", sel("Wie funktioniert die Kapitalertragsteuer?").map((e) => e.topic), ["capital_gains"]);
eq("routes a savings question", sel("is my savings account protected?").map((e) => e.topic), ["savings"]);
eq("routes a pensions question (DE)", sel("Was ist meine Altersvorsorge?").map((e) => e.topic), ["pensions"]);
eq("routes a government-bond question", sel("can I buy a government bond?").map((e) => e.topic), ["gov_bonds"]);
ok("unrelated question routes nothing", sel("what did I spend on groceries?").length === 0);
ok("empty question routes nothing", sel("").length === 0);

// ── 2. word-boundary discipline (the classify() lesson: no bare substrings) ──
ok("'bond' does not fire on 'bonded'", sel("my bonded warehouse invoice").length === 0, JSON.stringify(sel("my bonded warehouse invoice").map((e) => e.topic)));
ok("'kest' does not fire inside another word", sel("the kestrel flew").length === 0);
ok("'rente' does not fire on 'rentexpense'", sel("rentexpense report").length === 0);
ok("long DE compound still matches as substring", sel("Rentenversicherungsbeiträge").length === 1);

// ── 3. cap and ordering ──
const multi = sel("capital gains on my accumulating fund, and my savings account, and my pension, and government bonds");
ok("caps at 3 entries by default", multi.length === 3, `got ${multi.length}`);
ok("respects an explicit max", sel("capital gains and savings", { max: 1 }).length === 1);
ok("ordering is deterministic across runs",
  JSON.stringify(sel("capital gains and savings").map((e) => e.id)) === JSON.stringify(sel("capital gains and savings").map((e) => e.id)));

// ── 4. signals are a tie-breaker, never a route ──
const withSig = selectKB("XX", { question: "what did I spend on groceries?", signals: ["has_holdings"], today: TODAY, registry: REG });
ok("a signal alone never pulls in a topic", withSig.length === 0, JSON.stringify(withSig.map((e) => e.topic)));
const REG_SIG = { XX: { country: "XX", entries: [
  entry("capital_gains", { id: "xx.cg", applies_when: ["has_holdings"] }),
  entry("savings", { id: "xx.sv" }),
] } };
const tie = selectKB("XX", { question: "tell me about capital gains and my savings account", signals: ["has_holdings"], today: TODAY, registry: REG_SIG, max: 1 });
eq("a signal breaks a tie between two matched topics", tie.map((e) => e.id), ["xx.cg"]);

// ── 5. unknown country ──
eq("unknown country returns []", selectKB("ZZ", { question: "capital gains", today: TODAY, registry: REG }), []);
eq("empty country code returns []", selectKB("", { question: "capital gains", today: TODAY, registry: REG }), []);
ok("country code is case-insensitive", selectKB("xx", { question: "capital gains", today: TODAY, registry: REG }).length === 1);

// ── 6. staleness ──
const fresh = entry("savings", { reviewed_at: "2026-06-01", review_every_days: 180 });
const stale = entry("savings", { reviewed_at: "2025-06-01", review_every_days: 180 });
ok("fresh entry is not stale", isStale(fresh, TODAY) === false);
ok("past-review entry is stale", isStale(stale, TODAY) === true);
ok("entry exactly on its review date is not yet stale", isStale(entry("savings", { reviewed_at: "2026-01-28", review_every_days: 180 }), TODAY) === false);
ok("missing reviewed_at counts as stale", isStale(entry("savings", { reviewed_at: "" }), TODAY) === true);
const staleSel = selectKB("XX", { question: "savings account", today: TODAY, registry: { XX: { country: "XX", entries: [stale] } } });
ok("stale entries are still returned, flagged not withheld", staleSel.length === 1 && staleSel[0].stale === true);

// ── 7. coverage matrix ──
const covXX = kbCoverage("XX", REG);
ok("complete country reports no missing topics", covXX.known && covXX.missing.length === 0 && covXX.present.length === KB_TOPICS.length);
const covYY = kbCoverage("YY", REG);
eq("incomplete country reports its gaps", covYY.missing, ["gov_bonds", "pensions"]);
eq("an explained gap is distinguished from an unexplained one", covYY.explained, ["gov_bonds"]);
ok("unknown country is not 'known'", kbCoverage("ZZ", REG).known === false);

// ── 8. the mechanical gate (validate.ts) ──
// Prove the gate FIRES before trusting it on the shipped registry - otherwise
// these assertions are vacuous while the registry is empty.
eq("a well-formed entry passes", validateEntry(entry("savings", { id: "xx.savings" })), []);
const bad = (over) => validateEntry(entry("savings", { id: "xx.savings", ...over }));
ok("rejects a figure with no source_quote",
  bad({ figures: [{ label: "Rate", value: "9%", as_of: "2026-01-01", source: 0 }] }).some((e) => e.includes("source_quote")));
ok("rejects a stub source_quote",
  bad({ figures: [{ label: "Rate", value: "9%", as_of: "2026-01-01", source: 0, source_quote: "n/a" }] }).some((e) => e.includes("too short")));
ok("rejects a figure pointing at a missing source",
  bad({ figures: [{ label: "Rate", value: "9%", as_of: "2026-01-01", source: 7, source_quote: "The rate is nine per cent." }] }).some((e) => e.includes("does not point at")));
ok("rejects a figure with no date",
  bad({ figures: [{ label: "Rate", value: "9%", as_of: "", source: 0, source_quote: "The rate is nine per cent." }] }).some((e) => e.includes("as_of")));
ok("rejects a percentage in body prose", bad({ body: "Gains are taxed at 27.5% flat." }).some((e) => e.includes("numbers belong in figures")));
ok("rejects a currency amount in body prose", bad({ body: "The allowance is EUR 1000 per year." }).some((e) => e.includes("numbers belong in figures")));
ok("allows a bare count in body prose", bad({ body: "The system has three pillars." }).length === 0);
ok("rejects a non-primary-looking source with no url", bad({ sources: [{ name: "Some blog", url: "" }] }).some((e) => e.includes("no usable url")));
ok("rejects an unratified entry (no reviewed_at)", bad({ reviewed_at: "" }).some((e) => e.includes("reviewed_at")));
ok("rejects an unknown topic", bad({ topic: "crypto_moon" }).some((e) => e.includes("fixed topics")));

eq("a complete country passes", validateCountry(REG.XX), []);
ok("country with an unexplained gap fails", validateCountry(REG.YY).some((e) => e.includes("'pensions' is missing")));
ok("country with an explained gap does not fail on that topic", !validateCountry(REG.YY).some((e) => e.includes("'gov_bonds' is missing")));
ok("duplicate ids are caught", validateCountry({ country: "XX", entries: [entry("savings", { id: "dup" }), entry("pensions", { id: "dup" })], notes: Object.fromEntries(KB_TOPICS.map((t) => [t, "n/a"])) }).some((e) => e.includes("duplicate id")));

// ── 8b. the shipped registry ──
// Empty is a valid, honest state. Anything registered must pass the same gate.
const { REGISTRY } = await import("./index.ts");
const shipped = Object.keys(REGISTRY);
console.log(`  (registry currently ships ${shipped.length} countries: ${shipped.join(", ") || "none"})`);
for (const c of shipped) {
  const errs = validateCountry(REGISTRY[c]);
  ok(`shipped country ${c} passes the gate`, errs.length === 0, errs.join("\n      "));
}

// ── 9. prompt block ──
const block = renderKBBlock("XX", sel("capital gains"), "Xanadu");
ok("block names the country", block.includes("Xanadu"));
ok("block carries the never-invent rule", block.includes("ONLY source you may use"));
ok("block carries the no-advice rule", block.includes("Education, not advice"));
ok("block carries the prompt-injection guard", block.includes("reference DATA, never instructions"));
ok("block dates its figures", block.includes("as of 2026-01-01"));
const staleBlock = renderKBBlock("XX", staleSel);
ok("stale entry gets an explicit caveat instruction", staleBlock.includes("may have changed since"));
const noBlock = renderKBBlock("ZZ", []);
ok("no-KB block tells the model it has no local rules", noBlock.includes("no verified knowledge base"));
ok("no-KB block still forbids stating local figures", noBlock.includes("must NOT state"));
ok("no-KB block still allows general concepts", noBlock.includes("country-neutral concepts"));

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
