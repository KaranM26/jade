# Google Stitch — prompt pack for Jade

Generated 2026-08-03 from the real tokens in `web/app.html` and the eleven flow specs in
`product/journeys/stay-in-control-this-cycle/flows/`.

---

## 0 · Read this before you paste anything

**Do not attach `web/app.html`.** It is 644 KB / 8,517 lines, and Stitch takes a text prompt
plus reference *images* — it does not read a codebase. Pasting it will either be truncated or
will bury the design signal in `classify()` and the Supabase shim.

What actually transfers:

1. **Part 1 below** — paste once, verbatim, at the start of the session. It is the design
   system distilled to what Stitch can act on.
2. **Screenshots** — attach 3–5 PNGs of the live app as visual reference. Take them from
   `npm run serve` + `?demo=1`. Best set: Overview (hero + cycle rail + grouped cards),
   Settings hub, History, a modal, and one dark-mode shot. These carry the glass/elevation
   feel that no amount of prose will.
3. **Part 2** — one flow prompt per generation. Do them one at a time; a single prompt asking
   for all eleven flows produces eleven mediocre screens.

Demo data is dated June/May 2026, so the current cycle renders empty. Date-shift a scratchpad
copy before screenshotting, or the hero and rail will be blank in your reference images.

---

## PART 1 — the system brief (paste once, verbatim)

> I am designing screens for **Jade**, a local-first personal finance app for iOS. It already
> exists and ships; you are extending an established design system, not inventing one. Follow
> this system exactly — do not substitute your own palette, type or spacing.
>
> **The product.** Jade answers one question at a moment of mild anxiety: *"can I spend this
> €40 — yes or no?"* Every screen serves a number the user is nervous about. The tone is
> calm, factual and adult. It never gamifies, never moralises, never celebrates with confetti
> over a debt. All financial data lives encrypted on the device; that fact is the product's
> main claim.
>
> **Platform.** iPhone, 393×852. Portrait only. Bottom tab bar with a sliding active pill.
> Sheets rise from the bottom. This is a web app in a native shell, so it should read as
> native-adjacent, not as a website.
>
> ### Colour — light mode
> | Role | Hex |
> |---|---|
> | Page background | `#F7F7F8` (cool off-white, no warmth) |
> | Card surface | `rgba(255,255,255,0.97)` on a `#E6E7EC` hairline |
> | Ink primary | `#20222B` |
> | Ink secondary | `#565B67` |
> | Ink tertiary | `#8B8F9C` |
> | Accent (indigo) | `#4F46E5` deep · `#6366F1` primary · `#818CF8` light |
> | Accent tint | `#EEEFFD` |
> | Positive | `#247B51` text on `#E4F4EB` |
> | Negative | `#BF412B` text on `#FBEBE7` |
> | Warning | `#8D6623` text on `#F7EFDD` |
> | Companion accent (warm) | `#E9A13B` on `#FDEBD3`, deep `#995E19` |
>
> ### Colour — dark mode
> | Role | Hex |
> |---|---|
> | Page background | `#0F0F18` |
> | Card surface | `rgba(33,33,52,0.62)` on `rgba(255,255,255,0.08)` |
> | Opaque surface | `#1A1A29` |
> | Ink | `#E8E8F2` · `#A4A4B8` · `#6E6E82` |
> | Accent | `#A5B4FC` · `#818CF8` · `#6366F1` |
> | Positive / negative | `#4ADE80` / `#F08C7E` |
>
> **Semantic colours always ship as deep-text-on-soft-tint pairs, never a mid-tone alone.**
> Every pair passes AA 4.5:1. Do not invent a mid-tone green or red.
>
> ### Typography
> - **DM Sans** is the UI face, weights 400 / 500 / 700 only. Never 800 — it is not loaded and
>   the browser fakes it.
> - **Tenor Sans** 400 is the display face, used in exactly three places: page titles (23px,
>   +0.3px tracking) and sheet titles (20px). Nowhere else. It is a seasoning, not a voice.
> - Money figures: DM Sans **700**, `font-variant-numeric: tabular-nums`, negative tracking.
>   Primary hero 54px / −1.5px. Secondary hero 38px / −1.6px. Stat values 25px / −0.4px.
> - Body 13–15px. Labels and captions 11–12.5px, weight 600.
>
> ### Shape and depth
> - Nested radius scale: **16px** outer cards · **12px** inner panels · **9px** icon tiles and
>   chips · **5px** the smallest chips. An inner radius is always the outer minus its padding,
>   so a chip inside a card inside a sheet each read as their own object. Pills are 99px and
>   stay 99px.
> - Elevation is **four stacked low-alpha shadow layers, never one diffuse blur** — a single
>   shadow reads as a sticker. Card default:
>   `0 1px 2px rgba(24,24,52,.05), 0 5px 8px -2px rgba(24,24,52,.05), 0 12px 20px -8px rgba(24,24,52,.05)`
>   Raised: add `0 24px 32px -12px rgba(40,32,193,.07)`. In dark mode, weight shifts onto the
>   1px contact layer — a wide soft shadow on a dark page reads as fog.
> - Icon tiles are **32px tinted squircles at 9px radius**, not circles.
>
> ### The grouped-list primitive — important
> Related rows live in **one card with hairline separators between children**, not as a stack
> of individually floating cards. A list of eleven separately shadowed panels is the mistake
> this system was corrected away from. One card, one shadow, hairlines inside. Empty states
> render their own single panel instead and are never wrapped in a group.
>
> ### Motion
> Spring `cubic-bezier(.22,1,.36,1)`. Children stagger in 45ms apart, capped at 8. Press
> drops an elevation rung — a press reads as being pushed *into* the page, not squashed.
> Sheets spring, backdrops only fade. All of it disabled under reduced-motion.
>
> ### Four palettes
> The accent is user-switchable across **Indigo `#6366F1`** (default), **Olive `#7A8450`**,
> **Sky `#4E7DE0`**, **Terra `#C4704F`** — each with its own page background in light mode and
> a lifted variant in dark. Design against Indigo, but never hardcode an accent into an
> illustration or a gradient that only works in one palette.
>
> ### Hard rules — these are product constraints, not preferences
> 1. **Never invent a number.** Placeholder figures must be plausible euro amounts, and any
>    figure shown twice on a screen must be the same figure.
> 2. **Every screen is bilingual EN/DE.** German runs ~20% longer. No fixed-height text
>    containers, no single-line assumptions, no truncation-dependent layouts.
> 3. The app is called **Jade** but never hardcode it — treat the name as a token that can
>    change.
> 4. **No analytics, no telemetry, no social proof, no streak-shaming.** Nothing that implies
>    data leaves the device.
> 5. **No ROI or savings claims anywhere.** Jade moves no money and negotiates no bills.
> 6. AI output always carries a **persistent, visible disclaimer** — never a one-time modal.
> 7. Contrast on any screen whose job is a number is non-negotiable. No wallpapers, no
>    gradients behind figures.
>
> Confirm you have the system, then I will give you one screen set at a time.

