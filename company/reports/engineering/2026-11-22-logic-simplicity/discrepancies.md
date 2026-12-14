# Jade logic review: reproduced discrepancies (D-founder-9, 2026-11-22)

Read this first. Everything here was re-run against the frozen snapshot unless it says "read, not run".
Repro: `repro/run.sh <path-to-native> [case]` (builds in a temp dir; 168 result lines saved in `repro/expected-output.txt`).
Id map and counts: `verifier.md`. Paths are relative to native/; iOS core = ios/JadeApp/Sources/JadeCore, iOS UI = .../JadeUI, Android core = android/core/src/main/kotlin/jade/core, Android UI = android/app/src/main/kotlin/app/finly/mobile.

Wrong numbers flagged up front: the lead's D5 said NaN; it is -infinity (still a crash). The lead's D10 example numbers are right. Explorer A10 ("salary not due" is false) is REFUTED. Explorer A8's second half ("Insights stays silent") is NOT reproduced.

---------------------------------------------------------------------------------
## D1. iOS typed amounts are parsed by a different rule from Android's (wrong money, silent)

What the user sees: they type or paste 1.200,50 into income, a fixed cost, a repayment, a manual expense, a receipt amount, an adjustment, and iOS stores 0. 2.600 becomes 2.6. A typed minus is dropped.
Cause: iOS `OnboardingFlow.number` (ios/JadeApp/Sources/JadeUI/OnboardingFlow.swift:651-653) = replace "," with ".", keep digits and dots, `Double(...) ?? 0`. Android uses `StatementImport.amount` (core StatementImport.kt:115-127), which iOS's own statement import also uses.
Reachability, honestly: the iPhone `.decimalPad` has one separator key, so typing "2.600" on an English keyboard means 2.6 and is right. The wrong values need paste (from a bank app or mail), dictation, an iPad or hardware keyboard, or the `numbersAndPunctuation` keyboard (adjustment editor, has a minus key). Android's Decimal keyboard has the reverse risk: "2.600" there is read as 2600.

Real output (cases D1.parser, D1.android):

| input | expected | iOS today | Android / StatementImport.amount |
|---|---|---|---|
| 2600 | 2600 | 2600 | 2600 |
| 2.600 | 2600 | 2.6 | 2600 |
| 2,600 | 2600 | 2.6 | 2600 |
| 1.200,50 | 1200.5 | 0 | 1200.5 |
| 1,200.50 | 1200.5 | 0 | 1200.5 |
| -240 and U+2212 240 | -240 | 240 | -240 |
| (240) | -240 | 240 | -240 |
| €2.600 | 2600 | 2.6 | 2600 |
| 12,50 / 12.50 | 12.5 | 12.5 | 12.5 |
| 2 600, 1'200 | 2600, 1200 | same | same |
| "" / abc | 0 | 0 | null (callers use 0) |

Call sites (iOS -> Android twin). "Stored wrong?" = the wrong value is written to the store and nothing marks it.

