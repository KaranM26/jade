#!/usr/bin/env node
// Local notifications (H4) — golden vectors for the native port.
//
// The REAL notifications block of web/app.html (from `const NOTIF_ID_BASE` up to
// `function pageNotifications`) run in a vm with the English strings, a fixed clock and a
// fake Capacitor LocalNotifications that records what rescheduleNotifications() schedules.
// The inputs the rules read (the budget, planCalc, the cycle days and totals, the setup
// state, bank connections, upcoming items) are stubbed per scenario: each of those is
// already vector-checked on its own, so here only the rules, quiet hours, the 60s floor,
// the sort and the 32 cap are under test. Also read back: inQuiet and applyQuiet directly.
//
// Run in Europe/Vienna, so local hours, 09:00 / 18:00 / 19:00 and the DST change are real.
// Output: native/ios/JadeApp/Tests/JadeCoreTests/notif_vectors.json
// Usage:  TZ=Europe/Vienna node scratchpad/gen_notif_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

if (process.env.TZ !== 'Europe/Vienna') { console.error('run with TZ=Europe/Vienna'); process.exit(1); }
const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const a = js.indexOf('const NOTIF_ID_BASE'), b = js.indexOf('function pageNotifications');
if (a < 0 || b < a) throw new Error('notifications block not found');
// `const` would stay out of the context's globals; the block's own consts are read through these.
const BLOCK = js.slice(a, b) + '\n;globalThis.__NOTIF_RULES=NOTIF_RULES;';
const EN = {};
for (const m of src.matchAll(/'((?:notif|consent|plan)\.[A-Za-z0-9.]+)':'([^']*)'/g)) if (!(m[1] in EN)) EN[m[1]] = m[2];

function run(sc) {
  const NOW = sc.now;
  class FixedDate extends Date {
    constructor(...x) { if (x.length) super(...x); else super(NOW); }
    static now() { return NOW; }
  }
  const store = {};
  if (sc.master !== false) store['finly_notify_u1'] = '1';
  if (sc.rules) store['finly_notif_rules_u1'] = JSON.stringify(sc.rules);
  if (sc.quiet) store['finly_notif_quiet_u1'] = JSON.stringify(sc.quiet);
  const scheduled = [];
  const L = {
    checkPermissions: async () => ({ display: 'granted' }),
    getPending: async () => ({ notifications: [] }),
    cancel: async () => {},
    schedule: async ({ notifications }) => { for (const n of notifications) scheduled.push({ title: n.title, body: n.body, at: n.schedule.at.getTime() }); },
  };
  const ctx = vm.createContext({
    Date: FixedDate, Math, Number, String, JSON, Object, Array, Intl, Promise, parseInt, console,
    localStorage: { getItem: k => (k in store ? store[k] : null), setItem: (k, v) => { store[k] = String(v); } },
    window: { Capacitor: { Plugins: { LocalNotifications: L } } },
    USER: { id: 'u1' }, DEMO: !!sc.demo, P: {}, CUR: '€',
    today: new FixedDate(),
    B: { viewBudget: sc.viewBudget, cycleDay: sc.cycleDay },
    TX: Array(sc.txCount || 0).fill({}),
    BANKCONN: sc.banks || [],
    UPCOMING: sc.upcoming || [],
    ALERT_ID_BASE: 900000,
    setupState: () => (sc.deferred ? { deferred: sc.deferred } : {}),
    planCalc: () => { if (sc.perWeek == null) throw new Error('no plan'); return { perWeek: sc.perWeek }; },
    cycleDaysInfo: () => sc.days,
    getCycleTotals: () => ({ ccTotal: sc.spent }),
    fmtDate: s => { if (!s) return '–'; return new Date(s + 'T00:00:00').toLocaleDateString('en-AT', { day: 'numeric', month: 'short' }); },
    t: (k, v) => { let s = EN[k]; if (s == null) throw new Error('missing ' + k); s = s.replace(/\{app\}/g, 'Jade'); for (const [kk, vv] of Object.entries(v || {})) s = s.split('{' + kk + '}').join(String(vv)); return s; },
  });
  vm.runInContext(BLOCK, ctx);
  return vm.runInContext('rescheduleNotifications()', ctx).then(() => ({ scheduled, ctx }));
}

