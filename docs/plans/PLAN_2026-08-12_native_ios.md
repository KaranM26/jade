# PLAN — Native iOS (and later Android), 2026-08-12

Decision taken this session: **two native apps, not one Capacitor wrapper.** Swift/SwiftUI iOS
first and as the main effort; Android second, deliberately slower, and accepted as a *different*
app rather than a port. Apple Intelligence / Core AI is in scope, and the reason is **privacy,
not cost** — that framing is settled, see §4.

This plan supersedes the "on-device stays phase 2" line in the 2026-08-12 HANDOFF entry.

> **Amended 2026-10-21 (Karan): full parity.** The native iOS **and** Android apps carry **every**
> feature of the web app, with as close a look and feel as each platform allows. Android is no longer "a
> different app". The web app is now the feature spec; the flow docs still decide behaviour where they
> exist. The checklist is `docs/plans/PARITY_web_to_native.md`, generated from
> `docs/plans/parity/parity_map.json` by `node scratchpad/verify_parity.mjs`. The script fails if a web
> function has no row, so a feature cannot drop out of the port unnoticed. Phase 2's "start from the
> flow docs, not from `web/app.html`" is superseded by this.

---

## 1. Three facts that changed since that entry was written

**a) The Sonnet 5 deadline is void.** Anthropic has made `claude-sonnet-5` **$2 / $10 per MTok
permanent** (Karan's email, 2026-08-12; confirmed against the live models doc — the pricing
table now shows $2/$10 with no introductory footnote). There is no 2026-09-01 rise.

Consequences:
- The ⏰ block at the top of HANDOFF.md is **wrong and must come out.**
- `supabase/functions/categorize/index.ts:107` — the `~2-3c per full statement ($2/$10 per M)`
  comment is **correct after all.** Leave it.
- `categorize` → Haiku 4.5 ($1/$5) is still a real 2x saving but it is now an **optimisation with
  no deadline**, competing on merit with everything else here. It drops down the list.

**b) The video is Apple's WWDC26 session 278, "Modernize your UIKit app"** — and its headline
item lands directly on this repo. See §2.

**c) Foundation Models grew a model-abstraction layer.** This is the one that changes the
architecture, not just the schedule. See §4.

---

## 2. The repo finding: Jade has never adopted the UIScene lifecycle

Session 278's first requirement: **UIScene lifecycle is now required when building against the
latest SDK — apps without it will not launch.** Jade's iOS target has never adopted it:

| Evidence | State |
|---|---|
| `ios/App/App/Info.plist` | **no** `UIApplicationSceneManifest` key |
| `ios/App/App/AppDelegate.swift` | legacy `UIApplicationDelegate` + `var window: UIWindow?` |
| `ios/App/App/Base.lproj/Main.storyboard` | `UIMainStoryboardFile` + `CAPBridgeViewController` |
| SceneDelegate anywhere in the repo | none |

**Capacitor is not the blocker.** The shipped `Capacitor.xcframework` (8.4.1, via
`capacitor-swift-pm`) already carries
`application:configurationForConnectingSceneSession:options:` — the framework supports scenes;
Jade's own target simply never opted in.

**Why it matters now, not later.** Nothing is broken today: Xcode 26.6 is installed, deployment
target is iOS 15, the app builds and launches. The moment we build against the **iOS 27 SDK** —
which is unavoidable for Foundation Models, App Intents 2.0, and iOS 27 widgets — the scene
manifest becomes a hard gate. So this is Phase 0 work whether we stay on Capacitor or go native.

Two smaller staleness items in the same file, worth clearing in the same pass:
- `UIRequiredDeviceCapabilities` = `armv7` — 32-bit ARM, meaningless on any shipping device.
- `IPHONEOS_DEPLOYMENT_TARGET = 15.0` — FoundationModels needs iOS 26+; PCC and the
  `LanguageModel` protocol need 26.4+/27.

**Optimisation from the video worth using:** Xcode 27 ships an **app-modernization agent skill**
(`xcrun agent skills export`) that automates exactly this migration — scene lifecycle adoption,
`UIScreen.main` → trait-collection/scene-geometry, interface-orientation checks → size classes.
We should run it against the target rather than hand-writing the migration.

