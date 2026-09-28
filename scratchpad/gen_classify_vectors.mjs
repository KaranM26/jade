#!/usr/bin/env node
// Native port vectors — the transaction classifier.
//
// Same method as gen_hero_vectors.mjs, and for the same reason: the Swift port
// must be checked against the REAL functions out of web/app.html, never a
// reimplementation. A reimplementation that agrees with itself proves nothing.
//
// Lifts: cleanMerchant, merchantRules, kwMatch, classify, KEYWORD_MAP, MCC_MAP,
// mccToCat, txDupKey.
//
// The crowd dictionary (`mdictGet`) is deliberately NOT ported. It needs the
// `merchant-dict` edge function plus a local cache built up over time — neither
// of which a vector-driven Swift port can reproduce offline. Here it is stubbed
// to always return null, so step 2 of classify() never fires; the Swift
// `Classifier` takes an optional `crowd: (String) -> String?` closure that
// defaults to always-nil, so the seam exists without pretending the dictionary
// is ported too.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/classify_vectors.json
// Usage:  node scratchpad/gen_classify_vectors.mjs [path/to/app.html]
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const APP = process.argv[2] || 'web/app.html';
const src = readFileSync(APP, 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

// Brace-matched from the opener so nested braces cannot truncate the body.
// Works for `function name(...){...}` AND `const NAME={...}` alike — both are
// balanced on `{`/`}`, and KEYWORD_MAP / MCC_MAP hold only string arrays inside,
// which never introduce a brace of their own.
function extractFn(name, from = js) {
  const re = new RegExp(`(?:^|\\n)(?:const|function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(from);
  if (!m) throw new Error(`could not find ${name} in ${APP}`);
  const open = from.indexOf('{', m.index + m[0].length - 1);
  let depth = 0, i = open;
  for (; i < from.length; i++) {
    if (from[i] === '{') depth++;
    else if (from[i] === '}') { depth--; if (!depth) break; }
  }
  return from.slice(m.index, i + 1).replace(/^\n/, '');
}

const PIECES = ['cleanMerchant', 'merchantRules', 'kwMatch', 'classify', 'mccToCat', 'txDupKey']
  .map(n => extractFn(n)).join('\n');
const KEYWORD_MAP_SRC = extractFn('KEYWORD_MAP');
const MCC_MAP_SRC = extractFn('MCC_MAP');

// ── the harness ───────────────────────────────────────────────────────────
// Every global classify()/mccToCat()/txDupKey() reach for, and nothing else.
function run(scenario) {
  const ctx = vm.createContext({
    console,
    P: { merchant_rules: Object.fromEntries(scenario.rules || []) },
    CUSTOM_CATS: scenario.customCats || [],
    // crowd dictionary is deliberately not ported — see file header
    mdictGet: () => null,
  });
  vm.runInContext(KEYWORD_MAP_SRC + '\n' + MCC_MAP_SRC + '\n' + PIECES + `
    globalThis.__out = {
      cleaned: cleanMerchant(${JSON.stringify(scenario.merchant)}),
      category: classify(${JSON.stringify(scenario.merchant)}),
      mccCategory: mccToCat(${JSON.stringify(scenario.mcc === undefined ? null : scenario.mcc)}),
      dupKey: txDupKey(${JSON.stringify(scenario.date)}, ${JSON.stringify(scenario.dupAmountRaw !== undefined ? scenario.dupAmountRaw : scenario.amount)}, ${JSON.stringify(scenario.dupMerchant !== undefined ? scenario.dupMerchant : scenario.merchant)}),
    };
    globalThis.__out.combined = globalThis.__out.mccCategory || globalThis.__out.category;
  `, ctx);
  return ctx.__out;
}

// ── scenarios ─────────────────────────────────────────────────────────────
// Each one exists to pin a specific branch, named in `why`. `amount` is the
// numeric value the Swift side is handed (Classifier.dupKey takes a Double);
// `dupAmountRaw`, when present, is what the REAL js is fed instead, for cases
// that exercise JS's string coercion — a path the Swift API's Double signature
// cannot take, so only the resulting "0.00" needs to travel across.
const S = (o) => ({ merchant: 'M', mcc: null, rules: [], customCats: [],
                    date: '2026-01-15', amount: 42.5, ...o });

const SCENARIOS = [
  S({ name: 'wordBoundaryBetriebskosten', why: '"bet" (gambling) must not fire inside "Betriebskosten"',
    merchant: 'Betriebskosten' }),
  S({ name: 'wordBoundaryRisottoHaus', why: '"otto" (eating_out) must not fire inside "Risotto Haus"',
    merchant: 'Risotto Haus' }),
  S({ name: 'mcdonalds1234', why: 'a long keyword keeps plain substring behaviour, and digits get stripped first',
    merchant: 'McDonalds 1234' }),
  S({ name: 'dmDrogerie', why: 'the short "dm" keyword matches at a real word boundary',
    merchant: 'DM Drogerie' }),
  S({ name: 'adamMueller', why: 'a personal name must not misfire on the short "dm" keyword',
    merchant: 'Adam Müller' }),
  S({ name: 'ottoVersand', why: '"otto" (eating_out) at a genuine word boundary — the positive half of the risotto trap',
    merchant: 'Otto Versand' }),
  S({ name: 'lotto', why: '"otto" must not fire inside "Lotto" (which is itself not a gambling keyword here)',
    merchant: 'Lotto' }),
  S({ name: 'cafeZentral', why: 'diacritics and a card reference number both survive cleanMerchant correctly',
    merchant: 'Café Zentral 0815' }),
  S({ name: 'billaDankt1234Wien', why: 'two card references for the same merchant must clean to the same key',
    merchant: 'BILLA DANKT 1234 WIEN' }),
  S({ name: 'billaDankt5678Wien', why: 'the other card reference — cleaned key must match billaDankt1234Wien',
    merchant: 'BILLA DANKT 5678 WIEN' }),
  S({ name: 'sparShort', why: 'a bare short numeric suffix must not survive into the cleaned key',
    merchant: 'SPAR 5' }),
  S({ name: 'muellerAndSohn', why: 'ampersand and diacritic both survive cleanMerchant; "müller" (shopping) still matches',
    merchant: 'Müller & Sohn' }),
  S({ name: 'ikea', why: 'a plain built-in keyword, no boundary subtlety',
    merchant: 'IKEA' }),
  S({ name: 'rulesLongestFirst', why: 'two rules where the shorter is a prefix of the longer — longest must win',
    merchant: 'Spar Bank Gebühr', rules: [['spar', 'groceries'], ['spar bank', 'subscriptions']] }),
  S({ name: 'ruleBeatsKeywordMap', why: 'a merchant rule on a cleaned key overrides the built-in keyword map entirely',
    merchant: 'Netflix', rules: [['netflix', 'gifting']] }),
  S({ name: 'customCategoryBeatsKeywordMap', why: 'custom categories are checked before the built-in keyword map',
    merchant: 'Sushi Place', customCats: [{ key: 'custom_treats', keywords: ['sushi'] }] }),
  S({ name: 'customCategoryLosesToRule', why: 'a merchant rule still outranks a custom category',
    merchant: 'Sushi Place', rules: [['sushi place', 'subscriptions']],
    customCats: [{ key: 'custom_treats', keywords: ['sushi'] }] }),
  S({ name: 'mccGroceriesUnknownMerchant', why: 'MCC 5411 resolves groceries even when the merchant name gives no clue',
    merchant: 'Unknown', mcc: '5411' }),
  S({ name: 'mccNumberNoPad', why: 'a numeric (not string) MCC still goes through String()+padStart, and 811 -> "0811" matches nothing',
    merchant: 'Unknown', mcc: 811 }),
  S({ name: 'mccGambling', why: 'MCC 7995 resolves gambling',
    merchant: 'Unknown', mcc: '7995' }),
  S({ name: 'mccNull', why: 'a null MCC resolves to no category at all, not "other"',
    merchant: 'Unknown', mcc: null }),
  S({ name: 'mccAndMerchantAgree', why: 'the combined figure the app actually uses: mccToCat(mcc) || classify(merchant)',
    merchant: 'Billa Dankt 12', mcc: '5411' }),
  S({ name: 'mccWinsOverWeakerMerchantGuess', why: 'when the merchant gives no category, MCC still carries the combined result',
    merchant: 'Zahlung XY', mcc: '5811' }),
  S({ name: 'emptyMerchant', why: 'an empty merchant cleans to "" and classifies as other',
    merchant: '' }),
  S({ name: 'whitespaceMerchant', why: 'a whitespace-only merchant also cleans to ""',
    merchant: '   ' }),
  S({ name: 'digitsOnlyMerchant', why: 'a merchant that is only digits strips to "" and classifies as other',
    merchant: '12345' }),
  S({ name: 'dupKeyAbsAmountNegative', why: 'the sign of the amount must not change the duplicate key',
    merchant: 'Billa Dankt', amount: -12.5, date: '2026-02-01' }),
  S({ name: 'dupKeyAbsAmountPositive', why: 'the positive twin of dupKeyAbsAmountNegative — same key expected',
    merchant: 'Billa Dankt', amount: 12.50, date: '2026-02-01' }),
  S({ name: 'dupKeyMerchantNormalises', why: 'leading/trailing space and doubled internal space collapse before the key is built',
    merchant: 'Billa Dankt', dupMerchant: '  Billa   Dankt ', amount: 12.5, date: '2026-02-01' }),
  S({ name: 'dupKeyNonNumericAmountCoercesToZero', why: 'the JS +amount||0 path — Swift only needs the numeric side, which is 0 -> "0.00"',
    merchant: 'Billa Dankt', amount: 0, dupAmountRaw: 'abc', date: '2026-02-01' }),

  // ── keyword-map coverage: one for every built-in category, so a category
  //    dropped or reordered in the Swift copy fails a vector, not just a review
  S({ name: 'travelKeyword', why: 'travel category via the built-in keyword map',
    merchant: 'Ryanair Flight' }),
  S({ name: 'fitnessKeyword', why: 'fitness category — two keywords ("fitness" and "gym") both fire, same result either way',
    merchant: 'Fitness First Gym' }),
  S({ name: 'gamingKeyword', why: 'gaming category via the built-in keyword map',
    merchant: 'Steam Game Purchase' }),
  S({ name: 'giftingKeyword', why: 'gifting category via the built-in keyword map',
    merchant: 'Flowers Shop' }),
  S({ name: 'subscriptionsKeyword', why: 'subscriptions category via the built-in keyword map',
    merchant: 'Spotify Premium' }),
  S({ name: 'keywordMapInsertionOrderTiebreak', why: 'a merchant matching two categories at once resolves to whichever KEYWORD_MAP entry the JS visits first (gambling before gifting) — order matters',
    merchant: 'Gift Card Casino' }),

  // ── MCC coverage beyond the four called out explicitly ─────────────────
  S({ name: 'mccShopping', why: 'MCC 5732 resolves shopping',
    merchant: 'Unknown', mcc: '5732' }),
  S({ name: 'mccFitness', why: 'MCC 7997 resolves fitness',
    merchant: 'Unknown', mcc: '7997' }),
  S({ name: 'mccSubscriptions', why: 'MCC 4814 resolves subscriptions',
    merchant: 'Unknown', mcc: '4814' }),
  S({ name: 'mccGaming', why: 'MCC 5816 resolves gaming',
    merchant: 'Unknown', mcc: '5816' }),
];

const vectors = SCENARIOS.map(s => ({ name: s.name, why: s.why, input: {
  merchant: s.merchant, mcc: s.mcc, rules: s.rules, customCats: s.customCats,
  date: s.date, amount: s.amount,
}, expected: run(s) }));

// KEYWORD_MAP / MCC_MAP themselves are vectors too: `classify()` and `mccToCat()`
// iterate Object.entries() in insertion order (first match wins across keys with
// overlapping keywords), so a Swift copy that reorders the table silently changes
// which category wins a tie. Ordered arrays of pairs, not objects, so the order
// survives JSON round-trip and the test can assert it directly.
const maps = (() => {
  const ctx = vm.createContext({});
  vm.runInContext(KEYWORD_MAP_SRC + '\n' + MCC_MAP_SRC + `
    globalThis.__maps = {
      keywordMap: Object.entries(KEYWORD_MAP),
      mccMap: Object.entries(MCC_MAP),
    };`, ctx);
  return ctx.__maps;
})();

const out = 'native/ios/JadeApp/Tests/JadeCoreTests/classify_vectors.json';
writeFileSync(out, JSON.stringify({
  generated_from: APP,
  note: 'Generated by scratchpad/gen_classify_vectors.mjs from the REAL functions in web/app.html. Do not hand-edit. The crowd dictionary (mdictGet) is stubbed to always return null — see the generator header.',
  keywordMap: maps.keywordMap,
  mccMap: maps.mccMap,
  vectors,
}, null, 2) + '\n');
console.log(`wrote ${out} — ${vectors.length} scenarios`);
for (const v of vectors) console.log(`  ${v.name.padEnd(36)} cleaned="${v.expected.cleaned}" category=${v.expected.category} mcc=${v.expected.mccCategory} combined=${v.expected.combined} dupKey=${v.expected.dupKey}`);
