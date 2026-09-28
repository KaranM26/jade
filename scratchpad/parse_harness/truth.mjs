#!/usr/bin/env node
// Deterministic parser for the Austrian "Umsatzliste" layout produced by
// pdftotext -layout (NOT the client.txt the app actually sends — see extract.mjs).
// Each transaction is a two-line block:
//   line 1: optional "EZ" real-time-payment flag, booking date, description, amount + "EUR"
//   line 2: value date, then an optional reference/continuation string
// A handful of blocks overflow onto a 3rd line (a long reference number wrapping);
// that 3rd line is absorbed as continuation text and is never itself a new block,
// since only line 1 of a block ends in "<amount> EUR".
//
// Usage: node truth.mjs <layout.txt>
import { readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const inPath = process.argv[2];
if (!inPath) { console.error('Usage: node truth.mjs <layout.txt>'); process.exit(2); }

const TX_LINE1 = /^\s*(?:EZ\s*)?(\d{2})\.(\d{2})\.(\d{4})\s+(.+?)\s+(-?\d{1,3}(?:\.\d{3})*,\d{2})\s*EUR\s*$/;
const TX_LINE2 = /^\s*(?:EZ\s*)?(\d{2})\.(\d{2})\.(\d{4})(?:\s+(.*))?\s*$/;
const ANY_DATE = /\d{2}\.\d{2}\.\d{4}/;
const PERIOD_LINE = /\d{2}\.\d{2}\.\d{4}\s*-\s*\d{2}\.\d{2}\.\d{4}/; // "Buchungsdatum: d - d; N Einträge"
const WEEKDAY_DATE_LINE = /^\p{L}+,\s*\d{2}\.\d{2}\.\d{4}\s*$/u; // page header "<Weekday>, DD.MM.YYYY"

function toISO(dd, mm, yyyy) { return `${yyyy}-${mm}-${dd}`; }
function parseAmt(raw) { return parseFloat(raw.replace(/\./g, '').replace(',', '.')); }
function classifySkip(line) {
  const t = line.trim();
  if (PERIOD_LINE.test(t)) return 'header period line (date range + entry count)';
  if (WEEKDAY_DATE_LINE.test(t)) return 'page header date line (repeats once per page)';
  return 'other unclassified date-bearing line';
}

const text = readFileSync(inPath, 'utf8');
const lines = text.split('\n');
const consumed = new Array(lines.length).fill(false);
const rows = [];
const anomalies = [];

let i = 0;
while (i < lines.length) {
  const m1 = lines[i].match(TX_LINE1);
  if (!m1) { i++; continue; }
  consumed[i] = true;
  const [, dd, mm, yyyy, descRaw, amtRaw] = m1;
  const merchant = descRaw.replace(/\s+/g, ' ').trim();
  const val = parseAmt(amtRaw);
  const row = { date: toISO(dd, mm, yyyy), merchant, amount: Math.abs(val), direction: val < 0 ? 'out' : 'in' };
  i++;
  if (i < lines.length && TX_LINE2.test(lines[i])) { consumed[i] = true; i++; }
  else anomalies.push(`row ${rows.length + 1} (${row.date}): expected line 2 not found`);
  // absorb any 3rd+ overflow line(s) belonging to this block (non-blank, not itself a new line-1)
  while (i < lines.length && lines[i].trim() !== '' && !TX_LINE1.test(lines[i])) { consumed[i] = true; i++; }
  rows.push(row);
}

const base = inPath.replace(/\.layout\.txt$/i, '').replace(/\.txt$/i, '');
const jsonPath = `${base}.expected.json`;
const reportPath = `${base}.truth_report.txt`;
writeFileSync(jsonPath, JSON.stringify(rows, null, 2) + '\n', 'utf8');

const skipped = [];
lines.forEach((l, idx) => {
  if (!consumed[idx] && ANY_DATE.test(l)) skipped.push({ idx, kind: classifySkip(l) });
});
const byKind = {};
for (const s of skipped) byKind[s.kind] = (byKind[s.kind] || 0) + 1;

const reportLines = [];
reportLines.push(`truth.mjs — ${path.basename(inPath)}`);
reportLines.push(`parsed: ${rows.length} transactions -> ${jsonPath}`);
reportLines.push(`anomalies: ${anomalies.length}`);
anomalies.forEach((a) => reportLines.push(`  - ${a}`));
reportLines.push('');
reportLines.push(`date-bearing lines skipped (not part of any transaction): ${skipped.length}`);
for (const [kind, n] of Object.entries(byKind)) reportLines.push(`  - ${kind}: ${n}`);
reportLines.push('');
reportLines.push('skipped lines, for review (this file lives in fixtures_private/ alongside the source PDF — never move it):');
skipped.forEach((s) => reportLines.push(`  line ${s.idx + 1} [${s.kind}]: ${lines[s.idx].trim()}`));
writeFileSync(reportPath, reportLines.join('\n') + '\n', 'utf8');

console.log(`parsed: ${rows.length} transactions -> ${jsonPath}`);
console.log(`anomalies: ${anomalies.length}`);
console.log(`skipped date-bearing lines: ${skipped.length} (${Object.entries(byKind).map(([k, n]) => `${n} ${k}`).join(', ')})`);
console.log(`-> ${reportPath}`);
