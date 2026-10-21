// W0 style inventory for web/app.html — run:  node scratchpad/audit_styles.mjs [--json]
//
// Static, no deps. Answers four questions so the cut list is a diff, not an opinion:
//   1. TOKENS   every --custom-property: where defined, how often read (CSS + JS/markup),
//               which are never read (dead) and which are read but never defined.
//   2. CLASSES  every .class in the stylesheet: is the name ever emitted by markup/JS?
//               Names built from a template prefix (`so-${id}`) are reported as
//               "dynamic", not dead — check those by hand.
//   3. LITERALS hardcoded colours inside rule bodies (not token definitions), grouped,
//               with the retired-indigo family called out.
//   4. MODES    how many rules/lines each mode layer costs (dark, glass, palettes).
import { readFileSync } from "fs";

const APP = process.env.APP || "web/app.html";
const src = readFileSync(APP, "utf8");
const s0 = src.indexOf("<style>") + 7, s1 = src.indexOf("</style>");
const css = src.slice(s0, s1).replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, " ")); // keep line numbers
const rest = src.slice(0, s0) + src.slice(s1); // markup + both scripts
const cssLine0 = src.slice(0, s0).split("\n").length; // file line of css offset 0
const lineOf = (i) => cssLine0 + css.slice(0, i).split("\n").length - 1;

// ── flatten rules: [{sel, body, at, line}] (one level of @media nesting is all the file uses)
const rules = [];
(function walk(text, base, at) {
  let i = 0;
  while (i < text.length) {
    const ob = text.indexOf("{", i); if (ob < 0) break;
    const head = text.slice(i, ob).trim();
    let d = 1, j = ob + 1;
    while (j < text.length && d) { if (text[j] === "{") d++; else if (text[j] === "}") d--; j++; }
    const body = text.slice(ob + 1, j - 1);
    if (head.startsWith("@media") || head.startsWith("@supports")) walk(body, base + ob + 1, head);
    else rules.push({ sel: head.replace(/\s+/g, " "), body, at, line: lineOf(base + ob) });
    i = j;
  }
})(css, 0, null);

