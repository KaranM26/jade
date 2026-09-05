#!/usr/bin/env node
// Purchase date on holdings — gap #7 of the price-alert build plan. Run from the repo root:
//   node scratchpad/verify_buy_date.mjs
//
// The date exists so a return figure has a PERIOD attached. The checks that matter
// are therefore about arithmetic and about honesty: a date we invented must never
// be presented as one the user gave, and must never be annualised from.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };
const is  = (c, m) => (c ? ok : bad)(m);

const app = readFileSync(process.argv[2] || 'web/app.html', 'utf8');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

console.log('\nsyntax');
try { new vm.Script(js); ok('inline script parses'); }
catch (e) { bad(`syntax error: ${e.message}`); }

// ── the date + period functions, executed ─────────────────────────────────
console.log('\nheld period · executed');
const grab = (re) => { const m = js.match(re); if (!m) bad(`not found: ${re}`); return m ? m[0] : ''; };
const src = ['function holdBuyDate\\(h\\)\\{[\\s\\S]*?\\n\\}',
             'function holdDateConfirmed\\(h\\)\\{.*',
             'function daysHeld\\(h\\)\\{[\\s\\S]*?\\n\\}',
             'function heldLabel\\(days\\)\\{[\\s\\S]*?\\n\\}',
             'function holdCagr\\(h\\)\\{[\\s\\S]*?\\n\\}',
             'function holdingCalc\\(h\\)\\{[\\s\\S]*?\\n\\}'].map(r => grab(new RegExp(r)));

const TODAY = '2026-09-05';
const ctx = vm.createContext({
  todayStr: TODAY,
  // the real plural()/t() contract, reduced to what these functions ask of it
  plural: (n, k, v) => `${n}|${k}${n === 1 ? '.one' : '.other'}`,
  t: (k, v) => `${k}(${JSON.stringify(v || {})})`,
});
vm.runInContext(src.join('\n') + `
  globalThis.__ = { holdBuyDate, holdDateConfirmed, daysHeld, heldLabel, holdCagr, holdingCalc };`, ctx);
const F = ctx.__;
const ago = (n) => { const d = new Date(Date.parse(TODAY + 'T00:00:00Z') - n * 86400000); return d.toISOString().slice(0, 10); };
const H = (o) => Object.assign({ symbol: 'VWCE', qty: 12, buy_price: 105.2, current_price: 118.4,
                                 created_at: ago(190) + 'T09:00:00Z', buy_date: null, buy_date_confirmed: false }, o);

// the legacy path is the NORMAL path: a local-first user never runs a migration
is(F.holdBuyDate(H({})) === ago(190), 'a holding with no buy_date falls back to created_at');
is(F.holdDateConfirmed(H({})) === false, '…and that fallback is NOT reported as confirmed');
is(F.holdBuyDate(H({ buy_date: '2025-02-10' })) === '2025-02-10', 'a stored buy_date wins over created_at');
is(F.holdDateConfirmed(H({ buy_date: '2025-02-10', buy_date_confirmed: true })) === true, 'a user-entered date is confirmed');
is(F.holdBuyDate(H({ buy_date: '2025-02-10T00:00:00Z' })) === '2025-02-10', 'a timestamptz value is truncated to a date');
is(F.holdBuyDate(H({ created_at: null })) === null, 'no date anywhere returns null, not a guess');
is(F.holdBuyDate(H({ buy_date: 'not-a-date', created_at: null })) === null, 'a malformed date is rejected, not parsed');

is(F.daysHeld(H({ buy_date: ago(0) })) === 0, 'bought today = 0 days held');
is(F.daysHeld(H({ buy_date: ago(45) })) === 45, 'day count is exact');
// A future date is a typo or a timezone edit. Reporting "held -3 days" is worse than silence.
is(F.daysHeld(H({ buy_date: '2027-01-01' })) === null, 'a future purchase date yields no holding period');

console.log('\nheldLabel · boundaries');
is(F.heldLabel(null) === '', 'no period renders nothing');
is(F.heldLabel(1) === '1|hold.days.one', '1 day is singular');
is(F.heldLabel(30) === '30|hold.days.other', '30 days still reads in days');
is(F.heldLabel(31) === '1|hold.months.one', '31 days rolls to one month');
is(F.heldLabel(200) === '7|hold.months.other', '200 days reads in months');
is(F.heldLabel(366) === '1|hold.years.one', 'a year and a day reads as one year');
// 729 days rounds to 12 residual months — "1y 12m" is the classic off-by-one here.
const y729 = F.heldLabel(729);
is(!/12/.test(y729.split('m:')[1] || y729) && y729 === '2|hold.years.other',
   `729 days does not render as "1y 12m" (got ${y729})`);
is(F.heldLabel(800).startsWith('hold.yearsMonths'), '800 days reads as years + months');

console.log('\nannualised · executed');
const conf = (d) => H({ buy_date: ago(d), buy_date_confirmed: true });
is(F.holdCagr(conf(200)) === null, 'under a year, no annualised figure (it would be noise)');
is(F.holdCagr(H({ buy_date: ago(575) })) === null,
   'an UNCONFIRMED date is never annualised from — the period would be invented');
const r = F.holdCagr(conf(575));
is(r != null && Math.abs(r - 7.8) < 0.15, `575 days at +12.55% total annualises to ~7.8%/yr (got ${r && r.toFixed(2)})`);
// sanity: the annualised figure must sit below the total for a gain held over a year
const tot = F.holdingCalc(conf(575)).plp;
is(r < tot, `annualised (${r.toFixed(2)}%) is below the total (${tot.toFixed(2)}%) for a multi-year gain`);
// A zero cost basis makes val/cost Infinity. TWO guards stand in the way — the
// c.cost>0 precondition and the Number.isFinite on the result — so this asserts
// the OUTCOME and the mutation harness must break the last one to make it fire.
is(F.holdCagr(H({ buy_date: ago(575), buy_date_confirmed: true, buy_price: 0 })) === null,
   'a zero cost basis produces no annualised figure rather than Infinity');
