# Launch-readiness walk: iOS, J0–J14 (D-founder-21, Design)

Design · 2026-12-13 · for Karan's pick, cross-review: Engineering (sizes), Research (ranking)

## How this was walked (so it can be re-run)
- **Code:** the uncommitted main checkout, rsynced to `~/Library/Caches/jade-ios-src-design` at 21:43, built Debug (signed), own derivedData.
- **Device:** own simulator "Jade design" (C603FB08…, iPhone 17 Pro, iOS 26.5), never the Founder's. Launched with `-JadeNoLogin YES`, which **skips the release login gate**, so the gate itself is judged from code (G1).
- **Data, two passes:**
  - (a) `-JadeSeedDemo -JadeFXDemo`: three earlier cycles, plus one foreign row with no exchange rate.
  - (b) Engineering's pilot fixture `pilot-statement.csv`, 87 Austrian rows, imported through the real import sheet on top of the seed. Mixing the seed in means the hero totals in (b) are not the fixture's own numbers, so I quote screens, not sums, from (b).
  - I did **not** restore `jade-pilot-fixture.finlybackup`, so Engineering's E1 (fixed costs counted twice, "about €299 left") is **not** confirmed on screen by me.
- **States:** English, German (de-AT), the largest accessibility text size, empty (the first launch on a fresh store), a first import, and a few months of data.
- **Not walked:** offline, VoiceOver, a real bank connection (Karan owns Enable Banking), a second import of the same file (E3 covers it), a restore.
- **Screenshots:** `shots/`, named `J<job>-<n>-<what>.png`. Code anchors are in `code-map.md`; each was read in the same tree.

## Verdict per job

| Job | Must? | Verdict | What decides it | Flow doc that should have covered it |
|---|---|---|---|---|
| J0 Trust before data | must | **fail** | Release builds force an account before onboarding (G1), so "say no and still use it" only works in demo. Onboarding says "stored on this phone, encrypted" but never says what is sent or to whom. Per-path consent (bank, AI) is honest. "Help other Jade users" is on by default. | 01 (welcome), 10 (identity) |
| J1 Get money in | must | **partial** | Import works, finds columns and marks duplicates. But: no file door in onboarding (bank or by hand only); the Settings entry is under "Your data", below Appearance; nothing confirms the result (no count, no date range); names are cut to one line in the preview. Re-import doubles long names (E3). | 02 |
| J2 In vs out | must | **partial** | Income is listed apart on Overview and in the review, and the salary is income. Savings transfers out count as spending (E2) and land in "Needs a category", where the only way out is "Don't count these". Ordinary spending rows carry no sign. | 04 |
| J3 Check the sorting | must | **partial** | "Check what came in" groups by merchant, opens the payments behind each, and shows full names. But it shows **all-time** totals with no period, the in/out tiles say "to check" with no date, there is a second screen for the same job ("Sort them out"), and the own-transfer row wears a warning triangle although it is right. | 04 (the sheet was built without a flow: G-rule) |
| J4 Fix a wrong one | must | **partial** | One tap from any row; it sticks for imports; Undo works. **Merchant-wide only, no "just this one".** A scroll started on the picker sheet filed Uber as Gambling with no toast (seen once on the simulator: re-check on a phone). | 04 |
| J5 My own category | must (create, pick) | **partial** | "New category…" exists in the import review, the transaction picker and Settings, but **not in "Sort them out"**, the screen the Overview card sends you to. The built-in list has Gambling and Gaming but no Housing/Rent or Insurance. Delete has no undo. | 04 |
| J6 Find a payment | must | **pass** (weak) | The History search finds merchant, amount and date ("3.9.", "september"). The result opens only a category picker. Find & edit's own search is merchant and category only. | 04 |
| J7 Correct the record | must (edit, exclude, delete, add) | **fail** | No edit and **no delete** of a single payment. Exclude is merchant-wide, or per row in Find & edit without undo. Add by hand works. Split is receipts only. | 04 (no flow covers "the record is wrong") |
| J8 What can I still spend | must | **fail** | The hero can't be opened, and no screen shows the arithmetic. A row in a currency with no rate counts raw as euros: on the seed, XAF 3,000 made the hero "Over budget €2,126" and triggered "caution mode: essentials only". Engineering's E1 double counts fixed costs. "Usual €131" is unexplained, and in German it reads "Sonst €131". | 03 |
| J9 Where it went | must | **partial** | Overview's spending rows don't open. History's donut drills into a read-only list with no signs and one-line names. Parts add up to the whole (3,106 + 329 + 176 = 3,611 ✓). Refund and paid-back netting are wrong (E4, E5). Mixed number formats in one chart: "€3.667" and an axis "€4,000". | 03, 06 |
| J10 Income, payday, budget | must | **pass** (weak) | Settings → Budget has income, fixed costs, cycle day and early payday. The 13th/14th salary is handled by the "Extra money came in" card (seen: "€5,630 … isn't in your daily number"). No irregular-income mode. | 01, 03 |
| J11 Help | should | **partial** | Ask uses my numbers and has fix actions (recategorise, credit kind, profile), but none to edit, exclude or delete a payment. Undo only lasts the session. Ask needs sign-in. | 05 |
| J12 Leave | must (delete, sign out) | **pass** (from code) | Sign out keeps data and says so. Delete account follows Flow 13. Backup and CSV are there. The CSV export can't be imported back (E10). Not walked on screen: signed out under `-JadeNoLogin`. | 13 |
| J13 Matches my bank | must | **fail** | The statement's Saldo column is ignored on purpose. Nothing compares a month total or balance with the bank. The bank total card exists only for bank-connected users. | none: new |
| J14 Come back later | must | **partial** | Sync on launch, consent banner with Reconnect, rules stick. But the stale banner's "Import again" opens the **restore-a-backup flow that replaces everything** (OverviewScreen.swift:109-110 → `replacing = true`), not the statement importer. Long names double on re-import (E3). | 07 |

