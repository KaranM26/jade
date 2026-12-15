// Statement-import vectors for the native port — run:  node scratchpad/gen_import_vectors.mjs
// Executes the REAL redactPII / parseImportDate / parseImportAmount / txDupKey lifted out of
// web/app.html, over the fixtures of scratchpad/verify_redaction.mjs (also lifted, not copied)
// plus date/amount edge cases, and writes
// native/ios/JadeApp/Tests/JadeCoreTests/import_vectors.json.
// Redaction is the only thing between a statement and the server: the Swift port must
// produce byte-identical text and counts on every case here.
import { readFileSync, writeFileSync } from "fs";
import vm from "node:vm";

const app = readFileSync("web/app.html", "utf8");
const js = [...app.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map((m) => m[1]).join("\n");
const grab = (re, where = js, what = re) => { const m = where.match(re); if (!m) { console.error(`not found: ${what}`); process.exit(1); } return m[0]; };
const SRC = [
  grab(/function rxEsc\(s\)\{.*/),
  grab(/const REDACT_LABELS=.*/),
  grab(/const REDACT_VALUE=.*/),
  grab(/function redactPII\(text,holder\)\{[\s\S]*?\n\}/),
  grab(/function fmtISO\(dt\)\{.*/),
  grab(/function parseImportDate\(s\)\{[\s\S]*?\n\}/),
  grab(/function parseImportAmount\(s\)\{[\s\S]*?\n\}/),
  grab(/function txDupKey\(date,amount,merchant\)\{[\s\S]*?\n\}/),
].join("\n");
const ctx = vm.createContext({});
vm.runInContext(SRC + "\nglobalThis.__f={redactPII,parseImportDate,parseImportAmount,txDupKey};", ctx);
const { redactPII, parseImportDate, parseImportAmount, txDupKey } = ctx.__f;

// the gate's fixtures, evaluated from its own source so they cannot drift
const gate = readFileSync("scratchpad/verify_redaction.mjs", "utf8");
const fx = {};
for (const name of ["AT_STATEMENT", "UK_STATEMENT", "RECEIPT", "BIG_AMOUNT", "FX_RATE"]) {
  const src = grab(new RegExp(`const ${name}\\s*=[\\s\\S]*?;\\n`), gate, name);
  fx[name] = vm.runInNewContext(src.replace(/^const \w+\s*=/, "") );
}
const HOLDER = "Joren Ostrow";

const texts = [];
for (const [name, text] of Object.entries(fx)) {
  texts.push([name, text, HOLDER]);
  text.split("\n").forEach((line, i) => texts.push([`${name}:${i + 1}`, line, HOLDER]));
}
// the gate's one-off cases
texts.push(["unspaced IBAN", "DE89370400440532013000 payment", ""]);
texts.push(["holder with brackets", "Kontoinhaber: Alex (Demo) Ostrow", "Alex (Demo)"]);
texts.push(["name prefix only", "RAVELJIT SINGH pays", "Joren Ostrow"]);
texts.push(["SURNAME, First", "OSTROW, JOREN", HOLDER]);
texts.push(["bakery shares a surname", "BAECKEREI OSTROW BROT -4,80", HOLDER]);
texts.push(["umlauts near identifiers", "Überweisung an Jürgen Müller IBAN DE89 3704 0044 0532 0130 00 Miete", HOLDER]);
texts.push(["no holder", "Kontonummer 12345678 REWE Filiale", ""]);
texts.push(["empty", "", HOLDER]);

const redact = texts.map(([name, text, holder]) => { const r = redactPII(text, holder); return { name, text, holder, out: r.text, counts: r.counts, total: r.total }; });

const dateInputs = ["2026-03-14", "2026-3-4", "14.03.2026", "1.2.26", "01/02/2026", "31.02.2026", "01-02-2026",
  "2026-13-01", "1989-12-31", "29.02.2024", "29.02.2025", " 05.11.2026 ", "", "garbage", "14.03.26", "7/8/2026"];
const dates = dateInputs.map((s) => ({ in: s, out: parseImportDate(s) }));
const amountInputs = ["-23,90", "1.234,56", "1,234.56", "+2.600,00", "12,4", "1,234", "1.234", "€ 7,50", "-0,99",
  "", "abc", "12", "1.234.567,89", "0,00", "2.600", "-80.00"];
const amounts = amountInputs.map((s) => { const v = parseImportAmount(s); return { in: s, out: Number.isNaN(v) ? null : v }; });
const dupKeys = [["2026-03-14", -23.9, "  BILLA   DANKT  "], ["2026-03-14", 23.9, "billa dankt"], ["2026-03-15", 4.8, "Bäckerei Müller"]]
  .map(([d, a, m]) => ({ date: d, amount: a, merchant: m, out: txDupKey(d, a, m) }));

const path = "native/ios/JadeApp/Tests/JadeCoreTests/import_vectors.json";
writeFileSync(path, JSON.stringify({ generatedFrom: "web/app.html redactPII, parseImportDate, parseImportAmount, txDupKey", redact, dates, amounts, dupKeys }, null, 1) + "\n");
console.log(`wrote ${redact.length} redaction, ${dates.length} date, ${amounts.length} amount, ${dupKeys.length} dup-key cases to ${path}`);
