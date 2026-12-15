#!/usr/bin/env node
// On-device statement/receipt redaction. Run from the repo root:
//   node scratchpad/verify_redaction.mjs
//
// The function has two jobs that pull against each other, so both are tested and
// neither is allowed to win alone:
//   REMOVE   every account identifier before the text is sent anywhere
//   PRESERVE the date, the amount, and the name of the shop or person paid
// A scrubber that passes only the first half is a scrubber that breaks importing.
//
// Every check below runs against the function EXECUTED, not grepped, and the
// mutation section at the end proves each check can actually fail.
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const app = readFileSync(process.argv[2] || 'web/app.html', 'utf8');
const js  = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');

const grab = (re, where = js) => { const m = where.match(re); if (!m) throw new Error(`not found: ${re}`); return m[0]; };
const SRC = [
  grab(/function rxEsc\(s\)\{.*/),
  grab(/const REDACT_LABELS=.*/),
  grab(/const REDACT_VALUE=.*/),
  grab(/function redactPII\(text,holder\)\{[\s\S]*?\n\}/),
].join('\n');

function build(src) {
  const ctx = vm.createContext({});
  vm.runInContext(src + '\nglobalThis.__f = redactPII;', ctx);
  return ctx.__f;
}

// ── fixtures ───────────────────────────────────────────────────────────────
// A real statement's shape: a header about the account holder, then rows whose
// only interesting content is date / payee / amount.
const AT_STATEMENT = [
  'Erste Bank Kontoauszug 03/2026',
  'Kontoinhaber: Joren Ostrow',
  'IBAN AT61 1904 3002 3457 3201   BIC GIBAATWWXXX',
  'Kontonummer 00234573201 Filiale Wien Mitte',
  'Kundennummer 8837291045',
  'E-Mail service@sparkasse.at   Telefon +43 5 0100 20111',
  '',
  '14.03.2026  BILLA DANKT 6621 WIEN                    -23,90',
  '15.03.2026  Cafe Central Wien                         -12,40',
  '16.03.2026  UEBERWEISUNG AN ANNA HUBER                -250,00',
  '            Verwendungszweck Miete Maerz 2026',
  '17.03.2026  BAECKEREI OSTROW BROT                        -4,80',
  '19.03.2026  UEBERWEISUNG AN MAX GRUBER AT02 2011 1000 0123 4567  -80,00',
  '20.03.2026  SEPA NL91 ABNA 0417 1643 00 JAN DE VRIES             -35,00',
  'Rueckfragen unter +43 664 1234567',
  '18.03.2026  GEHALT ARBEITGEBER GMBH                 +2.600,00',
  'Kartennummer 4571 2233 4455 6677',
  'Visa Karte 4571 **** **** 6677',
  'Alter Saldo 1.234,56   Neuer Saldo 3.543,46',
].join('\n');

const UK_STATEMENT = [
  'Monzo Statement — OSTROW, JOREN',
  'Account number 12345678   Sort code 04-00-04',
  '2026-03-14  TESCO STORES 3411          -18.55',
  '2026-03-15  Transfer to J SMITH        -60.00',
  'Reference 987654321012',
].join('\n');

const RECEIPT = [
  'BILLA Filiale 6621',
  'UID-Nr ATU12345678',
  'Vollmilch 3,5%            1,29',
  'Bio Vollkornbrot          2,20',
  'EAN 4006381333931',
  'SUMME                     3,49',
  'Karte 4571 **** **** 6677',
].join('\n');

// Amounts with nine or more digits either side of the separator. These exist to
// pin the BOUNDARIES of the long-digit rule, so they are kept out of the fixtures
// the "no long digit run survives" sweep runs over.
const BIG_AMOUNT = 'Saldo HUF 1234567890,55';
const FX_RATE    = 'Kurs USD 0,123456789';

const HOLDER = 'Joren Ostrow';

// ── checks ─────────────────────────────────────────────────────────────────
function runChecks(F) {
  const out = [];
  const is = (cond, msg) => out.push({ ok: !!cond, msg });
  const at = F(AT_STATEMENT, HOLDER), uk = F(UK_STATEMENT, HOLDER), rc = F(RECEIPT, HOLDER);

  // ── REMOVE ──
  is(!at.text.includes('AT61 1904 3002 3457 3201'), 'a spaced IBAN is removed');
  is(!F('DE89370400440532013000 payment', '').text.includes('DE89370400440532013000'), 'an unspaced IBAN is removed');
  is(!at.text.includes('4571 2233 4455 6677'), 'a full card number is removed');
  is(!at.text.includes('4571 **** **** 6677'), 'a masked card number is removed too');
  is(!rc.text.includes('4571 **** **** 6677'), '…including on a till receipt');
  is(!at.text.includes('00234573201'), 'a labelled account number is removed');
  is(!at.text.includes('8837291045'), 'a labelled customer number is removed');
  is(!at.text.includes('service@sparkasse.at'), 'an email address is removed');
  is(!at.text.includes('+43 5 0100 20111'), 'a phone number is removed');
  is(!at.text.includes('Joren Ostrow'), "the account holder's name is removed");
  // \b between ')' and a space is not a boundary, so a name ending in a non-word
  // character used to slip through the whole rule. Found by rendering the app,
  // not by this file — which is why it is now pinned here.
  is(!F('Kontoinhaber: Alex (Demo) Ostrow', 'Alex (Demo)').text.includes('Alex (Demo)'),
     'a holder name ending in a non-word character is still removed');
  is(F('RAVELJIT SINGH pays', 'Joren Ostrow').text.includes('RAVELJIT SINGH'),
     '…and a name that merely starts the same way is left alone');
  is(!at.text.includes('GIBAATWWXXX'), 'a BIC is removed — it is all letters, so only its label can find it');
  is(!F('OSTROW, JOREN', HOLDER).text.includes('OSTROW'), "…in 'SURNAME, First' order as well");
  is(!at.text.includes('AT02 2011 1000 0123 4567'), 'an IBAN with no label in front of it is still removed');
  // an IBAN whose body is not four groups of four digits, and so is invisible to
  // the card rule: only the IBAN rule can take this one
  is(!at.text.includes('NL91 ABNA 0417 1643 00'), 'an IBAN containing letters is removed whole');
  is(/\[IBAN\]\s+JAN DE VRIES/.test(at.text), '…with no orphan digits left behind between it and the payee');
  is(!at.text.includes('+43 664 1234567'), 'a phone number with no label in front of it is still removed');
  // \s in the separator class let this run past the newline and eat the next
  // row's date. A redaction that quietly deletes a transaction is worse than one
  // that misses an identifier, so the boundary is pinned.
  is(F('Tel +43 664 1234567\n19.03.2026 BILLA -4,80', '').text.includes('19.03.2026 BILLA'),
     'a phone number never redacts across a line break');
  is(!uk.text.includes('12345678'), 'a UK account number is removed');
  is(!uk.text.includes('987654321012'), 'a long bare reference number is removed');
  is(!rc.text.includes('4006381333931'), 'a 13-digit EAN on a receipt is removed');
  is(!/\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{3,4}){2,8}\b/.test(at.text), 'no IBAN-shaped string survives anywhere');
  is(!/\d{9,}/.test(at.text) && !/\d{9,}/.test(uk.text), 'no run of nine or more digits survives');

  // ── PRESERVE — the half that keeps the feature working ──
  is(at.text.includes('BILLA DANKT'), 'the merchant name survives');
  is(at.text.includes('Cafe Central Wien'), 'a merchant with spaces survives');
  is(at.text.includes('ANNA HUBER'), 'the counterparty on a transfer survives — that is the payee');
  is(uk.text.includes('TESCO STORES'), 'a UK merchant survives');
  is(uk.text.includes('J SMITH'), 'a UK transfer counterparty survives');
  is(at.text.includes('-23,90') && at.text.includes('-12,40') && at.text.includes('-250,00'), 'comma-decimal amounts survive exactly');
  is(at.text.includes('+2.600,00') && at.text.includes('1.234,56'), 'thousands-separated amounts survive exactly');
  is(uk.text.includes('-18.55'), 'point-decimal amounts survive exactly');
  is(at.text.includes('14.03.2026') && at.text.includes('18.03.2026'), 'dotted dates survive');
  is(uk.text.includes('2026-03-14'), 'ISO dates survive');
  is(at.text.includes('MAX GRUBER'), 'the counterparty beside an IBAN survives while the IBAN does not');
  is(at.text.includes('JAN DE VRIES'), '…and so does the one after it');
  is(F('Buchung 20260305 REWE -12,00', '').text.includes('20260305'), 'an eight-digit date-like run is NOT eaten');
  // the two boundaries of the long-digit rule: it must not reach into a number
  // that carries a decimal separator on either side of the run
  is(F(BIG_AMOUNT, '').text === BIG_AMOUNT, 'a ten-digit amount before a decimal comma survives whole');
  is(F(FX_RATE, '').text === FX_RATE, 'a nine-digit fraction after a decimal comma survives whole');
  is(rc.text.includes('Vollmilch 3,5%') && rc.text.includes('1,29'), 'receipt line items and prices survive');
  is(rc.text.includes('SUMME') && rc.text.includes('3,49'), 'the receipt total survives');
  // the label rule stops at the first token without a digit, so the shop after an
  // identifier is not swallowed with it
  is(at.text.includes('Filiale Wien Mitte'), 'text after a labelled identifier is not swallowed');
  is(F('Account number not available', '').text === 'Account number not available',
     'a label followed by words, not digits, is left alone');
  // a user called Müller must not lose "Bäckerei Müller"
  const baker = F('BAECKEREI OSTROW BROT -4,80', HOLDER);
  is(baker.text.includes('OSTROW'), 'a lone surname inside a merchant name is NOT redacted');

  // ── shape ──
  is(at.total > 0 && uk.total > 0 && rc.total > 0, 'each fixture reports a non-zero removal count');
  is(F('BILLA -12,00\n2026-03-14', '').total === 0, 'a clean statement reports zero removals');
  is(F(AT_STATEMENT, HOLDER).text === at.text, 'the function is deterministic');
  is(F(at.text, HOLDER).text === at.text, 'redacting an already-redacted string changes nothing');
  is(F(null, null).text === '' && F(undefined, undefined).total === 0, 'null and undefined are handled, not thrown on');
  is(Object.values(at.counts).reduce((a, b) => a + b, 0) === at.total, 'total equals the sum of its counts');
  return out;
}

