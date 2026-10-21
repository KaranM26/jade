// Candidate palettes from Karan's screenshots, mapped to Jade roles. Swatches are pixel-sampled.
// node palettes.mjs  -> contrast report; exit 1 on any text pair < 4.5 (hero ink < 4.5, cats < 2.0 vs surface)
export const PALETTES = [
  { id: "jade", name: "Jade (today)", src: ["#5A7264", "#D1D6CB", "#F4F2ED"],
    bg: "#F4F2ED", surface: "#FFFFFF", ink: "#20222B", ink2: "#565B67", line: "#E6E7EC",
    hero: "#D1D6CB", heroInk: "#20222B", heroInk2: "#4A5049", accent: "#3F5147", onAccent: "#FFFFFF",
    soft: "#E8EBE3", softInk: "#3F5147", pop: "#7AC6DD", pos: "#3F7047", neg: "#BF412B",
    cats: ["#01785B", "#C5953B", "#9862A4", "#749742", "#3275B4"] },
  { id: "fresh", name: "Fresh", src: ["#E3EEF3", "#E30500", "#F7F6F2"],
    bg: "#F7F6F2", surface: "#FFFFFF", ink: "#1E1A1A", ink2: "#5C5754", line: "#ECE9E4",
    hero: "#E30500", heroInk: "#FFFFFF", heroInk2: "#FFFFFF", accent: "#C20400", onAccent: "#FFFFFF",
    soft: "#E3EEF3", softInk: "#2B4A5A", pop: "#E3EEF3", pos: "#2E6B4A", neg: "#C20400",
    cats: ["#E30500", "#7FA6BC", "#3D5A6B", "#F2A29E", "#B9B3AA"] },
  { id: "rude-olive", name: "Rude Olive", src: ["#F7DEC2", "#3C408A", "#76222C"],
    bg: "#FBF1E4", surface: "#FFFDF9", ink: "#1F1E3A", ink2: "#55536E", line: "#F0E3D2",
    hero: "#3C408A", heroInk: "#FBF1E4", heroInk2: "#D4D5EE", accent: "#3C408A", onAccent: "#FFFFFF",
    soft: "#F7DEC2", softInk: "#5E2A1E", pop: "#76222C", pos: "#2F6B4E", neg: "#76222C",
    cats: ["#3C408A", "#76222C", "#C9A27E", "#8E91C7", "#D98C95"] },
  { id: "garden-party", name: "Garden Party", src: ["#594923", "#D7C8DF", "#E9A5A1"],
    bg: "#F6F2EC", surface: "#FFFFFF", ink: "#2A2412", ink2: "#5E5745", line: "#ECE6DC",
    hero: "#594923", heroInk: "#F6EEF8", heroInk2: "#E2D4E8", accent: "#594923", onAccent: "#FFFFFF",
    soft: "#ECE4F1", softInk: "#4A3B57", pop: "#E9A5A1", pos: "#4F6B2A", neg: "#AE4038",
    cats: ["#594923", "#E9A5A1", "#A994B8", "#B8A56A", "#7A8C55"] },
  { id: "good-things", name: "Good Things Ahead", src: ["#5F62A3", "#FBF2D3", "#CFD324"],
    bg: "#FCF7E6", surface: "#FFFFFF", ink: "#1E1F3A", ink2: "#53557A", line: "#EFE9D4",
    hero: "#5F62A3", heroInk: "#FFFFFF", heroInk2: "#F1F1FB", accent: "#4F5293", onAccent: "#FFFFFF",
    soft: "#E7E8F5", softInk: "#3E4180", pop: "#CFD324", pos: "#3F6B2F", neg: "#B03F2C",
    cats: ["#5F62A3", "#CFD324", "#A3A5D6", "#8B8E2A", "#E6C96A"] },
  { id: "cherry", name: "Cherry", src: ["#A784B4", "#AC2122", "#004533", "#F6F4F0"],
    bg: "#F6F4F0", surface: "#FFFFFF", ink: "#1A1F1C", ink2: "#545B57", line: "#EAE7E1",
    hero: "#004533", heroInk: "#F6F4F0", heroInk2: "#CFE0D8", accent: "#004533", onAccent: "#FFFFFF",
    soft: "#EEE6F2", softInk: "#5B3E69", pop: "#A784B4", pos: "#00664B", neg: "#AC2122",
    cats: ["#004533", "#AC2122", "#A784B4", "#6FA08F", "#D9A3A3"] },
  { id: "pear-cardamom", name: "Pear + Cardamom", src: ["#F7D88C", "#401B47", "#5D769E", "#B5B079"],
    bg: "#FBF5E6", surface: "#FFFFFF", ink: "#241326", ink2: "#5A4C5C", line: "#F0E8D2",
    hero: "#401B47", heroInk: "#F7D88C", heroInk2: "#E8DCE9", accent: "#401B47", onAccent: "#FFFFFF",
    soft: "#F7EBC7", softInk: "#5C4200", pop: "#F7D88C", pos: "#4F6B2A", neg: "#A63A3A",
    cats: ["#401B47", "#5D769E", "#B5B079", "#E0B54F", "#9C7AA3"] },
  { id: "preserves", name: "Preserves", src: ["#F7EEDF", "#E7845F", "#7B5620", "#4D3634"],
    bg: "#F7EEDF", surface: "#FFFBF4", ink: "#2B1F1E", ink2: "#5E504D", line: "#EEE2CE",
    hero: "#4D3634", heroInk: "#F7EEDF", heroInk2: "#E2D2C8", accent: "#7B5620", onAccent: "#FFFFFF",
    soft: "#F8E2D6", softInk: "#7A3A20", pop: "#E7845F", pos: "#56662A", neg: "#AE452A",
    cats: ["#4D3634", "#E7845F", "#7B5620", "#C9A27A", "#A9B07A"] },
  { id: "zest", name: "Zest", src: ["#424D40", "#FADD43", "#EBE5D0"],
    bg: "#F3EFE2", surface: "#FFFDF7", ink: "#1F241E", ink2: "#525A50", line: "#E7E1CF",
    hero: "#424D40", heroInk: "#F3EFE2", heroInk2: "#D3D8CC", accent: "#424D40", onAccent: "#FFFFFF",
    soft: "#EBE5D0", softInk: "#424D40", pop: "#FADD43", pos: "#3F6B3A", neg: "#B0402A",
    cats: ["#424D40", "#E8C82E", "#8C9A7E", "#C9B79A", "#6B7F8C"] },
  { id: "ginkgo", name: "Ginkgo", src: ["#4E624C", "#E84437", "#F6F4F2"],
    bg: "#F6F4F2", surface: "#FFFFFF", ink: "#1D221C", ink2: "#535A51", line: "#E9E6E2",
    hero: "#4E624C", heroInk: "#FFFFFF", heroInk2: "#DCE5DA", accent: "#4E624C", onAccent: "#FFFFFF",
    soft: "#E6ECE4", softInk: "#3E513C", pop: "#E84437", pos: "#3D6B3A", neg: "#C2321F",
    cats: ["#4E624C", "#E84437", "#9DB09A", "#F2A08F", "#C9C2B5"] },
  { id: "cool-fall", name: "Cool Fall Breeze", src: ["#F9E7C9", "#B6CCDD", "#4F424D"],
    bg: "#FBF3E4", surface: "#FFFFFF", ink: "#2A2329", ink2: "#5D555B", line: "#EFE6D4",
    hero: "#4F424D", heroInk: "#F9E7C9", heroInk2: "#DCD3DA", accent: "#4F424D", onAccent: "#FFFFFF",
    soft: "#E3EDF4", softInk: "#2F4A5E", pop: "#B6CCDD", pos: "#3E6B4F", neg: "#A8443A",
    cats: ["#4F424D", "#B6CCDD", "#E3C99A", "#7E93A8", "#A8949F"] },
  { id: "autumn-vibes", name: "Autumn Vibes", src: ["#A0473E", "#F5E0C5", "#F19B46"],
    bg: "#FBF2E6", surface: "#FFFFFF", ink: "#2B1A16", ink2: "#5F4C46", line: "#F0E3D2",
    hero: "#A0473E", heroInk: "#FFFFFF", heroInk2: "#F8E1DC", accent: "#8E3E36", onAccent: "#FFFFFF",
    soft: "#F5E0C5", softInk: "#6E3A1A", pop: "#F19B46", pos: "#4F6B35", neg: "#B23A2E",
    cats: ["#A0473E", "#F19B46", "#D9B48C", "#6E5A4E", "#E8C6B0"] },
];

