# Plan — device-language localisation (full roadmap, staged)

Read CLAUDE.md and HANDOFF.md first. Target languages **v1: German + English**. Architecture must be
open-ended so more languages (fr/es/it) are a data-only addition later. Ship in stages — the file is
~5,300 lines of inline English, so **never** translate it atomically.

## Current state (facts, verified in code)

- No i18n layer exists. Every UI string is a hardcoded English literal inside template literals.
- `P.locale` (e.g. `de-AT`) already exists and drives number/date formatting only — NOT language.
  Set at onboarding from `COUNTRY_DEFAULTS` (app.html:1770).
- Money strings go through `CUR` + `.toFixed()`; dates through `fmtDate` → `toLocaleDateString`
  (app.html:1926) with fallback `(P&&P.locale)||'en-AT'`.
- AI prose comes from edge functions with English-only system prompts:
  `ask-finly`, `analyze-portfolio`, `ask-finly` cycle summary, `suggest-treat`.
- Theme/palette re-render pattern to copy for a live language switch: `setPalette()` (app.html:2066).

## Language ≠ locale

Keep them separate. `locale` stays the formatting locale (currency/number/date, tied to country).
Add a new independent `LANG` (`de` | `en`) for UI + AI text. A German speaker in Austria gets
German text + `de-AT` formatting; an English speaker in Austria gets English text + `de-AT` numbers.

---

## Stage 0 — detection + storage + switch plumbing (no visible strings yet)

1. Add near the top of the main script block:
   - `const LANG_KEY='finly_lang';`
   - `const SUPPORTED_LANGS=['en','de'];`
   - `function detectLang(){const n=(navigator.language||'en').slice(0,2).toLowerCase();return SUPPORTED_LANGS.includes(n)?n:'en';}`
   - `function currentLang(){const s=localStorage.getItem(LANG_KEY);return SUPPORTED_LANGS.includes(s)?s:detectLang();}`
   - `let LANG=currentLang();`
2. `function setLang(l){LANG=l;localStorage.setItem(LANG_KEY,l);applyLang();rerenderAll();}`
   - `applyLang()` sets `document.documentElement.lang=LANG` (currently hardcoded `lang="en"` at app.html:2).
   - `rerenderAll()` = re-run the active view render (mirror the branch logic already in `setPalette`).
3. Call `applyLang()` in `boot()` alongside `initTheme()`.
4. On iOS/Capacitor `navigator.language` reflects the device language — no native bridge needed for v1.
   (If it ever proves unreliable, `@capacitor/device` `getLanguageCode()` is the fallback; note only.)

## Stage 1 — the `t()` dictionary (architecture)

1. Add a `STRINGS` object: `const STRINGS={en:{...},de:{...}};`
2. `function t(key,vars){let s=(STRINGS[LANG]&&STRINGS[LANG][key])??STRINGS.en[key]??key;`
   `if(vars)for(const k in vars)s=s.replaceAll('{'+k+'}',vars[k]);return s;}`
   - Missing key → falls back to `en` → then to the raw key (so nothing renders blank).
   - Interpolation via `{name}` placeholders — never string-concatenate translated fragments
     (word order differs in German).
3. Keys are namespaced dot-strings: `nav.overview`, `btn.save`, `settings.language`, `cat.eating_out`.
4. **Dev guard:** add a throwaway `checkStrings()` that logs any key present in `en` but missing in
   `de` (and vice-versa). Run it in the console during each stage; keep coverage at 100% before ship.

## Stage 2 — migrate UI strings, screen by screen (the long pole)

Do these in priority order (most-seen first). Each is an independent, shippable PR; re-render works
after every screen because `t()` reads live `LANG`.

1. **Bottom nav + topbar + subnav** — labels in the nav registry, `page-title`, cycle badge.
2. **Overview (cycle view)** — hero labels, cascade rows, quick tiles, insights titles, empty states.
3. **Settings** — the native hub + all detail panes (this screen was the historical regression point
   for the palette work; verify light mode + both languages after).
4. **History**, then each **module** (`plan`, `shop`, `portfolio`, `subscriptions`, `savings`, `debt`,
   `watchlist`) — one module per PR.
5. **Modals** — add/edit transaction, income, import, paywall.
6. **Category + module metadata:**
   - `CATS` labels (app.html:1231) → `t('cat.<key>')`. Keep `key`/`color`/`icon` as-is; only `label`
     becomes a lookup at render time (add a `catLabel(cfg)` helper, don't mutate the array).
   - `MODULES` `label` + `description` (app.html:1802) → `t('mod.<id>.label'/'.desc')`.
   - Custom categories are user-entered free text — never translated.

**Rules while migrating (enforce):**
- Never translate: merchant names, user notes, currency codes, custom category names, amounts.
- Every migrated literal must keep going through `esc()` where it reaches HTML — `t()` output is
  trusted (our own dictionary) but the interpolated `vars` may be third-party (merchant) → escape those.
- Pluralisation: German plural rules differ. For counts use explicit keys
  (`txn.count.one` / `txn.count.other`) + a tiny `plural(n,key)` helper, not `n + ' items'`.
- Numbers/dates stay on `locale` formatting — do NOT route them through `t()`.

## Stage 3 — AI speaks the user's language (high value, cheap; needs redeploy)

Client: pass `lang: LANG` in the body of every AI edge-function call (`ask-finly`,
`analyze-portfolio`, cycle summary, `suggest-treat`).

Edge functions (`supabase/functions/*/index.ts`): read `lang`, append one line to each system prompt:
`Respond in ${lang==='de'?'German (Sie form, EUR conventions)':'English'}. Keep JSON keys/action names in English.`
- **Critical:** the fenced-JSON action block that `runAIActions()` parses must stay in English
  (action names, field keys). Only the human-readable prose fields translate. State this explicitly
  in each prompt so the model doesn't localise the schema.
- Demo mode (`makeDemoSb`) canned AI responses: for v1 either keep them English or add a `de` variant
  keyed by `LANG`. Note the decision in HANDOFF; don't leave the two shims out of sync.

**After this stage remind Karan to redeploy** each touched function (`supabase functions deploy <name>`) —
he runs deploys himself.

## Stage 4 — onboarding + polish

1. Onboarding: default `LANG` from `detectLang()`; add a language step (or infer silently from device
   and let Settings change it). Wire the Settings "Language" row: `t('settings.language')`, options
   German / English, calls `setLang()`.
2. `index.html` landing/login is a separate file with its own English strings — decide whether v1
   localises it (recommended: at least the primary CTA + tagline) or defers. It has no `t()` yet, so
   it needs the same `STRINGS`/`t()` snippet or a trimmed copy.
3. `<meta name="theme-color">` and static `<title>` need no change.

## Verification (per stage)

- `checkStrings()` shows 0 missing keys for the migrated screens.
- Screenshot each migrated screen in **both languages**, light + dark, iPhone width. German is ~30%
  longer than English — assert no clipped nav labels, no overflowing buttons, no broken hero layout.
- AI: fire one chat + one cycle summary in `de`, confirm prose is German AND the action JSON still
  parses (executes correctly via `runAIActions`).
- Settings page, both languages, light mode, all 4 palettes (the recurring regression surface).

## Out of scope for v1 (note, don't build)

- RTL languages. - Machine-translation pipeline. - Translating user data or merchant dictionary.
- Currency conversion changes (already handled by `toBase`/FX).

## Session end

Update HANDOFF.md: what shipped vs pending per stage, which edge functions were redeployed, known
gaps (e.g. demo AI language, index.html). Next step = the next un-migrated screen in the Stage 2 list.
