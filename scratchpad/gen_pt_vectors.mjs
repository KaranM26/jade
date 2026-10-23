#!/usr/bin/env node
// Price targets (G8) — golden vectors for the native port.
//
// The REAL price-target block of web/app.html (from `const PT_MAX_PER_SYMBOL` up to the sector
// section) run in a vm with the English strings, a fixed clock and stubs for the DOM, the store
// and the notification rail. Everything the native port decides is read back out of it:
// evaluateTargets, sweepPass (with fake io), ptHorizonOf, ptLive / ptStale / ptUnacked, ptClause,
// ptWhen, ptFarPct + ptDistanceHtml, the rung state, ptHorizonLabel, notifyCrossings' title and
// body, ptSave's refusals and the row it writes, openTargetEditor's defaults, ptMarker, and the
// text of ptCrossingHtml / ptStaleHtml / ptDetailHtml (tags stripped).
//
// Run in UTC, en-AT (the native app's date style: "23 Oct").
// Output: native/ios/JadeApp/Tests/JadeCoreTests/pt_vectors.json
// Usage:  TZ=UTC node scratchpad/gen_pt_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

if (process.env.TZ !== 'UTC') { console.error('run with TZ=UTC'); process.exit(1); }
const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const a = js.indexOf('const PT_MAX_PER_SYMBOL'), b = js.indexOf('// ── sector diversification');
if (a < 0 || b < a) throw new Error('price-target block not found');
const BLOCK = js.slice(a, b);
function extract(name) {
  const m = new RegExp(`(?:^|\\n)function\\s+${name}\\s*\\(`).exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  let i = m.index + m[0].length; while (js[i] !== '{') i++;
  let depth = 0;
  for (; i < js.length; i++) { if (js[i] === '{') depth++; else if (js[i] === '}') { depth--; if (!depth) break; } }
  return js.slice(m.index, i + 1);
}
const EN = {};
for (const m of src.matchAll(/'((?:pt|common|btn)\.[A-Za-z0-9.]+)':'([^']*)'/g)) if (!(m[1] in EN)) EN[m[1]] = m[2];

const NOW = Date.UTC(2026, 9, 23, 14, 0, 0);
const iso = ms => new Date(ms).toISOString();
const DAY = 86400000, MIN = 60000;

