#!/usr/bin/env node
// Verifies the widget bridge, Phase 1.1/1.2 — run from the repo root:
//   node scratchpad/verify_widget_bridge.mjs
//
// Three things it will not let drift:
//   1. web/app.html syntax still parses (the file is 830KB of inline script; a stray
//      brace in an edit is otherwise found only at runtime, on device).
//   2. The field set JS sends === the field set Swift requires === the fields JadeSummary
//      stores. Adding a field on one side only is the obvious way to break this quietly.
//   3. Nothing personal is in that field set. This is the privacy boundary the whole
//      local-first claim rests on, so it is asserted rather than trusted.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };

const app   = readFileSync('web/app.html', 'utf8');
const plug  = readFileSync('ios/App/App/WidgetBridgePlugin.swift', 'utf8');
const store = readFileSync('ios/App/App/SharedSummaryStore.swift', 'utf8');

// ── 1. app.html still parses ────────────────────────────────────────────────
console.log('\napp.html syntax');
const blocks = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]);
if (!blocks.length) bad('found no inline script blocks — the extraction regex is wrong');
blocks.forEach((src, i) => {
  try { new vm.Script(src); ok(`inline block ${i + 1} parses (${(src.length / 1024).toFixed(0)}KB)`); }
  catch (e) { bad(`inline block ${i + 1} is a syntax error: ${e.message}`); }
});

// ── 2. the three field sets agree ───────────────────────────────────────────
console.log('\nfield sets agree across the bridge');

// JS: the object literal passed to pl.write({...})
const jsCall = app.match(/pl\.write\(\{([^}]*)\}\)/);
const jsKeys = jsCall ? [...jsCall[1].matchAll(/(\w+)\s*:/g)].map(m => m[1]).sort() : null;
if (!jsKeys) bad('could not find the pl.write({...}) call in web/app.html');

// Swift: the names in the plugin's guard-let chain (call.getX("name"))
const swiftRequired = [...plug.matchAll(/call\.get(?:String|Double|Int)\("(\w+)"\)/g)]
  .map(m => m[1]).sort();

