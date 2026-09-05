// ════════════════════════════════════════════════════════════
// JADE - country education knowledge base: registry
//
// One file per country (at.ts, de.ts, ch.ts ...), registered here. A country
// appears below ONLY after every figure in it has been checked against a primary
// source and merged by a human - see PLAN_country_education.md.
//
// Empty is a valid, honest state: with no country registered, selectKB() returns
// [] everywhere and the model is told it has no verified local rules, which is
// true. Never register a country to "get something shipping".
// ════════════════════════════════════════════════════════════
import type { KBRegistry } from "./types.ts";

export const REGISTRY: KBRegistry = {
  // AT: pending first refresh-pipeline run + Karan's merge (PLAN step 2).
};

export * from "./types.ts";
