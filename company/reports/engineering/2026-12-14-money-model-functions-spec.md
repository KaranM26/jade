# Edge functions for the money model: what must change (D-founder-24/25)

_Engineering, 2026-12-14. Founder writes, Karan redeploys (`supabase functions deploy <name>`). Read from `supabase/functions` in the main checkout._

| Function | Change | Must / should |
|---|---|---|
| **merchant-dict** `index.ts:32-35` | `CATEGORIES` is the allow-list of base keys that may be shared. Any key not on it is silently dropped (`:99`), so the new keys are never contributed or looked up until they are added. **Add:** `utilities, phone_internet, insurance, fun, personal_care`. Also add the client keys that were already missing (`transport`, `health`, `household`, `cash` if they are standard). **Don't add `housing` or `debt_repayments`:** those merchants are usually landlords, private lenders or family (personal names). Keep `gambling`/`gaming` so existing contributions still resolve. | **Must**, and it **changes what leaves the phone**, so Security signs off first (charter). |
| **categorize** `index.ts:60-100, 144` | Category keys come from the client (`:52-55`), so new keys need no change. The prompt still offers the type **`fixed`** ("matches a budgeted fixed cost", `:63-69, 97`). Under the new model the client turns it into a bill category, so stop sending `fixed_expenses` from the client, or drop the `fixed` block from the prompt (a smaller prompt, less spend). `card_payment` stays (step 5 counts it as out). | Should: works unchanged, but wastes tokens and invites a type the client no longer acts on. |
| **ask-finly** `prompt.ts:40, 56` and `guard.ts:5` | Action **8 "include or exclude fixed costs in charts"** goes. Delete it from the prompt; keep `set_charts_include_fixed` in `guard.ts` only so an old client's answer still parses (the client makes it a no-op, step 8). Line 40 ("subtract fixed costs … then divide") gives budget advice in the old arithmetic: reword it to "money in − bills − everyday = left over". Add the bills/everyday terms so answers use the same three lines as Overview. | **Must** for action 8 (the model would otherwise offer a switch that no longer exists). Should for line 40. |
| **suggest-treat** `index.ts:21` | `CATS` hard-codes `gaming` and lacks `fun`. A treat in a removed key still saves, but lands in a key the menu no longer shows. Swap `gaming` → `fun`. | Should |
| **parse-receipt** `index.ts:66-69` | Keys come from the client, falling back to `groceries`. No change. | none |
| parse-statement, bank, others | No category keys. | none |

**Eval note:** `ask-finly/evals` has cases on the fixed-costs switch and budget arithmetic. Re-run them after the prompt change (`--repeat 5`, about $0.03 Haiku / $0.43 Sonnet at the 11-02 rates).
