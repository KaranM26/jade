// ════════════════════════════════════════════════════════════
// JADE - country education knowledge base: mechanical gate
//
// Runs BEFORE a human reads a proposed entry. The refresh pipeline (agents draft,
// a human merges - see PLAN_country_education.md) pipes its output through this
// so that a figure with no source, no quote or no date is rejected without
// costing anyone attention. Also run over the shipped registry in tests, so a
// bad entry cannot reach a user even if it is merged by hand.
//
// This validates FORM, never FACT. "27.5% is the correct rate" is a human's call
// against the primary source; "this figure has a dated, quoted source" is ours.
// ════════════════════════════════════════════════════════════
import { KB_TOPICS, type KBCountry, type KBEntry, type KBTopic } from "./types.ts";

const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;
// A number carrying a unit (%, currency, "X days/years") is a FIGURE and must not
// live in prose. Bare counts ("three pillars", "2 of them") are fine in body text.
// Two patterns because units sit on either side: "27.5%" / "180 days" but also
// "EUR 1000". No trailing \b after % € $ - they are non-word characters, so a
// boundary there can never match (this silently disarmed an earlier version).
const NUMBER_IN_PROSE = [
  /\d+(?:[.,]\d+)?\s*(?:%|€|\$|(?:percent|prozent|eur|chf|usd|days?|tage|weeks?|wochen|months?|monate|years?|jahre)\b)/i,
  /(?:eur|chf|usd|€|\$)\s*\d/i,
];
const hasNumberInProse = (s: string) => NUMBER_IN_PROSE.some((re) => re.test(s));

export function validateEntry(e: KBEntry): string[] {
  const errs: string[] = [];
  const at = (m: string) => errs.push(`${e?.id || "(no id)"}: ${m}`);

  if (!e || typeof e !== "object") return ["(not an object)"];
  if (!e.id) at("missing id");
  if (!/^[a-z]{2}\.[a-z0-9_.]+$/.test(e.id || "")) at("id must look like 'at.capital_gains.securities'");
  if (!e.country || !/^[A-Z]{2}$/.test(e.country)) at("country must be an uppercase ISO-3166-1 alpha-2 code");
  if (!KB_TOPICS.includes(e.topic as KBTopic)) at(`topic '${e.topic}' is not one of the ${KB_TOPICS.length} fixed topics`);
  if (!e.title?.trim()) at("missing title");

  if (!e.body?.trim()) at("missing body");
  else if (hasNumberInProse(e.body)) at("body contains a number with a unit - numbers belong in figures[]");

  if (!ISO_DATE.test(e.as_of || "")) at("as_of must be an ISO date (YYYY-MM-DD)");
  if (!ISO_DATE.test(e.reviewed_at || "")) at("reviewed_at must be an ISO date (YYYY-MM-DD) - an unratified entry does not ship");
  if (!(typeof e.review_every_days === "number" && e.review_every_days > 0)) at("review_every_days must be a positive number");

  if (!Array.isArray(e.sources) || !e.sources.length) at("needs at least one primary source");
  else {
    e.sources.forEach((s, i) => {
      if (!s?.name?.trim()) at(`sources[${i}] has no name`);
      if (!/^https?:\/\/\S+$/.test(s?.url || "")) at(`sources[${i}] has no usable url`);
    });
  }

  if (!Array.isArray(e.figures)) at("figures must be an array (use [] if the entry has no numbers)");
  else {
    e.figures.forEach((f, i) => {
      const w = (m: string) => at(`figures[${i}] (${f?.label || "unlabelled"}) ${m}`);
      if (!f?.label?.trim()) w("has no label");
      if (!f?.value?.toString().trim()) w("has no value");
      if (!ISO_DATE.test(f?.as_of || "")) w("has no ISO as_of date");
      if (!(typeof f?.source === "number" && e.sources?.[f.source])) w("does not point at one of this entry's sources");
      // the gate that makes agent drafting safe
      if (!f?.source_quote?.trim()) w("has no source_quote - an unquoted figure is not verifiable and never ships");
      else if (f.source_quote.trim().length < 12) w("source_quote is too short to be a real quotation");
    });
  }
  return errs;
}

// A country ships only when every one of the fixed topics is either present or
// explicitly explained in `notes` - so a gap is a decision on the record.
export function validateCountry(kb: KBCountry): string[] {
  const errs: string[] = [];
  if (!kb?.country || !/^[A-Z]{2}$/.test(kb.country)) errs.push("country must be an uppercase ISO-3166-1 alpha-2 code");
  if (!Array.isArray(kb?.entries) || !kb.entries.length) errs.push(`${kb?.country}: has no entries`);

  const seen = new Set<string>();
  for (const e of kb?.entries ?? []) {
    if (seen.has(e.id)) errs.push(`${e.id}: duplicate id`);
    seen.add(e.id);
    if (e.country !== kb.country) errs.push(`${e.id}: country '${e.country}' does not match its file (${kb.country})`);
    errs.push(...validateEntry(e));
  }

  for (const t of KB_TOPICS) {
    const present = (kb?.entries ?? []).some((e) => e.topic === t);
    const explained = !!(kb?.notes ?? {})[t]?.trim();
    if (!present && !explained) errs.push(`${kb?.country}: topic '${t}' is missing and has no note explaining why`);
  }
  return errs;
}
