# Is it too complicated? Native screens review (D-founder-8), second pass — 2026-11-22

**Evidence labels.** One real data point (n=1): an early tester, a real user, found the savings tree content confusing, "Leafing out: …" in particular. Everything else is **my judgement from reading the code**, not user evidence. No simulator or emulator was run, and no screenshot was used for any verdict (the repo screenshots are dated 2026-10-21 and 2026-11-03 and predate the uncommitted savings tree). No code was changed. Web is out of scope.

## What changed in this pass

| Founder's five errors | Fix |
|---|---|
| 1. "Cut backup import from first run" | **Removed.** `BackupUI.swift:45` says the backup "opens on a new phone"; with no server copy, that door is how data comes back on a new or reset phone. The real defect is `ImportScreen`'s steps, which describe only the browser export: copy fix in item 9 |
| 2. t3 line false from 50-55% | Replaced; all five stages checked at both band edges (§3) |
| 3. Tier emoji and `leavesShown` | Removed. `leavesShown` no longer draws the Savings tree (`SavingsTree.growth`, `SavingsTree.swift:22`), and neither hero shows `tier.emoji` (no use in `SavingsUI.swift`, `ModulesScreens.kt`, `MoneyTree.kt`) |
| 4. "Autopilot checks in daily" | Checked against code and offering (§3b): true lines proposed, not a bare rename |
| 5. D-research-1 vs item 3 | Made to agree: item 3 is copy-only since Engineering confirmed the target, so D-research-1 covers items 1-6 and 9 |

New in this pass: the remaining iOS units, the Recap card words from core, Android differences (including 51 missing German strings), and a re-ranked top 10.

## 1. Coverage (built from the code)

