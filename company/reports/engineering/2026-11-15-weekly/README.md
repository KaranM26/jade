# Engineering · 2026-11-15 · weekly (re-sent)

**D-founder-1. Done:** `claude/co-engineering-7c0ed6@5043352`, 2 files.
- `AskActions.swift` clamps freq_days to ±1e9 before `Int()`. Test `pantryFreqOutOfRange` covers 1e30, "1e30", -1e30, 1.7e308, 0 and 30.
- Red/green in `verifier-askactions.md`: the old line crashes with "Double value cannot be converted to Int…", the fix passes.
- Android `Ask.kt:269` already saturates (`toInt()`) and gives the same results.
- Rollback: `be5908d`.

**D-finance-5. Report, nothing changed:**
- **Only `parse-statement` increments the `parse` meter** (`parse-statement/index.ts:61`, `gate(db, user.id, "parse")`). It is the PDF/photo AI path.
- **CSV/XLSX never call it**: iOS `StatementImportSheet.swift:234-247`, Android `StatementReader` (AI path only), and web `app.html:10835` (AI path only). So CSV/XLSX are already unlimited and uncounted.
- **Granularity:** one count per import request. All batches (up to 4 × 45k chars, several files) go in one request.
- **Caveat 1:** the gate increments BEFORE the model call. An import that fails afterwards (model error, unreadable reply) still uses one of the user's counts. With a cap of 5 that matters more. Option: refund on failure, which needs a decrement RPC (new SQL, Karan runs it).
- **Caveat 2:** Max is also 30; Max is not sold at launch (D-gtm-1), so it is left as is.
- **Proposed change:** `entitlements.ts:42` `plus: { n: 30 }` → `plus: { n: 5 }`. The client copy names no number, so no string changes. PLAN_monetisation's tier table mirrors LIMITS and should be updated with it. Deploy: every function that imports `_shared/entitlements.ts` (parse-statement at minimum). Karan deploys.

**D-gtm-1:** added to the launch checklist in engineering-state.md, together with "apply to the Apple Small Business Program" (Karan's action).

**D-security-13:** not started. Security's spec exists; Design's flow doc does not.
