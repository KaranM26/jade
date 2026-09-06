#!/usr/bin/env node
// Phase 2 — golden vectors for the native Overview spine.
//
// Same method as gen_migration_vectors.mjs, and for the same reason: the Swift
// port must be checked against the REAL functions out of web/app.html, never
// against a reimplementation. A reimplementation that agrees with itself proves
// nothing — and the hero is the one number this whole product is about.
//
// Covers the decision logic of Flow 03 (which form of the verdict leads) and
// Flow 07 (is this number still about now):
//   cycleBoundsOffset · cycleDaysInfo · getCycleTotals · heroMood · dataFreshness
//   · cyclesMissed
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/hero_vectors.json
// Usage:  node scratchpad/gen_hero_vectors.mjs [path/to/app.html]
// Pinned before anything constructs a Date. cycleBoundsOffset() reads LOCAL
// calendar fields and dataFreshness() compares a local midnight against an
// instant, so a vector generated in Vienna and checked in UTC would differ by a
// day at the edges. UTC makes both sides unambiguous; the app still uses the
// device's own calendar, which is why the Swift API takes the day explicitly.
process.env.TZ = 'UTC';

import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const APP = process.argv[2] || 'web/app.html';
const src = readFileSync(APP, 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

// Brace-matched from the opener so nested braces cannot truncate the body.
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
const CATS_SRC = (() => {
  const at = js.indexOf('const CATS=[');
  let depth = 0, i = js.indexOf('[', at);
  for (; i < js.length; i++) {
    if (js[i] === '[') depth++;
    else if (js[i] === ']') { depth--; if (!depth) break; }
  }
  return js.slice(at, i + 1) + ';';
})();

const PIECES = ['cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'getCycleTotals',
                'getIncomeTotals', 'heroMood', 'dataFreshness', 'cyclesMissed', 'fixedExpensesList',
                'buildB', 'getAllCats']
  .map(n => extractFn(n)).join('\n');
// FIXED_CAT is a const object, not a function — getCycleTotals reaches for it
// whenever the blend is on, so it comes out of the file too rather than being
// retyped here.
const FIXED_CAT_SRC = js.match(/const FIXED_CAT=\{[^}]*\};/)[0];

// ── the harness ───────────────────────────────────────────────────────────
// Every global the extracted functions reach for, and nothing else. If a
// function grows a new dependency this throws instead of silently reading
// undefined, which is the point.
function run(scenario) {
  const ctx = vm.createContext({
    console,
    HERO_PERDAY_FLOOR: Number(js.match(/const HERO_PERDAY_FLOOR=(\d+)/)[1]),
    today: new Date(scenario.today + 'T12:00:00Z'),
    todayStr: scenario.today,
    Date: class extends Date {                       // freeze "now" for dataFreshness()
      constructor(...a) { super(...(a.length ? a : [scenario.today + 'T12:00:00Z'])); }
      static now() { return Date.parse(scenario.today + 'T12:00:00Z'); }
    },
    P: scenario.profile,
    TX: scenario.tx,
    INC: scenario.income || [],
    BANKCONN: scenario.banks || [],
    CUSTOM_CATS: [],
    DEMO: false,
    nameLoc: () => 'en-GB',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
    chartsFixedOn: () => !!scenario.profile.charts_include_fixed,
  });
  vm.runInContext(CATS_SRC + '\n' + FIXED_CAT_SRC + '\n' + PIECES + `
    var B = buildB();
    var CYCLES = computeCycles();
    var d = cycleDaysInfo('c4');
    var totals = getCycleTotals('c4');
    var remaining = B.viewBudget - totals.ccTotal;
    globalThis.__out = {
      bounds: [0,1,2,3].map(o => { const b = cycleBoundsOffset(o); return { start: b.start, end: b.end }; }),
      days:   { total: d.total, passed: d.passed, left: d.left, isCurrent: d.isCurrent, start: d.startStr, end: d.endStr },
      budget: { income: B.income, fixed: B.fixed, investGoal: B.investGoal, ccBudget: B.ccBudget, viewBudget: B.viewBudget },
      ccTotal: totals.ccTotal,
      remaining: Math.round(remaining * 100) / 100,
      incomeTotal: getIncomeTotals('c4').total,
      mood: heroMood(d, remaining),
      freshness: dataFreshness(),
      cyclesMissed: cyclesMissed(${JSON.stringify(scenario.lapsedSince || null)}),
    };`, ctx);
  return ctx.__out;
}