// ── run ────────────────────────────────────────────────────────────────────
let fail = 0;
console.log('\nredaction · executed');
for (const { ok, msg } of runChecks(build(SRC))) {
  console.log(`  ${ok ? '\x1b[32m✔\x1b[0m' : '\x1b[31m✘\x1b[0m'} ${msg}`);
  if (!ok) fail++;
}

// ── mutation: a check that cannot fail is not a check ──────────────────────
// Each mutation disables exactly one rule or one guard. Every one of them must
// break at least one assertion above, or that assertion was decoration.
const MUTANTS = [
  ['IBAN rule removed',        /s=s\.replace\(\/\\b\[A-Z\]\{2\}\\d\{2\}[\s\S]*?'\[IBAN\]';\}\);/, ''],
  ['IBAN short tail dropped',  /\(\?:\\s\?\[A-Z0-9\]\{1,2\}\)\?/, ''],
  ['card rule removed',        /s=s\.replace\(\/\\b\[\\dXx\*\]\{4\}[\s\S]*?return'\[CARD\]';\}\);/, ''],
  ['email rule removed',       /s=s\.replace\(\/\[A-Za-z0-9\._%\+-\]\+@[\s\S]*?'\[EMAIL\]';\}\);/, ''],
  ['label rule removed',       /s=s\.replace\(new RegExp\('\\\\b\('\+REDACT_LABELS[\s\S]*?return lab\+': \[REDACTED\]';\}\);/, ''],
  ['long-digit rule removed',  /s=s\.replace\(\/\(\^\|\[\^\\d\.,\]\)\(\\d\{9,\}\)[\s\S]*?return pre\+'\[ID\]';\}\);/, ''],
  ['phone rule removed',       /s=s\.replace\(\/\(\^\|\[\^\\d\]\)\(\?:\\\+\|00\)[\s\S]*?return pre\+'\[PHONE\]';\}\);/, ''],
  ['phone separator back to \\s', /\[ \\-\/\(\)\.\]\{0,2\}\(\?:\\d\[ \\-\/\(\)\.\]\{0,2\}\)\{7,13\}/,
                                '[\\s\\-/().]{0,2}(?:\\d[\\s\\-/().]{0,2}){7,13}'],
  ['holder rule removed',      /both\.forEach\(pat=>\{[\s\S]*?\}\);\}/, '}'],
  ['holder matches name PARTS', /const both=\[parts\.join\('\[\\\\s,\]\+'\),parts\.slice\(\)\.reverse\(\)\.join\('\[\\\\s,\]\+'\)\];/,
                                'const both=parts.slice();'],
  ['holder boundaries back to \\b', /'\(\^\|\[\^A-Za-z0-9\]\)'\+pat\+'\(\?!\[A-Za-z0-9\]\)'/, "'\\\\b'+pat+'\\\\b'"],
  ['BIC rule removed',         /s=s\.replace\(\/\\b\(BIC\|SWIFT[\s\S]*?return lab\+': \[REDACTED\]';\}\);/, ''],
  ['digit floor 9 -> 6',       /\(\\d\{9,\}\)/, '(\\d{6,})'],
  ['digit rule ignores decimals', /\(\^\|\[\^\\d\.,\]\)\(\\d\{9,\}\)\(\?!\[\\d\.,\]\)/, '(^|[^\\d])(\\d{9,})(?!\\d)'],
  ['label value allows word tokens', /const REDACT_VALUE='.*';/, "const REDACT_VALUE='([A-Za-z0-9 ./+-]{3,34})';"],
];
console.log('\nmutation · each of these must break something');
for (const [name, from, to] of MUTANTS) {
  if (!from.test(SRC)) { console.log(`  \x1b[31m✘\x1b[0m ${name} — pattern no longer matches the source`); fail++; continue; }
  let bit;
  try { bit = runChecks(build(SRC.replace(from, to))).some(r => !r.ok); }
  catch { bit = true; } // a mutant that cannot even run is caught
  console.log(`  ${bit ? '\x1b[32m✔\x1b[0m' : '\x1b[31m✘\x1b[0m'} ${name}${bit ? '' : ' — NO check noticed'}`);
  if (!bit) fail++;
}

