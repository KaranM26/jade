# Mobbin review — Fey, Origin, Opal, GO Club, Acorns
**2026-08-04.** Source: `design/Mobbin Ideas/*.zip` (1,133 screens).

**Coverage, honestly:** I contact-sheeted all six sets and read ~220 screens closely,
chosen around the four things you called out (Fey/Origin dashboards, Opal/GO Club
story insights, Acorns onboarding). I did not look at all 1,133 — the long tail of
Origin web (389) and Opal (208) is mostly near-duplicate scroll states.

---

## 1. Origin — are we copying them?

**Short answer: no, and the gap is structural, not cosmetic.** But there are four
specific things to keep away from.

### What Origin actually is
A US wealth-management super-app. Bottom nav: `HOME / SPENDING / PORTFOLIO / INVEST /
ADVICE / MORE`. Feature surface: spend tracking, net worth, budgeting, credit score,
commission-free investing, cash account at 4.37% APY, automated index portfolios,
stock bundles, Roth IRA, **US federal + state tax filing** (via Column Tax), **estate
planning — wills and trusts** ($449 full price), human CFP advisors, and "Sidekick,"
their AI assistant.

Roughly half of that is US-regulated product that cannot exist in Jade: IRAs, US tax
filing, US estate law, US brokerage. Their moat is *licensed humans plus regulated
accounts*. That is a different company, not a competitor you accidentally cloned.

### Where you genuinely overlap
Spend tracking, category breakdown donut, budgets, recurring/subscription detection,
net-worth line, and an AI assistant answering questions about your own money. Every
one of those predates Origin by a decade — Mint, YNAB, Emma, Monzo, Copilot, Lunch
Money. Features aren't protectable; specific expression is. There is nothing here.

### Where you are structurally *un*-copyable
- **Local-first encrypted store.** Origin syncs everything server-side. Jade's data
  never leaves the device except the k-anonymous merchant-dict path. That is your
  whole positioning and it is the opposite of theirs.
- **The cycle model.** Jade's period is the user's pay cycle, not the calendar month.
  Origin is month-based throughout.
- **EU/PSD2, EUR, DE localisation.** Origin is USD/US-only.
- **The jade tree, palettes, the coach voice.** No analogue.

### The four things to actively avoid
1. **Do not name the AI "Sidekick."** That's their product name. `ask-finly` /
   "Jade AI" is fine and already differentiated.