class FixedDate extends Date {
  constructor(...a) { if (a.length) super(...a); else super(NOW); }
  static now() { return NOW; }
}
const store = {};
const log = { notify: [], writes: [] };
let DB_ERROR = null;
const sb = {
  from: tbl => {
    const q = { op: null, patch: null, filt: null };
    const res = () => DB_ERROR ? { data: null, error: { message: DB_ERROR } } : { data: q.op === 'insert' ? { id: 'new1', created_at: iso(NOW), ...q.patch } : { ...q.patch, id: q.filt }, error: null };
    const chain = {
      insert(r) { q.op = 'insert'; q.patch = r; log.writes.push({ tbl, op: 'insert', row: r }); return chain; },
      update(r) { q.op = 'update'; q.patch = r; return chain; },
      delete() { q.op = 'delete'; return chain; },
      eq(k, v) { q.filt = v; if (q.op !== 'insert') log.writes.push({ tbl, op: q.op, id: v, patch: q.patch }); return chain; },
      in(k, v) { q.filt = v; log.writes.push({ tbl, op: q.op, ids: v }); return chain; },
      select() { return chain; },
      single() { return Promise.resolve(res()); },
      then(f, r) { return Promise.resolve(res()).then(f, r); },
    };
    return chain;
  },
};
const el = () => ({ innerHTML: '', value: '', textContent: '', querySelector: () => null, focus() {}, select() {} });
const ctx = vm.createContext({
  Date: FixedDate, Math, Number, String, JSON, Object, Array, Set, Intl, Promise, isNaN, parseFloat, console,
  localStorage: { getItem: k => (k in store ? store[k] : null), setItem: (k, v) => { store[k] = String(v); } },
  document: { getElementById: el },
  setTimeout: () => 0,
  window: {},
  sb,
  USER: { id: 'u1' }, S: { view: '', detailSym: null },
  t: (k, v) => { let s = EN[k]; if (s == null) throw new Error('missing ' + k); s = s.replace(/\{app\}/g, 'Jade'); for (const [kk, vv] of Object.entries(v || {})) s = s.split('{' + kk + '}').join(String(vv)); return s; },
  esc: x => String(x), ic: () => '', nameLoc: () => 'en-AT',
  toast: m => log.writes.push({ toast: m }), toastErr: m => log.writes.push({ toastErr: m }),
  closeModal() {}, renderStockDetail() {}, renderPortfolio() {}, renderWatchlist() {}, openPaywall() {},
  ensureMarketFundamentals() {}, openStockDetail: async () => {}, getStockRead() {},
  marketEnabled: () => ctx.__market,
  notifMasterOn: () => true, applyQuiet: ms => ms,
  notifyAPI: { state: async () => 'granted', granted: async () => true, canDefer: () => true, alert: async (title, body, at) => { log.notify.push({ title, body }); } },
  fetchQuotes: async () => ({}),
  plural: (n, key, vars) => ctx.t(key + (n === 1 ? '.one' : '.other'), Object.assign({ n }, vars || {})),
  __market: true,
});
vm.runInContext(`
let USER_=null;
var PTARG=[], HOLD=[], WATCH=[], WATCH_QUOTES={}, MARKET_SERIES={}, MARKET_FUND={}, MARKET_READ={}, SD_READING=false;
const INVCUR='$';
${extract('sPct')}
${extract('fmtDate')}
${extract('ptSettingsHtml')}
${BLOCK}
globalThis.API={
  set(o){ if('PTARG'in o)PTARG=o.PTARG; if('HOLD'in o)HOLD=o.HOLD; if('WATCH'in o)WATCH=o.WATCH;
          if('WATCH_QUOTES'in o)WATCH_QUOTES=o.WATCH_QUOTES; if('MARKET_SERIES'in o)MARKET_SERIES=o.MARKET_SERIES;
          if('MARKET_FUND'in o)MARKET_FUND=o.MARKET_FUND; if('PT_EDIT'in o)PT_EDIT=o.PT_EDIT; if('PT_JUST_SET'in o)PT_JUST_SET=o.PT_JUST_SET; },
  get(){ return {PTARG,PT_EDIT,PT_JUST_SET}; },
  evaluateTargets, sweepPass, ptHorizonOf, ptLive, ptStale, ptUnacked, ptExpired, ptClause, ptWhen, ptFarPct, ptDistanceHtml,
  ptHorizonLabel, ptRungState, ptRungEffective, ptRung, notifyCrossings, ptSave, openTargetEditor, ptMarker,
  ptCrossingHtml, ptStaleHtml, ptDetailHtml, ptPriceNow, ptIsUS, ptSetChecked, ptCleanupOrphans, ptRenew, ptAck, ptSettingsHtml,
};`, ctx);
const A = ctx.API;
const J = x => JSON.parse(JSON.stringify(x));
const text = h => String(h).replace(/<br\s*\/?>/g, '\n').replace(/<[^>]+>/g, ' ').replace(/[ \t]+/g, ' ').split('\n').map(s => s.trim()).filter(Boolean).join('\n');
const reset = () => { for (const k of Object.keys(store)) delete store[k]; log.notify = []; log.writes = []; DB_ERROR = null; ctx.__market = true; delete ctx.window.JadeBackgroundWake;
  A.set({ PTARG: [], HOLD: [], WATCH: [], WATCH_QUOTES: {}, MARKET_SERIES: {}, MARKET_FUND: {}, PT_EDIT: null, PT_JUST_SET: null }); };

const T = (id, symbol, price, direction, o = {}) => ({ id, symbol, target_price: price, direction, created_at: iso(NOW - 10 * DAY), expires_at: iso(NOW + 80 * DAY), fired_at: null, note: '', ...o });

