#!/usr/bin/env node
// Verifies the AI cost work on the edge functions — run from the repo root:
//   node scratchpad/verify_edge_ai_cost.mjs
//
// Everything here fails SILENTLY in production, which is why it is asserted:
// a broken prompt cache returns correct answers at full price with no error,
// and an unpriced web search bills correctly while the cost model stays wrong.
import { readFileSync } from 'node:fs';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };

const ask   = readFileSync('supabase/functions/ask-finly/index.ts', 'utf8');
const pulse = readFileSync('supabase/functions/analyze-portfolio/index.ts', 'utf8');
const usage = readFileSync('supabase/functions/_shared/usage.ts', 'utf8');
const model = readFileSync('scratchpad/model_unit_economics.py', 'utf8');

// ── 1. the cached prefix is actually cacheable ──────────────────────────────
console.log('\nprompt caching (ask-finly)');

const promptBlock = ask.match(/const SYSTEM_PROMPT =([\s\S]*?);\n\n/);
if (!promptBlock) bad('could not find the SYSTEM_PROMPT constant');
else {
  const body = promptBlock[1];
  // A template interpolation anywhere in the cached block makes the prefix
  // per-request and silently costs ~90% of the saving.
  /\$\{/.test(body)
    ? bad('SYSTEM_PROMPT contains ${...} interpolation — the prefix varies, so it cannot cache')
    : ok('SYSTEM_PROMPT has no interpolation (byte-identical across users)');

  // Sonnet 5 will not cache a prefix under 1024 tokens. ~3.7 chars/token is the
  // rough English ratio; assert with margin rather than pretending precision.
  const chars = body.length;
  const est = Math.round(chars / 3.7);
  est > 1400
    ? ok(`SYSTEM_PROMPT ≈ ${est} tokens — clears Sonnet 5's 1024-token cacheable minimum`)
    : bad(`SYSTEM_PROMPT ≈ ${est} tokens — too close to the 1024 minimum; it may silently not cache`);
}

/cache_control:\s*\{\s*type:\s*"ephemeral"\s*\}/.test(ask)
  ? ok('cache_control breakpoint is set')
  : bad('no cache_control — nothing is being cached');

// langLine must come AFTER the cached block. If it is prepended (the original
// shape) the one volatile string sits at the front of the prefix and nothing caches.
const sysArr = ask.match(/system:\s*\[([\s\S]*?)\n\s*\],/);
if (!sysArr) bad('system is not an array of blocks — cache_control cannot be placed');
else {
  const idxPrompt = sysArr[1].indexOf('SYSTEM_PROMPT');
  const idxLang   = sysArr[1].indexOf('langLine');
  if (idxPrompt === -1) bad('the cached block does not reference SYSTEM_PROMPT');
  else if (idxLang !== -1 && idxLang < idxPrompt)
    bad('langLine precedes the cached block — this is the exact shape that broke caching before');
  else ok('per-language text sits after the cached block');
}

// ── 2. web search is priced and current ─────────────────────────────────────
console.log('\nweb search');

const oldTool = [...(ask + pulse).matchAll(/web_search_(\d{8})/g)].map((m) => m[1]);
oldTool.length && oldTool.every((v) => v === '20260209')
  ? ok(`both functions use web_search_20260209 (dynamic filtering): ${oldTool.length} site(s)`)
  : bad(`stale web_search version(s) found: ${[...new Set(oldTool)].join(', ') || 'none at all'}`);

// _20260209 runs code execution internally; declaring it again confuses the model.
// Match an actual tool declaration, not the word in a comment explaining this rule.
const stripComments = (s) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/.*$/gm, '');
/type:\s*"code_execution/.test(stripComments(ask) + stripComments(pulse))
  ? bad('code_execution is declared alongside web search — remove it, the search tool runs its own')
  : ok('code_execution is not separately declared');

// analyze-portfolio used to always spend its maximum 4 searches.
/max_uses:\s*Math\.min\(/.test(pulse)
  ? ok('analyze-portfolio scales max_uses to portfolio size')
  : bad('analyze-portfolio has a fixed max_uses — small portfolios overspend on search');

// ── 3. the cost model accounts for search ───────────────────────────────────
console.log('\ncost model');

/SEARCH_USD\s*=\s*10\.0\s*\/\s*1000/.test(model)
  ? ok('SEARCH_USD is $10 per 1,000 searches')
  : bad('SEARCH_USD is missing or wrong — token-only pricing understates every searching call');

/UNIT\["chat"\]\s*\+=/.test(model) && /for _k, _n in SEARCHES/.test(model)
  ? ok('search fees are folded into per-call unit costs')
  : bad('SEARCHES is defined but never added to UNIT — the numbers would not change');

/UNIT\["chat_h"\]\s*\+=/.test(model)
  ? ok('the Haiku scenario keeps the search fee (a cheaper model does not search less)')
  : bad('the Haiku scenario drops the search fee, making that column look better than it is');

// ── 4. usage is observable ──────────────────────────────────────────────────
console.log('\nobservability');

const calls = [...(ask + pulse).matchAll(/logUsage\(/g)].length;
calls >= 3
  ? ok(`logUsage called ${calls}× (chat, research, continuation, portfolio)`)
  : bad(`logUsage called only ${calls}× — some billed calls are unmeasured`);

/web_search_requests/.test(usage)
  ? ok('the log line carries the search count')
  : bad('the log line omits search count — the missing cost stays missing');

/cache_read_input_tokens/.test(usage)
  ? ok('the log line carries cache reads (how you prove caching works)')
  : bad('the log line omits cache reads — caching cannot be verified');

// The log must never carry user data; it goes to Supabase logs, not the encrypted store.
const FORBIDDEN = ['question', 'context', 'answer', 'text', 'merchant', 'user.id', 'user_id', 'holdings'];
const logLine = usage.match(/console\.log\("JADE_USAGE[\s\S]*?\}\)\);/)?.[0] ?? '';
const leak = FORBIDDEN.filter((f) => logLine.includes(f));
leak.length
  ? bad(`the log line may carry user data: ${leak.join(', ')}`)
  : ok('the log line is counts and model names only');

console.log(fail ? `\n\x1b[31m${fail} check(s) failed\x1b[0m\n` : '\n\x1b[32mall checks passed\x1b[0m\n');
process.exit(fail ? 1 : 0);
