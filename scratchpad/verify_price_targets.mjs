#!/usr/bin/env node
// Price targets · "know when it hits my number", Pass 1 — run from the repo root:
//   node scratchpad/verify_price_targets.mjs
//
// Spec: product/journeys/know-when-it-hits-my-number/04-build-plan.html
// Guards the four things the build plan names as risks, plus the privacy claim.
// evaluateTargets() is executed for real (pulled out of app.html into a vm), not
// pattern-matched: it is the one unit the plan calls worth testing.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };
const is  = (c, m) => (c ? ok : bad)(m);

const app = readFileSync(process.argv[2] || 'web/app.html', 'utf8'); // a path argument is for negative-testing this gate
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

console.log('\nsyntax');
try { new vm.Script(js); ok('inline script parses'); }
catch (e) { bad(`syntax error: ${e.message}`); }

// ── the evaluator, executed ────────────────────────────────────────────────
console.log('\nevaluateTargets · executed');
const src = js.match(/function evaluateTargets\(targets,quotes,nowMs\)\{[\s\S]*?\n\}/);
if (!src) { bad('evaluateTargets() not found — the rest of this section cannot run'); }
else {
  const ctx = vm.createContext({});
  vm.runInContext(src[0] + '\nglobalThis.__ev = evaluateTargets;', ctx);
  const ev = ctx.__ev;
  const NOW = Date.parse('2026-09-05T10:00:00Z');
  const later = (d) => new Date(NOW + d * 86400000).toISOString();
  const T = (o) => Object.assign({ id: 't', symbol: 'AAPL', target_price: 200, direction: 'above',
                                   expires_at: later(30), fired_at: null }, o);
  const q = (p) => ({ AAPL: { price: p } });

  is(ev([T({})], q(214), NOW).length === 1, 'above-target crosses when the price is at or over it');
  is(ev([T({})], q(199), NOW).length === 0, 'above-target does NOT cross below it');
  is(ev([T({})], q(200), NOW).length === 1, 'the target price itself counts as a crossing (>=, not >)');
  is(ev([T({ direction: 'below', target_price: 118 })], q(110), NOW).length === 1, 'below-target crosses when the price is at or under it');
  is(ev([T({ direction: 'below', target_price: 118 })], q(131), NOW).length === 0, 'below-target does NOT cross above it');

  // A fired target that fires again is a repeating notification — the loudest
  // possible way to lose the channel.
  is(ev([T({ fired_at: later(-1) })], q(300), NOW).length === 0, 'an already-fired target never fires twice');
  // expires_at is stored from day one, so it must be honoured from day one.
  is(ev([T({ expires_at: later(-1) })], q(300), NOW).length === 0, 'an expired target does not fire');
  is(ev([T({ expires_at: null })], q(300), NOW).length === 1, 'a null horizon means never expires, not never fires');

  // No price is not a crossing. Guessing here would fire an alert off a stale figure.
  is(ev([T({})], {}, NOW).length === 0, 'a symbol with no quote produces no crossing');
  is(ev([T({})], { AAPL: { price: null } }, NOW).length === 0, 'a null price produces no crossing');
  // MUST be tested against a BELOW target: a 0 from the provider satisfies every
  // "falls to" target at once, so an above-target test here proves nothing.
  is(ev([T({ direction: 'below', target_price: 118 })], { AAPL: { price: 0 } }, NOW).length === 0,
     'a zero price fires no below-target (a provider miss is not a crash to zero)');
  is(ev([T({ direction: 'below', target_price: 118 })], { AAPL: { price: -3 } }, NOW).length === 0,
     'a negative price fires no below-target either');
  is(ev([T({ target_price: NaN })], q(300), NOW).length === 0, 'a non-numeric target is skipped, not treated as 0');
  is(ev([T({ symbol: 'aapl' })], q(214), NOW).length === 1, 'symbol matching is case-insensitive');

  const c = ev([T({})], q(214), NOW)[0];
  is(c && c.price === 214 && c.target === 200 && c.at === NOW,
     'a crossing carries the crossing price, the target and the time — the three numbers the card needs');

  // Purity: the whole reason the evaluator takes arguments is that a background
  // wake and a server port will call it with their own clock and their own quotes.
  is(!/\b(PTARG|WATCH_QUOTES|MARKET_SERIES|Date\.now|HOLD|WATCH)\b/.test(src[0]),
     'the evaluator reads no globals and no clock of its own (one evaluator, three callers)');
}

// ── privacy: the number never leaves the device ────────────────────────────
console.log('\nprivacy');
const sweep = js.match(/async function sweepTargets\(\)\{[\s\S]*?\n\}/);
is(!!sweep, 'sweepTargets() exists');
if (sweep) {
  is(/fetchQuotes\(syms\)/.test(sweep[0]),
     'the sweep calls fetchQuotes(symbols) — the existing symbol-only path');
  is(!/target_price[\s\S]*?invoke|invoke[\s\S]{0,400}target_price/.test(sweep[0]),
     'no target price is passed to an edge function');
}
is(!/'quotes'[\s\S]{0,200}targets/.test(js), 'the quotes call body gains no targets field');

