#!/usr/bin/env node
// Pass 3 of "know when it hits my number" — the delivery ladder and the second
// caller of the sweep.  node scratchpad/verify_pass3_ladder.mjs
//
// Two things are being defended here, and neither is a rendering detail:
//
//   1. THE ORDER OF OPERATIONS. evaluateTargets() being pure was never the whole
//      guard — the sequence around it (read, fetch, evaluate, RECORD, then
//      notify) is what decides whether an alert repeats. sweepPass() is executed
//      with fake io so that sequence is asserted, not read.
//   2. THE LADDER CANNOT OPT YOU UP. Rung D is the only one that transmits a
//      financial intention. The build plan's named risk is it quietly becoming
//      the default; the assertions below are that nothing can select it.
//
// The background caller is run in a context with NO document and NO window,
// which is the honest form of "without the app being opened".
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };
const is  = (c, m) => (c ? ok : bad)(m);

const app = readFileSync(process.argv[2] || 'web/app.html', 'utf8');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const grab = (re) => { const m = js.match(re); if (!m) { bad(`not found: ${re}`); return ''; } return m[0]; };

const NOW = Date.parse('2026-09-05T12:00:00Z');
const inD = (n) => new Date(NOW + n * 86400000).toISOString();

// ── the sweep, executed with fakes ────────────────────────────────────────
// Deliberately NO `document`, NO `window`, NO localStorage in this context: if
// sweepPass() or evaluateTargets() ever reached for one, this file stops
// compiling rather than passing.
function makeSweep() {
  const ctx = vm.createContext({});
  vm.runInContext([
    grab(/function evaluateTargets\(targets,quotes,nowMs\)\{[\s\S]*?\n\}/),
    grab(/async function sweepPass\(io\)\{[\s\S]*?\n\}/),
  ].join('\n') + '\nglobalThis.__ = { sweepPass, evaluateTargets };', ctx);
  return ctx.__;
}
const S = makeSweep();

const T = (o) => Object.assign({ id: 't1', symbol: 'AAPL', target_price: 210, direction: 'above',
                                 created_at: inD(-10), expires_at: inD(80), fired_at: null }, o);
// a recording io that remembers what it was asked to do, in order
function io(over) {
  const log = [];
  const base = {
    now: NOW,
    targets: () => [T({})],
    quotes: async (syms) => { log.push('quotes:' + syms.join('+')); return { AAPL: { price: 214.3 } }; },
    markFired: async (h) => { log.push('mark:' + h.id); return true; },
    notify: async (hits) => { log.push('notify:' + hits.length); },
    log,
  };
  return Object.assign(base, over || {});
}

console.log('\nthe sweep · executed with no DOM');
{
  const o = io();
  const r = await S.sweepPass(o);
  is(r.hits.length === 1, 'a target the price has passed produces exactly one crossing');
  is(o.log.join(' | ') === 'quotes:AAPL | mark:t1 | notify:1',
     'the order is fetch, then RECORD, then notify — an announced-but-unrecorded crossing repeats');
  is(r.checked.join() === 'AAPL', 'the symbols actually resolved are reported back as checked');
}
{
  // the same pass again, with the target now marked fired: silence
  const o = io({ targets: () => [T({ fired_at: inD(0) })] });
  const r = await S.sweepPass(o);
  is(r.hits.length === 0 && o.log.length === 0, 'a target that already fired is not re-fetched or re-fired');
}
{
  const o = io({ targets: () => [T({ expires_at: inD(-1) })] });
  const r = await S.sweepPass(o);
  is(r.hits.length === 0 && o.log.length === 0, 'an expired target is dropped before the network call, not after');
}
{
  // the provider missed. Saying nothing is right; claiming "checked" is not.
  const o = io({ quotes: async () => ({}) });
  const r = await S.sweepPass(o);
  is(r.hits.length === 0 && r.checked.length === 0, 'no quotes means nothing checked and nothing fired');
  is(!o.log.some(l => l.startsWith('notify')), '…and nothing announced');
}
{
  // the write failed. Better a late alert than one that repeats every open.
  const o = io({ markFired: async () => false });
  const r = await S.sweepPass(o);
  is(r.hits.length === 0 && !o.log.some(l => l.startsWith('notify')),
     'a crossing that could not be recorded is NOT announced');
}
{
  // several at once must arrive as ONE notification — muting is unrecoverable
  const o = io({
    targets: () => [T({ id: 'a', symbol: 'AAPL' }), T({ id: 'b', symbol: 'NVDA', target_price: 100 }),
                    T({ id: 'c', symbol: 'VUSA', target_price: 50 })],
    quotes: async () => ({ AAPL: { price: 214.3 }, NVDA: { price: 131 }, VUSA: { price: 98 } }),
  });
  const r = await S.sweepPass(o);
  is(r.hits.length === 3, 'three crossings in one pass are all recorded');
  is(o.log.filter(l => l.startsWith('notify')).join() === 'notify:3', '…and handed to the notifier as ONE call');
}
{
  const o = io({ targets: () => [] });
  const r = await S.sweepPass(o);
  is(r.hits.length === 0 && o.log.length === 0, 'no live targets makes no network call at all');
}
{
  // one symbol, two targets: the quotes call must not ask twice
  const o = io({ targets: () => [T({ id: 'a' }), T({ id: 'b', direction: 'below', target_price: 300 })] });
  await S.sweepPass(o);
  is(o.log[0] === 'quotes:AAPL', 'two targets on one symbol cost one quote, not two');
}

