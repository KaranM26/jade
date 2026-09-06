#!/usr/bin/env node
// Pass 4 of "know when it hits my number" — polish, which here means the edges
// where the app would otherwise say something untrue.
//   node scratchpad/verify_pass4_polish.mjs
//
// Three of the four items are about honesty, not decoration:
//   · a crossing held overnight must not read as "just now"
//   · a downgraded plan must PAUSE the watch, not make the targets vanish
//   · a target on a deleted symbol must not keep firing from nowhere
// The fourth (the marker's motion) is decoration, and is checked for the one
// thing decoration can get wrong: playing twice, or ignoring reduced motion.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };
const is  = (c, m) => (c ? ok : bad)(m);

const app = readFileSync(process.argv[2] || 'web/app.html', 'utf8');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const css = app.slice(0, app.indexOf('</style>'));
const grab = (re) => { const m = js.match(re); if (!m) { bad(`not found: ${re}`); return ''; } return m[0]; };

// ── quiet hours, executed ─────────────────────────────────────────────────
// applyQuiet decides WHEN. The body has to agree with it, and the two are
// written in different places, so they are run together here.
console.log('\nquiet hours · executed');
function quietCtx(q) {
  const ctx = vm.createContext({ localStorage: { getItem: () => JSON.stringify(q), setItem: () => {} }, USER: { id: 'u' } });
  vm.runInContext([
    grab(/function notifUid\(\)\{.*/),
    grab(/function notifQuiet\(\)\{.*/),
    grab(/function inQuiet\(h,q\)\{.*/),
    grab(/function applyQuiet\(atMs\)\{.*/),
  ].join('\n') + '\nglobalThis.__ = { applyQuiet, inQuiet, notifQuiet };', ctx);
  return ctx.__;
}
{
  const Q = quietCtx({ on: true, start: 22, end: 8 });
  const at3 = new Date('2026-09-05T03:00:00'); // local, inside 22–08
  const held = Q.applyQuiet(at3.getTime());
  is(held > at3.getTime(), 'a 03:00 crossing is held rather than fired');
  is(new Date(held).getHours() === 8, '…until the window ends at 08:00');
  const at2pm = new Date('2026-09-05T14:00:00').getTime();
  is(Q.applyQuiet(at2pm) === at2pm, 'a 14:00 crossing is not delayed at all');
  const O = quietCtx({ on: false, start: 22, end: 8 });
  is(O.applyQuiet(at3.getTime()) === at3.getTime(), 'quiet hours off means no delay, even at 03:00');
}

console.log('\nthe held body');
const notify = grab(/async function notifyCrossings\(hits\)\{[\s\S]*?\n\}/);
is(/const soon=Date\.now\(\)\+1200, at=applyQuiet\(soon\), held=at>soon\+6e4;/.test(notify),
   'notifyCrossings works out for itself whether the banner is being held');
is(/pt\.crossedBodyHeld/.test(notify) && /pt\.crossedBodyHeldMore/.test(notify),
   'a held banner uses its own copy rather than the immediate one');
is(/time:ptTime\(h\.at\|\|soon\)/.test(notify), 'the time in the body is the CROSSING time, not the delivery time');
is(/await notifyAPI\.alert\(title,body,at\)/.test(notify),
   'the time the body describes and the time it is scheduled for are the same value');
// The web Notification API cannot defer. Choosing the "while notifications were
// quiet" copy there would be a straight lie, since it fires immediately.
is(/if\(held&&!notifyAPI\.canDefer\(\)\)return;/.test(notify),
   'where the platform cannot defer, the banner is dropped instead of fired at 3am');
is(/canDefer\(\)\{return !!this\._L\(\);\}/.test(js), 'canDefer reports the native scheduler, not a guess');
is(/async alert\(title,body,when\)\{[\s\S]{0,120}at=when\|\|applyQuiet/.test(js),
   'alert() honours a time the caller already computed rather than recomputing a different one');
{
  const L = js.split('\n');
  const enAt = L.findIndex(l => /^\s*en:\{/.test(l)), deAt = L.findIndex(l => /^\s*de:\{/.test(l));
  const endAt = L.findIndex((l, i) => i > deAt && /^\};/.test(l));
  const dict = (a, b) => new Set(L.slice(a, b).flatMap(l => [...l.matchAll(/'(pt\.[a-zA-Z0-9.]+)':/g)].map(m => m[1])));
  const EN = dict(enAt, deAt), DE = dict(deAt, endAt < 0 ? L.length : endAt);
  const need = ['pt.crossedBody', 'pt.crossedBodyMore', 'pt.crossedBodyHeld', 'pt.crossedBodyHeldMore',
                'pt.paused', 'pt.emptyHint', 'pt.cleaned.one', 'pt.cleaned.other'];
  const miss = need.filter(k => !EN.has(k) || !DE.has(k));
  is(miss.length === 0, miss.length ? `missing in en or de: ${miss.join(', ')}` : `all ${need.length} Pass 4 strings exist in both languages`);
  const en = L.slice(enAt, deAt).join('\n');
  // the held copy is only worth having if it actually carries the clock time
  is(/'pt\.crossedBodyHeld':'[^']*\{time\}/.test(en) && /'pt\.crossedBodyHeldMore':'[^']*\{time\}/.test(en),
     'both held strings interpolate {time}');
  is(!/'pt\.crossedBody':'[^']*\{time\}/.test(en), '…and the immediate one does not, because "just now" needs no clock');
  is(/'pt\.crossedBodyMore':'[^']*\{n\}/.test(en) && /'pt\.crossedBodyHeldMore':'[^']*\{n\}/.test(en),
     'the coalesced strings say how many others crossed');
  is(/'pt\.paused':'[^']*kept exactly as you left them/.test(en),
     'the paused copy says the targets are kept, which is the half a user would doubt');
}