// ── evaluateTargets ──
const EVAL_TARGETS = [
  T('a1', 'AAPL', 200, 'above'),
  T('a2', 'aapl', 190, 'below'),
  T('a3', 'MSFT', 400, 'above'),            // exact equality fires
  T('a4', 'MSFT', 400, 'below'),            // exact equality fires
  T('a5', 'NVDA', 100, 'below', { fired_at: iso(NOW - DAY) }),
  T('a6', 'NVDA', 150, 'above', { expires_at: iso(NOW) }),          // expiring now: not fired
  T('a7', 'NVDA', 150, 'above', { expires_at: iso(NOW + 1) }),      // a millisecond left: fires
  T('a8', 'SAP.DE', 0, 'above'),
  T('a9', 'SAP.DE', '230.5', 'below'),
  T('a10', 'ZERO', 5, 'below'),
  T('a11', 'NOQ', 5, 'above'),
  T('a12', 'NVDA', 120, 'sideways'),       // not 'below' → read as above
  T('a13', 'STR', 10, 'above'),
  T('a14', 'NAN', 10, 'above'),
  T('a15', 'NEG', -3, 'below'),
  T('a16', 'NVDA', 'abc', 'below'),
  T('a17', 'AAPL', 210, 'above', { expires_at: null }),
];
const EVAL_QUOTES = [
  { AAPL: { price: 205 }, MSFT: { price: 400 }, NVDA: { price: 160 }, 'SAP.DE': { price: 230.5 }, ZERO: { price: 0 }, STR: { price: '12.5' }, NAN: { price: 'x' }, NEG: { price: 1 } },
  { AAPL: { price: 185 }, MSFT: { price: 399.99 }, NVDA: { price: 90 }, 'SAP.DE': { price: 231 } },
  {},
  { AAPL: { price: 210 } },
];
const evaluate = EVAL_QUOTES.map(q => ({ quotes: q, out: J(A.evaluateTargets(EVAL_TARGETS, q, NOW)) }));

// ── ptHorizonOf ──
const HZ = [[30, 0], [89.6, 0], [91, 0], [60, 0], [135, 0], [273, 0], [272, 0], [1000, 0], [0, 0], [-5, 0], [null, 0], [400, 0], [45, 0], [44.9, 0], [45.1, 0]];
const horizonOf = HZ.map(([d]) => {
  const x = d == null ? { created_at: iso(NOW), expires_at: null } : { created_at: iso(NOW), expires_at: iso(NOW + Math.round(d * DAY)) };
  return { created_at: x.created_at, expires_at: x.expires_at, out: A.ptHorizonOf(x) };
});
horizonOf.push({ created_at: null, expires_at: iso(NOW), out: A.ptHorizonOf({ created_at: null, expires_at: iso(NOW) }) });

// ── ptClause / ptHorizonLabel ──
const clause = [['above', 210], ['below', 95.5], ['below', '107.125'], ['above', 0.004], ['up', 3]].map(([d, p]) => ({ direction: d, price: p, out: A.ptClause(d, p) }));
const horizonLabel = [30, 90, 180, 365, 7, null, '180'].map(n => ({ n, out: A.ptHorizonLabel(n) }));

// ── ptWhen ──
const WHEN = [null, 0, -0.4, -0.6, -1, -1.4, -59, -59.6, -60, -89, -90, -91, -150, -1439, -1440, -2159, -2160, -2161, -3000, -4320, -43200, 5, 90, 1500];
const when = WHEN.map(m => ({ minutes: m, out: A.ptWhen(m == null ? null : NOW + m * MIN) }));

// ── distance (ptFarPct + ptDistanceHtml) ──
const DIST = [['95', 107], ['95.00', 107], ['120', 107], ['200', 107], ['30', 107], ['53.5', 107], ['53.49', 107], ['', 107], ['0', 107], ['-5', 107], ['95abc', 107], ['abc', 107], ['95', null], ['107', 107], ['160.5', 107], ['1e2', 107]];
const distance = DIST.map(([price, now]) => {
  reset();
  if (now != null) A.set({ WATCH_QUOTES: { X: { price: now } } });
  A.set({ PT_EDIT: { sym: 'X', price, dir: 'below' } });
  return { price, now, farPct: A.ptFarPct(), text: text(A.ptDistanceHtml()) };
});

