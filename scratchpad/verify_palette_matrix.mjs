// Contrast matrix for web/app.html — every palette × light/dark, solid surface.
// run:  node scratchpad/verify_palette_matrix.mjs        (exit 1 on any FAIL)
//
// Unlike verify_palette_contrast.mjs (light only, hex regex), this renders the REAL
// stylesheet in headless Chrome and lets the browser resolve var(), color-mix() and
// alpha. Translucent tokens are composited over the ground they actually sit on.
// Pairs are the ones the UI really uses (counts from `color:var(--x)` in the file):
//   ink-3 is text 183×, ink-2 113×, forest-2 49×, neg/pos ~30× each, gold 13×.
import { readFileSync, writeFileSync, mkdtempSync } from "fs";
import { spawn } from "child_process";
import { tmpdir } from "os";
import { join } from "path";

const APP = process.env.APP || "web/app.html";
const CHROME = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const src = readFileSync(APP, "utf8");
const css = src.slice(src.indexOf("<style>") + 7, src.indexOf("</style>"));
const PALS = [...src.matchAll(/\{id:'(\w+)',label:'[^']+',swatch:/g)].map((m) => m[1]);

// [fg, [ground stack, bottom → top], min, why]
const PAIRS = [
  ["--ink", ["--surface"], 4.5, "body text on a card"],
  ["--ink-2", ["--surface"], 4.5, "secondary text (113×)"],
  ["--ink-3", ["--surface"], 4.5, "tertiary text (183×)"],
  ["--ink-3", ["--bg"], 4.5, "tertiary text on the page"],
  ["--walnut-2", ["--surface"], 4.5, "text (7×)"],
  ["--forest", ["--bg"], 4.5, "accent text on the page"],
  ["--forest-2", ["--surface"], 4.5, "accent text/icons on a card (49×)"],
  ["--forest-3", ["--surface"], 3.0, "chart marks (non-text)"],
  ["--gold", ["--surface"], 4.5, "text (13×)"],
  ["--pos", ["--surface"], 4.5, "gain figures"],
  ["--neg", ["--surface"], 4.5, "loss figures"],
  ["--warn", ["--surface"], 4.5, "warning text"],
  ["--pos", ["--surface", "--pos-soft"], 4.5, "green pill"],
  ["--neg", ["--surface", "--neg-soft"], 4.5, "red pill"],
  ["--warn", ["--surface", "--warn-soft"], 4.5, "amber pill"],
  ["--forest-2", ["--surface", "--indigo-soft"], 4.5, "info tone / active chip"],
  ["--pop-deep", ["--surface", "--pop-soft"], 4.5, "pop tag"],
  ["--hero-ink", ["--hero-bg"], 7.0, "hero figures"],
  ["#FFFFFF", ["--forest-2"], 4.5, "primary button label (gradient start)"],
  ["#FFFFFF", ["--forest"], 4.5, "primary button label (gradient end)"],
  ["--hero-bg", ["--bg"], 1.3, "hero separates from page"],
];

const probe = `<!doctype html><html><head><style>${css}</style></head><body><pre id=out></pre><script>
const PALS=${JSON.stringify(PALS)},PAIRS=${JSON.stringify(PAIRS)},R=document.documentElement;
const d=document.createElement('div');document.body.appendChild(d);
function rgba(v){ // resolve any colour expression to [r,g,b,a] 0-1 via the engine
  d.style.backgroundColor='';d.style.backgroundColor=v.startsWith('--')?'var('+v+')':v;
  const s=getComputedStyle(d).backgroundColor;let m;
  if((m=s.match(/^rgba?\\(([^)]+)\\)/))){const p=m[1].split(/[ ,\\/]+/).filter(Boolean).map(Number);return[p[0]/255,p[1]/255,p[2]/255,p[3]??1];}
  if((m=s.match(/^color\\(srgb ([^)]+)\\)/))){const p=m[1].split(/[ \\/]+/).filter(Boolean).map(Number);return[p[0],p[1],p[2],p[3]??1];}
  return null;}
const over=(t,b)=>{const a=t[3]+b[3]*(1-t[3]);return[0,1,2].map(i=>(t[i]*t[3]+b[i]*b[3]*(1-t[3]))/a).concat(a);};
const lin=c=>c<=.04045?c/12.92:((c+.055)/1.055)**2.4,L=c=>.2126*lin(c[0])+.7152*lin(c[1])+.0722*lin(c[2]);
const cr=(a,b)=>{const[x,y]=[L(a),L(b)].sort((p,q)=>q-p);return(x+.05)/(y+.05);};
const hex=c=>'#'+c.slice(0,3).map(x=>Math.round(x*255).toString(16).padStart(2,'0')).join('').toUpperCase();
const res=[];
for(const theme of['light','dark'])for(const p of PALS){
  theme==='dark'?R.setAttribute('data-theme','dark'):R.removeAttribute('data-theme');
  p==='jade'?R.removeAttribute('data-palette'):R.setAttribute('data-palette',p);
  const page=rgba('--bg');page[3]=1;
  for(const[fg,stack,min,why]of PAIRS){
    let g=page;for(const s of stack)g=over(rgba(s),g);
    const f=over(rgba(fg),g);
    res.push({theme,p,fg,on:stack.join('+'),min,why,ratio:+cr(f,g).toFixed(2),fgHex:hex(f),bgHex:hex(g)});}}
document.getElementById('out').textContent='@@'+JSON.stringify(res)+'@@';
</script></body></html>`;

const dir = mkdtempSync(join(tmpdir(), "palmatrix-"));
const file = join(dir, "probe.html");
writeFileSync(file, probe);
const out = await new Promise((ok) => {
  let buf = "";
  const c = spawn(CHROME, ["--headless=new", "--disable-gpu", "--no-sandbox", `--user-data-dir=${join(dir, "ud")}`, "--virtual-time-budget=3000", "--dump-dom", "file://" + file]);
  c.stdout.on("data", (x) => { buf += x; if (buf.includes("@@]")) { c.kill(); ok(buf); } }); // Chrome hangs after dumping
  setTimeout(() => { c.kill(); ok(buf); }, 40000);
});
const m = out.match(/@@(\[.*\])@@/s);
if (!m) { console.error("probe produced no result"); process.exit(2); }
const res = JSON.parse(m[1].replace(/&quot;/g, '"').replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">"));

if (process.argv.includes("--json")) { console.log(JSON.stringify(res, null, 1)); process.exit(0); }
// one row per pair, one column per palette×theme
const cols = ["light", "dark"].flatMap((t) => PALS.map((p) => [t, p]));
const key = (r) => `${r.fg} on ${r.on}`;
console.log(`${"pair".padEnd(34)} ${"min".padStart(4)}  ` + cols.map(([t, p]) => `${p.slice(0, 5)}${t[0]}`.padStart(7)).join(""));
let fails = 0;
for (const [fg, stack, min, why] of PAIRS) {
  const k = `${fg} on ${stack.join("+")}`;
  const cells = cols.map(([t, p]) => { const r = res.find((x) => x.theme === t && x.p === p && key(x) === k); if (r.ratio < min) fails++; return (r.ratio < min ? "✗" : " ") + r.ratio.toFixed(2).padStart(5); });
  console.log(`${k.slice(0, 34).padEnd(34)} ${min.toFixed(1).padStart(4)}  ${cells.map((c) => c.padStart(7)).join("")}   ${why}`);
}
console.log(`\n${fails} cell(s) below their bar across ${PALS.length} palettes × 2 themes (solid surface; glass is translucent, not measurable statically)`);
process.exit(fails ? 1 : 0);
