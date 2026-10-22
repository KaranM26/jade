#!/usr/bin/env node
// Overview pace (D5) — golden vectors for the native port.
//
// Same method as gen_history_charts_vectors.mjs: the REAL cycleRail, cycleDailyTotals,
// typicalCurve, usualByNow and paceCardHtml out of web/app.html, run in a vm. The two
// HTML-returning functions are read back out of their markup (bar classes + heights, the
// today marker, the pace card's sentence keys and figures), so a change to either
// function's arithmetic changes the vectors.
//
// Every scenario keeps amounts POSITIVE: the web abs()es each row, native sums signed
// (money back nets out). With no negative rows the two agree; the signed case is a
// native-only test in PaceTests.swift.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/pace_vectors.json
// Usage:  node scratchpad/gen_pace_vectors.mjs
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

const PIECES = ['CATS', 'FIXED_CAT', 'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'fixedExpensesList', 'buildB',
  'getAllCats', 'cycleRail', 'cycleDailyTotals', 'typicalCurve', 'usualByNow', 'paceCardHtml']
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
    t: (k, v) => v ? `${k}|${JSON.stringify(v)}` : k,
    esc: (x) => String(x), fmtDate: (x) => x, drawOnCls: () => '',
    CUR: '€', P: s.profile, TX: s.tx, INC: [], CUSTOM_CATS: [], DEMO: false,
    nameLoc: () => 'en-AT',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
  });
  vm.runInContext(PIECES + `
    var B = buildB();
    var CYCLES = computeCycles();
    const d = cycleDaysInfo('c4');
    globalThis.__out = { days: { total: d.total, passed: d.passed, start: d.startStr, end: d.endStr },
      daily: cycleDailyTotals(CYCLES.c4), typical: typicalCurve(), usual: usualByNow(d),
      rail: cycleRail(d), pace: paceCardHtml(d, 'c4') };`, ctx);
  const o = ctx.__out;
  // rail markup → bars + marker
  const bars = [...o.rail.matchAll(/<i class="([a-z]*)" style="height:(\d+)%"><\/i>/g)].map(m => ({ cls: m[1] || 'none', h: +m[2] }));
  const mark = o.rail.match(/class="rm-b" style="left:([\d.]+)%"/);
  const rail = o.rail ? { bars, todayLeft: mark ? mark[1] : null } : null;
  // pace markup → sentence keys + figures
  let pace = null;
  if (o.pace) {
    const tx = (cls) => o.pace.match(new RegExp(`class="${cls}"[^>]*>([^<]*)<`))[1];
    const vals = [...o.pace.matchAll(/class="pace-val[^"]*"[^>]*>([^<]*)</g)].map(m => m[1]);
    pace = { title: tx('pace-title'), sub: tx('pace-sub'), now: vals[0], usual: vals[1], projected: tx('pace-proj'),
             // the plotted points, so the drawing is checked as well as the words
             act: o.pace.match(/<path d="([^"]*)" fill="none" style="stroke:[^"]*" stroke-width="2.6"/)[1],
             usualPath: o.pace.match(/<path d="([^"]*)" fill="none" style="stroke:var\(--ink-2\)"/)[1] };
  }
  return { days: o.days, daily: o.daily, typical: o.typical, usual: o.usual, rail, pace };
}

let n = 0;
const tx = (date, amount, category = 'groceries', merchant = 'BILLA', extra = {}) => ({ id: `t${++n}`, date, amount, category, merchant, ...extra });
const profile = (extra = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, fixed_expenses: [{ label: 'Rent', amount: 780 }], ...extra });

// a steady month: groceries weekly, a coffee habit, subscriptions on day 3, one transfer that must never count
const month = (m, len, scale = 1) => [
  ...[2, 9, 16, 23].filter(d => d <= len).map(d => tx(`${m}-${String(d).padStart(2, '0')}`, 52 * scale, 'groceries', 'BILLA')),
  ...[4, 11, 18, 25].filter(d => d <= len).map(d => tx(`${m}-${String(d).padStart(2, '0')}`, 14.5 * scale, 'eating_out', 'Cafe')),
  tx(`${m}-03`, 10.99, 'subscriptions', 'Spotify'),
  tx(`${m}-15`, 400, 'other', 'Transfer to savings', { excluded: true }),
];
const PAST = ['2026-07', '2026-08', '2026-09'].flatMap((m, i) => month(m, 31, 1 + i * 0.1));

