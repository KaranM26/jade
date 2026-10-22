#!/usr/bin/env node
// History charts (E1) — golden vectors for the native port.
//
// Same method as gen_history_vectors.mjs: the REAL functions out of web/app.html.
// bucketSpending / bucketRange are extracted by name; the income-vs-spending, compare-
// categories and range-average lines live inline in renderHistory() and the period
// totals inline in openPeriodDetail(), so those are lifted VERBATIM between markers —
// if a marker moves, this throws instead of drifting quietly in Swift.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/history_charts_vectors.json
// Usage:  node scratchpad/gen_history_charts_vectors.mjs
process.env.TZ = 'UTC';

import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(js);
  if (!m) throw new Error(`could not find ${name}`);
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
function between(body, a, b, what) {
  const from = body.indexOf(a), to = body.indexOf(b, from + 1);
  if (from < 0 || to < 0) throw new Error(`markers moved: ${what}`);
  return body.slice(from, to);
}

const RH = extract('renderHistory');
const CYCLE_SERIES = between(RH, '  const labels=[],spent=[];', '  // "Where it goes" donut', 'labels/spent');
const INCOME = between(RH, '  const savings=[],incomeArr=[];', '  // per-cycle category matrix', 'income vs spending');
const COMPARE = between(RH, '  // per-cycle category matrix', '  // burn rate', 'compare categories');
const RG_AVG = between(RH, '  const rgAvg=', '  document.getElementById', 'range average');
const OUTFLOW = RH.match(/  const outflow=[^\n]*\n/)[0];
const PD = extract('openPeriodDetail');
const PERIOD = between(PD, '  const inR=', '  const row=', 'period detail');

const PIECES = ['CATS', 'FIXED_CAT', 'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'getCycleTotals', 'getIncomeTotals',
  'fixedExpensesList', 'buildB', 'getAllCats', 'chartCats', 'chartsFixedOn', 'bucketSpending', 'bucketRange']
  .map(extract).join('\n');

function run(s) {
  const nowISO = s.today + 'T12:00:00Z';
  const ctx = vm.createContext({
    console,
    today: new Date(nowISO), todayStr: s.today,
    Date: class extends Date {
      constructor(...a) { super(...(a.length ? a : [nowISO])); }
      static now() { return Date.parse(nowISO); }
    },
    // t() echoes its key and vars: the vector records WHICH sentence and WITH WHAT
    t: (k, v) => v ? `${k}|${JSON.stringify(v)}` : k,
    esc: (x) => String(x), catLabel: (cfg) => cfg ? cfg.label : '', catIcon: () => '',
    CUR: '€', S: { histRange: 'month' }, CMP_KEYS: [],
    P: s.profile, TX: s.tx, INC: s.inc || [], CUSTOM_CATS: s.custom || [], DEMO: false,
    nameLoc: () => 'en-AT',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
  });
  vm.runInContext(PIECES + `
    var B = buildB();
    var CYCLES = computeCycles();
    var CMP_KEYS = [];
    var out = { ranges: {} };
    for (const range of ['week', 'month', '6m', 'year']) {
      const rg = bucketSpending(range);
      const rgTotal = rg.totals.reduce((a, b) => a + b, 0);
      S.histRange = range;
      ${RG_AVG}
      const buckets = rg.totals.map((total, idx) => {
        const r = bucketRange(range, idx);
        ${PERIOD}
        return { short: rg.labels[idx], total, start: r.startStr, end: r.endStr, label: r.label,
                 expenses: exp.map(t => t.id), incomes: inc.map(e => e.id), spent, recv };
      });
      out.ranges[range] = { total: rgTotal, verdict: rgVerdict.replace(/<[^>]*>/g, ''), buckets };
    }
    ${CYCLE_SERIES}
    ${INCOME}
    ${COMPARE}
    ${OUTFLOW}
    out.cycles = { labels, spent, income: incomeArr, outflow, saved: savings.map(s => s.saved), totalSaved, savedCount: savedDone.length };
    out.compare = { keys: topCatKeys, hidden: topCatKeys.filter(k => S.cmpHidden[k]),
                    series: topCatKeys.map(k => perCycle.map(c => c[k] ? Math.round(c[k].total) : 0)),
                    verdict: cmpVerdict.replace(/<[^>]*>/g, '') };
    globalThis.__out = out;`, ctx);
  return ctx.__out;
}

