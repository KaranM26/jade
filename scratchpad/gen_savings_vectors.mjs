#!/usr/bin/env node
// Savings (G10) — golden vectors for the native port.
//
// The REAL bankBal, savingsTotals, treeHealth, treeTier, TREE_CLUSTERS/TREE_LAYOUT, moneyTree
// and updateProjection out of web/app.html, run in a vm. moneyTree returns SVG: the number of
// leaves drawn per cluster is read back from it. updateProjection writes into DOM stubs; its
// summary is read from the t() call it makes. TREE_LAYOUT's LCG multiplies past 2^53 in a JS
// double, so the leaf geometry is exported too — the port has to reproduce that rounding.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/savings_vectors.json
// Usage:  node scratchpad/gen_savings_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|let|function)\\s+${name}\\s*[=(]`, 'g');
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
// the tree's constants are one contiguous block: TREE_CLUSTERS through the TREE_TOTAL line
const t0 = js.indexOf('const TREE_CLUSTERS='), t1 = js.indexOf('\n', js.indexOf('const TREE_TOTAL='));
const PIECES = js.slice(t0, t1) + '\n' + ['bankBal', 'savingsTotals', 'treeHealth', 'treeTier', 'jadeLeaf', 'moneyTree', 'updateProjection']
  .map(extract).join('\n');

function run(s) {
  const calls = [];
  const els = { 'sv-monthly': { value: String(s.monthly) }, 'sv-rate': { value: String(s.rate) }, 'sv-summary': { innerHTML: '' } };
  const ctx = vm.createContext({
    BANKCONN: s.banks || [], HOLD: s.holdings || [], P: s.profile, B: { income: s.profile.income || 0 },
    SAV: { monthly: null, rate: 5, years: s.years, chart: null }, CUR: '€', window: {},
    t: (k, v) => { calls.push([k, v || null]); return k; },
    document: { getElementById: (id) => els[id] },
  });
  vm.runInContext(PIECES + `
    const tt = savingsTotals(), th = treeHealth();
    globalThis.__out = { totals: tt, health: th, tier: treeTier(th.h) };
    const svg = moneyTree(th.h);
    globalThis.__out.leavesPerCluster = [...svg.matchAll(/class="tree-cluster"[^>]*>([\\s\\S]*?)<\\/g><\\/g>(?=<g transform|\\s*<\\/g><\\/g>)/g)].map(m => (m[1].match(/<ellipse rx=/g) || []).length);
    globalThis.__out.leavesShown = (svg.match(/<ellipse rx=/g) || []).length;
    updateProjection();
    globalThis.__out.sav = { monthly: SAV.monthly, rate: SAV.rate, years: SAV.years };
    globalThis.__layout = TREE_LAYOUT; globalThis.__total = TREE_TOTAL;`, ctx);
  const out = ctx.__out;
  out.tier = calls.find(c => /^tree\.t\d/.test(c[0]))[0];
  out.summary = calls.find(c => c[0] === 'sav.summary')[1];
  return { out, layout: ctx.__layout, total: ctx.__total };
}

const bank = (uid, balance, adj, extra = {}) => ({ id: uid, account_uid: uid, bank_name: 'Erste', iban_masked: 'AT••12', balance, balance_adj: adj, ...extra });
const S = [
  { name: 'nothing', profile: { income: 2600 }, monthly: 300, rate: 5, years: 10 },
  { name: 'bank only', profile: { income: 2600 }, banks: [bank('a', 1840.55, 0)], monthly: 300, rate: 5, years: 10 },
  // an adjustment (drawing frame) subtracts; a bank that never reported counts as 0
  { name: 'adjusted and unreported', profile: { income: 2600, savings_extra: 500 }, banks: [bank('a', 3200, 1500), bank('b', null, 0), bank('c', -120.4, '0')], monthly: 100, rate: 7, years: 20 },
  { name: 'portfolio', profile: { income: 3000, savings_extra: '250.5' }, banks: [bank('a', 4000, 0)],
    holdings: [{ qty: 3, current_price: 101.25 }, { qty: 0.5, current_price: 4000 }], monthly: 0, rate: 0, years: 5 },
  // no income: the target falls back to €6000
  { name: 'no income', profile: { income: 0 }, banks: [bank('a', 2999, 0)], monthly: 50, rate: 3.5, years: 30 },
  // over the target: h caps at 1, the full tree
  { name: 'thriving', profile: { income: 1000 }, banks: [bank('a', 12000, 0)], monthly: 500, rate: -2, years: 10 },
  // negative net: h floors at 0, at least 3 leaves still drawn
  { name: 'negative', profile: { income: 2000 }, banks: [bank('a', -900, 0)], monthly: 200, rate: 25, years: 50 },
  // each tier boundary: h = .10 / .30 / .55 / .85 exactly (income 1000 → target 3000)
  ...[300, 900, 1650, 2550, 299.99].map(v => ({ name: `tier edge ${v}`, profile: { income: 1000 }, banks: [bank('a', v, 0)], monthly: 10, rate: 5, years: 1 })),
];
const runs = S.map(s => ({ s, r: run(s) }));
const out = {
  generatedFrom: 'web/app.html bankBal + savingsTotals + treeHealth + treeTier + TREE_LAYOUT + moneyTree + updateProjection',
  layout: runs[0].r.layout.map(c => ({ bx: c.bx, by: c.by, leaves: c.leaves.map(l => ({ dx: l.dx, dy: l.dy, rot: l.rot, shade: l.shade, sc: l.sc })) })),
  total: runs[0].r.total,
  scenarios: runs.map(({ s, r }) => ({ ...s, expect: r.out })),
};
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/savings_vectors.json', JSON.stringify(out, null, 1) + '\n');
console.log('tree total', out.total, 'clusters', out.layout.length);
for (const { s, r } of runs) {
  const o = r.out;
  console.log(`- ${s.name.padEnd(24)} bank ${o.totals.bank} pf ${o.totals.pf} extra ${o.totals.extra} = ${o.totals.total} | h ${o.health.h.toFixed(4)} ${o.tier} leaves ${o.leavesShown} [${o.leavesPerCluster}] | ${o.summary.end} (+${o.summary.interest})`);
}
