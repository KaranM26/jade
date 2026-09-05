# SwiftUI motion & design — ideation for Jade's native UI

_2026-08-18. Revised the same day: the first pass was written from session descriptions only.
Karan then supplied the **full transcripts**, so this version is written against what the sessions
actually say. Where a proposal is mine rather than Apple's, it says so._

| Session | Speaker | What it covers |
|---|---|---|
| **Design with SwiftUI** (`meet-with-apple/270`) | Maho | navigation structure, tab bar & toolbar rules, list vs collection, type/colour/consistency |
| **SwiftUI essentials** (`269`) | Leah | the three meanings of "view", built-in views, composition, the dependency graph |
| **Flow data through SwiftUI** | Cole | `@State`, bindings, `@Observable`, `@AppStorage`, SwiftData |
| **SwiftUI in motion** (`272`) | Kurt | automatic → state-driven → custom animation, zoom transitions, phase animators |

All four are built on the same demo app (**wish list**, a travel bucket-list app), so the guidance
is consistent across them. Every SwiftUI symbol named below was also greped out of the iOS 26.5
`.swiftinterface` installed on this machine — see the gate at the end.

---

## 0 · The rule, and Apple demonstrating it by accident

My first pass claimed: **money numbers must never overshoot**, because a bouncy spring puts a
*wrong number* on screen for a few frames. Kurt hits exactly this on stage.

He adds `.bouncy` to the trip-completion progress bar, then adds "extra bounce", and the percentage
text goes wrong. His words:

> _"There's something wonky with the text… My extra bouncy animation shoots past the target value,
> then retreats towards the original before finally settling. And with the numbers, this retreat is
> far enough that the digits start fading back to their starting values."_

On a bucket-list app that is a cosmetic glitch. On the screen whose entire job is "can I spend
this", the same glitch is **the product displaying a number the user might act on**.

**His fix is better than mine, and it is the one to adopt.** Don't ban bounce from the container —
override it on the number:

```swift
VStack { … }
    .animation(.bouncy, value: completion)     // the bar may play
    // the figure may not: a second modifier on the subview wins
Text(safe, format: .currency(code: cur))
    .contentTransition(.numericText(value: safe))
    .animation(.snappy, value: safe)
```

Two details worth keeping:
- **`.snappy` is the named preset for this**, not a hand-rolled spring. Kurt's own gloss: snappy
  "moves quickly to its final value, giving a feel of precision and professionalism." That is the
  verdict screen's register in one word. `.smooth` is the platform default and the right fallback;
  `.bouncy` overshoots by design.
- **A nested `.animation` modifier overrides an outer one for that subview.** That is the mechanism
  that lets the tree, the bar and the badge stay playful while every currency figure stays honest.

**Corollary, mine: a motion budget of one personality animation per screen.** Both design sessions
push the same way — Maho on the tab bar ("plenty of other places to express personality; the tab
bar is not one of them"), on prominent buttons ("if everything is important, nothing is
important"), and Kurt closing on "a *carefully chosen* set of custom animations."

---

## 1 · Navigation — the exercise Jade has not done

Maho's process, and it is a process, not a principle:

1. brainstorm everything the app could do — "all ideas were welcome"
2. cut to the essentials
3. **group related ideas** — the groups become the top-level tabs
4. name the groups; that naming *is* the tab bar

Jade has never done this. The current bottom bar grew feature by feature, which is the exact
failure she describes: _"the more features I have, the more things that tab bar keeps packing."_
Jade also already owns the input for step 3 — the eleven flow docs in
`product/journeys/stay-in-control-this-cycle/flows/` **are** the grouped list. Phase 2's first task
is to derive the tab set from them rather than porting today's bar.

Her three rules for it:

| Rule | What it means for Jade |
|---|---|
| **Keep the number of tabs low** | "reduces decision making" — Jade's wedge is restraint (Flow 03 borrows Apple Wallet's "one primary control"). Four at most. |
| 🔴 **Keep the tab bar native** | Customising it loses built-in animations and accessibility. Jade's web bar is fully custom (`--bar-bg`); in native that must become a plain `TabView`. |
| **Clear symbols + labels that match** | Her example is honest: "wish list" has no universal symbol, so she picked a rainbow — recognisable, and it captures aspiration. Jade needs the same for "cycle". |

