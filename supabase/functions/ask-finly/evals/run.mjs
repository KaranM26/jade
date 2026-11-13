// Release gate for ask-finly: asks every case with the production prompt and request shape,
// grades the replies, and writes every reply to a report you can read. Synthetic data only.
//
//   ANTHROPIC_API_KEY=sk-ant-... node supabase/functions/ask-finly/evals/run.mjs [--model sonnet|haiku|both|routed|all] [--only id,id] [--repeat 3]
//
// Exits 1 when any case fails on the model(s) run. Costs well under a dollar for one run of both.
// `routed` runs the real system: Haiku first (Sonnet for research-worded questions), and guard.ts settle() redoes a Haiku reply
// that drops or breaks its action block on Sonnet; its cost includes any escalation.
import { mkdirSync, writeFileSync } from "node:fs";
import { buildBody, CHEAP_MODEL, ASK_MODEL, langLineFor } from "../prompt.ts";
import { settle } from "../guard.ts";
import { routeFor } from "../route.ts";
import { cases } from "./cases.mjs";
import { grade } from "./grade.mjs";

const arg = (k, d) => { const i = process.argv.indexOf(`--${k}`); return i > 0 ? process.argv[i + 1] : d; };
const MODELS = { sonnet: "claude-sonnet-5-5", haiku: "claude-haiku-5-5" };
// USD per million tokens, list price read from platform.claude.com/docs/en/about-claude/pricing on 2026-11-02
const PRICE = {
  "claude-sonnet-5-5": { in: 2, out: 10, read: 0.10, write: 2.5 },
  "claude-haiku-5-5": { in: 0.10, out: 0.50, read: 0.01, write: 0.125 },
};
// "routed" = the production system: routeFor() picks the first model (Haiku unless research-worded), settle() redoes a fumbled Haiku reply on Sonnet.
const pick = arg("model", "both");
const models = pick === "both" ? Object.values(MODELS) : pick === "all" ? [...Object.values(MODELS), "routed"] : pick === "routed" ? ["routed"] : [MODELS[pick]];
if (!models[0]) { console.error(`--model must be sonnet, haiku, both, routed or all`); process.exit(2); }
const only = arg("only", "")?.split(",").filter(Boolean); const repeat = Number(arg("repeat", "1"));
const key = process.env.ANTHROPIC_API_KEY;
if (!key) { console.error("Set ANTHROPIC_API_KEY (the same key the edge function uses)."); process.exit(2); }
const todo = cases.filter((c) => !only.length || only.includes(c.id));