// ── the ladder ────────────────────────────────────────────────────────────
console.log('\nthe ladder · executed');
function makeLadder(provider) {
  const store = {};
  const ctx = vm.createContext({
    USER: { id: 'u1' },
    window: provider ? { JadeBackgroundWake: provider } : {},
    localStorage: { getItem: k => (k in store ? store[k] : null), setItem: (k, v) => { store[k] = String(v); } },
  });
  vm.runInContext([
    grab(/function ptUid\(\)\{.*/),
    grab(/const PT_RUNGS=.*/),
    grab(/function ptRung\(\)\{.*/),
    grab(/function ptSetRung\(r\)\{.*/),
    grab(/function ptLadderSeen\(\)\{.*/),
    grab(/function ptSetLadderSeen\(\)\{.*/),
    grab(/function ptWakeProvider\(\)\{[\s\S]*?\n\}/),
    grab(/function ptRungState\(r\)\{[\s\S]*?\n\}/),
    grab(/function ptRungEffective\(\)\{.*/),
  ].join('\n') + '\nglobalThis.__ = { ptRung, ptSetRung, ptRungState, ptRungEffective, ptLadderSeen, ptSetLadderSeen, PT_RUNGS };', ctx);
  return ctx.__;
}
const L = makeLadder(null);
is(L.ptRung() === 'A', 'the default rung is A — the one that gives nothing away');
is(L.ptRungState('A').ok === true, 'rung A is always selectable, with no permission and no provider');
is(L.ptRungState('B').ok === false && L.ptRungState('B').why === 'pt.rung.bWhy',
   'rung B is not selectable without a background provider, and says why');
is(L.ptRungState('C').ok === false && L.ptRungState('D').ok === false, 'rungs C and D are not selectable');
// THE assertion. D transmits a financial intention; nothing may quietly land there.
L.ptSetRung('D');
is(L.ptRungEffective() === 'A', 'even a stored rung D falls back to A, because D is not built');
L.ptSetRung('Z');
is(L.ptRung() === 'A', 'an unrecognised stored value clamps to A rather than throwing or watching nothing');
is(L.ptLadderSeen() === false, 'the ladder starts unseen, so the first target asks');
L.ptSetLadderSeen();
is(L.ptLadderSeen() === true, '…and is not asked twice');
{
  const P = makeLadder({ wake: () => {} });
  is(P.ptRungState('B').ok === true, 'rung B becomes selectable the moment a provider exists');
  P.ptSetRung('B');
  is(P.ptRungEffective() === 'B', '…and then it is the rung in force');
  // a provider can vanish: a plugin removed, background refresh switched off in iOS
  const G = makeLadder(null);
  G.ptSetRung('B');
  is(G.ptRungEffective() === 'A', 'a chosen rung whose provider went away reports A, not the stored letter');
}

// ── wiring and copy ───────────────────────────────────────────────────────
console.log('\nwiring');
is(/async function backgroundWake\(io\)\{[\s\S]*?sweepPass\(/.test(js), 'backgroundWake calls sweepPass, not a second copy of the logic');
// counted over CODE only: the comments around it name it several times, and a
// count that includes prose would pass for the wrong reason
const code = js.split('\n').filter(l => !/^\s*\/\//.test(l)).join('\n');
{
  const n = (code.match(/evaluateTargets\(/g) || []).length;
  is(n === 2, n === 2 ? 'evaluateTargets is DEFINED once and CALLED once — there is no second evaluator'
                      : `evaluateTargets appears ${n} times in code, so a second caller has grown its own copy`);
}
is(/async function sweepTargets\(\)\{[\s\S]*?await sweepPass\(\{/.test(js), 'the boot sweep goes through the same pass');
is(/if\(!ptLadderSeen\(\)\)ptLadderOpen\(\);/.test(js), 'the ladder is asked at the first target, not at install');
is(/onclick="ptLadderOpen\(\)"/.test(js), 'and is reachable again from Settings');
// permission is requested inside the enable gesture only
is(/async function ptLadderEnable\(\)\{[\s\S]*?await notifyAPI\.request\(\)/.test(js),
   'permission is requested only inside the explicit enable gesture');
const enableFn = js.match(/async function ptLadderEnable\(\)\{[\s\S]*?\n\}/)?.[0] || '';
is(/else\{ptSetRung\('A'\);PT_LADDER\.note=t\('pt\.ladder\.denied'\);\}/.test(enableFn),
   'refusing permission falls back to rung A and says so, rather than disabling the feature');
is(!/ptSetRung\('D'\)|ptSetRung\("D"\)/.test(js), 'nothing in the app can set rung D');
const pickFn = js.match(/async function ptLadderPick\(r\)\{[\s\S]*?\n\}/)?.[0] || '';
is(/if\(!ptRungState\(r\)\.ok\)return;/.test(pickFn), 'an unavailable rung is refused before it can be stored');
const rowFn = js.match(/function ptLadderRow\(r,cur\)\{[\s\S]*?\n\}/)?.[0] || '';
// a blocked rung must not be a button: its reason is already on screen, so a tap
// could only repeat it
is(/st\.ok\s*\?`<button class="set-row"/.test(rowFn) && /:`<div class="set-row"/.test(rowFn),
   'a blocked rung renders as a plain row, an available one as a button');

console.log('\ncopy');
const Ls = js.split('\n');
const enAt = Ls.findIndex(l => /^\s*en:\{/.test(l)), deAt = Ls.findIndex(l => /^\s*de:\{/.test(l));
const endAt = Ls.findIndex((l, i) => i > deAt && /^\};/.test(l));
const dict = (a, b) => new Set(Ls.slice(a, b).flatMap(l => [...l.matchAll(/'(pt\.[a-zA-Z0-9.]+)':/g)].map(m => m[1])));
const EN = dict(enAt, deAt), DE = dict(deAt, endAt < 0 ? Ls.length : endAt);
const need = ['pt.ladder.title', 'pt.ladder.sub', 'pt.ladder.learns', 'pt.ladder.on', 'pt.ladder.foot',
  'pt.ladder.enable', 'pt.ladder.asking', 'pt.ladder.notNow', 'pt.ladder.done', 'pt.ladder.permOff',
  'pt.ladder.permDenied', 'pt.ladder.denied', 'pt.ladder.drift', 'pt.howB'];
for (const r of ['a', 'b', 'c', 'd']) need.push('pt.rung.' + r, 'pt.rung.' + r + 'Body', 'pt.rung.' + r + 'Learns');
for (const r of ['b', 'c', 'd']) need.push('pt.rung.' + r + 'Why');
const missing = need.filter(k => !EN.has(k) || !DE.has(k));
is(missing.length === 0, missing.length ? `missing in en or de: ${missing.join(', ')}` : `all ${need.length} ladder strings exist in both languages`);
// The rung copy is the consent. If it does not say what the server learns, the
// sheet is decoration.
const en = Ls.slice(enAt, deAt).join('\n');
is(/'pt\.rung\.aLearns':'nothing new/.test(en), 'rung A states plainly that the server learns nothing new');
is(/'pt\.rung\.dLearns':'the symbols[^']*AND the prices/.test(en), 'rung D states that it sends your prices, not just your symbols');
is(/never switched on for you/.test(en), 'rung D says it is never switched on for you');
// Decision 2026-09-05: rung B is built in the Swift app, NOT by mirroring target
// prices out of the encrypted store. The copy has to say the honest version.
is(/'pt\.rung\.bWhy':'Not available yet[^']*without keeping a second copy of them outside the encrypted store/.test(en),
   "rung B's blocker says it is coming natively, without a second copy outside the encrypted store");
is(!/trade has not been made/.test(en), 'no string still presents the rung B decision as unmade');
is(/window\.JadeBackgroundWake\|\|null/.test(js),
   'the wake hook is the single native bridge, not a guess at a Capacitor plugin nobody installed');
is(/'pt\.rung\.cWhy':'Not available yet[^']*Apple developer account/.test(en), "rung C's blocker names the Apple gate");
// APP_NAME is a switch; a hardcoded "Jade" in a string breaks it
const hard = [...Ls.slice(enAt, endAt < 0 ? Ls.length : endAt).join('\n')
  .matchAll(/'(pt\.(?:ladder|rung|howB)[a-zA-Z0-9.]*)':'([^']*)'/g)].filter(m => /\bJade\b/.test(m[2]));
is(hard.length === 0, hard.length ? `hardcodes the app name: ${hard.map(m => m[1]).join(', ')}` : 'no ladder string hardcodes the app name');

console.log(fail ? `\n\x1b[31m${fail} failed\x1b[0m\n` : '\n\x1b[32mall green\x1b[0m\n');
process.exit(fail ? 1 : 0);
