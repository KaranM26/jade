#!/usr/bin/env node
// Runs the ACTUAL redactPII() lifted out of web/app.html (same technique as
// scratchpad/verify_redaction.mjs lines 16-31) against a client.txt produced by
// extract.mjs. Writes <basename>.redacted.txt — this is the only text form that
// is ever allowed to leave the device in production, and the only one run.mjs
// is allowed to send anywhere.
//
// Usage: node redact.mjs <client.txt> [--holder "Full Name"]
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';

const args = process.argv.slice(2);
const inPath = args[0];
if (!inPath) { console.error('Usage: node redact.mjs <client.txt> [--holder "Full Name"]'); process.exit(2); }
let holder = process.env.JADE_HOLDER || '';
const hi = args.indexOf('--holder');
if (hi !== -1 && args[hi + 1]) holder = args[hi + 1];

const repoRoot = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..', '..');
const app = readFileSync(path.join(repoRoot, 'web/app.html'), 'utf8');
const js = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map((m) => m[1]).join('\n');
const grab = (re, where = js) => { const m = where.match(re); if (!m) throw new Error(`not found: ${re}`); return m[0]; };
const SRC = [
  grab(/function rxEsc\(s\)\{.*/),
  grab(/const REDACT_LABELS=.*/),
  grab(/const REDACT_VALUE=.*/),
  grab(/function redactPII\(text,holder\)\{[\s\S]*?\n\}/),
].join('\n');
const ctx = vm.createContext({});
vm.runInContext(SRC + '\nglobalThis.__redactPII = redactPII;', ctx);
const redactPII = ctx.__redactPII;

const text = readFileSync(inPath, 'utf8');
const { text: redacted, counts, total } = redactPII(text, holder);
const base = inPath.replace(/\.client\.txt$/i, '').replace(/\.txt$/i, '');
const outPath = `${base}.redacted.txt`;
writeFileSync(outPath, redacted, 'utf8');

console.log(`redactions by kind: ${JSON.stringify(counts)}`);
console.log(`total: ${total}`);
console.log(`-> ${outPath}`);

// ── leak check on the redacted text (counts only, never values) ──
const ibanShaped = (redacted.match(/\b[A-Z]{2}\d{2}[A-Z0-9 ]{11,30}\b/g) || []).length;
const bareDigitRuns = (redacted.match(/\d{9,}/g) || []).length;
const holderLeaks = holder && redacted.includes(holder);
console.log(`leak check — IBAN-shaped matches: ${ibanShaped}, bare 9+ digit runs: ${bareDigitRuns}, holder string still present: ${holder ? holderLeaks : 'n/a (no holder given)'}`);