// ── live / stale / unacked ──
const SET = [
  T('l1', 'AAPL', 200, 'above', { created_at: iso(NOW - 5 * DAY) }),
  T('l2', 'AAPL', 150, 'below', { fired_at: iso(NOW - 2 * DAY), fired_price: 149.2 }),
  T('l3', 'MSFT', 300, 'below', { fired_at: iso(NOW - 3 * DAY), ack_at: iso(NOW - DAY) }),
  T('l4', 'MSFT', 500, 'above', { expires_at: iso(NOW - 3 * DAY), created_at: iso(NOW - 33 * DAY) }),
  T('l5', 'NVDA', 90, 'below', { expires_at: iso(NOW - 10 * DAY), created_at: iso(NOW - 100 * DAY) }),
  T('l6', 'nvda', 200, 'above'),
  T('l7', 'SAP.DE', 250, 'above', { fired_at: iso(NOW - 1 * DAY), fired_price: 251 }),
  T('l8', 'VWCE.DE', 140, 'above', { expires_at: iso(NOW) }),
  T('l9', 'TSLA', 300, 'above', { expires_at: iso(NOW - DAY), fired_at: iso(NOW - 5 * DAY) }),
];
reset(); A.set({ PTARG: SET }); store['finly_pt_stale_u1'] = JSON.stringify(['l5']);
const lists = {
  targets: SET, staleSeen: ['l5'],
  live: A.ptLive().map(x => x.id), liveNVDA: A.ptLive('NVDA').map(x => x.id),
  unacked: A.ptUnacked().map(x => x.id), stale: A.ptStale().map(x => x.id),
  expired: SET.map(x => A.ptExpired(x)),
};

// ── the ladder ──
const rung = [];
for (const stored of [null, 'A', 'B', 'C', 'D', 'Z']) for (const wake of [false, true]) {
  reset(); if (stored != null) store['finly_pt_rung_u1'] = stored; if (wake) ctx.window.JadeBackgroundWake = {};
  rung.push({ stored, wake, chosen: A.ptRung(), effective: A.ptRungEffective(), states: J(['A', 'B', 'C', 'D'].map(r => A.ptRungState(r))) });
}

// ── sweepPass ──
async function sweep(name, targets, quotes, failIds = []) {
  const calls = { quotes: [], marked: [], notified: [] };
  const r = await A.sweepPass({ now: NOW, targets: () => targets,
    quotes: async s => { calls.quotes.push(s); return quotes; },
    markFired: async h => { calls.marked.push(h.id); return !failIds.includes(h.id); },
    notify: async hs => { calls.notified.push(hs.map(h => h.id)); } });
  return { name, targets, quotes, failIds, out: { checked: r.checked, hits: J(r.hits), quotesNull: r.quotes == null }, calls };
}
const sweeps = [
  await sweep('nothing live', [T('s1', 'AAPL', 1, 'above', { fired_at: iso(NOW) })], { AAPL: { price: 9 } }),
  await sweep('provider miss', [T('s1', 'AAPL', 1, 'above')], {}),
  await sweep('one hit, one quiet', [T('s1', 'AAPL', 200, 'above'), T('s2', 'msft', 300, 'below'), T('s3', 'AAPL', 100, 'below')], { AAPL: { price: 201 }, MSFT: { price: 310 } }),
  await sweep('record fails → not told', [T('s1', 'AAPL', 200, 'above'), T('s2', 'MSFT', 300, 'below')], { AAPL: { price: 201 }, MSFT: { price: 290 } }, ['s1']),
  await sweep('all fail → no notify', [T('s1', 'AAPL', 200, 'above')], { AAPL: { price: 201 } }, ['s1']),
  await sweep('expired is not asked for', [T('s1', 'AAPL', 200, 'above', { expires_at: iso(NOW - 1) }), T('s2', 'NVDA', 100, 'above')], { NVDA: { price: 99 } }),
  await sweep('partial quotes', [T('s1', 'AAPL', 200, 'above'), T('s2', 'SAP.DE', 100, 'below')], { 'SAP.DE': { price: 99 } }),
];

// ── notifyCrossings ──
const H = (symbol, direction, target, price) => ({ id: symbol, symbol, direction, target, price, at: NOW });
const notify = [];
for (const hits of [[H('AAPL', 'above', 200, 201.456)], [H('MSFT', 'below', 300, 299), H('AAPL', 'above', 200, 201)], [H('NVDA', 'below', 95.5, 94.1), H('A', 'above', 1, 2), H('B', 'above', 1, 2)]]) {
  reset(); await A.notifyCrossings(hits); notify.push({ hits, out: J(log.notify) });
}
reset(); store['finly_alerts_u1'] = '0'; await A.notifyCrossings([H('AAPL', 'above', 200, 201)]);
notify.push({ hits: [H('AAPL', 'above', 200, 201)], alertsOff: true, out: J(log.notify) });

