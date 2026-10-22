#!/usr/bin/env node
// Subscriptions (G9) — golden vectors for the native port.
//
// The REAL normalizeMerchant, detectSubscriptions, setSubOverride and the clean_subscriptions
// branch of runAIActions out of web/app.html, run in a vm with the store stubbed. Every row
// is a positive debit: the web's TX has no money-in rows; native's does (refunds as negative
// rows), and skips them — that case is a native-only test in SubscriptionsTests.swift.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/subs_vectors.json
// Usage:  node scratchpad/gen_subs_vectors.mjs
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
  return js.slice(m.index, i + 1).replace(/^\n/, '');
}
const clean = js.match(/if\(a\.action==='clean_subscriptions'&&Array\.isArray\(a\.exclude\)\)\{[\s\S]*?\n  \}/);
if (!clean) throw new Error('could not find clean_subscriptions');
const PIECES = ['normalizeMerchant', 'detectSubscriptions', 'setSubOverride'].map(extract).join('\n')
  + `\nasync function cleanSubs(a){${clean[0]}\n return null;}`;

async function run(s) {
  const ctx = vm.createContext({ TX: s.tx, SUBOVR: s.overrides || [], USER: { id: 'u' }, S: { view: 'cycle' }, renderSubsAudit() {} });
  ctx.sb = { from: () => ({ upsert: (row) => ({ select: () => ({ single: () => Promise.resolve({ data: row, error: null }) }) }) }) };
  vm.runInContext(PIECES + '\nthis.__api={normalizeMerchant,detectSubscriptions,cleanSubs,get SUBOVR(){return SUBOVR}};', ctx);
  const api = ctx.__api;
  const out = { subs: JSON.parse(JSON.stringify(api.detectSubscriptions())) };
  if (s.clean) {
    out.clean = { note: await api.cleanSubs({ action: 'clean_subscriptions', exclude: s.clean }),
                  overrides: JSON.parse(JSON.stringify(api.SUBOVR)).map(o => [o.merchant_key, o.status]),
                  after: JSON.parse(JSON.stringify(api.detectSubscriptions())).map(x => x.key) };
  }
  return out;
}

let n = 0;
const tx = (date, amount, merchant, category = 'other', extra = {}) => ({ id: `t${++n}`, date, amount, merchant, category, ...extra });
const monthly = (merchant, amount, months, category = 'subscriptions', day = '05') => months.map(m => tx(`2026-${m}-${day}`, amount, merchant, category));

const base = [
  ...monthly('Spotify AB', 10.99, ['07', '08', '09']),
  ...monthly('NETFLIX.COM 4412*', 13.99, ['07', '08'], 'subscriptions').concat([tx('2026-09-06', 17.99, 'NETFLIX.COM 5521*', 'subscriptions')]),  // price up
  ...monthly('McFit Wien', 24.9, ['06', '07', '08', '09'], 'fitness'),           // not a sub category, steady → in
  ...monthly('BILLA 123', 52, ['08', '09'], 'groceries').concat([tx('2026-09-20', 18.4, 'BILLA 456', 'groceries')]), // varying → out
  tx('2026-09-15', 400, 'Transfer to savings', 'other', { excluded: true }),
  tx('2026-08-15', 400, 'Transfer to savings', 'other', { excluded: true }),
  tx('2026-09-01', 59, 'Adobe Creative', 'subscriptions'),                      // one charge, sub category → in
  tx('2026-09-02', 9.99, 'iCloud', 'other'),                                    // one charge, not a sub → out
];

const S = [
  { name: 'mixed', tx: base },
  { name: 'empty', tx: [] },
  // same merchant, date and amount twice: counted once
  { name: 'duplicate rows', tx: [...monthly('Spotify AB', 10.99, ['08', '09']), tx('2026-09-05', 10.99, 'Spotify AB', 'subscriptions')] },
  // spread exactly at the 12% line and just over it (non-sub category)
  // (max−min)/median: 3.4/28.4 = 0.1197 stays in, 3.5/28.5 = 0.1228 drops out
  { name: 'spread edge', tx: [tx('2026-08-03', 25, 'Gym A', 'fitness'), tx('2026-09-03', 28.4, 'Gym A', 'fitness'),
                              tx('2026-08-03', 25, 'Gym B', 'fitness'), tx('2026-09-03', 28.5, 'Gym B', 'fitness')] },
  // two charges in ONE month of a non-sub category: not recurring
  { name: 'same month twice', tx: [tx('2026-09-03', 12, 'Kino', 'leisure'), tx('2026-09-17', 12, 'Kino', 'leisure')] },
  // overrides: excluded hides a sub; included forces a one-off in
  { name: 'overrides', tx: base, overrides: [{ merchant_key: 'spotify ab', status: 'excluded' }, { merchant_key: 'icloud', status: 'included' }] },
  // even median, creep exactly at 12%, normalisation (digits, #, *, spaces, 28 chars)
  { name: 'median and creep', tx: [tx('2026-06-01', 10, 'A Very Long Merchant Name That Goes On #12*', 'subscriptions'),
                                   tx('2026-07-01', 12, 'A Very  Long Merchant Name That Goes On 99', 'subscriptions'),
                                   tx('2026-08-01', 11, 'a very long merchant name that goes on', 'subscriptions'),
                                   tx('2026-09-01', 13.44, 'A VERY LONG MERCHANT NAME THAT GOES ON', 'subscriptions'),
                                   tx('2026-08-10', 5, 'Ten', 'subscriptions'), tx('2026-09-10', 5.61, 'Ten', 'subscriptions')] },
  // the Ask action: names as the model sends them (raw, keyed, unknown, blank, duplicate)
  { name: 'clean action', tx: base, clean: ['McFit Wien', 'netflix.com *', 'Nope', '', 'McFit Wien'] },
  { name: 'clean nothing', tx: base, clean: ['', '###'] },
];

const out = [];
for (const s of S) out.push({ ...s, expect: await run(s) });
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/subs_vectors.json', JSON.stringify({ generatedFrom: 'web/app.html normalizeMerchant + detectSubscriptions + clean_subscriptions', scenarios: out }, null, 1) + '\n');
for (const s of out) {
  console.log(`- ${s.name}: ${s.expect.subs.map(x => `${x.key}=${x.monthly}${x.crept ? '↑' : ''}(${x.count}/${x.months}m, med ${x.perCharge})`).join(', ') || 'none'}`);
  if (s.expect.clean) console.log(`    clean → ${s.expect.clean.note} | ${JSON.stringify(s.expect.clean.overrides)}`);
}
