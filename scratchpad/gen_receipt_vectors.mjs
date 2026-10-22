// Receipt vectors for the native port — run:  node scratchpad/gen_receipt_vectors.mjs
// Executes the REAL parseReceipt (with the real KEYWORD_MAP and kwMatch) lifted out of
// web/app.html over OCR-shaped receipts, with "today" pinned, and writes
// native/ios/JadeApp/Tests/JadeCoreTests/receipt_vectors.json. `category` is left out:
// it is classify(merchant), which the native Classifier already matches (classify_vectors).
import { readFileSync, writeFileSync } from "fs";
import vm from "node:vm";

const app = readFileSync("web/app.html", "utf8");
const js = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map((m) => m[1]).join("\n");
const grab = (re, where = js, what = re) => { const m = where.match(re); if (!m) { console.error(`not found: ${what}`); process.exit(1); } return m[0]; };
const TODAY = "2026-10-22";
const SRC = [
  `const todayStr=${JSON.stringify(TODAY)}; const classify=()=>'';`,
  grab(/const KEYWORD_MAP=\{[\s\S]*?\n\};/, js, "KEYWORD_MAP"),
  grab(/function kwMatch\(text,kw\)\{[\s\S]*?\n\}/, js, "kwMatch"),
  grab(/function parseReceipt\(text\)\{[\s\S]*?\n\}/, js, "parseReceipt"),
].join("\n");
const ctx = vm.createContext({});
vm.runInContext(SRC + "\nglobalThis.__f=parseReceipt;", ctx);
const parseReceipt = ctx.__f;

const gate = readFileSync("scratchpad/verify_redaction.mjs", "utf8");
const RECEIPT = vm.runInNewContext(grab(/const RECEIPT\s*=[\s\S]*?;\n/, gate, "RECEIPT").replace(/^const \w+\s*=/, ""));

const receipts = {
  gateFixture: RECEIPT,
  billa: "BILLA AG\nFiliale 6621 Wien\nUID ATU 12345678\n\nMILCH 3,5%        1,29\nBROT              2,49\nAPFEL 1KG         3,99\n\nSUMME EUR         7,77\nBAR               10,00\nRUECKGELD         2,23\n14.10.2026 18:42",
  spar: "Tel 01 234 5678\nSPAR Supermarkt\nMariahilfer Str. 1\nKassabon 0042\nGesamtbetrag 23,45\nKarte 4571 **** **** 6677\n03.10.26",
  restaurant: "Restaurant Zum Hirschen\nRechnung Nr. 991\n2x Schnitzel     29,80\n1x Bier           4,50\nZwischensumme    34,30\nGesamt           34,30\nTrinkgeld         3,70\nDatum 21-10-2026",
  noTotalWord: "Cafe Central\nMelange           4,60\nSachertorte       5,90\n10,50\n2026-10-19",
  invalidFirstDate: "HOFER KG\n45.13.2026 Aktion\nSumme 12,99\n15.10.2026",
  noDate: "Trafik Huber\nZigaretten 6,20\nZu zahlen 6,20",
  bigNumbers: "Moebel XXL\nKueche 1234,00\nTOTAL EUR 12345,67",
  english: "TESCO STORES LTD\nReceipt\nMILK 1.10\nBREAD 0.95\nTOTAL 2.05\n05/10/2026",
  empty: "",
};
const out = Object.entries(receipts).map(([name, text]) => {
  const r = parseReceipt(text);
  return { name, text, date: r.date, merchant: r.merchant, amount: r.amount === "" ? null : r.amount };
});
const path = "native/ios/JadeApp/Tests/JadeCoreTests/receipt_vectors.json";
writeFileSync(path, JSON.stringify({ generatedFrom: "web/app.html parseReceipt + KEYWORD_MAP + kwMatch", today: TODAY, receipts: out }, null, 1) + "\n");
console.log(`wrote ${out.length} receipt cases to ${path}`);
for (const r of out) console.log(`  ${r.name.padEnd(16)} date ${r.date}  merchant ${JSON.stringify(r.merchant)}  amount ${r.amount}`);