// ── scenarios ─────────────────────────────────────────────────────────────
// Each one exists to pin a specific branch, named in `why`.
const tx = (date, amount, category = 'groceries', extra = {}) =>
  ({ id: 'tx' + date + amount, date, amount, category, merchant: 'M', ...extra });
const P = (o = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1,
                         fixed_expenses: [{ label: 'Rent', amount: 780 }, { label: 'Gym', amount: 35 }], ...o });

const SCENARIOS = [
  { name: 'midCycleVerdict', why: 'ordinary day 18: per-day figure leads (form B)',
    today: '2026-09-18', profile: P(),
    tx: [tx('2026-09-03', 220), tx('2026-09-10', 180, 'eating_out'), tx('2026-09-15', 95, 'shopping')] },

  { name: 'paydayShape', why: 'day 2 of the cycle leads with the shape of the month (form A)',
    today: '2026-09-02', profile: P(), tx: [tx('2026-09-01', 40)] },

  { name: 'overspent', why: 'remaining below zero takes the over form, no adjective',
    today: '2026-09-20', profile: P(), tx: [tx('2026-09-04', 1400), tx('2026-09-11', 300, 'eating_out')] },

  { name: 'perDayBelowFloor', why: 'a per-day figure under the floor is not worth leading with, so form A returns',
    today: '2026-09-27', profile: P(), tx: [tx('2026-09-05', 1450), tx('2026-09-26', 28, 'eating_out')] },

  { name: 'midCycleDay', why: 'cycle_day 15 means the cycle straddles the month boundary',
    today: '2026-09-18', profile: P({ cycle_day: 15 }), tx: [tx('2026-09-16', 120)] },

  { name: 'beforeCycleDay', why: 'today earlier than cycle_day rolls the cycle back a month',
    today: '2026-09-03', profile: P({ cycle_day: 15 }), tx: [tx('2026-08-20', 300)] },

  { name: 'legacyFixedFields', why: 'a profile predating fixed_expenses falls back to rent/gym/phone',
    today: '2026-09-18', profile: { income: 2600, invest_goal: 300, cycle_day: 1, rent: 700, gym: 30, phone: 20 },
    tx: [tx('2026-09-05', 200)] },

  { name: 'blendedFixedCosts', why: 'charts_include_fixed changes BOTH the budget and the total',
    today: '2026-09-18', profile: P({ charts_include_fixed: true }), tx: [tx('2026-09-05', 200)] },

  { name: 'excludedTransactions', why: 'self-transfers and card bills are real but are not spending',
    today: '2026-09-18', profile: P(),
    tx: [tx('2026-09-05', 200), tx('2026-09-06', 900, 'groceries', { excluded: true })] },

  { name: 'unknownCategory', why: 'a key not in CATS is skipped by getCycleTotals — deleteCategory() reassigns to "other" so this should never occur, but both implementations must agree if it does',
    today: '2026-09-18', profile: P(),
    tx: [tx('2026-09-05', 200), tx('2026-09-06', 60, 'category_that_no_longer_exists')] },

  { name: 'freshFileRail', why: 'no bank connection: the file rail tolerates 14 days',
    today: '2026-09-18', profile: P(), tx: [tx('2026-09-10', 100)] },

  { name: 'staleFileRail', why: 'a file rail past 14 days dates the hero',
    today: '2026-09-30', profile: P(), tx: [tx('2026-09-02', 100)] },

  { name: 'staleBankRail', why: 'a bank rail past 7 days is stale even though the file rail would not be',
    today: '2026-09-18', profile: P(), tx: [tx('2026-09-16', 100)],
    banks: [{ bank_name: 'Erste', last_synced: '2026-09-05T09:00:00Z' }] },

  { name: 'stalestBankWins', why: 'one bank syncing today does not make a second bank current',
    today: '2026-09-18', profile: P(), tx: [tx('2026-09-17', 100)],
    banks: [{ bank_name: 'Erste', last_synced: '2026-09-18T08:00:00Z' },
            { bank_name: 'Revolut', last_synced: '2026-08-10T08:00:00Z' }] },

  { name: 'bankNeverSynced', why: 'a connection with no sync date is stale, not fresh',
    today: '2026-09-18', profile: P(), tx: [tx('2026-09-17', 100)],
    banks: [{ bank_name: 'Erste', last_synced: null }] },

  { name: 'emptyStore', why: 'no transactions at all is its own state, not "stale"',
    today: '2026-09-18', profile: P(), tx: [] },

  { name: 'lapsedThreeCycles', why: 'the gap is counted in whole cycles; the open one is not missed',
    today: '2026-09-18', profile: P(), tx: [tx('2026-06-04', 80)], lapsedSince: '2026-06-04' },

  { name: 'lastDayOfCycle', why: 'on the last day per-day IS per-cycle, and left is 1',
    today: '2026-09-30', profile: P(), tx: [tx('2026-09-05', 400), tx('2026-09-29', 20, 'travel')] },

  { name: 'cycleDay31', why: 'a cycle starting on the 31st: JS rolls the start into the next month in short months, and the port must roll the same way',
    today: '2026-09-18', profile: P({ cycle_day: 31 }), tx: [tx('2026-09-05', 200), tx('2026-09-17', 50, 'travel')] },

  { name: 'cycleDay31February', why: 'the same rollover across February, the shortest month there is',
    today: '2027-03-05', profile: P({ cycle_day: 31 }), tx: [tx('2027-03-02', 90)] },

  { name: 'leapDayCycle', why: 'a cycle spanning 29 February in a leap year',
    today: '2028-02-20', profile: P({ cycle_day: 5 }), tx: [tx('2028-02-10', 120)] },

  { name: 'incomeInWindow', why: 'income totals come from INC, not from negative transactions',
    today: '2026-09-18', profile: P(), tx: [tx('2026-09-05', 200)],
    income: [{ id: 'i1', date: '2026-09-01', amount: 2600 }, { id: 'i2', date: '2026-08-01', amount: 2600 }] },
];

