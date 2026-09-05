#!/usr/bin/env node
// Flow 04 · the inline category control — run from the repo root:
//   node scratchpad/verify_inline_category.mjs
//
// design/REVIEW_2026-08-18_swiftui_motion.md §7.3. Three things this will not let
// drift: the control stays reachable from both places a mistake gets noticed, one
// tap stays undoable, and no third-party string ever reaches an onclick attribute.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };

const app = readFileSync('web/app.html', 'utf8');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

console.log('\nsyntax');
try { new vm.Script(js); ok('inline script parses'); }
catch (e) { bad(`syntax error: ${e.message}`); }

// ── reachable from both places a miscategorisation is actually seen ─────────
console.log('\nreach');
const opens = [...js.matchAll(/openCatPickerForTx\('\$\{tx\.id\}'\)/g)].length;
opens >= 2
  ? ok(`the picker opens from ${opens} row surfaces (transaction row + category drill-down)`)
  : bad(`only ${opens} row surface opens the picker — §7.3 needs the transaction row AND the drill-down, which is where a wrong category is actually noticed`);

// A synthetic fixed-cost row has no id and no merchant to learn a rule from;
// making its glyph a button would open a picker that cannot do anything.
/tx\.source==='fixed'\|\|!tx\.id\)\s*\n?\s*\?\s*`<div class="txn-ic"/.test(js)
  ? ok('synthetic fixed-cost rows keep a plain glyph (no id, nothing to learn)')
  : bad('the fixed-cost row guard is gone — its glyph would open a picker that cannot act');

// ── the injection gate ─────────────────────────────────────────────────────
console.log('\nescaping');
// Merchant names are third-party and custom category keys are user-authored.
// The picker buttons must carry an INDEX; the moment either string is spelled
// into an attribute this becomes an escaping problem instead of a non-problem.
/onclick="pickMerchantCategory\(\$\{i\}\)"/.test(js)
  ? ok('picker buttons carry an index — no merchant name or category key reaches an attribute')
  : bad('picker buttons no longer carry an index; a user/third-party string is being interpolated into onclick');
/onclick="[^"]*\$\{(?:c\.key|g\.key|key|tx\.merchant|CATPICK)[^"]*"/.test(js)
  ? bad('a merchant name, merchant key or category key is interpolated into an onclick attribute')
  : ok('no merchant/category string is interpolated into an onclick attribute');
// The picker's own title carries the merchant name into HTML, so it must be escaped.
/\$\{esc\(t\('cat\.pick\.title',\{merchant:CATPICK\.label\}\)\)\}/.test(js)
  ? ok('the merchant name in the picker title goes through esc()')
  : bad('the picker title no longer escapes the merchant name');

// ── one tap, one undo ──────────────────────────────────────────────────────
console.log('\nforgiveness');
const pick = js.match(/async function pickMerchantCategory\(i\)\{[\s\S]*?\n\}/);
if (!pick) bad('pickMerchantCategory is gone');
else {
  const body = pick[0];
  const iSnap = body.indexOf('merchantCatSnapshot(');
  const iSet  = body.indexOf('setMerchantCategory(');
  iSnap > -1 && iSet > -1 && iSnap < iSet
    ? ok('the snapshot is taken BEFORE the write (after it, there is nothing left to restore)')
    : bad('pickMerchantCategory does not snapshot before writing — undo would restore the new value');
  /fn:\(\)=>undoMerchantCategory\(snap\)/.test(body)
    ? ok('the confirmation toast carries the undo')
    : bad('no undo is offered — one tap re-categorises every transaction from that merchant and writes a permanent rule');
  /const c=CATPICK\.cats\[i\];/.test(body)
    ? ok('the index resolves against the list the grid was BUILT from, not a re-derived one')
    : bad('pickMerchantCategory re-derives the category list — the index may point at a different category than the button showed');
  /setMerchantCategory\(key,c\.key,\{silent:true\}\)/.test(body)
    ? ok('the built-in toast is suppressed, so the user gets one message and not two')
    : bad('setMerchantCategory is not silenced — two toasts stack, and only one has the undo');
}
const undo = js.match(/async function undoMerchantCategory\(snap\)\{[\s\S]*?\n\}/);
if (!undo) bad('undoMerchantCategory is gone');
else {
  const b = undo[0];
  /tx\.category=r\.cat/.test(b)
    ? ok('undo restores the per-transaction categories')
    : bad('undo no longer restores transaction categories');
  /if\(snap\.prevRule===null\)delete rules\[snap\.key\];else rules\[snap\.key\]=snap\.prevRule;/.test(b)
    ? ok('undo restores the merchant RULE too — otherwise the next import re-applies the mistake')
    : bad('undo does not restore the merchant rule; the correction would come back on the next import');
  // The translator is `t`. Shadowing it inside a loop over transactions has bitten
  // this file before (HANDOFF: runPortfolioPulse) and fails only at runtime.
  /\bconst t=|\bfor\(const t of|\blet t=/.test(b)
    ? bad('undoMerchantCategory shadows `t` — that is the translator, and every t(...) inside would break')
    : ok('the translator `t` is not shadowed');
}

// ── one write path ─────────────────────────────────────────────────────────
console.log('\nreuse');
// The picker must not grow its own copy of "update the rows, write the rule, vote".
// Counting rule-writers globally was the wrong gate — three pre-date this work
// (setMerchantCategory, aiReconcile, recategorizeMerchant) and asserting "<= 2"
// only ever measured that. The real invariant is narrower: the picker's own
// functions delegate rather than persist.
const pickerFns = ['openCatPickerForTx', 'pickMerchantCategory', 'toggleMerchantExcludedFromPicker']
  .map(n => (js.match(new RegExp(`(?:async )?function ${n}\\([^)]*\\)\\{[\\s\\S]*?\\n\\}`)) || [''])[0]);
const persists = pickerFns.filter(b => /P\.merchant_rules=|sb\.from\(/.test(b));
persists.length === 0
  ? ok('the picker persists nothing itself — it delegates to setMerchantCategory / toggleMerchantExcluded')
  : bad(`the picker has grown its own write path (${persists.length} of its functions touch storage directly)`);
/if\(!\(opts&&opts\.noModal\)\)openCategorizeModal\(\);/.test(js)
  ? ok('excluding a merchant from the picker does not re-open the review modal')
  : bad('toggleMerchantExcluded still forces the review modal open — the extra view §7.3 exists to remove');

// ── i18n parity ────────────────────────────────────────────────────────────
console.log('\nstrings');
const dictStart = js.indexOf('const STRINGS={');
const enBlock = js.slice(js.indexOf('en:{', dictStart), js.indexOf('de:{', dictStart));
const deBlock = js.slice(js.indexOf('de:{', dictStart));
// Finding the USED keys took three tries, and both failures were silent:
//   1. `t('key')` only — missed `t(cond?'a':'b')` entirely (2 keys unchecked);
//   2. "any literal not followed by a colon" — a ternary's FIRST branch IS
//      followed by a colon, so it still missed one (1 key unchecked).
// Position is the only honest discriminator: a key is *used* if it appears
// anywhere outside the two dictionary blocks.
const dictFrom = js.indexOf('en:{', dictStart), dictTo = js.indexOf('};', js.indexOf('de:{', dictStart));
const used = [...new Set(
  [...js.matchAll(/'(cat\.[\w.]+)'/g)]
    .filter(m => m.index < dictFrom || m.index > dictTo)
    .map(m => m[1])
)].sort();
const has = (block, k) => new RegExp(`'${k.replace(/\./g, '\\.')}'\\s*:`).test(block);
const missingEn = used.filter(k => !has(enBlock, k));
const missingDe = used.filter(k => !has(deBlock, k));
!used.length ? bad('no cat.* strings are used — the control is hardcoding its copy')
  : missingEn.length ? bad(`missing English strings: ${missingEn.join(', ')}`)
  : missingDe.length ? bad(`missing German strings: ${missingDe.join(', ')} (a key present only in en silently falls back and ships English to German users)`)
  : ok(`all ${used.length} cat.* strings exist in both en and de: ${used.join(', ')}`);
// CLAUDE.md: never hardcode the product name in a string.
/'cat\.[\w.]+':'[^']*Jade/.test(js)
  ? bad('a cat.* string hardcodes "Jade" — use the {app} token')
  : ok('no cat.* string hardcodes the product name');

// ── the round trip, actually executed ──────────────────────────────────────
// Everything above is a static read. This pulls the REAL functions out of
// app.html and runs set → undo against a fake ledger, because "undo restores the
// rule" is a claim about behaviour and the only honest way to check it is to do
// it. Stubs stand in for storage and rendering; the logic under test is ours.
console.log('\nset → undo, executed');
const grab = (sig) => {
  const i = js.indexOf(sig);
  if (i < 0) return null;
  let j = js.indexOf('{', i), d = 0;
  do { if (js[j] === '{') d++; else if (js[j] === '}') d--; j++; } while (d && j < js.length);
  return js.slice(i, j);
};
const src = ['function mKey(', 'async function setMerchantCategory(', 'function merchantCatSnapshot(',
             'async function undoMerchantCategory('].map(grab);
if (src.some(x => !x)) bad('could not extract the four functions under test');
else {
  const sandbox = {
    TX: [ { id: 't1', merchant: 'SPAR 4471 WIEN', category: 'groceries' },
          { id: 't2', merchant: 'Spar  4471  Wien', category: 'groceries' },
          { id: 't3', merchant: 'OMV', category: 'transport' } ],
    P: { merchant_rules: { omv: 'transport' } },
    USER: { id: 'u1' },
    cleanMerchant: (n) => String(n || '').toLowerCase().replace(/[^a-z]+/g, ' ').trim().split(' ')[0] || '',
    merchantRules: () => sandbox.P.merchant_rules || {},
    sb: { from: () => ({ update: () => ({ eq: async () => ({}) }) }) },
    contributeMerchants: () => {}, refreshData: () => {}, renderCycle: () => {},
    merchantGroups: () => [], getAllCats: () => [{ key: 'shopping', label: 'Shopping' }],
    catLabel: (c) => c.label, toast: () => {}, t: (k) => k,
  };
  vm.createContext(sandbox);
  try {
    vm.runInContext(src.join('\n'), sandbox);
    const before = JSON.parse(JSON.stringify({ tx: sandbox.TX, rules: sandbox.P.merchant_rules }));
    const run = `(async()=>{
      const key=mKey('SPAR 4471 WIEN');
      const snap=merchantCatSnapshot(key,'SPAR 4471 WIEN');
      await setMerchantCategory(key,'shopping',{silent:true});
      globalThis.__mid=JSON.parse(JSON.stringify({tx:TX,rules:P.merchant_rules}));
      await undoMerchantCategory(snap);
      return JSON.parse(JSON.stringify({tx:TX,rules:P.merchant_rules}));
    })()`;
    const after = await vm.runInContext(run, sandbox);
    const mid = sandbox.__mid;

    // the change must actually have happened, or "undo works" is vacuous
    const changed = mid.tx.filter(x => x.category === 'shopping').map(x => x.id);
    changed.length === 2 && mid.rules.spar === 'shopping'
      ? ok(`the change lands first: ${changed.join(' + ')} recategorised and a rule written (both spellings of the same merchant)`)
      : bad(`the change did not land as expected (rows: ${changed.join(',') || 'none'}, rule: ${mid.rules.spar})`);

    JSON.stringify(after.tx) === JSON.stringify(before.tx)
      ? ok('undo restores every transaction category exactly')
      : bad(`undo left the ledger changed: ${JSON.stringify(after.tx)}`);
    JSON.stringify(after.rules) === JSON.stringify(before.rules)
      ? ok('undo restores the rule map exactly — including deleting a rule that did not exist before')
      : bad(`undo left the rules changed: was ${JSON.stringify(before.rules)}, now ${JSON.stringify(after.rules)}`);
    // The pre-existing rule for an untouched merchant must survive both ways.
    after.rules.omv === 'transport'
      ? ok('an unrelated merchant rule is untouched by both the change and the undo')
      : bad('undo clobbered an unrelated merchant rule');
  } catch (e) { bad(`the round trip threw: ${e.message}`); }
}

console.log(fail ? `\n\x1b[31m${fail} check(s) failed\x1b[0m\n` : '\n\x1b[32mall checks passed\x1b[0m\n');
process.exit(fail ? 1 : 0);
