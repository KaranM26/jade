#!/usr/bin/env node
// Phase 0.1 — golden vectors for the native store migration.
//
// Extracts the REAL crypto functions out of web/app.html (never a reimplementation —
// a reimplementation that agrees with itself proves nothing) and drives them to produce
// a fixture the Swift side must be able to decrypt byte-for-byte.
//
// Output: migration_vectors.json — hand this to the Swift implementation as its test
// fixture. If Swift can decrypt `store` using `secret` and get `plaintext_sha256`,
// the crypto half of the migration is proven without a device.
//
// Usage: node gen_migration_vectors.mjs [path/to/app.html]

import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const APP = process.argv[2] || join(here, '../web/app.html');   // repo-relative, not machine-relative
const src = readFileSync(APP, 'utf8');

// ── extract the real functions, by name, from the shipped file ──────────────
// Brace-matched from the `function NAME(` opener so nested braces don't truncate.
function extractFn(name) {
  const re = new RegExp(`(?:^|\\n)(async\\s+)?function\\s+${name}\\s*\\(`, 'g');
  const m = re.exec(src);
  if (!m) throw new Error(`could not find function ${name}() in ${APP}`);
  const start = m.index + (m[0].startsWith('\n') ? 1 : 0);
  let i = src.indexOf('{', m.index + m[0].length - 1);
  if (i < 0) throw new Error(`no body for ${name}()`);
  let depth = 0;
  for (let j = i; j < src.length; j++) {
    const c = src[j];
    if (c === '{') depth++;
    else if (c === '}') {
      depth--;
      if (depth === 0) return src.slice(start, j + 1);
    }
  }
  throw new Error(`unbalanced braces in ${name}()`);
}

const NEEDED = [
  'ab2b64', 'b642u8', 'localStoreKey', 'secretStoreKey', 'bioEnabledKey',
  'genSecret', 'deriveKey', 'emptyDB', 'seedProfile',
  // v2, the portable passphrase-sealed backup — the format the native app opens
  'sealPortable', 'envRounds', 'openEnvelope',
];
const KDF_CONSTS = src.match(/const KDF_DEVICE_ROUNDS=\d+, KDF_PASSPHRASE_ROUNDS=\d+;/)[0];
const extracted = KDF_CONSTS + '\n' + NEEDED.map(extractFn).join('\n');

// A minimal stand-in for the app's module scope. localEncryptSave/localUnlock touch
// localStorage and the LOCAL singleton, so we provide exactly those and nothing else —
// the crypto itself comes verbatim from app.html above.
const localStorageShim = `
const __store = new Map();
const localStorage = {
  getItem: k => (__store.has(k) ? __store.get(k) : null),
  setItem: (k, v) => { __store.set(k, String(v)); },
  removeItem: k => { __store.delete(k); },
  get __dump() { return Object.fromEntries(__store); },
};
const sessionStorage = localStorage;
const LOCAL = { key: null, userId: null, salt: null, db: null };
function rememberSession() {}
`;

// localEncryptSave + localUnlock, also lifted verbatim.
const io = [extractFn('localEncryptSave'), extractFn('localUnlock')].join('\n');

const harness = `
${localStorageShim}
${extracted}
${io}
export { ab2b64, b642u8, localStoreKey, secretStoreKey, bioEnabledKey,
         genSecret, deriveKey, emptyDB, localEncryptSave, localUnlock,
         sealPortable, envRounds, openEnvelope,
         KDF_DEVICE_ROUNDS, KDF_PASSPHRASE_ROUNDS,
         localStorage, LOCAL };
`;

const tmp = join(here, '_harness.mjs');
writeFileSync(tmp, harness);
const H = await import('file://' + tmp);
process.on('exit', () => { try { unlinkSync(tmp); } catch {} });

