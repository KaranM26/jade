#!/usr/bin/env node
// Sends redacted statement text to Claude via the production request shape and
// scores the result against expected.json. Four variants: {sonnet,haiku} x
// {compact,legacy}. "compact" is the SHIPPING prompt (imported, not copied) so a
// harness run and a production call are the same prompt byte for byte; "legacy"
// is the pre-d04a4f5-era object-shaped prompt, reconstructed as a string constant
// from `git show HEAD:supabase/functions/parse-statement/index.ts`.
//
// Usage: node run.mjs <redacted.txt> <expected.json> [--fresh] [--country Austria]
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import path from 'node:path';
import { parseStatementSystem } from '../../supabase/functions/_shared/parse_prompt.ts';
import { REDACTION_NOTE } from '../../supabase/functions/_shared/redact.ts';

const args = process.argv.slice(2);
const redactedPath = args[0];
const expectedPath = args[1];
if (!redactedPath || !expectedPath) {
  console.error('Usage: node run.mjs <redacted.txt> <expected.json> [--fresh] [--country Austria]');
  process.exit(2);
}
const fresh = args.includes('--fresh');
let country = null;
const ci = args.indexOf('--country');
if (ci !== -1 && args[ci + 1]) country = args[ci + 1];

const KEY = process.env.ANTHROPIC_API_KEY;
if (!KEY) {
  console.error('No ANTHROPIC_API_KEY in the environment. Run it like:\n');
  console.error(`  ANTHROPIC_API_KEY=sk-ant-... node run.mjs ${redactedPath} ${expectedPath}${country ? ` --country ${country}` : ''}\n`);
  process.exit(2);
}

// ── the legacy (pre-d04a4f5) prompt, reconstructed verbatim from git history ──
function legacyStatementSystem(countryName) {
  const loc = countryName ? ` The statement is from ${countryName}; interpret its date and number formats accordingly (e.g. 1.234,56 means 1234.56).` : '';
  return (
    "You extract transactions from the raw text of a bank or credit-card statement. The text may be messy, " +
    "reflowed, or OCR'd with small errors." + loc + "\n\n" +
    "Return EVERY real transaction line as JSON. For each: date as 'YYYY-MM-DD' (use the booking/transaction date; " +
    "if the year is missing infer it from context), merchant (the payee/description, cleaned up), amount as a POSITIVE " +
    "number, and direction: 'out' for a purchase/charge/debit, 'in' for a payment/refund/credit.\n\n" +
    "IGNORE non-transaction lines: opening/closing balance, totals, subtotals, 'amount due', interest-rate lines, " +
    "headers, page numbers, and the statement's own summary. Do not invent transactions. If a line's amount or date is " +
    "unreadable, skip it.\n\n" +
    REDACTION_NOTE + "\n\n" +
    "Respond with STRICT JSON only, no prose or markdown:\n" +
    '{"transactions":[{"date":"2026-03-14","merchant":"Billa","amount":23.90,"direction":"out"}]}'
  );
}

const MODELS = { sonnet: 'claude-sonnet-5-5', haiku: 'claude-haiku-5-5' };
// USD per MTok — see supabase/functions/_shared for the model choice this mirrors
const PRICES = { sonnet: { in: 2, out: 10 }, haiku: { in: 1, out: 5 } };
const USD_EUR = 0.92;
const PROMPTS = {
  compact: (c) => parseStatementSystem(c),
  legacy: (c) => legacyStatementSystem(c),
};
const VARIANTS = ['sonnet/compact', 'haiku/compact', 'sonnet/legacy', 'haiku/legacy'];

const redactedText = readFileSync(redactedPath, 'utf8');
const expected = JSON.parse(readFileSync(expectedPath, 'utf8'));

// ── pack batches exactly as handleStatementFiles() does (web/app.html ~line 10820) ──
function packBatches(texts) {
  const batches = []; let cur = '';
  for (const t of texts) {
    if (cur && cur.length + t.length > 40000) { batches.push(cur); cur = ''; }
    cur += (cur ? '\n\n----- NEXT STATEMENT -----\n\n' : '') + t;
  }
  if (cur) batches.push(cur);
  return batches.map((b) => b.slice(0, 45000));
}
const batches = packBatches([redactedText]);

