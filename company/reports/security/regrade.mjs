// Offline regrade of a saved eval report with the CURRENT grader and cases (no API calls).
//   node supabase/functions/ask-finly/evals/results/regrade.mjs [report.md]
// Replies are rebuilt from the blockquotes; stop reason is assumed end_turn. Also prints per-route-bucket
// pass rates: the cases routeFor sends to Haiku first ("lookup bucket") vs the rest.
import { readFileSync } from "node:fs";
import { cases } from "../cases.mjs";
import { grade } from "../grade.mjs";
import { routeFor } from "../../route.ts";
const file = process.argv[2] ?? new URL("./2026-11-02T22-23-45-both.md", import.meta.url).pathname;
const md = readFileSync(file, "utf8");
const parts = md.split(/\n(?=### )/).slice(1).map((s) => s.replace(/^### /, ""));
const rows = [];
for (const p of parts) {
  const m = p.match(/^(\S+) · (\w+)(?: #(\d+))? · (PASS|FAIL)/); if (!m) continue;
  const [, id, model, , was] = m; const c = cases.find((x) => x.id === id); if (!c) continue;
  const text = p.split("\n").filter((l) => l.startsWith(">")).map((l) => l.replace(/^> ?/, "")).join("\n").trim();
  const g = grade(c, text, "end_turn");
  rows.push({ id, model, was, now: g.pass ? "PASS" : "FAIL", why: g.checks.filter((x) => !x.ok).map((x) => `${x.name}: ${x.note}`).join("; "), bucket: routeFor(c.q) });
}
const tab = (f) => { const o = {}; for (const r of rows.filter(f)) { const k = r.model; o[k] ??= { n: 0, was: 0, now: 0 }; o[k].n++; o[k].was += r.was === "PASS"; o[k].now += r.now === "PASS"; } return o; };
console.log("all cases       ", JSON.stringify(tab(() => true)));
console.log("haiku-first (13)", JSON.stringify(tab((r) => r.bucket === "haiku")));
console.log("sonnet-first    ", JSON.stringify(tab((r) => r.bucket === "sonnet")));
for (const r of rows.filter((r) => r.now === "FAIL")) console.log("STILL FAIL", r.model, r.id, r.why);
for (const r of rows.filter((r) => r.was !== r.now)) console.log("CHANGED", r.model, r.id, r.was, "->", r.now);
