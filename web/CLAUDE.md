# Web app (frozen since 2026-10-21)

Port reference only. Change it only when Karan asks. Older HANDOFF entries say `app.html`: that is
this folder's `app.html`.

- The whole app is `app.html` (two inline `<script>` blocks), no build step. `index.html` is login,
  `landing.html` is unlinked marketing. Run it with `npm run serve`, then `app.html?demo=1`.
  `www/` is build output: never edit or commit it.
- Local-first store behind a supabase-js-shaped shim (`makeLocalSb`). **Only `eq` and `in` are real
  filters: use no other operator in an update or delete.** Demo mode uses `makeDemoSb`; keep the two in
  sync. A new local table needs `emptyDB()`, the boot `Promise.all` and, if the demo shows it, the
  demo DB.
- Compact vanilla JS (single-letter locals are normal). Money strings use `CUR` + `.toFixed()`. Dates
  are ISO strings compared as text; never store `Date` objects. `todayStr` is UTC-derived (known bug #7).
- `esc()` everything that reaches HTML (merchant names are third-party data). For inline
  `onclick('...')` arguments, JS-escape before `esc()`.
- Categorising goes through `classify()` (rules, crowd dictionary, custom, word-boundary `kwMatch`,
  MCC). Don't bring back plain-substring keyword matching.
- AI actions run in `runAIActions()`.
- `archive/app.backup-pre-redesign.html` is an outdated snapshot: never restore or merge from it.
