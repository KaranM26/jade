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
const out = { generatedFrom: "web/app.html journeyPreset + COUNTRY_DEFAULTS + COUNTRIES", presets,
              countryDefaults: COUNTRY_DEFAULTS, countries: Object.entries(COUNTRIES) };
const path = "native/ios/JadeApp/Tests/JadeCoreTests/onboarding_vectors.json";
writeFileSync(path, JSON.stringify(out, null, 1) + "\n");
console.log(`wrote ${presets.length} preset cases and ${Object.keys(COUNTRY_DEFAULTS).length} country defaults to ${path}`);