**Count (15 jobs):**
- **3 pass:** J6 and J10 weakly, J12 from code only.
- **8 partial:** J1, J2, J3, J4, J5, J9, J11, J14.
- **4 fail:** J0, J7, J8, J13.

Of the 14 "must" jobs, only J6, J10 and J12 pass today.

## Rank changes after Research's review (APPROVE IF, 2026-12-13), accepted
Source: `company/reports/research/2026-12-13-launch-readiness-review-of-design.md`. The IDs below are kept so earlier references still hold.
- **New blockers:**
  - **B12:** re-importing the same file doubles long names (Engineering E3). Fix: build the duplicate key from the same 80-character cut that `commit` stores. **S**.
  - **B13:** nothing says what leaves the phone, or to whom, before the first import or connect (J0). Fix: one line on the onboarding connect step and in the import picker: "A CSV stays on this phone. A bank connection goes through Enable Banking and Jade's server. AI goes to Anthropic, only if you allow it." Legal words it. **S**.
- **Raised to blocker:** E2 (all-time review totals), E7 (large text splits money), E11 (bank trust copy leaves out the server).
- **Lowered to embarrassing:**
  - B8: the account gate stays a decision for Karan.
  - B10: J13 can pass on "the app shows why not" plus B9's count and date range until a balance check exists.
- **Raised to embarrassing:** P2 (no sign on spending rows; J2 says "without relying on colour").
- **Pilot rule, from Research:** any must pass condition that fails holds the pilot. That includes E4 (full names), E12 (German) and P2 (in or out without colour).
- **Before friends:** walk the real bank route once with Karan (not done here). Security and Legal decide E10.

## The gap list, ranked (as first written; apply the changes above)