| iOS site | writes | keyboard | iOS clamp / negatives | Android twin (parser, clamp) | Stored wrong? Detectable? |
|---|---|---|---|---|---|
| OnboardingFlow:358 | income | decimalPad | none; a typed minus is stripped so never negative | OnboardingScreen.kt:132 amount, `> 0` else 0 | yes; no marker. First look shows the wrong budget at once |
| OnboardingFlow:396 | fixed cost | decimalPad | same | OnboardingScreen.kt:133 amount, `> 0` | yes; same |
| SettingsPagesUI:88,98,107 | income, fixed, invest goal | decimalPad | none on iOS; Android settings `n()` (SettingsPages.kt:134) does NOT clamp, so Android can store a negative income | amount, no clamp | yes; Settings footer preview shows the budget |
| SavingsUI:127 | other savings | decimalPad | `max(0, ...)` on save (Savings.swift:226) | ModulesScreens.kt:294 amount, JadeDB clamp | yes (value), no marker |
| SavingsUI:352 | balance adjustment | numbersAndPunctuation | none; negative would be legitimate (bank under-reports) but a typed minus is dropped: -240 stores +240, effective 1000 -> 760 (should be 1240) | no editor exists on Android (no caller of settingBalanceAdjustment) | yes; visible only in the Accounts sheet |
| SavingsUI:313 prefill + 352 | adjustment re-save | same | a stored negative prefills "-240"; re-saving unedited flips it to +240. A negative cannot be stored through the UI today (minus is stripped), so only from an older store/AI | n/a | only for already-negative stored values |
| SavingsUI:83 | projection monthly (not stored) | text field | Savings.project clamps monthly >= 0 | ModulesScreens.kt:301 amount | display only |
| SetupAndEntry:135 | manual expense / income | decimalPad | `amount > 0` | AddData.kt:90 amount, `> 0` | yes |
| DebtsUI:85,271,273 | repayment, borrowed more, new debt | decimalPad | `> 0` | ModulesScreens.kt:137 amt `> 0`; FindEditScreen.kt:203 `>= 0` | yes |
| PlanUI:138 | planned in/out | decimalPad | `max(0, ...)` | ModulesScreens.kt:172-187 | yes |
| ReceiptScanSheet:53 | scanned expense | decimalPad | none (plan guards `amount <= 0`) | ReceiptUI.kt:125 amount, `> 0` | yes |
| ShopUI:187 | pantry price | decimalPad | `max(0, ...)` | ModulesScreens.kt:341 amount | yes |
| ShopUI:188 | refill every N days | numberPad | `Int(number(freq))` with NO clamp: a 25-digit entry TRAPS (see X2). Android: `filter(isDigit).toIntOrNull() ?: 14`, safe | | crash, nothing stored |

Smallest fix (one line, iOS): make `OnboardingFlow.number` return `StatementImport.amount(s) ?? 0`. Do NOT use it for: rates (SavingsUI:83 already has its own plain parse; Android ModulesScreens.kt:301 is the wrong one, see X-D2), days (ShopUI:188: use `Int(freq.filter(\.isNumber))` clamped), quantities. Caveat found by running the fix (case D1.roundtrip): a stored value with exactly three decimals and at most three integer digits is read back as thousands (1.125 -> 1125, 12.345 -> 12345, 999.999 -> 999999). Pre-fills that use `JSNumber.string` (SavingsUI:104,261,313, income/fixed/invest in Settings) can hit it; the two-decimal pre-fills (SetupAndEntry:201, ReceiptScanSheet:386, `toFixed(_,2)`) cannot. Mitigation: pre-fill with `toFixed(2)` or round to cents at the write sites (income/fixed/invest are written unrounded today). Alternative narrower fix (variant B, not run): use `amount` only when the text has both separators, two or more of the same separator, a minus, or parentheses; otherwise keep today's single-separator rule. That keeps "2.600" as 2.6 (matches the phone keyboard) and fixes 1.200,50 and -240 without the round-trip risk.

Test vectors for the fix (run, case D1.parser, column "proposed"): 2600->2600, 2.600->2600, 2,600->2600, 1.200,50->1200.5, 1,200.50->1200.5, -240->-240, U+2212 240->-240, 12,50->12.5, 12.50->12.5, "2 600"->2600, €2.600->2600, 1'200->1200, 0,5->0.5, .5->0.5, (240)->-240, ""->0, abc->0. All matched the expected column. Known cost: 1.125 -> 1125 and 0.125 -> 125.
Stored data wrong: yes, silently, and not detectable from the store (2.6 looks like a real amount). Repro: `run.sh <native> D1`.

---------------------------------------------------------------------------------
## Founder item 1. iOS consent banner is a dead end

