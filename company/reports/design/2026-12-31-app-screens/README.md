# App screens: report (Design, 2026-12-31)

Page: product/app-screens/README.md on claude/co-design-a0a486. Built from Engineering 18d912f2, made-up data only.

206 pictures against 195 planned.
- Missing from the plan: Lock Screen widget (simulator does not open the editor), "Link a sender to a loan" (nothing opens it).
- Combined: small and medium widget in one picture.
- Extra: 14 pictures of lower parts of long screens and states not in the plan.
- Checked: 206 links, 206 files, none broken, none unlisted; all 600 px wide; old demo name not found in the page text or file names.

## History (f727f436) and Customise History
- Order on screen is as decided: picker, chart, figures, payments, More charts last.
- Up arrow on "Money in and out" does nothing: confirmed. Recommend greying it out, as the first row's up arrow already is.
- The list names "This cycle" first, but the screen shows the chart before the figures. "This cycle" means both the picker and the figures.
- "as of" with the figures: read in the code (HistoryScreen.swift:202), NOT seen on screen. The chart above it carries no date. Recommend the date beside the picker, so it covers chart and figures.

## Where the screens contradict APP_BRIEF.md / APP_SPEC.md
1. "There is no budget": Smart Shop shows a weekly budget and "157% used", Subscriptions "4% of budget", Settings has "Budget".
2. Free to spend = one formula: Plan also subtracts planned costs (298 against 548 on Overview); widgets show 873.
3. "One name per idea": Net this month / Left over / Left this cycle, and others.
4. "Each change can be undone", "a log of changes with undo": the log has no Undo, and Undo in a chat is gone after the app reopens.
5. Max "stays hidden until it is sold": the Free pictures say "part of Max".
6. Spec section 7 lists bank connection and account IDs on the server; the bank page says "Nothing financial".
7. Spec's known faults include "0 % of budget"; the pictures show 4%.