Other session-278 items that will apply to the *native* app (not the webview shell, which has no
UIKit layout of its own): automatic trait tracking in `layoutSubviews`/`drawRect`, `registerForTraitChanges`
where tracking isn't automatic, `windowScene.effectiveGeometry` instead of `UIScreen.main`, and
tab-bar `sidebar.preferredPlacement` / `prominentTabIdentifier` — the latter two are genuinely
interesting for Jade's five-tab layout on iPad and Mac.

---

## 3. Sequencing principle: write Swift that survives the rewrite

The trap in a rewrite is spending weeks before anything ships. Avoid it by ordering work so the
**first Swift we write runs against the current Capacitor app and is carried into the native app
unchanged.** Three things qualify, and they all sit on one piece of plumbing:

- **WidgetKit extension** — separate target, cannot render app UI in *either* architecture.
- **App Intents** — separate target, same property.
- **FoundationModels calls** — Swift-only, needs a bridge from the webview today; becomes a
  direct call in the native app.

All three need the **same first step: an App Group + a Swift plugin bridge.** Build it once.
`ios/App/App/AppIconPlugin.swift` (65 lines) is the working plugin pattern to copy.

---

## 4. The AI architecture — this is the part that got better

WWDC26's Foundation Models release adds a public **`LanguageModel` protocol**. The same
`LanguageModelSession` API — `session.respond(to:)`, streaming, `@Generable` structured output —
now runs against *any* conforming model: Apple's on-device model, Private Cloud Compute, or a
remote provider (Anthropic and Google ship Swift packages).

For Jade that means **one call site, three backends**, instead of the "this adds code rather than
removing it" problem flagged in the last session:

| Backend | Conformance | Used for |
|---|---|---|
| `SystemLanguageModel` | built in | on-device: ~~8,192-token context, vision input, `OCRTool`~~ — **all three wrong, see below** |
| ~~Private Cloud Compute~~ | ~~built in~~ | **does not exist in the SDK — withdrawn** |
| `JadeEdgeLanguageModel` | **we write it** | proxies to the existing Supabase edge functions → Claude |

**We must write our own conformance rather than use the Anthropic Swift package directly.**
The package expects an OAuth token in the Keychain — that puts a credential on the device and
breaks CLAUDE.md's "API keys stay server-side" rule. Conforming a thin type to `LanguageModel`
that POSTs to `supabase/functions/*` keeps the key where it is and still collapses every AI call
in the app to one API.

Revised split (supersedes the table in the 2026-08-12 HANDOFF entry):

| Function | New home | Note |
|---|---|---|
| `suggest-treat` | on-device | trivial |
| `parse-receipt` | on-device | vision input + `OCRTool` now cover the whole path, no server call |
| `categorize` | on-device | `@Generable`; batch merchants under the 8K window |
| `parse-statement` | ~~PCC~~ **edge → Claude** | no PCC exists; 10K in / 8K out cannot fit a 4K window |
| `ask-finly` | edge → Claude | chat + MCP + `runAIActions`; **new**: Spotlight-backed search tool gives local RAG grounding with nothing leaving the device |
| `stock-read`, `discover`, `analyze-portfolio` | edge → Claude | need live market data / web search |

> ### ❌ Corrections to this section, measured against the iOS 26.5 SDK (2026-08-16)
> 1. **The on-device context window is 4,096 tokens, not 8,192.** `SystemLanguageModel.contextSize`
>    back-deploys to 4096, and on 26.4+ must be read at runtime. This is the single number that
>    decides what can move on-device, and it was wrong by 2×.
> 2. **There is no Private Cloud Compute API** in FoundationModels. Every PCC row above is void;
>    `parse-statement` stays on the edge.
> 3. **FoundationModels is text-only** — no image input, no `OCRTool`, no `BarcodeReaderTool` in
>    the framework. `parse-receipt` is still movable, but via the **Vision** framework for OCR
>    feeding text into FoundationModels — a different design from the one described here.
>
> Net effect on the split below: `suggest-treat` ✅ (shipped), `categorize` ✅ (needs chunking to
> fit 4K), `parse-receipt` ✅ (via Vision), **`parse-statement` ❌ and `ask-finly` ❌ — neither
> fits.** That caps on-device at ~40% of free-tier AI spend. See
> `~/.claude/plans/i-want-to-brainstorm-crispy-peach.md` for the full costing.

**The privacy win, stated plainly:** today `categorize` and `parse-statement` send merchant names
and statement text to Anthropic. Moving both on-device/PCC closes the only real gap in
CLAUDE.md's "nothing personal ever leaves the device" claim. That is the point. Cost is a
rounding error at current volume (fixed costs €150–250/mo dominate below ~300 users).