// ── openTargetEditor defaults + ptSave ──
async function save(name, setup, edit) {
  reset(); A.set(setup.state || {});
  A.openTargetEditor(setup.sym, setup.id);
  const opened = J(A.get().PT_EDIT);
  A.set({ PT_EDIT: { ...A.get().PT_EDIT, ...edit } });
  await A.ptSave();
  const after = A.get().PT_EDIT;
  const ins = log.writes.find(w => w.op === 'insert' || w.op === 'update');
  return { name, sym: setup.sym, id: setup.id || null, state: setup.state || {}, edit, opened,
    out: { err: after ? after.err || '' : '', flip: after ? !!after.flip : false, saved: !after,
           row: ins ? J(ins.row || ins.patch) : null, toast: (log.writes.find(w => w.toast) || {}).toast || null } };
}
const P0 = { WATCH_QUOTES: { AAPL: { price: 107 } } };
const saves = [
  await save('default below, 10% under', { sym: 'aapl', state: P0 }, {}),
  await save('no price known → above, blank', { sym: 'NVDA' }, {}),
  await save('blank price', { sym: 'AAPL', state: P0 }, { price: '' }),
  await save('zero price', { sym: 'AAPL', state: P0 }, { price: '0' }),
  await save('rounds to cents', { sym: 'AAPL', state: P0 }, { price: '95.456', note: 'x'.repeat(250) }),
  await save('wrong side above', { sym: 'AAPL', state: P0 }, { price: '100', dir: 'above' }),
  await save('wrong side below', { sym: 'AAPL', state: P0 }, { price: '120', dir: 'below' }),
  await save('equal is wrong side', { sym: 'AAPL', state: P0 }, { price: '107', dir: 'above' }),
  await save('above saves', { sym: 'AAPL', state: P0 }, { price: '150', dir: 'above', days: 365 }),
  await save('odd horizon → 90', { sym: 'AAPL', state: P0 }, { price: '150', dir: 'above', days: 45 }),
  await save('no price → saves either side', { sym: 'ZZZ' }, { price: '5', dir: 'below' }),
  await save('cap', { sym: 'AAPL', state: { ...P0, PTARG: [T('c1', 'AAPL', 90, 'below'), T('c2', 'AAPL', 150, 'above')] } }, { price: '80' }),
  await save('cap ignores fired', { sym: 'AAPL', state: { ...P0, PTARG: [T('c1', 'AAPL', 90, 'below'), T('c2', 'AAPL', 150, 'above', { fired_at: iso(NOW) })] } }, { price: '80' }),
  await save('edit is not counted', { sym: 'AAPL', id: 'c1', state: { ...P0, PTARG: [T('c1', 'AAPL', 90, 'below', { created_at: iso(NOW - 100 * DAY), expires_at: iso(NOW - 70 * DAY) }), T('c2', 'AAPL', 150, 'above')] } }, { price: '85' }),
  await save('series price used', { sym: 'MSFT', state: { MARKET_SERIES: { MSFT: [{ d: '2026-10-22', c: 400 }, { d: '2026-10-23', c: 410 }] } } }, {}),
  await save('holding price used', { sym: 'VWCE.DE', state: { HOLD: [{ symbol: 'vwce.de', current_price: 140 }] } }, {}),
  await save('price comma junk', { sym: 'AAPL', state: P0 }, { price: '95,5' }),
];

