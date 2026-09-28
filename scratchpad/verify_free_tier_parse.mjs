#!/usr/bin/env node
// Verifies the free-tier launch-cost work: parse-statement batching (one gate
// call per import, not per batch) + Haiku on free tier, ask-finly's research
// gating (free tier never pays the web-search fee), and categorize's model
// split. Run from the repo root:
//   node scratchpad/verify_free_tier_parse.mjs
//
// Optional path overrides let the mutation section (H, below) point every check
// at a temp copy without ever touching the working tree — same convention as
// scratchpad/verify_redaction.mjs:
//   node scratchpad/verify_free_tier_parse.mjs [parse-statement.ts] [app.html] [ask-finly.ts]
import { readFileSync } from 'node:fs';
import { execSync } from 'node:child_process';
import vm from 'node:vm';

const PS_PATH  = process.argv[2] || 'supabase/functions/parse-statement/index.ts';
const APP_PATH = process.argv[3] || 'web/app.html';
const ASK_PATH = process.argv[4] || 'supabase/functions/ask-finly/index.ts';

let fail = 0;
const ok  = (m) => console.log(`  \x1b[32m✔\x1b[0m ${m}`);
const bad = (m) => { console.log(`  \x1b[31m✘\x1b[0m ${m}`); fail++; };

const ps  = readFileSync(PS_PATH, 'utf8');
const app = readFileSync(APP_PATH, 'utf8');
const ask = readFileSync(ASK_PATH, 'utf8');
const cat = readFileSync('supabase/functions/categorize/index.ts', 'utf8');

function grabFunctionBody(src, startRe) {
  const m = src.match(startRe);
  if (!m) return null;
  const start = m.index;
  let depth = 0, i = start, seenOpen = false;
  for (; i < src.length; i++) {
    if (src[i] === '{') { depth++; seenOpen = true; }
    else if (src[i] === '}') { depth--; if (seenOpen && depth === 0) { i++; break; } }
  }
  return src.slice(start, i);
}