// ── build a realistic DB: every table in emptyDB(), several non-empty ────────
const UID = '3f1c9a2e-7b04-4d55-9a1e-6c2f8b0d4711'; // a plausible Supabase uid
const db = H.emptyDB();
db.profiles = [{
  id: UID, display_name: 'Joren', income: 3200, rent: 890, gym: 39, phone: 25,
  invest_goal: 400, cycle_day: 28, created_at: '2026-01-14T09:12:00.000Z',
  country: 'AT', currency: 'EUR', locale: 'de-AT', age_band: '25-34',
  goal: 'save', onboarded: true, enabled_modules: ['portfolio', 'debts'], savings_extra: 120,
}];
// Deliberately hostile strings: the migration must be byte-exact, so include the
// things that break naive encoders — non-ASCII, emoji (surrogate pairs), quotes,
// backslashes, and a lone newline.
db.transactions = [
  { id: 't1', user_id: UID, date: '2026-08-01', amount: -12.4, merchant: 'Café Größenwahn', category: 'Eating out', excluded: false },
  { id: 't2', user_id: UID, date: '2026-08-02', amount: -89.99, merchant: 'BILLA "Plus" \\ Wien', category: 'Groceries', excluded: false },
  { id: 't3', user_id: UID, date: '2026-08-03', amount: -4.2, merchant: '☕️ Kaffee → to go', category: 'Eating out', excluded: true },
  { id: 't4', user_id: UID, date: '2026-08-04', amount: 3200, merchant: 'Gehalt\nAugust', category: 'Income', excluded: false },
  // in a CUSTOM category: if the native side sums only the built-ins, this
  // vanishes from the budget and nothing else in the fixture would notice
  { id: 't5', user_id: UID, date: '2026-08-29', amount: 140, merchant: 'MA 35 Gebühr', category: 'residence_permit', excluded: false },
];
// The shape the app actually inserts — key/label/emoji/color/keywords, NOT
// `name`. The old fixture here invented a column, so every consumer of it was
// being checked against a row that has never existed in a real store.
db.custom_categories = [
  { id: 'c1', user_id: UID, key: 'residence_permit', label: 'Residence permit', emoji: '🪪', color: '#6F7F93', keywords: ['ma 35', 'aufenthalt'] },
  { id: 'c2', user_id: UID, key: 'my_boat', label: 'My boat', emoji: '⛵️', color: '#35AFC9', keywords: [] },
];
db.holdings = [{ id: 'h1', user_id: UID, symbol: 'VWCE', qty: 12.5, cost_basis: 118.4 }];
// One bank connection, carrying the two dates the native Overview reads off it:
// `last_synced` (how old the number is) and `valid_until` (when the bank stops
// answering at all — Flow 07 · G1). Fixed dates, like everything else in this
// fixture: a relative one would rewrite the sealed bytes on every run and the
// sha256 assertions would churn for no reason.
db.bank_connections = [{
  id: 'b1', user_id: UID, session_id: 'sess-1', account_uid: 'acct-1',
  bank_name: 'Erste Bank', bank_country: 'AT', account_name: 'Girokonto',
  iban_masked: '····4821', currency: 'EUR',
  last_synced: '2026-08-30T07:15:00.000Z', valid_until: '2026-09-12T00:00:00.000Z',
  balance: 2410.55, balance_at: '2026-08-30T07:15:00.000Z', balance_type: 'CLBD',
  account_type: 'CACC', account_usage: 'PRIV', created_at: '2026-06-14T10:02:00.000Z',
}];
db.cycle_history = [{ id: 'y1', user_id: UID, cycle_start: '2026-07-28', spent: 1840.22 }];

// ── encrypt exactly the way the app does ────────────────────────────────────
const secret = H.genSecret();
const salt = crypto.getRandomValues(new Uint8Array(16));
H.LOCAL.key = await H.deriveKey(secret, salt);
H.LOCAL.userId = UID;
H.LOCAL.salt = salt;
H.LOCAL.db = db;
await H.localEncryptSave();

const stored = JSON.parse(H.localStorage.getItem(H.localStoreKey(UID)));
const plaintext = JSON.stringify(db); // exactly what localEncryptSave encrypts
const sha = b => createHash('sha256').update(b).digest('hex');

// ── prove the round-trip with the app's OWN unlock path ─────────────────────
H.LOCAL.key = null; H.LOCAL.db = null; H.LOCAL.userId = null; H.LOCAL.salt = null;
const ok = await H.localUnlock(UID, secret);
const roundTripped = JSON.stringify(H.LOCAL.db);

const checks = [];
const check = (name, pass, detail = '') => checks.push({ name, pass, detail });
check('localUnlock() returned true', ok === true);
check('round-trip is byte-identical', roundTripped === plaintext,
  roundTripped === plaintext ? '' : `${plaintext.length} vs ${roundTripped.length} chars`);
check('stored envelope has v/salt/iv/ct', ['v', 'salt', 'iv', 'ct'].every(k => k in stored),
  Object.keys(stored).join(','));
check('envelope version is 1', stored.v === 1, String(stored.v));
check('salt is 16 bytes', H.b642u8(stored.salt).length === 16, `${H.b642u8(stored.salt).length}B`);
check('iv is 12 bytes', H.b642u8(stored.iv).length === 12, `${H.b642u8(stored.iv).length}B`);
check('secret decodes to 32 bytes', H.b642u8(secret).length === 32, `${H.b642u8(secret).length}B`);
check('wrong secret fails closed', !(await H.localUnlock(UID, H.genSecret())));
// GCM tag: ciphertext is plaintext + 16-byte auth tag (UTF-8 length, not char length)
const ptBytes = Buffer.byteLength(plaintext, 'utf8');
check('ct == utf8(plaintext) + 16B GCM tag',
  H.b642u8(stored.ct).length === ptBytes + 16,
  `${H.b642u8(stored.ct).length} vs ${ptBytes}+16`);
