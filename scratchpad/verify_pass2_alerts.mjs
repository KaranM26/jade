#!/usr/bin/env node
// Pass 2 of "know when it hits my number", plus the stock-read widening.
//   node scratchpad/verify_pass2_alerts.mjs
//
// Three things are checked, and the first is the one that matters most:
//   1. the position payload sent to stock-read is EXACTLY four fields wide, and
//      none of them is a size. A widening that quietly grows later is the risk
//      the sign-off was about, so the field list is asserted, not sampled.
//   2. the expiry horizon is user-picked, clamped, and readable back out of the
//      two timestamps it is stored in.
//   3. an expired target does not fire — it asks.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };
const is  = (c, m) => (c ? ok : bad)(m);

const app = readFileSync(process.argv[2] || 'web/app.html', 'utf8');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const fn  = readFileSync('supabase/functions/stock-read/index.ts', 'utf8');
const grab = (re) => { const m = js.match(re); if (!m) { bad(`not found in app.html: ${re}`); return ''; } return m[0]; };

const TODAY = '2026-09-05';
const NOW = Date.parse(TODAY + 'T12:00:00Z');
const ago = (n) => new Date(NOW - n * 86400000).toISOString();
const agoD = (n) => ago(n).slice(0, 10);

// t() is stubbed with the app's OWN en strings, pulled out of the file, so the
// horizon-label check below tests real copy rather than a fixture of my own.
const EN_HZ = Object.fromEntries([...js.matchAll(/'(pt\.hz\d+)':'([^']*)'/g)].slice(0, 4).map(m => [m[1], m[2]]));
const ctx = vm.createContext({
  t: (k) => EN_HZ[k] ?? k,
  todayStr: TODAY,
  HOLD: [], PTARG: [], USER: { id: 'u1' },
  localStorage: (() => { const m = {}; return { getItem: k => (k in m ? m[k] : null), setItem: (k, v) => { m[k] = String(v); } }; })(),
});
vm.runInContext([
  grab(/function holdingCalc\(h\)\{[\s\S]*?\n\}/),
  grab(/function holdBuyDate\(h\)\{[\s\S]*?\n\}/),
  grab(/function holdDateConfirmed\(h\)\{.*/),
  grab(/function daysHeld\(h\)\{[\s\S]*?\n\}/),
  grab(/function holdSincePayload\(sym\)\{[\s\S]*?\n\}/),
  grab(/const PT_MAX_PER_SYMBOL=.*/),
  grab(/const PT_HORIZONS=.*/),
  grab(/function ptUid\(\)\{.*/),
  grab(/function ptHorizonOf\(x\)\{[\s\S]*?\n\}/),
  grab(/function ptHorizonLabel\(n\)\{[\s\S]*?\n\}/),
  grab(/function ptStaleSeen\(\)\{.*/),
  grab(/const ptExpired=.*/),
  grab(/function ptStale\(\)\{[\s\S]*?\n\}/),
  grab(/function evaluateTargets\(targets,quotes,nowMs\)\{[\s\S]*?\n\}/),
].join('\n') + `
  globalThis.__ = { holdSincePayload, ptHorizonOf, ptStale, evaluateTargets, PT_HORIZONS, ptHorizonLabel,
                    setHold: h => { HOLD = h; }, setTargets: t => { PTARG = t; },
                    dismiss: ids => localStorage.setItem('finly_pt_stale_u1', JSON.stringify(ids)) };`, ctx);
const F = ctx.__;

// ── 1) the payload that widened stock-read ────────────────────────────────
console.log('\nposition payload · executed');
const H = (o) => Object.assign({ symbol: 'VWCE', qty: 12, buy_price: 100, current_price: 112.5,
                                 created_at: ago(190), buy_date: null, buy_date_confirmed: false }, o);
F.setHold([H({ buy_date: agoD(575), buy_date_confirmed: true })]);
const p = F.holdSincePayload('VWCE');

// THE privacy assertion. Not "does it omit qty" — "is this the whole object".
// A future field added without a second sign-off fails here and nowhere else.
is(JSON.stringify(Object.keys(p).sort()) === JSON.stringify(['basis', 'month', 'months_held', 'pct']),
   'the payload is exactly {basis, month, months_held, pct} and nothing more');
is(!('qty' in p) && !('value' in p) && !('cost' in p) && !('buy_price' in p),
   'no quantity, position value, cost basis or buy price is present');
is(p.pct === 12.5, 'pct is the return against the average buy price');
is(/^\d{4}-\d{2}$/.test(p.month), 'month is YYYY-MM — the day is never sent');
is(p.months_held === Math.round(575 / 30.44), 'months_held is rounded whole months');
is(p.basis === 'bought', 'a confirmed date reports basis "bought"');

F.setHold([H({ buy_date: null, buy_date_confirmed: false })]);
// The unconfirmed date is when the ROW was made. Calling that "bought" would put
// a purchase date in Jade's mouth that nobody gave it.
is(F.holdSincePayload('VWCE').basis === 'added', 'an unconfirmed date reports basis "added", never "bought"');
is(F.holdSincePayload('AAPL') === null, 'a symbol you do not hold sends no position at all');
F.setHold([H({ buy_price: 0 })]);
is(F.holdSincePayload('VWCE') === null, 'a zero cost basis sends nothing rather than a nonsense percentage');
F.setHold([H({ created_at: null, buy_date: null })]);
is(F.holdSincePayload('VWCE') === null, 'no date anywhere sends nothing rather than a guessed one');
F.setHold([H({ buy_date: '2027-01-01', buy_date_confirmed: true })]);
is(F.holdSincePayload('VWCE') === null, 'a future purchase date sends nothing');

// Counting occurrences across the whole file is wrong: a ternary like
// t(conf?'hold.since':'hold.sinceAdded') contains the definition shape too. Keys
// are looked up inside the two dictionary blocks instead.
const L = js.split('\n');
const enAt = L.findIndex(l => /^\s*en:\{/.test(l));
const deAt = L.findIndex(l => /^\s*de:\{/.test(l));
const endAt = L.findIndex((l, i) => i > deAt && /^\};/.test(l));
const dictKeys = (a, b) => new Set(L.slice(a, b).flatMap(l => [...l.matchAll(/'([a-z]+\.[a-zA-Z0-9.]+)':/g)].map(m => m[1])));
const EN = dictKeys(enAt, deAt), DE = dictKeys(deAt, endAt < 0 ? L.length : endAt);
console.log('\nposition payload · wiring');
is(/position:holdSincePayload\(sym\)/.test(js), 'getStockRead sends it under `position`');
is(/const hp=holdSincePayload\(sym\);return hp\?/.test(js) && /sd\.readUsesPosition['"]?:['"]?sd\.readUsesPositionAdded/.test(js),
   'the read button says so, only when held, and in the wording the basis allows');
for (const k of ['sd.readUsesPosition', 'sd.readUsesPositionAdded', 'hold.since', 'hold.sinceAdded']) {
  is(EN.has(k) && DE.has(k), `${k} is translated in both en and de`);
}
// the heading over the block has to agree with the date printed under it
is(/t\(conf\?'hold\.since':'hold\.sinceAdded'\)/.test(js),
   'the "Since you bought" heading switches to "Since you added it" for an unconfirmed date');

console.log('\nstock-read edge function');
is(/b\.position as Record/.test(fn), 'the function reads the position block');
is(/never will|never state, estimate or imply a size/.test(fn), 'the data block tells the model it cannot know the size');
is(/Say 'since you added it' and never 'since you bought'/.test(fn), "the 'added' case is spelled out in the data block");
is(/Never mention or guess the size of the holding/.test(fn), 'the system prompt forbids stating a size');
is(/never congratulate or commiserate/.test(fn), 'and forbids reacting to the gain or loss');
is(/With no position block, /.test(fn) && /say nothing at all about the user owning it/.test(fn),
   'a watchlist read is told to stay silent about ownership');
// the header comment is the contract a future reader will trust
is(/PRIVACY: what this function receives, exactly/.test(fn) && /no quantity, no position value, no cost basis/.test(fn),
   'the header states the new contract instead of the old "no user data" claim');
is(!/no profit or loss ever reaches this function/.test(fn), 'the superseded privacy claim is gone, not left to mislead');

// ── 2) the horizon ────────────────────────────────────────────────────────
console.log('\nexpiry horizon · executed');
is(JSON.stringify(F.PT_HORIZONS) === '[30,90,180,365]', 'the offered horizons are 30 / 90 / 180 / 365 days');
// decision #4 is "user-picked, defaulting to 90; never-expires is not offered".
// A "never" option would have to reach the store as a null expiry, so that is
// what is asserted — the prose in the comment above it proves nothing.
is(F.PT_HORIZONS.every(n => Number.isFinite(n) && n > 0), 'every offered horizon is a real number of days');
is(!/expires_at:\s*null/.test(js), 'no code path stores a null expiry, so "never" cannot be reached');
// ptHorizonLabel spells its keys out one by one so the i18n scan can see them.
// That duplication is only safe while it covers every offered horizon.
{
  const labels = F.PT_HORIZONS.map(n => F.ptHorizonLabel(n));
  is(new Set(labels).size === F.PT_HORIZONS.length && labels.every(l => l && !/^pt\./.test(l)),
     'every offered horizon has its own label — the branch list has not fallen behind PT_HORIZONS');
}
const T = (o) => Object.assign({ id: 't1', symbol: 'AAPL', target_price: 210, direction: 'above',
                                 created_at: ago(0), expires_at: ago(-90), fired_at: null }, o);
is(F.ptHorizonOf(T({ created_at: ago(0), expires_at: ago(-30) })) === 30, 'a 30-day target reads back as 30');
is(F.ptHorizonOf(T({ created_at: ago(0), expires_at: ago(-365) })) === 365, 'a 365-day target reads back as 365');
is(F.ptHorizonOf(T({ created_at: ago(0), expires_at: ago(-100) })) === 90, 'an off-list span snaps to the nearest offered one');
is(F.ptHorizonOf(T({ expires_at: null })) === 90, 'a target with no expiry falls back to the 90-day default');
is(F.ptHorizonOf(T({ created_at: ago(-10), expires_at: ago(0) })) === 90, 'a backwards span falls back rather than returning a negative');
is(F.ptHorizonOf(null) === 90, 'a missing target does not throw');
is(/const days=PT_HORIZONS\.includes\(\+e\.days\)\?\+e\.days:PT_HORIZON_DAYS;/.test(js),
   'ptSave clamps to the offered list before storing');
is(/expires_at:new Date\(Date\.now\(\)\+days\*86400000\)/.test(js), 'saving resets the clock from now, on edit as well as create');
is(/'pt\.expiryNote':'Watches for \{when\}/.test(js), 'the expiry note names the chosen horizon, not a hardcoded 90');
for (const k of ['pt.hz30', 'pt.hz90', 'pt.hz180', 'pt.hz365', 'pt.expiryLbl',
                 'pt.staleTitle', 'pt.staleBody', 'pt.staleNow', 'pt.staleKeep', 'pt.staleDrop',
                 'pt.staleLater', 'pt.renewed']) {
  is(EN.has(k) && DE.has(k), `${k} is translated in both en and de`);
}

// ── 3) expired does not fire — it asks ────────────────────────────────────
console.log('\nstale targets · executed');
const expired = T({ id: 'x', expires_at: ago(6) }),
      live    = T({ id: 'l', expires_at: ago(-40) }),
      hit     = T({ id: 'h', expires_at: ago(6), fired_at: ago(7) });
F.setTargets([expired, live, hit]);
const q = { AAPL: { price: 999 } }; // far past the target, so only expiry can stop it
is(F.evaluateTargets([expired], q, NOW).length === 0, 'an expired target does not fire even when the price is past it');
is(F.evaluateTargets([live], q, NOW).length === 1, '…while a live one on the same price does');
is(F.ptStale().map(x => x.id).join() === 'x', 'only the expired, never-reached target is asked about');
F.dismiss(['x']);
is(F.ptStale().length === 0, 'dismissing it on this device stops it asking again');
F.dismiss([]);
is(F.ptStale().length === 1, '…and that dismissal is the only thing suppressing it');
is(/created_at:new Date\(\)\.toISOString\(\)/.test(js.match(/async function ptRenew\(id\)\{[\s\S]*?\n\}/)?.[0] || ''),
   'renewing moves created_at too, so the horizon still reads back correctly');
is(/const days=ptHorizonOf\(row\);/.test(js.match(/async function ptRenew\(id\)\{[\s\S]*?\n\}/)?.[0] || ''),
   'a renewed target keeps its own horizon rather than being promoted to 90 days');
is(/\$\{ptStaleHtml\(HOLD\.map/.test(js) && /\$\{ptStaleHtml\(WATCH\.map/.test(js),
   'the prompt is drawn on both Portfolio and Watchlist');
is(/expires_at:iso\(plusDays\(-6\)\),fired_at:null/.test(js), 'the demo DB seeds an expired, never-reached target to walk it');

console.log(fail ? `\n\x1b[31m${fail} failed\x1b[0m\n` : '\n\x1b[32mall green\x1b[0m\n');
process.exit(fail ? 1 : 0);