**Toolbar** (per-screen, as opposed to the tab bar's app-level navigation): title, the primary
action, navigation controls. Minimise the count; push less-common actions behind a **more** menu.
And **at most one `.prominent` action per screen** — for Jade that is unambiguously *add an
expense*, and it means the AI-categorise button, the sync button and the import button are not
prominent. Also: no custom toolbar background — it "competes with your content" and with the
Liquid Glass morphing.

---

## 2 · Layout — the finding that removes a screen

Maho's split:

- **List** — text-heavy content people scan. `.plain`/edge-to-edge by default; the **inset grouped**
  style only when you are genuinely categorising content into sections.
- **Collection** (ScrollView + stacks) — browsing images, products, anything visual.

Two things Jade should take directly:

**Accessories.** Images and subtitles "help people recognize items faster without needing to read
line by line." A merchant row with the category glyph and the merchant's own colour is scannable in
a way a text row is not.

🔴 **Inline controls, and this is the one that changes a build.** Her point:

> _"Controls like the selection button here help people take action without going into a different
> view… Sometimes apps get really complex because we're adding views for just a couple of actions
> that we could get done from our list view."_

**Jade's `openCategorizeModal()` is that mistake.** Correcting a merchant's category is a couple of
actions, and it currently costs a whole modal. In native it should be a control *in the row* —
which is also exactly what Flow 04 wants, since the whole flow is about making correction cheap
enough that people trust the numbers. Worth prototyping in the web app before Phase 2 (§7).

---

## 3 · Motion, screen by screen

Kurt's spectrum — **automatic** (built-in views) → **state-driven** (`withAnimation` / `.animation`)
→ **custom** (phase animators, custom transitions) — is the right order to spend effort in, and
most of Jade's wins are in the first two.

### 3.1 Zoom transitions — three steps, and they work on sheets too

```swift
@Namespace private var ns
// destination:
.navigationTransition(.zoom(sourceID: trip.id, in: ns))
// source:
.matchedTransitionSource(id: trip.id, in: ns)
```

Two things I did not have before the transcripts:

- **Put the source on a *subview* of the label when the row is detailed.** Kurt does this for the
  search row — the transition source is the thumbnail, not the whole row. Jade's merchant rows are
  the same shape: the **category glyph** is the source, and the detail zooms out of it.
- **The same three steps work on a sheet.** The add-trip sheet morphs out of the `+` button. For
  Jade that is the **add-expense sheet morphing out of the `+`** — the single most-used action in
  the app, and Kurt's rationale is the reason to do it: _"this motion helps people associate the
  button with the sheet."_

### 3.2 The verdict screen (Flow 03)

- `.contentTransition(.numericText())` on the hero — Kurt: _"the digits roll up in order, calling
  attention to the change."_ That call-to-attention is the honesty signal; use the `value:` overload
  so a drop reads as a drop.
- `.snappy`, with the §0 override discipline.
- **The cycle rail:** `@Animatable` on a custom `Shape` so the today-marker interpolates instead of
  snapping (mine — the sessions don't cover it; the macro is in SwiftUICore on 26.5).
- 🔴 **The over-budget case gets no motion at all** (mine). Flow 03 says that line is _"said once,
  factually, with no adjective"_ — and motion is an adjective. A system that springs harder when you
  are €40 past the plan is scolding you with physics. Plain fade; haptic `.selection`, never
  `.warning`.
- **MeshGradient as a state readout, not wallpaper** (mine): control colours a function of cycle
  position, interpolated on data change only. Never a running animation on a screen opened twenty
  times a day.

### 3.3 Trust and correct (Flow 04)

- Category glyph: `.contentTransition(.symbolEffect(.replace))` — a correction *morphs*, it does not
  reload.
- Discrete symbol effects (`.bounce`, `.pulse`, `.wiggle` via `.symbolEffect(_:value:)`) fire on an
  event — right for "this row just got classified". Indefinite effects (`.variableColor`, `.breathe`
  via `isActive:`) mean an ongoing operation — right for the on-device pass while it runs, and
  strictly better than a spinner because it is attached to the row it describes.
- `.sensoryFeedback(.success, trigger:)` — works while the user is looking at a receipt, not the
  screen.
- Rows settle in as the on-device chunks resolve. Phase B (shipped today) makes this free: results
  arrive in chunks of 12 rather than one round-trip.

### 3.4 The recap (Flow 06)

Jade's one licensed Wrapped moment, and the only place to spend real animation effort.

- Pacing: `.scrollTargetBehavior(.viewAligned)` + `.scrollTargetLayout`, and `.scrollTransition`
  for the per-card effect. Kurt's carousel example (scale down + `rotation3DEffect` on the vertical
  axis, driven by the phase's −1 / 0 / +1 value) is the shape.
- The streak badge: a **custom `Transition`** — a struct with `body(content:phase:)`, using
  `phase.isIdentity` to pick the rotation. Kurt's badge flip is literally the same artefact Jade's
  recap ends on.
- The tree/harvest beat: `PhaseAnimator` — four phases with per-phase animation curves, which is
  what growth needs and a single spring cannot express.
- 🔴 **The recap plays identically whether you closed under or over** (mine). Same cards, same
  timing; only the words differ. Flow 06 requires the register not to change between closure and
  guilt — if the animation celebrates on a good cycle and goes flat on a bad one, the motion has
  changed register even though the copy didn't. Confetti is out permanently.

---

## 4 · Data flow — where Apple's default is the wrong answer for Jade

Cole's four buckets are a clean model, and Jade maps onto three of them:

| Bucket | Apple's tool | Jade |
|---|---|---|
| view state | `@State` + bindings | ✅ as-is |
| data model | `@Observable` classes | ✅ trips→transactions, and read properties directly in `body` |
| preferences | `@AppStorage` | ⚠️ **only for genuinely non-personal settings** |
| persistence | **SwiftData** (`@Model`, `@Query`) | 🔴 **refuse for the ledger** |

**`@AppStorage` writes to `UserDefaults`, which is a plist in the container — not encrypted.**
Palette, language and sort order are fine there. A budget figure, a cycle boundary or anything
derived from spending is not. The existing `SharedSummaryStore` already draws this line correctly
(and `JadeSummary` is that decision expressed as a type); `@AppStorage` must not quietly reopen it.

**SwiftData is the bigger one.** Cole's recommendation is right for almost every app and wrong for
this one: Jade's model already lives in `native/ios/JadeStore/` as an encrypted envelope behind a
Keychain key gated by Face ID, and the whole product claim rests on that. Adopting `@Model` +
`.modelContainer` would put the ledger in a Core Data store at rest. **`@Query` convenience is not
worth the privacy posture.** The shape for Phase 2: `JadeStore` stays the persistence layer,
`@Observable` view models sit on top of it, and views depend on those.

Leah's dependency-graph guidance still applies unchanged, and is the thing to actually design for:
**keep views light, break complex views into small ones** — Swift UI redraws whatever read the
changed property, so a fat verdict view that reads the whole store redraws on every transaction.

---

## 5 · Visual design

- **System text styles, used consistently.** Maho assigns Title 3 to *all* section titles and keeps
  it. It also buys Dynamic Type for free. Jade's `calc(13px * var(--ts))` scaling is the web
  approximation of this; in native it is just the semantic style.
- **SF Pro variants for personality** — expanded for emphasis in titles, condensed sparingly. Minimal
  choices, "so the UI feels intentional and the app is easier to maintain."
- 🔴 **Semantic colour = status and feedback, never decoration.** Her rule: don't use the accent
  colour, or anything close to it, decoratively, _"otherwise people might not understand — is this
  interactive, or does it have meaning?"_ **Jade breaks this today**: `--forest` carries both the
  brand and interactive state. In native, one accent means "interactive/selected", and the brand
  greens live in surfaces.
- A non-system colour (her neon green) is fine **for emphasis only**, tested for contrast, with an
  increased-contrast value provided. Jade's `--pop` is exactly this, and `PALETTES.md` already
  documents solved contrast values — so this is a rule Jade nearly follows already.
- **Consistency over novelty**: the same component used the same way on every screen; never two
  ways to do the same thing. It also means fewer components to build.
- **Let it breathe.** _"If you have a lot of components cramped in a little space… we feel stressed."_
  For an app people open in a checkout queue, that is a functional requirement, not taste.

---

## 6 · Reduce Motion is a spec line, not a checkbox

`\.accessibilityReduceMotion` is in the environment on 26.5. Each proposal ships with its reduced
form, decided now:

| Effect | Reduce Motion form |
|---|---|
| `numericText` roll | value swaps, no roll (still the correct number) |
| Zoom navigation / sheet morph | standard push / standard sheet |
| Symbol replace + discrete effects | icon swaps, no bounce |
| Recap phase animator + custom transition | cards still page; animations resolve to their end state |
| Rail interpolation | snaps |

Rule: reduce-motion never removes *information*, only movement. If turning it on loses a fact, the
fact was encoded in the animation, and that is the bug.

---

## 7 · What `web/app.html` can take today

### 7.1 The overshoot audit — ✅ done 2026-08-18, and it found something worse

**The CSS was clean.** Every easing curve in the stylesheet was extracted and classified: `--spring`
(`.22,1,.36,1`) is easeOutQuint despite the name, `--snap` and `--set-ease` are monotone, and the
only two overshooting curves in the file — `treesprout` and `jlOpen` — are both on the loading tree,
which is exactly the "about delight" bucket §0 carves out. Nothing to change.

🔴 **The bug was in JS, and it was bigger than overshoot.** `countUp()` counted every hero figure
**up from zero** on each render:

```js
el.textContent = (neg ? '-' : '') + Math.round(abs * ease(p));   // abs, from 0
```

Two failures, and the second is the one that matters:

- **It displayed ~900ms of figures the user does not have, beginning at zero.** "Safe to spend: €0"
  is the most alarming state the app has, rendered as a transient on the screen people open in a
  checkout queue. Overshoot shows a wrong number for ~200ms; this showed wrong numbers for 900.
- **It destroyed the direction cue entirely.** €253 → €248 was drawn as 0 → 248, which reads as an
  *increase*. The whole value of `numericText` — and the reason §1.1 wants it natively — is that a
  drop reads as a drop. Counting from zero cannot express direction at all.

**Fixed:** `countUp()` now rolls from the figure the hero last displayed (`HERO_LAST`, keyed per
hero because the element is rebuilt on every render), does not animate on first paint or when
nothing changed, and keeps its expo-out curve — monotone, so no frame lands outside `[from, to]`.

**Gate:** `node scratchpad/verify_money_motion.mjs`. It classifies every CSS curve, **simulates the
roll** in both directions and across a sign change rather than pattern-matching it, and checks the
wiring that fails *silently* (a hero rendered without a key still shows the right number — it just
never rolls again). Eight negative tests, all biting. One of them initially did not: a malformed
easing crashed the script instead of failing it, making the file's most important check vacuous.
That is now the extraction's own comment.

### 7.2 Digit roll — **absorbed into 7.1**
The point of 7.2 was to test whether a direction cue helps. 7.1 delivers the cue behaviourally (the
figure rolls old → new); per-glyph animation is polish on top and no longer blocks the question.

### 7.3 Inline category control — ✅ done 2026-08-18

The correction now happens where the mistake is **noticed**, not in a modal reached from a button:

- **the transaction row's own glyph is the control** — the thing that states the category is the
  thing that changes it, so the row gains no second affordance to scan past;
- **inside an opened category**, where the glyph would be redundant, an explicit move button — this
  is the actual moment someone sees a coffee filed under Groceries.

Both open one compact picker (categories as an icon grid, current one marked, plus the
don't-count toggle that was the modal row's other job).

🔴 **Undo is not a nicety here, it is what makes the control safe.** One tap re-categorises *every*
transaction from that merchant **and writes a permanent rule** — a large change from a small
gesture, exactly the case the design-principles session says must be recoverable. The modal never
needed it: it shows a list, so picking again is the undo. So `toast()` gained an action slot, and
the confirmation now carries "Undo" alongside Flow 04's "we'll remember this" promise.

**The modal is not deleted, and that is the right outcome.** `openCategorizeModal()` is still the
tool for triaging fifty merchants after an import. What changed is that it is no longer the *only*
way to fix one — which was the actual complaint.

**Gate:** `node scratchpad/verify_inline_category.mjs` — reach, escaping (no merchant name or
category key ever reaches an `onclick`; buttons carry an index), forgiveness, reuse, en/de string
parity, **and a set → undo round trip that actually executes the real functions** against a fake
ledger with two spellings of one merchant. 15 negative tests, all biting.

### Still open
4. **Recap paging with `scroll-snap-type: x mandatory`** + dots — validates Flow 06's idiom before
   any Swift exists.

---

## 8 · Order of work

1. §0 overshoot audit + §7.1 — today, web, prevents shipping a wrong number
2. **§1 the navigation exercise** — derive the tab set from the eleven flow docs. This is the first
   Phase 2 task and everything else sits on it.
3. §7.3 inline category control — may delete a screen from the Phase 2 plan
4. §3.1 zoom transitions (rows *and* the add-expense sheet) — first Phase 2 commit, before screens
5. §4 the data-flow decision, written into `PLAN_2026-08-12_native_ios.md` before any model code
6. §3.3 stagger — falls out of Phase B `categorize` on-device (shipped 2026-08-18)
7. §3.4 the recap — the one place to spend real animation effort
8. §3.2 mesh gradient — last, and only if it profiles clean

Further reading the sessions point at: HIG **Motion**; WWDC23 *Explore SwiftUI animation* and
*Animate with springs*; WWDC23 *Wind your way through advanced animations in SwiftUI*; WWDC24
*Create custom visual effects with SwiftUI*.

---

## Verify this document

Every SwiftUI symbol named here was checked against the SDK actually installed on this machine
(`iPhoneOS26.5.sdk`), because §4 of `PLAN_2026-08-12_native_ios.md` was built on an API that turned
out not to exist. **Most SwiftUI symbols live in SwiftUICore** — grepping only SwiftUI.swiftinterface
gives false negatives.

```sh
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
SU="$SDK/System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64e-apple-ios.swiftinterface"
SC="$SDK/System/Library/Frameworks/SwiftUICore.framework/Modules/SwiftUICore.swiftmodule/arm64e-apple-ios.swiftinterface"
# present (SwiftUICore): glassEffect, GlassEffectContainer, glassEffectID, numericText,
#   phaseAnimator/PhaseAnimator, keyframeAnimator, MeshGradient, TextRenderer, visualEffect,
#   macro Animatable()/AnimatableIgnored(), spring(duration:bounce:), accessibilityReduceMotion
# present (SwiftUI): scrollTransition, zoom(sourceID:in:), matchedTransitionSource,
#   sensoryFeedback, scrollEdgeEffectStyle, backgroundExtensionEffect, tabBarMinimizeBehavior,
#   symbolEffect, .paging
# ABSENT on 26.5 — Xcode 27 only: swipeActionsContainer, reorderContainer
grep -c "func glassEffect" "$SC"; grep -c "swipeActionsContainer" "$SU" "$SC"
```

---

## 9 · Second batch of sessions — logged, not yet worked through

Karan supplied five more transcripts on 2026-08-18. Each gets one line here so nothing is lost;
none has been turned into a plan yet.

| Session | The one thing Jade should take |
|---|---|
| **Design principles** (Linda & Doug) | The eight principles are a **test to run every flow against** — and *responsibility* is the one Jade is already built on, stated better than we state it: ask for data at the right moment, only what is necessary, transparent about why. Their AI example is ours exactly: a model suggesting something harmful because it did not know a constraint. `runAIActions()` is where that lands. |
| **Compose advanced graphics effects** | `TimelineView` + `layerEffect` is the honest way to build §1.5's mesh hero — a shader is stateless, so time must be passed in. Also the "creative pipeline" framing: every modifier is a stage, and Jade's cycle position is a perfectly good input to one. |
| **Lazy stacks and scrolling** | 🔴 Directly affects the transaction list. **Do not filter rows with a conditional in the view body** — filter at the data level, or lazy stacks keep views alive and re-evaluate off-screen rows. Also: `.scrollTransition` must not push a view into the visible rect (§3.4's carousel effect needs checking against this), and **never use absolute content offset** with a lazy stack — it is estimated. |
| **Swift Charts** | The donut and the category bars are `Chart` + marks by composition, not custom drawing. `chartOverlay` + `ChartProxy.value(at:)` is how Flow 03's rail gets a scrub interaction. Accessibility labels/values per mark are free and Jade's charts have none today. |
| **Designing intuitive search** | Jade has **no expense search at all**, and this session says where it goes: a search field in the *bottom* toolbar for reachability, scoped so people know they are searching transactions. **Search tokens** are the interesting one — "Joshua Tree in 2021" maps directly onto "Spar in March", which is a question Jade users have and currently have to ask the AI. |