const scenarios = [
  // on pace: this cycle copies last cycle's rhythm
  { name: 'same', today: '2026-10-18', profile: profile(), tx: [...PAST, ...month('2026-10', 18, 1.1)] },
  // well ahead: a big shop on the 10th
  { name: 'fast', today: '2026-10-18', profile: profile(), tx: [...PAST, ...month('2026-10', 18, 1.1), tx('2026-10-10', 240, 'shopping', 'Zara')] },
  // well behind: almost nothing this cycle
  { name: 'slow', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-02', 20)] },
  // day 2: no pace card ("two days is not a trend"), but the rail exists
  { name: 'tooEarly', today: '2026-10-02', profile: profile(), tx: [...PAST, tx('2026-10-01', 30)] },
  // one past cycle only: no curve, no usual, no card
  { name: 'oneCycle', today: '2026-10-18', profile: profile(), tx: [...month('2026-09', 30), ...month('2026-10', 18)] },
  // nothing spent this cycle: no rail at all
  { name: 'emptyCycle', today: '2026-10-18', profile: profile(), tx: PAST },
  // cycle day 15 across a year wrap, cycles of different lengths (the curve holds a short cycle's final total)
  { name: 'cycleDay15Wrap', today: '2026-01-27', profile: profile({ cycle_day: 15 }),
    tx: [tx('2025-10-20', 50), tx('2025-11-02', 30), tx('2025-11-20', 80), tx('2025-12-02', 35), tx('2025-12-16', 90), tx('2026-01-03', 44), tx('2026-01-15', 61), tx('2026-01-20', 12)] },
  // today marker hidden near the start and end (18% / 82%) — day 4 of 31
  { name: 'markerEdge', today: '2026-10-04', profile: profile(), tx: [...PAST, tx('2026-10-01', 30), tx('2026-10-03', 12)] },
  // one heavy day (> 1.8× the mean of spending days) among small ones
  { name: 'heavyDay', today: '2026-10-20', profile: profile(),
    tx: [...PAST, ...[1, 3, 5, 7, 9, 11].map(d => tx(`2026-10-${String(d).padStart(2, '0')}`, 10)), tx('2026-10-12', 120, 'shopping', 'MediaMarkt')] },
  // the heavy line itself: mean of spending days €14, so €30 is heavy at 1.8× (€25.20) and would not be at 2.5×
  { name: 'heavyEdge', today: '2026-10-20', profile: profile(),
    tx: [...PAST, ...[1, 3, 5, 7].map(d => tx(`2026-10-0${d}`, 10)), tx('2026-10-09', 30)] },
];

const out = scenarios.map(s => ({ ...s, expect: run(s) }));
const path = 'native/ios/JadeApp/Tests/JadeCoreTests/pace_vectors.json';
writeFileSync(path, JSON.stringify({ generatedFrom: 'web/app.html cycleRail + cycleDailyTotals + typicalCurve + usualByNow + paceCardHtml', scenarios: out }, null, 1) + '\n');
console.log(`wrote ${out.length} scenarios to ${path}`);
for (const s of out) {
  const e = s.expect;
  console.log(`  ${s.name.padEnd(15)} day ${e.days.passed}/${e.days.total} usual ${e.usual == null ? '—' : e.usual.toFixed(2)} · rail ${e.rail ? e.rail.bars.map(b => b.cls[0]).join('') + ' @' + e.rail.todayLeft : 'none'}`);
  if (e.pace) console.log(`      ${e.pace.title} · ${e.pace.sub} · ${e.pace.now} vs ${e.pace.usual} · ${e.pace.projected}`);
}