**Android gets none of this** — the edge functions stay as the Android and web path. That is not
duplication to be eliminated; it is the reason the two apps are separate products.

---

## 5. Siri: App Intents is now the only door

WWDC26 deprecated **SiriKit** (compile-time warnings). App Intents is the sole supported way Siri
reaches a third-party app — no App Intents means Jade is invisible to Siri. App Intents 2.0 adds
richer entity types, streaming responses for long-running actions, multi-turn follow-ups, and a
View Annotations API letting users reference on-screen elements in a command.

Candidate first intents (each maps to data already in the summary blob or one write):
1. "How much can I spend today?" → read safe-to-spend.
2. "Log €12 lunch" → append a transaction.
3. "How long is left in this cycle?" → read days remaining.

---

## 6. Phases

### Phase 0 — foundations (do first, but no longer dangerous)
0.1 **Native encrypted storage layer.** Swift implements the same PBKDF2-150k → AES-GCM envelope
    the webview build uses, verified against `scratchpad/migration_vectors.json`. See
    `MIGRATION_GATE_native_store.md`. **This is the storage layer, not a migration step** — Swift
    needs it regardless. Migration falls out of it for free via `.finlybackup`.
0.2 ~~Bundle ID continuity~~ — **non-issue.** The webview app never shipped, so there are no
    installs to break. Keep `app.finly.mobile` for consistency, nothing more.
0.3 **UIScene lifecycle migration** (§2) + Info.plist staleness + deployment target ≥ 26.
0.4 **App Group + entitlements file.** The project has one target and no entitlements today.

### Phase 1 — Swift on the current app, carried into the rewrite
1.1 Capacitor Swift plugin bridge (copy `AppIconPlugin.swift`).
1.2 Summary-blob writer: safe-to-spend, days left, budget remaining. **No merchants, no
    transactions** — see the open decision in §7.
1.3 WidgetKit extension reading the blob.
1.4 Two or three App Intents (§5).
1.5 `JadeEdgeLanguageModel` + first on-device call (`suggest-treat` is the smallest real test).

Everything in Phase 1 ships to users on the existing Capacitor build. Nothing here is thrown away.

### Phase 2 — native iOS, screen by screen
Shell + navigation, then screens in spine order from
`product/journeys/stay-in-control-this-cycle/flows/`. The eleven flow docs are the spec — start
from them, not from `web/app.html`. Migration (0.1) runs at first launch. AI calls already work
via the Phase 1 abstraction; on-device backends swap in per §4.

### Phase 3 — security review, then enrollment, then ship
**Karan's gating condition, stated 2026-08-12:** Apple Developer enrollment happens only once
(a) the app runs smoothly with the features already planned, (b) it is thoroughly tested, and
(c) there is a proven way to monetise it. His reason is the right one — *"this is financial
data"* — and it reorders the plan: enrollment is **downstream** of quality, not a parallel track
to be unblocked early.

3.1 **Security review** as a first-class deliverable, not a checkbox. Real surface to cover:
    16 edge functions, the bank-connection flow and its `com.karan.finly://` consent redirect,
    the encrypted store and Keychain handling, `runAIActions()` (model output that executes
    against user data — validate and clamp every field), the `merchant-dict` contribution path,
    and every place third-party merchant strings reach HTML. `/security-review` covers the diff;
    this needs the whole-surface pass.
