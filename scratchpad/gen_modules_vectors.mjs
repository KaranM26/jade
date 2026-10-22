#!/usr/bin/env node
// Modules (A10) — golden vectors for the native port.
//
// The REAL MODULES, TAB_GROUPS, TAB_DEFS, enabledModules, tabDef, tierModules,
// availableViews, topLevelTabs, toggleModule and the enable_module branch of
// runAIActions out of web/app.html. t() is the real English STRINGS lookup;
// the profile write is captured from an sb stub.
//
// Output: native/ios/JadeApp/Tests/JadeCoreTests/modules_vectors.json
// Usage:  node scratchpad/gen_modules_vectors.mjs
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
// the enable_module branch of runAIActions, verbatim
const ai = js.match(/if\(a\.action==='enable_module'\)\{[\s\S]*?\n  \}/);
if (!ai) throw new Error('could not find enable_module');
// English strings only: the en block of STRINGS
const en = {};
for (const m of js.matchAll(/'((?:nav|group|mod)\.[a-zA-Z.]+)':'((?:[^'\\]|\\.)*)'/g)) if (!(m[1] in en)) en[m[1]] = m[2];

const PIECES = ['MODULES', 'enabledModules', 'TAB_GROUPS', 'TAB_DEFS', 'tabDef', 'modLabel', 'modDesc',
  'tierModules', 'availableViews', 'topLevelTabs', 'toggleModule'].map(extract).join('\n')
  + `\nasync function enableModule(a){${ai[0]}\n return null;}`;

async function run(s) {
  const writes = [];
  const ctx = vm.createContext({
    console, APP_NAME: 'Jade', DEMO: !!s.demo, __writes: writes,
    P: { enabled_modules: s.enabled }, USER: { id: 'u' },
    STRINGS: { en }, t: (k, v) => (en[k] ?? k).replace(/\{(\w+)\}/g, (_, x) => (v && v[x]) ?? (x === 'app' ? 'Jade' : '')),
    entTier: () => s.tier || 'free',
    renderPlan() {}, renderShop() {}, renderPortfolio() {}, renderSubsAudit() {}, renderSavings() {}, renderDebt() {}, renderWatchlist() {},
    renderTabs() {}, renderSettingsDetail() {}, toastErr() {},
  });
  // the sb stub: an update writes into P and hands the row back, like the local shim
  ctx.sb = { from: () => ({ update: (row) => ({ eq: () => ({ select: () => ({ single: () => {
    writes.push(row); return Promise.resolve({ data: { ...ctx.P, ...row }, error: null });
  } }) }) }) }) };
  vm.runInContext(PIECES + '\nthis.__api={enabledModules,tierModules,topLevelTabs,toggleModule,enableModule,MODULES,modLabel,modDesc,set P(v){P=v},get P(){return P}};', ctx);
  const api = ctx.__api;
  const out = { name: s.name, enabled: s.enabled ?? null, tier: s.tier || 'free', demo: !!s.demo };
  out.enabledModules = [...api.enabledModules()];
  out.tierModules = [...api.tierModules()];
  out.tabs = api.topLevelTabs().map(x => x.group ? { group: x.group, label: x.label, present: [...x.present] } : { id: x.id, label: x.label });
  if (s.toggle) {
    await api.toggleModule(s.toggle[0], s.toggle[1]);
    out.toggle = { key: s.toggle[0], on: s.toggle[1], wrote: writes.length ? [...writes.at(-1).enabled_modules] : null };
  }
  if (s.ask) {
    api.P = { enabled_modules: s.enabled };
    writes.length = 0;
    out.ask = { module: s.ask, note: await api.enableModule({ action: 'enable_module', module: s.ask }),
                wrote: writes.length ? [...writes.at(-1).enabled_modules] : null };
  }
  return out;
}

const S = [
  { name: 'none', enabled: [] },
  { name: 'missing field', enabled: undefined },
  { name: 'steady preset', enabled: ['plan', 'subscriptions', 'shop'] },
  { name: 'only plan', enabled: ['plan'] },
  { name: 'unknown and duplicate keys', enabled: ['plan', 'bogus', 'plan', 'debt'] },
  { name: 'portfolio alone, free', enabled: ['portfolio'] },
  { name: 'portfolio alone, plus', enabled: ['portfolio'], tier: 'plus' },
  { name: 'invest pair, free', enabled: ['portfolio', 'watchlist'] },
  { name: 'invest pair, plus', enabled: ['portfolio', 'watchlist'], tier: 'plus' },
  { name: 'invest pair, demo', enabled: ['watchlist', 'portfolio'], demo: true },
  { name: 'everything, max', enabled: ['watchlist', 'debt', 'savings', 'subscriptions', 'portfolio', 'shop', 'plan'], tier: 'max' },
  { name: 'everything, free', enabled: ['plan', 'shop', 'portfolio', 'subscriptions', 'savings', 'debt', 'watchlist'] },
  { name: 'toggle on', enabled: ['plan'], toggle: ['debt', true] },
  { name: 'toggle on twice', enabled: ['plan', 'debt'], toggle: ['debt', true] },
  { name: 'toggle off', enabled: ['plan', 'debt', 'shop'], toggle: ['debt', false] },
  { name: 'toggle off drops unknown', enabled: ['bogus', 'plan'], toggle: ['plan', false] },
  { name: 'ask enable', enabled: ['plan'], ask: 'savings' },
  { name: 'ask already on', enabled: ['plan', 'savings'], ask: 'savings' },
  { name: 'ask unknown', enabled: ['plan'], ask: 'crypto' },
];
const out = { modules: null, scenarios: [] };
for (const s of S) out.scenarios.push(await run(s));
{ // the registry itself, in order, with the English copy
  const r = await run({ name: 'registry', enabled: [] });
  const ctx = vm.createContext({ APP_NAME: 'Jade', STRINGS: { en }, t: (k) => (en[k] ?? k).replace(/\{app\}/g, 'Jade') });
  vm.runInContext(extract('MODULES').replace(/render:\(\)=>\w+\(\)/g, 'render:null') + extract('modLabel') + extract('modDesc')
    + '\nthis.__r=Object.keys(MODULES).map(k=>({id:k,label:modLabel(k),description:modDesc(k)}));', ctx);
  out.modules = ctx.__r;
  out.footnote = en['mod.footnote'];
}
writeFileSync('native/ios/JadeApp/Tests/JadeCoreTests/modules_vectors.json', JSON.stringify(out, null, 2) + '\n');
console.log(out.scenarios.length, 'scenarios;', out.modules.map(m => m.id).join(','));
for (const s of out.scenarios) console.log('-', s.name, JSON.stringify(s.tabs.map(t => t.id || ('[' + t.group + ':' + t.present.join('+') + ']'))), s.toggle ? 'wrote ' + JSON.stringify(s.toggle.wrote) : '', s.ask ? s.ask.note : '');
