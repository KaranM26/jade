# Plan — six-phase onboarding (config-driven, editable, animated)

Read CLAUDE.md + HANDOFF.md first. Builds the journey mapped in the artifact into a real flow.
Design goal above all: **every step is data, not code** — adding, reordering, rewording, gating, or
removing a step is a one-line change to a registry, never surgery on a monolith. Client-first
(app.html + index.html). No new tables. i18n + reduced-motion from day one.

**Out of scope here (separate tasks):** the jade-tree graphics/wind-motion upgrade (Karan will bring
a reference); the Investment tab's API-data × AI-insight integration; the notification/cycle-loop
system (its own plan — flagged in the journey map as the retention build).

---

## 0. What we're replacing

- `openJourney()` — one dense modal, ~9 fields at once, `journeyPreset()` silently auto-assigns
  modules, no bank step, no AI moment, no mid-flow payoff. Fired from `boot()` when
  `!P.onboarded || B.income<=0`.
- `index.html` — a full marketing landing (hero/preview/features/how/CTA/footer) in front of the
  login modal. **Karan's call: kill the landing; the entry is a clean login/sign-up screen.**

We keep the *data* `openJourney`/`journeyPreset` already gather (they're good questions) and re-stage
them; we replace the *delivery*.

---

## 1. Architecture — the extensibility backbone

### 1.1 A step is a self-contained descriptor
One registry array drives everything. Adding a step = appending an object; reordering = moving it;
gating = a `showIf`. No engine changes.

```js
// ONB_STEPS: ordered; the engine renders one at a time. Each step is pure-ish:
// it reads/writes the shared draft `s` and returns HTML. Nothing else knows the order.
const ONB_STEPS = [
  {
    id:'income',                 // stable key — used for state, resume, analytics later
    phase:2,                     // grouping for the progress indicator
    showIf:(s)=>true,            // conditional inclusion (e.g. hide 'debt-gap' if goal!=='debt')
    canSkip:false,              // renders a Skip affordance when true
    nextKey:'onb.next',         // Next-button label key (default 'onb.next')
    render:(s)=>`…html via t()…`,// body; reads draft s
    wire:(s)=>{},               // optional post-render listeners (live preview, focus)
    validate:(s)=>null,         // return an i18n message to block Next, or null to proceed
    commit:(s)=>{ /* fold answers into s */ },
  },
  …
];
```

### 1.2 The engine (thin, ~120 lines)
`startOnboarding()` mounts a full-screen shell into `#modal-root` (or a dedicated `#onb-root`) and
drives the list:
- **state**: `ONB` = the draft answers object + `idx` (current visible-step index into the *filtered*
  list `visibleSteps()` = `ONB_STEPS.filter(s=>s.showIf(ONB))`).
- **nav**: `onbNext()` runs `validate`→`commit`→advance; `onbBack()` reverses. Skips honour `showIf`
  live (answering "goal: saving" can reveal/hide later steps without breaking Back).
- **progress**: phase-based dots or a fill bar computed from position in `visibleSteps()`.
- **transitions**: forward = slide-in-from-right, back = from-left (reuse existing
  `--set-dur`/`--set-ease` + `setInRight`/`setInLeft` keyframes already in app.html — the Settings
  pane uses them, so motion is free and consistent).
- **finish**: last step's Next calls `finalizeOnboarding(ONB)`.

### 1.3 Draft state + resumability (technical requirement, not nice-to-have)
`ONB` persists to `localStorage` under `finly_onb_<uid>` = `{v:1, idx, draft}` on every transition.
On `boot()`, if `!P.onboarded`: resume at saved `idx` if a draft exists, else start at 0. Cleared on
`finalizeOnboarding`.
**Why it's required:** Phase 3 bank-connect leaves the app to Safari (Enable Banking PSD2) and
returns via deep link → `boot()` re-runs. Onboarding MUST survive that round-trip and land back on
the connect step, already advanced. Same mechanism also saves anyone who drops off mid-setup.

### 1.4 Commit layer (one place writes the profile)
`finalizeOnboarding(draft)` maps the draft → a single `profiles` update (mirrors today's
`saveJourney`): `display_name, country, currency, locale, income, fixed_expenses[], invest_goal,
goal, salary_timing, enabled_modules, cycle_day, onboarded:true`. Then `setCurrency();B=buildB();
refreshData();` clear the draft; render the Overview. Steps may also commit incrementally where it
helps (e.g. the bank/import step writes transactions immediately so the "found 218 transactions"
payoff is real).

### 1.5 Why this satisfies "editable & reworkable"
- **Add a step** (e.g. a future "household size" question, or a promo screen): append one descriptor.
- **Reorder / regroup**: move it; the progress indicator recomputes.
- **A/B or gate**: `showIf` reads the draft — pure data.
- **Reword / relocalise**: strings are `t('onb.*')` keys → a new language is a dict entry (§6),
  never a code touch. This is the same reason the language feature was cheap.
- **Reuse existing registries as the model**: this is exactly how `MODULES` and `SETTINGS_PAGES`
  already work, so it reads as native to the codebase.

---

## 2. Phase 0 — `index.html` becomes auth-only

Strip the marketing sections; the page *is* the sign-in/sign-up screen.

1. **Preserve, don't delete.** Move the current marketing markup to `landing.html` (unlinked) so the
   work + copy survive if we ever want a web acquisition page on a separate route. `index.html`
   keeps only: brand, a one-line value tagline, and the auth card (email + password, Google, Apple).
2. **Full-screen auth**, not a modal-over-landing. Login ⇄ sign-up toggle stays (`syncMode`). Keep
   the ambient gradient for warmth + a hint of motion (§5).
3. **Add Apple sign-in.** `sb.auth.signInWithOAuth({provider:'apple'})` on web; native iOS needs
   Sign in with Apple capability + the Supabase Apple provider configured (Service ID + key).
   **Dependency:** Apple Developer setup (same enrolment already pending for monetisation). iOS App
   Review effectively requires Apple sign-in once Google is offered — so this is also compliance.
4. Keep the landing i18n we added; the marketing-only keys become dead → prune them from
   `index.html`'s `S.de` when the markup moves (harmless if left, but tidy).
5. Auth success → `app.html`, where the onboarding engine takes over (unchanged redirect target).

---

## 3. Phases 1–5 — the steps (the registry contents)

Each ported from today's questions where they exist, re-staged one-idea-per-screen with `t()`
strings and the descriptor contract from §1.1.

**Phase 1 · Welcome & intent**
- `welcome` — expectation-setter ("~2 minutes, guided"). `canSkip:false`, no fields.
- `name_place` — first name + country (→ currency auto, language already device-driven). *(parity
  with today)*
- `goal` — "What do you want Finly to help with?" (budgeting/saving/debt/investing). Single tap.
  This answer feeds `showIf` on later steps + the module proposal (Phase 4).

**Phase 2 · Money picture** *(all parity with today, re-staged + live feedback)*
- `income` — amount + **payday day-of-cycle** (the differentiator; give it weight).
- `stability` — steady/varies/irregular.
- `fixed_costs` — add rent/phone/gym/… **with a live "cycle budget ≈ €X" line** in `wire()` that
  updates on input (first mini-aha, mid-form). Reuse `journeyPreset`-style maths.
- `gap` — borrowing to cover the month? `showIf` can keep this always-on; its answer influences the
  Phase-4 module proposal (debt) and tone.

**Phase 3 · Bring in the data** — see §4.

**Phase 4 · Meet Finly AI** — see §5-AI (`ai_intro` + `modules`).

**Phase 5 · Land on value**
- `first_look` — not a form: `finalizeOnboarding` has run, this step *is* the Overview with a
  one-line "here's your cycle, €X safe this week" + the money-tree seed + one **next best action**
  (connect bank / scan receipt / add first expense).
- `nudges` — notifications opt-in, framed as help ("ping you when payday lands / you're near the
  edge"). Writes a pref; the actual notification system is a separate build.

---

## 4. The connect-data step (Phase 3) — reuse, don't rebuild

`connect_data` renders the three-door fork; each door routes into an **existing** flow:
- **Connect a bank** (Autopilot/paid) → existing `renderBankPane`/`connectBank`. Before launching,
  persist onboarding state (§1.3). On deep-link return, `boot()` resumes onboarding at this step and
  advances (hook into the existing `bankCode`/`finalizeBankConnect` path). Free users hitting the
  gate see the paywall and fall back to a free door — never blocked.
- **Import a file** (free) → existing `handleImportFile`/`showImportMapper`, embedded. On confirm,
  advance with the "found N transactions" payoff.
- **Start fresh** (free) → `canSkip`; just advance.

No door is a dead end; whatever they choose, they leave Phase 3 having seen real numbers or knowingly
skipped.

## 4-AI. The AI concierge step (Phase 4)

- `ai_intro` — a short chat surface (reuse `ask-finly`, optionally a new `kind:'onboarding'`).
  Tappable prompts ("Saving for a move" / "Getting off my overdraft" / "Stop leaking money") + free
  text. The model reads the draft's real numbers + this context and replies warmly. Guardrails:
  read-only here (no `runAIActions` execution mid-onboarding); it *proposes*, the next step commits.
- `modules` — the proposal, **shown and confirmed**. Seed the toggle grid from `journeyPreset(draft)`
  (keep the existing smart default) OR from the AI's suggestion; render as the existing module-card
  grid (`pageModules` styling) pre-ticked and editable. `commit` writes `enabled_modules`. Turns a
  silent decision into an owned one.

---

## 5. Motion system

Reduced-motion respected globally (`@media (prefers-reduced-motion:reduce)` already guards app-wide).
- **Step transitions**: forward slide-from-right / back slide-from-left via existing
  `setInRight`/`setInLeft` + `--set-dur`/`--set-ease`.
- **Progress**: fill/dot animates on advance.
- **Live budget number** (fixed_costs step): a small count-up / tick when the preview changes — a
  new tiny helper `animateCount(el, from, to)`; disabled under reduced-motion (set final value).
- **Press feedback**: reuse the global `:active` scale already on buttons.
- **index.html**: keep the ambient gradient; add a gentle fade-up of the auth card on load.
- The broader app-wide motion polish + the **tree wind/graphics upgrade** are separate (Karan's
  reference pending) — this plan only animates the onboarding surfaces.

---

## 6. i18n

Every step string is `t('onb.<step>.<field>')`, added to both `en` and `de` in the app.html STRINGS
dict from day one; `checkStrings()` must stay at 0 missing. A future language = one dict block, no
step changes — exactly the property Karan wants. Keep index.html's separate `data-i18n` translator
for the auth screen.

---

## 7. Data, demo, migration

- No new tables. Draft lives in localStorage; the final write is one `profiles` update.
- **Demo mode**: `startOnboarding` must run against `makeDemoSb` too (it already has a generic
  insert/update). Gate any paid door (bank) as demo-unlocked or note "sign in to connect". Keep
  `makeLocalSb`/`makeDemoSb` in sync (CLAUDE.md).
- **Existing users**: `onboarded:true` already set → they never see it. A "redo setup" entry can live
  in Settings later (optional).
- `boot()` gate changes from `openJourney()` to `startOnboarding()` (resume-aware).

---

## 8. Verification (per milestone)

- Reset demo (or a fresh profile) → walk all steps; Back/Next never loses answers; `showIf` gating
  correct; progress accurate.
- **Resume**: kill mid-flow (and simulate the bank Safari round-trip) → reopens on the right step.
- fixed_costs live preview updates; count-up respects reduced-motion.
- Connect-data: each door reaches a live/known end; free-tier bank gate falls back gracefully.
- AI step proposes modules; confirm writes `enabled_modules`; `finalizeOnboarding` yields a correct
  first Overview.
- Both languages (`checkStrings()` clean); reduced-motion neutralises all transitions.
- index.html: auth-only, Apple/Google/email all route to app.html; landing preserved in `landing.html`.
- Sandbox/`node --check` the app.html JS as we've done all session.

---

## 9. Build order (start here)

- **M1 — Engine skeleton.** `ONB_STEPS` registry contract + engine (nav, progress, slide
  transitions, resumability) with 2–3 placeholder steps. Prove add/reorder is one line.
- **M2 — Port the questions.** welcome, name_place, goal, income, stability, fixed_costs(+live), gap
  → feature-parity with today, better UX. Retire `openJourney`; keep `journeyPreset`.
- **M3 — Connect-data fork** + bank round-trip resume + import embed.
- **M4 — AI concierge + module propose/confirm.**
- **M5 — Land-on-value + nudges opt-in** (pref only; notification system separate).
- **M6 — index.html auth-first + Apple sign-in** (separable; can slot anytime; Apple needs the
  Developer config).

Each milestone is independently shippable and verifiable. M1 is the keystone — once the engine +
registry exist, every later step is additive and reworkable, which is the whole point.

## 10. Related, deferred (tracked so they're not forgotten)

- **Notifications / cycle-loop** — the retention engine (journey map). Its own plan.
- **Jade-tree graphics + wind motion** — Karan bringing a reference.
- **Investment: API data × AI insight** — later stage. Design note for when we get there: keep the
  raw market layer (quotes/fundamentals/EPS/dividends/price history from the `quotes`/Alpha Vantage
  path) and the AI-interpretation layer *composable and separate* — the API returns numbers, a thin
  AI pass turns them into "what this means for you," and the UI can show either or both. Same
  philosophy as this plan: data-driven pieces the AI narrates, never one welded blob.
