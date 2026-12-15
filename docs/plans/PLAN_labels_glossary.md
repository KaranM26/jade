# Jade labels: one name per idea (draft for Karan, 2026-12-15)

**Why.** I listed every English string in `Localizable.xcstrings`. Each money idea has 3–5 names spread across
screens. The rule: one name per idea, used the same way in menus, row tags, toasts, hero lines, the
AI prompt and German. Tone: plain and a little formal. No jokes, no "!" and no stubs that end mid-sentence.

**Ellipsis (…) rule (Apple HIG).** Use "…" only when the button opens a sheet that needs more input
before anything happens: "New category…", "Rental deposit…". Use it in progress text: "Syncing…".
Never use it on a half sentence: "Money in is…" goes.

## 1. Decide these (Karan)

| # | Idea | Today (all the names in use) | Proposal | Alternative |
|---|---|---|---|---|
| A | The "what is this payment" menu | "Money in is…", "More", "Set category" › Moved, "Send to a debt…", "Take off its debt" | **What is this?** | "This is?" (your wording; it reads as an incomplete sentence in English) |
| B | Money between your own accounts | Moved · Moved to my own account · It was my own money (moved) · Own transfer · Moved to your own accounts | **Own transfer** (row tag: "· own transfer") | Between my accounts |
| C | Loans, both directions | Debts (screen) · Loans & debts (category) · Send to a debt · Add a debt · Loan or debt · New debt | **Loans** (screen, category and menu item "Loan…") | Loans & debts |
| D | Direction of a loan | I owe them / They owe me · Owed / Owes you | **I borrowed / I lent** in forms; **You owe / Owed to you** on balances | keep as is | Why is the direction of a loan needed? As long as there is a "Loans or debt" option, we can figure out the direction with the -/+ in the amounts so the debits and credits.
| E | Undo a loan link | Unlink · Stop linking · Take off its debt | **Not a loan** (menu) / **Remove from loan** (toast) | — |
| F | Linking a person's payments to a loan | Link a sender… · Link to a bank payment · Linked. New transfers… | **Add their payments…** | Link payments… | This also does not make sense in the debts tab, when I am already using the statement to categorise it as a debt, then the person should already be linked right?
| G | Payments that count nowhere | Not counted · not counted yet · Moved, not money in | **Not counted** (unchanged, general state). Own transfers, loans and deposits are the named kinds of it. | — |
| H | The repeating-payments screen | Subscriptions · RECURRING SPEND · Detected recurring payments | **Subscriptions** everywhere | Recurring payments | Not every recurring spend is a subscription, some might just be spends but not an actual service subscription
| I | Three "what's left" numbers | Left over (actual) · Free to spend (left over − savings goal) · Safe to spend / week (plan) | Keep **Left over**. "Free to spend" → **After your savings goal**. "Safe to spend" → **Weekly budget** | keep as is | Current Balance - that's what you'd call it and not left over, how old do you think our users are? 
| J | Rental deposit | done tonight | **Rental deposit** | — |

## 2. Then applied everywhere (mechanical, about 60 strings)

- Every English key that uses an old name is rewritten, and its German follows: Own transfer → *Eigene Überweisung*; Loans → *Kredite*; Not a loan → *Kein Kredit*; What is this? → *Was ist das?*
- Row tags, toasts, the hero's loans line, Settings help text and the Debts screen title.
- The `ask-finly` system prompt says "moved" and "debts". It is an **edge function**, so I'd change the wording there and you redeploy. Or it stays as is: the AI's words then differ from the app.
- Stored values (`kind: "transfer"`, `debt_repayments`, `debts` table) are **not** renamed. Only the labels change. Renaming the stored values would orphan existing data.
- Android: one row in `ANDROID_PENDING.md`.

## 3. Out of scope here (noted, not changed)

There are four editing screens: Find & edit, Sort them out, Check what came in, By merchant. That is a
structure problem, not a naming one. Merging them is its own piece of work.

## 4. Settled 2026-12-15 (Karan's notes → what was built)

- A, B, C, E, G, J: as proposed.
- D: **no direction picker** when a loan starts from payments. The earliest selected payment decides it:
  money in means "I borrowed", money out means "I lent". The form shows the result. A loan added by hand
  on the Loans screen still asks "I borrowed / I lent", because there is no payment to read it from.
- F: **"Link a sender…" removed** from the Loans screen. Payments are put on a loan from Find & edit.
  The name chips on a loan stay, so a sender can still be removed ("Remove X from this loan").
- H: **"Recurring payments"** (screen title and module); the Money tab chip says "Recurring" so it fits.
  "Not a subscription" → "Not recurring". The *category* "Subscriptions" (Netflix, Spotify) is unchanged.
- Row tags: "· loan" (hidden when the category already says Loans), "· not counted" for other excluded rows.
- I: **open**, see below.
- `ask-finly` server prompt: not changed (needs your redeploy). The context the app sends with each question now says
  "own transfer" and "loan".
- Stored values are unchanged. A loan made before the rename keeps the label it was given ("Deposit · Zara").

**I, open.** In banking, "current balance" means what is in the account. On the Overview that is the "In your
accounts" card (€1.315,16 for you). The hero shows something else: money in − money out *this month*. Calling
it "current balance" would put two different numbers under one name, the same confusion behind the −€4.890.
Proposal: "In your accounts" → **Current balance**; hero "Left over so far" → **Net this month**.

**Revised 2026-12-15 (Karan's second notes):**
- No "…" on "Loan" or "Rental deposit" in the menu.
- The direction is shown as **I owe / I am owed** (it is still worked out from the payment).
- H is reversed: the tab is **Subscriptions** again, and it lists only repeating payments in the Subscriptions category
  (or ones the user added). Rent, insurance and similar no longer show there. The swipe action is "Not a subscription".
- Row tags ("· loan", "· not counted") use a light weight and lighter ink.

**Row I settled 2026-12-15:** the accounts card is **Current balance**; the hero is **Net this month** (one label for both signs). "Where you stand" says "€x current balance"; a short month says "Covered by your current balance of €x". "Free to spend" is unchanged.
