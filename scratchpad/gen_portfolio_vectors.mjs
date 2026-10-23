#!/usr/bin/env node
// Portfolio (G3) — golden vectors for the native port.
//
// The REAL holdingCalc, holdBuyDate, holdDateConfirmed, daysHeld, heldLabel, holdCagr,
// holdSincePayload, fundType/isFundLike/hasStats, secLabel, sectorSplit, sparkColor,
// portfolioSeries and returnBarsHtml out of web/app.html, run in a vm. t() is fed the
// English strings straight from the file; cssVar returns the variable's NAME so a bucket's
// colour slot can be compared. returnBarsHtml returns HTML: its geometry (row order, zero
// line, reference tick, each bar's left/width) is read back from the style attributes.
//
// daysHeld subtracts two LOCAL midnights and floors: across a spring-forward the gap is an hour
// short and a holding reads one day fewer (in Vienna, 2024-03-15 → 2026-10-23 says 951, not 952).
// The port counts calendar days, so the vectors are made in UTC, where the JS has no such hour.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/portfolio_vectors.json
// Usage:  node scratchpad/gen_portfolio_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';
process.env.TZ = 'UTC';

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
  return js.slice(m.index, i + 1).replace(/^\n/, '');
}
const PIECES = ['plural', 'holdingCalc', 'holdBuyDate', 'holdDateConfirmed', 'daysHeld', 'heldLabel', 'holdCagr',
  'holdSincePayload', 'fundType', 'isFundLike', 'hasStats', 'secLabel', 'sectorSplit', 'sparkColor',
  'portfolioSeries', 'returnBarsHtml'].map(extract).join('\n');

// the English strings these functions use, first occurrence = the en block
const EN = {};
for (const m of src.matchAll(/'((?:hold|pf)\.[A-Za-z.]+)':'([^']*)'/g)) if (!(m[1] in EN)) EN[m[1]] = m[2];
const t = (k, v) => { let s = EN[k]; if (s == null) throw new Error('missing string ' + k); for (const [a, b] of Object.entries(v || {})) s = s.split('{' + a + '}').join(String(b)); return s; };

