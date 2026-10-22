#!/usr/bin/env node
// Plan (G1) + the pause moment (D9) — golden vectors for the native port.
//
// Same method as gen_pace_vectors.mjs: the REAL computeCycles, buildB, getCycleTotals,
// planCalc, pauseThreshold, needsPause and openPauseMoment out of web/app.html, run in a
// vm. openPauseMoment draws a modal; its figures are read back out of the t() calls it
// makes (days of spending, what is left after), so a change to its arithmetic changes
// the vectors.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/plan_vectors.json
// Usage:  node scratchpad/gen_plan_vectors.mjs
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
  'getAllCats', 'chartsFixedOn', 'getCycleTotals', 'planCalc', 'PAUSE_MS', 'pauseThreshold', 'needsPause', 'openPauseMoment']
  .map(extract).join('\n');

function run(s) {
  const nowISO = s.today + 'T12:00:00Z';
  const calls = [];
  const el = () => ({ value: '', textContent: '', disabled: false, set innerHTML(v) {}, set onclick(v) {} });
  const ctx = vm.createContext({
    console,
    today: new Date(nowISO), todayStr: s.today,
    Date: class extends Date {
      constructor(...a) { super(...(a.length ? a : [nowISO])); }
      static now() { return Date.parse(nowISO); }
    },
    t: (k, v) => { calls.push([k, v || null]); return k; },
    plural: () => 'days', esc: (x) => String(x), REDUCED: () => true,
    setInterval: () => 0, clearInterval: () => {},
    document: { getElementById: el },
    CUR: '€', P: s.profile, TX: s.tx, INC: [], CUSTOM_CATS: [], DEMO: false, UPCOMING: s.upcoming,
    S: { cycleId: 'c4' },
    nameLoc: () => 'en-AT',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
  });
  vm.runInContext(PIECES + `
    var B = buildB();
    var CYCLES = computeCycles();
    const p = planCalc();
    globalThis.__out = { budget: p.budget, spent: p.spent, baseRemaining: p.baseRemaining, upIn: p.upIn, upOut: p.upOut,
      safe: p.safe, daysLeft: p.daysLeft, weeksLeft: p.weeksLeft, perWeek: p.perWeek, endStr: p.endStr,
      inWindow: p.inWindow.map(u => u.id), threshold: pauseThreshold() };`, ctx);
  const out = ctx.__out;
  // every probe amount: does it pause, and if it does, what the moment says
  out.pauses = s.probes.map(([kind, amount]) => {
    const r = { kind, amount, pauses: vm.runInContext(`needsPause(${JSON.stringify(kind)},${amount})`, ctx) };
    if (r.pauses) {
      calls.length = 0;
      vm.runInContext(`openPauseMoment({amount:${amount},label:'Trip',kind:'out',date:todayStr,onConfirm(){}})`, ctx);
      const cost = calls.find(c => c[0] === 'pause.cost')[1];
      const after = calls.find(c => c[0] === 'pause.after' || c[0] === 'pause.over');
      r.days = cost.n; r.after = after[0] === 'pause.after' ? after[1].amt : '-' + after[1].amt;
    }
    return r;
  });
  return out;
}

let n = 0;
const tx = (date, amount, category = 'groceries', merchant = 'BILLA', extra = {}) => ({ id: `t${++n}`, date, amount, category, merchant, ...extra });
const up = (id, kind, label, amount, date) => ({ id, kind, label, amount, date, note: '' });
const profile = (extra = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, fixed_expenses: [{ label: 'Rent', amount: 780 }], ...extra });
const spend = [tx('2026-10-02', 52), tx('2026-10-04', 14.5, 'eating_out', 'Cafe'), tx('2026-10-09', 120.4, 'shopping', 'Zara'),
  tx('2026-10-15', 400, 'other', 'Transfer to savings', { excluded: true })];
const probes = [['out', 49.99], ['out', 50], ['out', 379], ['out', 380], ['out', 900], ['out', 2000], ['in', 5000]];

const scenarios = [
  { name: 'nothing planned', today: '2026-10-18', profile: profile(), tx: spend, upcoming: [], probes },
  // the demo's pair: income lands, a trip is planned — income is left OUT of the weekly figure
  { name: 'income and a trip', today: '2026-10-18', profile: profile(), tx: spend,
    upcoming: [up('u1', 'in', '13th salary', 1200, '2026-10-27'), up('u2', 'out', 'Zadar weekend trip', 250, '2026-10-23')], probes },
  // outside the window: passed, and next cycle — listed but not counted
  { name: 'window edges', today: '2026-10-18', profile: profile(), tx: spend,
    upcoming: [up('a', 'out', 'Yesterday', 40, '2026-10-17'), up('b', 'out', 'Today', 30, '2026-10-18'),
               up('c', 'out', 'Last day', 20, '2026-10-31'), up('d', 'out', 'Next cycle', 999, '2026-11-01'), up('e', 'in', 'Refund', '45.5', '2026-10-20')], probes },
  // planned more than is left: safe goes negative, per week too
  { name: 'over', today: '2026-10-25', profile: profile(), tx: [...spend, tx('2026-10-20', 1100, 'shopping', 'MediaMarkt')],
    upcoming: [up('x', 'out', 'Flights', 600, '2026-10-28')], probes },
  // the last day: under a week left still divides by ONE week
  { name: 'last day', today: '2026-10-31', profile: profile(), tx: spend, upcoming: [up('y', 'out', 'Dinner', 80, '2026-10-31')], probes },
  // fixed costs blended into the totals: budget is income − invest, spent includes rent
  { name: 'charts include fixed', today: '2026-10-18', profile: profile({ charts_include_fixed: true }), tx: spend,
    upcoming: [up('z', 'out', 'Concert', 95, '2026-10-24')], probes },
  // cycle day 15 across the month end; a tiny budget, so the €50 floor decides the pause
  { name: 'cycle day 15, small budget', today: '2026-11-03', profile: profile({ cycle_day: 15, income: 1300, fixed_expenses: [{ label: 'Rent', amount: 900 }], invest_goal: 250 }),
    tx: [tx('2026-10-20', 30), tx('2026-11-01', 22)], upcoming: [up('w', 'out', 'Gift', 60, '2026-11-14')], probes },
];

const out = scenarios.map(s => ({ ...s, expect: run(s) }));
const path = 'native/ios/JadeApp/Tests/JadeCoreTests/plan_vectors.json';
writeFileSync(path, JSON.stringify({ generatedFrom: 'web/app.html planCalc + pauseThreshold + needsPause + openPauseMoment', scenarios: out }, null, 1) + '\n');
console.log(`wrote ${out.length} scenarios to ${path}`);
for (const s of out) {
  const e = s.expect;
  console.log(`  ${s.name.padEnd(28)} left ${e.baseRemaining.toFixed(2)} out ${e.upOut} in ${e.upIn} safe ${e.safe.toFixed(2)} /wk ${e.perWeek.toFixed(2)} (${e.daysLeft}d, ${e.weeksLeft.toFixed(2)}w) pause≥${e.threshold.toFixed(2)} [${e.inWindow}]`);
  console.log(`      ${e.pauses.map(p => p.pauses ? `${p.amount}:${p.days}d/${p.after}` : `${p.amount}:-`).join('  ')}`);
}