// ════════════════════════════════════════════════════════════════════════════
// A — parse-statement: static checks
// ════════════════════════════════════════════════════════════════════════════
function checkA(ps) {
  console.log('\nA — parse-statement/index.ts');
  // count actual OCCURRENCES of "gate(" (not lines — a duplicated call on the same
  // line as the original must still be caught), then use character offsets (not
  // line numbers) to check it precedes the first fetch(.
  const gateCalls = [...ps.matchAll(/\bgate\(/g)];   // "gate(" is not a substring of "gateDenial("
  const fetchCalls = [...ps.matchAll(/\bfetch\(/g)];
  const lineOf = (idx) => ps.slice(0, idx).split('\n').length;
  gateCalls.length === 1
    ? ok(`exactly one gate( call, at line ${lineOf(gateCalls[0].index)}`)
    : bad(`expected exactly one gate( call, found ${gateCalls.length} at lines ${gateCalls.map((m) => lineOf(m.index)).join(', ')}`);
  if (gateCalls.length >= 1 && fetchCalls.length >= 1) {
    gateCalls[0].index < fetchCalls[0].index
      ? ok(`gate( at line ${lineOf(gateCalls[0].index)} precedes the first fetch( at line ${lineOf(fetchCalls[0].index)} — gated before any model call`)
      : bad(`gate( at line ${lineOf(gateCalls[0].index)} does NOT precede the first fetch( at line ${lineOf(fetchCalls[0].index)}`);
  } else {
    bad('could not compare gate( / fetch( ordering — one of the two was not found at all');
  }

  /const\s*\{\s*text,\s*texts,\s*country\s*\}\s*=\s*await\s*req\.json\(\)/.test(ps)
    ? ok('`texts` (and legacy `text`) destructured from the request body')
    : bad('`texts` is not destructured from req.json() as expected');

  /\.slice\(0,\s*4\)/.test(ps)
    ? ok('batch list capped with .slice(0, 4)')
    : bad('no .slice(0, 4) cap found — an import could submit unbounded batches');

  /45000/.test(ps)
    ? ok('45,000-char per-batch slice present')
    : bad('no 45000-char slice found');

  /g\.tier\s*===\s*"free"\s*\?\s*"claude-haiku-4-5"\s*:\s*"claude-sonnet-5"/.test(ps)
    ? ok('model ternary picks claude-haiku-4-5 on free tier, claude-sonnet-5 otherwise')
    : bad('model ternary on g.tier not found in the expected shape');

  /import\s*\{\s*parseStatementSystem\s*\}\s*from\s*"\.\.\/_shared\/parse_prompt\.ts"/.test(ps)
    ? ok('parseStatementSystem imported from ../_shared/parse_prompt.ts')
    : bad('parseStatementSystem is not imported from ../_shared/parse_prompt.ts');

  /system:\s*parseStatementSystem\(country\)/.test(ps)
    ? ok('parseStatementSystem(country) is used as the `system` field of the request body')
    : bad('parseStatementSystem(country) is not wired as `system`');

  /Promise\.all\(/.test(ps)
    ? ok('Promise.all present — batches run concurrently')
    : bad('no Promise.all found — batches may run serially (or not at all)');

  (/parsed\.rows/.test(ps) && /parsed\.transactions/.test(ps))
    ? ok('both parsed.rows (current shape) and parsed.transactions (legacy shape) are referenced')
    : bad(`missing a normalisation path — parsed.rows: ${/parsed\.rows/.test(ps)}, parsed.transactions: ${/parsed\.transactions/.test(ps)}`);

  ps.includes(String.raw`/^\[[A-Z ]+\]$/`)
    ? ok('placeholder filter regex /^\\[[A-Z ]+\\]$/ present')
    : bad('the /^\\[[A-Z ]+\\]$/ placeholder filter is missing');

  /logUsage\("parse-statement"/.test(ps)
    ? ok('logUsage("parse-statement" ...) present')
    : bad('logUsage("parse-statement" ...) not found');

  /You extract transactions/.test(ps)
    ? bad('inline "You extract transactions" prompt string still present in index.ts — should live only in parse_prompt.ts')
    : ok('no inline "You extract transactions" string remains in index.ts');
}

// ════════════════════════════════════════════════════════════════════════════
// B — _shared/parse_prompt.ts, executed via Node's native TS stripping
// ════════════════════════════════════════════════════════════════════════════
async function checkB() {
  console.log('\nB — _shared/parse_prompt.ts (executed via dynamic import)');
  try {
    const mod = await import(new URL('../supabase/functions/_shared/parse_prompt.ts', import.meta.url));
    const withCountry = mod.parseStatementSystem('Austria');
    const withoutCountry = mod.parseStatementSystem(null);
    const redactTs = readFileSync('supabase/functions/_shared/redact.ts', 'utf8');
    const noteMod = await import(new URL('../supabase/functions/_shared/redact.ts', import.meta.url));
    const note = noteMod.REDACTION_NOTE;

    /the statement is from austria/i.test(withCountry)
      ? ok('parseStatementSystem("Austria") contains the country-specific sentence')
      : bad('parseStatementSystem("Austria") is missing the country sentence');

    withCountry.includes('"rows"')
      ? ok('parseStatementSystem output references the compact "rows" shape')
      : bad('parseStatementSystem output does not mention "rows"');

    (note && withCountry.includes(note))
      ? ok('parseStatementSystem(country) includes REDACTION_NOTE verbatim (imported from redact.ts, not duplicated)')
      : bad('parseStatementSystem(country) does not include REDACTION_NOTE verbatim');

    /statement is from/i.test(withoutCountry)
      ? bad('parseStatementSystem(null) still contains a "statement is from" sentence')
      : ok('parseStatementSystem(null) contains no "statement is from" sentence');
  } catch (e) {
    bad(`could not import parse_prompt.ts via Node: ${e.message}`);
  }
}

// ════════════════════════════════════════════════════════════════════════════
// C — web/app.html: handleStatementFiles + the demo shim, EXECUTED
// ════════════════════════════════════════════════════════════════════════════
async function checkC(app) {
  console.log('\nC — web/app.html');

  const hsf = grabFunctionBody(app, /async function handleStatementFiles\(files\)\{/);
  if (!hsf) {
    bad('could not isolate the handleStatementFiles function body');
  } else {
    const invokeCalls = [...hsf.matchAll(/invoke\('parse-statement'/g)];
    invokeCalls.length === 1
      ? ok("exactly one invoke('parse-statement' call inside handleStatementFiles")
      : bad(`expected exactly one invoke('parse-statement' call, found ${invokeCalls.length}`);
    if (invokeCalls.length >= 1) {
      const afterCall = hsf.slice(invokeCalls[0].index, invokeCalls[0].index + 200);
      /texts:/.test(afterCall)
        ? ok('the invoke body literal contains texts:')
        : bad('the invoke body literal does not contain texts: nearby');
    }
    /batch \$\{b\+1\}/.test(hsf)
      ? bad('the old per-batch status string `batch ${b+1}` still remains')
      : ok('no `batch ${b+1}` status string remains');
    /for\(let b=0;b<batches\.length/.test(hsf)
      ? bad('the old per-batch for(let b=0;b<batches.length loop still remains')
      : ok('no for(let b=0;b<batches.length loop remains');
    /batches\.length>4/.test(hsf)
      ? ok('batches.length>4 guard present')
      : bad('batches.length>4 guard missing');
    /data\.gate/.test(hsf)
      ? ok('data.gate handling present')
      : bad('data.gate handling missing');
    /openPaywall\('parse'\)/.test(hsf)
      ? ok("openPaywall('parse') present")
      : bad("openPaywall('parse') missing");
    /gateMsg\(/.test(hsf)
      ? ok('gateMsg( present')
      : bad('gateMsg( missing');
  }

  const demoSb = grabFunctionBody(app, /function makeDemoSb\(\)\{/);
  if (!demoSb) {
    bad('could not isolate the makeDemoSb function body');
    return;
  }
  const idxCase = demoSb.indexOf("name==='parse-statement'");
  const idxDefault = demoSb.indexOf('return{data:{balances:[]}');
  idxCase !== -1
    ? ok(`"name==='parse-statement'" occurs inside makeDemoSb (offset ${idxCase})`)
    : bad(`"name==='parse-statement'" NOT found inside makeDemoSb`);
  idxDefault !== -1
    ? ok('default {balances:[]} return found inside makeDemoSb')
    : bad('default {balances:[]} return NOT found inside makeDemoSb');
  if (idxCase !== -1 && idxDefault !== -1) {
    idxCase < idxDefault
      ? ok('the parse-statement case sits BEFORE the default {balances:[]} fallback')
      : bad('the parse-statement case sits AFTER the default fallback — it would never be reached');
  }

  console.log("\nC (executed) — makeDemoSb().functions.invoke('parse-statement', ...)");
  try {
    const demoSeriesSrc = grabFunctionBody(app, /function demoSeries\(seed,last\)\{/);
    if (!demoSeriesSrc) throw new Error('could not extract demoSeries source (a dependency of makeDemoSb)');
    const src = [
      'const APP_NAME = "Jade";',
      demoSeriesSrc,
      demoSb,
      'globalThis.__makeDemoSb = makeDemoSb;',
    ].join('\n');
    const ctx = vm.createContext({ console, Date, Math, JSON, crypto, String, Array, Object, Number });
    vm.runInContext(src, ctx);
    const sb = ctx.__makeDemoSb();
    const { data, error } = await sb.functions.invoke('parse-statement', { body: {} });
    const tx = (data && data.transactions) || [];
    error == null
      ? ok('invoke resolved with no error')
      : bad(`invoke resolved with an error: ${JSON.stringify(error)}`);
    tx.length === 6
      ? ok('invoke returned 6 transactions')
      : bad(`invoke returned ${tx.length} transactions, expected 6`);
    const outCount = tx.filter((t) => t.direction === 'out').length;
    const inCount = tx.filter((t) => t.direction === 'in').length;
    (outCount === 5 && inCount === 1)
      ? ok(`5 'out' / 1 'in' as expected (got ${outCount} out, ${inCount} in)`)
      : bad(`expected 5 out / 1 in, got ${outCount} out / ${inCount} in`);
    const today = new Date().toISOString().slice(0, 10);
    const allIsoAndPast = tx.every((t) => /^\d{4}-\d{2}-\d{2}$/.test(t.date) && t.date <= today);
    allIsoAndPast
      ? ok(`all dates are ISO-formatted and ≤ today (${today})`)
      : bad(`some date is not ISO or is in the future: ${JSON.stringify(tx.map((t) => t.date))}`);
    console.log('  (branch executed by lifting makeDemoSb via vm, same technique as verify_redaction.mjs — headless Chrome was not needed)');
  } catch (e) {
    bad(`could not execute the demo shim in a lifted vm context: ${e.message}`);
  }
}

// ════════════════════════════════════════════════════════════════════════════
// D — ask-finly/index.ts
// ════════════════════════════════════════════════════════════════════════════
function checkD(ask) {
  console.log('\nD — ask-finly/index.ts');

  /const research = wantsResearch && g\.tier !== "free";/.test(ask)
    ? ok('`const research = wantsResearch && g.tier !== "free";` present')
    : bad('research gating line not found in the expected shape');

  const stale = [...ask.matchAll(/callAnthropic\(wantsResearch\)/g)];
  stale.length === 0
    ? ok('zero occurrences of callAnthropic(wantsResearch)')
    : bad(`found ${stale.length} occurrence(s) of callAnthropic(wantsResearch) — should be callAnthropic(research)`);

  /data\.error\s*&&\s*research\s*&&/.test(ask)
    ? ok('the tool-rejection retry condition checks `research` (not `wantsResearch`)')
    : bad('the retry condition does not reference `research`');

  /logUsage\(research \? "ask-finly:research" : "ask-finly:chat", data\)/.test(ask)
    ? ok('logUsage label uses `research`')
    : bad('logUsage label does not reference `research` in the expected shape');

  /max_tokens:\s*research\s*\?\s*3000\s*:\s*2000/.test(ask)
    ? ok('max_tokens ternary uses `research`')
    : bad('max_tokens ternary does not reference `research`');

  let headAsk = null;
  try { headAsk = execSync('git show HEAD:supabase/functions/ask-finly/index.ts', { encoding: 'utf8' }); }
  catch (e) { /* leave null */ }

  if (headAsk == null) {
    bad('could not read HEAD:supabase/functions/ask-finly/index.ts for the system-block diff check');
  } else {
    const extractSystemBlock = (s) => {
      const m = s.match(/system:\s*\[([\s\S]*?)\n\s*\],/);
      return m ? m[1] : null;
    };
    const cur = extractSystemBlock(ask);
    const head = extractSystemBlock(headAsk);
    if (cur == null || head == null) {
      bad('could not extract the `system: [ ... ],` block from one of the two versions');
    } else {
      cur === head
        ? ok('the `system: [ ... ],` block is byte-identical to HEAD')
        : bad('the `system: [ ... ],` block DIFFERS from HEAD — the prompt/cache-control shape changed');
    }
  }
}

// ════════════════════════════════════════════════════════════════════════════
// E — categorize/index.ts
// ════════════════════════════════════════════════════════════════════════════
function checkE(cat) {
  console.log('\nE — categorize/index.ts');

  /model:\s*g\.tier\s*===\s*"free"\s*\?\s*"claude-haiku-4-5"\s*:\s*"claude-sonnet-5"/.test(cat)
    ? ok('model ternary on g.tier present')
    : bad('model ternary on g.tier not found in categorize/index.ts');

  /import\s*\{\s*logUsage\s*\}\s*from\s*"\.\.\/_shared\/usage\.ts"/.test(cat)
    ? ok('logUsage imported from ../_shared/usage.ts')
    : bad('logUsage import not found');

  /logUsage\("categorize",\s*data\)/.test(cat)
    ? ok('logUsage("categorize", data) called')
    : bad('logUsage("categorize", data) call not found');
}

// ════════════════════════════════════════════════════════════════════════════
// run A–E against the paths given on argv (working tree by default, or a
// mutation's temp copy when invoked from section H below)
// ════════════════════════════════════════════════════════════════════════════
checkA(ps);
await checkB();
await checkC(app);
checkD(ask);
checkE(cat);

console.log(fail ? `\n\x1b[31m${fail} check(s) failed (A–E)\x1b[0m\n` : '\n\x1b[32mA–E all green\x1b[0m\n');

// If this run was itself invoked with overridden paths (i.e. we ARE the mutation
// harness's subprocess), stop here — F/G/H below only make sense against the
// real working tree.
if (process.argv[2]) {
  process.exit(fail ? 1 : 0);
}

// ════════════════════════════════════════════════════════════════════════════
// F — existing gates still pass
// ════════════════════════════════════════════════════════════════════════════
console.log('F — existing gates (verify_edge_ai_cost.mjs, verify_redaction.mjs)');
for (const gate of ['scratchpad/verify_edge_ai_cost.mjs', 'scratchpad/verify_redaction.mjs']) {
  try {
    const out = execSync(`node ${gate}`, { encoding: 'utf8' });
    const lastLine = out.trim().split('\n').filter(Boolean).pop();
    /all (green|checks passed)/.test(out)
      ? ok(`${gate}: ${lastLine}`)
      : bad(`${gate} ran but did not report all-clear: ${lastLine}`);
  } catch (e) {
    bad(`${gate} FAILED (exit ${e.status}):\n${(e.stdout || '').trim().split('\n').slice(-5).join('\n')}`);
  }
}

// ════════════════════════════════════════════════════════════════════════════
// G — type check, best effort
// ════════════════════════════════════════════════════════════════════════════
console.log('\nG — deno type check');
const TARGETS = 'supabase/functions/parse-statement/index.ts supabase/functions/ask-finly/index.ts supabase/functions/categorize/index.ts';
function haveDeno() {
  try { execSync('deno --version', { stdio: 'ignore' }); return true; } catch { return false; }
}
if (haveDeno()) {
  try {
    execSync(`deno check ${TARGETS}`, { encoding: 'utf8', stdio: 'pipe' });
    ok('deno check passed on all three edge functions');
  } catch (e) {
    bad(`deno check FAILED:\n${(e.stdout || '').toString()}\n${(e.stderr || '').toString()}`);
  }
} else {
  console.log('  deno not installed — trying `npx --yes deno@2 check` ONCE with a 3-minute timeout');
  try {
    execSync(`npx --yes deno@2 check ${TARGETS}`, { encoding: 'utf8', stdio: 'pipe', timeout: 180000 });
    ok('npx deno@2 check passed on all three edge functions');
  } catch (e) {
    const stderr = (e.stderr || '').toString();
    // distinguish "our code has a type error" from "this sandbox can't auto-install
    // npm deps for jsr:@supabase/supabase-js" — the latter reproduces on unmodified
    // HEAD too, so it is an environment limitation, not a finding about the diff.
    const isDepResolution = /Could not find a matching package for 'npm:/.test(stderr);
    if (isDepResolution) {
      console.log(`  \x1b[33m⚠\x1b[0m G SKIPPED — npx deno@2 cannot resolve the npm: deps behind jsr:@supabase/supabase-js in this sandbox (no auto-install); reproduces identically on an unmodified HEAD copy of parse-statement/index.ts, so it is an environment limitation, not a diff defect:\n    ${stderr.trim().split('\n')[0]}`);
    } else {
      bad(`npx deno@2 check FAILED:\n${(e.stdout || '').toString()}\n${stderr}`);
    }
  }
}

console.log(fail ? `\n\x1b[31m${fail} check(s) failed (A-G)\x1b[0m\n` : '\n\x1b[32mA-G all green\x1b[0m\n');

// ════════════════════════════════════════════════════════════════════════════
// H — mutations: each must make this script fail, then leave no trace on the
// working tree. Every mutant is written to a scratch copy and this script is
// re-invoked against it with the two untouched files passed unchanged.
// ════════════════════════════════════════════════════════════════════════════
console.log('H — mutation: each of these must break at least one check above');
import { writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const SCRATCH_ROOT = process.env.CLAUDE_SCRATCHPAD || tmpdir();
const mutDir = mkdtempSync(join(SCRATCH_ROOT, 'verify_free_tier_parse-mut-'));

function runAgainst(psOverride, appOverride, askOverride) {
  try {
    execSync(`node scratchpad/verify_free_tier_parse.mjs "${psOverride}" "${appOverride}" "${askOverride}"`,
      { encoding: 'utf8', stdio: 'pipe' });
    return { failed: false, out: '' };
  } catch (e) {
    return { failed: true, out: (e.stdout || '') + (e.stderr || '') };
  }
}

const MUTANTS = [
  {
    name: '1. duplicate the gate( call in parse-statement',
    apply: () => {
      const mutated = ps.replace(
        'const g = await gate(db, user.id, "parse");',
        'const g = await gate(db, user.id, "parse"); const g2 = await gate(db, user.id, "parse");'
      );
      if (mutated === ps) throw new Error('pattern to duplicate not found');
      const p = join(mutDir, 'parse-statement.mut1.ts');
      writeFileSync(p, mutated);
      return runAgainst(p, APP_PATH, ASK_PATH);
    },
  },
  {
    name: '2. flatten the model ternary to a bare "claude-sonnet-5" (parse-statement)',
    apply: () => {
      const mutated = ps.replace(
        'const model = g.tier === "free" ? "claude-haiku-4-5" : "claude-sonnet-5";',
        'const model = "claude-sonnet-5";'
      );
      if (mutated === ps) throw new Error('pattern to flatten not found');
      const p = join(mutDir, 'parse-statement.mut2.ts');
      writeFileSync(p, mutated);
      return runAgainst(p, APP_PATH, ASK_PATH);
    },
  },
  {
    name: "3. restore a second invoke('parse-statement' inside handleStatementFiles (app.html)",
    apply: () => {
      const marker = "const{data,error}=await sb.functions.invoke('parse-statement',{body:{texts:batches.map(b=>b.slice(0,45000)),country:countryName}});";
      if (!app.includes(marker)) throw new Error('invoke call site not found to duplicate');
      const mutated = app.replace(marker, marker + "\n    await sb.functions.invoke('parse-statement',{body:{texts:[],country:countryName}});");
      const p = join(mutDir, 'app.mut3.html');
      writeFileSync(p, mutated);
      return runAgainst(PS_PATH, p, ASK_PATH);
    },
  },
  {
    name: '4. revert callAnthropic(research) to callAnthropic(wantsResearch) (ask-finly)',
    apply: () => {
      const mutated = ask.replace('let resp = await callAnthropic(research);', 'let resp = await callAnthropic(wantsResearch);');
      if (mutated === ask) throw new Error('call site not found to revert');
      const p = join(mutDir, 'ask-finly.mut4.ts');
      writeFileSync(p, mutated);
      return runAgainst(PS_PATH, APP_PATH, p);
    },
  },
];

let mutFail = 0;
for (const m of MUTANTS) {
  try {
    const { failed, out } = m.apply();
    if (failed) {
      ok(`${m.name} — the gate script FAILED as expected`);
    } else {
      bad(`${m.name} — the gate script STILL PASSED — no check noticed this mutant`);
      mutFail++;
    }
  } catch (e) {
    bad(`${m.name} — could not apply/run this mutant: ${e.message}`);
    mutFail++;
  }
}
rmSync(mutDir, { recursive: true, force: true });

console.log(mutFail ? `\n\x1b[31m${mutFail} mutation(s) were not caught\x1b[0m\n` : '\n\x1b[32mall mutations caught\x1b[0m\n');

const totalFail = fail + mutFail;
console.log(totalFail ? `\n\x1b[31m${totalFail} total failure(s) (A-H)\x1b[0m\n` : '\n\x1b[32mA-H all green\x1b[0m\n');
process.exit(totalFail ? 1 : 0);
