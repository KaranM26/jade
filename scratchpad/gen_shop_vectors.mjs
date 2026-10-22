#!/usr/bin/env node
// Smart Shop (G2) — golden vectors for the native port.
//
// The REAL daysUntilDue, pantryStatus, renderShop (its figures read back from the t() calls
// and statStrip cells it makes), medianGapDays, logPantryBought, learnPantryFromReceipt and the
// add_pantry_items branch of runAIActions out of web/app.html, run in a vm.
//
// `today` is pinned to 09:00 local: daysUntilDue rounds (due − now) in fractional days, so
// after noon the web counts one day fewer (the same noon bug cycleDaysInfo fixed). Native
// counts whole calendar days, which is what the morning figure is.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/shop_vectors.json
// Usage:  node scratchpad/gen_shop_vectors.mjs
process.env.TZ = 'UTC';
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|function|async function)\\s+${name}\\s*[=(]`, 'g');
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
const add = js.match(/  if\(a\.action!=='add_pantry_items'[\s\S]*?Check the Smart Shop tab\.';/);
if (!add) throw new Error('could not find add_pantry_items');
const PIECES = ['CATS', 'FIXED_CAT', 'cycleBoundsOffset', 'computeCycles', 'cycleDaysInfo', 'fixedExpensesList', 'buildB',
  'getAllCats', 'chartsFixedOn', 'getCycleTotals', 'histCatAverages', 'daysUntilDue', 'pantryStatus', 'renderShop',
  'medianGapDays', 'logPantryBought', 'learnPantryFromReceipt', 'enabledModules'].map(extract).join('\n')
  + `\nasync function addPantry(a){\n${add[0]}\n}`;

async function run(s) {
  const nowISO = s.today + 'T09:00:00Z';
  const calls = [], strips = [], writes = [];
  let html = '';
  const ctx = vm.createContext({
    console,
    today: new Date(nowISO), todayStr: s.today,
    Date: class extends Date {
      constructor(...a) { super(...(a.length ? a : [nowISO])); }
      static now() { return Date.parse(nowISO); }
    },
    t: (k, v) => { calls.push([k, v || null]); return k + (v ? JSON.stringify(v) : ''); },
    statStrip: (cells) => { strips.push(cells.filter(Boolean).map(c => [c[0], c[1]])); return ''; },
    ic: () => '', esc: (x) => String(x), fmtDate: (x) => x, emptyState: () => '', renderTabs() {},
    document: { getElementById: () => ({ set innerHTML(v) { html = v; } }) },
    CUR: '€', P: s.profile, TX: s.tx || [], INC: [], CUSTOM_CATS: [], DEMO: false, PANTRY: JSON.parse(JSON.stringify(s.pantry || [])),
    USER: { id: 'u' }, MODULES: { shop: {}, plan: {} },
    nameLoc: () => 'en-AT',
    fmtISO: (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`,
  });
  // the store stub: update/insert apply to PANTRY rows; profiles update writes enabled_modules
  let nid = 0;
  ctx.sb = { from: (t) => ({
    update: (row) => ({ eq: (_c, id) => { writes.push({ t, id, ...row }); const r = Promise.resolve({ error: null });
      r.select = () => ({ single: () => Promise.resolve({ data: { ...ctx.P, ...row }, error: null }) }); return r; } }),
    insert: (rows) => ({ select: () => Promise.resolve({ data: rows.map(r => ({ id: 'n' + (++nid), ...r })), error: null }) }),
  }) };
  vm.runInContext(PIECES + `
    var B = buildB(); var CYCLES = computeCycles();
    globalThis.__api = { daysUntilDue, pantryStatus, renderShop, medianGapDays, logPantryBought, learnPantryFromReceipt, addPantry,
      get PANTRY(){return PANTRY}, get P(){return P} };`, ctx);
  const api = ctx.__api;
  const out = {};
  out.items = api.PANTRY.map(i => ({ id: i.id, days: api.daysUntilDue(i), status: api.pantryStatus(api.daysUntilDue(i)) }));
  api.renderShop();
  const get = (k) => (calls.find(c => c[0] === k) || [null, null])[1];
  out.hero = { pctUsed: get('shop.pctUsed').n, ofWeek: get('shop.ofWeek'), strip: strips[0],
               badge: /background:var\(--grn\)/.test(html.split('ah-badge')[1] || '') ? 'good' : /var\(--gold\)/.test(html.split('ah-badge')[1] || '') ? 'warn' : 'bad',
               left: (html.match(/class="ah-amount">€(-?\d+)/) || [])[1] };
  out.shoppingList = [...html.matchAll(/class="shop-list-item"><div class="item-name"><span>[^<]*<\/span><span>([^<]*)<\/span>/g)].map(m => m[1]);
  out.shoppingTotal = (html.match(/shop\.estTotal<\/span><span class="big">€([\d.]+)/) || [])[1] || null;
  out.pantryOrder = [...html.matchAll(/class="pantry-name">([^<]*)</g)].map(m => m[1]);
  out.learnedTags = [...html.matchAll(/class="pantry-name">([^<]*)<\/div><div class="pantry-meta">([^<]*)</g)].filter(m => m[2].includes('shop.learned')).map(m => m[1]);
  if (s.medians) out.medians = s.medians.map(d => api.medianGapDays(d));
  if (s.bought) {
    for (const [id, date, price] of s.bought) { const it = api.PANTRY.find(x => x.id === id); await api.logPantryBought(it, date, price); }
    out.afterBought = api.PANTRY.map(i => ({ id: i.id, last_bought: i.last_bought, freq_days: i.freq_days, price: i.price, bought_log: i.bought_log || [] }));
  }
  if (s.receipt) {
    out.receipt = { matched: await api.learnPantryFromReceipt(s.receipt.text, s.receipt.date),
                    after: api.PANTRY.map(i => ({ id: i.id, last_bought: i.last_bought, freq_days: i.freq_days, price: i.price, bought_log: i.bought_log || [] })) };
  }
  if (s.ask) {
    const before = api.PANTRY.length;
    const note = await api.addPantry({ action: 'add_pantry_items', items: s.ask.items });
    out.ask = { note, added: api.PANTRY.slice(before).map(r => ({ emoji: r.emoji, name: r.name, price: r.price, freq_days: r.freq_days, last_bought: r.last_bought })),
                enabled: api.P.enabled_modules };
  }
  return out;
}