3.2 **Monetisation viability — ANSWERED 2026-08-12.** The Enable Banking quote arrived
    (`Enable+Banking+-+Startup+Offer.pdf`) and is now modelled in
    `scratchpad/model_unit_economics.py` §7–8. Headlines:

    - **Contract shape:** 3-year ramp — €500/mo (1,000 accounts incl.) → €750/mo (1,500) →
      €1,000/mo (2,000) — then standard AISP with a **€1,500/mo minimum invoicing**.
      Per-account above the allowance: €0.50 (0–5k), €0.30 (5–15k), €0.20 (15k+).
    - **The ramp is not a discount.** 500/1000, 750/1500 and 1000/2000 are all exactly
      €0.50/account. The offer's entire value is **dodging the €1,500/mo minimum for three
      years** — worth knowing before treating it as a concession.
    - **Enable Banking is not what breaks the model.** At today's assumptions the business
      never breaks even, and the cause is the **free tier's AI cost**: at 5% conversion each
      paid user carries 19 free users at €0.11 each = €2.09 of drag against €3.21 blended
      revenue. Above the account allowance a bank-connected user then costs more than they
      contribute.
    - **On-device AI is what closes it.** Driving free-tier AI toward zero moves break-even
      from *never* to ~300 paid users in year 1 and ~700 in year 4. The Core AI work was
      justified on privacy grounds in §4; it turns out to be the economics too.

      > **⚠️ Revised 2026-08-16 — these figures were built on an incomplete cost model.**
      > The model priced calls from tokens alone and had **no term for web search**, which
      > bills $10 per 1,000 on top of tokens. With searches priced in, AI cost per active
      > user rises: free **€0.110 → €0.126**, plus **€0.69 → €0.83**, max **€1.04 → €1.28**,
      > and `analyze-portfolio` alone goes **€0.028 → €0.064** (2.3×). True contribution per
      > paid user worsens from **−€0.42 to −€0.91**.
      >
      > Two consequences: the drag is **worse** than stated, and **on-device cannot close it**
      > — search is a flat per-call fee that no local model removes, and on-device reaches
      > only ~40% of free-tier spend anyway (the 4K window rules out chat and statements).
      > The search counts now in the model are `max_uses` **ceilings, not measurements**;
      > `logUsage()` was added to both searching functions to replace them with real numbers.
      > Re-run `python3 scratchpad/model_unit_economics.py` once the logs have data.
    - **Two gates NOT worth building:** chasing conversion (it only ever mattered as a
      multiplier on free-user AI cost), and per-user account caps (the €1,500 minimum covers
      3,000 accounts, so a cap buys nothing below ~5,000 paid users).
    - **The month-37 cliff.** When the ramp ends the bill goes €1,000 → €1,500 for zero extra
      capacity unless ≥3,000 accounts are connected by then. Plan to the year-4 column.

    **Still to ask Fadi Pola (fadi@enablebanking.com):**
    1. **Is the ramp a commitment?** €500/mo from day one, pre-revenue, is €6,000 in year 1 and
       €27,000 over three years. Month-to-month vs a 36-month lock changes whether this can
       start before launch at all — this is the single most important open question.
    2. **What counts as one "Account"?** Per connected bank account, or per PSU/end-user?
       Everything above swings on it.
    3. **Licensing:** does Jade operate as an agent under Enable Banking's AISP licence, or is
       its own registration required? This gates launch, not just cost.

    Worth using, not just paying for: Enable Banking **stores no customer data** (session data
    only, in NL/FI; ISO 27001; data stays with bank and customer). That is end-to-end
    consistent with Jade's local-first claim in a way most aggregators are not — a marketing
    asset, and one fewer breach surface for the security review in 3.1.
3.3 Apple Developer enrollment → App Store Connect products → RevenueCat project → the
    RevenueCat **client** half (the only remaining code from the 2026-07-20 note).

### Phase 4 — Android
Kotlin + Glance widgets, no Siri equivalent, no Core AI — the edge functions are the whole AI
layer there. Scope it as its own product once iOS is shipping.

### Ongoing, unblocked
`categorize` → Haiku 4.5 whenever convenient. No deadline any more.

---

## 7. Decisions

**Settled 2026-08-12:**
- **Widget data → derived summary blob.** Safe-to-spend, days left, budget remaining. No
  merchants, no transactions in the App Group. Holds the privacy line; unblocks 1.2.
- **Enrollment is gated on quality, not the reverse** — see Phase 3.
- **Migration is not a risk item** — no users but Karan, whose data is recreatable.

**Still open:**
1. **SwiftUI or UIKit for the native shell?** Recommendation: SwiftUI, keeping the session-278
   UIKit interop notes for anything SwiftUI can't express.
2. **Minimum iOS version.** Foundation Models needs 26+; the `LanguageModel` protocol and PCC
   need 26.4+/27. **This cannot be decided from install data — there is none** (never shipped),
   so it has to come from market-wide iOS adoption figures. Needed before Phase 2, not before
   Phase 0/1.
3. **Does Karan's device still hold a pre-2026-07 passphrase store?** `migrateToSecret()` is gone
   from `app.html`. One check on device closes it.

---

## 8. Where the work is

**Updated 2026-08-15.**

- **0.1 native encrypted storage — done.** `native/ios/JadeStore/`, 12 Swift tests green, both
  directions proven (Swift opens JS envelopes; `app.html`'s `localUnlock()` opens Swift-sealed
  ones). Row 8 of the migration gate is **withdrawn** — Karan is re-onboarding from scratch and
  is happy to lose the current store, so the real-backup decrypt no longer needs running.
