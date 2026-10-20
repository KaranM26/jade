#!/usr/bin/env node
// Gate for the five web bugs found while porting the Ask sheet (2026-10-21).
// Written BEFORE the fixes: every check fails on the code as it was, and must
// pass after. Runs the real functions out of web/app.html, never copies.
//
//   1. buildAIContext lists EXCLUDED rows under "Recent grocery purchases"
//   2. a profile with no country/currency sends "undefined" to the model
//   3. aiFmt prints a fixed-cost list as "[object Object]"
//   4. the moved-fields check misses a fixed-cost edit that keeps the count → no undo
//   5. the empty state offers two tasks no action handler can execute
//
// Usage: node scratchpad/verify_web_ask_bugs.mjs [path/to/app.html]
process.env.TZ = 'UTC';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const APP = process.argv[2] || 'web/app.html';
const src = readFileSync(APP, 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const prompt = readFileSync('supabase/functions/ask-finly/index.ts', 'utf8');

function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  let i = m.index + m[0].length - 1;
  while (js[i] !== '{' && js[i] !== '[') i++;
  const open = js[i], close = open === '{' ? '}' : ']';
  let depth = 0;
  for (; i < js.length; i++) { if (js[i] === open) depth++; else if (js[i] === close) { depth--; if (!depth) break; } }
  return js.slice(m.index, i + 1).replace(/^\n/, '') + (js.slice(m.index, m.index + 6).includes('const') ? ';' : '');
}
const results = [];
const check = (n, what, ok, detail = '') => results.push({ n, what, ok, detail });

// ── a sandbox with the context builder and its dependencies ─────────────
const PIECES = ['CATS', 'FIXED_CAT', 'COUNTRIES', 'GOALS', 'CURRENCY_SYMBOLS', 'MODULES', 'setCurrency',
  'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'getCycleTotals', 'getIncomeTotals', 'fixedExpensesList',
  'buildB', 'getAllCats', 'chartCats', 'chartsFixedOn', 'lastWorkingDay', 'salaryDueDate', 'buildAIContext'].map(extract).join('\n');
function context(profile, tx) {
  const ctx = vm.createContext({
    console, today: new Date('2026-09-18T12:00:00Z'), todayStr: '2026-09-18', t: (k) => k, LANG: 'en', APP_NAME: 'Jade',
    P: profile, TX: tx, INC: [], CUSTOM_CATS: [], DEMO: false, nameLoc: () => 'en-AT',
    fmtISO: (d) => d.toISOString().slice(0, 10),
    moodLog: () => [], PANTRY: [], HOLD: [], DEBTS: [], UPCOMING: [], WATCH: [], enabledModules: () => [],
  });
  vm.runInContext(PIECES + `\nsetCurrency(); var B = buildB(); var CYCLES = computeCycles(); globalThis.__out = buildAIContext();`, ctx);
  return ctx.__out;
}
const P = { income: 2600, invest_goal: 300, cycle_day: 1, country: 'AT', currency: 'EUR', fixed_expenses: [{ label: 'Rent', amount: 780 }] };

// 1 ── excluded rows never reach the model as purchases
{
  const out = context(P, [
    { id: 'a', date: '2026-09-06', amount: 900, category: 'groceries', merchant: 'Transfer to savings', excluded: true },
    { id: 'b', date: '2026-09-05', amount: 60, category: 'groceries', merchant: 'BILLA' },
  ]);
  const line = out.split('\n').find(l => l.startsWith('Recent grocery purchases')) || '';
  check(1, 'excluded rows are not listed as grocery purchases', !line.includes('Transfer to savings') && line.includes('BILLA'), line);
}
// 2 ── no "undefined" leaves the device
{
  const out = context({ income: 2100, invest_goal: 0, cycle_day: 1 }, []);
  check(2, 'a profile without country/currency sends no "undefined"', !/undefined/.test(out), out.split('\n')[0]);
  const normal = context(P, []).split('\n')[0];
  check(2, 'a complete profile still sends the exact same demographics line',
    normal === 'User demographics: country Austria, currency EUR. Use the EUR currency and norms of their country in answers.', normal);
}
// 3 ── the diff names fixed costs
{
  const ctx = vm.createContext({ CUR: '€' });
  vm.runInContext(extract('aiFmt') + '\nglobalThis.__a = aiFmt([{label:"Rent",amount:780},{label:"Gym",amount:35}]); globalThis.__n = aiFmt(1200); globalThis.__e = aiFmt([]);', ctx);
  check(3, 'a fixed-cost list prints its items', ctx.__a === 'Rent €780, Gym €35', JSON.stringify(ctx.__a));
  check(3, 'numbers still print as before', ctx.__n === '€1200', ctx.__n);
  check(3, 'an empty list prints "none"', ctx.__e === 'none', JSON.stringify(ctx.__e));
}
// 4 ── an edit that keeps the item count is still a change (and gets an undo)
{
  const line = js.match(/const moved=fields\.filter\([^;]*\);/);
  if (!line) check(4, 'moved-fields line found in runAIActions', false, 'line not found — has it moved?');
  else {
    const ctx = vm.createContext({});
    vm.runInContext(`var fields=['fixed_expenses','income'];
      var before={fixed_expenses:[{label:'Rent',amount:780}],income:2600};
      var after={fixed_expenses:[{label:'Rent',amount:800}],income:2600};
      ${line[0]} globalThis.__m = moved;`, ctx);
    check(4, 'a same-length fixed-cost edit counts as moved', JSON.stringify(ctx.__m) === '["fixed_expenses"]', JSON.stringify(ctx.__m));
  }
}
// 5 ── every task the empty state offers can actually run
{
  const body = extract('chatEmptyState');
  const keys = [...body.matchAll(/t\('(chat\.task\.[a-zA-Z.]+)'/g)].map(m => m[1]);
  // which ask-finly action each task leads to — a task with no row here has no handler
  const ACTION_FOR = { 'chat.task.fixedOn': 'set_charts_include_fixed', 'chat.task.fixedOff': 'set_charts_include_fixed',
                       'chat.task.salary': 'set_salary_timing', 'chat.task.profile': 'update_profile' };
  const unmapped = keys.filter(k => !ACTION_FOR[k]);
  check(5, 'every task maps to an action', keys.length > 0 && unmapped.length === 0, unmapped.join(', ') || keys.join(', '));
  const missing = [...new Set(keys.map(k => ACTION_FOR[k]).filter(Boolean))]
    .filter(a => !prompt.includes(`"action":"${a}"`) || !js.includes(`a.action==='${a}'`));
  check(5, 'each mapped action is in the ask-finly prompt AND in runAIActions', missing.length === 0, missing.join(', '));
  const en = js.slice(js.indexOf('  en:{'), js.indexOf('  de:{')), de = js.slice(js.indexOf('  de:{'));
  const untranslated = keys.filter(k => !en.includes(`'${k}':`) || !de.includes(`'${k}':`));
  check(5, 'every task string exists in EN and DE', untranslated.length === 0, untranslated.join(', '));
}

let failed = 0;
for (const r of results) { if (!r.ok) failed++; console.log(`${r.ok ? 'PASS' : 'FAIL'}  ${r.n}. ${r.what}${r.ok ? '' : '\n        got: ' + r.detail}`); }
console.log(`\n${results.length - failed}/${results.length} passed`);
process.exit(failed ? 1 : 0);
