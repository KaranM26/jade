#!/usr/bin/env node
// History — golden vectors for the native "Where it goes" card.
//
// Same method as gen_hero_vectors.mjs: the REAL functions out of web/app.html,
// never a reimplementation. usualCats()/cycleCatDaily() are extracted by name;
// the slice-and-verdict lines live inline in renderHistory(), so they are
// lifted VERBATIM between two markers — if either marker moves, this throws
// instead of drifting quietly in Swift.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/history_vectors.json
// Usage:  node scratchpad/gen_history_vectors.mjs [path/to/app.html]
process.env.TZ = 'UTC';

import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const APP = process.argv[2] || 'web/app.html';
const src = readFileSync(APP, 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(js);
  if (!m) throw new Error(`could not find ${name} in ${APP}`);
  let i = m.index + m[0].length - 1;
  while (js[i] !== '{' && js[i] !== '[') i++;
  const open = js[i], close = open === '{' ? '}' : ']';
  let depth = 0;
  for (; i < js.length; i++) {
    if (js[i] === open) depth++;
    else if (js[i] === close) { depth--; if (!depth) break; }
  }
  return js.slice(m.index, i + 1).replace(/^\n/, '') + (js.slice(m.index, m.index + 6).includes('const') ? ';' : '');
}

// The inline block: from the donut cycle pick to just before the bar scale.
const body = extract('renderHistory');
const from = body.indexOf('  const dcid=');
const to = body.indexOf('  // ONE scale across every row');
if (from < 0 || to < 0) throw new Error('renderHistory() markers moved — re-check the lifted block');
const WHERE_SRC = body.slice(from, to);

const PIECES = ['CATS', 'FIXED_CAT', 'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'getCycleTotals',
  'fixedExpensesList', 'buildB', 'getAllCats', 'chartCats', 'chartsFixedOn', 'cycleCatDaily', 'usualCats']
  .map(extract).join('\n');

function run(s, dcid) {
  const nowISO = s.today + 'T12:00:00Z';
  const ctx = vm.createContext({
    console,
    today: new Date(nowISO), todayStr: s.today,
    Date: class extends Date {
      constructor(...a) { super(...(a.length ? a : [nowISO])); }
      static now() { return Date.parse(nowISO); }
    },
    // t() echoes its key and vars, so the vector records WHICH sentence and
    // WITH WHAT — the Swift side owns the English.
    t: (k, v) => v ? `${k}|${JSON.stringify(v)}` : k,
    esc: (x) => String(x), catLabel: (cfg) => cfg ? cfg.label : '', catIcon: () => '',
    CUR: '€', isDark: false, S: { donutCycle: dcid }, DONUT_SLICES: null,
    P: s.profile, TX: s.tx, INC: [], CUSTOM_CATS: s.custom || [], DEMO: false,
    nameLoc: () => 'en-AT',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
  });
  vm.runInContext(PIECES + `
    var B = buildB();
    var CYCLES = computeCycles();
    var isDark = false;
    ${WHERE_SRC}
    globalThis.__out = {
      dcid,
      slices: donutSlices.map(x => ({ key: x.key, keys: x.keys || null, label: x.label, total: x.total, usual: usualFor(x) })),
      dTotal,
      usual: uCats,
      note: devNote.replace(/<[^>]*>/g, ''),
    };`, ctx);
  return ctx.__out;
}

const tx = (date, amount, category = 'groceries', merchant = 'BILLA', extra = {}) =>
  ({ id: `${date}-${amount}-${category}`, date, amount, category, merchant, ...extra });
const P = (o = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, currency: 'EUR',
  fixed_expenses: [{ label: 'Rent', amount: 780 }], ...o });
// three prior cycles (Jun, Jul, Aug) with the same pattern, so "usual" is knowable
const steady = (extra = []) => ['06', '07', '08'].flatMap(m => [
  tx(`2026-${m}-02`, 60), tx(`2026-${m}-05`, 40, 'eating_out', 'Cafe'), tx(`2026-${m}-03`, 11, 'subscriptions', 'Spotify'),
  tx(`2026-${m}-20`, 80),
]).concat(extra);