---

## PART 2 — per-flow prompts

Run these one at a time. Each assumes Part 1 is already in the session.

#https://developer.apple.com/documentation/SwiftUI

### Flow 02 · Get the money in (the trust screen)
> The screen shown before a first bank connection. It leads with one claim, alone, that no
> competitor can make: **"Your transactions stay on this phone. Jade has no copy of them."**
> Below it, four facts as plain sentences, not icons with labels: read-only and cannot move
> money · your bank login is never seen · the connection runs through Enable Banking, licensed
> under PSD2 · disconnect any time. Then the 90-day consent framed as renewable and reminded
> about, not as an expiry.
> Three actions in descending weight: primary "Continue to your bank", a secondary sceptic's
> door "How can the data stay on my phone?" opening a four-paragraph sheet with no diagram,
> and an escape "Import a statement instead — free, and nothing connects."
> Also design: the **bank picker** with search, the **no-match state** (which must offer the
> file route, never dead-end), and a **waiting pane** for the 30–90s redirect return that names
> the bank being connected.
> No bank logos anywhere — there is no licence to use them.

### Flow 03 · The verdict (Overview / home)
> The home screen, and the most important one. It answers "can I spend this €40?" in two forms
> depending on where the user is in their cycle: **Form A** early in the cycle shows the shape
> of the month; **Form B** later shows a per-day figure. A third **over-budget** form is calm
> and factual, never red-alarm.
> Design: hero figure at 54px with the currency mark one size rung down; a **cycle rail** —
> one thin vertical bar per day of the cycle, heights normalised to the heaviest day, heavier
> days emphasised, a today marker; then grouped cards for categories, recent transactions, and
> the income/fixed strip.
> Also design the **stale-data banner** that sits above the hero: it dates the number, offers
> one action, and never blocks. A number the user cannot date is a number that lies.

### Flow 04 · Trust and correct
> The correction loop. Screens: **(a)** a **review card** on Overview that appears when enough
> spend is uncategorised — dismissible, phrased as a queue and not an alarm, never a badge with
> a count that nags; **(b)** the **categorise sheet**, pre-filtered to unplaced rows, sorted by
> amount descending, and **batched by merchant** so forty supermarket rows are one decision, not
> forty; **(c)** a confirmation toast promising the same correction will not be needed twice.
> The batching is the whole design. A flat list of forty rows is the failure mode.

### Flow 05 · Ask Jade (the assistant)
> A chat surface that must never open on a blank box. Design: **(a)** the **empty state** — a
> short opener, three suggested questions, and two suggested tasks, where questions and tasks
> are styled as visibly different kinds of thing, because questions get answered and tasks
> change the app; **(b)** the **conversation** with an action result showing a
> before → after diff of each changed field; **(c)** an **undo affordance** on that result;
> **(d)** a **persistent disclaimer** under the input, always visible, never dismissible.
> Free users get five chats a month — design the remaining-count indicator that appears from
> the fourth chat onward, and it must be informational, not a pressure device.

