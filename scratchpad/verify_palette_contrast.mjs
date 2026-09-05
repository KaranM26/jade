// Palette contrast gate for web/app.html — run:  node scratchpad/verify_palette_contrast.mjs
//
// Reads the SHIPPED light-mode tokens straight out of the stylesheet (no hardcoded
// copy to drift from it) and checks every pair that has a legibility bar.
// Exit 1 on any fail.
//
// Why these bars:
//   forest/bg 4.5      accent text on the page
//   forest-2/white 4.5 icons + active states on a card; used at text weight
//   forest-3/white 3.0 chart marks (rails, gradient ends) — the WCAG non-text bar
//   hero vs page 1.30  the hero card must SEPARATE from the page behind it.
//                      This is the one that was broken in every palette (1.11–1.21)
//                      and is what "the palettes need more contrast" actually meant.
//   ink on hero 7.0    the deepened wash must not cost figure legibility
//   pop pair 4.5       pop-deep is text on pop-soft
import { readFileSync } from "fs";

const APP = process.env.APP || "web/app.html";
const src = readFileSync(APP, "utf8");

// ── WCAG contrast, inlined so this script has no external dependency ──
const hex2srgb = (h) => { h = h.trim().replace("#", ""); return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16) / 255); };
const s2lin = (c) => c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
const relLum = (h) => { const [r, g, b] = hex2srgb(h).map(s2lin); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
const contrast = (a, b) => { const [hi, lo] = [relLum(a), relLum(b)].sort((x, y) => y - x); return (hi + 0.05) / (lo + 0.05); };

const KEYS = ["bg", "hero-bg", "hero-brd", "forest", "forest-2", "forest-3", "pop-soft", "pop-deep", "ink", "hero-ink", "surface"];
const tok = (block, name) => (block.match(new RegExp(`--${name}:\\s*(#[0-9A-Fa-f]{6})`)) || [])[1];

// :root carries jade — the default palette has no data-palette attribute (see HANDOFF)
const root = src.slice(src.indexOf(":root{"), src.indexOf('[data-theme="dark"]{'));
const P = { jade: Object.fromEntries(KEYS.map((k) => [k, tok(root, k)])) };
for (const p of ["amber", "dusk", "rouge", "orchid"]) {
  const m = src.match(new RegExp(`\\[data-palette="${p}"\\]:not\\(\\[data-theme="dark"\\]\\)\\{([^}]*)\\}`));
  if (!m) { console.error(`could not find the ${p} palette block`); process.exit(1); }
  // a palette only overrides some tokens; the rest fall through to :root
  P[p] = Object.fromEntries(KEYS.map((k) => [k, tok(m[1], k) ?? tok(root, k)]));
}

const INK = P.jade.ink || "#20222B";
// The card is NOT always white. Amber and Ember put a near-black card on a cream
// page, so measuring their accents against white reported failures that do not
// exist on screen — and would have hidden real ones. Each palette is measured
// against its own --surface.
const card = (p) => (p.surface && p.surface.startsWith("#")) ? p.surface : "#FFFFFF";
const BARS = [
  ["forest/bg", (p) => contrast(p.forest, p.bg), 4.5],
  ["forest-2/card", (p) => contrast(p["forest-2"], card(p)), 4.5],
  ["forest-3/card", (p) => contrast(p["forest-3"], card(p)), 3.0],
  ["hero vs page", (p) => contrast(p["hero-bg"], p.bg), 1.30],
  // Ember's hero is a dark block with white type; measuring the page ink against
  // it would report a failure that does not exist on screen.
  ["ink on hero", (p) => contrast(p["hero-ink"] && p["hero-ink"].startsWith("#") ? p["hero-ink"] : INK, p["hero-bg"]), 7.0],
  ["popDeep/popSoft", (p) => contrast(p["pop-deep"], p["pop-soft"]), 4.5],
];

let fails = 0;
console.log("pal".padEnd(8) + BARS.map(([n]) => n.padEnd(17)).join(""));
for (const [name, p] of Object.entries(P)) {
  let row = name.padEnd(8);
  for (const [, fn, bar] of BARS) {
    const v = fn(p); if (v < bar) fails++;
    row += `${v.toFixed(2)} ${v >= bar ? "ok " : "FAIL"}`.padEnd(17);
  }
  console.log(row);
}
console.log("\nbars: " + BARS.map(([n, , b]) => `${n} ${b}`).join(" · "));
console.log(fails ? `\n${fails} PAIR(S) FAILING` : "\nALL PAIRS PASS in all five palettes.");
process.exit(fails ? 1 : 0);
