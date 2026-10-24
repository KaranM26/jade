#!/usr/bin/env node
// Multi-market FX (A7) — golden vectors for the native port.
//
// The REAL FX_TO_EUR table, fetchFxRates, toBase, normalizeCurrencies and fixCurrenciesBtn's
// toast out of web/app.html, run in a vm with a stubbed fetch (a real Frankfurter snapshot of
// 2026-10-23, a failure, or a too-short answer) and a stubbed store. Each scenario records the
// rows after the run, the count, the toast, the URL fetched (and that nothing else was sent),
// plus toBase spot checks against both rate maps.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/fx_vectors.json
// Usage:  node scratchpad/gen_fx_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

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
const table = /const FX_TO_EUR=\{[^}]*\};/.exec(js)[0];

// api.frankfurter.app/latest?from=EUR, 2026-10-23 (it 301s to api.frankfurter.dev/v1/latest)
const LIVE = { amount: 1.0, base: 'EUR', date: '2026-10-23', rates: { AUD: 1.5939, BRL: 5.6485, CAD: 1.5665, CHF: 0.9227, CNY: 7.466, CZK: 24.327, DKK: 7.4748, GBP: 0.83728, HKD: 8.7793, HUF: 366.73, IDR: 20268.06, ILS: 3.4939, INR: 106.272, ISK: 136.2, JPY: 175.51, KRW: 1482.46, MXN: 21.0226, MYR: 4.5729, NOK: 10.4665, NZD: 1.9682, PHP: 71.235, PLN: 4.3945, RON: 5.3492, SEK: 11.131, SGD: 1.431, THB: 37.771, TRY: 55.6715, USD: 1.1193, ZAR: 18.5777 } };
const SHORT = { rates: { USD: 1.1193, GBP: 0.83728, CHF: 0.9227, JPY: 0, SEK: -1 } }; // 4 usable incl. EUR → too few
const FEEDS = { live: LIVE, short: SHORT, down: null };

function run(s) {
  const log = { fetched: [], toast: null };
  const ctx = vm.createContext({
    Math, Number, String, JSON, Object, Array, Promise, console,
    fetch: async (url, opts) => { log.fetched.push({ url, opts: opts ?? null }); const f = FEEDS[s.feed]; if (!f) throw new Error('offline'); return { ok: true, json: async () => f }; },
    sb: { from: () => { const c = { update: () => c, eq: async () => ({ error: null }) }; return c; } },
    refreshData() {}, renderCycle() {}, openCategorizeModal() {},
    document: { getElementById: () => ({ children: [] }) },
    toast: m => { log.toast = m; },
  });
  vm.runInContext(`var P=null,TX=[],INC=[];
${table}
let FX_LIVE=null;
${extract('fetchFxRates')}
${extract('toBase')}
${extract('normalizeCurrencies')}
${extract('fixCurrenciesBtn')}
globalThis.API={set(p,t,i){P=p;TX=t;INC=i;},get(){return{TX,INC,FX_LIVE};},toBase,fixCurrenciesBtn,fetchFxRates};`, ctx);
  const A = ctx.API;
  A.set(s.profile, JSON.parse(JSON.stringify(s.tx)), JSON.parse(JSON.stringify(s.inc)));
  return A.fixCurrenciesBtn(null).then(() => {
    const g = A.get();
    const checks = (s.toBase || []).map(([amt, cur]) => ({ amt, cur, out: A.toBase(amt, cur) }));
    const m = /Converted (\d+)/.exec(log.toast);
    return { tx: g.TX, inc: g.INC, n: m ? +m[1] : 0, toast: log.toast, fetched: log.fetched, live: !!g.FX_LIVE, toBase: checks };
  });
}