check('non-ASCII survives', H.LOCAL.db.transactions[0].merchant === 'Café Größenwahn');
check('surrogate pair survives', H.LOCAL.db.transactions[2].merchant.startsWith('☕️'));
check('embedded newline survives', H.LOCAL.db.transactions[3].merchant.includes('\n'));

// ── v2: the PORTABLE backup ─────────────────────────────────────────────────
// The at-rest envelope above is sealed with the device secret and therefore only
// ever opens on the device that made it. v2 is sealed with a passphrase, which is
// what lets the native app read data the browser build wrote. Same AES-GCM, more
// PBKDF2 rounds, and the count is carried in the envelope.
const PASSPHRASE = 'correct horse battery staple ölkanne';
H.LOCAL.db = db;                       // localUnlock() above left it loaded; be explicit
const portable = await H.sealPortable(PASSPHRASE);
check('portable envelope is v2', portable.v === 2, String(portable.v));
check('portable envelope carries its round count', portable.it === H.KDF_PASSPHRASE_ROUNDS, String(portable.it));
check('portable rounds are higher than the device store\'s',
  H.KDF_PASSPHRASE_ROUNDS > H.KDF_DEVICE_ROUNDS, `${H.KDF_PASSPHRASE_ROUNDS} vs ${H.KDF_DEVICE_ROUNDS}`);
check('portable round-trips in JS', JSON.stringify(await H.openEnvelope(portable, PASSPHRASE)) === plaintext);
check('portable fails closed on a wrong passphrase', (await H.openEnvelope(portable, PASSPHRASE + 'x')) === null);
// A v1 envelope must keep answering 150k even after the default moves, or every
// store already on disk stops opening.
check('v1 rounds are the constant it was written with', H.envRounds({ v: 1 }) === H.KDF_DEVICE_ROUNDS);
check('a v2 envelope with a junk round count is refused, not clamped',
  H.envRounds({ v: 2, it: 10 }) === null && H.envRounds({ v: 2, it: 9e9 }) === null);

const vectors = {
  _comment: 'Golden vectors for the Jade native store migration (Phase 0.1). Generated from web/app.html — do not hand-edit.',
  generated_at: new Date().toISOString(),
  source: 'web/app.html',
  kdf: { algorithm: 'PBKDF2', hash: 'SHA-256', iterations: 150000, derived: 'AES-GCM-256' },
  cipher: { algorithm: 'AES-GCM', iv_bytes: 12, tag_bytes: 16, tag_appended_to_ciphertext: true },
  encoding: { note: 'ab2b64/b642u8 are latin1 byte<->base64, NOT utf8. Plaintext is utf8(JSON.stringify(db)).' },
  keychain: {
    plugin: '@capgo/capacitor-native-biometric',
    server: 'finly.local',
    username_is: 'supabase uid',
    password_is: 'the base64 device secret below',
    gate_flag: 'localStorage finly_bio_<uid> === "1"',
    fallback: 'localStorage finly_k_<uid> holds the secret when biometrics were declined/unavailable',
  },
  localstorage_keys: {
    store: H.localStoreKey(UID),
    secret_fallback: H.secretStoreKey(UID),
    bio_flag: H.bioEnabledKey(UID),
  },
  uid: UID,
  secret,
  store: stored,
  portable: {
    _comment: 'v2 — sealed with a passphrase, opens on any device. This is the format the native app imports.',
    passphrase: PASSPHRASE,
    store: portable,
  },
  plaintext_sha256: sha(Buffer.from(plaintext, 'utf8')),
  plaintext_utf8_bytes: ptBytes,
  plaintext: db,
};

const out = join(here, 'migration_vectors.json');
writeFileSync(out, JSON.stringify(vectors, null, 2));

const failed = checks.filter(c => !c.pass);
console.log('\n  Jade store-migration golden vectors\n');
for (const c of checks) console.log(`  ${c.pass ? 'PASS' : 'FAIL'}  ${c.name}${c.detail ? `  (${c.detail})` : ''}`);
console.log(`\n  ${checks.length - failed.length}/${checks.length} checks passed`);
console.log(`  fixture: ${out}`);
console.log(`  plaintext sha256: ${vectors.plaintext_sha256}\n`);
process.exit(failed.length ? 1 : 0);