// ── ptMarker ──
async function marker(name, state, sym, o = {}) {
  reset(); ctx.__market = o.market ?? true; A.set(state);
  if (o.checked) A.ptSetChecked(o.checked, NOW - 3 * MIN);
  const h = A.ptMarker(sym);
  return { name, state, sym, market: o.market ?? true, checked: o.checked || [], text: text(h),
    kind: !h ? 'none' : /var\(--pos\)/.test(h) ? 'hit' : /opacity:\.7/.test(h) ? 'paused' : /var\(--ink-3\)/.test(h) ? 'muted' : 'live', animate: /pt-mark-in/.test(h) };
}
const M0 = { WATCH_QUOTES: { AAPL: { price: 107 } } };
const markers = [
  await marker('none', { PTARG: [] }, 'AAPL'),
  await marker('never checked', { ...M0, PTARG: [T('m1', 'AAPL', 95, 'below')] }, 'AAPL'),
  await marker('checked', { ...M0, PTARG: [T('m1', 'AAPL', 95, 'below')] }, 'aapl', { checked: ['AAPL'] }),
  await marker('no price', { PTARG: [T('m1', 'AAPL', 95, 'below')] }, 'AAPL', { checked: ['AAPL'] }),
  await marker('first live wins', { ...M0, PTARG: [T('m1', 'AAPL', 150, 'above'), T('m2', 'AAPL', 95, 'below')] }, 'AAPL', { checked: ['AAPL'] }),
  await marker('hit beats live', { ...M0, PTARG: [T('m1', 'AAPL', 150, 'above'), T('m2', 'AAPL', 95, 'below', { fired_at: iso(NOW) })] }, 'AAPL'),
  await marker('acked hit is not hit', { ...M0, PTARG: [T('m2', 'AAPL', 95, 'below', { fired_at: iso(NOW), ack_at: iso(NOW) })] }, 'AAPL'),
  await marker('paused', { PTARG: [T('m1', 'AAPL', 95.5, 'below', { expires_at: iso(NOW - DAY) })] }, 'AAPL', { market: false }),
  await marker('paused fired only', { PTARG: [T('m1', 'AAPL', 95.5, 'below', { fired_at: iso(NOW) })] }, 'AAPL', { market: false }),
  await marker('just set', { ...M0, PTARG: [T('m1', 'AAPL', 95, 'below')], PT_JUST_SET: 'AAPL' }, 'AAPL', { checked: ['AAPL'] }),
  await marker('expired only', { ...M0, PTARG: [T('m1', 'AAPL', 95, 'below', { expires_at: iso(NOW - DAY) })] }, 'AAPL'),
  await marker('rounds pct', { WATCH_QUOTES: { AAPL: { price: 100 } }, PTARG: [T('m1', 'AAPL', 99.5, 'below')] }, 'AAPL', { checked: ['AAPL'] }),
];

// ── the cards and the detail rows (text) ──
async function cards(name, state, o = {}) {
  reset(); ctx.__market = o.market ?? true; A.set(state);
  if (o.checked) A.ptSetChecked(o.checked, NOW - 2 * 60 * MIN);
  if (o.staleSeen) store['finly_pt_stale_u1'] = JSON.stringify(o.staleSeen);
  const scope = o.scope ?? null;
  return { name, state, market: o.market ?? true, checked: o.checked || [], staleSeen: o.staleSeen || [], scope, detailSym: o.detail || null,
    crossing: A.ptCrossingHtml(scope).split(/<div class="glass-soft"[^>]*>/).slice(1).map(text),
    stale: A.ptStaleHtml(scope).split(/<div class="glass-soft"[^>]*>/).slice(1).map(text),
    detail: o.detail ? text(A.ptDetailHtml(o.detail)) : null };
}
const C_T = [
  T('k1', 'AAPL', 200, 'above', { fired_at: iso(NOW - 3 * 60 * MIN), fired_price: 201.5, note: 'trim here' }),
  T('k2', 'MSFT', 300, 'below', { fired_at: iso(NOW - 2 * DAY), fired_price: 299 }),
  T('k3', 'GONE', 10, 'above', { fired_at: iso(NOW - 30 * MIN) }),
  T('k4', 'NVDA', 90, 'below', { created_at: iso(NOW - 40 * DAY), expires_at: iso(NOW - 10 * DAY), note: 'buy more' }),
  T('k5', 'AAPL', 150, 'below', { created_at: iso(NOW - 200 * DAY), expires_at: iso(NOW - 20 * DAY) }),
  T('k6', 'MSFT', 450, 'above'),
  T('k7', 'MSFT', 350, 'below'),
];
const OWN = { HOLD: [{ symbol: 'AAPL', current_price: 190 }], WATCH: [{ symbol: 'MSFT' }, { symbol: 'NVDA' }] };
const cardSets = [
  await cards('all, no scope', { ...OWN, PTARG: C_T, WATCH_QUOTES: { AAPL: { price: 205 }, MSFT: { price: 299 } } }),
  await cards('portfolio scope', { ...OWN, PTARG: C_T, WATCH_QUOTES: { AAPL: { price: 201.5 } } }, { scope: ['AAPL'] }),
  await cards('watch scope, seen', { ...OWN, PTARG: C_T }, { scope: ['MSFT', 'NVDA'], staleSeen: ['k4'] }),
  await cards('paused', { ...OWN, PTARG: C_T }, { market: false, scope: ['AAPL'], detail: 'MSFT' }),
  await cards('detail two live', { ...OWN, PTARG: C_T, WATCH_QUOTES: { MSFT: { price: 400 } } }, { detail: 'MSFT', checked: ['MSFT'] }),
  await cards('detail no price', { ...OWN, PTARG: C_T }, { detail: 'MSFT' }),
  await cards('detail one live', { ...OWN, PTARG: [T('d1', 'AAPL', 95, 'below')], WATCH_QUOTES: { AAPL: { price: 107 } } }, { detail: 'AAPL', checked: ['AAPL'] }),
  await cards('detail empty, first ever', { ...OWN, PTARG: [] }, { detail: 'AAPL' }),
  await cards('detail empty, has others', { ...OWN, PTARG: [T('d1', 'MSFT', 95, 'below')] }, { detail: 'AAPL' }),
  await cards('paused detail none', { ...OWN, PTARG: [] }, { market: false, detail: 'AAPL' }),
];