// ── the backstop must not contradict the device ────────────────────────────
console.log('\nserver backstop');
const bs = readFileSync('supabase/functions/_shared/redact.ts', 'utf8');
for (const [what, re] of [['IBAN', /\\b\[A-Z\]\{2\}\\d\{2\}\(\?:\\s\?\[A-Z0-9\]\{3,4\}\)\{2,8\}\(\?:\\s\?\[A-Z0-9\]\{1,2\}\)\?\\b/],
                          ['card', /\\b\[\\dXx\*\]\{4\}\[ -\]\?/],
                          ['email', /\[A-Za-z0-9\._%\+-\]\+@/]]) {
  const ok = re.test(bs) && re.test(SRC);
  console.log(`  ${ok ? '\x1b[32m✔\x1b[0m' : '\x1b[31m✘\x1b[0m'} the ${what} pattern is identical on device and on the server`);
  if (!ok) fail++;
}
const noteOk = /REDACTION_NOTE/.test(bs) && ['[IBAN]', '[CARD]', '[ACCOUNT HOLDER]', '[EMAIL]', '[PHONE]', '[ID]', '[REDACTED]']
  .every(p => bs.includes(p));
console.log(`  ${noteOk ? '\x1b[32m✔\x1b[0m' : '\x1b[31m✘\x1b[0m'} every placeholder the device emits is named in the prompt note`);
if (!noteOk) fail++;
for (const fn of ['parse-statement', 'parse-receipt']) {
  const f = readFileSync(`supabase/functions/${fn}/index.ts`, 'utf8');
  // parse-statement's prompt lives in _shared/parse_prompt.ts (shared with the harness); the
  // note must be in whichever file builds the system prompt this function actually imports
  const promptSrc = /from "\.\.\/_shared\/parse_prompt\.ts"/.test(f) ? readFileSync('supabase/functions/_shared/parse_prompt.ts', 'utf8') : f;
  const wired = /redactBackstop\(/.test(f) && /REDACTION_NOTE/.test(promptSrc) && /safeText/.test(f);
  const sendsRaw = /content: `Receipt text:\\n\$\{text\./.test(f) || /content: String\(text\)\.slice/.test(f);
  console.log(`  ${wired && !sendsRaw ? '\x1b[32m✔\x1b[0m' : '\x1b[31m✘\x1b[0m'} ${fn} sends the scrubbed text, not the raw body`);
  if (!wired || sendsRaw) fail++;
}

console.log(fail ? `\n\x1b[31m${fail} failed\x1b[0m\n` : '\n\x1b[32mall green\x1b[0m\n');
process.exit(fail ? 1 : 0);
