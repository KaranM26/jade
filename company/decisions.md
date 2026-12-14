# Jade Co. — decision log

One line per decision Karan made in the Founder session. Newest last.

| Date | Id | Decision | Asked by |
|---|---|---|---|
| 2026-11-02 | D-0 | Company set up: departments as sessions, fully autonomous on own branches, nothing external without Karan. Markets AT+DE launch, SI+DK test. | founder |
| 2026-11-02 | D-engineering-1 | Worktree depts write state/reports to the shared notes folder; Founder syncs. No hook exception. | engineering (settled by Founder, operational) |
| 2026-11-02 | D-finance-1 | Yes: Tech Radar runs Mon + Thu 07:30 instead of daily (schedule updated). Karan: "Yes, Mon + Thu". | finance |
| 2026-11-03 | D-finance-2 | No Max: stay on Pro. Karan: "I do not need Max plan". | finance |
| 2026-11-03 | D-finance-3 | Company may use up to 75% of Karan's weekly Pro limit (was 25%). Karan: "you can use 75% of my weekly tokens". Finance re-set caps 2026-11-03 (state/finance.md). | Karan |
| 2026-11-03 | D-security-1 | Yes: run ask-finly evals --repeat 5 (~$0.58 est.); routing + fence guard decided after. Karan: "Running it". | security |
| 2026-11-03 | D-security-2 | Yes: ask-finly prompt fix (current_price optional in action 3, fence sentence) + server guard, built on security's branch, no deploy; proven by act-holdings --repeat 10 (bar 10/10) then a --repeat 5 rerun. Karan: "Yes, build it". | security |
| 2026-11-03 | D-security-3 | Shipped: patch applied on android-cloud-features, offline tests 32+13 pass, commit 1e9a8a0, `ask-finly` deployed to agdzhjmtainufezpgamx. Karan ran every step himself. Smoke test in app pending. | security |
| 2026-11-03 | D-security-5 | Yes: loosen the eval plain-answer word cap to ~170 (house style; not a prompt change). Karan: "Yes, both". | security |
| 2026-11-03 | D-security-6 | Yes: build router `routeFor` (pure, offline-tested, default Sonnet, no telemetry) on a branch cut from 1e9a8a0, then a --repeat 10 rerun (~$0.90) before shipping; ship is a separate decision. Karan: "Yes, both". | security |
| 2026-11-03 | D-security-7 | Haiku first for EVERY Ask question; Sonnet only (a) as the one-shot redo when Haiku drops/breaks an action block (settle) and (b) for research mode (web search, untested on Haiku). Replaces the allow-list router. Evidence: 22:23 run regraded at 170 cap, Haiku 115/115. Check before ship: offline tests + --model routed --repeat 5 (~$0.15). Karan: "Yes, do that". | security |
| 2026-11-03 | D-security-8 | cycle_check (end-of-cycle summary + recap check-in) also goes to Haiku, as built in 4422fdd; no eval cases yet. Karan: "No, Haiku too". | security |
| 2026-11-03 | D-design-1 | Explore a gradient app logo (within the decided moss family / coin-forest icon); show options, Karan picks before anything ships. Karan: "we should use some sort of a gradient ... most app logos do have a gradient and they look cooler than static colours". | design |
| 2026-11-03 | D-design-2 | Check Android home-page motion (emulator animator scale is 0, so set it to 1 first) and say what motion exists vs iOS and whether anything is needed. Karan: "for android on the home page is there no motion, or do we need something for the motion?" | design |
| 2026-11-03 | D-design-1 | Icon = B · Canopy light (radial #8C9C62 → #45522F → #232B19, top-lit pale-moss leaf #D8EAB0 → #93AF6E). Engineering ships it on iOS + Android from company/reports/design/2026-11-03-gradient-icon/ (b-canopy-light*.svg, options.json). Karan: "B · Canopy light". | design |
| 2026-11-03 | D-design-3 | Add the Android <monochrome> icon layer (themed icons, Android 13+) from company/reports/design/2026-11-03-gradient-icon/monochrome.svg, with the Canopy light icon. Karan: "Yes, add it". | design |
| 2026-11-05 | D-finance-4 | Yes: Enable Banking wording corrected to €500/month Y1 incl. 1,000 accounts, €0.50/account/month, in charter.md and product/offering-2026-10.md; prompt.ts cache-read comment corrected to $0.10/MTok (Radar). Karan: "Yes, correct them". | finance |
| 2026-11-15 | D-gtm-1 | Yes: launch Free + Plus only; no Max, Discover or Pulse at launch. Karan: "Yes to all" (Fri brief 2026-11-13). | gtm |
| 2026-11-15 | D-legal-4 / D-security-12 | Yes: account deletion before public launch. Security's draft FK cascade migration (co-security-router@aeda37d) is run by KARAN in the SQL editor, after he checks its step-1 orphan counts. Karan: "Yes to all". | legal+security |
| 2026-11-15 | D-security-13 | Yes: build a `delete-account` edge function + in-app delete flow on iOS and Android; journey/flow designed FIRST (Design), then Security builds the function, Engineering the screens. No deploy without Karan. Karan: "Yes to all". | security |
| 2026-11-15 | D-legal-1 | Yes: Pulse may send units + buy price to Anthropic; the privacy policy must disclose it. Separately `categorize` stops reading `account_holder` server-side (web-only sender). Karan: "Yes to all". | legal+security |
| 2026-11-15 | D-legal-2 | Yes: no Max live prices/charts on free market-data keys; Finance costs licensed plans before Max launches. Karan: "Yes to all". | legal |
| 2026-11-15 | D-legal-3 | Yes: Discover held from launch until a lawyer clears it. Karan: "Yes to all". | legal |
| 2026-11-15 | D-gtm-2 | Yes: separate de-AT store localisation. Karan: "Yes to all". | gtm |
| 2026-11-15 | D-finance-6 | Yes: Karan reads output tokens per request in the Anthropic console for one week. Karan: "Yes to all". | finance |
| 2026-11-15 | D-finance-5 | Yes: only PDF/AI parses count toward the Plus statement cap, lowered to 5/mo (CSV/XLSX unlimited), after Engineering confirms what entitlements.ts counts. Karan: "Yes to all". | finance |
| 2026-11-15 | D-security-9 | Yes: routed eval check (`--model routed --repeat 5`, 26 cases, ~$0.20) from the security worktree; shipping is still Karan's deploy. Karan: "Yes to all". | security |
| 2026-11-15 | D-security-10 | Yes: cap ask-finly input (64 KB body, ≤20 text-only history entries, ~3000 max_tokens non-research after evals, continuation paid-only); Karan deploys. Karan: "Yes to all". | security |
| 2026-11-15 | D-security-11 | Yes: AI actions keep Undo, add clamps, confirm only update_profile/fixed_expenses. Karan: "Yes to all". | security |
| 2026-11-15 | D-founder-1 | Yes: Engineering fixes the iOS crash at AskActions.swift:183 (Int() before clamp). Karan: "Yes to all". | security |
| 2026-11-15 | D-founder-2 | Moot: Legal and GTM ran their weeklies 2026-11-12/13. | founder |
| 2026-11-15 | D-founder-3 | Yes: re-send the engineering weekly (Mon 11-09 dispatch never arrived). Karan: "Yes to all". | founder |
| 2026-11-15 | D-founder-4 | Yes: fix price-floor.py section 3 (free tier on Haiku: pdf 0.005, cat 0.0013). Karan: "Yes to all". | finance |
| 2026-11-22 | D-founder-7 | Slow the recap story and the onboarding story, and let the user pause both; iOS + Android. Founder session builds it in the main checkout (the recap files hold uncommitted work). Karan: "the story moves wayyy too fast, we need to slow it down and also give the user an option to pause the story. Same for the onboarding setup." | founder |
| 2026-11-22 | D-founder-8 | Research reviews every screen: how we do each thing and whether it is too complicated. Report and proposals only. Karan: "I want the research team to go through all my screens and - figure out how we are doing everything, and whether we are doing things that are too complicated perhaps? I got feedback from [an early tester] that they found the savings tree content to be a bit confusing especially the "leafing out: ......"" | research |
| 2026-11-22 | D-founder-9 | Engineering reviews the app's logic for complexity and how to simplify it. Report and proposals only. Karan: "I want the engineering team to think through the logics we have, look at complexities and figure out how to simplify them a bit? It is a finance tracking app, it should feel easy and seamless not complicated" | engineering |
| 2026-11-24 | D-engineering-4 | Yes: build package A first (3 iOS crashes, iOS amount parser + 2-decimal prefills, X3, X6, X7, X8/X9, X15, iOS Renew/Reconnect after Security checks the connection cap, 50 Android German strings), iOS + Android, per company/reports/founder/2026-11-22-simplify.md. Founder builds in the main checkout (Engineering's worktree lacks the uncommitted tree work); Engineering's fix 5043352 is re-applied by hand, its branch is not merged. Karan: "Yes, bugs first". | engineering |
| 2026-11-24 | D-engineering-5 + D-research-1 | Yes: package B after A (wording/logic that changes no amount; harvest line "€40 under budget." alone; backup import stays in first run). Karan: "Yes, bugs first". C (6–10) and D (D-research-2) not answered: still waiting. | engineering+research |
| 2026-12-13 | D-founder-10 | Pause lifted: all Jade Co. scheduled tasks resume (paused 2026-11-29). Karan: "I am back please start all activities" | all |
| 2026-12-13 | D-founder-11 | Paid Apple Developer account purchased (may take time to reflect). Prepare a TestFlight trial for a few of Karan's friends starting today; Founder does all the prep work. Karan: "I have also finally purchased an apple developer account. I want to share a trial with a few of my friends starting from today. Can we do all the prep work? The dev account might take a little time to reflect" | founder, engineering, legal, gtm |
| 2026-12-13 | D-founder-12 | Friends trial uses INTERNAL TestFlight testers; iPhone only for the first round. Karan chose "Internal (Recommended)" and "iPhone only now (Recommended)". | founder |
| 2026-12-13 | D-legal-5 | APPROVED: build the AI permission sheet now (Design's Flow 14), iOS first for the friends trial, Android after (parity rule). Karan chose "Build D-legal-5 now" over keeping friends signed out or holding the calls off. | founder, design, engineering, legal |
| 2026-12-13 | D-founder-13 | iOS bundle id becomes `app.jade.mobile` (was `app.finly.mobile.preview`; no App Store record exists yet, so nothing live breaks). Karan: "can we change the name to app.jade.mobile?" The `com.karan.finly://` URL scheme and the keychain service string stay. Android `app.finly.mobile` unchanged unless Karan says. | founder |
| 2026-12-14 | D-founder-14 | No company for now: Karan works as an independent developer and forms a company only once the app shows it can earn. So D-board-2 / D-gtm-3 (entity this week) = no; D-gtm-7 (INVEST 2026) = no-go; FFG (D-gtm-6) = not now. Karan: "I am not registering the app as a company yet. I am working as an independent developer at the moment, I will create an actual "company" once I see some potential with the app monetising." | all |
| 2026-12-14 | D-founder-15 | The friends pilot gets the full app: friends sign in, Karan comps them to Max, pays their AI use, and sets them up with Enable Banking SANDBOX accounts; market data stays on the current test API while it works. Karan: "I am currently running a test pilot with selected friends with whom I can set up even enable banking accounts in the sandbox environment. I will provide them with AI credits myself, I will also offer the max plans to them for trial (the test api for stocks works until then). I want my friends to be able to use the app in it's complete glory." | founder, engineering, legal, security, finance |
| 2026-12-14 | D-founder-16 | Build account deletion in the app (Design's Flow 13; covers D-security-14's `delete-account` function). Karan: "Can we create a delete account logic in the app?" | founder, security, design, legal |
| 2026-12-14 | D-founder-17 | Pilot banks stay on the PRODUCTION Enable Banking app; Karan sits with each friend and connects their bank himself. Overrides Legal's "sandbox only" condition (2026-12-14 review, item 4) for this pilot. Karan: "the production means that we can still use it (I will sit with them to do it manually)" | founder, legal |
| 2026-12-13 | D-founder-18 | Paid Apple Developer team active; Karan's iPhone runs a 1-year development build; widget (App Group `group.app.jade.mobile`) and Sign in with Apple + Google built. Karan: "Can we ensure that my jade app is installed on my phone and it does not delete by itself in 7 days? Also, let's add the login via google and apple id, and the widgets we had discussed?" | founder, engineering, security |
| 2026-12-13 | D-founder-19 | Categorisation rework (plan approved): salary never silently filed as own transfer; after each import a review screen shows NEW merchants/senders grouped with suggested categories to confirm or change; Ask Jade on that screen (new `set_credit_kind` action); fix keyboard suggestions in the Ask box. Karan: "The user needs to be shown an option to categorise the transactions themselves when the import happens in the first place … (group the merchants for categorising them)"; answers: new merchants only; keyboard bug = Ask Jade box. | founder, engineering, design |
| 2026-12-13 | D-founder-20 | Voice for Ask Jade = speak to Jade: on-device speech-to-text (SpeechAnalyzer), no audio leaves the phone, transcript shown before sending; replies stay text. Karan: "can we figure out how we can add voice to this ai assistant?" — answer "Speak to Jade (Recommended)". Privacy policy wording for on-device speech goes to Legal as a draft. | founder, engineering, legal |
| 2026-12-13 | D-founder-21 | FEATURE FREEZE + launch-readiness pass before the friends pilot. Research defines the day-one jobs and a real-user task script; Design walks every job on the native app (iOS) and ranks the gaps ("would this stop or embarrass a pilot user"); Engineering builds a realistic pilot data fixture, then fixes ONLY the ranked list after Karan picks. No new features (AI actions, widgets, invest, voice polish) until every job passes. Nothing on the spine is built from a chat message without a flow doc + Design review. Brief: company/reports/founder/2026-12-13-launch-readiness/BRIEF.md. Karan: "we have over engineered the categorisation but are missing the most basic and functional capabilities … We need the flows to be thought through and researched" → "Start the launch-readiness pass now". | research, design, engineering, founder |
| 2026-12-14 | D-founder-23 | Before any fix batch: (1) a user journey map of EVERY flow, as wireframes, reviewed one flow at a time with Karan to find what is missing; (2) a map of the setup logic, above all how fixed costs are calculated and shown; (3) charts must show ALL spending, fixed included (rent, gym, internet next to eating out), month by month against what came in. Batches 1-3 (D-founder-22) wait. Founder builds the map; Design reviews. Karan: "I want to see all the user journeys and flows once … the fixed cost calculation and portrayal is very confusing still. Then not showing expenses in the charts also makes it difficult … Before we go with the batches you recommended I want us to tackle this" | founder, design |
| 2026-12-14 | D-founder-24 | Money model agreed (product/journeys/all-flows §1.5-1.7). M1 YES: ledger, every payment in / out / moved, month = in − out = left over; budget formula + hidden chartsIncludeFixed switch go. M2 CHANGED: bills vs everyday is a default per category that the user can change (bills can vary: utilities; debt to family is sporadic); a NEW standard category set (the proposed one; no Gambling/Gaming as standard) plus custom categories. M3 YES + an optional plan: when the user sets what they intend to save, show what is still free to spend. M4 YES for own-account transfers; credit cards: EU bank APIs rarely give card statements, users upload them at the end of the card cycle, so the card bill counts as spending until that card's statement is imported, then the purchases replace it. M5 YES (month chart). M6 CHANGED: keep the setup questions (income, savings, bills, stability, gap) to help plan the month and the future; they feed the plan only, never the ledger. F4: rows repeated inside one statement are real payments and must never be skipped (new B14). Rest of the journey + suggestions approved. Karan: "M1 yes / M2 - Not all categories can me standardised … / M3 - Yes, however the budget could be a nice thing to have … / M4 - Yes to transfer to own accounts, spending on cards can be a tricky one … / M5 - Yes / M6 - … perhaps keeping these questions help … In f4 journey why do we have the duplicates skipped thing? … I do like the rest of the journey and the suggestions you have made." | founder, design, engineering |
| 2026-12-14 | D-founder-25 | Flows reviewed and approved. Hand the agreed money model + flows to Design (flow docs) and Engineering (spec/verify), AND Founder starts building the code overnight in the main checkout, after a backup of the current version. If the session hits its usage limit, Founder may resume on its own as soon as the limit resets. Scope = D-founder-24 + B14. Still never deploy, never commit or push without Karan's word, never touch production data. Karan: "I have reviewed the flows, hand it over to design and engineering. I am going to sleep now, I want you to start working on the code as well through the night. Just keep a backup of the current version and then start with the next steps and changes, if you run out of credits in this current session, as soon as the session resets you have my approval to start working on it again" | founder, design, engineering |

- 2026-12-14 04:05 · D-founder-25 (executed) · Overnight build of the D-founder-24 money model on iOS, done and installed; nothing committed or deployed. Implementation choices made under Karan's go-ahead ("start working on the code as well through the night"), each to confirm:
  - (a) card bill covered = one import batch summing to the bill ±1% within 2 months;
  - (b) the debit "moved" words exclude Aufladung/top-up;
  - (c) gambling/gaming kept as legacy keys;
  - (d) new keys withheld from merchant-dict contribution until Karan signs off on the server list.
  Report: company/reports/founder/2026-12-14-overnight-build/MORNING-SUMMARY.md

- 2026-12-14 · D-founder-26 · Karan: there should be no "Don't count" option. A ledger is about transparency ("The option to 'don't count it' should not exist I think, it creates confusion… It's a ledger, book keeping is about transparency"; "Oh yeah the moved stays"). The decision:
  - Every payment is In, Out or Moved. Moved is shown, with its reason.
  - Borrowed money counts as money in.
  - The debt rule that skipped budgeted repayments goes.
  - Duplicates are shown as "same payment as…".

- 2026-12-14 · D-founder-27 · Karan: "Let's hold on for android for the time being. Keep the decision log so we know what is pending for android." Android work is paused. Everything Android owes iOS goes in docs/plans/ANDROID_PENDING.md the day it lands on iOS. State at the hold: claude/co-engineering-android-money @ 4f68dce (not merged).

- 2026-12-14 · D-founder-28 · Karan: "Go with Design's rule for the other screens." The secondary screens compare what happened with what happened; no budget is built from the plan. The rules, with Engineering's three notes:
  - Pace: everyday spending so far vs the usual by this day, averaged over past cycles. No history means no line, and the word "over" is never used.
  - Alert: fires when left over (the hero's number) goes below €0, or below the savings goal if one is set. It stays quiet while pay is still expected.
  - Recap opens on the month statement; "You closed €X under" is gone.
  - Insights use the same lines.
  - The Plan tab alone uses plan figures, labelled as the plan.

- 2026-12-14 · Karan's answers to the open list (answered via the Founder question cards):
  - **Commit:** "Commit now". The iOS money-model work (D-founder-24 to 28), the company docs, docs, product and the ask-finly files are committed to android-cloud-features. The Android Package A/B files and the untracked `delete-account` function (D-security-14, not approved) stay uncommitted.
  - **Credit card default group:** "Everyday". This keeps the build as it is; Design updates the flow doc.
  - **D-security-15 APPROVED** as proposed:
    - merchant-dict SHARES utilities, phone_internet, insurance, fun and transport;
    - it KEEPS OUT housing, debt_repayments, credit_card, health, household and cash;
    - it STOPS accepting gambling and gaming.
    - Server list plus the iOS Crowd list. Karan redeploys merchant-dict. Android is logged in ANDROID_PENDING.
  - **D-engineering-11 APPROVED, "Yes, start now":** ledger-v1.json, the shared iOS/Android test data, made from an independent Python reference. Tests only, on Engineering's branch.
  - **Legal setup line:** "Use it". Design places Legal's EN/DE "what leaves the phone" line, with its link to the draft policy.
  - **Apple age rating (D-founder-6):** 4+ in the store from honest answers, 18+ kept in the terms. Karan submits by 2027-01-12.
  - **Personal care (Design a):** change the doc. "Household & personal care" stays one category.
  - **Savings tree (Design c):** it grows with money MOVED to savings (transfers to your own savings), no longer with "under budget".
  - **Schedule gap 11-27 to 12-13:** Karan shut the runs off himself for two weeks. Not a fault; closed.
  - **D-radar-1:** closed. Karan handles Enable Banking himself; the draft stays in reports/radar/2026-12-14-sweep.md.

- 2026-12-14 · D-founder-29 · Karan: "yes, merge them into Money back". Refund and Paid back become ONE choice, **Money back**: money that came back to you, put against what it was for.
  - It nets the matching shop's category, or else the most recent payment at least as big in the 30 days before (a person paying back a share), or else Other.
  - The review offers Income, Money back, Moved, Loan.
  - Rows already stored as refund or repaid keep working and show as Money back.
  - People's names are still never shared.
  - Android is logged in ANDROID_PENDING.

- 2026-12-14 ~13:45 · D-founder-30 · Before the 19:00 friend test, three checks:
  - Founder fixes B7: "Import again" must not open Restore backup.
  - Design walks the rebuilt iOS app against the flows.
  - Engineering stress-tests setup.
  Karan: "Don't care about the limit for engineering override it". Engineering works now whatever its usage window, and the setup test comes before D-engineering-11.
  On the 14–27 Dec cycle, Karan: "that's because of the rule that when a new user setup begins the cycle starts from that day, it's not the day the amount is coming in which is kind of stupid if you think about it". Rule change pending his pick.

- 2026-12-14 ~14:00 · D-founder-31 · The first cycle starts from the LAST PAY DAY before setup, not the setup day. Example: setup on 14 Dec, pay on the 28th → first cycle 28 Nov – 27 Dec, a full cycle, with no pro-rating of expected pay. The imported statement or bank sync fills it. Karan picked "From the last pay day (Recommended)", after: "when a new user setup begins the cycle starts from that day, it's not the day the amount is coming in which is kind of stupid".

- 2026-12-14 ~14:20 · D-founder-32 · From Engineering's setup stress test, Karan picked:
  - **Pay day:** the picker offers 1–31 plus "Last day of the month". A short month uses its last day. Karan: "Add 29–31 + 'Last day' (Recommended)".
  - **Savings goal above income:** setup warns "That's more than comes in each month" and allows it. The alert then compares left over with €0, not the goal. Karan: "Warn in setup, allow it (Recommended)".
