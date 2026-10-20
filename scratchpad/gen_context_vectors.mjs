#!/usr/bin/env node
// Flow 05 — golden vectors for the native port of buildAIContext().
//
// This is the one place the product sends financial data anywhere (Flow 05 §6),
// so the port is checked line for line against the REAL function out of
// web/app.html, never a reimplementation. The Swift side may OMIT lines for
// tables it does not decode yet (that narrows what leaves the device), but every
// line it does send must be byte-identical to the web's — and it may never send
// a line the web would not.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/context_vectors.json
// Usage:  node scratchpad/gen_context_vectors.mjs [path/to/app.html]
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
  const start = m.index + m[0].length - 1;
  // first opening bracket of either kind after the name
  let i = start; while (js[i] !== '{' && js[i] !== '[') i++;
  const open = js[i], close = open === '{' ? '}' : ']';
  let depth = 0;
  for (; i < js.length; i++) {
    if (js[i] === open) depth++;
    else if (js[i] === close) { depth--; if (!depth) break; }
  }
  return js.slice(m.index, i + 1).replace(/^\n/, '') + (js.slice(m.index, m.index + 6).includes('const') ? ';' : '');
}

const PIECES = ['CATS', 'FIXED_CAT', 'COUNTRIES', 'GOALS', 'CURRENCY_SYMBOLS', 'MODULES',
  'setCurrency', 'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'getCycleTotals',
  'getIncomeTotals', 'fixedExpensesList', 'buildB', 'getAllCats', 'chartCats', 'chartsFixedOn',
  'lastWorkingDay', 'salaryDueDate', 'buildAIContext'].map(extract).join('\n');

function run(s) {
  const nowISO = s.today + 'T12:00:00Z';
  const ctx = vm.createContext({
    console,
    today: new Date(nowISO), todayStr: s.today,
    Date: class extends Date {
      constructor(...a) { super(...(a.length ? a : [nowISO])); }
      static now() { return Date.parse(nowISO); }
    },
    t: (k) => k, LANG: 'en', APP_NAME: 'Jade',
    P: s.profile, TX: s.tx, INC: s.income || [], CUSTOM_CATS: s.custom || [], DEMO: false,
    // The shipping English default: `${LANG}-${region of P.locale || 'en-AT'}`.
    nameLoc: () => 'en-AT',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
    // Tables and modules the native store does not decode yet: empty, so the
    // lines that read them are never produced and the comparison stays exact.
    moodLog: () => [], PANTRY: [], HOLD: [], DEBTS: [], UPCOMING: [], WATCH: [],
    enabledModules: () => [],
  });
  vm.runInContext(PIECES + `
    setCurrency();
    var B = buildB();
    var CYCLES = computeCycles();
    globalThis.__out = buildAIContext().split('\\n');`, ctx);
  return ctx.__out;
}

const tx = (date, amount, category = 'groceries', merchant = 'BILLA', extra = {}) =>
  ({ id: 'tx' + date + amount + merchant, date, amount, category, merchant, ...extra });
const P = (o = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, country: 'AT', currency: 'EUR',
  fixed_expenses: [{ label: 'Rent', amount: 780 }, { label: 'Gym', amount: 35 }], ...o });
const desc = (rows) => [...rows].sort((a, b) => b.date.localeCompare(a.date)); // the load order

const SCENARIOS = [
  { name: 'midCycle', why: 'ordinary day 18 with three categories and a goal',
    today: '2026-09-18', profile: P({ goal: 'saving', age_band: '25-34' }),
    tx: desc([tx('2026-09-03', 220), tx('2026-09-10', 180, 'eating_out', 'Cafe Central'),
              tx('2026-09-15', 95.4, 'shopping', 'Zara'), tx('2026-08-12', 310)]),
    income: [{ id: 'i1', date: '2026-09-01', amount: 2600, label: 'Salary' }] },

  { name: 'blended', why: 'charts_include_fixed adds Fixed costs to the breakdown and changes the budget line',
    today: '2026-09-18', profile: P({ charts_include_fixed: true }), tx: desc([tx('2026-09-05', 200)]) },

  { name: 'salaryMonthEnd', why: 'month_end salary line; Oct 31 2026 is a Saturday, so the due date is the 30th',
    today: '2026-10-12', profile: P({ salary_timing: 'month_end' }), tx: desc([tx('2026-10-02', 60)]) },

  { name: 'straddling', why: 'cycle_day 15 straddles months, and before the 15th rolls back',
    today: '2026-09-03', profile: P({ cycle_day: 15 }),
    tx: desc([tx('2026-08-20', 300), tx('2026-08-16', 42.5, 'eating_out', 'Pizza')]),
    income: [{ id: 'i2', date: '2026-08-15', amount: 2600.5, label: 'Salary' }] },

  { name: 'bareProfile', why: 'no country or currency, legacy fixed fields, no transactions at all',
    today: '2026-09-18', profile: { income: 2100, invest_goal: 0, cycle_day: 1, rent: 650, gym: 30, phone: 19.99 }, tx: [] },

  { name: 'customAndTies', why: 'a custom category with spend, and two categories tied on total (stable order)',
    today: '2026-09-18', profile: P(), custom: [{ key: 'kids', label: 'Kids' }],
    tx: desc([tx('2026-09-04', 50, 'kids', 'Toys'), tx('2026-09-05', 50, 'travel', 'OEBB'),
              tx('2026-09-06', 50, 'fitness', 'Gym')]) },

  { name: 'gbpAndManyGroceries', why: 'a non-euro symbol, and more than ten groceries (slice to the latest ten)',
    today: '2026-09-28', profile: P({ country: 'GB', currency: 'GBP' }),
    tx: desc(Array.from({ length: 13 }, (_, k) => tx(`2026-09-${String(k + 2).padStart(2, '0')}`, 10 + k * 1.5, 'groceries', 'Tesco ' + k))) },

  { name: 'halfRounding', why: 'totals landing on .5 — toFixed(0) rounds half up, printf would not',
    today: '2026-09-18', profile: P({ income: 2600.5, fixed_expenses: [{ label: 'Rent', amount: 780.25 }] }),
    tx: desc([tx('2026-09-02', 12.5, 'eating_out', 'Kebab'), tx('2026-09-03', 2.5, 'groceries', 'Spar'),
              tx('2026-09-04', 0.5, 'other', 'Kiosk')]) },

  { name: 'excluded', why: 'excluded rows are neither spend, income, nor a listed purchase (fixed 2026-10-21)',
    today: '2026-09-18', profile: P(),
    tx: desc([tx('2026-09-05', 200), tx('2026-09-06', 900, 'groceries', 'Transfer', { excluded: true })]) },
];

const out = SCENARIOS.map(s => ({ ...s, lines: run(s) }));
const dest = 'native/ios/JadeApp/Tests/JadeCoreTests/context_vectors.json';
writeFileSync(dest, JSON.stringify(out, null, 2) + '\n');
console.log(`wrote ${out.length} scenarios → ${dest}`);
for (const s of out) console.log(`\n# ${s.name}\n` + s.lines.join('\n'));