// The category key list is itself a vector. `getCycleTotals()` sums over exactly
// these keys and skips anything else, so a Swift copy that drifts from it would
// produce a total that is wrong in a way no scenario would necessarily catch.
const catKeys = (() => {
  const ctx = vm.createContext({});
  vm.runInContext(CATS_SRC + '\nglobalThis.__k = CATS.map(c => c.key);', ctx);
  return ctx.__k;
})();

const vectors = SCENARIOS.map(s => ({ name: s.name, why: s.why, input: {
  today: s.today, profile: s.profile, tx: s.tx, income: s.income || [], banks: s.banks || [],
  lapsedSince: s.lapsedSince || null,
}, expected: run(s) }));

const out = 'native/ios/JadeApp/Tests/JadeCoreTests/hero_vectors.json';
writeFileSync(out, JSON.stringify({
  generated_from: APP,
  note: 'Generated by scratchpad/gen_hero_vectors.mjs from the REAL functions in web/app.html. Do not hand-edit.',
  catKeys,
  vectors,
}, null, 2) + '\n');
console.log(`wrote ${out} — ${vectors.length} scenarios`);
for (const v of vectors) console.log(`  ${v.name.padEnd(22)} mood=${v.expected.mood.padEnd(8)} fresh=${v.expected.freshness.state.padEnd(6)} remaining=${v.expected.remaining}`);
