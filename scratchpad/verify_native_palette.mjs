// Contrast gate for the native theme — run:  node scratchpad/verify_native_palette.mjs
// Reads the hex values straight out of JadePalette.swift (no copy to drift) and checks
// every pair the screens actually draw, in light and dark. Exit 1 on any fail.
import { readFileSync } from "fs";
import { cr } from "./w0_palettes/palettes.mjs";

const src = readFileSync("native/ios/JadeApp/Sources/JadeUI/JadePalette.swift", "utf8");
const T = {};
for (const m of src.matchAll(/static let (\w+)\s*= dyn\(light: 0x([0-9A-F]{6}), dark: 0x([0-9A-F]{6})\)/g))
  T[m[1]] = { light: "#" + m[2], dark: "#" + m[3] };

const PAIRS = [ // [fg, bg, min] — text 4.5, the accent bar is a non-text mark (3.0)
  ["ink", "surface", 4.5], ["ink", "bg", 4.5], ["ink2", "surface", 4.5], ["ink2", "bg", 4.5],
  ["ink3", "surface", 4.5], ["ink3", "bg", 4.5], ["accent", "surface", 4.5], ["accent", "bg", 4.5],
  ["onAccent", "accent", 4.5], ["positive", "surface", 4.5], ["negative", "surface", 4.5],
  ["warn", "surface", 4.5], ["warn", "bg", 4.5], ["accent", "hairline", 3.0],
];
let bad = 0;
for (const mode of ["light", "dark"]) for (const [f, b, min] of PAIRS) {
  if (!T[f] || !T[b]) { console.log(`missing token ${f} or ${b}`); bad++; continue; }
  const r = cr(T[f][mode], T[b][mode]);
  if (r < min) bad++;
  console.log(`${r < min ? "✗" : "✓"} ${mode.padEnd(5)} ${f}/${b}`.padEnd(32), r.toFixed(2), `(min ${min})`);
}
console.log(bad ? `\n${bad} FAIL` : `\nall ${PAIRS.length * 2} pairs pass`);
process.exit(bad ? 1 : 0);
