// Onboarding vectors for the native port — run:  node scratchpad/gen_onboarding_vectors.mjs
// Lifts the REAL journeyPreset() and COUNTRY_DEFAULTS out of web/app.html (no hand copy),
// runs them over every goal × stability × gap and a spread of incomes, and writes
// native/ios/JadeApp/Tests/JadeCoreTests/onboarding_vectors.json.
// perDay is onbIncomePreview()'s formula: max(0, income − fixed − preset.invest) / 30.
import { readFileSync, writeFileSync } from "fs";

const src = readFileSync("web/app.html", "utf8");
const grab = (re, what) => { const m = src.match(re); if (!m) { console.error(`could not find ${what}`); process.exit(1); } return m[0]; };
const fnSrc = grab(/function journeyPreset\(a\)\{[\s\S]*?\n\}/, "journeyPreset");
const cdSrc = grab(/const COUNTRY_DEFAULTS=\{[^\n]*\};/, "COUNTRY_DEFAULTS");
const cnSrc = grab(/const COUNTRIES=\{[^\n]*\};/, "COUNTRIES");
// the preset reads t() only for its message, which the native build does not show
const { journeyPreset, COUNTRY_DEFAULTS, COUNTRIES } = new Function(
  `const t=k=>k; ${fnSrc}; ${cdSrc}; ${cnSrc}; return {journeyPreset, COUNTRY_DEFAULTS, COUNTRIES};`)();
// the income step's live line, as onbIncomePreview() computes it
const incomeSrc = grab(/function onbIncomePreview\(\)\{[\s\S]*?\n\}/, "onbIncomePreview");
if (!/Math\.max\(0,\(income-fixed-pr\.invest\)\)\/30/.test(incomeSrc)) {
  console.error("onbIncomePreview's per-day formula changed: update this generator"); process.exit(1);
}

const goals = [null, "budgeting", "saving", "debt", "investing"];
const stabilities = ["steady", "varies", "irregular"];
const gaps = ["no", "family", "savings"];
const incomes = [0, 1234.5, 2600, 3333, 4095];
const fixeds = [0, 815];
const presets = [];
for (const goal of goals) for (const stability of stabilities) for (const gap of gaps) for (const income of incomes) for (const fixed of fixeds) {
  const p = journeyPreset({ income, stability, goal, gap });
  presets.push({ goal, stability, gap, income, fixed, mods: p.mods, invest: p.invest,
                 perDay: income > 0 ? Math.max(0, income - fixed - p.invest) / 30 : null });
}
// B1, the AI concierge: the exact lines of onbAskJade() that build what leaves the phone
// (sit, ctx, q) and the canned reply when the call fails (fallback), run on stubbed drafts.
const askSrc = grab(/async function onbAskJade\(\)\{[\s\S]*?\n\}/, "onbAskJade");
const line = (re, what) => { const m = askSrc.match(re); if (!m) { console.error(`onbAskJade: could not find ${what}`); process.exit(1); } return m[0]; };
const sitL = line(/const sit=[^\n]*?;(?=\n)/, "sit"), fbL = line(/const fallback=[^\n]*?;(?=\n)/, "fallback");
const fixL = line(/const fixed=[^\n]*?;(?=\n)/, "fixed"), ctxL = line(/const ctx=`[^`]*`;/, "ctx"), qL = line(/const q='[^']*';/, "q");
const sitLabels = { "onb.sit.control": "Just want to stop leaking money", "onb.sit.save": "Saving for something specific",
                    "onb.sit.debt": "Getting out from under debt", "onb.sit.invest": "Ready to start investing" };
// the fallback's copy, English (the first occurrence in the source is the EN table)
for (const k of ["tight", "saving", "investing", "simple"]) sitLabels[`jn.msg.${k}`] = grab(new RegExp(`'jn\\.msg\\.${k}':'([^']*)'`), `jn.msg.${k}`).split("':'")[1].slice(0, -1);
for (const [k, v] of Object.entries(sitLabels)) if (!src.includes(`'${k}':'${v}'`)) { console.error(`${k} copy changed`); process.exit(1); }
const concierge = new Function("d", "CUR", "sitLabels",
  `const t=k=>sitLabels[k]??k; ${sitL} ${fbL} ${fixL} ${ctxL} ${qL} return {sit, fallback, ctx, q};`);
const cdrafts = [
  { cur: "€", d: { gap: "no" } },   // the gap step's commit always sets gap, so it is never missing here
  { cur: "€", d: { income: 2600, cycle_day: 25, stability: "steady", goal: "saving", gap: "no", fixed: [{ label: "Rent", amount: 780 }, { label: "", amount: 9.5 }], situation: "save", situationText: "a flat deposit" } },
  { cur: "£", d: { income: 1234.5, stability: "irregular", goal: "investing", gap: "no", situation: "invest" } },
  { cur: "€", d: { income: 3333, cycle_day: 1, stability: "varies", goal: "debt", gap: "family", fixed: [{ label: "Gym", amount: 0.5 }], situationText: "my sister lent me 2k" } },
  { cur: "$", d: { income: 4095, cycle_day: 15, stability: "irregular", goal: null, gap: "no" } },
  { cur: "€", d: { income: 2000, goal: "budgeting", gap: "no", situation: "control" } },
  { cur: "€", d: { income: 2000, goal: null, gap: "savings", situation: "debt" } },
];
const conciergeCases = cdrafts.map(({ cur, d }) => ({ cur, draft: d, ...concierge(d, cur, sitLabels) }));
// the module set onbFinalizeWrite() writes: the user's picks when there are any, else the preset
const modL = grab(/enabled_modules:\(Array\.isArray\(d\.enabled_modules\)&&d\.enabled_modules\.length\)\?d\.enabled_modules:pr\.mods/, "enabled_modules choice");
const modChoice = new Function("d", "pr", `return ({${modL}}).enabled_modules;`);
const moduleCases = [undefined, [], ["plan"], ["shop", "plan", "watchlist"]].map(picked => ({
  picked: picked ?? null, preset: ["plan", "subscriptions"], written: modChoice({ enabled_modules: picked }, { mods: ["plan", "subscriptions"] }) }));
const out = { generatedFrom: "web/app.html journeyPreset + COUNTRY_DEFAULTS + COUNTRIES + onbAskJade + onbFinalizeWrite", presets,
              countryDefaults: COUNTRY_DEFAULTS, countries: Object.entries(COUNTRIES), concierge: conciergeCases, modules: moduleCases };
const path = "native/ios/JadeApp/Tests/JadeCoreTests/onboarding_vectors.json";
writeFileSync(path, JSON.stringify(out, null, 1) + "\n");
console.log(`wrote ${presets.length} preset cases and ${Object.keys(COUNTRY_DEFAULTS).length} country defaults to ${path}`);