// ── 1. tokens
const defs = {}, cssReads = {};
for (const r of rules) {
  for (const m of r.body.matchAll(/(--[\w-]+)\s*:/g)) (defs[m[1]] ||= []).push(r.sel + (r.at ? ` @ ${r.at}` : ""));
  for (const m of r.body.matchAll(/var\(\s*(--[\w-]+)/g)) cssReads[m[1]] = (cssReads[m[1]] || 0) + 1;
}
const jsReads = {};
for (const m of rest.matchAll(/(--[a-z][\w-]*)/g)) jsReads[m[1]] = (jsReads[m[1]] || 0) + 1;
const allTok = new Set([...Object.keys(defs), ...Object.keys(cssReads)]);
const tokens = [...allTok].sort().map((t) => ({
  t, defs: (defs[t] || []).length, cssReads: cssReads[t] || 0, jsReads: jsReads[t] || 0,
  // a token only read by OTHER token definitions that are themselves dead is still dead;
  // one pass of that is enough to surface the obvious chains
}));
// tokens read through a built name, e.g. cssVar('--sec-'+(i+1))
const dynTokPrefixes = [...rest.matchAll(/['"](--[\w-]+-)['"]\s*\+/g)].map((m) => m[1]);
const deadTok = tokens.filter((x) => x.defs && !x.cssReads && !x.jsReads && !dynTokPrefixes.some((p) => x.t.startsWith(p)));
// read but never declared in a rule: either set inline from JS (style="--a:…", setProperty),
// or a HOOK nothing sets any more — it always resolves to its var() fallback
const setFromJs = (t) => new RegExp(`(setProperty\\(['"]${t}['"]|${t}:)`).test(rest);
const undefTok = tokens.filter((x) => !x.defs && x.cssReads).map((x) => ({ ...x, js: setFromJs(x.t) }));

// ── 2. classes
const classSel = {};
for (const r of rules) for (const m of r.sel.matchAll(/\.(-?[_a-zA-Z][\w-]*)/g)) (classSel[m[1]] ||= []).push(r.line);
// template-literal prefixes: "foo-${", 'foo-'+x
const dynPrefixes = new Set([...rest.matchAll(/([a-z][\w-]*-)\$\{/g)].map((m) => m[1]).concat([...rest.matchAll(/['"]([a-z][\w-]*-)['"]\s*\+/g)].map((m) => m[1])));
const esc = (s) => s.replace(/[-]/g, "\\-");
const classes = Object.keys(classSel).sort().map((c) => {
  const used = new RegExp(`(^|[^\\w-])${esc(c)}($|[^\\w-])`).test(rest);
  const dyn = !used && [...dynPrefixes].some((p) => c.startsWith(p));
  return { c, rules: classSel[c].length, lines: classSel[c], status: used ? "used" : dyn ? "dynamic?" : "DEAD" };
});
const deadCls = classes.filter((x) => x.status === "DEAD"), dynCls = classes.filter((x) => x.status === "dynamic?");

// ── 3. colour literals in rule bodies, excluding custom-property definitions
const lit = {};
const LEGACY_INDIGO = /^(#6366F1|#4338CA|#818CF8|#4F46E5|rgba?\((99,\s*102,\s*241|129,\s*140,\s*248|67,\s*56,\s*202|55,\s*48,\s*163|40,\s*32,\s*193|84,\s*80,\s*140))/i;
for (const r of rules) {
  const body = r.body.replace(/--[\w-]+\s*:[^;]*;?/g, "");
  for (const m of body.matchAll(/#[0-9a-fA-F]{3,8}\b|rgba?\([^)]*\)/g)) {
    const k = m[0].replace(/\s+/g, "").replace(/rgba?\(([\d,]+?),?[\d.]*\)$/, (x) => x); // keep exact
    (lit[k] ||= []).push(r.line);
  }
}
const literals = Object.entries(lit).map(([k, ls]) => ({ k, n: ls.length, lines: ls, legacy: LEGACY_INDIGO.test(k) })).sort((a, b) => b.n - a.n);
const legacy = literals.filter((x) => x.legacy);

// ── 4. mode layers
const layer = (pred) => { const rs = rules.filter(pred); return { rules: rs.length, bytes: rs.reduce((a, r) => a + r.sel.length + r.body.length, 0) }; };
const modes = {
  total: layer(() => true),
  dark: layer((r) => /data-theme="dark"/.test(r.sel)),
  glass: layer((r) => /data-surface="glass"/.test(r.sel)),
  palettes: layer((r) => /data-palette=/.test(r.sel)),
  reducedTransparency: layer((r) => /reduced-transparency/.test(r.at || "")),
};

if (process.argv.includes("--json")) {
  console.log(JSON.stringify({ tokens, deadTok, undefTok, classes, literals, modes }, null, 1));
} else {
  const L = (x) => x.slice(0, 12).join(",") + (x.length > 12 ? "…" : "");
  console.log(`stylesheet: ${rules.length} rules, ${(css.length / 1024).toFixed(0)} KB (file lines ${cssLine0}–${src.slice(0, s1).split("\n").length})`);
  console.log(`\nMODES`); for (const [k, v] of Object.entries(modes)) console.log(`  ${k.padEnd(20)} ${String(v.rules).padStart(4)} rules  ${(v.bytes / 1024).toFixed(1).padStart(5)} KB`);
  console.log(`\nTOKENS  ${tokens.length} total · ${deadTok.length} defined-never-read · ${undefTok.filter((x) => !x.js).length} hooks never set`);
  for (const x of deadTok) console.log(`  DEAD   ${x.t.padEnd(22)} defined in ${defs[x.t].length} block(s)`);
  for (const x of undefTok.filter((x) => !x.js)) console.log(`  HOOK   ${x.t.padEnd(22)} read ${x.cssReads}×, never set — always its fallback`);
  console.log(`  (${undefTok.filter((x) => x.js).map((x) => x.t).join(" ")} are set inline from JS — fine)`);
  console.log(`\nCLASSES  ${classes.length} in CSS · ${deadCls.length} never emitted · ${dynCls.length} maybe built from a prefix`);
  for (const x of deadCls) console.log(`  DEAD   .${x.c.padEnd(26)} ${x.rules} rule(s) @ ${L(x.lines)}`);
  for (const x of dynCls) console.log(`  DYN?   .${x.c.padEnd(26)} ${x.rules} rule(s) @ ${L(x.lines)}`);
  console.log(`\nCOLOUR LITERALS in rule bodies: ${literals.reduce((a, x) => a + x.n, 0)} uses of ${literals.length} distinct values`);
  console.log(`  retired-indigo family: ${legacy.reduce((a, x) => a + x.n, 0)} uses`);
  for (const x of legacy) console.log(`  INDIGO ${x.k.padEnd(28)} ×${x.n} @ ${L(x.lines)}`);
  console.log(`  top 15 other literals:`);
  for (const x of literals.filter((x) => !x.legacy).slice(0, 15)) console.log(`         ${x.k.padEnd(28)} ×${x.n}`);
}