const SCENARIOS = [
  { name: 'moreThanUsual', why: 'groceries well above what the last three cycles had by day 10',
    today: '2026-09-10', profile: P(), dcids: ['c4', 'c3'],
    tx: steady([tx('2026-09-02', 150), tx('2026-09-05', 40, 'eating_out', 'Cafe'), tx('2026-09-03', 11, 'subscriptions', 'Spotify')]) },

  { name: 'steady', why: 'every category within threshold → the steady sentence',
    today: '2026-09-10', profile: P(), dcids: ['c4'],
    tx: steady([tx('2026-09-02', 64), tx('2026-09-05', 40, 'eating_out', 'Cafe'), tx('2026-09-03', 11, 'subscriptions', 'Spotify')]) },

  { name: 'thresholdEdge', why: 'a diff of exactly 12 crosses max(12, 12% of usual); 11.99 would not',
    today: '2026-09-10', profile: P(), dcids: ['c4'],
    tx: steady([tx('2026-09-02', 60), tx('2026-09-05', 52, 'eating_out', 'Cafe')]) },

  { name: 'lessThanUsual', why: 'spending less than usual is the other sentence',
    today: '2026-09-25', profile: P(), dcids: ['c4'],
    tx: steady([tx('2026-09-02', 20), tx('2026-09-05', 40, 'eating_out', 'Cafe')]) },

  { name: 'noHistory', why: 'no prior cycle has data → usual is null and no sentence at all',
    today: '2026-09-10', profile: P(), dcids: ['c4'], tx: [tx('2026-09-02', 60)] },

  { name: 'smallMerge', why: 'two categories under 3% merge into "Smaller categories" with their keys',
    today: '2026-09-28', profile: P(), dcids: ['c4'],
    tx: [tx('2026-09-02', 900), tx('2026-09-03', 12, 'gaming', 'Steam'), tx('2026-09-04', 9, 'gifting', 'Flowers'),
         tx('2026-09-05', 300, 'travel', 'OEBB')] },

  { name: 'singleSmall', why: 'ONE small category is not merged — a merge of one would hide a name for nothing',
    today: '2026-09-28', profile: P(), dcids: ['c4'],
    tx: [tx('2026-09-02', 900), tx('2026-09-03', 12, 'gaming', 'Steam'), tx('2026-09-05', 300, 'travel', 'OEBB')] },

  { name: 'blended', why: 'Fixed costs is a slice with no usual (it is not in cc_transactions)',
    today: '2026-09-10', profile: P({ charts_include_fixed: true }), dcids: ['c4'],
    tx: steady([tx('2026-09-02', 70)]) },

  { name: 'shortCycleClamp', why: 'a 28-day February read at day 30 clamps to its last day',
    today: '2026-03-30', profile: P(), dcids: ['c4'],
    tx: [tx('2025-12-02', 50), tx('2026-01-28', 30), tx('2026-02-27', 40), tx('2026-03-02', 90)] },

  { name: 'customAndExcluded', why: 'a custom category gets a usual; an excluded row counts in neither',
    today: '2026-09-15', profile: P(), custom: [{ key: 'kids', label: 'Kids' }], dcids: ['c4'],
    tx: steady([tx('2026-07-04', 30, 'kids', 'Toys'), tx('2026-08-04', 30, 'kids', 'Toys'), tx('2026-09-04', 75, 'kids', 'Toys'),
                tx('2026-09-06', 500, 'groceries', 'Transfer', { excluded: true })]) },
];

const out = SCENARIOS.map(s => ({ name: s.name, why: s.why, today: s.today, profile: s.profile, tx: s.tx,
  custom: s.custom || null, cases: s.dcids.map(d => run(s, d)) }));
const dest = 'native/ios/JadeApp/Tests/JadeCoreTests/history_vectors.json';
writeFileSync(dest, JSON.stringify(out, null, 2) + '\n');
console.log(`wrote ${out.length} scenarios → ${dest}`);
for (const s of out) for (const c of s.cases)
  console.log(`# ${s.name}/${c.dcid}: ${c.slices.map(x => `${x.label} ${x.total}${x.usual == null ? '' : ' (usual ' + x.usual + ')'}`).join(', ')} || ${c.note}`);