- **0.3 UIScene lifecycle — done.** See the 2026-08-15 HANDOFF entry. Two claims in §2 above were
  wrong and are corrected there: **Capacitor has no scene support at all** (the xcframework has
  zero scene symbols — the `strings` hit was `UIApplicationDelegate` protocol metadata), and
  **Xcode 27's modernization skill is not available** on this machine (Xcode 26.6 / iOS 26.5 SDK;
  the real invocation is `xcrun mcpbridge run-agent skills export` and it needs a running Xcode).
  Hand-written instead, ~70 lines. Deployment target is now **26.0**.
- **0.2** was already a non-issue. **0.4 (App Group + entitlements) is the remaining Phase 0 item**
  and merges naturally into 1.1.

- **1.1 plugin bridge + 1.2 summary blob — done 2026-08-16.** `WidgetBridgePlugin.swift` +
  `SharedSummaryStore.swift`, with the JS call site in `web/app.html`. Gate:
  `node scratchpad/verify_widget_bridge.mjs`.

**🔴 The App Group half of 0.4 is blocked, and it changes the phase order.** Jade builds on a
**free personal team** (profile 2026-08-12 → 2026-08-19, 7-day lifetime, no
`application-groups` entitlement). App Groups need the **paid Apple Developer Program**, so until
enrollment **no widget can read anything** — and adding the entitlement early breaks device
signing. `appGroupID` is left `nil`; after enrollment it is a two-line change.

This falsifies part of §3's premise: the bridge and App Intents do ship on the current Capacitor
build, but **1.3 (WidgetKit) cannot be finished before enrollment**, which Phase 3 gates behind
quality + monetisation. Either enrollment moves earlier, or widgets move after it — worth
deciding rather than discovering.

- **1.4 App Intents — built 2026-08-16, but Siri is BLOCKED (measured 2026-08-22).**
  `JadeAppIntents.swift`: safe-to-spend, days-left, and a log-expense intent that opens the
  prefilled sheet rather than writing. **Intents in the app target run in the app's own process**,
  which is why they need no App Group — moving them to an extension would break that, so keep
  them here. **But "and therefore works on the free team" was wrong.** Siri answers *"Jade does
  not have access to Siri commands"*: invoking an app's intents by voice requires
  `com.apple.developer.siri`, and the personal-team profile carries only
  `application-identifier`, `keychain-access-groups`, `get-task-allow` and the team identifier.
  Siri is a paid-program capability. The intents themselves are verified correct — the build
  emits a full `Metadata.appintents/` with all three phrase sets — so this is an enrollment item
  next to 1.3, not a bug. Until then they are reachable from the **Shortcuts app**, and a
  user-made shortcut wrapping one runs by voice as "Hey Siri, <shortcut name>".
- **1.3 WidgetKit — parked** until enrollment. It is the only Phase 1 item that is.

**Decision taken 2026-08-16:** enrollment stays gated as originally planned; App Intents was built
instead. Nothing about that ordering is wasted — 1.3 is a new target reading a blob that already
exists.

- **1.5 on-device AI — done 2026-08-16.** `suggest-treat` runs on-device first, edge fallback
  intact. Merchant names now stay on the phone — that was the one real gap in the privacy claim.

**❌ §4 of this plan is wrong and cannot be built as written.** There is **no public
`LanguageModel` protocol** in the iOS 26.5 SDK, `LanguageModelSession.init` takes a concrete
`SystemLanguageModel`, and **there is no Private Cloud Compute API at all**. So: the "three
backends behind Apple's protocol" design is replaced by our own seam
(`JadeLanguageBackend`), and **`parse-statement` → PCC is unavailable, not scheduled.** Treat the
§4 table as aspirational until re-checked against a newer SDK.

**Phase 1 is complete except 1.3 (widgets), which needs enrollment.**

### Phase 2 — STARTED 2026-09-05

`native/ios/JadeApp/` — an SPM package, deliberately not an Xcode project yet, for the same
reason `JadeStore` is one: **`swift test` runs on the Mac with no simulator, no device and no
Apple Developer account.** SwiftUI still compiles for real iOS via
`xcodebuild -scheme JadeUI -destination 'generic/platform=iOS Simulator'`, so nothing is being
checked against a macOS approximation.

Two targets, split on one line:

| Target | Holds | Verified by |
|---|---|---|
| `JadeCore` | every decision about money; imports no SwiftUI | `swift test` — 22 scenarios against vectors generated from `web/app.html` |
| `JadeUI` | SwiftUI; takes no view on what the numbers mean | `xcodebuild … iOS Simulator` |

**Open decision #1 (SwiftUI vs UIKit) is settled: SwiftUI.** **#2 (minimum iOS)** is taken as
**26.0** — what Phase 0.3 already moved the Capacitor target to; the 26.4/27 argument died with
the `LanguageModel` protocol and PCC, so nothing in the app needs a higher floor.

Built: the shell (four tabs, one screen behind it and the rest naming the flow doc that
specifies them), and **Flow 03's verdict hero** in all three forms plus the stale banner.

**The method, and it is the point:** `scratchpad/gen_hero_vectors.mjs` extracts the REAL
`cycleBoundsOffset` / `cycleDaysInfo` / `getCycleTotals` / `heroMood` / `dataFreshness` /
`cyclesMissed` out of `web/app.html`, drives them through 22 scenarios, and writes the answers
as the Swift test fixture — the same technique Phase 0.1 used for the store envelope. A port
checked against a reimplementation proves nothing.

**It immediately found two real bugs in the shipping web app** (both fixed, both measured — see
the 2026-09-05 HANDOFF entry): the day counter stepped at **noon**, moving the headline per-day
figure ~8% every lunchtime, and `cyclesMissed()` walked **forwards** in time, so it returned 23
for every lapse and let the welcome-back screen replace the hero for merely-stale data.

**Reading a real store is DONE (2026-09-06).** `DeviceStore` opens a portable backup with its
passphrase once, re-seals the plaintext under a random Keychain secret
(`AfterFirstUnlockThisDeviceOnly`), and every launch after that draws the Overview from the
device's own encrypted file. The sample data and its banner are gone.

That forced a second test home. A host-less test bundle has no application identity, so the
Keychain refuses it with `errSecMissingEntitlement (-34018)` — on the Mac **and** on a simulator.
So the line is now drawn by what a test needs, not by convenience:

| Suite | Covers | Runs with |
|---|---|---|
| `JadeApp/Tests/JadeCoreTests` (16) | envelope, decode, totals, model | `swift test` — no simulator, no account |
| `JadeDevice/JadeTests` (8, hosted in Jade.app) | Keychain, protection, adopt → relaunch → load | `xcodebuild test -scheme Jade -destination 'platform=iOS Simulator,…'` |

Both read the same `migration_vectors.json`, so they are two halves of one path. One assertion —
file protection — **cannot** pass on a simulator (it has no data protection) and is gated
`.enabled(if: !isSimulator)`: the first device run is its test.

`JadeTests/StoreSeeding` puts the fixture store on a simulator in one command
(`TEST_RUNNER_JADE_SEED_STORE=1 … -only-testing:JadeTests/StoreSeeding`), so checking a screen's
pixels no longer means driving the document picker by hand.

**Pass 1 is closed on the native side (2026-09-06).** G1 (consent expiry) and G3 (the evening
tilt) are ported into `JadeCore` and checked against the same generated vectors — 31 scenarios
now. Two notes worth carrying:

- G3 is **not a function** in `app.html`; it is three lines inside `renderCycle()`. The generator
  lifts those lines verbatim rather than restating the rule, and throws if they change.
- `Math.round` rounds .5 up; Swift's `rounded()` rounds away from zero. The consent port uses
  `floor(x + 0.5)` and a vector lands exactly on the boundary.

**G1 has one channel natively, not two:** the banner is there, the T-14/T-3 notification is not —
it needs a native notifications screen, because the permission must be asked from a tap.

**Next:** Pass 2's screens.

**Previous next-step, still true:** enrolment closes 1.3 (widgets), rung B of the price-alert
ladder, and Siri — all three wait on the same gate.

⚠️ Nothing in 1.1/1.2/1.4 has been exercised at runtime — it compiles and passes
`scratchpad/verify_widget_bridge.mjs`, but no intent has been spoken and no blob has been read
back on a device. First device run is the test.

**Carry into Phase 1:** the iOS 26 **"Open in 'Jade'?" system prompt** now sits in front of every
custom-scheme open. It is not caused by the scene migration, but it lands on the bank-consent
redirect, and whether it appears when returning from the in-app Browser is untested. Check it on
the device before building anything else onto that flow.
