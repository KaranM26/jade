#!/usr/bin/env node
// C4 — golden vectors for the all-merchants review: the REAL merchantGroups, merchantExcluded
// and cleanMerchant from web/app.html, run in a vm over fixed TX/INC lists.
// Output: native/ios/JadeApp/Tests/JadeCoreTests/merchant_groups_vectors.json
// Usage:  node scratchpad/gen_merchant_groups_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const m = new RegExp(`(?:^|\\n)function\\s+${name}\\s*\\(`).exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  let i = m.index + m[0].length; while (js[i] !== '{') i++;
  let depth = 0;
  for (; i < js.length; i++) { if (js[i] === '{') depth++; else if (js[i] === '}') { depth--; if (!depth) break; } }
  return js.slice(m.index, i + 1);
}
const CODE = ['cleanMerchant', 'merchantGroups', 'merchantExcluded'].map(extract).join('\n');
const tx = (id, merchant, amount, category, excluded = false) => ({ id, merchant, amount, category, excluded, date: '2026-10-0' + (1 + (+id.slice(1) % 9)) });
const scenarios = [
  { name: 'other first, then by count; label is the first row seen', tx: [
    tx('t1', 'BILLA 1234 Wien', 12.5, 'groceries'), tx('t2', 'Billa 0099', 30, 'groceries'), tx('t3', 'SPAR', 9, 'groceries'),
    tx('t4', 'Mystery Shop', 5, 'other'), tx('t5', 'Netflix.com', 12.99, 'subscriptions'), tx('t6', 'netflix com', 12.99, 'subscriptions'), tx('t7', 'Netflix', 12.99, 'subscriptions'),
    tx('t8', 'Unknown thing', -4, 'other') ], inc: [{ label: 'BILLA refund' }, { label: 'Billa' }] },
  { name: 'tie on categories keeps the first one seen', tx: [
    tx('t1', 'Amazon', 20, 'shopping'), tx('t2', 'Amazon', 15, 'groceries'), tx('t3', 'Amazon', 8, 'groceries'), tx('t4', 'Amazon', 9, 'shopping'),
    tx('t5', 'DM', 3, 'personal'), tx('t6', 'dm 22', 4, 'other') ], inc: [] },
  { name: 'excluded only when every row is', tx: [
    tx('t1', 'Revolut transfer', 100, 'other', true), tx('t2', 'Revolut Transfer', 50, 'other', true),
    tx('t3', 'Card payment', 300, 'other', true), tx('t4', 'Card payment', 20, 'shopping', false),
    tx('t5', '', 7, 'other'), tx('t6', '1234', 2, 'eating'),
    tx('t7', 'Wise transfer', 60, 'other', true), { id: 't8', merchant: 'Wise Transfer', amount: 5, category: 'other', date: '2026-10-08' } ], inc: [] },  // no `excluded` field: counts
  { name: 'equal counts keep first-seen order', tx: [
    tx('t1', 'Zara', 40, 'shopping'), tx('t2', 'Apple', 1, 'shopping'), tx('t3', 'Mueller', 4, 'personal'),
    tx('t4', 'Café Ümlaut', 3.5, 'eating'), tx('t5', 'cafe umlaut', 3.5, 'eating') ], inc: [] },
];
const out = { generated: 'scratchpad/gen_merchant_groups_vectors.mjs', scenarios: [] };
for (const sc of scenarios) {
  const ctx = vm.createContext({ TX: sc.tx, INC: sc.inc, Math, Object, String });
  vm.runInContext(CODE, ctx);
  const groups = vm.runInContext('merchantGroups()', ctx).map(g => ({ key: g.key, label: g.label, count: g.count, total: g.total, cat: g.cat, incCount: g.incCount, excluded: ctx.merchantExcluded(g.key) }));
  out.scenarios.push({ name: sc.name, tx: sc.tx, inc: sc.inc, groups });
}
const dest = 'native/ios/JadeApp/Tests/JadeCoreTests/merchant_groups_vectors.json';
writeFileSync(dest, JSON.stringify(out, null, 1) + '\n');
for (const s of out.scenarios) { console.log('##', s.name); for (const g of s.groups) console.log(' ', g.cat.padEnd(14), String(g.count).padStart(2), g.total.toFixed(2).padStart(7), g.excluded ? 'EXCL' : '    ', JSON.stringify(g.key), '|', g.label); }
