#!/usr/bin/env node
// Money-figure motion audit — run from the repo root:
//   node scratchpad/verify_money_motion.mjs
//
// The rule (design/REVIEW_2026-08-18_swiftui_motion.md §0): a figure the user is
// about to act on must never display a value they do not have — not for 200ms of
// spring overshoot, and not for 900ms of counting up from zero. Overshoot belongs
// to the tree and the coin.
//
// This checks the rule three ways: the CSS curves, the JS easing (simulated, not
// pattern-matched), and the wiring that makes the roll happen at all.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };

const app = readFileSync('web/app.html', 'utf8');
const css = [...app.matchAll(/<style[^>]*>([\s\S]*?)<\/style>/g)].map(m => m[1]).join('\n');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

// ── 1. app.html still parses ────────────────────────────────────────────────
console.log('\nsyntax');
try { new vm.Script(js); ok(`inline script parses (${(js.length / 1024).toFixed(0)}KB)`); }
catch (e) { bad(`inline script is a syntax error: ${e.message}`); }

// ── 2. no overshooting CSS curve outside the delight allowlist ──────────────
console.log('\nCSS easing');
// A cubic-bezier overshoots iff a control point's Y leaves [0,1]: the output
// then passes above the target (or below the origin) before settling.
const overshoots = (pts) => pts[1] > 1 || pts[1] < 0 || pts[3] > 1 || pts[3] < 0;
// Deliberate overshoot, and allowed: both are the loading tree, which is exactly
// the "about delight" bucket the rule carves out.
const DELIGHT = ['treesprout', 'jlOpen'];
const bad_curves = [];
for (const m of css.matchAll(/cubic-bezier\(([^)]*)\)/g)) {
  const pts = m.group ? null : m[1].split(',').map(Number);
  if (!overshoots(pts)) continue;
  // find the rule this literal sits in, and name it
  const before = css.slice(0, m.index);
  const owner = [...before.matchAll(/(?:@keyframes\s+([\w-]+)|animation\s*:\s*([\w-]+))/g)].pop();
  const name = (owner && (owner[1] || owner[2])) || '(unknown)';
  bad_curves.push({ curve: m[0], name });
}
const strays = bad_curves.filter(c => !DELIGHT.includes(c.name));
bad_curves.length === 0
  ? ok('no overshooting cubic-bezier anywhere')
  : strays.length === 0
    ? ok(`${bad_curves.length} overshooting curve(s), all on the loading tree: ${bad_curves.map(c => c.name).join(', ')}`)
    : bad(`overshooting curve outside the delight allowlist: ${strays.map(c => `${c.name} ${c.curve}`).join(', ')}`);

// The three named curves carry most of the app's motion; if one of them ever
// gains bounce, every money figure inherits it at once.
for (const v of ['--spring', '--snap', '--set-ease']) {
  const def = css.match(new RegExp(v + '\\s*:\\s*cubic-bezier\\(([^)]*)\\)'));
  if (!def) { bad(`${v} is not defined as a cubic-bezier — cannot check it for bounce`); continue; }
  const pts = def[1].split(',').map(Number);
  overshoots(pts)
    ? bad(`${v} = cubic-bezier(${def[1]}) OVERSHOOTS — it is used on money-bearing views`)
    : ok(`${v} is monotone (cubic-bezier(${def[1]}))`);
}

