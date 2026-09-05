# Mobbin review — second pass, against what shipped today
**2026-08-04.** Companion to `REVIEW_2026-08-04_mobbin.md`. That one asked "what should we
take". This one re-reads the same six sets *after* the build and asks "what's still missing".

Everything from pass 1 is now in (`HANDOFF.md` has the log). This pass covers the areas you
named: motion, flow structure, dashboards, AI, Settings, colour/theme, type, and new ideas.

Ordered by **value per hour of work**, not by section.

---

## Tier 1 — do these next

### 1. Replace `alert()` with a toast
**Where it hurts:** `alert('Backups are disabled in demo mode.')`, `alert(t('pf.alert.noPrices'))`,
and the `confirm()` in the local-store reset. A system alert is the single most jarring
thing left in the app — it breaks the native illusion instantly, and on iOS it renders with
the *website's domain* in the title.

**The pattern:** Origin's "✓ Category created — New category 'Beauty' was added to your
categories" slides in under the header and dismisses itself. GO Club uses the same for
"You have changed the icon to GO".

**Why it's tier 1:** it's ~30 lines (one `toast(msg, kind)` + a CSS class reusing the
existing `--set-dur`/`--set-ease` tokens), and it removes every remaining browser-chrome
tell in one pass. Destructive confirms should stay as real modals — Jade already has those.

### 2. A display face for numbers only
This is the biggest single "premium" lever left and it is nearly free.

Fey's whole feel comes from one decision: a tight geometric sans on the figures with heavy
negative tracking. Jade currently sets every number in the same UI face as the body text at
a heavier weight. The hero, the recap `rk-big`, the pace values and the stat strip are all
doing the same job Fey's numerals do — they just don't look like it.

**Scope it hard:** one extra family, applied *only* to `.ah-amount`, `.rk-big`, `.pace-val`,
`.sc-val`, `.onb-sum-big`. Everything else keeps the current face. Ship it behind the
existing `--font-u` / `--ts-d` token system so it's one variable to revert.

### 3. Skeletons instead of "Loading your data…"
Jade currently shows a text placeholder in the hero while the encrypted store unlocks.
Origin shows grey shimmer blocks in the exact shape of the cards that are coming
(`Origin iOS 30–34`). The perceived-speed difference is large and the work is small —
Jade's card geometry is fixed, so the skeleton is a static piece of markup.

### 4. Copy collision: "pace" now means two things
The AI header says **"You're €115 ahead of pace with 12 days left"** (pace = budget).
The new card says **"You're spending faster than usual by now"** and its sub-line says
**"Within €X of your usual pace"** (pace = your own history). Both are true at once —
you can be under budget and above your own norm — but the same word carrying opposite
valence two screens apart will read as a contradiction.

**Fix:** reserve *pace* for budget. Use *usual* / *normal* for the historical comparison.
One string change (`pace.sub.same`), no logic.

---

## Tier 2 — worth doing

### 5. Alternate app icons, one per palette
GO Club ships a grid of ~30 alternate icons and treats it as a headline feature
(`GO Club 92–94`). Jade already has four palettes; four matching app icons is the same
idea at a quarter of the cost, and it is exactly the kind of personalisation the Gen-Z
audience screenshots and shares. Capacitor supports alternate icons on iOS.

### 6. Tinted insight cards in the main feed
The recap now carries a tone per card (shipped today). The cycle feed does not — every
card is white/glass, so the "Treat unlocked" moment reads with the same weight as a list
of transactions. GO Club's feed alternates flat yellow (a prompt), green (a positive) and
red (a warning) and you can read the mood of the screen without reading a word.

Reuse the recap's `data-tone` values so there is one tone vocabulary, not two.

### 7. Live-validating password rules
Origin's signup (`Origin iOS 5–7`) shows the four password rules greyed out, and each one
turns green with a tick as you satisfy it. Jade's signup validates on submit. This is a
small change with a real drop-off effect, and it fits Jade's "show your working" voice.

Related, from the same flow: Origin prompts **"Want to use Face ID?"** as its own screen
right after first login. Jade already ships `@capgo/capacitor-native-biometric` — worth
confirming there is an explicit opt-in screen rather than a settings toggle people never find.

### 8. Chart draw-on animation
Every Chart.js instance in Jade sets `animation:false`, and the new pace curve is static
SVG. Fey draws its lines on. A 400 ms draw-on for the two hero charts only (pace curve via
`stroke-dasharray`, portfolio line via Chart.js) would land the motion where it earns
attention, and the existing `prefers-reduced-motion` guard already covers the opt-out.

Leave the dense charts static — animating six category lines at once is noise.

---

## Tier 3 — ideate

### 9. "Edit favourites" for the dashboard
Origin lets you choose and reorder the cards on Home (`Origin iOS 45`): Spent this month,
Net cash flow, Budget breakdown, Latest transactions, Upcoming, Credit score…

Jade already has the philosophy (modules are opt-in) but the Overview card order is fixed.
The same control applied to Overview would let the pace card, the tree and the recent list
be reordered per person. **Non-trivial — this one genuinely wants a `/journey` pass first.**

### 10. An explainer library
Acorns has full illustrated explainer screens — "What is a portfolio?", "What is the stock
market?" (`Acorns 37`) — written for someone who has never invested. Jade has `stock-read`
(AI, per-instrument), which is better for specifics but produces nothing for the general
questions a beginner actually has. A small set of static, translated explainers costs no
tokens, works offline, and is on-brand for a privacy-first app.

### 11. A pause moment before a big planned purchase
Opal's "Breathe In" (`Opal 101–102`) is an expanding ring you sit through before you can
unblock a distracting app — friction as a feature, and it is the most-copied thing in that
app. Jade's analogue: when you add an `upcoming` outflow above some share of the cycle
budget, offer a "sit with it" moment — a short timer, the number, and what it costs against
your per-day figure. Kind, not preachy, and it fits the coach voice.

### 12. Post-recap reflection
GO Club ends the day with **"Reflect on your journey"** — a stat row, then "How do you feel
about your progress so far?" on an emoji slider (`GO Club 45–46`). Jade's recap now ends on
the streak card. A one-tap mood capture after it, stored locally and fed to the coach, would
turn the recap from a report into a loop — and costs nothing in privacy terms because it
never leaves the device.

### 13. A vivid fifth palette
Indigo / olive / sky / terra are all muted and tasteful. Every Gen-Z-facing app in this
folder — GO Club's electric blue and acid yellow, Opal's iridescent gems — is *loud*. A
fifth deliberately saturated palette would cost one CSS block and give the audience you
named something to pick.

---

## Checked and deliberately not recommended

- **Origin's card-feed density.** Their Home is eight stacked cards before you reach
  anything actionable. Jade's Overview is tighter and should stay that way.
- **Opal's peer comparison and gem economy.** Same reasoning as pass 1: shame mechanic,
  needs data you don't collect.
- **Fey's dark terminal aesthetic.** Already covered in pass 1 — take the grammar, not the
  darkness.
- **Acorns' mid-flow paywall.** Against `PLAN_monetisation.md`'s stated order.
- **Origin's "Sidekick".** Worth restating: Jade's AI tab is *ahead* of it. The Ask / Do
  split — where "Do" items are real actions the model executes through `runAIActions()`,
  not just prompts — is a better idea than Origin's list of suggested questions. Don't
  regress it toward theirs.
