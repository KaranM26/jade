#!/usr/bin/env node
// Custom categories (C7) — golden vectors for the native port.
//
// The REAL newCatKey, colDist, liveCatColors, nextCatColor and dedupeCatColors out of
// web/app.html. Math.random is pinned so the all-emoji fallback key is reproducible;
// dedupe's store writes are captured from the sb stub.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/custom_cat_vectors.json
// Usage:  node scratchpad/gen_custom_cat_vectors.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import vm from 'node:vm';

const src = readFileSync('web/app.html', 'utf8');
const js = [...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
function extract(name) {
  const re = new RegExp(`(?:^|\\n)(?:const|let|function|async function)\\s+${name}\\s*[=(]`, 'g');
  const m = re.exec(js);
  if (!m) throw new Error(`could not find ${name}`);
  let i = m.index + m[0].length - 1;
  while (js[i] !== '{' && js[i] !== '[') i++;
  const open = js[i], close = open === '{' ? '}' : ']';
  let depth = 0;
  for (; i < js.length; i++) {
    if (js[i] === open) depth++;
    else if (js[i] === close) { depth--; if (!depth) break; }
  }
  return js.slice(m.index, i + 1).replace(/^\n/, '') + (/^\s*(const|let)/.test(js.slice(m.index, m.index + 8)) ? ';' : '');
}
const PIECES = ['CATS', 'CAT_COLORS', 'getAllCats', 'colDist', 'liveCatColors', 'nextCatColor', 'dedupeCatColors', 'newCatKey']
  .map(extract).join('\n');

async function run(s) {
  const writes = [], store = {};
  const ctx = vm.createContext({
    console, TX: s.tx, DEMO: false, __writes: writes,
    Math: Object.assign(Object.create(Math), { random: () => 0.123456789 }),
    localStorage: { getItem: k => store[k] ?? null, setItem: (k, v) => { store[k] = v; } },
    refreshData: () => {},
    sb: { from: () => ({ update: (row) => ({ eq: (_c, id) => { writes.push({ id, ...row }); return Promise.resolve({}); } }) }) },
  });
  vm.runInContext(PIECES + `
    var CUSTOM_CATS = ${JSON.stringify(s.custom)};
    globalThis.__run = async () => {
      const keys = ${JSON.stringify(s.labels || [])}.map(l => [l, newCatKey(l)]);
      const live = liveCatColors(null), next = nextCatColor(null);
      const nextSkipping = CUSTOM_CATS.length ? nextCatColor(CUSTOM_CATS[0].key) : null;
      await dedupeCatColors();
      return { keys, live, next, nextSkipping, deduped: __writes, colors: CUSTOM_CATS.map(c => [c.key, c.color]) };
    };`, ctx);
  return ctx.__run();
}

const tx = (category) => ({ id: 'x' + category, date: '2026-10-01', amount: 10, category, merchant: 'M' });
const scenarios = [
  // nothing custom, nothing spent: the first slot
  { name: 'empty', tx: [], custom: [], labels: ['Pets', '  Kids & School ', '🐶', 'other', 'Groceries', 'Café Nero', 'a--b__c'] },
  // spend in groceries + eating out: the slot furthest from moss and terracotta
  { name: 'twoLive', tx: [tx('groceries'), tx('eating_out')], custom: [], labels: ['Pets'] },
  // a custom on travel's colour plus spend in travel: the custom one moves (the built-in keeps it)
  { name: 'collision', tx: [tx('travel'), tx('pets')], custom: [{ id: 'c1', key: 'pets', label: 'Pets', color: '#01785B' }, { id: 'c2', key: 'kids', label: 'Kids', color: '#01785b' }],
    labels: ['Pets', 'Kids', 'pets 2'] },
  // two customs on one colour: the FIRST keeps it, the second moves; a missing colour is assigned
  { name: 'customsShare', tx: [tx('groceries')], custom: [{ id: 'a', key: 'a', label: 'A', color: '#3275B4' }, { id: 'b', key: 'b', label: 'B', color: '#3275B4' }, { id: 'c', key: 'c', label: 'C' }],
    labels: ['A'] },
  // pets and pets_2 both taken: the next is pets_3
  { name: 'suffixes', tx: [], custom: [{ id: 'p1', key: 'pets', label: 'Pets', color: '#01785B' }, { id: 'p2', key: 'pets_2', label: 'Pets', color: '#C5953B' }], labels: ['Pets', 'pets_2'] },
  // every slot taken by live spend: still returns one (the furthest), never nil
  { name: 'allTaken', tx: ['eating_out', 'groceries', 'subscriptions', 'shopping', 'travel', 'fitness', 'gambling', 'gaming', 'gifting', 'other'].map(tx), custom: [], labels: [] },
];

const out = [];
for (const s of scenarios) out.push({ ...s, expect: await run(s) });
const pairs = [['#01785B', '#C5953B'], ['#749742', '#BB6546'], ['#000000', '#FFFFFF'], ['#3275B4', '#35AFC9']];
const dist = vm.runInContext(extract('colDist') + `; ${JSON.stringify(pairs)}.map(([a,b]) => colDist(a,b))`, vm.createContext({ Math }));
const path = 'native/ios/JadeApp/Tests/JadeCoreTests/custom_cat_vectors.json';
writeFileSync(path, JSON.stringify({ generatedFrom: 'web/app.html newCatKey + colDist + liveCatColors + nextCatColor + dedupeCatColors', random: 0.123456789,
  distances: pairs.map((p, i) => ({ a: p[0], b: p[1], d: dist[i] })), scenarios: out }, null, 1) + '\n');
console.log(`wrote ${out.length} scenarios to ${path}`);
for (const s of out) console.log(`  ${s.name.padEnd(13)} keys ${JSON.stringify(s.expect.keys)} next ${s.expect.next} skip ${s.expect.nextSkipping} dedupe ${JSON.stringify(s.expect.deduped)}`);