What the user sees: "Renew the connection in Jade on the web, then bring the data over again." (ConsentBanner.swift:44), no button. The web is frozen. Android shows a Renew button (OverviewScreen.kt:231, wired at :130 to `app.bank?.begin()`). The iOS file comment (ConsentBanner.swift:8-12, "this build has no bank rail at all") is stale: ConnectBankFlow/BankModel/BankRail exist.
Smallest iOS fix: give `ConsentBanner` an `onRenew: (() -> Void)?` and a "Renew" button; plumb it from OverviewScreen through the same closure that opens the connect flow (`BankModel.begin()`, which skips the trust screen when a connection exists, BankRail.needsTrustScreen); replace the "on the web" sentence. Same shape as Android.
Can the existing connect flow renew the same bank (read, not run; no bank or network used)?
- Duplicate connection rows: `BankModel.finalize` calls `upserting(bankConnections:)` (StoreWrite.swift:83-108), which matches on `account_uid`, keeps the old row's `id` and `created_at`, and overwrites `session_id`, `valid_until`. So IF the bank returns the same `account_uid` for a new consent, no duplicate row, ids stay, and transactions stay linked. The bank function's finalize returns `uid` straight from Enable Banking (bank/index.ts:126-136). Whether Enable Banking gives the same uid on a new session is NOT verifiable from the code. If it does not, a second row per account appears next to the old one (the old one stays with its old session and keeps failing).
- Duplicate transactions: BankSync.plan dedupes by `external_id` against existing bank rows, else by date+amount+merchant against all rows (BankSync.swift:70-75). Safe if external ids are stable across sessions or absent; not verifiable here.
- Cap: YES, it can hit it. `connect` is refused when `activeBankSessions >= cap` (3 Plus, 5 Max; comp/trial exempt) (bank/index.ts:76-86). The count is rows in `bank_sessions` created in the last 90 days (_shared/entitlements.ts:149-153). The old session stays in that ledger until it ages out or `forget_session` is called (index.ts:92-95; client side `BankRail.sessionToForget`). A consent renewed at T-14 days is about 75 days old, so it still counts: a Plus user with 3 banks renewing one gets "bank limit" / upgrade. A user with fewer than the cap is fine. Android has the same cap behaviour.
- So a safe renew needs one extra step: call `forget_session` for the old session before `connect` (or right after the new finalize succeeds). Forgetting first has a cost if the bank step is then abandoned (the old consent still works at the bank, but the slot is gone); forgetting after finalize has the cap problem on the way in. Needs Karan's call; I did not change anything.

---------------------------------------------------------------------------------
## Founder item 2. Plan "safe to spend / week" against Overview "per day"

Answer: perWeek / 7 does NOT always equal Overview per day. It equals it only when there are no planned items and at least 7 days left. Real code, `run.sh <native> P7`:

| Store | Plan safe | weeks | perWeek | perWeek/7 | Overview remaining | per day | equal? |
|---|---|---|---|---|---|---|---|
| A: no planned items, 20 days left, 600 left | 600.00 | 2.8571 | 210.0000 | 30.0000 | 600 | 30.0000 | yes |
| B: planned out 100, 20 days left | 500.00 | 2.8571 | 175.0000 | 25.0000 | 600 | 30.0000 | no, -5.00/day |
| C: 2 days left, 60 left | 60.00 | 1.0000 | 60.0000 | 8.5714 | 60 | 30.0000 | no, -21.43 (Plan shows 60 a week; the real rate is 210) |
| C2: 5 days left, 100 left | 100.00 | 1.0000 | 100.0000 | 14.2857 | 100 | 20.0000 | no, -5.71 |
| D: joined 22 Nov (share 0.3), blend off | 360.00 | 1.2857 | 280.0000 | 40.0000 | 360 | 40.0000 | yes (9 days left; weeks 9/7) |
| E: same, blend ON (budget 810, spent 1500) | -690.00 | 1.2857 | -536.6667 | -76.6667 | -690 | -76.6667 | yes (both negative; Plan shows 0 / "over budget") |
| F: blend ON, whole cycle, day 11 | 1000.00 | 2.8571 | 350.0000 | 50.0000 | 1000 | 50.0000 | yes |

Two causes: (1) Plan subtracts planned out-items inside the cycle, Overview does not (Plan.swift:47,63 vs OverviewModel.swift:54-55); (2) Plan floors the week count at 1 (`max(1, left/7)`, Plan.swift:64; Android MoneyModules.kt:67), so under 7 days it shows the whole remainder as "a week". Rounding: none is applied in the model; Plan prints `Money.num(max(0, perWeek), 0)` and "~1.0 weeks left" (PlanUI.swift:81-82), Overview rounds per day for display, so even the equal rows can differ by 1 on screen when the cents fall differently (7 x a rounded per-day is not the rounded weekly). I did not render the views; that last point is read. Insights also gives a third weekly number, food-only (see X10).

---------------------------------------------------------------------------------
## Confirmed discrepancies, worst user harm first