const tx = (id, amount, currency, merchant = 'Shop') => ({ id, date: '2026-10-20', amount, currency, merchant, category: 'other' });
const inc = (id, amount, currency, label = 'Salary') => ({ id, date: '2026-10-01', amount, currency, label });
const LONG = 'AMAZON MARKETPLACE EU SARL LUXEMBOURG ORDER 302-7788123-4455667 REF 99887766 PAYMENT';
const S = [
  { name: 'eur base, live rates', feed: 'live', profile: { currency: 'EUR' },
    tx: [tx('a', 32906, 'INR', 'Taj Hotel Mumbai'), tx('b', 12.5, 'USD', 'Uber'), tx('c', 40, 'EUR'), tx('d', 9.99, null), tx('e', 100, 'thb', 'Bangkok 7-Eleven'), tx('f', 5, 'XYZ', 'Mystery')],
    inc: [inc('i1', 1000, 'GBP'), inc('i2', 2600, 'EUR')],
    toBase: [[100, 'USD'], [100, 'thb'], [100, null], [100, 'XYZ'], [-12.34, 'GBP']] },
  // offline: the static table; THB/MXN are not in it so they stay as they are
  { name: 'eur base, offline', feed: 'down', profile: { currency: 'EUR' },
    tx: [tx('a', 32906, 'INR', 'Taj Hotel Mumbai'), tx('b', 12.5, 'USD', 'Uber'), tx('e', 100, 'THB'), tx('g', 3000, 'JPY', 'Lawson')],
    inc: [inc('i1', 1000, 'GBP')],
    toBase: [[100, 'USD'], [100, 'THB'], [1, 'HRK']] },
  { name: 'too few live rates falls back', feed: 'short', profile: { currency: 'EUR' },
    tx: [tx('b', 12.5, 'USD'), tx('e', 100, 'THB')], inc: [], toBase: [[100, 'USD']] },
  // a non-EUR base converts EUR rows too
  { name: 'gbp base', feed: 'live', profile: { currency: 'GBP' },
    tx: [tx('a', 40, 'EUR', 'Lidl Wien'), tx('b', 20, 'GBP'), tx('c', 15, 'USD', 'Netflix'), tx('d', 7, undefined)],
    inc: [inc('i1', 500, 'EUR')], toBase: [[40, 'EUR'], [15, 'USD'], [7, 'GBP']] },
  { name: 'lowercase base', feed: 'live', profile: { currency: 'usd' },
    tx: [tx('a', 10, 'EUR'), tx('b', 10, 'USD')], inc: [], toBase: [[10, 'EUR']] },
  { name: 'no profile currency', feed: 'live', profile: {},
    tx: [tx('a', 10, 'CHF', 'Migros')], inc: [], toBase: [[10, 'CHF']] },
  // a base the rate map does not know: nothing may be relabelled
  { name: 'unknown base', feed: 'live', profile: { currency: 'XAF' },
    tx: [tx('a', 10, 'EUR'), tx('b', 10, 'USD')], inc: [inc('i1', 10, 'EUR')], toBase: [[10, 'EUR']] },
  { name: 'merchant notes', feed: 'live', profile: { currency: 'EUR' },
    tx: [tx('a', 25, 'USD', LONG), tx('b', 25, 'USD', 'Hotel (120.00 USD)'), tx('c', 1234567.891, 'HUF', 'X'), tx('d', 25, 'USD', ''),
      tx('e', -18.4, 'USD', 'Refund Amazon'), tx('f', 0, 'USD', 'Zero'), tx('g', '19.90', 'CHF', 'String amount'), tx('h', 'abc', 'USD', 'Bad amount'),
      tx('i', 25, 'USD', 'Café Zürich ☕ Bahnhofstraße 1 Filiale Hauptbahnhof Untergeschoss Ausgang Süd'), tx('j', 25, '', 'Blank currency')],
    inc: [inc('i1', 0.005, 'USD'), inc('i2', -50, 'GBP')], toBase: [] },
  // Math.round(x*100)/100 rounds a half toward +∞ — positive and negative ties
  { name: 'rounding ties', feed: 'down', profile: { currency: 'EUR' },
    tx: [tx('a', 0.0625, 'USD'), tx('b', -0.0625, 'USD'), tx('c', 1.125, 'EUR'), tx('d', 2.5, 'GBP'), tx('e', 0.1, 'HUF'), tx('f', 3, 'HUF')],
    inc: [], toBase: [[0.0625, 'USD'], [-0.0625, 'USD']] },
  { name: 'nothing to convert', feed: 'live', profile: { currency: 'EUR' },
    tx: [tx('a', 10, 'EUR'), tx('b', 10, null)], inc: [inc('i1', 10, 'EUR')], toBase: [] },
  { name: 'one entry', feed: 'live', profile: { currency: 'EUR' }, tx: [], inc: [inc('i1', 10, 'USD')], toBase: [] },
];
const out = { generatedFrom: 'web/app.html FX_TO_EUR + fetchFxRates + toBase + normalizeCurrencies + fixCurrenciesBtn', live: LIVE, short: SHORT, scenarios: [] };
for (const s of S) {
  const r = await run(s);
  if (r.fetched.length !== 1 || r.fetched[0].opts !== null) throw new Error('fetch shape changed: ' + JSON.stringify(r.fetched));
  out.scenarios.push({ ...s, expect: { tx: r.tx, inc: r.inc, n: r.n, toast: r.toast, url: r.fetched[0].url, live: r.live, toBase: r.toBase } });
  console.log(`- ${s.name.padEnd(30)} n=${r.n} live=${r.live} | ${r.tx.map(t => `${t.amount} ${t.currency}`).join(', ')}`);
}
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/fx_vectors.json', JSON.stringify(out, null, 1) + '\n');
