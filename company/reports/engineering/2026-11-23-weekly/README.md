# Engineering · weekly · 2026-11-23

No build this cycle: nothing for Engineering is approved since 11-22 (D-engineering-2..10 wait on Karan; Flow 13 waits on D-security-14). One read-only piece, prep for D-legal-5 (Flow 14, AI consent): **which AI calls fire without a tap.** Main checkout, read 2026-11-23, by `explorer` (Haiku); the four no-tap launch/revision sites were spot-checked by the lead against the code. The rest are Haiku-read anchors: check before building on them.

## Fires without a tap (both platforms)
| Call | iOS trigger | Android trigger | Data sent (masked) | On-device fallback |
|---|---|---|---|---|
| ask-finly recap check-in | launch `.task`, JadeRootView.swift:546 → :735, when a recap is pending | launch `LaunchedEffect`, MainActivity.kt:353 → closeCycles :303 → recapProse :306 | cycle row + AskContext (balances, categories, spend) | none |
| categorize | every bank store write (sync, balance refresh) JadeRootView.swift:539; launch silent sync :547; after statement import :242 | launch sync MainActivity.kt:353; BankUI.kt:145/154; after statement commit AddData.kt:268 | pending merchant names (chunks of 120) | iOS: OnDeviceCategorizer first. **Android: none** |
| merchant-dict lookup (not a model) | inside categorize, Categorize.swift:188 | Categorize.kt:118 | merchant keys | — |
| suggest-treat | every data revision, `.task(id: revision)` JadeRootView.swift:575 → :635 | every db change, MainActivity.kt:356 → TreatModel.kt:26 | merchants, categories, cap | iOS: Apple model first. **Android: none** (Karan 2026-11-01) |
| ask-finly chat re-send | after sign-in, AskModel.swift:163 | after sign-in, AskUI.kt:251 → :174 | the question the user already typed | none |

Unconfirmed: iOS parse-statement `.task` preload (StatementImportSheet.swift:62) — only a DEBUG assignment was found.

## Tap-only on both
Chat send, cycle-summary card, onboarding concierge, receipt "read with server", statement PDF/image parse.

## What this means for Flow 14 (one gate in CloudClient.invoke)
- A per-path Allow / Not now must be answered **before** these launch-time calls, or they must skip silently until it is. Recap check-in, categorize and suggest-treat run with no screen to ask on.
- Android has no on-device fallback for categorize or treat, so "Not now" on Android means rules + crowd only and no treat. iOS keeps both on device. That is a visible parity difference under consent; Design should know.
- The chat re-send after sign-in is the user's own typed question: arguably consented, Legal's call.

## Parity mismatches found (no change made)
1. treat and categorize fallbacks (above).
2. Android gates recap check-in and categorize on the name model being ready; iOS only on sign-in.
3. iOS categorizes on every bank write; Android's background WorkManager sync never categorizes (rows stay uncategorised until opened).
4. Stale comment: OnDeviceTreat.swift:8 points at a Capacitor path that no longer exists.
5. Privacy-policy note: Android downloads the name-tagger model from huggingface.co on a tap (inbound only).
