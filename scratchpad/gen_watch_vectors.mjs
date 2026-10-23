#!/usr/bin/env node
// Watchlist (G7) — golden vectors for the native port.
//
// The REAL secChip and watchSectorStrip (and the sectorSplit/fundType/secLabel they call) out of
// web/app.html, run in a vm with the English strings. Both return HTML; the chip's label and the
// strip's "count label" pairs are read back from it.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/watch_vectors.json
// Usage:  node scratchpad/gen_watch_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const m = new RegExp(`(?:^|\\n)(?:const|let|function)\\s+${name}\\s*[=(]`, 'g').exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  let i = m.index + m[0].length - 1;
  while (js[i] !== '{') i++;
  let depth = 0;
  for (; i < js.length; i++) { if (js[i] === '{') depth++; else if (js[i] === '}') { depth--; if (!depth) break; } }
  return js.slice(m.index, i + 1);
}
const PIECES = ['fundType', 'isFundLike', 'hasStats', 'secLabel', 'sectorSplit', 'secChip', 'watchSectorStrip'].map(extract).join('\n');
const EN = {};
for (const m of src.matchAll(/'((?:pf|wl)\.[A-Za-z.]+)':'([^']*)'/g)) if (!(m[1] in EN)) EN[m[1]] = m[2];
const t = (k, v) => { let s = EN[k]; for (const [a, b] of Object.entries(v || {})) s = s.split('{' + a + '}').join(String(b)); return s; };

function run(s) {
  const ctx = vm.createContext({ WATCH: s.watch.map(sym => ({ symbol: sym })), MARKET_FUND: s.fund, t, esc: x => String(x),
    marketEnabled: () => true, cssVar: n => n, Math, Map });
  vm.runInContext(PIECES + `
    globalThis.__out = { chips: Object.fromEntries(WATCH.map(w => [w.symbol, secChip(w.symbol)])), strip: watchSectorStrip() };`, ctx);
  const o = ctx.__out;
  return {
    chips: Object.fromEntries(Object.entries(o.chips).map(([k, h]) => [k, (h.match(/>([^<]+)<\/span>$/) || [])[1] || null])),
    strip: [...o.strip.matchAll(/<b[^>]*>(\d+)<\/b> ([^<]+)<\/span>/g)].map(m => ({ n: +m[1], label: m[2] })),
  };
}
const S = [
  { name: 'empty', watch: [], fund: {} },
  // one item: no strip (a strip of one is not a split), but its chip still shows
  { name: 'one', watch: ['AAPL'], fund: { AAPL: { type: 'equity', sector: 'TECHNOLOGY' } } },
  // nothing known yet → no strip, no chips
  { name: 'unfetched', watch: ['AAPL', 'MSFT'], fund: {} },
  { name: 'mixed', watch: ['AAPL', 'msft', 'VWCE', 'SAP.DE', 'XYZ', 'OLD', 'FUNDX', 'JNJ', 'NEW'],
    fund: { AAPL: { type: 'equity', sector: 'TECHNOLOGY' }, MSFT: { type: 'equity', sector: 'technology' }, VWCE: { type: 'etf' },
      'SAP.DE': { type: 'unsupported', sector: 'INDUSTRIALS' }, XYZ: null, OLD: { sector: 'ENERGY' }, FUNDX: { type: 'fund' }, JNJ: { type: 'equity', sector: 'HEALTH CARE' } } },
  // nine sectors → the strip folds the rest into Other, by count
  { name: 'nine sectors', watch: 'ABCDEFGHI'.split(''), fund: Object.fromEntries('ABCDEFGHI'.split('').map(c => [c, { type: 'equity', sector: 'S' + c }])) },
];
const out = { generatedFrom: 'web/app.html secChip + watchSectorStrip', scenarios: S.map(s => ({ ...s, expect: run(s) })) };
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/watch_vectors.json', JSON.stringify(out, null, 1) + '\n');
for (const s of out.scenarios) console.log(`- ${s.name.padEnd(12)} strip ${s.expect.strip.map(b => b.n + ' ' + b.label).join(' · ') || '-'} | chips ${JSON.stringify(s.expect.chips)}`);