const at = (y, mo, d, h = 12, mi = 0) => new Date(y, mo - 1, d, h, mi).getTime();
const HOUR = 3600000, DAY = 86400000;
const days = (total, passed, isCurrent = true) => ({ total, passed, left: total - passed + 1, isCurrent });
const base = { now: at(2026, 10, 24, 12), viewBudget: 1200, cycleDay: 1, perWeek: 210.4, days: days(31, 24), spent: 700, txCount: 40 };

const scenarios = [
  { name: 'only the calendar rules, quiet hours on by default', ...base },
  { name: 'master off schedules nothing', ...base, master: false },
  { name: 'demo schedules nothing', ...base, demo: true },
  { name: 'every rule switched off but weekly', ...base, rules: { cycle_start: false, harvest: false, edge: false, upcoming: false, consent_expiring: false, setup_nudge: false } },
  { name: 'quiet hours off', ...base, quiet: { on: false, start: 22, end: 8 } },
  { name: 'quiet 07–10 holds the 09:00 nudges to 10:00', ...base, quiet: { on: true, start: 7, end: 10 } },
  { name: 'quiet start equals end is no window', ...base, quiet: { on: true, start: 9, end: 9 } },
  { name: 'cycle day 15, on the 3rd (still last month\'s cycle)', ...base, now: at(2026, 11, 3, 8), cycleDay: 15 },
  { name: 'cycle day 31 rolls over short months', ...base, now: at(2027, 1, 31, 20), cycleDay: 31 },
  { name: 'across the DST change (25 Oct 2026)', ...base, now: at(2026, 10, 24, 23, 30) },
  // The web steps the weekly nudge by a fixed 7×24h, so after the spring change it lands at 10:00.
  // The native port steps calendar weeks and keeps 09:00 — `nativeFix` names the divergence.
  { name: 'weekly across the spring DST change (28 Mar 2027)', ...base, now: at(2027, 3, 17, 12), nativeFix: 'weekly-dst' },
  { name: 'edge: projected over budget', ...base, spent: 1100, days: days(31, 20) },
  { name: 'edge: already over', ...base, spent: 1320.6, days: days(31, 24) },
  { name: 'edge: last day is no nudge', ...base, spent: 1300, days: days(31, 31) },
  { name: 'edge: on pace is no nudge', ...base, spent: 300, days: days(31, 24) },
  { name: 'edge: past cycle is no nudge', ...base, spent: 1300, days: { total: 31, passed: 31, left: 0, isCurrent: false } },
  { name: 'edge: tomorrow 18:00 falls in quiet 17–20', ...base, spent: 1100, days: days(31, 20), quiet: { on: true, start: 17, end: 20 } },
  { name: 'no plan falls back to a quarter of the budget? (planCalc throws → 0)', ...base, perWeek: null },
  { name: 'negative per-week is floored at 0', ...base, perWeek: -55.5 },
  { name: 'setup nudge 48h after deferring, nothing landed', ...base, txCount: 0, deferred: new Date(at(2026, 10, 23, 15)).toISOString() },
  { name: 'setup nudge due in 30s is under the 60s floor', ...base, txCount: 0, deferred: new Date(base.now - 48 * HOUR + 30000).toISOString() },
  { name: 'setup nudge due in 90s clears the floor', ...base, txCount: 0, deferred: new Date(base.now - 48 * HOUR + 90000).toISOString() },
  { name: 'setup nudge window passed', ...base, txCount: 0, deferred: new Date(at(2026, 10, 20, 15)).toISOString() },
  { name: 'setup nudge gone once a rail landed', ...base, txCount: 3, deferred: new Date(at(2026, 10, 23, 15)).toISOString() },
  { name: 'consent: soonest of two banks, T-14 and T-3', ...base, banks: [{ bank_name: 'Revolut', valid_until: '2027-01-20T10:00:00Z' }, { bank_name: 'Bank Austria', valid_until: '2026-12-01T10:00:00Z' }, { bank_name: 'N26' }] },
  { name: 'consent: inside 14 days, only T-3 left', ...base, banks: [{ bank_name: 'Revolut', valid_until: '2026-11-02T10:00:00Z' }] },
  { name: 'consent: expired is no nudge', ...base, banks: [{ bank_name: 'Revolut', valid_until: '2026-10-01T10:00:00Z' }] },
  { name: 'consent: no bank name', ...base, banks: [{ valid_until: '2026-12-01T10:00:00Z' }] },
  { name: 'upcoming: 2 days before, imminent, past, beyond 21 days, income ignored', ...base,
    upcoming: [
      { id: 'u1', kind: 'out', label: 'Car insurance', amount: 412.5, date: '2026-11-04' },
      { id: 'u2', kind: 'out', label: '', amount: 60, date: '2026-10-25' },
      { id: 'u3', kind: 'out', label: 'Old', amount: 10, date: '2026-10-20' },
      { id: 'u4', kind: 'out', label: 'Far', amount: 10, date: '2026-11-20' },
      { id: 'u5', kind: 'in', label: 'Bonus', amount: 900, date: '2026-11-01' },
      { id: 'u6', kind: 'out', label: 'Today', amount: 5, date: '2026-10-24' },
      // 21.9 days out: just beyond the 21-day window (in at 22)
      { id: 'u7', kind: 'out', label: 'Edge of window', amount: 7, date: '2026-11-15' },
      { id: 'u8', kind: 'out', label: 'Inside window', amount: 8, date: '2026-11-14' },
    ] },
  { name: 'the 32 cap keeps the soonest', ...base,
    upcoming: Array.from({ length: 30 }, (_, i) => ({ id: 'b' + i, kind: 'out', label: 'Bill ' + i, amount: 10 + i, date: new Date(at(2026, 10, 27 + (i % 10), 12)).toISOString().slice(0, 10) })) },
];