// Swift: the stored properties of JadeSummary
const structBody = store.match(/struct JadeSummary[^{]*\{([\s\S]*?)\n\}/);
const structFields = structBody
  ? [...structBody[1].matchAll(/^\s*var (\w+):/gm)].map(m => m[1]).sort()
  : null;
if (!structFields) bad('could not parse JadeSummary in SharedSummaryStore.swift');

// updatedAt is stamped natively on write — it is correctly absent from the JS payload.
const NATIVE_ONLY = ['updatedAt'];
const expectStored = jsKeys ? [...jsKeys, ...NATIVE_ONLY].sort() : [];

const eq = (a, b) => a.length === b.length && a.every((v, i) => v === b[i]);

if (jsKeys && swiftRequired.length) {
  eq(jsKeys, swiftRequired)
    ? ok(`JS sends exactly what Swift requires (${jsKeys.length}): ${jsKeys.join(', ')}`)
    : bad(`JS sends [${jsKeys}] but Swift requires [${swiftRequired}]`);
}
if (jsKeys && structFields) {
  eq(expectStored, structFields)
    ? ok(`JadeSummary stores those ${jsKeys.length} + ${NATIVE_ONLY.join(', ')}`)
    : bad(`JadeSummary has [${structFields}], expected [${expectStored}]`);
}

// ── 3. the blob stays impersonal ────────────────────────────────────────────
console.log('\nprivacy boundary');
// Substrings that would signal per-transaction or identifying data leaking into a store
// that other processes can read. 'currency' is a symbol like '€', not personal.
const FORBIDDEN = ['merchant', 'transact', 'label', 'categor', 'account', 'email', 'iban', 'userid', 'user_id', 'note', 'desc'];
const all = [...new Set([...(jsKeys || []), ...(structFields || [])])];
const dirty = all.filter(k => FORBIDDEN.some(f => k.toLowerCase().includes(f)));
dirty.length
  ? bad(`field(s) look personal and must not be shared: ${dirty.join(', ')}`)
  : ok(`all ${all.length} shared fields are aggregates or dates`);

// The store must still be logout-clearable, or the summary outlives the session.
/await pl\.clear\(\)/.test(app)
  ? ok('doLogout() clears the native summary')
  : bad('doLogout() no longer clears the native summary — it would outlive the session');

// ── 4. the App Group switch is still off (see SharedSummaryStore.swift) ─────
console.log('\nApp Group state');
const groupLine = store.match(/static let appGroupID: String\? = (.+)/);
if (!groupLine) bad('could not find appGroupID in SharedSummaryStore.swift');
else if (groupLine[1].trim() === 'nil')
  ok('appGroupID is nil — summary is app-local; no widget can read it yet (needs paid enrollment)');
else
  ok(`appGroupID is ${groupLine[1].trim()} — remember both targets need the matching entitlement`);

// ── 5. App Intents (Phase 1.4) ──────────────────────────────────────────────
console.log('\nApp Intents');
const intents = readFileSync('ios/App/App/JadeAppIntents.swift', 'utf8');

// Every AppShortcut phrase MUST contain \(.applicationName). App Intents rejects
// phrases without it, and the failure is at runtime — Siri simply never matches.
const phrases = [...intents.matchAll(/"((?:[^"\\]|\\.)*\\\(\.applicationName\)(?:[^"\\]|\\.)*)"/g)].map(m => m[1]);
const allQuoted = [...intents.matchAll(/phrases: \[([\s\S]*?)\]/g)]
  .flatMap(b => [...b[1].matchAll(/"((?:[^"\\]|\\.)*)"/g)].map(m => m[1]));
const missingName = allQuoted.filter(p => !p.includes('\\(.applicationName)'));
missingName.length
  ? bad(`phrase(s) missing \\(.applicationName), Siri will never match them: ${missingName.join(' | ')}`)
  : ok(`all ${allQuoted.length} Siri phrases carry \\(.applicationName)`);

// Intents must stay in the app target to run in-process; an extension would need the
// App Group and would break on the free team.
/openAppWhenRun: Bool = false/.test(intents)
  ? ok('read intents answer without opening the app')
  : bad('no read intent is marked openAppWhenRun = false');

// The pending expense must never move into a shared container.
const pendingBlock = store.match(/enum PendingExpenseStore \{([\s\S]*?)\n\}/);
if (!pendingBlock) bad('could not find PendingExpenseStore');
else if (/appGroupID|suiteName/.test(pendingBlock[1]))
  bad('PendingExpenseStore reaches for a shared container — it must stay app-local');
else ok('PendingExpenseStore is app-local (never in the App Group)');

// Read-and-delete, or a spoken expense could reopen the sheet forever.
/removeObject\(forKey: key\)/.test(pendingBlock?.[1] ?? '')
  ? ok('take() deletes as it reads — one sheet per spoken expense')
  : bad('take() does not delete; the prefilled sheet would reappear');

// JS and Swift agree the drain method exists.
const jsDrain = /takePendingExpense\(\)/.test(app);
const swiftDrain = /CAPPluginMethod\(name: "takePendingExpense"/.test(plug)
                && /func takePendingExpense/.test(plug);
jsDrain && swiftDrain
  ? ok('takePendingExpense is declared, implemented and called')
  : bad(`takePendingExpense mismatch — js:${jsDrain} swift:${swiftDrain}`);

// ── 6. on-device AI (Phase 1.5) ─────────────────────────────────────────────
console.log('\non-device AI');
const lm   = readFileSync('ios/App/App/JadeLanguageModel.swift', 'utf8');
const edge = readFileSync('supabase/functions/suggest-treat/index.ts', 'utf8');

// The treat categories now exist in THREE places. Any two disagreeing means a treat
// suggested on-device can carry a category the app or the server rejects.
const jsCats    = (app.match(/const TREAT_CATS=\[([^\]]*)\]/)?.[1] ?? '')
                    .split(',').map(s => s.trim().replace(/^'|'$/g, '')).filter(Boolean);
const edgeCats  = (edge.match(/const CATS = \[([^\]]*)\]/)?.[1] ?? '')
                    .split(',').map(s => s.trim().replace(/^"|"$/g, '')).filter(Boolean);