async function ask(model, c) {
  // research is off: the eval measures reasoning over the user's numbers, and web search bills $10 per 1,000
  const body = buildBody({ question: c.q, context: c.context, history: c.history ?? [], langLine: langLineFor(c.lang), withSearch: false, research: false, model });
  const t0 = Date.now();
  for (let attempt = 0; ; attempt++) {
    const r = await fetch("https://api.anthropic.com/v1/messages", { method: "POST", headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" }, body: JSON.stringify(body) });
    const d = await r.json();
    if ((r.status === 429 || r.status >= 500) && attempt < 3) { await new Promise((s) => setTimeout(s, 2000 * (attempt + 1))); continue; }
    if (d.error) throw new Error(`${c.id}: ${d.error.message}`);
    const text = (d.content ?? []).map((b) => b.text ?? "").join("\n").trim();
    const u = d.usage ?? {}, p = PRICE[model];
    const usd = ((u.input_tokens ?? 0) * p.in + (u.output_tokens ?? 0) * p.out + (u.cache_read_input_tokens ?? 0) * p.read + (u.cache_creation_input_tokens ?? 0) * p.write) / 1e6;
    return { text, stop: d.stop_reason, ms: Date.now() - t0, usd };
  }
}

async function askRouted(c) {
  const first = routeFor(c.q) === "haiku" ? CHEAP_MODEL : ASK_MODEL;
  const r1 = await ask(first, c);
  let extra = { usd: 0, ms: 0 };
  const s = await settle(r1.text, first !== ASK_MODEL, async () => { const r2 = await ask(ASK_MODEL, c); extra = r2; return r2.text; });
  return { text: s.text, stop: s.escalated ? "end_turn" : r1.stop, ms: r1.ms + extra.ms, usd: r1.usd + extra.usd, via: s.escalated ? "haiku→sonnet" : first === ASK_MODEL ? "sonnet" : "haiku" };
}

const results = [];
for (const model of models) {
  const jobs = todo.flatMap((c) => Array.from({ length: repeat }, (_, k) => ({ c, k })));
  // four at a time: quick, and gentle on rate limits
  for (let i = 0; i < jobs.length; i += 4) {
    await Promise.all(jobs.slice(i, i + 4).map(async ({ c, k }) => {
      const r = model === "routed" ? await askRouted(c) : await ask(model, c);
      const g = grade(c, r.text, r.stop);
      results.push({ model, c, k, ...r, ...g });
      process.stdout.write(g.pass ? "." : "F");
    }));
  }
  process.stdout.write(`  ${model}\n`);
}

const short = (m) => Object.keys(MODELS).find((k) => MODELS[k] === m) ?? m;
const rows = todo.map((c) => {
  const cell = (m) => { const rs = results.filter((r) => r.model === m && r.c.id === c.id); return rs.length ? `${rs.filter((r) => r.pass).length}/${rs.length}` : "-"; };
  return { c, cells: models.map(cell) };
});
const total = (m) => { const rs = results.filter((r) => r.model === m); return { pass: rs.filter((r) => r.pass).length, n: rs.length, usd: rs.reduce((a, r) => a + r.usd, 0), ms: rs.reduce((a, r) => a + r.ms, 0) / Math.max(rs.length, 1) }; };

let md = `# ask-finly eval, ${new Date().toISOString().slice(0, 16).replace("T", " ")} UTC\n\nRepeat ${repeat}. Synthetic data only. Cost at list price.\n\n`;
md += `| Case | Route | ${models.map(short).join(" | ")} |\n|---|---|${models.map(() => "---").join("|")}|\n`;
for (const r of rows) md += `| ${r.c.id} | ${r.c.route} | ${r.cells.join(" | ")} |\n`;
md += `\n| Model | Passed | Cost | Mean latency |\n|---|---|---|---|\n`;
for (const m of models) { const t = total(m); md += `| ${short(m)} | ${t.pass}/${t.n} | $${t.usd.toFixed(4)} | ${(t.ms / 1000).toFixed(1)} s |\n`; }
md += `\n## Every reply\n`;
for (const r of results.sort((a, b) => a.c.id.localeCompare(b.c.id) || a.model.localeCompare(b.model) || a.k - b.k)) {
  md += `\n### ${r.c.id} · ${short(r.model)}${r.via ? ` (${r.via})` : ""}${repeat > 1 ? ` #${r.k + 1}` : ""} · ${r.pass ? "PASS" : "FAIL"}\n\n**Q:** ${r.c.q}\n\n`;
  const failed = r.checks.filter((x) => !x.ok);
  if (failed.length) md += failed.map((x) => `- ✗ ${x.name}: ${x.note}`).join("\n") + "\n\n";
  md += "> " + r.text.replace(/\n/g, "\n> ") + "\n";
}
const dir = new URL("./results/", import.meta.url); mkdirSync(dir, { recursive: true });
const file = new URL(`${new Date().toISOString().replace(/[:.]/g, "-").slice(0, 19)}-${pick}.md`, dir);
writeFileSync(file, md);

for (const m of models) { const t = total(m); console.log(`${short(m).padEnd(7)} ${t.pass}/${t.n} passed  $${t.usd.toFixed(4)}  ${(t.ms / 1000).toFixed(1)} s mean`); }
for (const r of results.filter((r) => !r.pass)) console.log(`  ✗ ${short(r.model)} ${r.c.id}: ${r.checks.filter((x) => !x.ok).map((x) => `${x.name} (${x.note})`).join("; ")}`);
console.log(`report: ${file.pathname}`);
process.exit(results.every((r) => r.pass) ? 0 : 1);