is(/return Number\.isFinite\(r\)\?r:null;/.test(js),
   'holdCagr returns null for any non-finite result (the guard of last resort)');
// a loss must annualise negative, not blow up
const loss = F.holdCagr(H({ buy_date: ago(730), buy_date_confirmed: true, buy_price: 200, current_price: 150 }));
is(loss != null && loss < 0, `a loss annualises negative (got ${loss && loss.toFixed(2)}%)`);

// ── the honesty rules, as wired ───────────────────────────────────────────
console.log('\nhonesty');
is(/hold\.boughtApprox/.test(js) && /t\(conf\?'hold\.bought':'hold\.boughtApprox'/.test(js),
   'an estimated date is labelled differently from a confirmed one');
is(/'hold\.boughtApprox':'added \{date\}'/.test(js),
   "the estimated label says 'added', not 'bought' — it is the row's creation date");
is(/!holdDateConfirmed\(h\)/.test(js.match(/function holdCagr[\s\S]*?\n\}/)[0]),
   'holdCagr refuses an unconfirmed date');
is(/'hold\.annualNote'/.test(js) && /single purchase on that date/.test(js),
   'the annualised figure states the single-purchase assumption it rests on');
is(/cagr!=null\?/.test(js), 'the annualised block is omitted entirely when there is no figure');
// fmtDate() prints day+month only, which cannot say WHICH February a 1y7m-old
// purchase was in. The buy date carries a year whenever it is not this one.
is(/function holdDateLabel\(iso\)/.test(js) && /\{year:'numeric'\}/.test(js),
   'a purchase date outside the current year prints its year');
is(!/'hold\.bought[A-Za-z]*',\{date:fmtDate\(/.test(js),
   'the buy date does not go through fmtDate (which drops the year)');

// ── the form ──────────────────────────────────────────────────────────────
console.log('\nform');
is(/id="h-date" type="date" max="\$\{todayStr\}"/.test(js), 'the date input caps at today in the picker itself');
is(/if\(row\.buy_date>todayStr\)\{toastWarn\(t\('hold\.futureDate'\)\);return;\}/.test(js),
   'a future date is rejected on save too (the picker cap is not a validation)');
const saveFn = (js.match(/async function saveHolding\(id\)\{[\s\S]*?\n\}/) || [''])[0];
is(/buy_date_confirmed:true/.test(saveFn),
   'saving through the FORM marks the date confirmed (checked inside saveHolding, not globally — the demo seed carries the same literal)');
is(/buy_date:\(document\.getElementById\('h-date'\)/.test(saveFn), 'the form reads the date input');
is(/value="\$\{h\?\(holdBuyDate\(h\)\|\|todayStr\):todayStr\}"/.test(js),
   'the field defaults to today for a new holding and to the known date for an existing one');

// ── the store ─────────────────────────────────────────────────────────────
console.log('\nstore');
is(/buy_date:plusDays\(-575\),buy_date_confirmed:true/.test(js), 'the demo seeds a confirmed, over-a-year-old date');
is(/buy_date:null,buy_date_confirmed:false/.test(js),
   'the demo also seeds an UNCONFIRMED holding — the state every pre-existing row is in');
const writes = [...js.matchAll(/from\('holdings'\)\.(update|delete)\([^\n]*/g)].map(m => m[0]);
is(writes.length > 0 && writes.every(w => /\.eq\(/.test(w)), `every holdings update/delete is .eq-filtered (${writes.length})`);

// ── i18n parity ───────────────────────────────────────────────────────────
console.log('\ni18n');
const lines = js.split('\n');
const enAt = lines.findIndex(l => /^\s*en:\{/.test(l));
const deAt = lines.findIndex(l => /^\s*de:\{/.test(l));
const endAt = lines.findIndex((l, i) => i > deAt && /^\};/.test(l));
const keysIn = (a, b) => new Set(lines.slice(a, b).flatMap(l => [...l.matchAll(/'(hold\.[a-zA-Z0-9.]+)':/g)].map(m => m[1])));
const en = keysIn(enAt, deAt), de = keysIn(deAt, endAt < 0 ? lines.length : endAt);
is(en.size >= 15, `en defines ${en.size} hold.* strings`);
const missing = [...en].filter(k => !de.has(k));
is(missing.length === 0, missing.length ? `de is missing: ${missing.join(', ')}` : `de defines all ${de.size} of them`);
// plural() builds its key at runtime, so both halves of every pluralised key must exist
for (const base of ['hold.days', 'hold.months', 'hold.years'])
  is(en.has(base + '.one') && en.has(base + '.other') && de.has(base + '.one') && de.has(base + '.other'),
     `${base} has .one and .other in both languages`);
const used = new Set([...js.matchAll(/t\('(hold\.[a-zA-Z0-9.]+)'/g)].map(m => m[1]));
const undef = [...used].filter(k => !en.has(k));
is(undef.length === 0, undef.length ? `used but never defined: ${undef.join(', ')}` : `all ${used.size} directly-used hold.* keys are defined`);

console.log(fail ? `\n\x1b[31m${fail} check(s) failed\x1b[0m\n` : '\n\x1b[32mall checks passed\x1b[0m\n');
process.exit(fail ? 1 : 0);
