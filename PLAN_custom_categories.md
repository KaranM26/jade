# Plan — user-created custom categories

Read CLAUDE.md and HANDOFF.md first. Client-first feature; one SQL migration if the table needs
columns. Test in `app.html?demo=1` AND a real local profile (the demo shim is canned — see §6).

## Why this is small

The data model is already wired end-to-end — only the *create* surface is missing:
- `custom_categories` is in `emptyDB()` and loaded at boot into `CUSTOM_CATS` (app.html).
- `getAllCats()` merges custom cats (key, label, emoji, color, keywords).
- `classify()` already routes transactions to a custom cat via its keywords (app.html:1322).
- Backup/export already includes the table (app.html:3734).
- `catIcon()` renders a custom cat's `emoji`; `catLabel()` (i18n helper) already returns the
  user's free-text label untouched for any non-built-in key — so **custom categories need no
  translation and must never be machine-translated**.
- The local + demo `sb` shims both expose a generic `.insert()`.

What's missing: a UI to create/edit/delete, a unique-key generator, and a colour choice (custom
cats are currently hardcoded grey `#8A917D` in `getAllCats()`).

## 1. Data shape

Reuse the existing `custom_categories` row: `{id, user_id, key, label, emoji, color, keywords[]}`.
- If `color` isn't a real column yet, add it (migration `migration_YYYY-MM-DD_custom_cat_color.sql`,
  `alter table custom_categories add column color text;`). Verify current columns first with
  `list_tables` / a select — don't assume.
- `keywords` stays a text[]/json array as `classify()` already expects.

## 2. Key generation (the one correctness trap)

`key` must be stable, unique, and never collide with a built-in (`CATS` keys) or another custom key.
- Slug: `label.toLowerCase().trim().replace(/[^a-z0-9]+/g,'_').replace(/^_+|_+$/g,'')`.
- If empty after slugging (e.g. all-emoji name) → `cat_`+short random.
- Collision guard: if the slug matches any `getAllCats()` key, append `_2`, `_3`, … until free.
- **Never reuse a built-in key** (`other`, `groceries`, …) — that would shadow the translated label
  via `catLabel()` and silently rename the user's category on language switch.

## 3. Create / edit / delete UI

Home: a **Categories** page in Settings (add `SETTINGS_PAGES` entry + `pageCategories()`), listed
under Appearance/Modules. Contents:
- List of custom categories (icon chip + label + colour dot + edit/delete).
- "Add category" button → modal with: **name** (required), **emoji** (single-emoji picker/textinput),
  **colour** (swatch row — reuse the `.pal-swatch` visual, offer ~8 preset hexes distinct from the
  built-in category colours), **keywords** (optional comma-separated → trimmed array).
- Save: generate key (§2), `sb.from('custom_categories').insert({...,user_id:USER.id})`, push to
  `CUSTOM_CATS`, `refreshData()`, re-render.
- Delete: confirm; `sb.from('custom_categories').delete().eq('id',id)` (only `eq`/`in` are real
  filters — CLAUDE.md). On delete, transactions keep the now-orphaned `category` key → they fall
  back to showing the raw key. Decide: either reassign those txns to `other` on delete (cleaner) or
  leave them. Recommend reassign to `other`.
- All labels/buttons on this page go through `t()` from day one (add `settings.categories.*` keys,
  de+en) so we don't create new English debt.

## 4. Wire the colour choice

`getAllCats()` currently forces `color:'#8A917D'` for custom cats. Change to
`color:c.color||'#8A917D'` so the picked colour flows into the spending list, donut, and charts
automatically (those already read `cfg.color`).

## 5. Surface it where categories are chosen (optional, nice)

Add a "＋ New category…" sentinel option at the bottom of the main category `<select>`s
(add-expense, reclassify). Selecting it opens the create modal, then selects the new category.
Keep this optional — the Settings page is the MVP.

## 6. Both shims + demo

- Local shim: confirm `.insert()` on `custom_categories` persists into the encrypted blob and returns
  the row with an `id` (mirror how `pantry_items`/`holdings` inserts work).
- Demo shim (`makeDemoSb`): its data is canned; an insert likely won't persist across a reload.
  Either make the demo insert append to the in-memory demo DB for the session, or gate category
  creation off in demo with a gentle "sign in to add categories" note. Decide and note in HANDOFF.
- Keep `emptyDB()` and both shims in sync (CLAUDE.md rule).

## 7. AI action (optional, later)

Let `ask-finly` create a category via a new numbered action in `runAIActions()`:
`{"action":"add_category","label":"...","emoji":"...","keywords":[...]}`. Requires: the handler,
a numbered entry in the ask-finly system prompt, and guardrails (validate label length, cap
keywords, run the §2 key generator, reject built-in-key collisions). Ship the manual UI first.

## Verify

- Create a category, categorise a transaction into it, confirm it shows (with its colour + emoji) in
  the spending list, donut, and compare-chart; confirm `classify()` auto-routes a matching merchant.
- Switch language → custom category label stays exactly as typed (no translation), built-ins flip.
- Delete → orphaned transactions handled per §3.
- Backup/export/import round-trips the custom category.
- Update HANDOFF.md per session-end convention.
```