const dir = path.dirname(redactedPath);
const base = path.basename(redactedPath).replace(/\.redacted\.txt$/i, '').replace(/\.txt$/i, '');
const runsDir = path.join(dir, 'runs');
mkdirSync(runsDir, { recursive: true });

async function callBatch(model, system, content) {
  const t0 = Date.now();
  const resp = await fetch('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-api-key': KEY,
      'anthropic-version': '2023-06-01',
    },
    body: JSON.stringify({ model, max_tokens: 16000, output_config: { effort: 'medium' }, system, messages: [{ role: 'user', content }] }),
  });
  const data = await resp.json();
  return { data, latencyMs: Date.now() - t0 };
}

async function runVariant(variant) {
  const [modelKey, promptKey] = variant.split('/');
  const model = MODELS[modelKey];
  const cachePath = path.join(runsDir, `${base}.${modelKey}.${promptKey}.json`);
  let cached = null;
  if (!fresh && existsSync(cachePath)) cached = JSON.parse(readFileSync(cachePath, 'utf8'));

  let responses, latencyMs;
  if (cached) {
    ({ responses, latencyMs } = cached);
  } else {
    const system = PROMPTS[promptKey](country);
    const t0 = Date.now();
    const results = await Promise.all(batches.map((b) => callBatch(model, system, b)));
    latencyMs = Date.now() - t0;
    responses = results.map((r) => r.data);
    writeFileSync(cachePath, JSON.stringify({ variant, model, prompt: promptKey, country, timestamp: new Date().toISOString(), latencyMs, responses }, null, 2), 'utf8');
  }

  // ── normalise exactly as parse-statement/index.ts does ──
  let parsed = [];
  let inputTokens = 0, outputTokens = 0;
  for (const data of responses) {
    if (data.usage) { inputTokens += data.usage.input_tokens || 0; outputTokens += data.usage.output_tokens || 0; }
    const out = (data.content ?? []).map((b) => b.text ?? '').join('').trim();
    let obj;
    try { obj = JSON.parse(out.slice(out.indexOf('{'), out.lastIndexOf('}') + 1)); }
    catch { obj = {}; }
    const raw = (obj.rows ?? []).map(([date, merchant, amount, direction]) => ({ date, merchant, amount, direction }))
      .concat(obj.transactions ?? []);
    const batchTx = raw
      .map((t) => ({
        date: String(t.date ?? '').slice(0, 10),
        merchant: String(t.merchant ?? '').slice(0, 80),
        amount: Math.abs(Number(t.amount) || 0),
        direction: t.direction === 'in' ? 'in' : 'out',
      }))
      .filter((t) => t.amount > 0 && t.merchant && !/^\[[A-Z ]+\]$/.test(t.merchant.trim()));
    parsed = parsed.concat(batchTx);
  }

  const price = PRICES[modelKey];
  const costEUR = (inputTokens * price.in / 1e6 + outputTokens * price.out / 1e6) * USD_EUR;
  const score = scoreAgainst(expected, parsed);
  return { variant, parsed: parsed.length, inputTokens, outputTokens, costEUR, latencyMs, ...score };
}