let n = 0;
const tx = (date, amount, category = 'groceries', merchant = 'BILLA', extra = {}) => ({ id: `t${++n}`, date, amount, category, merchant, ...extra });
const inc = (date, amount, label = 'Salary', extra = {}) => ({ id: `i${++n}`, date, amount, label, ...extra });
const profile = (extra = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, fixed_expenses: [{ label: 'Rent', amount: 780 }], ...extra });

// four monthly cycles of steady life, plus noise that every chart must treat the same way
const life = (months, scale = 1) => months.flatMap((m, i) => [
  tx(`${m}-02`, 60 * scale + i * 10, 'groceries', 'BILLA'),
  tx(`${m}-05`, 45 * scale, 'eating_out', 'Cafe Central'),
  tx(`${m}-09`, 30 + i * 25, 'shopping', 'Zara'),
  tx(`${m}-12`, 10.99, 'subscriptions', 'Spotify'),
  tx(`${m}-20`, 22.5, 'travel', 'OEBB'),
  tx(`${m}-21`, 500, 'other', 'Transfer to savings', { excluded: true }),
]);
const salaries = (months, amt = 2600) => months.map(m => inc(`${m}-01`, amt));
const M4 = ['2026-07', '2026-08', '2026-09', '2026-10'];

const scenarios = [
  { name: 'steady', today: '2026-10-22', profile: profile(), tx: life(M4), inc: salaries(M4) },
  { name: 'blendedFixed', today: '2026-10-22', profile: profile({ charts_include_fixed: true }), tx: life(M4), inc: salaries(M4) },
  { name: 'shortCycles', today: '2026-10-22', profile: profile({ income: 900 }), tx: life(M4, 4), inc: salaries(M4, 900) },
  { name: 'cycleDay15', today: '2026-10-03', profile: profile({ cycle_day: 15 }),
    tx: [...life(['2026-06', '2026-07', '2026-08', '2026-09']), tx('2026-10-02', 12, 'gaming', 'Steam')],
    inc: [...salaries(['2026-06', '2026-07', '2026-08', '2026-09']), inc('2026-09-30', 40, 'Refund', { excluded: true })] },
  { name: 'yearWrap', today: '2026-02-03', profile: profile(),
    tx: [...life(['2025-11', '2025-12', '2026-01']), tx('2026-02-01', 19.9, 'gifting', 'Thalia'), tx('2025-03-15', 70, 'fitness', 'McFit')],
    inc: salaries(['2025-11', '2025-12', '2026-01', '2026-02']) },
  { name: 'customAndTies', today: '2026-10-22', profile: profile(), custom: [{ key: 'pets', label: 'Pets', color: '#123456' }],
    tx: [...life(M4), tx('2026-09-14', 41, 'pets', 'Fressnapf'), tx('2026-10-14', 41, 'pets', 'Fressnapf'), tx('2026-10-21', 0.4, 'gaming', 'Steam')],
    inc: salaries(M4) },
  // a move inside the 8% band: €15 on €200 is "holding steady"; at 5% it would read as a rise
  { name: 'nearThreshold', today: '2026-10-22', profile: profile(),
    tx: [['2026-07', 200], ['2026-08', 200], ['2026-09', 215], ['2026-10', 100]].map(([m, a]) => tx(`${m}-03`, a, 'groceries', 'BILLA')),
    inc: salaries(M4) },
  { name: 'empty', today: '2026-10-22', profile: profile(), tx: [], inc: [] },
];

const out = scenarios.map(s => ({ ...s, expect: run(s) }));
const path = 'native/ios/JadeApp/Tests/JadeCoreTests/history_charts_vectors.json';
writeFileSync(path, JSON.stringify({ generatedFrom: 'web/app.html bucketSpending + bucketRange + renderHistory/openPeriodDetail inline blocks', scenarios: out }, null, 1) + '\n');
console.log(`wrote ${out.length} scenarios to ${path}`);
for (const s of out) {
  const e = s.expect;
  console.log(`  ${s.name.padEnd(14)} month €${e.ranges.month.total} · ${e.ranges.month.verdict} · year ${e.ranges.year.buckets.map(b => b.short + ':' + b.total).join(' ')}`);
  console.log(`      cycles ${JSON.stringify(e.cycles.labels)} spent ${JSON.stringify(e.cycles.spent)} income ${JSON.stringify(e.cycles.income)} outflow ${JSON.stringify(e.cycles.outflow)} saved ${JSON.stringify(e.cycles.saved)} total ${e.cycles.totalSaved}`);
  console.log(`      compare ${JSON.stringify(e.compare.keys)} hidden ${JSON.stringify(e.compare.hidden)} · ${e.compare.verdict}`);
}
