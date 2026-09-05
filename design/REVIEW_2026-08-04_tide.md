# TIDE — liquid glass, colour, and the onboarding
**2026-08-04.** Source: `design/Mobbin Ideas/TIDE ios Mar 2026.zip` — **257 screens, all reviewed**
(contact-sheeted 24 at a time, then read ~20 at full resolution and sampled pixel values off the
originals rather than eyeballing them).

TIDE is a sleep / focus / meditation app, not a finance app. That matters: almost none of its
*content* transfers, but its *surface* is the best liquid-glass execution in any of the six sets,
and its onboarding is the most confident.

---

## 1. What the app actually is (flow logic)

Four tabs — **Home / Sleep / Meditation / Sound** — and a single organising idea: every screen is
a *place* with weather. The app has no neutral background anywhere. Each surface sits on a soft,
out-of-focus photographic field that changes with the section and the time of day:

| Section | Field | Sampled |
|---|---|---|
| Cover / hero | deep forest | `#2C3025` `#181C17` `#4E5343` |
| Onboarding | warm dark taupe | `#48403A` `#312D2E` |
| Home (day) | warm mauve-brown | `#312B2F` `#463F41` |
| Home (focus) | pale sky → sand | `#888F94` `#87817A` |
| Sleep | deep slate blue | `#29343B` `#222B33` |
| Meditation | bone white | `#EAE2DB` `#EFE9E4` |
| Meditation (session) | dusty rose | `#654C4C` `#DDADAA` |
| Paywall | olive | `#444E39` `#656E58` |

Accents are used sparingly and only on actions: **sky `#7AC6DD`** (start a practice), **coral
`#E9635E`** (commit / choose), warm gold on the paywall CTA.

The flow itself is conventional — the interest is entirely in presentation. Three structural
things are worth noting:

- **Home Card Sorting** (`#35–38`) is the same feature as Jade's "Customise Overview", shipped
  earlier today. TIDE adds a **Smart Sorting** toggle above the list — auto-order by time of day
  and usage, with manual reorder as the fallback. Worth stealing later; it is the answer to
  "most people will never open the editor".
- **Home Space** (`#106–113`) lets you pick the background field itself, and separately choose
  which sections it applies to. Personalisation of the *environment*, not the layout.
- **Everything is resumable.** Nearly every screen has a floating mini-player, and the tab bar
  never disappears.

---

## 2. The liquid glass — the actual recipe

This is the thing to take, and it is four rules, not a filter.

### R1 — There is always a field behind the glass
Glass over a flat colour is just a lighter flat colour. TIDE's cards always sit on a large, soft,
**low-frequency gradient** (its photography is blurred to the point of being an abstract wash).
Without this, the rest of the recipe is invisible. *This is the rule Jade currently breaks: light
mode turns the ambient blobs off entirely and the cards are opaque.*

### R2 — The rim is the effect
Sampling `#80` down the leading edge of the Focus sheet: the background just above it is
`#7E736C`, the rim is `#796F67`, and the fill just below is `#786E66`. In absolute terms these are
almost identical — **the glass barely lightens the page at all.** What reads as "glass" is a
1px rim that is brighter than the fill, brightest at the top and fading down the sides, plus a
soft dark shadow *under* the same edge. Contrast between the rim and the fill is the whole trick;
overall lightness is not.

### R3 — The fill is a gradient, not a tint
Every card is a diagonal gradient from lighter (top-left) to darker (bottom-right), ~8% white to
~4%. A flat `rgba(255,255,255,.06)` reads as plastic; the tilt reads as a surface catching light.

### R4 — Selection inverts, it does not highlight
The onboarding tiles (`#1–2`) are the clearest case: unselected is barely-there glass with a pale
rim; selected is a **near-opaque light panel with dark text**. No border colour change, no
checkmark, no accent ring. The chosen thing stops being glass.

### What NOT to take
- **The darkness.** TIDE is a night app; Jade is opened in daylight to check a number. The recipe
  has to work on a light field, which means the rim goes *dark-on-light* rather than light-on-dark.
- **Blur everywhere.** TIDE can afford `blur(28px)` on a static screen. Jade already learned this
  the hard way today: a moving element with a backdrop-filter recomputes it every frame.
  **Glass belongs on things that do not move.**
- **Photographic backgrounds.** They cost megabytes and would fight the jade-tree identity.
  A CSS gradient field derived from the palette does the same job.

---

## 3. Onboarding (`#0–#23`)

The sequence: **cover → goal (2×2) → bedtime → "Customizing…" → breathing beat → "Finalizing
recommendations…" → sign-in → paywall.**

Four things it does well:

1. **The question is the whole screen.** Big two-line question, four tiles, one button. No card
   around the group, no progress bar, no header.
2. **Choices are large tiles with an icon, a title and a *consequence*** — "Improve sleep /
   Improve Your Sleep", "Improve focus / Beat Procrastination". Jade already does the
   situation+consequence pattern on one step (`.onb-choice.sit`); TIDE does it on every choice.
3. **The disabled CTA is the progress signal** — grey until a tile is picked, white the instant it
   is. (Same conclusion Acorns reached; Jade shipped this today.)
4. **The personalisation beat.** `#5–#7` are not loading screens — they are three staged moments
   ("Customizing…", a breathing ring, "Finalizing recommendations…") that make the setup feel
   like it produced something. It costs nothing and it is the reason the payoff screen lands.

**What NOT to take:** the paywall at `#15`, four screens into the app and before any value has
been delivered — same objection as Acorns, same `PLAN_monetisation.md` ordering.

---

## 4. What was built from this

All three are **opt-in and reversible**, because two of them reverse decisions this repo made
deliberately (opaque cards on 2026-08-03; ambient blobs off in light mode).

| | How to try it | Where |
|---|---|---|
| Liquid glass | Settings → Appearance → **Surface: Liquid glass** | `data-surface="glass"` |
| TIDE palette | Settings → Appearance → **Tide** | `data-palette="tide"` |
| Onboarding tiles + personalisation beat | `?demo=1&flow=onboarding` | `ONB_STEPS` |

See `HANDOFF.md` for the implementation notes and what each one costs.
