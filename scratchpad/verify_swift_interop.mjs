#!/usr/bin/env node
// Gate row 5 — can the WEBVIEW build open a store that SWIFT wrote?
//
// The Swift test suite proves Swift reads its own output, which is circular. This closes the
// loop from the other side: it takes a Swift-sealed envelope and opens it with app.html's own
// `localUnlock()`, extracted verbatim. If this passes, the native app and the Capacitor build
// can share a store — which is what lets both stay usable side by side during the rewrite
// instead of forcing a cutover.
//
// Run the whole check with:  bash scratchpad/verify_swift_interop.sh

import { readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { dirname, join, resolve } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(here, '..');
const APP = process.argv[2] || join(repo, 'web/app.html');
const SEALED = process.argv[3] || join(here, 'swift_sealed.json');
const src = readFileSync(APP, 'utf8');

function extractFn(name) {
  const re = new RegExp(`(?:^|\\n)(async\\s+)?function\\s+${name}\\s*\\(`, 'g');
  const m = re.exec(src);
  if (!m) throw new Error(`could not find function ${name}() in ${APP}`);
  const start = m.index + (m[0].startsWith('\n') ? 1 : 0);
  const i = src.indexOf('{', m.index + m[0].length - 1);
  let depth = 0;
  for (let j = i; j < src.length; j++) {
    if (src[j] === '{') depth++;
    else if (src[j] === '}' && --depth === 0) return src.slice(start, j + 1);
  }
  throw new Error(`unbalanced braces in ${name}()`);
}

const sealed = JSON.parse(readFileSync(SEALED, 'utf8'));

const harness = `
const __store = new Map([[${JSON.stringify('finly_store_' + sealed.uid)}, ${JSON.stringify(JSON.stringify(sealed.store))}]]);
const localStorage = { getItem: k => (__store.has(k) ? __store.get(k) : null), setItem: (k,v) => { __store.set(k, String(v)); } };
const sessionStorage = localStorage;
const LOCAL = { key:null, userId:null, salt:null, db:null };
function rememberSession(){}
${['ab2b64', 'b642u8', 'localStoreKey', 'deriveKey'].map(extractFn).join('\n')}
${extractFn('localUnlock')}
export { localUnlock, LOCAL };
`;

const tmp = join(here, '_interop_harness.mjs');
writeFileSync(tmp, harness);
process.on('exit', () => { try { unlinkSync(tmp); } catch {} });
const H = await import('file://' + tmp);

const checks = [];
const check = (name, pass, detail = '') => checks.push({ name, pass, detail });

const ok = await H.localUnlock(sealed.uid, sealed.secret);
check("app.html's localUnlock() opened the Swift-sealed store", ok === true);

if (ok) {
  const plaintext = JSON.stringify(H.LOCAL.db);
  const sha = createHash('sha256').update(Buffer.from(plaintext, 'utf8')).digest('hex');
  check('plaintext sha256 matches the original', sha === sealed.expected_sha256,
    sha === sealed.expected_sha256 ? '' : `${sha.slice(0, 16)}… vs ${sealed.expected_sha256.slice(0, 16)}…`);
  check('all 13 tables present', Object.keys(H.LOCAL.db).length === 13, `${Object.keys(H.LOCAL.db).length} tables`);
  check('non-ASCII survived the Swift round-trip',
    H.LOCAL.db.transactions.some(t => t.merchant === 'Café Größenwahn'));
  check('emoji / surrogate pair survived',
    H.LOCAL.db.transactions.some(t => t.merchant.startsWith('☕️')));
  check('embedded newline survived',
    H.LOCAL.db.transactions.some(t => t.merchant.includes('\n')));
}

console.log('\n  Swift → JS store interop (gate row 5)\n');
for (const c of checks) console.log(`  ${c.pass ? 'PASS' : 'FAIL'}  ${c.name}${c.detail ? `  (${c.detail})` : ''}`);
const failed = checks.filter(c => !c.pass);
console.log(`\n  ${checks.length - failed.length}/${checks.length} checks passed\n`);
process.exit(failed.length ? 1 : 0);