// ── scoring ──
function normStr(s) { return String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, ''); }
function tokens(s) { return String(s || '').toLowerCase().split(/[^a-z0-9]+/).filter(Boolean); }
function jaccard(a, b) {
  const A = new Set(tokens(a)), B = new Set(tokens(b));
  if (!A.size && !B.size) return 1;
  let inter = 0; for (const x of A) if (B.has(x)) inter++;
  const uni = new Set([...A, ...B]).size;
  return uni ? inter / uni : 0;
}
function merchantOk(a, b) {
  const na = normStr(a), nb = normStr(b);
  if (!na || !nb) return false;
  if (na.includes(nb) || nb.includes(na)) return true;
  return jaccard(a, b) >= 0.4;
}
function dayDiff(d1, d2) {
  const a = Date.parse(`${d1}T00:00:00Z`), b = Date.parse(`${d2}T00:00:00Z`);
  if (Number.isNaN(a) || Number.isNaN(b)) return Infinity;
  return Math.round((a - b) / 86400000);
}
function greedyMatch(exp, par, expUsed, parUsed, predicate) {
  const pairs = [];
  for (let pi = 0; pi < par.length; pi++) {
    if (parUsed[pi]) continue;
    for (let ei = 0; ei < exp.length; ei++) {
      if (expUsed[ei]) continue;
      if (predicate(exp[ei], par[pi])) { expUsed[ei] = true; parUsed[pi] = true; pairs.push([ei, pi]); break; }
    }
  }
  return pairs;
}
function scoreAgainst(exp, par) {
  const expUsed = new Array(exp.length).fill(false);
  const parUsed = new Array(par.length).fill(false);
  const eps = 0.005;
  const exactPairs = greedyMatch(exp, par, expUsed, parUsed,
    (e, p) => e.date === p.date && Math.abs(e.amount - p.amount) < eps && e.direction === p.direction);
  const nearPairs = greedyMatch(exp, par, expUsed, parUsed,
    (e, p) => Math.abs(dayDiff(e.date, p.date)) === 1 && Math.abs(e.amount - p.amount) < eps && e.direction === p.direction);
  const allPairs = exactPairs.concat(nearPairs);
  const merchantOkCount = allPairs.filter(([ei, pi]) => merchantOk(exp[ei].merchant, par[pi].merchant)).length;
  const missed = exp.filter((_, ei) => !expUsed[ei]);
  const extra = par.filter((_, pi) => !parUsed[pi]);
  const precision = par.length ? exactPairs.length / par.length : 0;
  const recall = exp.length ? exactPairs.length / exp.length : 0;
  const f1 = precision + recall ? 2 * precision * recall / (precision + recall) : 0;
  return {
    expected: exp.length,
    matchedExact: exactPairs.length,
    matchedNear: nearPairs.length,
    precision, recall, f1,
    merchantOkPct: allPairs.length ? merchantOkCount / allPairs.length * 100 : 0,
    missed: missed.slice(0, 10),
    extra: extra.slice(0, 10),
  };
}

// ── run all four variants, build the report ──
const rows = [];
for (const v of VARIANTS) {
  console.log(`running ${v}...`);
  rows.push(await runVariant(v));
}

const money = (n) => `€${n.toFixed(4)}`;
const pct = (n) => `${n.toFixed(1)}%`;
const table = rows.map((r) => ({
  variant: r.variant, expected: r.expected, parsed: r.parsed,
  matchedExact: r.matchedExact, matchedNear: r.matchedNear,
  precision: pct(r.precision * 100), recall: pct(r.recall * 100), f1: r.f1.toFixed(3),
  merchantOk: pct(r.merchantOkPct), inputTokens: r.inputTokens, outputTokens: r.outputTokens,
  costEUR: money(r.costEUR), latencyMs: r.latencyMs,
}));
console.table(table);

const reportPath = path.join(runsDir, 'report.md');
const md = [];
md.push(`# parse-statement model comparison — ${base}`);
md.push('');
md.push(`country: ${country || '(none passed)'}  ·  batches: ${batches.length}`);
md.push('');
md.push('| variant | expected | parsed | matched exact | matched ±1d | precision | recall | F1 (exact) | merchant-ok % | in tok | out tok | cost EUR | latency ms |');
md.push('|---|---|---|---|---|---|---|---|---|---|---|---|---|');
for (const r of rows) {
  md.push(`| ${r.variant} | ${r.expected} | ${r.parsed} | ${r.matchedExact} | ${r.matchedNear} | ${pct(r.precision * 100)} | ${pct(r.recall * 100)} | ${r.f1.toFixed(3)} | ${pct(r.merchantOkPct)} | ${r.inputTokens} | ${r.outputTokens} | ${money(r.costEUR)} | ${r.latencyMs} |`);
}
md.push('');
for (const r of rows) {
  md.push(`## ${r.variant} — first 10 missed expected rows`);
  md.push('```json');
  md.push(JSON.stringify(r.missed, null, 2));
  md.push('```');
  md.push(`## ${r.variant} — first 10 extra parsed rows`);
  md.push('```json');
  md.push(JSON.stringify(r.extra, null, 2));
  md.push('```');
  md.push('');
}
writeFileSync(reportPath, md.join('\n') + '\n', 'utf8');
console.log(`\n-> ${reportPath}`);
