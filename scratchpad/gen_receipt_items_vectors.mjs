#!/usr/bin/env node
// Receipt line items → Smart Shop (B5) — golden vectors for the native port.
//
// The REAL redactPII (what handleReceiptFile sends to parse-receipt), sanitizeReceiptItems
// (the clamp on what comes back), and saveReceiptExpense's pantry tail —
// addReceiptItemsToPantry then learnPantryFromReceipt — out of web/app.html, run in a vm.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/receipt_items_vectors.json
// Usage:  node scratchpad/gen_receipt_items_vectors.mjs
process.env.TZ = 'UTC';
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|let|function|async function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  if (/^REDACT_/.test(name)) {
    return js.slice(m.index, js.indexOf('\n', m.index + 1)).replace(/^\n/, '');   // a one-line constant
  }
  let i = m.index + m[0].length - 1;
  while (js[i] !== '{' && js[i] !== '[') i++;
  const open = js[i], close = open === '{' ? '}' : ']';
  let depth = 0;
  for (; i < js.length; i++) {
    if (js[i] === open) depth++;
    else if (js[i] === close) { depth--; if (!depth) break; }
  }
  return js.slice(m.index, i + 1).replace(/^\n/, '') + (/^\n?const/.test(m[0]) ? ';' : '');
}
const PIECES = ['CATS', 'getAllCats', 'rxEsc', 'REDACT_LABELS', 'REDACT_VALUE', 'redactPII', 'sanitizeReceiptItems',
  'medianGapDays', 'logPantryBought', 'learnPantryFromReceipt', 'addReceiptItemsToPantry'].map(extract).join('\n');

async function run(s) {
  let nid = 0;
  const ctx = vm.createContext({
    console, todayStr: '2026-10-24', USER: { id: 'u' }, CUSTOM_CATS: s.customCats || [],
    PANTRY: JSON.parse(JSON.stringify(s.pantry || [])), LAST_RECEIPT_ITEMS: [],
  });
  ctx.sb = { from: () => ({
    update: () => ({ eq: () => Promise.resolve({ error: null }) }),
    insert: (row) => ({ select: () => ({ single: () => Promise.resolve({ data: { id: 'n' + (++nid), ...row }, error: null }) }) }),
  }) };
  vm.runInContext(PIECES + `
    globalThis.__api = { redactPII, sanitizeReceiptItems, learnPantryFromReceipt, addReceiptItemsToPantry,
      setItems(x){ LAST_RECEIPT_ITEMS = x; }, get PANTRY(){ return PANTRY; } };`, ctx);
  const api = ctx.__api;
  const out = {};
  if ('text' in s) out.sent = api.redactPII(s.text, s.holder || '').text;
  const items = api.sanitizeReceiptItems(s.items);
  out.items = JSON.parse(JSON.stringify(items));
  if (s.picked) {
    api.setItems(items);
    const added = await api.addReceiptItemsToPantry(s.picked, s.date);
    const learned = await api.learnPantryFromReceipt(s.text, s.date);
    out.added = [...added];
    out.touched = [...new Set([...added, ...learned])];
    out.pantry = api.PANTRY.map(i => ({ name: i.name, emoji: i.emoji, last_bought: i.last_bought, freq_days: i.freq_days, price: i.price, bought_log: i.bought_log || [] }));
  }
  return out;
}

const item = (id, name, freq, last, price, extra = {}) => ({ id, emoji: '🛒', name, freq_days: freq, last_bought: last, price, ...extra });
const S = [
  // what the model may send back, and what survives the clamp
  { name: 'clamps', customCats: [{ key: 'pets', label: 'Pets', emoji: '🐶' }], items: [
      { name: '  Fresh   Milk ', emoji: '🥛', price: 1.29, qty: 1, freq_days: 7, category: 'groceries' },
      { name: 'fresh milk', emoji: '🥛', price: 1.19 },                       // the same name again: dropped
      { name: 'X', price: 1 },                                                 // too short
      { name: 'Card [CARD]', price: 0 },                                       // a redaction placeholder
      { name: 'Dog Food', emoji: '', price: '4.5', freq_days: '30.9', category: 'pets' },   // custom category kept, text numbers
      { name: 'Batteries', emoji: '🔋', price: -2, freq_days: 0, category: 'electronics' },  // unknown category → groceries; 0 → 1
      { name: 'Champagne', emoji: '🍾', price: 1500, freq_days: 400, category: 'shopping' }, // price over 1000 → 0; cadence ≤120
      { name: 'Bread', emoji: '🍞', price: 'abc', freq_days: 'soon' },        // NaN → 0 and 14
      { name: 'Apples', emoji: '🍎', price: 2.345 },                           // rounded to cents
      { name: 'A very long product name that runs well past forty characters', price: 1 },
      null, 'Butter', { emoji: '🧈', price: 2 }, { name: 12345, price: 1 },
    ] },
  { name: 'not an array', items: { items: [] } },
  { name: 'more than 25', items: Array.from({ length: 30 }, (_, i) => ({ name: 'Item ' + (i + 1), price: 1 })) },
  // what leaves the phone: a till receipt with a card's last four, a loyalty number, a tax ID,
  // a phone line and the holder's own name
  { name: 'sent text', holder: 'Joren Ostrow', items: [],
    text: 'BILLA AG\nUID: ATU12345678\nTel. 01 234 5678\nVOLLMILCH 1L        1,19\nBROT          2,49\nSUMME EUR 3,68\nKARTE **** **** **** 4821\nKundennummer 9876543210\nKarte: Joren Ostrow\n24.10.2026 18:02' },
  // the full tail: tick some new items, an already-tracked one is skipped, then the receipt
  // teaches every pantry item it names (new ones included)
  { name: 'add and learn', date: '2026-10-22',
    pantry: [item('a', 'Milk', 7, '2026-10-10', 1.29, { bought_log: ['2026-10-03', '2026-10-10'] }), item('b', 'Brot', 3, '2026-10-20', 2.1)],
    text: 'BILLA AG\nVOLLMILCH 1L        1,19\nBROT          2,49\nBANANEN 1KG   1,99\nSUMME 5,67',
    items: [
      { name: 'Milk', emoji: '🥛', price: 1.19, freq_days: 7 },                // already tracked (case-insensitive): never added
      { name: 'Bananen', emoji: '🍌', price: 1.99, freq_days: 6 },            // added, then learned from its own line
      { name: 'Toilet Paper', emoji: '🧻', price: 3.49, freq_days: 30 },      // added
      { name: 'Chocolate', emoji: '🍫', price: 0.99, freq_days: 10 },         // not ticked
    ], picked: [0, 1, 2] },
  { name: 'nothing ticked', date: '2026-10-22', pantry: [item('a', 'Milk', 7, '2026-10-10', 1.29)],
    text: 'MILK 1,09', items: [{ name: 'Eggs', price: 2 }], picked: [] },
];
const out = [];
for (const s of S) out.push({ ...s, expect: await run(s) });
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/receipt_items_vectors.json', JSON.stringify({ generatedFrom: 'web/app.html receipt → Smart Shop', scenarios: out }, null, 1) + '\n');
for (const s of out) console.log(`- ${s.name}:`, JSON.stringify(s.expect));