// ── the channel: alerts must be mutable without muting the cycle nudges ────
console.log('\nnotification channel');
is(/const ALERT_ID_BASE=900000/.test(js), 'alerts own an id range of their own');
is(!/NOTIF_RULES[\s\S]{0,4000}id:'price_?target/.test(js),
   'alerts are NOT a NOTIF_RULES entry (every rule there pre-schedules a time a target cannot know)');
is(/function ptAlertsOn\(\)\{return localStorage\.getItem\('finly_alerts_/.test(js),
   'alerts have their own persisted toggle, separate from the per-rule flags');
is(/notifyAPI\.cancelAll\(NOTIF_ID_BASE,NOTIF_ID_BASE\+90000\)/.test(js),
   'rescheduleNotifications() cancels only the cycle-nudge range — a quiet-hours-deferred alert survives it');
is(/async cancelAll\(lo,hi\)/.test(js), 'cancelAll takes a range');
const nc = js.match(/async function notifyCrossings\(hits\)\{[\s\S]*?\n\}/);
is(!!nc && /pt\.crossedMore/.test(nc[0]),
   'several crossings in one sweep coalesce into one notification');
is(!!nc && /ptAlertsOn\(\)/.test(nc[0]) && /notifMasterOn\(\)/.test(nc[0]),
   'a crossing notification honours both the master switch and the alerts toggle');

// ── gating: Max only, because it cannot function without live prices ───────
console.log('\ngating');
is(/if\(PT_SWEEPING\|\|!marketEnabled\(\)\)return;/.test(js), 'the sweep is Max-only');
is(/function openTargetEditor[\s\S]{0,300}if\(!marketEnabled\(\)\)\{openPaywall/.test(js),
   'the editor sends a non-Max user to the paywall instead of saving a target it cannot watch');

// ── honesty: rung A is a limit and the UI says so ─────────────────────────
console.log('\nhonesty');
is(/'pt\.howA':'\{app\} checks your targets when you open the app/.test(js),
   'the editor states that checks happen on open — rung A is not a live watch');
is(/isUS===false\?/.test(js) && /pt\.cadenceNonUs/.test(js),
   'the slow-cadence warning shows only when the listing is KNOWN to be non-US (never on an unresolved one)');
const isus = js.match(/function ptIsUS\(sym\)\{[\s\S]*?\n\}/);
is(!!isus && /return null/.test(isus[0]), 'ptIsUS returns null for unknown rather than guessing');

// ── the wrong-side refusal ────────────────────────────────────────────────
console.log('\nwrong-side');
const save = js.match(/async function ptSave\(\)\{[\s\S]*?\n\}/);
is(!!save && /e\.dir==='above'&&price<=now\)\|\|\(e\.dir==='below'&&price>=now/.test(save[0]),
   'a target on the wrong side of the current price is refused, not saved to fire instantly');
is(!!save && /e\.flip=true;ptEditRender\(\);return;/.test(save[0]),
   'the refusal offers the flip rather than just erroring');
is(!!save && /others\.length>=PT_MAX_PER_SYMBOL/.test(save[0]), 'the two-per-symbol cap is enforced on save');

// ── the store ─────────────────────────────────────────────────────────────
console.log('\nstore');
is(/price_targets:\[\]\};\}/.test(js), 'price_targets is in emptyDB()');
is(/sb\.from\('price_targets'\)\.select\('\*'\)\.order\('created_at'\)/.test(js), 'price_targets loads in the boot Promise.all');
is(/PTARG=ptg\.data\|\|\[\]/.test(js), 'the boot result is assigned');
is(/price_targets:\[\s*\n?\s*\{id:uid\(\)/.test(js), 'the demo DB seeds targets (both shims stay in sync)');
// Only eq and in are real filters in the local shim; anything else matches every row.
const writes = [...js.matchAll(/from\('price_targets'\)\.(update|delete)\([^\n]*/g)].map(m => m[0]);
// BOTH real filters count. The rule is "a real filter", not "eq" — the orphan
// cleanup deletes a set of ids and .in() is implemented for delete in makeLocalSb
// AND makeDemoSb. Insisting on .eq alone would have pushed that write into a loop
// of single deletes for no reason.
is(writes.length > 0 && writes.every(w => /\.(eq|in)\(/.test(w)),
   `every price_targets update/delete is filtered with .eq or .in (${writes.length} call sites)`);
is(!writes.some(w => /\.(neq|gte|lte|gt|lt|not|is)\(/.test(w)),
   'no update/delete uses an operator the local shim treats as a no-op (it would match every row)');

// ── escaping ──────────────────────────────────────────────────────────────
console.log('\nescaping');
// Symbols are user-typed. A static literal cannot be injected, so the rule is:
// every INTERPOLATION reaching a pt-related onclick must go through esc().
const ptBlock = js.slice(js.indexOf('const PT_MAX_PER_SYMBOL'), js.indexOf('async function ptOpenRead'))
              + js.slice(js.indexOf('function ptSettingsHtml'), js.indexOf('function ptToggleAlerts'));
const handlers = [...js.matchAll(/onclick="([^"]*)"/g)].map(m => m[1])
  .filter(h => /\b(pt[A-Z]\w*|openTargetEditor)\s*\(/.test(h));
const interps = handlers.flatMap(h => [...h.matchAll(/\$\{([^}]*)\}/g)].map(m => m[1].trim()));
const unsafe = interps.filter(v => !/^esc\(/.test(v));
is(handlers.length > 0, `${handlers.length} inline handlers in the price-target block`);
is(unsafe.length === 0,
   unsafe.length ? `interpolated into an onclick without esc(): ${unsafe.join(', ')}`
                 : `all ${interps.length} onclick interpolations go through esc()`);
// The direction buttons are written out rather than templated, so the rule above
// needs no "it's only a literal" exception — and ptEditDir clamps its argument
// anyway, because a direction that is neither 'above' nor 'below' never fires.
is(/onclick="ptEditDir\('below'\)"/.test(ptBlock) && /onclick="ptEditDir\('above'\)"/.test(ptBlock),
   'the direction buttons carry no interpolation at all');
is(/PT_EDIT\.dir=d==='above'\?'above':'below'/.test(js), "ptEditDir clamps its argument to the two real directions");

// ── i18n parity ───────────────────────────────────────────────────────────
console.log('\ni18n');
// Position matters: t('a.b') call sites also look like keys, so only lines that
// sit INSIDE a dictionary block may be counted as definitions.
const lines = js.split('\n');
const enAt = lines.findIndex(l => /^\s*en:\{/.test(l));
const deAt = lines.findIndex(l => /^\s*de:\{/.test(l));
const endAt = lines.findIndex((l, i) => i > deAt && /^\};/.test(l));
const keysIn = (a, b) => new Set(lines.slice(a, b).flatMap(l => [...l.matchAll(/'(pt\.[a-zA-Z0-9.]+)':/g)].map(m => m[1])));
const en = keysIn(enAt, deAt), de = keysIn(deAt, endAt < 0 ? lines.length : endAt);
is(en.size > 20, `en defines ${en.size} pt.* strings`);
const missing = [...en].filter(k => !de.has(k));
is(missing.length === 0, missing.length ? `de is missing: ${missing.join(', ')}` : `de defines all ${de.size} of them`);
// every key the code asks for must exist
const used = new Set([...js.matchAll(/t\('(pt\.[a-zA-Z0-9.]+)'/g)].map(m => m[1]));
const undef = [...used].filter(k => !en.has(k));
is(undef.length === 0, undef.length ? `used but never defined: ${undef.join(', ')}` : `all ${used.size} pt.* keys used in code are defined`);
// The direction is a LABEL in a list and a CLAUSE in a sentence. German reverses
// the word order around the price ("auf 210 $ steigt"), so a sentence may never be
// built by gluing a direction token to a number — the clause carries the price.
const dictAll = lines.slice(enAt, endAt < 0 ? lines.length : endAt).join('\n');
const clauses = [...dictAll.matchAll(/'(pt\.clause(?:Above|Below))':'([^']*)'/g)];
is(clauses.length === 4, `both languages define both clause strings (${clauses.length}/4)`);
is(clauses.every(c => c[2].includes('{target}')),
   'every clause string carries {target} inside it, so word order stays translatable');
const sentences = [...dictAll.matchAll(/'(pt\.(?:crossedBody|crossedCard|wrongSide|flip))':'([^']*)'/g)];
is(sentences.length === 8, `both languages define all four sentence strings (${sentences.length}/8)`);
is(sentences.every(c => c[2].includes('{clause}')),
   'every sentence string takes {clause}, never a bare direction token');
is(!/\{verb\}/.test(js) && !/pt\.verbAbove|pt\.verbBelow/.test(js),
   'no bare verb token survives anywhere');
is(!/'pt\.dir(?:Above|Below)'\)[^\n]{0,40}\+\s*(INVCUR|tp|target)/.test(js),
   'no dir* label is concatenated onto a price');

// and no string hardcodes the product name
const hard = [...lines.slice(enAt, endAt < 0 ? lines.length : endAt)]
  .filter(l => /'pt\./.test(l) && /\bJade\b/.test(l));
is(hard.length === 0, hard.length ? `${hard.length} pt.* line(s) hardcode "Jade" instead of {app}` : 'no pt.* string hardcodes the product name');

console.log(fail ? `\n\x1b[31m${fail} check(s) failed\x1b[0m\n` : '\n\x1b[32mall checks passed\x1b[0m\n');
process.exit(fail ? 1 : 0);
