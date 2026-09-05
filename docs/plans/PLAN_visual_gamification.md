# Prompt for Claude Code — visual & gamification layer ("jade tree" release)

Copy everything below the line into Claude Code as the task prompt. Read CLAUDE.md and HANDOFF.md first as usual.

---

Implement Finly's visual/gamification layer. Five workstreams, in this order (visual layer must be shippable even if the treat engine slips). Test each in `app.html?demo=1`; keep `makeDemoSb` in sync for any new function or table.

## Design constitution (applies to every workstream)

- **Numbers stay sober, feedback gets to play.** Balances, budgets, transaction lists, charts: no decoration changes. Celebrations, empty states, progress visuals, the tree: warm and alive.
- **Never punish visually.** No falling leaves, no wilting, no red shame states. The tree grows or rests.
- **Iconography consistency rule:** SVG line icons (`ICONS`) for structure/navigation; emoji for content items (pantry, treats); small inline-SVG illustrations for moments (empty states, celebrations). Never mix these roles.
- No streaks, badges, XP, or mascot characters. The tree is the only persistent character.
- Match the existing compact vanilla-JS style; `esc()` everything third-party; validate/clamp every AI-returned field.

## 1. Jade money tree redesign (`moneyTree()` in app.html)

Redesign the SVG as a respectful homage to the Chinese money tree / jade plant (Crassula "money plant"):
- Round, coin-like jade leaves (deep-to-light jade green range; keep the existing deterministic leaf-placement PRNG approach so it renders identically every time).
- Gold coins styled as ancient Chinese cash coins: round with a square centre hole, subtle stroke; they replace the current €-text coins. Coins appear progressively above ~55% health as today.
- A red ribbon tied at the trunk; a simple glazed ceramic pot (terracotta/ink tones that work in both themes) replacing the bare-roots look.
- Homage, not costume: no dragons, no lanterns, no lettering.
- Reactive states, CSS-only animation (respect `prefers-reduced-motion`): gentle idle sway of the canopy; a brief leaf-shimmer + one coin "materialising" (scale/fade keyframe) when net position increased since the last time the Savings tab was viewed (store last-seen net in localStorage). No negative animation ever.

## 2. Harvest moment (monthly check-in, `renderCheckin()`)

When the closed cycle ended UNDER budget: the check-in modal opens with a "harvest" header — a small version of the jade tree, N coins arcing onto it (N = min(5, ceil(surplus/50))), light confetti (CSS particles, ~1.5s, no library), and the line "You closed {cycle} {CUR}{X} under budget — your tree banked it." Over-budget cycles keep the current kind, plain check-in (no sad visuals). Reduced-motion: static tree + text.

## 3. Treat engine — AI-personalised, "earned permission" (new edge function + client)

New edge function `suggest-treat` (**Haiku 4.5**, uses existing ANTHROPIC_API_KEY):
- Input: `{surplus, cap, currency, recent_merchants}` where recent_merchants = last ~15 discretionary merchant names + categories only (NO amounts, NO dates — keep the payload minimal; this is consistent with what ask-finly already receives but stricter).
- System prompt: suggest ONE small treat the user demonstrably enjoys (from their merchants) costing ≤ cap; return STRICT JSON `{treat, emoji, est_price, reason}` (reason ≤ 12 words, e.g. "you love Gelateria Romano"). Never suggest gambling, alcohol as a reward framing, or anything ≥ cap. Sanitise all fields server-side (lengths, price clamp ≤ cap).
- Client (`maybeSuggestTreat()`), called from `generateInsights()` flow:
  - Eligibility gates (ALL must pass): current cycle, day ≥ 8, under pace by ≥ €15, projected to land under budget, AND no debts with balance > 0 exceeding 3× the surplus (windfall-to-debt principle wins). Cooldown: max once per 7 days, once per cycle (localStorage timestamp). Cap = min(10, 10% of under-pace surplus).
  - Renders as a `good`-level insight card: "🍦 Treat unlocked — you're {CUR}{X} under pace. {treat} ({CUR}{est_price}) is on the house. {reason}" with a dismiss that also arms the cooldown. Demo mode: canned gelato response.
- **Guilt-free absolution:** when a transaction appears within 5 days of an accepted/shown treat, in a matching category, amount ≤ cap × 1.5 → set `treat_ok:true` on it (local field). Render a small "guilt-free ✓" tag (like `oneoff-tag`, green) in Recent, drill-down rows, and period detail. Never tag more than one transaction per treat window.

## 4. Illustrated empty states + icon pass

- Five small inline-SVG illustrations in the jade-tree art style (same stroke weight/palette family, ~90×70, theme-aware via CSS variables): empty Portfolio (sprouting pot), Watchlist (telescope + star), Smart Shop pantry (basket), Debt (untangled knot / open hands), AI chat (the tree's leaf + sparkle). Replace the current text-only `glass-soft` empty states; keep the existing copy beneath the illustration.
- Icon audit: every `section-label`, settings card header, and modal `h3` gets its appropriate existing line icon where missing (several settings cards and modals have text-only headers). Add missing `ICONS` entries sparingly (max ~6 new icons) in the same 24×24 stroke style.

## 5. Shorter AI voice (`ask-finly` system prompt)

- Change the length guidance: default answers 60–90 words, lead with the concrete number/answer in the first sentence, then at most two supporting sentences; up to 300 words ONLY for meal plans/month plans; end with an offer to expand ("want the detail?") when there is more to say. Keep all existing action/security/research blocks intact.
- Insight card bodies (`generateInsights`) — tighten any body over ~22 words.

## Wrap-up

- Deploy reminders for the user: `supabase functions deploy suggest-treat` and `supabase functions deploy ask-finly`.
- Update HANDOFF.md current-state (per CLAUDE.md session-end convention): what changed, deployed vs pending, next step.
- Suggested manual test script: demo mode → Savings (tree), force a harvest (temporarily set checkin key), verify treat card renders with canned data, check reduced-motion, both themes, iPhone-width viewport.
