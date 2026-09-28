#!/usr/bin/env node
// Replicates extractPdfText() (web/app.html ~line 10849) EXACTLY, so the text this
// writes is byte-for-byte what the client would hand to redactPII(). Also writes a
// `pdftotext -layout` rendering of the same PDF for truth.mjs to build ground truth
// from — that file is NEVER what gets sent anywhere; it only exists to let a
// deterministic parser see columns pdf.js does not preserve.
//
// Usage: node extract.mjs <pdf>
import { readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import path from 'node:path';

const pdfPath = process.argv[2];
if (!pdfPath) { console.error('Usage: node extract.mjs <pdf>'); process.exit(2); }

const dir = path.dirname(pdfPath);
const base = path.basename(pdfPath).replace(/\.pdf$/i, '');
const clientPath = path.join(dir, `${base}.client.txt`);
const layoutPath = path.join(dir, `${base}.layout.txt`);

// ── client-side extraction, mirroring extractPdfText() line for line ──
// pdfjsLib.getDocument({data:buf}) → per page getTextContent() → items.map(it=>it.str).join(' ')+'\n'
const pdfjsLib = await import('pdfjs-dist/legacy/build/pdf.js');
const buf = readFileSync(pdfPath);
const pdf = await pdfjsLib.getDocument({ data: new Uint8Array(buf) }).promise;
let text = '';
for (let p = 1; p <= pdf.numPages; p++) {
  const page = await pdf.getPage(p);
  const tc = await page.getTextContent();
  text += tc.items.map((it) => it.str).join(' ') + '\n';
}
writeFileSync(clientPath, text, 'utf8');

// ── ground-truth rendering: pdftotext -layout ──
execFileSync('/opt/homebrew/bin/pdftotext', ['-layout', pdfPath, layoutPath]);
const layoutText = readFileSync(layoutPath, 'utf8');

const stats = (s) => ({ chars: s.length, lines: s.split('\n').length });
const cStats = stats(text);
const lStats = stats(layoutText);

console.log(`pages: ${pdf.numPages}`);
console.log(`client.txt  (pdf.js, what the app actually sends): ${cStats.chars} chars, ${cStats.lines} lines -> ${clientPath}`);
console.log(`layout.txt  (pdftotext -layout, ground-truth only): ${lStats.chars} chars, ${lStats.lines} lines -> ${layoutPath}`);
