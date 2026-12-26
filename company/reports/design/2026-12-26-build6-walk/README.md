# Build 6 walked against Flow 15: English, German (Austria), largest text

Design · 2026-12-26 · TestFlight build 6 (`e1793e4`), run in the iOS Simulator with a made-up statement (87 rows, 28 Aug to 12 Dec, pay on the 27th/28th).
Pictures are in `shots/`. File names below are under `native/ios/JadeApp/Sources/`.

**Result.** The sums are right: money in, money out and own transfers match the file to the cent. The problems are what the app says when it knows too little (no payments yet, or a statement that ends early), and the largest text size.

**Fix first:** 1, 2, 3, 4 and 5. They are wrong or unreadable numbers at normal text size. For someone who uses the largest text, add 7, 8 and 9.

None of the files behind findings 3 to 9 has changed on the main line since build 6. The main line did change contrast, tap targets and labels; those I did not re-walk.

## Ranked for the pilot

Numbers point to the tables below. "Flow 16" means Engineering already touches that screen in the approved build.

**Would stop someone**
1. **9**, only at the largest text: the ways to add data are out of view, and the Face ID sheet shows no button. Part Flow 16; the Face ID sheet is separate.
2. **8**, only at the largest text: the recap pushes Pause and Skip off the screen.

At normal text size, nothing I walked stops a pilot user.

**Would embarrass us: wrong or odd numbers in the first minutes**

3. **2**: anyone importing a file that ends before today is told they are spending less.
4. **4**: the first character is cut on the review sheet, the screen that asks people to trust the numbers.
5. **1**: €2.050 "left over" before a single payment is in.
6. **3**: a money warning in an empty app.
7. **10**: a false loss when the month start does not match pay day.
8. **5**: "€1,000" reads as one euro in German. History part: Flow 16.
9. **6**: "All your money €0".
10. **11**: the review sheet and History disagree by €89,90.
11. **12**: "€3.964 a week" with two days left.
12. **20**: English words in the German app.
13. **7**, only at the largest text: numbers broken in half in History. Flow 16.