2. **Do not adopt their trade dress**: warm cream (#F3F0E8-ish) + near-black navy,
   letterspaced ALL-CAPS micro-labels as nav (`TRANSACTIONS`, `NET WORTH`,
   `WHAT'S INCLUDED`), black pill CTAs, and their 3D-render illustration style
   (green cylinders, wooden house, floating calculator). That combination *is*
   recognisably Origin. Jade's indigo/olive/sky/terra + glass is already distinct —
   keep it.
3. **Do not copy their nav taxonomy** `HOME/SPENDING/PORTFOLIO/INVEST/ADVICE`.
   Jade's `Overview/Money/Invest/Jade AI/Settings` is different; leave it.
4. **Never paste their copy.** Marketing lines, onboarding text, disclaimer wording.
   Write your own even when theirs is better.

### One practical suggestion
Keep this file dated and in-repo. If anyone ever asks where a pattern came from,
"we surveyed the category in Aug 2026, here's the note, here's what we deliberately
rejected" is a much better answer than reconstructing it later.

---

## 2. Fey — the dashboard grammar (highest value)

You're right that Fey is the standout, and right that it's presentation, not data.
Fey's whole trick is **five reusable rules**, not a look:

### R1 — Every card has a *verdict*, not just a title
`Analyst ratings` → **Optimistic**. `Annual returns` → **Above average**.
`Annual margin trends` → **Expanding margins**. `Price target` → **$345.55 (+4.96%
potential)**. Title in white, verdict directly beneath in green/red, same slot every
time. You read the whole page without parsing a single chart.

> **Jade:** this is the biggest single upgrade available and it's nearly free.
> Add a verdict line to `.accent-hero` and to every section header in `renderCycle`
> / `renderHistory`. `Budget` → **€52/day available, on pace**. `Where it goes` →
> **Groceries up 22% vs last cycle**. You already compute all of it; you just print
> it in a different place, or not at all.

### R2 — The stat strip
One row, 8–10 pairs, thin vertical dividers, tiny grey caption over a big white
value. Zero card chrome. Fits a whole fundamentals dump in 90px of height.

> **Jade:** replace the two-tile `Earned / Spent` block in the hero with a 4–5 cell
> strip: Earned · Spent · Left · Per day · Days left. Same information, a third of
> the space, reads as one object instead of two lonely tiles.

### R3 — End-of-line value pills
The last point of each series gets a coloured chip pinned at the right axis
(`25.71B`, `9.01%`). No legend round-trip, no tooltip needed.

> **Jade:** `renderHistory`'s "Compare categories" line chart has a 6-checkbox legend
> below it. Pin the current value at the end of each line instead — the legend
> becomes redundant and the chart becomes readable at a glance.

### R4 — Forecast vs reported, paired bars
Dotted-outline bar = forecast, solid bar = actual, side by side per period, plus a
pinned annotation with a pointer: **"Missed by −4.83%"**.

> **Jade:** this is *exactly* budget-vs-actual. `CYCLE BREAKDOWN` currently shows a
> single progress bar per category. Paired dotted/solid bars per category, with
> "**€89 over on Shopping**" pinned to the offending bar, tells the story in one look.

### R5 — Shared-baseline comparison bars
`TSLA +71.50% / Consumer Cyclical +6.67% / US Market +21.76%` — three thin tracks,
same scale, value right-aligned.

> **Jade:** "This cycle vs your average vs your best cycle." You already have
> `cycle_history`; this is a small render on top of it.

**What NOT to take from Fey:** the near-black canvas with brand-colour wash, the
keyboard-shortcut letter badges (`A`, `E`, `F`), and the density. Fey is a desktop
terminal for people who stare at it. Jade is a phone app someone opens for 40
seconds. Take the grammar, leave the darkness.

---

## 3. Opal + GO Club — story-format insights

**Important finding: you already built this.** `renderRecap()` (app.html:6326) is a
full-screen story with segment dots, a skip button, a big-number card and a next
arrow — it fires on cycle close via `maybeRecap()`. The surface exists; it's just
plain. The ask isn't "build stories," it's "finish the one you have."

What GO Club/Opal add on top (in priority order):

1. **A Share button and a poster card.** GO Club's story card is a rounded panel with
   full-bleed artwork, the number, the label, a date line, and a barcode-style
   footer — then `Share`. This is your only organic growth loop and it costs one
   card style. *Privacy note: share must render a card with numbers the user
   explicitly chose to show, generated on-device. No server round-trip.*
2. **Tap-to-advance + auto-advance.** Currently there's a `→` button. Instagram
   grammar is tap-right/tap-left anywhere, with the dots filling on a timer. The
   dots you already have (`26px × 3px`, `.recap-dots i.on`) are the right shape.
3. **Colour per card.** GO Club gives each insight card its own flat colour —
   yellow for a prompt, green for a positive, red for a warning. Jade's recap cards
   are all `--bg`. One accent-tinted background per card type would carry most of
   the "story" feeling.

**The single best screen in either set** is GO Club 28:

> **"You're taking fewer steps than you usually do by now."**
> `Today 1,068`  ·  `Average 2,107`
> — with both curves overlaid: today as a thick coloured line stopping at a dot
> where you are now, the typical day as a thin black line running to the end.

That is Jade's pacing insight, verbatim, with the units swapped. *"You're spending
faster than you usually do by now — €412 vs €280 typical by day 11."* Cumulative
spend this cycle vs your median cycle curve, one dot for today, dotted continuation.
It beats a progress bar because it shows *shape*, not just position.

**What NOT to take:** Opal's gemstone/streak/leaderboard economy ("Top 17%
worldwide", peer comparison, referral gem tiers). It's well-made, but peer
comparison in a money app is a shame mechanic and it's against Jade's coach voice —
and comparing users would need data you deliberately don't collect.

---

## 4. Acorns — onboarding

Five things, all cheap, all applicable to `ONB_STEPS`:

1. **Persistent trust footer on every step.** A small lock icon + "We use bank-level
   security and 256-bit encryption" sits at the bottom of *every* form screen. For
   Jade the line is stronger and truer: **"Your data is encrypted on this device and
   never leaves it."** Jade's privacy story is better than Acorns' — and currently
   it's stated once and then dropped. Repeat it under every input.
2. **One question per screen, question as the headline.** Big bold question, no card
   around the answers, just tappable rows with a radio on the right. Nothing else on
   screen.
3. **Thin progress bar at the top** — Acorns adds it only for the long compliance
   stretch, not the whole flow. Sensible: show progress when the user needs to know
   it's finite.
4. **The disabled→enabled CTA is the progress signal.** Grey until valid, brand green
   the instant it is. No inline error until the user tries.
5. **End on a payoff screen, not a "done" screen.** Acorns closes onboarding with
   "Your Acorns Potential — $140,911" and a projection chart. Jade's equivalent:
   the first tree state, or "at this pace you'll keep €X this cycle." Finish on
   something earned.

**What NOT to take:** the plan-comparison table and "Try a month on us" mid-flow.
Acorns sells before it delivers value; per `PLAN_monetisation.md` that's the opposite
of the intended order.

---

## 5. Suggested order

| # | Change | Where | Effort |
|---|---|---|---|
| 1 | Verdict line on every hero + section header | `renderCycle`, `renderHistory`, `.accent-hero` | S |
| 2 | Stat strip replaces the Earned/Spent tiles | `renderCycle` | S |
| 3 | Pace curve card (GO Club 28) | `renderCycle` + `cycle_history` | M |
| 4 | Finish the recap story — colour, tap-advance, Share | `renderRecap` (6326) | M |
| 5 | Budget-vs-actual paired bars + pinned annotation | `CYCLE BREAKDOWN` | M |
| 6 | End-of-line value pills, drop the checkbox legend | `renderHistory` | S |
| 7 | Onboarding trust footer + payoff screen | `ONB_STEPS` | S |

Per `CLAUDE.md`, 3 and 4 are non-trivial enough to want a `/journey` pass first —
both sit on the primary spine (`stay-in-control-this-cycle`).

---

## 6. Two things found while looking, unrelated to Mobbin

- **The demo is showing an empty app.** `makeDemoSb()` hardcodes transactions to
  May–June 2026 (app.html:1502–1527). Today is August, so `?demo=1` renders
  "€0 last 30 days", an empty chart, "No expenses in this cycle yet", and a
  `NET SAVINGS PER CYCLE` total of **−€30.10 in red** driven by two cycles that
  themselves say "no data". Anyone hitting the demo link — App Store review, a
  press screenshot, a landing-page click-through — sees a broken product. The fix is
  to seed demo dates relative to `todayStr` rather than pinning them. Say the word.
- **Highlight flicker** — fixed, see HANDOFF.