let n = 0;
const tx = (date, amount, category = 'groceries', merchant = 'BILLA') => ({ id: `t${++n}`, date, amount, category, merchant });
const profile = (extra = {}) => ({ income: 2600, invest_goal: 300, cycle_day: 1, fixed_expenses: [{ label: 'Rent', amount: 780 }], enabled_modules: ['plan'], ...extra });
const item = (id, name, freq, last, price, extra = {}) => ({ id, emoji: '🛒', name, freq_days: freq, last_bought: last, price, ...extra });
const PAST = ['2026-07', '2026-08', '2026-09'].flatMap(m => [tx(`${m}-03`, 60), tx(`${m}-12`, 55), tx(`${m}-20`, 40, 'eating_out', 'Cafe'), tx(`${m}-22`, 120, 'shopping', 'Zara')]);
const pantry = [
  item('a', 'Milk', 7, '2026-10-10', 1.29),          // 2 days overdue
  item('b', 'Rice 1kg', 21, '2026-10-01', 2.49),     // due in 1
  item('c', 'Coffee beans', 14, '2026-10-18', 9.99), // due in 13 → ok
  item('d', 'Eggs', 10, '2026-10-09', 3.2),          // due today (day 0) → soon
  item('e', 'Olive oil', 30, '2026-09-28', '7.5', { bought_log: ['2026-07-30', '2026-08-29', '2026-09-28'] }), // learned, price as text
];
const S = [
  { name: 'mixed pantry', today: '2026-10-19', profile: profile(), tx: [...PAST, tx('2026-10-02', 48), tx('2026-10-09', 61.3), tx('2026-10-16', 39)], pantry },
  { name: 'empty, no history', today: '2026-10-19', profile: profile(), tx: [], pantry: [] },
  // groceries far over the weekly share: bad badge, negative left
  { name: 'over the week', today: '2026-10-05', profile: profile(), tx: [...PAST, tx('2026-10-02', 140), tx('2026-10-04', 95)], pantry: [item('x', 'Bread', 3, '2026-10-01', 2.1)] },
  // the share is clamped to 0.8 when groceries are almost everything
  { name: 'share clamp', today: '2026-10-19', profile: profile(), tx: [...['07', '08', '09'].map(m => tx(`2026-${m}-05`, 500)), tx('2026-10-03', 20)], pantry: [] },
  { name: 'median gaps', today: '2026-10-19', profile: profile(), tx: [], pantry: [],
    medians: [[], ['2026-10-01'], ['2026-10-01', '2026-10-01'], ['2026-10-01', '2026-10-08', '2026-10-22'], ['2026-01-01', '2026-09-01'], ['2026-10-03', '2026-10-01', '2026-10-10', '2026-10-06']] },
  // Just bought (price 0 keeps the price); three logs on a new cadence adapt freq_days; a deal moves the price 40%
  { name: 'bought', today: '2026-10-19', profile: profile(), tx: [], pantry: [
      item('m', 'Milk', 7, '2026-10-12', 1.29, { bought_log: ['2026-10-05', '2026-10-12'] }),
      item('r', 'Rice', 21, '2026-09-20', 2.49), item('o', 'Oats', 14, '2026-10-01', 0, { bought_log: ['2026-09-17', '2026-10-01'] }),
      // the 20% line: every 10 days, bought every 13 → 30% off, adapts; every 11 days, bought every 13 → 18%, stays
      item('p', 'Pasta', 10, '2026-10-06', 1.1, { bought_log: ['2026-09-23', '2026-10-06'] }),
      item('q', 'Yoghurt', 11, '2026-10-06', 0.9, { bought_log: ['2026-09-23', '2026-10-06'] })],
    bought: [['m', '2026-10-19', 0], ['r', '2026-10-01', 1.99], ['o', '2026-10-15', 3.4], ['o', '2026-10-15', 3.4], ['p', '2026-10-19', 0], ['q', '2026-10-19', 0]] },
  // receipt lines: full name, first word (≥4 letters), comma prices, short names skipped, no match
  { name: 'receipt', today: '2026-10-19', profile: profile(), tx: [], pantry: [
      item('a', 'Milk', 7, '2026-10-10', 1.29), item('b', 'Rice 1kg', 21, '2026-10-01', 2.49), item('c', 'Coffee beans', 14, '2026-10-18', 9.99),
      item('d', 'Tea', 30, '2026-10-01', 3), item('e', 'Greek Yoghurt', 7, '2026-10-12', 2.29),
      item('f', 'Oat milk', 7, '2026-10-12', 1.99)],   // a 3-letter first word never matches alone: 'OAT DRINK' stays unmatched
    receipt: { date: '2026-10-18', text: 'BILLA AG\nVOLLMILCH 1L        1,19\nRICE 1KG BASMATI    2,79\nCOFFEE  STRONG 500G   11.49\nTEA LIPTON 1,99\nGREEK STYLE    0,99\nOAT DRINK 1,49\nSUMME 18,45' } },
  // the Ask action: clamps, emoji, blank names dropped, module switched on
  { name: 'ask add', today: '2026-10-19', profile: profile(), tx: [], pantry: [], ask: { items: [
      { name: 'Rice 1kg', emoji: '🍚', price: 2.49, freq_days: 21 }, { name: 'Milk', price: '1.3', freq_days: '0' },
      { name: '', price: 3 }, { name: 'Caviar', emoji: '  ', price: 900, freq_days: 400 }] } },
];
const out = [];
for (const s of S) out.push({ ...s, expect: await run(s) });
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/shop_vectors.json', JSON.stringify({ generatedFrom: 'web/app.html Smart Shop', scenarios: out }, null, 1) + '\n');
for (const s of out) {
  const e = s.expect;
  console.log(`- ${s.name}: ${e.items.map(i => `${i.id}:${i.days}/${i.status}`).join(' ')} | ${e.hero.badge} ${e.hero.pctUsed}% left ${e.hero.left} ${JSON.stringify(e.hero.strip)} | list ${e.shoppingList} = ${e.shoppingTotal} | order ${e.pantryOrder}`);
  if (e.medians) console.log('    medians', JSON.stringify(e.medians));
  if (e.afterBought) console.log('    bought', JSON.stringify(e.afterBought));
  if (e.receipt) console.log('    receipt', JSON.stringify(e.receipt));
  if (e.ask) console.log('    ask', JSON.stringify(e.ask));
}