function run(s) {
  const ctx = vm.createContext({
    HOLD: s.holdings, MARKET_FUND: s.fund || {}, MARKET_SERIES: s.series || {}, todayStr: s.today,
    t, marketEnabled: () => true, cssVar: (n) => n, esc: (x) => String(x), INVCUR: '€', Math, Number, Object, Map, Set,
  });
  vm.runInContext(PIECES + `
    globalThis.__out = {
      holdings: HOLD.map(h => ({ calc: holdingCalc(h), buyDate: holdBuyDate(h), confirmed: holdDateConfirmed(h),
        days: daysHeld(h), held: heldLabel(daysHeld(h)), cagr: holdCagr(h), since: holdSincePayload(h.symbol) })),
      sectors: sectorSplit(HOLD, h => (+h.qty) * (+h.current_price)),
      watchSectors: sectorSplit(HOLD),
      series: portfolioSeries(),
      bars: returnBarsHtml(),
      spark: Object.fromEntries(Object.entries(MARKET_SERIES).map(([k, v]) => [k, sparkColor(v)])),
    };`, ctx);
  const o = ctx.__out;
  // returnBarsHtml → geometry
  if (o.bars) {
    const h = o.bars;
    const rows = [...h.matchAll(/<span class="rb-sym">([^<]*)<\/span>[\s\S]*?rb-zero" style="left:([\d.]+)%"[\s\S]*?rb-ref" style="left:(-?[\d.]+)%"[\s\S]*?rb-bar (pos|neg)" style="left:(-?[\d.]+)%;width:([\d.]+)%"[\s\S]*?rb-val (?:pos|neg)">([^<]*)</g)]
      .map(m => ({ sym: m[1], zero: +m[2], ref: m[3], pos: m[4] === 'pos', left: m[5], width: m[6], label: m[7] }));
    o.bars = {
      rows,
      verdict: h.match(/chart-verdict (?:up|down)">([^<]*)</)[1],
      ref: h.match(/rb-swatch ref"><\/i>([^<]*)</)[1],
    };
  }
  o.sectors.buckets = o.sectors.buckets.map(b => ({ label: b.label, value: b.value, pct: b.pct, color: b.color }));
  o.watchSectors.buckets = o.watchSectors.buckets.map(b => ({ label: b.label, value: b.value, pct: b.pct, color: b.color }));
  return JSON.parse(JSON.stringify(o));
}

const H = (symbol, qty, buy, cur, extra = {}) => ({ id: symbol.toLowerCase(), symbol, name: '', qty, buy_price: buy, current_price: cur, ...extra });
const ser = (start, closes) => closes.map((c, i) => { const d = new Date(start + 'T00:00:00Z'); d.setUTCDate(d.getUTCDate() + i); return { d: d.toISOString().slice(0, 10), c }; });
const S = [
  { name: 'empty', today: '2026-10-23', holdings: [] },
  // one holding: no return bars (one bar is not a comparison); confirmed date over a year → CAGR
  { name: 'one confirmed', today: '2026-10-23', holdings: [H('VWCE', 10, 98.5, 112.3, { buy_date: '2024-03-15', buy_date_confirmed: true })] },
  // estimated date (created_at) → no CAGR, basis "added"; text numbers from an old store
  { name: 'estimated and text', today: '2026-10-23', holdings: [
    H('AAPL', '3', '150', '190.5', { created_at: '2023-01-10T12:00:00Z' }),
    H('SAP.DE', 2, 210, 180, { buy_date: '2026-09-30', buy_date_confirmed: true })] },
  // a future date is not a holding period; a confirmed date under a year → no CAGR; a bad date → null
  { name: 'dates edge', today: '2026-10-23', holdings: [
    H('MSFT', 1, 300, 420, { buy_date: '2026-11-01', buy_date_confirmed: true }),
    H('NVDA', 4, 50, 140, { buy_date: '2025-10-24', buy_date_confirmed: true }),
    H('TSLA', 2, 250, 250, { buy_date: '2025-10-23', buy_date_confirmed: true }),
    H('XXX', 5, 10, 8, { buy_date: '23/10/2025' })] },
  // zero cost → plp 0, no since payload; zero value → no CAGR
  { name: 'zeros', today: '2026-10-23', holdings: [
    H('GIFT', 10, 0, 12, { buy_date: '2020-01-01', buy_date_confirmed: true }),
    H('BUST', 10, 5, 0, { buy_date: '2020-01-01', buy_date_confirmed: true })] },
  // all positive → zero line at 0, span 98
  { name: 'all up', today: '2026-10-23', holdings: [H('A', 1, 100, 103), H('B', 2, 50, 80), H('C', 1, 10, 10)] },
  // all negative → zero line at 100
  { name: 'all down', today: '2026-10-23', holdings: [H('D', 1, 100, 97), H('E', 2, 50, 20)] },
  // straddling → centred; small returns under 5% use the 5 floor
  { name: 'mixed small', today: '2026-10-23', holdings: [H('F', 1, 100, 102), H('G', 1, 100, 99), H('H', 10, 10, 10.1)] },
  // sectors: equity with a sector, ETF, fund, unsupported, unknown, not fetched, legacy untyped, lower/upper case labels
  { name: 'sectors', today: '2026-10-23', holdings: [
    H('AAPL', 2, 100, 200), H('MSFT', 1, 300, 400), H('VWCE', 10, 90, 110), H('SAP.DE', 2, 200, 180), H('XYZ', 3, 10, 10),
    H('OLD', 1, 50, 60), H('NEW', 1, 5, 5), H('FUNDX', 1, 1, 30), H('JNJ', 1, 150, 160), H('ZERO', 0, 1, 1)],
    fund: { AAPL: { type: 'equity', sector: 'TECHNOLOGY' }, MSFT: { type: 'equity', sector: 'technology' }, VWCE: { type: 'etf' },
      'SAP.DE': { type: 'unsupported' }, XYZ: null, OLD: { sector: 'ENERGY' }, FUNDX: { type: 'fund' }, JNJ: { type: 'equity', sector: 'HEALTH CARE' }, ZERO: { type: 'equity', sector: 'X' } } },
  // more than seven sectors → the rest fold into Other (sort is by value; ties keep insertion order)
  { name: 'eight sectors', today: '2026-10-23', holdings: 'ABCDEFGHI'.split('').map((c, i) => H(c, 1, 1, 10 + (i % 3))),
    fund: Object.fromEntries('ABCDEFGHI'.split('').map((c, i) => [c, { type: 'equity', sector: 'sector ' + c.toLowerCase() + ' & co' }])) },
  // value over time: intersection of dates; a symbol with no series is held flat at its price; too few dates → null
  { name: 'series', today: '2026-10-23', holdings: [H('A', 2, 10, 12), H('B', 1, 100, 90), H('C', 3, 5, 6)],
    series: { A: ser('2026-07-01', [10, 11, 12, 11.5, 12, 12.5, 13]), B: ser('2026-07-02', [80, 82, 84, 86, 88, 90, 92, 94]), C: [{ d: '2026-07-01', c: 5 }] } },
  { name: 'series too short', today: '2026-10-23', holdings: [H('A', 2, 10, 12), H('B', 1, 100, 90)],
    series: { A: ser('2026-07-01', [10, 11, 12, 11.5, 12]), B: ser('2026-07-03', [80, 82, 84, 86, 88]) } },
  // exactly eight sectors → the eighth folds into Other (nine would fold either way)
  { name: 'eight exactly', today: '2026-10-23', holdings: 'ABCDEFGH'.split('').map((c, i) => H(c, 1, 1, 20 - i)),
    fund: Object.fromEntries('ABCDEFGH'.split('').map(c => [c, { type: 'equity', sector: 'S' + c }])) },
  // four shared dates is still too few; five is enough
  { name: 'series four', today: '2026-10-23', holdings: [H('A', 2, 10, 12), H('B', 1, 100, 90)],
    series: { A: ser('2026-07-01', [10, 11, 12, 11.5, 12]), B: ser('2026-07-02', [80, 82, 84, 86, 88]) } },
  { name: 'series five', today: '2026-10-23', holdings: [H('A', 2, 10, 12), H('B', 1, 100, 90)],
    series: { A: ser('2026-07-01', [10, 11, 12, 11.5, 12, 13]), B: ser('2026-07-02', [80, 82, 84, 86, 88]) } },
  // a typed date wins over created_at, confirmed or not
  { name: 'date precedence', today: '2026-10-23', holdings: [
    H('P', 1, 10, 20, { buy_date: '2022-05-05', buy_date_confirmed: true, created_at: '2026-01-01T09:00:00Z' }),
    H('Q', 1, 10, 20, { buy_date: '2022-05-05', created_at: '2026-01-01T09:00:00Z' }),
    H('R', 1, 10, 20, { buy_date: '', buy_date_confirmed: true, created_at: '2026-01-01T09:00:00Z' })] },
  { name: 'series none', today: '2026-10-23', holdings: [H('A', 2, 10, 12)], series: { A: [] } },
];
const runs = S.map(s => ({ s, o: run(s) }));
const HELD_DAYS = [0, 1, 2, 30, 31, 45, 46, 364, 365, 366, 400, 547, 548, 729, 730, 731, 1000, 1095, 3650];
const hctx = vm.createContext({ t, Math });
vm.runInContext(extract('plural') + '\n' + extract('heldLabel'), hctx);
const held = HELD_DAYS.map(d => ({ d, label: hctx.heldLabel(d) }));
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/portfolio_vectors.json', JSON.stringify({
  generatedFrom: 'web/app.html holdingCalc..returnBarsHtml (see scratchpad/gen_portfolio_vectors.mjs)',
  held,
  scenarios: runs.map(({ s, o }) => ({ ...s, expect: o })),
}, null, 1) + '\n');
for (const { s, o } of runs) {
  console.log(`- ${s.name.padEnd(20)} sectors ${o.sectors.buckets.map(b => b.label + ' ' + b.pct.toFixed(1)).join(', ') || '-'} | series ${o.series ? o.series.dates.length : '-'} | bars ${o.bars ? o.bars.rows.map(r => r.sym + '@' + r.left + '+' + r.width).join(' ') : '-'}`);
  for (const h of o.holdings) console.log(`    ${JSON.stringify(h)}`);
}
