// Recap vectors for the native port (Flow 06) — run:  node scratchpad/gen_recap_vectors.mjs
// Executes the REAL closeCycle / streak / pendingRecap / recapCards lifted out of
// web/app.html (with the real STRINGS, CATS, t, catLabel, cleanMerchant) over scenarios,
// closing the past three cycles oldest first exactly as boot does, and writes
// native/ios/JadeApp/Tests/JadeCoreTests/recap_vectors.json.
//
// Every scenario keeps to what both sides agree on: built-in categories, positive
// amounts, no fixed costs blended into the charts. The cases where native deliberately
// differs (the blend, refunds) are pinned in RecapTests by hand, not here.
import { readFileSync, writeFileSync } from "fs";
import vm from "node:vm";

const app = readFileSync("web/app.html", "utf8");
const js = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map((m) => m[1]).join("\n");
const grab = (re, what) => { const m = js.match(re); if (!m) { console.error(`not found: ${what}`); process.exit(1); } return m[0]; };
const fn = (name) => grab(new RegExp(`(async )?function ${name}\\([^)]*\\)\\{[\\s\\S]*?\\n\\}`), name);

const SRC = [
  `const LANG='en', APP_NAME='Jade', CUR='€'; let CUSTOM_CATS=[], CYCHIST=[], TX=[], B={viewBudget:0}, USER=null, SEEN='';`,
  `const sb=undefined; const localStorage={getItem:()=>SEEN,setItem:(k,v)=>{SEEN=v;}};`,
  grab(/const STRINGS=\{[\s\S]*?\n\};/, "STRINGS"),
  grab(/const CATS=\[[\s\S]*?\n\];/, "CATS"),
  fn("getAllCats"), fn("catLabel"), fn("cleanMerchant"), fn("t"),
  grab(/const RECAP_MIN_TX=\d+;/, "RECAP_MIN_TX"),
  fn("closeCycle"), fn("streak"),
  `const RECAP_KEY='finly_recap_seen';`, fn("recapSeen"), fn("recapMarkSeen"), fn("pendingRecap"), fn("recapCards"),
  `globalThis.__run=async(s)=>{CYCHIST=s.history.map(r=>({...r}));TX=s.tx;B={viewBudget:s.budget};SEEN=s.seen||'';
     const closed=[];for(const c of s.cycles){const r=await closeCycle(c);closed.push(r?r.start:null);}
     const p=pendingRecap();
     return{history:CYCHIST.map(({user_id,closed_at,...r})=>r),closed,pending:p?p.start:null,
            streak:streak(),cards:p?recapCards(p).map(c=>({kind:c.kind||'',label:c.label,big:c.big||'',tone:c.tone||'',line:c.line||'',sub:c.sub||''})):[]};};`,
].join("\n");
const ctx = vm.createContext({ console, matchMedia: () => ({ matches: false }) });
vm.runInContext(SRC, ctx);

// The past three cycles, oldest first (boot closes c1, c2, c3 in that order).
const CYC = [
  { start: "2026-07-15", end: "2026-08-14" },
  { start: "2026-08-15", end: "2026-09-14" },
  { start: "2026-09-15", end: "2026-10-14" },
];
let n = 0;
const tx = (date, merchant, amount, category, extra = {}) => ({ id: `t${++n}`, date, merchant, amount, category, ...extra });
const spread = (cyc, rows) => rows.map(([d, m, a, c, x]) => tx(cyc.start.slice(0, 8) + d, m, a, c, x));
const typical = (cyc, scale = 1) => spread(cyc, [
  ["16", "BILLA", 60 * scale, "groceries"], ["18", "Cafe Central", 25 * scale, "eating_out"],
  ["20", "Zara", 80 * scale, "shopping"], ["22", "Wiener Linien", 10 * scale, "travel"],
  ["25", "HOFER", 40 * scale, "groceries"],
]);

const scenarios = [
  { name: "firstCycleUnder", budget: 500, history: [], cycles: [CYC[2]], tx: typical(CYC[2]) },
  { name: "firstCycleOver", budget: 150, history: [], cycles: [CYC[2]], tx: typical(CYC[2]) },
  { name: "threeUnderInARow", budget: 500, history: [], cycles: CYC, tx: [...typical(CYC[0]), ...typical(CYC[1], 1.5), ...typical(CYC[2], 0.8)] },
  { name: "underThenOver", budget: 300, history: [], cycles: CYC, tx: [...typical(CYC[0]), ...typical(CYC[1]), ...typical(CYC[2], 2)] },
  { name: "thinCycleSkipped", budget: 500, history: [], cycles: [CYC[2]], tx: typical(CYC[2]).slice(0, 3) },
  { name: "excludedDontCount", budget: 500, history: [], cycles: [CYC[2]],
    tx: [...typical(CYC[2]).slice(0, 3), tx("2026-09-30", "Transfer to savings", 400, "other", { excluded: true })] },
  { name: "alreadyClosedIsFrozen", budget: 500,
    history: [{ start: CYC[2].start, end: CYC[2].end, budget: 500, actual: 999, verdict: "over", top: [{ category: "shopping", amount: 999 }] }],
    cycles: [CYC[2]], tx: typical(CYC[2]) },
  { name: "alreadySeen", budget: 500, history: [], cycles: [CYC[2]], tx: typical(CYC[2]), seen: CYC[2].start },
  { name: "repeatMerchantSurprise", budget: 500, history: [], cycles: [CYC[2]],
    tx: [...typical(CYC[2]), ...[17, 19, 21, 23, 26, 28].map((d) => tx(`2026-09-${d}`, "SPAR 1234", 7.5, "groceries"))] },
  { name: "brokenThenBest", budget: 400,
    history: [
      { start: "2026-04-15", end: "2026-05-14", budget: 400, actual: 300, verdict: "under", top: [{ category: "groceries", amount: 200 }] },
      { start: "2026-05-15", end: "2026-06-14", budget: 400, actual: 310, verdict: "under", top: [{ category: "groceries", amount: 210 }] },
      { start: "2026-06-15", end: "2026-07-14", budget: 400, actual: 320, verdict: "under", top: [{ category: "groceries", amount: 220 }] },
    ],
    cycles: [CYC[0], CYC[1]], tx: [...typical(CYC[0], 2), ...typical(CYC[1], 0.5)] },
  { name: "centsRounding", budget: 333.335, history: [], cycles: [CYC[2]],
    tx: spread(CYC[2], [["16", "BILLA", 10.105, "groceries"], ["17", "BILLA", 20.205, "groceries"], ["18", "Cafe", 3.333, "eating_out"], ["19", "Zara", 0.01, "shopping"]]) },
];

const out = [];
for (const s of scenarios) out.push({ ...s, expect: await ctx.__run(s) });
const path = "native/ios/JadeApp/Tests/JadeCoreTests/recap_vectors.json";
writeFileSync(path, JSON.stringify({ generatedFrom: "web/app.html closeCycle + streak + pendingRecap + recapCards", scenarios: out }, null, 1) + "\n");
console.log(`wrote ${out.length} scenarios to ${path}`);
for (const s of out) console.log(`  ${s.name.padEnd(24)} closed ${JSON.stringify(s.expect.closed)} pending ${s.expect.pending} streak ${JSON.stringify(s.expect.streak)}\n${s.expect.cards.map((c) => `      [${c.label}] ${c.big} · ${c.line}${c.sub ? " · " + c.sub : ""}`).join("\n")}`);