const out = { generated: 'scratchpad/gen_notif_vectors.mjs', tz: 'Europe/Vienna', scenarios: [], quiet: [] };
for (const sc of scenarios) {
  const { scheduled } = await run(sc);
  const input = { ...sc }; delete input.name;
  out.scenarios.push({ name: sc.name, input, scheduled });
}
// inQuiet / applyQuiet on their own
const { ctx } = await run({ ...base, master: false });
for (const q of [{ on: true, start: 22, end: 8 }, { on: true, start: 7, end: 10 }, { on: true, start: 9, end: 9 }, { on: false, start: 22, end: 8 }, { on: true, start: 0, end: 23 }]) {
  ctx.localStorage.setItem('finly_notif_quiet_u1', JSON.stringify(q));
  const hours = Array.from({ length: 24 }, (_, h) => ctx.inQuiet(h, q));
  const applied = [at(2026, 10, 24, 23, 15), at(2026, 10, 24, 3), at(2026, 10, 24, 8), at(2026, 10, 24, 7, 59), at(2026, 10, 24, 9, 30), at(2026, 10, 24, 21, 59), at(2026, 10, 25, 1, 30), at(2026, 3, 29, 1, 30)]
    .map(ms => ({ ms, out: ctx.applyQuiet(ms) }));
  out.quiet.push({ q, hours, applied });
}
out.rules = ctx.__NOTIF_RULES.map(r => ({ id: r.id, label: EN[r.labelKey].replace(/\{app\}/g, 'Jade'), desc: EN[r.descKey].replace(/\{app\}/g, 'Jade') }));
const dest = 'native/ios/JadeApp/Tests/JadeCoreTests/notif_vectors.json';
writeFileSync(dest, JSON.stringify(out, null, 1) + '\n');
console.log(`${out.scenarios.length} scenarios, ${out.scenarios.reduce((s, x) => s + x.scheduled.length, 0)} notifications → ${dest}`);
for (const s of out.scenarios) console.log(String(s.scheduled.length).padStart(3), s.name);
