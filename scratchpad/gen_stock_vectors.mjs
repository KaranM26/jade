#!/usr/bin/env node
// Stock detail (G4) — golden vectors for the native port.
//
// The REAL fmtBig, sPct, clampDesc, statCells and trendShape out of web/app.html, run in a vm
// with the English strings. statCells returns HTML; its label / value / sub / wide are read back.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/stock_vectors.json
// Usage:  node scratchpad/gen_stock_vectors.mjs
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
const PIECES = ['fmtBig', 'sPct', 'clampDesc', 'statCells', 'trendShape'].map(extract).join('\n');
const EN = {};
for (const m of src.matchAll(/'(sd\.[A-Za-z0-9.]+)':'([^']*)'/g)) if (!(m[1] in EN)) EN[m[1]] = m[2];
const ctx = vm.createContext({ t: k => EN[k], esc: x => String(x), Math, Number });
vm.runInContext(PIECES + '\nglobalThis.F={fmtBig,sPct,clampDesc,statCells,trendShape};', ctx);
const F = ctx.F;
const cells = h => [...h.matchAll(/<div class="stat-cell( wide)?"><div class="stat-lbl">([^<]*)<\/div><div class="stat-val">([^<]*)<\/div>(?:<div class="stat-sub">([^<]*)<\/div>)?<\/div>/g)]
  .map(m => ({ label: m[2], value: m[3], sub: m[4] || '', wide: !!m[1] }));

// deterministic pseudo-random walk
function walk(n, seed, drift, vol, jumps = {}) {
  let x = seed, p = 100; const out = [];
  for (let i = 0; i < n; i++) {
    x = (x * 16807) % 2147483647; const u = x / 2147483647 - 0.5;
    p = p * (1 + drift + vol * u + (jumps[i] || 0));
    const d = new Date(Date.UTC(2026, 6, 1) + i * 86400000).toISOString().slice(0, 10);
    out.push({ d, c: Math.round(p * 100) / 100 });
  }
  return out;
}
const SERIES = [
  { name: 'too short', s: walk(5, 7, 0, 0.01) },
  { name: 'six', s: walk(6, 11, 0.001, 0.02) },
  { name: 'grind down', s: walk(90, 3, -0.002, 0.004) },
  { name: 'two jumps', s: walk(90, 5, 0.0005, 0.01, { 70: 0.08, 80: -0.06 }) },
  { name: 'choppy late', s: walk(90, 9, 0, 0.005).map((p, i) => i > 68 ? { d: p.d, c: Math.round(p.c * (1 + (i % 2 ? 0.03 : -0.03)) * 100) / 100 } : p) },
  { name: 'flat end', s: [...walk(40, 13, 0.001, 0.01), ...Array(3).fill(0)].map((p, i, a) => p || { d: `2026-08-${10 + i - 40}`, c: a[39].c }) },
  { name: 'up streak', s: walk(30, 17, 0, 0.01).map((p, i, a) => i >= 25 ? { d: p.d, c: a[24].c + (i - 24) } : p) },
  { name: 'tied jumps', s: [100, 100, 105, 105, 110.25, 110.25, 110.25, 110.25].map((c, i) => ({ d: `2026-09-0${i + 1}`, c })) },
];
const FUNDS = [
  { name: 'full', cur: 'USD', f: { type: 'equity', eps: 6.42, pe: 31.27, peg: 2.1, marketCap: 3.1e12, divYield: 0.0045, profitMargin: 0.2531, beta: 1.24, pb: 47.3, wk52lo: 164.08, wk52hi: 237.49, sector: 'TECHNOLOGY', industry: 'CONSUMER ELECTRONICS' } },
  { name: 'sparse', cur: '', f: { type: 'equity', pe: 12, marketCap: 8.7e8, sector: 'ENERGY' } },
  { name: 'billions', cur: 'EUR', f: { type: 'equity', marketCap: 4.123e10, eps: -0.5, beta: 0.95 } },
  { name: 'half range', cur: 'USD', f: { type: 'equity', wk52lo: 10, marketCap: 512345 } },
];
const BIG = [null, 0, 0.4, -0.4, 999999.5, 1e6, 2.5e6, 1e9, 1.25e9, 9.99e11, 1e12, 3.14159e12, -2.5e9, 123456.5];
const PCT = [[0, 2], [1.234, 2], [-1.235, 2], [12.345, 1], [-0.04, 1], [100, 0]];
const word = 'lorem ipsum dolor sit amet consectetur ';
const DESC = [
  'Short text.',
  '  padded  ',
  (word.repeat(9) + 'First sentence ends here. ' + word.repeat(8)).slice(0, 600),
  ('A short one. ' + word.repeat(20)).slice(0, 600),
  'x'.repeat(600),
  (word.repeat(15)).slice(0, 600),
  // a sentence ends at ~250, under the 300 floor: cut on a word instead
  (word.repeat(6) + 'Ends early. ' + word.repeat(12)).slice(0, 600),
  (word.repeat(8) + 'Is this a question? ' + word.repeat(4) + 'Yes! ' + word.repeat(9)).slice(0, 600),
];
const out = {
  generatedFrom: 'web/app.html fmtBig + sPct + clampDesc + statCells + trendShape',
  fmtBig: BIG.map(n => ({ n, out: F.fmtBig(n) })),
  sPct: PCT.map(([n, d]) => ({ n, d, out: F.sPct(n, d) })),
  clampDesc: DESC.map(s => ({ s, out: F.clampDesc(s) })),
  stats: FUNDS.map(x => ({ ...x, out: cells(F.statCells(x.f, x.cur)) })),
  trend: SERIES.map(x => ({ ...x, out: JSON.parse(JSON.stringify(F.trendShape(x.s))) })),
};
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/stock_vectors.json', JSON.stringify(out, null, 1) + '\n');
for (const x of out.trend) console.log(`- ${x.name.padEnd(12)} ${x.out ? `1w ${x.out.change_1w_pct} 3m ${x.out.change_3m_pct} jumps ${x.out.biggest_daily_moves.length} streak ${x.out.streak_sessions}` : 'null'}`);
for (const x of out.stats) console.log(`- ${x.name.padEnd(12)} ${x.out.map(c => c.label + '=' + c.value).join(' | ')}`);
