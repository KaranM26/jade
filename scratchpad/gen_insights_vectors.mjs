#!/usr/bin/env node
// Insights + treat (D6) — golden vectors for the native port.
//
// The REAL generateInsights, histCatAverages, maybeSuggestTreat, treatInsight and
// applyTreatAbsolution out of web/app.html, run in a vm. The model is stubbed: the
// on-device path declines and `suggest-treat` answers with the scenario's `model` reply,
// so each vector records the gate (did it ask? with what surplus, cap and merchants?), the
// sanitised treat, the cooldown record it armed, and the insights before and after.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/insights_vectors.json
// Usage:  node scratchpad/gen_insights_vectors.mjs
process.env.TZ = 'UTC';

import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|let|function|async function)\\s+${name}\\s*[=(]`, 'g');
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
  return js.slice(m.index, i + 1).replace(/^\n/, '') + (/^\s*(const|let)/.test(js.slice(m.index, m.index + 8)) ? ';' : '');
}

const PIECES = ['CATS', 'FIXED_CAT', 'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'fixedExpensesList', 'buildB',
  'getAllCats', 'chartsFixedOn', 'getCycleTotals', 'getIncomeTotals', 'lastWorkingDay', 'salaryDueDate', 'fmtDate',
  'histCatAverages', 'generateInsights', 'TREAT', 'treatKey', 'treatRec', 'TREAT_CATS', 'treatInsight',
  'maybeSuggestTreat', 'applyTreatAbsolution']
  .map(extract).join('\n').replace('let TREAT=', 'var TREAT=');

async function run(s) {
  const nowISO = s.today + 'T12:00:00Z';
  const store = {};
  if (s.rec) store['finly_treat_x'] = JSON.stringify(s.rec);
  const sent = [], written = [];
  const ctx = vm.createContext({
    console,
    today: new Date(nowISO), todayStr: s.today,
    Date: class extends Date {
      constructor(...a) { super(...(a.length ? a : [nowISO])); }
      static now() { return Date.parse(nowISO); }
    },
    t: (k, v) => v ? `${k}|${JSON.stringify(v)}` : k,
    esc: (x) => String(x), catLabel: (cfg) => cfg ? cfg.label : '', nameLoc: () => 'en-AT',
    CUR: '€', P: s.profile,
    // the app loads transactions newest first (order('date', {ascending: false}), a stable sort)
    TX: structuredClone(s.tx).map((t, i) => [t, i]).sort((a, b) => a[0].date !== b[0].date ? (a[0].date < b[0].date ? 1 : -1) : a[1] - b[1]).map(x => x[0]), INC: structuredClone(s.inc || []), DEBTS: structuredClone(s.debts || []), CUSTOM_CATS: [], DEMO: false,
    USER: null, LANG: 'en', S: { view: 'other' },
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
    localStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; } },
    treatOnDevice: async () => null,
    renderCycle: () => {},
    sb: {
      functions: { invoke: async (name, { body }) => { sent.push(body); return { data: { treat: s.model ?? null }, error: null }; } },
      from: () => ({ update: (row) => ({ eq: (_c, id) => { written.push({ id, ...row }); return Promise.resolve({}); } }) }),
    },
  });
  vm.runInContext(PIECES + `
    var B = buildB();
    var CYCLES = computeCycles();
    globalThis.__run = async () => {
      const strip = (xs) => xs.map(i => ({ level: i.level, icon: i.icon || null, emoji: i.emoji || null, title: i.title, body: i.body, dismiss: !!i.dismiss }));
      await applyTreatAbsolution();
      const before = strip(generateInsights());
      await maybeSuggestTreat();
      const after = strip(generateInsights());
      return { before, current: TREAT.current, after };
    };`, ctx);
  const o = await ctx.__run();
  const rec = store['finly_treat_x'] ? JSON.parse(store['finly_treat_x']) : null;
  return { insights: o.before, asked: sent[0] ?? null, treat: o.current, rec, after: o.after, tagged: written.map(w => w.id) };
}

let n = 0;
const tx = (date, amount, category = 'groceries', merchant = 'BILLA', extra = {}) => ({ id: `t${++n}`, date, amount, category, merchant, ...extra });
const inc = (date, amount, label = 'Salary') => ({ id: `i${++n}`, date, amount, label });
const profile = (extra = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, currency: 'EUR',
  fixed_expenses: [{ label: 'Rent', amount: 780 }, { label: 'Magenta Mobile', amount: 25 }], ...extra });

// three steady months: groceries ~€240, eating out ~€90, a cafe and a gelateria to anchor a treat
const month = (m) => [
  ...[2, 9, 16, 23].map(d => tx(`${m}-${String(d).padStart(2, '0')}`, 60, 'groceries', 'BILLA')),
  ...[5, 19].map(d => tx(`${m}-${d < 10 ? '0' + d : d}`, 30, 'eating_out', 'Cafe Central')),
  tx(`${m}-12`, 30, 'eating_out', 'Gelateria Romano'),
  tx(`${m}-14`, 40, 'shopping', 'Zara'),
  tx(`${m}-21`, 500, 'other', 'Transfer to savings', { excluded: true }),
];
const PAST = ['2026-07', '2026-08', '2026-09'].flatMap(month);
const SAL = ['2026-07', '2026-08', '2026-09', '2026-10'].map(m => inc(`${m}-01`, 2600));
const GELATO = { treat: 'A scoop at Gelateria Romano', emoji: '🍦', est_price: 3.2, reason: 'you love Gelateria Romano', category: 'eating_out' };

const scenarios = [
  // day 18, well under pace, salary in: a treat is offered; the bill window (8th–14th) is closed
  { name: 'treatOffered', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-03', 40), tx('2026-10-10', 25, 'eating_out', 'Cafe Central')], inc: SAL, model: GELATO },
  // the model's reply is junk in every field: the client sanitises each one
  { name: 'treatSanitised', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL,
    model: { treat: 'A very long treat name that goes on and on well past sixty characters total', emoji: 'yum', est_price: 99,
             reason: 'one two three four five six seven eight nine ten eleven twelve thirteen fourteen', category: 'casino' } },
  // a debt more than 3× the surplus: debt first, nothing asked
  { name: 'debtFirst', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL, debts: [{ id: 'd1', label: 'Anna', balance: 3000 }], model: GELATO },
  // cooldown: shown 3 days ago
  { name: 'cooldown', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL, model: GELATO,
    rec: { ts: Date.parse('2026-10-15T09:00:00Z'), cycle_start: '2026-10-01', category: 'eating_out', cap: 10, tagged: null } },
  // before day 8: too early to judge, nothing asked
  { name: 'tooEarly', today: '2026-10-06', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL, model: GELATO },
  // the bill window, and ahead of pace: no treat, the pace warning and a category trending high
  { name: 'aheadOfPace', today: '2026-10-10', profile: profile(), tx: [...PAST, tx('2026-10-02', 300), tx('2026-10-04', 140, 'eating_out', 'Steirereck'), tx('2026-10-08', 120, 'eating_out', 'Cafe Central')], inc: SAL, model: GELATO },
  // over budget: caution mode and the essentials plan
  { name: 'over', today: '2026-10-20', profile: profile(), tx: [...PAST, tx('2026-10-02', 1400, 'shopping', 'MediaMarkt'), tx('2026-10-11', 120)], inc: SAL },
  // salary paid at month end, not yet due: "salary not due yet"
  { name: 'salaryPending', today: '2026-10-18', profile: profile({ salary_timing: 'month_end' }), tx: [...PAST, tx('2026-10-03', 40)],
    inc: SAL.filter(i => i.date < '2026-10-01'), model: GELATO },
  // income missing, no timing set: "income below normal"
  { name: 'incomeLow', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: [...SAL.filter(i => i.date < '2026-10-01'), inc('2026-10-02', 1200)] },
  // a shown treat 2 days ago in eating_out, cap 10: the FIRST matching row ≤ €15 is tagged guilt-free, once
  { name: 'absolution', today: '2026-10-18', profile: profile(),
    tx: [...PAST, tx('2026-10-03', 40), tx('2026-10-16', 18, 'eating_out', 'Steirereck'), tx('2026-10-17', 4.5, 'eating_out', 'Gelateria Romano'), tx('2026-10-17', 3, 'eating_out', 'Cafe Central')], inc: SAL,
    rec: { ts: Date.parse('2026-10-16T10:00:00Z'), cycle_start: '2026-10-01', category: 'eating_out', cap: 10, tagged: null } },
  // blended fixed costs: the surplus and the pace line are both computed net of them
  { name: 'blendedFixed', today: '2026-10-18', profile: profile({ charts_include_fixed: true }), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL, model: GELATO },
  // the 7-day cooldown on its own: shown 5 days ago but in the PREVIOUS cycle — still too soon
  { name: 'cooldownWeek', today: '2026-10-09', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL, model: GELATO,
    rec: { ts: Date.parse('2026-10-04T09:00:00Z'), cycle_start: '2026-09-01', category: 'eating_out', cap: 10, tagged: null } },
  // ... and 9 days ago: the cooldown is over, ask again
  { name: 'cooldownOver', today: '2026-10-09', profile: profile(), tx: [...PAST, tx('2026-10-03', 40)], inc: SAL, model: GELATO,
    rec: { ts: Date.parse('2026-09-30T09:00:00Z'), cycle_start: '2026-09-01', category: 'eating_out', cap: 10, tagged: null } },
  // eating out on pace for ~€131 against a usual €90: 1.45×, over the 1.35 line
  { name: 'catHighEdge', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-03', 40), tx('2026-10-06', 76, 'eating_out', 'Cafe Central')], inc: SAL },
  // €8 under the even-pace line: inside the ±€15 band, so no pace insight at all
  { name: 'paceBand', today: '2026-10-18', profile: profile(), tx: [...PAST, tx('2026-10-02', 860, 'other', 'Ikea')], inc: SAL },
];

const out = [];
for (const s of scenarios) out.push({ ...s, expect: await run(s) });
const path = 'native/ios/JadeApp/Tests/JadeCoreTests/insights_vectors.json';
writeFileSync(path, JSON.stringify({ generatedFrom: 'web/app.html generateInsights + maybeSuggestTreat + applyTreatAbsolution (model stubbed)', scenarios: out }, null, 1) + '\n');
console.log(`wrote ${out.length} scenarios to ${path}`);
for (const s of out) {
  const e = s.expect;
  console.log(`  ${s.name.padEnd(15)} ${e.insights.map(i => i.title.split('|')[0].replace('ins.', '')).join(', ')}`);
  console.log(`      asked ${e.asked ? `surplus ${e.asked.surplus} cap ${e.asked.cap} [${e.asked.recent_merchants.map(m => m.merchant).join(', ')}]` : 'no'} · treat ${e.treat ? JSON.stringify(e.treat) : '—'} · tagged ${JSON.stringify(e.tagged)}`);
}