### X2. The app crashes: iOS pantry "refill every N days" and the AI pantry action
- Sees: typing a very long number (25 digits) in "Refill every (days)" and tapping Add closes the app. Same for an AI reply with freq_days 1e30.
- Input/output: `Int(onbNumber("9999999999999999999999999"))` -> trap (exit by signal); snapshot `AIAction.parse` with freq_days 1e30 -> trap. Cases crash.shop_freq, crash.d20 (D20).
- Where: ShopUI.swift:188; AskActions.swift:183 in the snapshot (`Int(o["freq_days"]?.parseFloat ?? 0)`). Android saturates (Ask.kt, `toInt()`; ModulesScreens.kt:341 digits only).
- Fix: D20 is fixed by commit 5043352 on branch claude/co-engineering-7c0ed6 (clamp to +-1e9 before Int); it is NOT in the main checkout. ShopUI:188 needs the same clamp, one line.
- Data: nothing stored; app dies. Repro: `run.sh <native> crash`.

### X3. "New cycle started" reminder quotes the wrong budget (iOS and Android)
- Sees: on the first morning of the next cycle: "You've got about EUR1500 to work with this cycle"; the real next-cycle budget is 1200. Mid-cycle joiners: reminder says 360, next cycle is 1200.
- Input: income 2000, fixed 800, counted extra 300 this cycle; or joined 22 Nov (share 0.3). Output as above (case D6).
- Where: Nudges.swift:124-126 and NotificationsUI.swift:19-22 (current cycle's viewBudget); Nudges.kt:86, Nudging.kt:67-70.
- Fix: pass the next cycle's whole budget (`Budget(profile).whole.viewBudget`) to cycle_start. Display only (a notification); no stored data wrong.

### X4. Two cards on Overview say opposite things about pace
- Sees: "Spending ahead of pace: EUR67 more than the even-pace line" (warning) and "You're spending slower than usual: EUR100 less" on the same screen.
- Input: budget 1000, 30-day cycle, day 10, spent 400; last three cycles each 500 by day 10. Case A9.
- Where: Insights.swift:135-140 (straight line) vs Pace.swift:99-104 (usual curve); Android Insights.kt:110-117, Pace.kt:77-82.
- Fix: drop or rename the straight-line insight. Display only.

### X5. "Kept / short" and "under / over" disagree for one closed cycle
- Sees: History: "You were EUR800 short across your last 1 complete cycles." Recap: under budget by EUR200.
- Input: profile income 3000, only 2000 landed, fixed 800, spent 2000. Case D12.
- Where: HistoryCharts.swift:153 (landed income) vs Recap.swift:48-60 (profile income); Android HistoryCharts.kt:86, Recap.kt:59.
- Fix: pick one income definition for both. Display; the stored recap record says "under".

### X6. Short first cycle with "include fixed costs" on reads as over budget on day one
- Sees: hero "over" by EUR690 on joining day. Input: income 3000, fixed 1500, goal 300, joined 22 Nov (share 0.3): blend off -> 360 left; blend on -> budget 810, spent 1500, remaining -690, mood over. Also income 2000, fixed 800, joined 29 Jan: remaining -606.45 (case D3).
- Where: Cycle.swift:134-135 adds the whole fixed amount; Budget.swift:30 prorates; Android Cycle.kt:75-76, 93. Not a recorded decision (HANDOFF.md:165 only prorates the planned pot).
- Fix: multiply the blended fixed amount by `bounds.share`. Display (computed each time). Only users who switched the blend on.

### X7. Spend disappears after moving a receipt line out of a deleted custom category
- Sees: cycle spent drops 15 -> 5 (EUR10 vanishes) while the Pace card still counts 15.
- Input: split receipt, 10 in custom "gym_x" + 5 groceries; delete "gym_x"; move the bread line to shopping. Case C12.
- Where: CustomCategories.swift:145-158 leaves `receipt_lines.category` as gym_x; Purchases.swift:187-212 `moving` re-plans from it and writes a transaction with category gym_x; Cycle.swift:124-129 sums only known keys. Android ReceiptCore.kt:330-344 (read).
- Fix: in `deletingCategory`, also remap `receipt_lines` to "other". Stored data is wrong after the move, and detectable (a transaction whose category is not in categoryKeys).

### X8. A bank that never synced beside one that did makes the number read fresh
- Sees: no stale banner; since = yesterday. Input: bank A synced yesterday, bank B never. Output fresh, since 2026-11-20, bank A. B alone -> stale. Case D4.
- Where: Verdict.swift:63-75 (`oldest` is taken only from banks that have a sync date); Android Verdict.kt:44-54 (read). The comment above it ("never synced is stale") holds only when no bank has synced.
- Fix: treat any bank without `lastSynced` as stale in the `everBank` test. Display only.

### X9. Cent edge: hero says not over, insight and recap say over
- Sees: hero remaining -0.00, not over; first insight "You're EUR0 over the EUR116 budget with 1 days left"; Recap stores verdict "over" with budget 116.13 and actual 116.13 ("You closed EUR0 over").
- Input: joined 29 Jan (3/31), income 2000, fixed 800, spent 116.13 in 4 rows. Case D13. (Explorer's 100.004 input is impossible; totals round to cents.)
- Where: OverviewModel.swift:54 (rounded) vs Insights.swift:101,107 and Recap.swift:60 (unrounded); Android OverviewModel.kt:41, Insights.kt:82,88, Recap.kt:59.
- Fix: compare rounded cents everywhere. Stored record says "over" wrongly (streak impact).

### X10. Three different "per week" answers (and Overview per day ignores planned bills)
- Sees (2 days left, 60 left): Plan 60 a week; Insights "~EUR53/week groceries and ~EUR53/week eating out" (food alone 106 a week); Overview per day x 7 = 210. 20 days left, 600 base, 100 planned: Plan 175 a week, Overview 30 a day (210 a week), Plan's own per day 25. See the table under Founder item 2. Case D10, P7.
- Where: Insights.swift:103 `max(left/7, 0.15)`; Plan.swift:64 `max(1, left/7)`; Android Insights.kt:84, MoneyModules.kt:67.
- Fix: one week divisor (`left/7`, no floor) and say "left this cycle" under 7 days. Display only.

### X11. iOS Insights crash on exact cancellation; garbage weekly line near it (both platforms)
- Sees: crash when groceries average -60 and eating out +60 (refunds cancel) with money left; with -59.99 vs 60 both platforms print "~EUR-8585236/week groceries and ~EUR8586667/week eating out"; -50 vs 60 -> "-7156 / 8587".
- Where: Insights.swift:124-128 `gAvg/(gAvg+eAvg)` -> -inf -> jsRound Int(-inf); Android Insights.kt:102 guards only exact zero; near zero is not guarded (read). Cases crash.d5, D5.near.
- Fix: clamp gShare to 0...1 (or 0.5 when gAvg <= 0 or the sum <= 0). Display; rare.

### X12. iOS consent banner has no Renew (Founder item 1)
See above. iOS only; Android has the button. Fix: add the button.

### X13. Three "thin per day" thresholds
- Sees: per day 5.0 reads as normal "verdict" form, "Running tight" warning insight, and a warn-coloured number; per day 8.5 is not "tight" but still warn-coloured. Hero shape below 3, insight below 8, tint below 9 (EUR, scaled by currency). Case A5 (3 and 8 run; 9 read at VerdictHero.swift:87 `perDay < perDayFloor * 3`).
- Fix: one threshold. Display only.

### X14. History "usual" counts an empty past cycle as zero
- Sees: "EUR200 more than usual on Groceries" with usual 300; Insights average is 450 for the same category (it skips the empty cycle). Input: groceries Sep 600, Oct 300, Aug no rows, current 500 by day 22. Case A8.
- Where: History.swift:146-158 `/ series.count`; Android History.kt:104-110; Insights.swift:85-91 and Pace.swift:28 skip empty cycles (the 2026-10-27 native decision).
- Fix: skip empty cycles in History.usual. Display only.

### X15. Android savings projection rate misread (Android only)
- Sees: rate "0.125" or "7.125" -> 125 / 7125, clamped to 20 %: ten-year end 110,292 instead of about 10,1xx / 38,0xx.
- Input/output: case D2 (compiled Kotlin): "7.125" -> 7125.0 -> clamped 20.0 -> end 110292.0; "7.5" and "7,5" fine.
- Where: ModulesScreens.kt:301 uses `StatementImport.amount` for the rate. Fix: `rate.replace(',', '.').toDoubleOrNull()`. Display only; rare (three-decimal rates).

### X16. Lapse replaces the hero but not the insight band
- Sees (last row 2 Sep, today 22 Nov): welcome-back card, and below it "Income below normal: Only EUR0..." and "~EUR178/week groceries and ~EUR1067/week eating out". Case A16 (insights run; band render read at OverviewScreen.swift:131; Android OverviewScreen.kt:123-156).
- Fix: hide the band while lapsed. Display only.

### X17. Tree says "shrank"/"grew" when no cash moved
- Input: cash 3000, goal 300; income 2300 -> 3300 gives health 0.5 -> 0.333 = shrank; income 1800 -> 0.667 = grew. Case D7. Where: SavingsUI.swift:266 `change(last:now:)`; Android MainActivity.kt:204. Fix: compare net cash, not health. Display only.

### X18. Pace card "This" is not the hero's Spent
- Input: groceries 100, an unknown-category row 30, fixed 800 blended: hero spent 900, Pace 130. Case C03. Where: Pace.swift:16 (no category filter, no fixed) vs Cycle.swift:124-135. Fix: one spend function. Display.

### X19. A real double charge on a subscription reads as two months
- Input: SPOTIFY 9.99 on 3 and 5 March. Output monthly 19.98 (cadence none); the comment at Subscriptions.swift:51-53 promises 9.99. Case F3. Android MoneyModules.kt:164. Fix: use the largest amount of the event for `.single`. Display.

### X20. Onboarding preview per day uses /30
- Input: income 3000, fixed 800, first look on 1 Jan: preview 73.33, first look 70.97 (budget 2200 / 31). Mid-cycle joins match (73.33 both). Case D11. Where: Onboarding.swift:69-72. Fix: divide by the real days. Display; about 3 %.

### X21. iOS prints negative History spend as "EUR-24"
- Android prints "-EUR24" (run: `Money.text(-24,"EUR")` = "−€24"); iOS builds "\(currency)\(Money.num(...))" -> "€-24" (HistoryScreen.swift:156, read; Money.num(-24) run = "-24"). Fix: use Money.text. Display.

### X22. Savings bank total and the Overview card use different accounts
- Input: A reported 1000; B never reported, adjustment 200. Savings bank 800, Overview card 1000. Case F1. Where: Savings.swift:55 vs :182; Android MoneyModules.kt:294 vs 345. Fix: ignore unreported accounts in totals. Display; rare.

### X23. A manual entry today makes an old file import read fresh
- Input: statement import newest 10 Oct, plus one manual coffee today -> state fresh. Case D17. Where: Verdict.swift:68-79; Android Verdict.kt. Fix (a decision): ignore `source == manual` for freshness. Display.

### X24. Android: negative growth sentence
- Sees "EUR15,517 in 10 years, -EUR6,483 of it growth." (rate -5); iOS says "That is EUR6,483 less than you put in." Read: ModulesScreens.kt:303, strings.xml:271; numbers run on iOS (case F4). Fix: copy the iOS branch.

### X25. Undecided credit can move the cycle start
- Input: income 2000; an unsure 1200 credit on 27 Jan -> cycle starts 27 Jan instead of 1 Feb. A 75 dinner share counts as Earned. Case C07. Where: Payday.swift:29 accepts `kind == nil`. Fix: learn payday only from sure incomes. Rare.

### X26. Smaller items, one line each (read unless noted)
- Setup checklist counts receipt lines on iOS (SetupAndEntry.swift:95: 3 lines = "3 scanned") and receipts on Android (SetupChecklist.kt:38: 1).
- Review card: iOS returns after new rows (JadeRootView.swift:815-816); Android hides for the session (OverviewScreen.kt:100,136).
- Onboarding: Android resets chosen modules when stability or gap changes (OnboardingScreen.kt:210,232); iOS keeps them.
- Tab bar with only Portfolio: iOS flat tab, Android "Invest" tab (Modules.swift:88-105 vs MainActivity.kt:386-389).
- Android totals get no live FX/quotes (ModulesScreens.kt:264,349); iOS passes them (SavingsUI.swift:255).
- Android has no balance-adjustment editor and no Watchlist sector strip.
- Tier word "Thriving / Full canopy" starts at health 0.85, the star at clock 2.25: at h=0.85 the clock is 2.0925, at 0.995 it is 2.2447 and the label says 100% (case F6). Comment at SavingsTree.swift:29 says "a cent"; the threshold is 0.005 of health = 30 of cash at the default target (case F9).
- "Contributions only" ends at 22,000 for 100/month over 10 years because it includes the 10,000 start (case F16; label not read).
- Android default monthly field shows 251 for 250.5 (case F12, run).
- ARS has no rate in any table: counts at face value; HRK likewise if the live map lacks it (case C10).
- Android German "vor 0 Minuten" (PriceTargets.kt:130-132, read).
- "Your cycle just closed" fires at 19:00 on the last day, before it closes (case D7n; Nudges.swift:133-135).

---------------------------------------------------------------------------------
## Intended but confusing (documented; cite)

| id | what | where it is decided |
|---|---|---|
| D8 | safety-net target = 3 x (income - invest goal), 6900 for income 2600/goal 300 (3 x spend would be 6000) | HANDOFF.md:5 "Flagged, not changed"; Savings.swift:80 |
| D9 | Net position 5000 (bank 1000 + portfolio 4000) beside a bar "1000 of 6900" | Savings.swift:77-80, HANDOFF.md:320 (tree = cash safety net) |
| D14 | Subscriptions % uses ccBudget (blend on: 8 % vs 5 % of the Overview number) | Subscriptions.swift:143 "discretionary cycle budget" |
| D15 | notification master default differs (iOS follows the price-alert ladder) | Nudges.swift:170-174 |
| D19 | where-it-goes slices sum 300, centre total 276 with a net-negative category | History.swift:76-80, HANDOFF.md:800 |
| A17 | assistant context has two budgets (2200 full-cycle, 660 this part cycle), both labelled | AskContext.swift:43-44, 61-62 (no decision recorded; labels distinguish) |
| C01 | card-account refund (30) is excluded, spend stays 120 (statement path gives 90) | HANDOFF.md:4462; BankSync.swift:92-96. Conflicts with the 2026-10-22 "money back nets" decision: Karan's call |
| C02 | own transfer out counts as spend 500 until the AI pass or review excludes it | Classifier.swift:84-87, HANDOFF.md:140-148 |
| C05 | Debts header says linked money "never counts as spending"; code counts it unless budgeted | Debts.swift:16-19 (header :8-9 is stale) |
| C08 | "paid back" with no matching payment goes to Other (-75) | Credits.swift:88-89 |
| C09 | Unplaced card sums absolute values (50) while Other nets -10 | no decision; two definitions |
| C11 | repeated identical same-day rows in one file arrive unticked | StatementImportSheet.swift:165,218 labels them |
| F14 | Shop weekly share uses all categories as denominator (0.15 for 300 of 2000) | Shop.swift:62 comment says "discretionary" |
| D8w | weekly reminders carry the figure from the last app open | Nudges schedule runs on open/leave (store wall) |
| D12t | Android treat has no on-device model | TreatModel.kt:21 (Karan, 2026-11-01), explorer quote, not re-read |

## Refuted
- D18 (lead): every `Cycle.totals` call site passes `categoryKeys` (26 of 26 by grep; the 5 multi-line calls checked). The mechanism (unknown category drops out of spent) is real but reachable only through X7.
- A10 / D-14: with cycle day 1 and month-end pay the salary for the November cycle lands on 30 Nov, inside the cycle, so "Salary not due yet" is true (case A10). With learning on, no message.
- D11 mid-cycle join: preview and first look both give 73.33 a day; only 28/29/31-day cycles differ.
- A8 (second half): Insights does fire the category warning for that input.
- D7 "first balance refresh from nil": `change(last: nil)` returns `.first`; no message claimed.

## Not reproduced / not examined
Search route vs result vocabulary (D-3), C-F5, F7, F11, F17, F18, F19, F22, F23, Voice/widget parity (D-10), concierge gating (D-11): not examined beyond the explorers' cited lines.