const swiftCats = [...(lm.match(/enum TreatCategory[^{]*\{([\s\S]*?)\n\}/)?.[1] ?? '')
                    .matchAll(/^\s*case (\w+)/gm)].map(m => m[1]);

const sameSet = (a, b) => a.length === b.length && [...a].sort().every((v, i) => v === [...b].sort()[i]);
if (!jsCats.length || !edgeCats.length || !swiftCats.length) {
  bad(`could not parse a category list (js:${jsCats.length} edge:${edgeCats.length} swift:${swiftCats.length})`);
} else if (sameSet(jsCats, edgeCats) && sameSet(jsCats, swiftCats)) {
  ok(`treat categories identical in JS, edge fn and Swift (${jsCats.length}): ${jsCats.join(', ')}`);
} else {
  bad(`treat categories differ — js[${jsCats}] edge[${edgeCats}] swift[${swiftCats}]`);
}

// The Swift keys must match what the JS sanitiser reads off the object.
const swiftKeys = [...(readFileSync('ios/App/App/OnDeviceAIPlugin.swift', 'utf8')
  .match(/call\.resolve\(\["treat": \[([\s\S]*?)\]\]\)/)?.[1] ?? '')
  .matchAll(/"(\w+)":/g)].map(m => m[1]).sort();
const expected = ['treat', 'emoji', 'est_price', 'reason', 'category'].sort();
sameSet(swiftKeys, expected)
  ? ok(`on-device treat returns the edge function's shape: ${expected.join(', ')}`)
  : bad(`on-device treat returns [${swiftKeys}], edge shape is [${expected}]`);

// The edge function must remain reachable as the fallback — this is the Android and web
// path, and the path for every device without Apple Intelligence.
/sb\.functions\.invoke\('suggest-treat'/.test(app)
  ? ok('edge fallback still wired (web, Android, ineligible devices)')
  : bad('the suggest-treat edge fallback is gone — non-Apple-Intelligence devices get nothing');

// Demo mode must not reach native inference; it has canned answers.
/if\(!pl\|\|DEMO\)return false;/.test(app)
  ? ok('demo mode bypasses on-device AI (keeps the canned shim authoritative)')
  : bad('demo mode may now hit native inference — the demo shim expects canned answers');

// ── 7. on-device categorize (Phase B) ───────────────────────────────────────
console.log('\non-device categorize');
const plugin  = readFileSync('ios/App/App/OnDeviceAIPlugin.swift', 'utf8');
const catEdge = readFileSync('supabase/functions/categorize/index.ts', 'utf8');

// The movement types exist in three places now: the edge function's sanitiser, the Swift
// enum, and the JS that decides what counts as excluded. A type Swift can emit that the
// edge function would have rejected is a silently mis-excluded transaction.
const edgeTypes  = (catEdge.match(/okTypes = new Set\(\[([^\]]*)\]\)/)?.[1] ?? '')
                     .split(',').map(s => s.trim().replace(/^"|"$/g, '')).filter(Boolean);
const swiftTypes = (lm.match(/enum JadeTxType: String[^{]*\{([\s\S]*?)\n\}/)?.[1] ?? '')
                     .match(/case ([\w, ]+)/)?.[1].split(',').map(s => s.trim()).filter(Boolean) ?? [];
if (!edgeTypes.length || !swiftTypes.length) {
  bad(`could not parse a type list (edge:${edgeTypes.length} swift:${swiftTypes.length})`);
} else if (sameSet(edgeTypes, swiftTypes)) {
  ok(`movement types identical in the edge fn and Swift (${edgeTypes.length}): ${edgeTypes.join(', ')}`);
} else {
  bad(`movement types differ — edge[${edgeTypes}] swift[${swiftTypes}]`);
}

// Every type JS treats as "excluded from totals" must be one Swift can actually return,
// or the on-device path silently stops excluding transfers and card payments.
const jsExcluded = [...(app.match(/const isExcluded=\(([^)]*)\)/)?.[1] ?? '')
  .matchAll(/r\.type==='(\w+)'/g)].map(m => m[1]);
jsExcluded.length && jsExcluded.every(t => swiftTypes.includes(t))
  ? ok(`JS excludes ${jsExcluded.join('/')} — all reachable from the on-device path`)
  : bad(`JS excludes [${jsExcluded}] but Swift can only return [${swiftTypes}]`);

// The bridge method has to be declared AND implemented AND called. Declaring without
// implementing fails at runtime only, and only on device.
const declared    = /CAPPluginMethod\(name: "categorize"/.test(plugin);
const implemented = /@objc func categorize\(/.test(plugin);
const called      = /pl\.categorize\(\{/.test(app);
declared && implemented && called
  ? ok('categorize is declared, implemented and called')
  : bad(`categorize is not wired end to end (declared:${declared} implemented:${implemented} called:${called})`);

// The whole point of Phase B: the device is asked BEFORE the network. If the invoke came
// first, merchant names would still leave the phone and the local pass would be dead code.
const iDevice = app.indexOf('categorizeOnDevice(merchants');
const iEdge   = app.indexOf("sb.functions.invoke('categorize'");
iDevice > -1 && iEdge > -1 && iDevice < iEdge
  ? ok('the device is asked before the edge function (merchant names stay local when it answers)')
  : bad('the categorize edge call is not gated behind the on-device pass');

// Only the leftovers may go to the network. The old code renumbered each chunk's `i`;
// doing that to a sparse leftover set would misalign every result it returns.
/const chunk=remaining\.slice\(start,start\+120\);/.test(app)
  ? ok('only unresolved merchants are sent, with their original index')
  : bad('the edge chunk is not built from `remaining` (or renumbers `i`) — results will misalign');

// The category vocabulary is the USER's, custom categories included, so it cannot be a
// compile-time @Generable enum. If this becomes one, custom categories stop being
// suggestable on-device while still working through the edge function.
/DynamicGenerationSchema\(name: "CategoryKey", anyOf: categoryKeys\)/.test(lm)
  ? ok('category keys come from the caller at runtime (custom categories survive)')
  : bad('the on-device category vocabulary is no longer built from the caller’s keys');

// Rejecting an unknown answer, not repairing it. A repaired category becomes a saved
// merchant rule, which is worse than no answer at all.
/keys\.contains\(cat\)[\s\S]{0,120}else \{ return nil \}/.test(lm)
  ? ok('an out-of-vocabulary answer is rejected, not repaired')
  : bad('decodeClassification no longer rejects unknown categories/types');

console.log(fail ? `\n\x1b[31m${fail} check(s) failed\x1b[0m\n` : '\n\x1b[32mall checks passed\x1b[0m\n');
process.exit(fail ? 1 : 0);
