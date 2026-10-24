// Dark hero card trial — contrast of every text colour on the hero fill, light and dark.
import { cr } from "./w0_palettes/palettes.mjs";
const hero = { light: "#424D40", dark: "#E9A5A1" };   // Zest moss / Garden Party apricot (2026-10-24; was olive #3B3319)
const C = {
  heroInk:   { light: "#F3EFE2", dark: "#13110C" },
  heroInk2:  { light: "#D3D8CC", dark: "#4A3430" },
  heroPos:   { light: "#BFE0A0", dark: "#1F4A1C" },
  heroWarn:  { light: "#FADD43", dark: "#5A3D06" },
  heroNeg:   { light: "#FFB4A2", dark: "#6E1508" },
  heroChip:  { light: "#56614F", dark: "#D88F8A" },  // the Day n/N capsule fill (non-text)
};
let bad = 0;
for (const m of ["light", "dark"]) for (const [k, v] of Object.entries(C)) {
  const min = k === "heroChip" ? 1.2 : 4.5, r = cr(v[m], hero[m]);
  if (r < min) bad++;
  console.log(`${r < min ? "✗" : "✓"} ${m.padEnd(5)} ${k.padEnd(9)} on hero  ${r.toFixed(2)} (min ${min})`);
}
// the chip's text sits on the chip, not the hero
for (const m of ["light", "dark"]) { const r = cr(C.heroInk[m], C.heroChip[m]); if (r < 4.5) bad++; console.log(`${r < 4.5 ? "✗" : "✓"} ${m.padEnd(5)} heroInk on chip   ${r.toFixed(2)}`); }
// old green on the moss, for the record — why the number needs its own colours
console.log(`  (today's positive #3F6B3A on moss: ${cr("#3F6B3A", hero.light).toFixed(2)})`);
process.exit(bad ? 1 : 0);