**Can wait:** 13 to 17 (Flow 16 covers setup; Legal's line in 16 must be in that build), 18, 19, 21 to 26.

**Outside this walk, but close to the pilot:** a broker file put into the statement import is saved wrongly, and a damaged Excel file can crash the app (Engineering's finding, D9, still open). It matters if the tester tries their broker file there.

## High

| # | What happens | Where | Fix | Shot |
|---|---|---|---|---|
| 1 | **Expected pay is counted as money you have.** With no payments at all, Overview says "Net this month €2.050" and "€2.050 left over… Comfortable at this rhythm." | `JadeCore/MoneyModel.swift` ~122, 133; `JadeUI/LedgerHero.swift:130-137` | Leave expected pay out of the big number until it lands; show it as its own line. Flow 15 §1.4, D-founder-24 | en-05 |
| 2 | **A statement that ends early reads as spending less.** Last payment 12 Dec, today 26 Dec: "You're spending slower than usual by now, €332 less", alert "On pace", and Netflix "Still to come". | `JadeCore/Pace.swift:117` | Say "Your payments go up to 12 Dec. Add newer ones to see your pace." and make no pace claim after that day. Now a state in Flow 15 §2 | en-10, en-11 |
| 3 | **A brand-new app warns you.** No income, no payments, yet: "Getting tight: €0 left for 6 days." | `JadeCore/Insights.swift:111-118` | No alert until there is a payment; income typed in the plan is not enough | de-08 |
| 4 | **The review sheet cuts the first character on the left.** "87 payments" reads "37"; "€1.400,00" loses its €. Both languages, normal text size. At the largest size it is not cut. | `JadeUI/ImportReviewSheet.swift` ~160-183 (row inset 0) | Give the block the same left margin as the rows | en-08, de-10 |
| 5 | **Two ways of writing thousands.** Amounts say "€1.652", chart axes say "€1,000", the savings goal "€6,150". In German "1,000" means one euro. | `JadeUI/HistoryChartsUI.swift:39, 143, 193`; `JadeUI/SavingsUI.swift` | Use `Money.num` everywhere | de-12, en-12, en-17 |
| 6 | **"All your money €0" and "Bank €0"** when no balance is known. | `JadeUI/SavingsUI.swift` | Show no total until a balance is known; ask for one | en-17 |
| 7 | **Largest text: History breaks numbers in half** ("€1.6 / 52", "€3.45 / 0"), and axis labels print over each other. | `JadeUI/HistoryChartsUI.swift:20` and the month rows | Label above, amount below, as the Overview card already does; fewer axis marks | xl-01, 02, 03 |
| 8 | **Largest text: the monthly recap runs off the screen.** Card 2 pushes Pause and Skip out of view and clips its headline, on a timed screen. | `JadeUI/RecapView.swift` | Let the card scroll, keep the controls fixed, stop the timer at accessibility sizes | xl-07 |
| 9 | **Largest text: setup hides what matters.** Words break ("kenne / nzuler / nen", "Ausgabe / n?"). On "Wo finde ich deine Ausgaben?" the three ways to add data are below the fold and the only button in view is "Daten später hinzufügen". The pay-day field cuts its own text top and bottom. The Face ID sheet opens at half height with no button in view; two swipes in the simulator did not move it, and tapping its handle did. | `JadeUI/OnboardingFlow.swift`; `JadeUI/JadeRootView.swift:764` (main 767) | Cap the headline size; let the pay-day field grow; open the Face ID sheet at full height at accessibility sizes | xl-10, 11, 12, 14 |
| 10 | **A month start that does not match pay day shows a false loss.** Start left on the 1st, pay on the 27th: "−€1.578, more went out than came in". The app never suggests the fix; only a Settings switch does it. | Setup income step; Overview | After an import, offer once: "Your pay lands around the 27th. Start your month then?" | de-11 |

## Medium

| # | What happens | Fix |
|---|---|---|
| 11 | Review sheet totals differ from History: in €15.284,74 against 15.195, out €7.736,96 against 7.647. The gap is one €89,90 "Money back", counted as money in instead of lowering its category. The net is the same. `JadeCore/ImportReview.swift:50-51` | Same rule in both (D-founder-29) |
| 12 | Plan says "Free to spend / week €3.964" beside "2 days left" and "~1,0 weeks left". It invites spending a month's money in two days. `JadeUI/PlanUI.swift:82` | Under 7 days left, show the total only |
| 13 | Setup promises things that do not happen: "I set your savings aside first", "This shapes how cautious my numbers are" (the answer is not used). "Do you cover a gap with borrowed money? Yes, from my savings" contradicts itself. | Flow 16 choices S1, S6, S7 settle this |
| 14 | Setup without income ends: "Add your income in Settings to see your cycle budget. That's what you have to work with", which points at nothing. | "Jade still works from your payments. Add your income any time in Settings." |
| 15 | With income, "You're all set" says the figure is only your plan, then "This is what you have to work with". | Keep the first sentence only |
| 16 | Setup is not yet Flow 15's: no savings question, no "For planning only" line, and Legal's approved line under the ways to add data is missing (also on the main line). | Build with Flow 16 |
| 17 | Income step: with the keyboard up, the pay-day picker is hidden behind Continue (en-01). | Scroll it into view |
| 18 | The Overview figures miss by €1 when added by eye (5.630 − 928 − 725 shows 3.978; exact is 3.977,56). Merchants say December "Received €0" while the top card says 5.630, because one uses the calendar month. | Round the parts so they add up; Flow 16 choice H4 |
| 19 | The import list tags own transfers "Other", then the review says "Own transfer". The menu on a money-out own transfer offers only "Count it as spending". | Same tag in both; offer all kinds |
| 20 | German: "87 new (8 Geldeingänge)" (`JadeUI/StatementImportSheet.swift:220`); "e.g. 1200" (`JadeUI/OnboardingFlow.swift:352`); "€0,00/mo" (`JadeUI/OverviewCardsUI.swift:209`, `JadeUI/SubscriptionsUI.swift:78, 107`); "einen Kredit oder einer Person" (suggest „Ich zahle etwas zurück: eine Karte, einen Kredit oder an jemanden.“); "Anstupser aktivieren" (suggest „Hinweise einschalten“); "Einnahmen" used both for money in and for the kind Income (suggest „Einkommen“ for the kind); "Noch offen" and "Kommt noch" for the same thing. | As suggested |
| 21 | Largest text, review rows: words still break ("Überweis / ung", "Einnahm / en") and shop names are cut to "Umbu…" (xl-17). Last walk's M8 is only partly fixed: the amounts now fit. | Name on its own full line, kind below it |

## Low

| # | What happens |
|---|---|
| 22 | Old words remain: "cycle" / "Zyklus" (103 German strings), "fixed costs", "Two minutes closes it", "your tree banks what you saved"; Settings says "Budget" where the flow says "My plan". |
| 23 | English mixes "27 Nov" and "Nov 27". VoiceOver reads charts as "average 2.617, 2 Series". |
| 24 | The recap does not name its month, and offers "Start a new cycle" on day 26. |
| 25 | A way to add data picked at step 9 only opens four screens and one Face ID sheet later. "Add data later" is the only filled button there. |
| 26 | Largest text: the "Savings" chip sits off-screen with no hint; the Plan badge touches its edge; the search bar over the dark card is hard to read. History's "Average €55 a day" also spreads over days with no data. |

## Last walk's list (2026-12-14)

- **M7** (English "No" in German setup): fixed.
- **M8** (largest text): top card fixed; review partly (21); Face ID sheet still open (9).
- **M6** (made-up habits): fixed, the card is gone.

## Checked and right

- Overview 5.630 in and 1.652,44 out; "You kept €3.570 across the last 3" is 3.570,22 by hand; the recap's €3.450 matches History.
- With pay day set to the 28th, the month starts on the real salary of 27 Nov, and Settings says why.
- Own transfers stay out of every total and are noted separately. No "Don't count" in any menu.
- No German text is missing from the string catalogue (1.781 strings). The English that remains is in finding 20.
- The Overview top card, pace card, import list, review totals and Settings hold at the largest text.

## Not covered

Bank connection, Chats, Find and edit, a card-only user, foreign currency, dark mode, English at the largest text, VoiceOver by ear, a real phone.
