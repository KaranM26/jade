#!/usr/bin/env node
// A3 interop: does the WEB build open a portable backup that SWIFT sealed?
// BackupTests.roundTrip leaves the file in $TMPDIR; this opens it with app.html's own
// openEnvelope/envRounds/deriveKey (extracted verbatim) and checks the store came back.
// Usage: (cd native/ios/JadeApp && swift test --filter BackupTests …) then node scratchpad/verify_portable_export.mjs
import { readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|let|function|async function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(js); if (!m) throw new Error(`could not find ${name}`);
  if (/^\n?(const|let)/.test(m[0])) { const end = js.indexOf(';', m.index); return js.slice(m.index, end + 1); }
  let i = js.indexOf('{', m.index + m[0].length - 1), depth = 0;
  for (; i < js.length; i++) { if (js[i] === '{') depth++; else if (js[i] === '}') { depth--; if (!depth) break; } }
  return js.slice(m.index, i + 1);
}
const code = ['KDF_DEVICE_ROUNDS', 'b642u8', 'deriveKey', 'envRounds', 'openEnvelope'].map(extract).join('\n');
const ctx = vm.createContext({ crypto: globalThis.crypto, atob, TextEncoder, TextDecoder, Uint8Array, JSON, Number });
vm.runInContext(code, ctx);
const file = JSON.parse(readFileSync(join(tmpdir(), 'jade_portable_interop.finlybackup'), 'utf8'));
const checks = [];
const ok = (name, cond) => { checks.push([name, !!cond]); };
ok('v2 envelope with 600000 rounds', file.v === 2 && file.it === 600000 && ctx.envRounds(file) === 600000);
const db = await ctx.openEnvelope(file, 'correct horse');
ok('opens with the passphrase', db && Array.isArray(db.transactions));
ok('every row is there (3 tx, 1 income)', db && db.transactions.length === 3 && db.incomes.length === 1);
ok('a table the native app does not model travelled (holdings)', db && db.holdings && db.holdings[0].ticker === 'VWCE');
ok('a quoted merchant survived', db && db.transactions.some(t => t.merchant === 'Pizza "Mari"'));
ok('the wrong passphrase opens nothing', (await ctx.openEnvelope(file, 'wrong horse')) === null);
for (const [n, p] of checks) console.log(`${p ? '✔' : '✘'} ${n}`);
process.exit(checks.every(c => c[1]) ? 0 : 1);