// ── renew / orphan cleanup ──
reset(); A.set({ PTARG: [T('r1', 'NVDA', 90, 'below', { created_at: iso(NOW - 40 * DAY), expires_at: iso(NOW - 10 * DAY) })] });
await A.ptRenew('r1');
const renew = { before: { created_at: iso(NOW - 40 * DAY), expires_at: iso(NOW - 10 * DAY) }, patch: J(log.writes.find(w => w.op === 'update').patch), toast: log.writes.find(w => w.toast).toast };
reset(); A.set({ ...OWN, PTARG: [T('o1', 'GONE', 1, 'above'), T('o2', 'OLD', 1, 'above'), T('o3', 'OLD', 1, 'above', { fired_at: iso(NOW) }), T('o4', 'aapl', 1, 'above')] });
const n1 = await A.ptCleanupOrphans();
const cleanup = { removed: n1, toast: log.writes.find(w => w.toast).toast, left: A.get().PTARG.map(x => x.id) };
reset(); A.set({ ...OWN, PTARG: [T('o1', 'GONE', 1, 'above'), T('o4', 'AAPL', 1, 'above')] });
await A.ptCleanupOrphans(); cleanup.toastOne = log.writes.find(w => w.toast).toast;

// ── settings roll-up (state lines) ──
reset(); A.set({ PTARG: SET });
const rollup = text(A.ptSettingsHtml(true));

const out = { generatedFrom: 'web/app.html price-target block (PT_MAX_PER_SYMBOL … ptOpenRead), en-AT, UTC', now: iso(NOW), nowMs: NOW,
  evalTargets: EVAL_TARGETS, evaluate, horizonOf, clause, horizonLabel, when, distance, lists, rung, sweeps, notify, saves, markers, cards: cardSets, renew, cleanup, rollup };
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/pt_vectors.json', JSON.stringify(out, null, 1) + '\n');
console.log('evaluate', evaluate.map(e => e.out.map(h => h.id).join(',')));
console.log('when', when.map(w => `${w.minutes}:${w.out}`).join(' | '));
console.log('distance', distance.map(d => `${d.price}@${d.now} → ${d.text.replace(/\n/g, ' / ')}`).join('\n  '));
console.log('lists', lists);
console.log('saves'); for (const s of saves) console.log('  ', s.name.padEnd(30), JSON.stringify(s.opened && { price: s.opened.price, dir: s.opened.dir, days: s.opened.days }), JSON.stringify(s.out));
console.log('markers'); for (const m of markers) console.log('  ', m.name.padEnd(22), m.kind, JSON.stringify(m.text), m.animate);
console.log('cards'); for (const c of cardSets) console.log('  ', c.name, JSON.stringify({ crossing: c.crossing, stale: c.stale, detail: c.detail }, null, 1));
console.log('notify', JSON.stringify(notify.map(n => n.out)));
console.log('renew', renew, 'cleanup', cleanup);
console.log('rollup', rollup);
