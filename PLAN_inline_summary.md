# Prompt for Claude Code — inline cycle summary on Overview

Copy everything below the line into Claude Code. Read CLAUDE.md and HANDOFF.md first. Client-only except no edge-function changes needed (reuses `ask-finly` as-is); nothing to deploy.

---

Replace the Overview's "Ask Finly AI about this cycle" navigation button with an **in-place AI summary**: the user taps once, the answer renders right there on the Overview; a follow-up handoff drops them into a pre-seeded chat only if they want more. Test in `app.html?demo=1`.

## Behaviour

**Button** (same spot as the current `ai-cta` in `insightsHtml()`, current cycle only — hide on past cycles): label "Cycle check" with the spark icon. States: idle → loading (spinner + "Reading your cycle…", button disabled) → result card → error (inline message in the card + retry, never `alert()`).

**The call**: `runCycleSummary()` invokes `ask-finly` with `buildAIContext()` and this fixed question (no history):
> "Give me a quick read of my current cycle in at most 80 words: am I on track for my budget, what's driving my spending, and one concrete suggestion for the remaining days. Plain text only."

Strip any fenced json block from the reply without executing it (this is a read-only surface — do NOT call `runAIActions` here).

**Result card** (`glass-soft`, replaces the button in place): spark icon + "Finly's read · today", the summary text, then two small actions:
- "Continue in chat" → create a NEW conversation in `CHATS` seeded with the exact question as the user turn and the summary as the AI turn (`ts` now), set it active, `setView('ai')`. The user lands mid-conversation and can follow up naturally with full context — this is the whole point of the multi-chat system.
- "Refresh" (small, muted) → bypasses the cache below.

**Cache (cost control)**: store `finly_cyclesum_<uid>` = `{date: todayStr, cycleStart, spent: ccTotal, text}`. On tap, reuse the cached text when date AND cycleStart match AND `ccTotal` is within €1 of the snapshot (data unchanged); otherwise fetch fresh. Never auto-fetch on page load — the call happens only on explicit tap (or Refresh). State lives in `S.cycleSummary` so `renderCycle()` re-renders it; seed `S.cycleSummary` from the cache at render time so the card survives tab switches for the rest of the day.

**Demo mode**: the existing canned `ask-finly` demo reply is fine; verify the card renders it and "Continue in chat" seeds a demo conversation.

## Constraints

- Current-cycle only; if the user flips to a past cycle, show neither button nor card.
- The summary card must never push the treat-unlocked insight out — it renders below `insightsHtml()` output, not inside the insights list.
- Respect the design constitution: numbers sober, no new colors beyond existing tokens (`--pop` for the spark accent if palettes v2 is already merged, otherwise accent).
- `esc()` the summary text; keep the compact code style.

## Verify

- Tap → loading → card; second tap same day → instant (cached, no network call — assert via a console counter in testing).
- "Continue in chat" lands in a new conversation with both turns visible and follow-ups working.
- Past cycle: no button. Error path: airplane-mode/network-fail shows inline retry.
- HANDOFF.md updated per session-end convention.