Severity: **B** blocker (can't do the job, or misled about money) · **E** embarrassing (works, looks broken) · **P** polish. Size: S under a day, M one to three days, L more (Engineering to confirm).

| # | Sev | Job | Gap (screenshot) | Fix, one line | Size |
|---|---|---|---|---|---|
| B1 | B | J8 J9 | **Fixed costs counted twice** (Engineering E1, not seen by me) | Match imported payments to fixed costs (name + amount ±10%) and stop subtracting a fixed cost once its payment has landed this cycle | M |
| B2 | B | J2 J8 | **Savings transfers out count as spending** (E2; `J2-01`) | Run the holder-name and transfer words on money out too; add "My own account" to the out menu | S |
| B3 | B | J8 | **Unconverted foreign rows summed as euros** (`J8-01`, `J3-01`) | Leave rows with no rate out of totals and show "1 payment in XAF not counted yet" | S |
| B4 | B | J8 | **The hero can't be opened, so there is no way to check the number** (`J8-01`) | Tap the hero for a "How this is worked out" sheet: income − fixed − set aside = budget; − spent = left; ÷ days; each line opens its payments | M |
| B5 | B | J7 | **No delete, no edit for a single payment** (`J7-01`) | A payment sheet (tap a row): date, full name, amount, category ("just this one / all from X"), Don't count, Delete with undo | M |
| B6 | B | J4 | **Only merchant-wide fixes; one Amazon order can't differ from the rest** | The same payment sheet: "Just this one" next to "All from {merchant}" | S, with B5 |
| B7 | B | J14 | **"Import again" on the stale banner opens replace-all restore** | Point it at the statement importer (or Sync now for bank users); keep restore only in Settings | S |
| B8 | B | J0 | **Release builds force an account before you can try anything**; copy elsewhere says one is only needed for bank and Ask (AccountUI.swift:38) | Decision for Karan (pilot is invite-only, so the account may be intended). If kept, fix the copy; if not, gate only bank and Ask | S (copy) / M (gate) |
| B9 | B | J1 J13 | **Nothing says what came in**: no count, no from–to (`J1-03`). The count is thrown away (JadeRootView.swift:271) | After Import: "87 payments, 28 Aug – 12 Dec, 8 money in" on the review's first line; same for each bank sync | S |
| B10 | B | J13 | **No way to check against the bank** | Read the file's Saldo: show "Your bank says €X on 12 Dec; Jade's rows add up to the same / differ by €Y" | M |
| B11 | B | J2 J9 | **Refund and paid-back net the wrong category** (E4, E5) | In the review, let money back pick the payment it returns (offer the three likeliest) | M |
| E1 | E | J3 | **Two screens for one job**: "Sort them out" (Overview card) and "Check what came in" (after import and Find & edit) | Keep "Check what came in"; the Overview card opens it filtered to this cycle | S |
| E2 | E | J3 | Review totals are **all-time** with no period (`J3-02`: +€10,400 / −€4,169 on a cycle with €2,600 in) | Scope the tiles to the import (or the cycle) and say which | S |
| E3 | E | J5 | **No "New category…" in "Sort them out"**; menu has Gambling, Gaming, no Rent/Insurance (`J5-01`) | Solved by E1; add Housing and Insurance to the built-ins, move Gambling and Gaming to the end | S |
| E4 | E | J1 J3 J6 J9 | **Long names cut to one line**: preview, History, Find & edit, drill list, picker title (`J1-02`, `J7-01`) | Two lines everywhere, and the full name on the payment sheet (B5) | S |
| E5 | E | J1 | **No file door in onboarding**; Settings entry under "Your data", below Appearance (`J12-01`) | Add "Import a bank statement (free)" as a third onboarding door; move it into the Banks section in Settings | S |
| E6 | E | J8 | Hero **"Usual"**, German **"Sonst"** (`DE-01`) means nothing on its own | "Usual by day 13" / „Üblich bis Tag 13" | S |
| E7 | E | a11y | Largest text breaks the hero strip into **"€2.60 0", "€1.48 5"** (`A11Y-01`): a money misread | Stack the strip 2×2 at accessibility sizes; numbers never wrap | S |
| E8 | E | J8 | **"Caution mode: essentials only"** follows from a wrong number (B3), and the "you're spending faster" chart projects it (€8,611) | Fix B3; make the caution card say what pushed it over, with a tap to the payments | S |
| E9 | E | J3 | Own transfer, correctly not counted, shows an amber **⚠ "Not counted"** (`J3-04`) | Neutral style for decided outcomes; keep amber for "Income?" only | S |
| E10 | E | J0 | **"Help other Jade users" is on by default** (JadeRootView.swift:1068-1072) | Not Design's call: route to Security/Legal. Recommend off by default, asked once after the first fix | S |
| E11 | E | J0 | Bank trust copy says data "comes straight back to this device"; it goes through the `bank` edge function (ConnectBankFlow.swift:101) | "comes back through Jade's server, which keeps none of it" (Legal to word) | S |
| E12 | E | DE | **"Continue to your bank" is English in German** (ConnectBankFlow.swift:60: `PrimaryButton(String)` skips localisation) | Make the helper take `LocalizedStringKey`; audit the other String-taking helpers | S |
| E13 | E | J4 | Scrolling the picker filed a payment (seen once, no toast: `J4-02`) | Re-check on a phone; if real, confirm with the Undo banner like every other pick | S |
| E14 | E | J7 | Bulk "Don't count" in Find & edit and category delete have **no undo** | Use the same Undo banner | S |
| P1 | P | J9 | Mixed number formats on one screen ("€3.667" vs axis "€4,000"; "32906.00 INR") | Use the locale formatter for chart axes and the FX note | S |
| P2 | P | J2 | Spending rows have no sign; meaning depends on context | "−" on money out in lists, "+" on money in | S |
| P3 | P | J1 | The preview shows the card bill under "other" before it is excluded (E9) | Apply card-bill exclusion in the preview too | S |
| P4 | P | J12 | The CSV export can't be imported back (E10) | One footer line: "for reading in a spreadsheet, not for restoring" | S |
| P5 | P | J6 | Find & edit search: merchant and category only | Reuse History's amount/date matcher | S |
| P6 | P | perf | Every launch showed a blank plaster screen for 5–20 s on this simulator (two simulators on an 8 GB Mac, so possibly the machine) | Time it on a phone before ranking | ? |

## "Check what came in" (ImportReviewSheet.swift, built today without a flow): review
**Verdict: APPROVE IF.** It is the right screen for J3, and better than "Sort them out". It shows money in first, groups by suggestion, opens the payments behind each merchant (`J3-03`), and lets you make a category in place. The conditions are E1, E2, E9, plus:
1. **Totals need a period.** Scope them to what just came in (B9's line goes at the top).
2. **Rows inside an opened merchant should open the payment sheet (B5).** That is where "just this one" lives.
3. **The money-out menu needs "My own account"**, worded as a choice, not as "Don't count these".
4. **The salary group is named after its first payment** ("Lohn/Gehalt 08/2026 …"). Name it by the sender ("ALPENTECH SOFTWARE GMBH").
5. **The flow doc comes first.** I'll write it as Flow 04 §(import review) when Karan picks, so the fixes don't arrive from chat again.

## What I'd fix before the pilot (my recommendation; Karan picks)
**B2, B3, B7, B9, E1/E2** are all S and remove the most wrong numbers per hour. **B4 + B5 + B6** come next as one M piece (the hero sheet and the payment sheet, which I'd design together in Flow 03/04 first). **B1 and B11** are Engineering-led M items. **B10** and **B8** need Karan's decision (scope and the account gate).
