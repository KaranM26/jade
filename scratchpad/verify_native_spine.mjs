#!/usr/bin/env node
// The seam between the two builds. Run from the repo root:
//   node scratchpad/verify_native_spine.mjs
//
// JadeCore is a PORT, and a port's only real failure mode is quiet divergence:
// web/app.html changes, the Swift keeps passing its own tests, and the two apps
// start disagreeing about the number the product is about. The vectors are the
// defence — but only while they are REGENERATED from the current app.html.
//
// So this checks the one thing `swift test` structurally cannot: that the
// committed vectors still match the JS as it stands right now.
import { readdirSync, readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };
const is  = (c, m) => (c ? ok : bad)(m);

const VEC = 'native/ios/JadeApp/Tests/JadeCoreTests/hero_vectors.json';
const before = readFileSync(VEC, 'utf8');

console.log('\nvectors are current');
execFileSync('node', ['scratchpad/gen_hero_vectors.mjs'], { stdio: 'pipe' });
const after = readFileSync(VEC, 'utf8');
is(before === after,
   before === after
     ? 'regenerating from web/app.html reproduces the committed vectors byte for byte'
     : 'web/app.html has MOVED since the vectors were generated — rerun gen_hero_vectors.mjs and re-run `swift test` in native/ios/JadeApp');

const v = JSON.parse(after);
console.log('\ncoverage');
const moods = new Set(v.vectors.map(x => x.expected.mood));
is(moods.size === 3 && ['shape', 'verdict', 'over'].every(m => moods.has(m)),
   `all three hero forms are exercised (${[...moods].sort().join(', ')})`);
const states = new Set(v.vectors.map(x => x.expected.freshness.state));
is(['empty', 'fresh', 'stale'].every(s => states.has(s)),
   `all three freshness states are exercised (${[...states].sort().join(', ')})`);
is(v.vectors.some(x => x.expected.cyclesMissed > 0), 'at least one scenario is an actual lapse');
is(v.vectors.some(x => x.input.profile.cycle_day === 31), 'the 31st-of-the-month rollover is covered');
is(v.vectors.some(x => x.input.profile.charts_include_fixed), 'the fixed-cost blend is covered');
is(v.vectors.some(x => x.input.profile.rent != null), 'the pre-fixed_expenses legacy profile shape is covered');
is(v.vectors.every(x => x.why && x.why.length > 20), 'every scenario says what it is pinning');

console.log('\nthe two bugs this port found stay fixed');
const js = readFileSync('web/app.html', 'utf8');
// A `today` carrying a time of day, rounded against a midnight start, tips at noon.
is(/const t0=new Date\(today\.getFullYear\(\),today\.getMonth\(\),today\.getDate\(\)\);/.test(js) &&
   /Math\.round\(\(t0-start\)\/86400000\)\+1/.test(js),
   'cycleDaysInfo counts whole days from local midnight, so the day badge cannot step at 12:00');
is(!/Math\.round\(\(today-start\)\/86400000\)\+1/.test(js), '…and the timestamp version is gone');
// Offsets are positive into the past; a negative walk never terminates correctly.
is(/for\(let off=0;off<24;off\+\+\)\{\n\s*const b=cycleBoundsOffset\(off\);/.test(js),
   'cyclesMissed walks backwards, so a lapse is counted rather than always reported as 23');
is(!/for\(let off=0;off>-24;off--\)/.test(js), '…and the forward walk is gone');

console.log('\nthe port is wired');
const core = readFileSync('native/ios/JadeApp/Sources/JadeCore/Model.swift', 'utf8');
// 'residence permit' was removed from CATS on 2026-09-05 — it belongs in
// custom_categories. The check that matters is that the Swift list still comes
// from the JS one, which the catKeys test in JadeCoreTests enforces; here we
// only assert the removal did not leave a stale copy behind on either side.
is(!/residence permit/.test(core) && !v.catKeys.includes('residence permit'),
   'no stale copy of the removed personal category survives in either build');
// Every JadeUI file, not one: the qualified use moved out of OverviewScreen
// into JadeRootView's preview on 2026-09-06, and this check went red with it.
const uiDir = 'native/ios/JadeApp/Sources/JadeUI';
const ui = readdirSync(uiDir).filter(f => f.endsWith('.swift')).map(f => readFileSync(`${uiDir}/${f}`, 'utf8')).join('\n');
is(/JadeCore\.Transaction/.test(ui), 'the SwiftUI Transaction collision is qualified, not renamed around');
is(!/import SwiftUI/.test(readFileSync('native/ios/JadeApp/Sources/JadeCore/Verdict.swift', 'utf8')),
   'JadeCore imports no SwiftUI, which is what keeps `swift test` runnable without a simulator');

console.log(fail ? `\n\x1b[31m${fail} failed\x1b[0m\n` : '\n\x1b[32mall green\x1b[0m\n');
process.exit(fail ? 1 : 0);