// ── 3. the JS easing, simulated rather than pattern-matched ─────────────────
console.log('\nthe roll itself');
// Take the whole line, not up to the first `;` — an easing with a statement body
// (`p=>{const c=…;return …;}`) contains semicolons, and a lazy match then feeds
// vm a syntax error. That CRASHED this script rather than failing it, which made
// the most important check here silently vacuous. Found by negative-testing it.
const easeSrc = js.match(/const MONEY_EASE\s*=\s*(.+)$/m);
let MONEY_EASE = null;
if (!easeSrc) bad('MONEY_EASE is gone — the money roll no longer has a named, checkable curve');
else {
  try { MONEY_EASE = vm.runInNewContext('(' + easeSrc[1].trim().replace(/;$/, '') + ')'); }
  catch (e) { bad(`MONEY_EASE does not evaluate as a function: ${e.message}`); }
}
if (typeof MONEY_EASE === 'function') {
  // Replay the tick loop the way the browser would, in both directions and
  // across a sign change, and assert no frame lands outside the endpoints.
  const cases = [[253, 248], [248, 253], [50, -40], [-40, 50], [0, 1200]];
  let worst = null;
  for (const [from, to] of cases) {
    const lo = Math.min(from, to), hi = Math.max(from, to);
    let prev = null;
    for (let i = 0; i <= 120; i++) {
      const v = Math.round(from + (to - from) * MONEY_EASE(i / 120));
      if (v < lo - 0.5 || v > hi + 0.5) worst = `${from}→${to} rendered ${v}`;
      if (prev !== null && ((to > from && v < prev) || (to < from && v > prev))) worst = `${from}→${to} moved backwards at ${v}`;
      prev = v;
    }
  }
  worst
    ? bad(`the money roll shows a figure outside [from, to]: ${worst}`)
    : ok('every frame of the roll lands between the old figure and the new one, in both directions');
}

// The old behaviour, named so it cannot come back by accident.
/Math\.round\(abs\*ease\(p\)\)/.test(js)
  ? bad('countUp still counts up from ZERO — that is ~900ms of figures the user does not have, starting at 0')
  : ok('countUp no longer counts from zero');

/const had=key&&Object\.prototype\.hasOwnProperty\.call\(HERO_LAST,key\)/.test(js)
  ? ok('the roll starts from the previously displayed figure')
  : bad('countUp no longer reads HERO_LAST — it cannot know what it is rolling from');

/if\(!had\|\|from===to\|\|REDUCED\(\)\)return;/.test(js)
  ? ok('no roll on first paint, on an unchanged figure, or under Reduce Motion')
  : bad('the first-paint / no-change / reduced-motion bail is gone');

// Recording the value must survive the reduced-motion bail, or turning the
// setting off mid-session rolls from a figure the user never saw.
const iRec = js.indexOf('if(key)HERO_LAST[key]=to;');
const iBail = js.indexOf('if(!had||from===to||REDUCED())return;');
iRec > -1 && iBail > -1 && iRec < iBail
  ? ok('the figure is recorded before the reduced-motion bail')
  : bad('HERO_LAST is recorded after (or instead of) the bail — a later roll starts from a stale figure');

// ── 4. the wiring, because losing it fails SILENTLY ─────────────────────────
console.log('\nwiring');
// A hero rendered without a key still shows the right number — it just never
// rolls again. Nothing breaks, nothing errors, the feature is simply gone.
// Balance the parens by hand — `heroAmt(bankTot.toFixed(0),'bank')` contains a
// nested call, so a lazy [^)]* stops at the wrong bracket and reports a false
// missing key. A gate that cries wolf gets ignored, which is worse than no gate.
const heroCalls = [];
for (const m of js.matchAll(/heroAmt\(/g)) {
  let i = m.index + m[0].length, depth = 1;
  while (i < js.length && depth) { if (js[i] === '(') depth++; else if (js[i] === ')') depth--; i++; }
  const args = js.slice(m.index + m[0].length, i - 1);
  if (!args.startsWith('v,key')) heroCalls.push(args);   // skip the definition
}
const keyed = heroCalls.filter(a => /,\s*'[\w-]+'/.test(a));
heroCalls.length && keyed.length === heroCalls.length
  ? ok(`all ${heroCalls.length} heroAmt() call sites pass a key: ${keyed.map(a => a.match(/'([\w-]+)'/)[1]).join(', ')}`)
  : bad(`heroAmt() called without a key (${keyed.length}/${heroCalls.length}) — that hero silently stops rolling`);

// Both safety belts. The whole design assumes the true figure is already in the
// markup and is only ever overwritten from inside a frame callback.
/const timer=setTimeout\(\(\)=>\{el\.textContent=String\(to\);\},dur\+400\);/.test(js)
  ? ok('the force-settle timeout survives (a dead rAF loop cannot strand a wrong figure)')
  : bad('the force-settle timeout is gone — a stalled animation can leave a wrong number on screen');

console.log(fail ? `\n\x1b[31m${fail} check(s) failed\x1b[0m\n` : '\n\x1b[32mall checks passed\x1b[0m\n');
process.exit(fail ? 1 : 0);