Reproduce: `sh company/reports/research/2026-11-22-screen-coverage-table.sh counts` (list with file:line: `2026-11-22-screen-coverage.tsv`; strings per file: `sh 2026-11-22-screen-coverage.sh strings <File.swift>`). The code moved while I worked (141 → 142 view structs: Founder's new `StoryPauseButton`).

| iOS (`native/ios/JadeApp/Sources/JadeUI`) | Before | **Now** |
|---|---:|---:|
| `View` structs | 141 | 142 |
| helpers/components, not counted | 37 | 37 |
| **screens, sheets, cards, steps counted** | 104 | **105** |
| reviewed (strings and logic read from code) | 58 | **84** |
| partial (strings read, not every state): HistoryChartsUI 7 (five chart sections read; PeriodSheet and DrillSheet not), LegalScreen 1 (policy text itself not read) | 15 | **8** |
| line only: Max-held at launch (StockDetailUI 5, PriceTargetsUI 5, WatchlistUI 2), one-line verdict each, in §2 | (not reviewed) | **12** |
| not reviewed: `StoryPauseButton` (Founder's change today) | 31 | **1** |

All verdicts are from code. Android: see §5 (69 composables mapped to iOS counterparts by name; steps and card structure compared; screens not read one by one except where §5 says so).

## 2. Per screen: the question, how we do it, what is hard (J = my judgement), verdict, file:line

| Screen | Question | Today | What is hard (J) | Verdict | file:line |
|---|---|---|---|---|---|
| Overview verdict | What can I spend today? | Per-day number, "Yours per day", days left, strip Earned / Spent / Budget / Usual | Four numbers under the one; "Usual" unexplained | simplify: Spent + Budget only | `VerdictHero.swift:44-73`, `OverviewScreen.swift:180-184` |
| Overview cards | What else needs me? | Up to about a dozen cards, plus conditional ones | They compete with the verdict | simplify: one "needs attention" card at a time | `OverviewScreen.swift:250-488`, `OverviewCardsUI.swift:26-391` |
| "Same payment?" | Same bank and statement row? | Two long-sentence cards | Asks the user to arbitrate matching | simplify: auto-merge exact matches | `OverviewScreen.swift:385-401` |
| "Extra money came in" | Does it count? | Card + sheet + four verbs | A budgeting rule as a question | simplify: default keep-out, one "Count some" | `OverviewScreen.swift:457-521` |
| Savings | Enough saved? | See §3 | Two measures on one card | simplify | `SavingsUI.swift:136-212` |
| Plan | Can I afford what's coming? | "SAFE TO SPEND / WEEK", 4 stats | Per week here, per day on Overview | merge units | `PlanUI.swift:28,74-88` |
| Pause ("Sit with it") | Should I buy? | Days-of-spend and a countdown | Countdown can feel patronising | keep, test | `PlanUI.swift:208-222` |
| Subscriptions | What recurs? | Hero, per month/year, list, "price up" | Footer states the 12% rule | reword footer | `SubscriptionsUI.swift:49-96` |
| Debts | Who owes whom? | Hero, list, "Link a sender…" | Automation exposed as a concept | hide sender-linking under "More" | `DebtsUI.swift:27,167,196,297` |
| Smart Shop | Groceries due? | Weekly grocery budget + pantry | A second budget next to the cycle's | hide until first cycle | `ShopUI.swift:85-132` |
| Setup card | How do I get data in? | Four doors | Clear; closing line odd | keep, reword last line | `SetupAndEntry.swift:37-89` |
| Onboarding | How do I start? | 15 steps (14 without account); Android has the identical enum (`OnboardingScreen.kt:83`) | Long; story steps; modules and concierge choices too early; stale "Autopilot" | simplify to about 8 | `OnboardingFlow.swift:51,314-540` |
| First-run import | Restore my data | "Already use Jade? Import a backup" + 3 steps | **Keep the door.** Steps describe only the browser export; the "Encrypted backup" warning is jargon | reword steps (item 9) | `OnboardingFlow.swift:174`, `ImportScreen.swift:32-37,104-125` |
| Recap | How did the cycle go? | 6 cards, see §4 | Wording from core is jargon-ish | reword | `RecapView.swift:57-166`, `Recap.swift:84-163` |
| Connect bank | Can I trust this? | Trust step, "how it works", sign in, pick, period | Honest, necessary; long | keep | `ConnectBankFlow.swift:52-102` |
| Consent banner | Why is my data stale? | "access runs out", then "Renew the connection in Jade **on the web**, then bring the data over again." | Sends the user to a frozen web app; contradicts "renewing takes about a minute" in the bank flow | **reword (item 3)** | `ConsentBanner.swift:44`; `ConnectBankFlow.swift:57` |
| Stale banner | Is this number current? | "The number below has not changed since …, so it may not be about today." | Good | keep | `StaleBanner.swift:28-36` |
| History | Where did my money go? | 5 chart sections, period sheet, search-or-ask | Five charts for a "can I spend?" app; method-like footers | default to donut + transactions | `HistoryScreen.swift:45-190`, `HistoryChartsUI.swift:95,147` |
| Ask | Ask in words | Chat, chats list, "Changes by Jade" with undo | Good; the search/ask meta line | reword the meta line | `AskSheet.swift:13,102-114,268` |
| Statement import | Get a file in | Column picker, duplicate flags | Spreadsheet task | show the picker only on failed match | `StatementImportSheet.swift:100-115` |
| Corrections | Fix categories | "Sort them out", merchant review, currency fix | One rule repeated 3× | reword once | `CorrectionsUI.swift:74,147,165` |
| Categories | Add my own | "Keywords (optional): comma-separated, auto-file here" | Keywords field is advanced | keep, collapse keywords | `CategoriesUI.swift:129-135` |
| Notifications | Nudges | Switch, price alerts, quiet hours, test button | Fine | keep | `NotificationsUI.swift:79-134` |
| Modules | Tabs on/off | List incl. unbuilt ones | Shows features that do not exist; the "Plus" label | hide unbuilt rows | `ModulesUI.swift:82,128-136` |
| Profile | Who am I? | Display name, currency, "Your reasons" | "Your reasons" unexplained | reword header | `SettingsPagesUI.swift:22-50` |
| Budget | How is my budget set? | Income, fixed costs, invest goal, live line "€ income − fixed − invest = cycle budget", cycle start rule | **Clearest formula in the app**; the "up to 5 days early…" footer is long | keep, reuse that line on Overview | `SettingsPagesUI.swift:86-130` |
| Settings | Everything else | Flat list: banks, budget, profile, modules, debts, categories, notifications, account, lock, sharing, appearance, language, data, start over, legal | Long; two "Start over" variants with long warnings | group into 4 | `JadeRootView.swift:943-1030` |
| Login | First look | "See where your money goes. Keep it on your phone." / "Encrypted on your device. Only you hold the key." / Get started | **Good** | keep | `LoginUI.swift:38-58` |
| Account | Sign in | Explains an account is only for banks and Ask | **Good**; "Create your free account" implies others are paid | keep | `AccountUI.swift:27-31,104` |
| App lock | Lock the app | Face ID opt-in sheet, unlock screen | Fine | keep | `AppLockUI.swift:186-298` |
| Appearance / language | Look and language | System/Light/Dark; "Close Jade and open it again to see the new language" | Restart instruction is friction | ask Engineering whether a live switch is possible | `AppearanceUI.swift:94` |
| Backup export | Make a backup | Passphrase warning, Export | Warning is blunt and correct | keep | `BackupUI.swift:24-50` |
| Demo | Try it | "Try it with sample data", banner "Sample data, nothing saved" | Good | keep | `DemoUI.swift:20-50` |
| Purchase detail | One receipt | Link to bank payment, lines | Accounting rule in prose | reword | `PurchaseSheet.swift:32-47` |
| Receipt scan | Scan a receipt | Camera/photo/file, read on phone | Fine | keep | `ReceiptScanSheet.swift:133-139` |
| Portfolio | What do I own? | Value, invested, chart, return by holding, "How concentrated", "Diversification", "Which currencies" | Investor jargon in four headings | reword headings, keep disclaimers | `PortfolioUI.swift:211-413` |
| Not-built tab | (developer) | "Not built yet. Phase 2 builds screens in spine order. This one is specified in {spec}" | Developer text, shown if a tab is on but unbuilt | check it is reachable; hide | `JadeRootView.swift:869,892,1046` |
| *Max-held, line only* | | | | | |
| Watchlist | What am I watching? | Empty state tells the user to type a command to Jade | Command syntax in copy | Max-held; reword at launch review | `WatchlistUI.swift:67` |
| Price alerts | Tell me at a price | "Alert me at a price", "Let it go" | "Let it go" is cute, unclear | Max-held; reword | `PriceTargetsUI.swift:269,306` |
| Stock detail | Chart and Jade's read | "Charts, key stats and Jade's read are part of Max." | A Max sell line while Max is not sold at launch (D-gtm-1) | Max-held; hide the line | `StockDetailUI.swift:53` |

## 3. The savings tree in depth

What the card can show, top to bottom (iOS `SavingsUI.swift:136-176`; Android `ModulesScreens.kt:270-286`, same lines):

| # | Line today (EN / DE) | Why it confuses |
|---|---|---|
| 1 | `NET POSITION` / `Nettovermögen` (`SavingsUI.swift:140`, `strings.xml:905`) + the big number | Finance jargon. The code adds bank + portfolio + other savings (`Savings.swift:44`). Per Engineering, Debts are never subtracted and a connected card's balance is, so it is only partly "net". HANDOFF lists "includes Portfolio" as open for Karan |
| 2 | "bank accounts + portfolio + other savings" | Fine, but the tree below measures something else |
| 3 | Strip Bank / Portfolio / Other / **Total** (`SavingsUI.swift:151-154`) | "Total" repeats the big number |
| 4 | Tree drawing | Drawn by `SavingsTree.growth` (a smooth value, not a stage); nothing says what the leaves mean |
| 5 | "Grew since last time" / "You used some of your cushion. That's what it's for." | Kind; "cushion" is a third word for the same idea |
| 6 | **Stage title + line**, e.g. "**Leafing out** - Looking healthy - most of your safety net is here." | **The early tester's confusion (n=1).** "Leafing out" is a plant verb, not a money word; it is the 55-85% stage, yet a user cannot tell what comes before or after. In German it is "Treibt Blätter", one word from stage 2's "Treibt aus" (`de.json:61,69`). Titles use plant verbs, the lines use money words ("safety net"): two vocabularies at once. No number is attached to the stage |
| 7 | Progress bar; "37% of a 3-month safety net" is a VoiceOver label only (`SavingsUI.swift:166-167`) | A sighted user never sees the percent |
| 8 | "€x of €y · 3-month safety net, cash only" (`SavingsUI.swift:168`; DE "Notgroschen für 3 Monate, nur Bargeld") | "3 months" reads as 3 months of spending; per Engineering the target is 3 × (income − set-aside), Karan's decision, not spending. "cash only" conflicts with "Other savings: cash, other accounts" |
| 9 | "Only counts the accounts you've connected. Savings elsewhere? Add them" (below 30%) | Good intent, long |
| 10 | Four names for one idea: safety net / cushion / Polster / Notgroschen | Pick one |

Open, with Karan (Engineering will ask under D-founder-9): the target formula; and current-account money counts as safety net with no record of this cycle's bills being considered, so the bar jumps on payday and drains through the cycle (unexamined).

### Replacement copy (thresholds unchanged), checked at both band edges

Bands are in `Savings.swift:98-102` (<10%, <30%, <55%, <85%, else, capped at 100%). The lines make no fraction claim that fails inside a band.

| Stage (health) | EN title / line | DE title / line | Edge check |
|---|---|---|---|
| t1, 0 to <10% | **Just starting** / Every euro you keep counts. | **Gerade begonnen** / Jeder Euro, den du behältst, zählt. | true at 0% and 9.9% |
| t2, 10 to <30% | **Building up** / A small start. Keep going. | **Es wird mehr** / Ein kleiner Anfang. Bleib dran. | true at 10% and 29.9% |
| t3, 30 to <55% | **Under way** / A good part of your goal is saved. | **Gut unterwegs** / Ein guter Teil deines Ziels ist gespart. | true at 30% and 54.9% (no "less than half") |
| t4, 55 to <85% | **Over halfway** / More than half of your goal is saved. | **Über die Hälfte** / Mehr als die Hälfte deines Ziels ist gespart. | true at 55% and 84.9% |
| t5, 85 to 100% | **Well covered** / At or close to your goal. | **Gut abgesichert** / Dein Ziel ist erreicht oder fast erreicht. | true at 85% and 100% |

Other lines (my pick of "Notgroschen" is Karan's call):

| Where | EN | DE |
|---|---|---|
| Big number label | All your money | Dein Geld insgesamt |
| Under it | accounts + portfolio + other savings | Konten + Depot + sonstiges Erspartes |
| Tree heading (new) | Your safety net | Dein Notgroschen |
| Number line | €x of €y goal | €x von €y Ziel |
| Visible percent by the bar | 37% of your goal | 37 % deines Ziels |
| After a dip | You used some of your safety net. That's what it's for. | Du hast etwas von deinem Notgroschen genutzt. Dafür ist er da. |
| Hint (below 30%) | This counts only the accounts you connected. Savings somewhere else? Add them. | Zählt nur deine verbundenen Konten. Ersparnisse woanders? Hier hinzufügen. |

No "covers N months" anywhere. Dropping the "Total" cell is a code change; the table above is not.

### 3b. "Autopilot checks in daily" checked against code and offering

- Code: `cycle_check` is Free 1 per week, Plus 1 per day, Max 1 per day (`supabase/functions/_shared/entitlements.ts:41`); the weekly window reopens next Monday (`:74`). So "checks in daily" is true for Plus, and "Autopilot" is a stale name for it.
- `product/offering-2026-10.md` does not mention the cycle check at all, so the line is a behaviour promise the offering does not make: Finance/GTM should add it before store copy repeats it.
- iOS shows it at `OverviewCardsUI.swift:390` (string in `Localizable.xcstrings`). **Android shows different words**: "This week's cycle check is used. It comes back on your next plan period." (`strings.xml:845`, used at `AiCards.kt:57`), and "next plan period" is jargon.
- Proposed true line, both platforms, Free week used: EN "This week's check is used. The next one unlocks {date}. Plus gives one a day." / DE "Der Check dieser Woche ist verbraucht. Der nächste ist am {date} dran. Mit Plus gibt es einen pro Tag." Plus or Max, day used: keep "Today's check is done - a fresh one arrives tomorrow." (true: resets +1 day, `entitlements.ts:73`).
- The same stale name sits on the onboarding bank door: tag "Autopilot" and "Part of Autopilot, the paid plan." (`OnboardingFlow.swift:437-438`, `strings.xml:674`) → tag "Plus", "Part of Plus." Bank sync is Plus (3 banks) per the offering table.

## 4. Recap cards: the words from core (`Recap.swift`)

Karan is looking at this screen. Six cards:

| Card | Today | What is hard (J) | Replacement EN / DE |
|---|---|---|---|
| Verdict (`:84`) | "The verdict" / "You closed €X under/over." | Fine | keep |
| Shape (`:91-108`) | "Where it went" / "Your biggest was X." / "X moved most — €n up on last cycle." | Fine | keep |
| Surprise (`:124`) | Label "You may have missed", big "3×", "Netflix appeared 3 times — €30 in total." | "3×" alone is cryptic; "appeared" is vague | label "Worth a look" / "Schau mal hin"; line "Netflix charged you 3 times — €30 in total." / "Netflix hat dir 3-mal etwas abgebucht – insgesamt €30." |
| Streak (`:129-134`) | Label "The series"; "Cycle one. Jade will keep count from here."; "Streak reset. Best so far: 3."; "N cycles in a row at or under."; "Best run: N." | "series" vs "streak" (two words); "at or under" does not say what; "reset" is harsh | label "Your streak" / "Deine Serie"; "N cycles in a row within budget." / "N Zyklen in Folge im Budget."; "New start. Your best is N cycles." / "Neuer Anfang. Dein Rekord: N Zyklen." |
| Harvest (`:151`) | "€40 under budget. Your tree banked it." | "Banked" implies money moved to savings; the tree shows savings health. Does the harvest change the tree? A question for Founder/Engineering | EN "€40 under budget. Your tree gets a coin." / DE "€40 unter Budget. Dein Baum bekommt eine Münze." |
| Mood (`:135-163`) | "And you?" "How do you feel about how this cycle went?" with Rough…Really good | Fine | keep |

## 5. Android (differences from iOS)

- **Structure:** same 15-step onboarding enum (`OnboardingScreen.kt:83`); 69 Screen/Sheet/Card/Dialog/Flow/Page/Step/Section composables map to the iOS units by name. The Savings card has identical copy (`ModulesScreens.kt:264-290`).
- **51 English strings have no German version** (`values/strings.xml` 914 keys, `values-de` 863). iOS has none missing (1,501 keys, 0 without `de`, checked). Three look intentionally the same (`app_name`, `pf_name` "Name", `pf_pl` "P / L"); **48 will show in English to a German user**. Notable: the login headline `lg_line`, `bk_continue` "Continue to your bank", `consent_renew`, `cs_gate`, the discover and receipt notices, `crowd_toggle`. Full list with the English text: `2026-11-22-android-missing-de.txt`. Reproduce: `comm -23` of the two sorted `<string name>` lists.
- **Android-only friction:** before the first question, a card "One download before your first question … It is 135 MB, once. Wi-Fi is a good idea." (`strings.xml:599,601`, `AskUI.kt:225`). Honest and well written, but a 135 MB wait before the first useful answer, and iOS has no equivalent. A product decision.
- **Different words for the same gate:** `cs_gate` vs iOS (§3b).
- Not done: reading every Android screen's copy one by one. Parity is structural, not proven line by line.

## 6. Top 10, re-ranked after the full pass (confusion removed against effort)

Every file:line below was re-opened on 2026-11-22.

| # | Change | Before → After | Where | Type |
|---|---|---|---|---|
| 1 | Translate the 48 English strings on Android | German users see English (login headline, bank, consent, cs_gate) → German | `values-de/strings.xml`; list in `2026-11-22-android-missing-de.txt` | copy-only; launch markets are DE and AT |
| 2 | Savings tree stage names and lines | "Leafing out / Looking healthy - most of your safety net is here." → "Over halfway / More than half of your goal is saved." (all five in §3) | `Savings.swift:98-102`; `MoneyModules.kt:316-320`; `Localizable.xcstrings`; `de.json:54-71` | copy-only; **ships together with item 4**, because the new lines say "your goal" and today only VoiceOver shows it |
| 3 | Stale "renew on the web" | "Renew the connection in Jade on the web, then bring the data over again." → a Reconnect button, same as the Flow 07 lapse card (`OverviewScreen.swift:345-350`). Design's EN+DE lines: "{n} days left. Reconnecting takes about a minute." / "Noch {n} Tage. Neu verbinden dauert etwa eine Minute." Corrected 2026-11-24 after Design's review: I had asked for a Settings path; the button is the right fix and the "no bank rail" comment at `ConsentBanner.swift:8-12` (also `StaleBanner.swift:11-14`) is itself stale | `ConsentBanner.swift:8-12,44` | **small build, not copy-only**; Engineering to confirm a same-bank reconnect does not duplicate transactions |
| 4 | "NET POSITION" + visible goal | "NET POSITION" → "All your money"; VoiceOver-only "3-month safety net, cash only" → visible "37% of your goal" and "€x of €y goal" | `SavingsUI.swift:140,166-168`; `strings.xml:905,911` | copy-only |
| 5 | Retire "Autopilot"; make the checks line true | See §3b | `OnboardingFlow.swift:437-438`; `OverviewCardsUI.swift:390`; `strings.xml:674,845` | copy-only (offering to add the cycle-check line) |
| 6 | Recap words | "The series", "Streak reset", "at or under", "Your tree banked it" → §4 table | `Recap.swift:124-151` | copy-only, but ship "€40 under budget." alone; hold "Your tree gets a coin" until Engineering says whether the harvest changes the tree (Design: it is a metaphor, unproven) |
| 7 | One unit for the headline number | Overview "Yours per day" vs Plan "SAFE TO SPEND / WEEK" → day everywhere, week as a sub-line | `VerdictHero.swift:45`; `PlanUI.swift:74` | product decision |
| 8 | Onboarding from 15 steps to about 8 | story steps, goal, stability, gap, concierge, modules moved after the first look | `OnboardingFlow.swift:51`; `OnboardingScreen.kt:83` | product decision (Design owns the flow) |
| 9 | Import-backup steps match what a person really has | "Open Jade in your browser, and go to Settings → Backup." → "On your old phone or the web app, open Jade → Settings → Portable backup → Export, and choose a passphrase."; info line "The plain "Encrypted backup" export will not open here. It is sealed with a key that never leaves the device that made it — which is the point of it." → "Only a Portable backup opens here. A plain Encrypted backup stays tied to the phone that made it." | `ImportScreen.swift:104-125` | copy-only (replaces the removed "cut" item) |
| 10 | Fewer numbers under the verdict | strip Earned / Spent / Budget / Usual → Spent / Budget | `OverviewScreen.swift:180-184` | product decision |

Next three, not top 10: History default view (donut + transactions, other charts under "More charts"; footer "Calendar months. Transfers and anything marked not counted are left out; refunds come off the shop." → "Transfers and items you marked not counted are left out.", `HistoryChartsUI.swift:95`); Debts sender-linking under "More" (`DebtsUI.swift:167,196`); the 135 MB Android download (§5).

Copy-only: 1-6 and 9. Product decisions: 7, 8, 10.

## 7. Cheapest real test (early tester first)

One screen, the Savings card, 10 minutes, on her phone with her own numbers or a demo copy.
1. Without help: "What is this number at the top?" (target: she says all her money, not net worth).
2. "Is your safety net big enough? How do you know?" (does she find the goal and the percent?)
3. Point at the stage line: "What does this say about you?" Ask what comes before and after.
4. "If you saved €100 tomorrow, what would change on this card?"
5. Two versions on paper (today vs §3); which would she use and why.
Then 4-5 more people, including one Austrian on 14 salaries. n=1 is not a finding; five matching answers would be.

## Decisions and open questions

- **D-research-1 (recommend yes):** ship items 1, 2+4 (together), 5, 6 (without the harvest line) and 9 as copy-only on both platforms; item 3 is a small build (Reconnect button), not copy.
- **D-research-2 (Karan's call):** which of items 7, 8, 10 to design first; I recommend 7 (one unit).
- Engineering to answer: whether a same-bank reconnect duplicates transactions (item 3); whether the recap harvest changes the savings tree (§4); whether the language switch can apply without a restart.
- Finance/GTM: add the cycle-check limits (Free 1 per week, Plus 1 per day) to the offering if the line stays.

## Cross-review by Design, 2026-11-24
Approve: 1, 4, 5, 9, 10, and 7 (already Flow 03's rule, so drift, not a new decision). Block as copy-only: 3 (now a Reconnect button). Block: the harvest line in 6. Condition: 2 ships with 4. Item 8 is Design's; order is Founder's StoryPace work, Design's revised Flow 01, then the build. Text: `design-reports/2026-11-24-research-simplicity-review/README.md` in the shared notes folder.