const lin = (c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const L = (h) => { const p = [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16) / 255); return 0.2126 * lin(p[0]) + 0.7152 * lin(p[1]) + 0.0722 * lin(p[2]); };
export const cr = (a, b) => { const [x, y] = [L(a), L(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };

if (import.meta.url === `file://${process.argv[1]}`) {
  const CHECKS = [["ink", "surface", 4.5], ["ink2", "surface", 4.5], ["ink2", "bg", 4.5], ["heroInk", "hero", 4.5], ["heroInk2", "hero", 4.5],
    ["accent", "surface", 4.5], ["onAccent", "accent", 4.5], ["softInk", "soft", 4.5], ["pos", "surface", 4.5], ["neg", "surface", 4.5]];
  let bad = 0;
  for (const p of PALETTES) {
    const row = CHECKS.map(([f, b, m]) => { const r = cr(p[f], p[b]); if (r < m) bad++; return `${r < m ? "✗" : ""}${f}/${b} ${r.toFixed(2)}`; });
    const cats = p.cats.map((c) => cr(c, p.surface).toFixed(1));
    const clash = p.neg === p.accent || p.neg === p.hero ? "  ⚠ loss colour = brand colour" : "";
    console.log(p.id.padEnd(14), row.filter((s) => s.startsWith("✗")).join("  ") || "all text pairs pass", "| cats vs card", cats.join(" "), clash);
  }
  process.exit(bad ? 1 : 0);
}