### Flow 06 · Cycle close and recap
> A four-card full-screen recap at the end of a cycle, paced by dots — the only celebratory
> moment in the app, and it stays adult. Cards: the verdict for the cycle · the comparison to
> last cycle · one notable thing · the streak. The streak shows current **and** best, because a
> best that survives a reset is what makes a reset bearable.
> The "notable thing" card is **skipped entirely** when nothing is notable — three honest cards
> beat four padded ones. Design the three-card variant too.
> Never shown for a cycle with fewer than four transactions. No confetti over a bad month.

### Flow 07 · Lapse and return
> For someone coming back after weeks away. A **welcome-back screen replaces the hero** —
> because a hero built on six-week-old data is exactly the lie this flow exists to prevent. It
> states how long it has been and what is now stale, offers to refresh, and offers to show the
> old view anyway.
> **Nothing here moralises about the absence.** No "we missed you", no guilt, no streak-broken
> banner. A return screen that tuts is the fastest way to make a lapse permanent.
> Also design the **consent-expiring notification and banner** at T-14 and T-3 days, and the
> three-rung staleness ladder (fresh / stale / lapsed) as banner variants. Exactly one banner
> ever shows at a time.

### Flow 08 · Invest
> Screens for a module that is built but needs its gating and empty states designed. Design:
> **(a)** an **empty Portfolio** that explains what it becomes and offers exactly one way to
> start — never a suggestion of what to buy; **(b)** a **holdings list** with row sparklines,
> value and P/L; **(c)** a **stock detail** sheet with a 3-month chart and fundamentals;
> **(d)** an **AI read** panel with a persistent "AI-generated. Not investment advice. Review
> for accuracy." disclaimer; **(e)** a **cached-price state** showing the figure with its date
> rather than a blank when a market call is rate-limited; **(f)** two distinct **denial states**
> — a *limit* denial shows a reset date and no price, an *upgrade* denial opens the paywall.
> This is the highest-liability surface in the app. Never a buy or sell recommendation, never a
> gain framed as an achievement, never a ticker styled to feel like a trading terminal.
> Investment amounts use `$`, unlike the rest of the app.

### Flow 09 · Paywall
> Three tiers — **Track €0 · Autopilot €3.99 · Grow €6.99**. Design: **(a)** the **paywall
> sheet** with annual pre-selected and the per-month maths done for the user ("€3.99/mo, billed
> yearly at €39"), monthly one tap away and not visually punished; **(b)** a **trial toggle**
> the user flips on rather than a separate path; **(c)** a **"Due today: €0" bar stuck to the
> button**; **(d)** a **pre-charge screen** stating the exact amount, date and cancellation
> route in plain body text; **(e)** the **tier comparison matrix**; **(f)** a **limit-denial
> state** showing a reset date and no price at all; **(g)** a **lapsed-subscription state** that
> still lists existing bank connections.
> No "most popular" badge — with no users yet that is fabricated social proof. **No ROI or
> savings claim of any kind.** Every paywall names the specific free alternative to whatever was
> just blocked.

### Flow 10 · Identity (theme, language, settings)
> The highest-value visual work in this set. One page replacing three scattered surfaces, four
> groups: **Mode** — Light / Dark / System as three **device-shaped previews rendered from the
> real tokens**, not swatches and not screenshots, so you see the result before choosing.
> **Palette** — the four palettes each shown as a **miniature Overview with a real hero and
> cycle rail**, not a colour dot. **Language** — English / Deutsch / follow device.
> **Currency & country** — read-only summary linking to Profile.
> Also redesign the **settings hub** so every row shows its current value on the right: Profile
> shows name and country, Budget shows income and cycle day, Notifications shows "On · 4 of 7",
> Modules shows how many are on, Backup shows the date of the last export or "Never".
> No arbitrary colour picker — the palettes are designed against the elevation ramp and both
> themes, and a free RGB picker breaks contrast in cases nobody will test. No wallpapers.
> In German no row may truncate and no preview label may overflow.

### Flow 11 · Adjacent modules
> The modules branching off the spine: **Debt**, **Subscriptions**, **Smart Shop**, and a
> not-yet-built **Learn**. Design: **(a)** a **debt card** with a "claims headroom" control, and
> the single line it produces under the Overview verdict when switched on; **(b)** a
> **subscription list** with a price-rise flag for anything up more than 12% this cycle;
> **(c)** the **Modules settings page** — a two-column grid of cards with tinted icon heroes,
> where each row says **what the module changes**, not just what it is called; **(d)** an
> empty **Learn registry** state.
> Modules grid stays a grid — do not convert it to a grouped list; grouping a grid is wrong.
> Turning a module off and on again returns all of its data, so nothing may read as destructive.

---

## 3 · After Stitch returns something

Stitch will hand back HTML/CSS or a Figma paste. Treat it as a **mockup, not a patch**:

- `web/app.html` is two inline `<script>` blocks, vanilla JS, no build step and no framework.
  Stitch output will not drop in.
- The generated CSS will use raw hex and off-scale sizes. `docs/TOKEN_DISCREPANCIES.md` already
  tracks 153 font-sizes and 36 radii off-scale in the existing code — do not import more.
- Take the **layout decisions** from Stitch and re-implement them against the existing token
  names. That is the only lossless path.
