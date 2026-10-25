// Login-tree vectors for the native port — run:  node scratchpad/gen_login_tree_vectors.mjs
// Renders the REAL web/index.html in headless Chrome (its generator needs the browser's
// getPointAtLength), then reads every limb mask and leaf straight out of the painted DOM and
// writes native/ios/JadeApp/Tests/JadeCoreTests/login_tree_vectors.json.
import { execFileSync } from "child_process";
import { writeFileSync } from "fs";
const chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const dom = execFileSync(chrome, ["--headless=new", "--disable-gpu", "--virtual-time-budget=4000", "--window-size=390,844",
  "--dump-dom", `file://${process.cwd()}/web/index.html`], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"], maxBuffer: 64e6 });
const leaves = [...dom.matchAll(/<g transform="translate\(([-\d.]+) ([-\d.]+)\) rotate\(([-\d.]+)\)"><g class="lf-in" style="([^"]*)"><g transform="scale\(([\d.]+)\)"><path d="[^"]*" fill="var\(--c1\)"[^>]*><\/path><path[^>]*><\/path><g clip-path="url\(#jlc(\d)\)">/g)].map(m => {
  const v = k => (m[4].match(new RegExp(`--${k}:\\s*([^;]+)`)) || [])[1];
  return { x: +m[1], y: +m[2], rot: +m[3], scale: +m[5], variant: +m[6], dl: parseFloat(v("dl")), sd: parseFloat(v("sd")),
           sdl2: parseFloat(v("sdl2")), sa: parseFloat(v("sa")), c1: +v("c1").match(/lf-(\d)/)[1] - 1, c2: +v("c2").match(/lf-(\d)/)[1] - 1 };
});
const limbs = [...dom.matchAll(/<path class="grow" d="M([-\d.]+) ([-\d.]+)[^"]*?L([-\d.]+) ([-\d.]+)" stroke-width="([\d.]+)" style="([^"]*)"/g)].map(m => {
  const v = k => parseFloat((m[6].match(new RegExp(`--${k}:\\s*([^;]+)`)) || [])[1]);
  return { x0: +m[1], y0: +m[2], x1: +m[3], y1: +m[4], width: +m[5], seg: v("seg"), delay: v("sdl"), duration: v("sdur") };
});
if (leaves.length !== 73 || limbs.length !== 16) { console.error(`expected 73 leaves / 16 limbs, got ${leaves.length} / ${limbs.length}`); process.exit(1); }
const path = "native/ios/JadeApp/Tests/JadeCoreTests/login_tree_vectors.json";
writeFileSync(path, JSON.stringify({ generatedFrom: "web/index.html, painted by headless Chrome", limbs, leaves }, null, 1) + "\n");
console.log(`wrote ${limbs.length} limbs and ${leaves.length} leaves to ${path}`);
