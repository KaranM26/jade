#!/usr/bin/env node
// H1 — the legal pages for the native app, from the web's own files, so there is one text.
// The web pages pull fonts from Google; opening them in-app would leak the IP to a third
// party, so the native app renders this extracted text instead (no network at all).
// Output: native/ios/JadeApp/Sources/JadeUI/Legal/legal.json  — re-run after editing web/*.html.
// Usage:  node scratchpad/gen_legal_json.mjs   (--check: fail if the JSON is out of date)
import { readFileSync, writeFileSync } from 'node:fs';
const DEST = 'native/ios/JadeApp/Sources/JadeUI/Legal/legal.json';
const ent = s => s.replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;|&rsquo;/g, '’').replace(/&nbsp;/g, ' ').replace(/&middot;/g, '·').replace(/&mdash;/g, '—').replace(/&ndash;/g, '–');
const inline = s => ent(s.replace(/<a [^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/g, '[$2]($1)').replace(/<\/?(b|strong)>/g, '**').replace(/<\/?(i|em)>/g, '*').replace(/<[^>]+>/g, '')).replace(/\s+/g, ' ').trim();
function page(file) {
  const html = readFileSync(file, 'utf8');
  const card = html.match(/<div class="card">([\s\S]*?)<\/div>\s*<\/div>\s*<\/body>/)[1];
  const title = inline(card.match(/<h1>([\s\S]*?)<\/h1>/)[1]);
  const sub = inline((card.match(/<div class="sub">([\s\S]*?)<\/div>/) || [, ''])[1]);
  const blocks = [];
  for (const m of card.matchAll(/<(h2|p|li)>([\s\S]*?)<\/\1>/g)) blocks.push({ [m[1] === 'h2' ? 'h' : m[1] === 'li' ? 'li' : 'p']: inline(m[2]) });
  return { title, sub, blocks };
}
const out = JSON.stringify({ generated: 'scratchpad/gen_legal_json.mjs from web/privacy.html + web/terms.html', privacy: page('web/privacy.html'), terms: page('web/terms.html') }, null, 1) + '\n';
if (process.argv.includes('--check')) {
  let cur = ''; try { cur = readFileSync(DEST, 'utf8'); } catch {}
  if (cur !== out) { console.error('✗ legal.json is out of date — run node scratchpad/gen_legal_json.mjs'); process.exit(1); }
  console.log('✓ legal.json matches web/privacy.html and web/terms.html'); process.exit(0);
}
writeFileSync(DEST, out);
const j = JSON.parse(out);
for (const k of ['privacy', 'terms']) console.log(k, '·', j[k].title, '·', j[k].blocks.length, 'blocks');
