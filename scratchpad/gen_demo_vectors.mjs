#!/usr/bin/env node
// Demo mode (A4) — golden vectors for the native port.
//
// The REAL makeDemoSb + demoSeries out of web/app.html, run in a vm with a frozen clock
// (a Date whose no-argument constructor and Date.now() return the scenario's instant) and a
// counter for crypto.randomUUID, so ids are stable. Each scenario records the whole demo DB
// the shim boots with, and every canned edge-function answer for a set of request bodies.
//
// Run under TZ=Europe/Vienna: the web builds its dates from LOCAL getters (getDate,
// setDate), and the 2026-03-30 scenario crosses the spring DST change on purpose.
//
// Scenarios are taken at 09:00. One extra at 15:00 shows the web's afternoon bug: DAYS_IN
// rounds (now - cycleStartMidnight), so after midday it counts one day more and the demo
// carries a transaction dated TOMORROW. The native port counts whole days (the 09:00 answer).
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/demo_vectors.json
// Usage:  TZ=Europe/Vienna node scratchpad/gen_demo_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

if (process.env.TZ !== 'Europe/Vienna') { console.error('run with TZ=Europe/Vienna'); process.exit(1); }
const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const m = new RegExp(`(?:^|\\n)(?:async\\s+)?function\\s+${name}\\s*\\(`).exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  let i = m.index + m[0].length; while (js[i] !== '{') i++;
  let depth = 0;
  for (; i < js.length; i++) { if (js[i] === '{') depth++; else if (js[i] === '}') { depth--; if (!depth) break; } }
  return js.slice(m.index, i + 1);
}

const CALLS = [
  ['quotes', { symbols: ['VWCE', 'aapl', 'NVDA', 'VUSA', 'ZZZ'] }],
  ['market', { op: 'history', symbols: ['VWCE', 'AAPL', 'VUSA', 'NVDA', 'ZZZ'] }],
  ['market', { op: 'fundamentals', symbols: ['AAPL', 'NVDA', 'VWCE', 'VUSA', 'ZZZ'] }],
  ['market', { op: 'news', symbols: ['AAPL', 'NVDA', 'VWCE', 'ZZZ'] }],
  ['market', { op: 'search', q: 'apple' }],
  ['stock-read', { symbol: 'AAPL' }],
  ['stock-read', { symbol: 'aapl', position: { pct: 12.3, month: '2025-03', basis: 'bought' } }],
  ['stock-read', { symbol: 'VWCE', position: { pct: -4, month: '2026-01', basis: 'added' } }],
  ['stock-read', { symbol: 'NVDA', position: { pct: 0, month: '2025-12', basis: 'bought' } }],
  ['stock-read', { symbol: 'ZZZ' }],
  ['stock-read', { symbol: 'ZZZ', position: { pct: 5, month: '2025-01', basis: 'bought' } }],
  ['discover', { watchlist: [{ symbol: 'VUSA', name: 'x' }], lang: 'en' }],
  ['merchant-dict', { op: 'lookup', keys: ['billa'] }],
  ['entitlement', {}],
  ['suggest-treat', {}],
  ['analyze-portfolio', {}],
  ['ask-finly', { question: 'How am I doing?' }],
  ['ask-finly', { question: 'x', kind: 'cycle_check' }],
  ['parse-statement', { texts: ['x'] }],
  ['parse-receipt', {}],
  ['categorize', { items: [] }],
  ['bank', { op: 'list_banks', country: 'AT' }],
];

async function run(at) {
  const NOW = new Date(at).getTime();
  class FrozenDate extends Date {
    constructor(...a) { if (a.length) super(...a); else super(NOW); }
    static now() { return NOW; }
  }
  let n = 0;
  const ctx = vm.createContext({
    Math, Number, String, JSON, Object, Array, Promise, console, Date: FrozenDate,
    crypto: { randomUUID: () => 'id' + (++n) }, APP_NAME: 'Jade', location: {},
  });
  vm.runInContext(`${extract('makeDemoSb')}\n${extract('demoSeries')}\nglobalThis.API={sb:makeDemoSb(),demoSeries};`, ctx);
  const sb = ctx.API.sb;
  const db = {};
  for (const t of ['profiles', 'transactions', 'incomes', 'pantry_items', 'custom_categories', 'holdings', 'bank_connections',
    'subscription_overrides', 'watchlist', 'price_targets', 'debts', 'upcoming', 'pf_reviews']) {
    db[t] = await new Promise(r => sb.from(t).select('*').then(r)).then(x => x.data);
  }
  const calls = [];
  for (const [name, body] of CALLS) calls.push({ name, body, data: (await sb.functions.invoke(name, { body })).data });
  return JSON.parse(JSON.stringify({ at, db, calls }));
}

const AT = ['2026-10-24T09:00:00', '2026-10-05T09:00:00', '2026-01-10T09:00:00', '2026-03-03T09:00:00',
  '2026-03-01T09:00:00', '2024-03-01T09:00:00', '2026-03-31T09:00:00', '2026-03-30T09:00:00', '2026-07-20T09:00:00',
  '2026-12-31T09:00:00'];
const scenarios = [];
for (const at of AT) scenarios.push(await run(at));
const afternoon = await run('2026-10-24T15:00:00');
const out = { tz: 'Europe/Vienna', scenarios, afternoon };
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/demo_vectors.json', JSON.stringify(out));
const s0 = scenarios[0];
console.log(`${scenarios.length} scenarios; ${s0.db.transactions.length} transactions on ${s0.at}, cycle_day ${s0.db.profiles[0].cycle_day}`);
const tomorrow = afternoon.db.transactions.filter(t => t.date > '2026-10-24').length;
console.log(`15:00 run: ${afternoon.db.transactions.length} transactions, ${tomorrow} dated after today (the web's afternoon bug)`);
