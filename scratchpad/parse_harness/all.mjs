#!/usr/bin/env node
// Chains extract -> redact -> truth -> run. See README.md.
// Usage: node all.mjs <pdf> [--holder "Full Name"] [--fresh] [--country Austria]
import { execFileSync } from 'node:child_process';
import path from 'node:path';

const args = process.argv.slice(2);
const pdf = args[0];
if (!pdf) { console.error('Usage: node all.mjs <pdf> [--holder "Full Name"] [--fresh] [--country Austria]'); process.exit(2); }
const rest = args.slice(1);
const holderIdx = rest.indexOf('--holder');
const holderArgs = holderIdx !== -1 ? ['--holder', rest[holderIdx + 1]] : [];
const passthrough = rest.filter((a, i) => !(holderIdx !== -1 && (i === holderIdx || i === holderIdx + 1)));

const dir = path.dirname(pdf);
const base = path.basename(pdf).replace(/\.pdf$/i, '');
const here = path.dirname(new URL(import.meta.url).pathname);
const run = (script, scriptArgs) => {
  console.log(`\n$ node ${script} ${scriptArgs.join(' ')}`);
  try {
    execFileSync('node', [path.join(here, script), ...scriptArgs], { stdio: 'inherit' });
  } catch (e) {
    process.exit(e.status ?? 1); // e.g. run.mjs exits 2 cleanly when ANTHROPIC_API_KEY is missing
  }
};

run('extract.mjs', [pdf]);
run('redact.mjs', [path.join(dir, `${base}.client.txt`), ...holderArgs]);
run('truth.mjs', [path.join(dir, `${base}.layout.txt`)]);
run('run.mjs', [path.join(dir, `${base}.redacted.txt`), path.join(dir, `${base}.expected.json`), ...passthrough]);