// ── the downgrade: paused, not vanished ───────────────────────────────────
console.log('\ndowngrade · watching pauses, targets stay');
for (const [fn, re] of [
  ['ptDetailHtml', /function ptDetailHtml\(sym\)\{[\s\S]*?\n\}/],
  ['ptMarker',     /function ptMarker\(sym\)\{[\s\S]*?\n\}/],
  ['ptSettingsHtml', /function ptSettingsHtml\(master\)\{[\s\S]*?\n\}/],
]) {
  const body = js.match(re)?.[0] || '';
  // the old shape — a bare early return on the gate — is what made them disappear
  is(!/if\(!marketEnabled\(\)\)return'';/.test(body),
     `${fn} no longer returns nothing on a downgrade`);
}
is(/function ptPausedHtml\(\)\{[\s\S]*?pt\.paused/.test(js), 'there is one paused notice, not three');
is(/if\(!marketEnabled\(\)&&!PTARG\.length\)return'';/.test(js),
   'the Settings roll-up still disappears when there is genuinely nothing to show');
{
  const d = js.match(/function ptDetailHtml\(sym\)\{[\s\S]*?\n\}/)?.[0] || '';
  is(/opacity:\.6;cursor:default/.test(d), 'a paused target row is read-only, not a control that only reaches the paywall');
}

// ── orphan cleanup, executed ──────────────────────────────────────────────
console.log('\norphans · executed');
{
  const deleted = [];
  const ctx = vm.createContext({
    HOLD: [{ symbol: 'VWCE' }], WATCH: [{ symbol: 'NVDA' }],
    PTARG: [
      { id: 'live-kept', symbol: 'VWCE', fired_at: null },
      { id: 'live-watched', symbol: 'NVDA', fired_at: null },
      { id: 'live-orphan', symbol: 'AAPL', fired_at: null },
      { id: 'fired-orphan', symbol: 'TSLA', fired_at: '2026-09-01T00:00:00Z' },
    ],
    toast: () => {}, plural: () => '',
    sb: { from: () => ({ delete: () => ({ in: (c, ids) => { deleted.push(...ids); return Promise.resolve({ error: null }); } }) }) },
  });
  vm.runInContext(grab(/async function ptCleanupOrphans\(\)\{[\s\S]*?\n\}/) +
    '\nglobalThis.__ = { ptCleanupOrphans, left: () => PTARG.map(x => x.id) };', ctx);
  const n = await ctx.__.ptCleanupOrphans();
  is(n === 1 && deleted.join() === 'live-orphan', 'only the live target whose symbol is in neither list is removed');
  is(ctx.__.left().includes('fired-orphan'),
     'a FIRED crossing on an orphaned symbol survives — its card is built to outlive the row');
  is(ctx.__.left().includes('live-kept') && ctx.__.left().includes('live-watched'),
     'targets on a held or watched symbol are untouched');
}
{
  // the write failed: dangling beats deleted-locally-but-not-recorded
  const ctx = vm.createContext({
    HOLD: [], WATCH: [], PTARG: [{ id: 'x', symbol: 'AAPL', fired_at: null }],
    toast: () => {}, plural: () => '',
    sb: { from: () => ({ delete: () => ({ in: () => Promise.resolve({ error: { message: 'nope' } }) }) }) },
  });
  vm.runInContext(grab(/async function ptCleanupOrphans\(\)\{[\s\S]*?\n\}/) +
    '\nglobalThis.__ = { ptCleanupOrphans, left: () => PTARG.map(x => x.id) };', ctx);
  const n = await ctx.__.ptCleanupOrphans();
  is(n === 0 && ctx.__.left().join() === 'x', 'a failed delete leaves the target in place rather than dropping it locally');
}
is(/await ptCleanupOrphans\(\);\s*\/\/ nothing dangles/.test(js) &&
   (js.match(/await ptCleanupOrphans\(\)/g) || []).length === 2,
   'both deletion paths clean up — a holding and a watchlist row');

// ── the marker's motion ───────────────────────────────────────────────────
console.log('\nmarker motion');
is(/@keyframes ptMarkIn\{/.test(css) && /\.pt-mark-in\{animation:ptMarkIn/.test(css), 'the marker has an entrance');
// verify_money_motion.mjs bans overshoot outside the loading tree, and a price
// chip is money, not delight. It caught this curve; the check stays here too so
// the reason travels with the animation.
is(/\.pt-mark-in\{animation:ptMarkIn [\d.]+s var\(--spring\)/.test(css),
   'and it uses the app\'s own --spring, so a money figure never bounces');
is(/@media \(prefers-reduced-motion:reduce\)\{\.pt-mark-in\{animation:none;\}\}/.test(css),
   'and it is switched off for reduced motion');
is(/PT_JUST_SET=e\.sym;/.test(js), 'saving a target arms it for that symbol');
is(/const fresh=PT_JUST_SET===sym; if\(fresh\)PT_JUST_SET=null;/.test(js),
   'the first row that draws it consumes it, so a re-render cannot replay the motion');
is(/class="sec-chip\$\{fresh\?' pt-mark-in':''\}"/.test(js), 'only the fresh marker gets the class');

console.log(fail ? `\n\x1b[31m${fail} failed\x1b[0m\n` : '\n\x1b[32mall green\x1b[0m\n');
process.exit(fail ? 1 : 0);
