# Android port: build order

Stack decided 2026-10-21: Kotlin + Jetpack Compose, not Multiplatform. The feature checklist is
`PARITY_web_to_native.md`; the Swift app is the port source (native-only behaviour lives there, not on the web).

**Size:** Swift to port is 13.4k lines JadeCore, 12.9k JadeUI, 8.9k tests (2026-10-31).

## Rules
- `core` holds every money decision and no Android imports; `app` holds Compose. Same split as JadeCore/JadeUI.
- Tests read the vector JSON in `native/ios/` in place. Never copy, never hand-write expected numbers.
- Port the Swift test file with the Swift source file. A disagreement is a bug report: find which side is wrong and say so.
- Swift traps: `round()` is `roundAway()`, not `kotlin.math.round` (half-even). `String(format:)` needs `Locale.ROOT`.
- Run: `npm run droid`. Tests: `cd native/android && ./gradlew :core:test`. Studio: open `native/android`.

## Order
| # | What | Swift source | Proves |
|---|---|---|---|
| ✅ 0 | Project, theme, font, icon, store crypto, cycle, budget, verdict, hero card | JadeStore, Cycle, Budget, Payday, Verdict, Consent | hero + migration vectors |
| ✅ 1 | On-device store: Keystore-held secret, sealed file, writes that keep unknown tables | DeviceStore, StoreWrite, Backup | store a backup from iOS opens here |
| ✅ 2 | Demo data, tab shell, Overview cards | Demo, OverviewModel, Pace, Insights, History | demo, pace, insights, history vectors |
| ✅ 3 (no AI, PDF or story beats) | Getting data in: onboarding, CSV/XLSX import, classifier, corrections | Onboarding, StatementImport, XLSX, Classifier, Categorize, Corrections, Credits, Reconcile | classify, import, onboarding vectors + corpus gates |
| ✅ 3b (no tree art or AI prose) | Cycle close and recap | Recap, RecapView | recap vectors + `AndroidRecapFixtureTests` |
| 4 | Cloud: sign-in, bank rail, sync, Ask, receipts | Cloud, BankAPI, BankSync, AskAPI, AskContext, AskActions, Pseudonymise, Receipt* | context + receipt vectors |
| ✅ 5 | Money modules: Plan, Subscriptions, Debts, Savings, Shop | same names | plan, subs, savings, shop vectors |
| 🟡 6 (offline only) | Invest: Portfolio, StockDetail, Watchlist, Pulse, PriceTargets | same names | portfolio, stock, watch, pt vectors |
| 7 | Android platform: app lock, notifications, Glance widgets, German, Play Billing | AppLock, Nudges, L10n | on a real phone |

**Build order changed 2026-10-31:** 5 and 6 before 4. They can be proven offline; 4 needs a real sign-in only Karan can do.

Also run `scratchpad/verify_android_classifier.sh` when Swift logic changes: it compares real Swift with Kotlin on the Mac, and `:app:connectedDebugAndroidTest` repeats it on Android, whose regex and Unicode differ from the Mac's.

## Status against the parity table (audited 2026-10-31, B1/B2 updated 2026-11-01, emulator only, nothing on a real phone)
**Built:** A1 A2 A3 A7 A8 A10 B6 C5 C6 C7 C8 D1 D2 D3 D5 D9 E1 G1 G9 G11 H1 H5 I3.
**Built except a named part:**
| Row | Missing |
|---|---|
| A4 | canned AI |
| A5 | browser hop of the bank return unproven (bridge and app tested apart); expense link's prefill not seen with a real store |
| B1 | login tree scenery, concierge, bank door |
| B2 | receipt rail on the checklist |
| B3 | built 2026-11-01: never completed with a real bank (account has no plan); no background refresh; logos are initials; system browser |
| B4 | PDF and photo statements |
| C1, C4 | crowd data; "Sort the rest" |
| D4, D8, E2 | AI summary card; check-in prose |
| D6 | wired to `suggest-treat` through the mask, without the name model; never yet called against the real server |
| F1 | built 2026-11-01 behind the name model; never sent a real question. Chats open from the Ask screen, not a tab; no canned demo answers |
| A6 | email and password only, optional in Settings; no Google; hard login gate last (Karan) |
| G2 | learning from receipts |
| G3, G7, G10 | live quotes, charts; balances wired, never seen with a real bank |
| H4 | price alerts; a scheduled alarm not yet watched firing at its time |
| H6 | widget never placed on a launcher (its text is tested); no voice |
| I2 | count-up and pulse not watched moving; nav slider not ported |
**Not started, needs Karan's sign-in to prove:** B3 B5 C2 C3 D7 F1 G4 G5 G6 G8.
**Not started, needs a decision or an account:** A9 (Play Billing), F2 (Gemini Nano or server: privacy sign-off). H3: nothing to port, iOS dropped alternate icons in 5012e5a (the parity row is stale). I1: not built on iOS either, Android uses Material icons.

**2026-11-02 (night), supersedes the tables above where they differ:** B5, C2, G4 to G8, background refresh, D4, D7, D8, E2, B1 concierge and A4 built; see HANDOFF for what has and has not been run. Left: A9 Play Billing, F2 on-device AI (both need Karan), then the design pass and the login gate.

## Android-specific work with no Swift to copy
- **The mask has no name tagger (2026-11-01):** iOS adds Apple's on-device tagger, Android has only the user's data and the first-name list, so it can pass surnames and unlisted names iOS would catch (`MaskDifferentialTest` prints them). Decide before porting Ask or statement parsing, which carry free text.
- **Bank redirect:** register `com.karan.finly://` as an intent filter. It carries live consents, so the scheme stays.
- **Background refresh:** WorkManager in place of BGAppRefreshTask.
- **On-device AI:** Apple's Foundation Models does not exist here. These paths need a server or Gemini Nano decision (privacy sign-off first).
- **Paywall:** RevenueCat/Play Billing; check the edge functions make no iOS-only assumption.
- **Siri equivalent:** none. App shortcuts cover part of it.
