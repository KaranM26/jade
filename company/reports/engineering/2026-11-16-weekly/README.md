# Engineering · 2026-11-16 · weekly

**Branch:** `claude/co-engineering-7c0ed6`. Not merged. **Rollback:** `5043352`.
**Budget:** over. The parity audit (Haiku) alone was ~266K tokens against a 300K cycle cap. I stopped after committing; nothing more was dispatched.

## 1. LAUNCH BLOCKER: every phone believes it is Max (decision D-engineering-3)
- iOS `Modules.swift:65-70` `phoneTier` returns `"max"` in release builds. Its comment says "Put back before release".
- Android `Onboarding.kt:22-23` has `PHONE_TIER = "max"`, commented "Must change before release".
- Neither app reads the real entitlement. The `entitlement` edge function exists; only the demo answers it.
- Consequence at launch (Free + Plus only, D-gtm-1), on both platforms:
  - Discover, Refresh prices, charts, sparklines and Jade's read all show, and are refused by the server only on tap.
  - Price targets are listed as "Watching for" but are never checked, with no explanation.
  - Portfolio and the Ask add_holdings action are open to Free.
  - The only wall is the server gate (`entitlements.ts`). It holds for money, but the experience is broken and it advertises a tier that isn't sold.
- Demo mode in release shows the Max surfaces with canned data. Nothing leaves the phone, but it advertises Max.
- Anchors: the explorer's sweep, quoted in this cycle's transcript. Main lines: iOS `WatchlistUI.swift:82`, `PortfolioUI.swift:166`, `StockDetailUI.swift:142`, `PriceTargetsUI.swift:300`; Android `ModulesScreens.kt:346,417`, `InvestUI.kt:92,240`, `PriceAlertsUI.kt:108,131`.
- **Recommendation:** one slice, both platforms, through /journey (Flow 09):
  1. read the entitlement on launch and when returning to the app, cached, default "free" when offline or signed out;
  2. a build-level `maxSold = false` that hides every Max-only entry point, rather than showing a paywall for a tier that can't be bought;
  3. price targets say plainly that they are not checked on this plan;
  4. demo shows the launch tiers only.
  - Needs Design (the flow), Finance and Security (an entitlement read on launch is a new call pattern), and Karan.

## 2. Parity: Android column measured (`3722028`)
- iOS 52 done / 3 partial / 1 to do / 1 dropped.
- **Android 41 done / 12 partial / 2 blocked / 1 dropped / 1 to do.**
- The 12 partial rows are listed in `parity-android.md`. HANDOFF said only A9 and F2 were left.
- The generator now counts Android and knows "dropped". H3 was "done" on iOS in the map while the doc had been hand-edited to "dropped"; both now say dropped.
- Also flagged by the audit: iOS B6 has no row delete, the same gap Android has.

## 3. Android "See all" target (`d1f1321`)
- `Modifier.target48()` goes before `clickable`, for Import again, See all and ✕.
- **Compile-checked only**; not re-measured on an emulator (budget).

## Waiting
- D-engineering-2: the Plus parse cap to 5, from 11-15.
- Flow 13 screens: waiting for Security's delete-account function.
