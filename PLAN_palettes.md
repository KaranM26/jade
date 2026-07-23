# Prompt for Claude Code — palette system v2 (4 palettes + pop color)

Copy everything below the line into Claude Code. Read CLAUDE.md and HANDOFF.md first. Client-only (app.html CSS + `PALETTES`), no deploys.

---

Replace the current palette lineup with four palettes and introduce a companion "pop" color pair. Test in `app.html?demo=1`, light + dark, every palette, iPhone width.

## Shared neutral core (light mode — identical across all palettes)

- page `--bg: #F7F5F0` *(palettes may tint this — see per-palette values)*
- cards: pure white surfaces (`--glass-bg` ≈ white at current opacities), hairline `#E9E6DE`
- ink `#2B2A26`, secondary `#6B6A62`, labels/hints `#98968C`
- **inputs/selects in light mode: white fill, `#D8D5CC` hairline border, ink text — the dark input chips may only exist under `[data-theme="dark"]`** (verify Settings renders correctly in light mode for every palette; this was the big regression last time)
- semantic (all palettes unless overridden): positive `#2F9E68` on `#E4F4EB`, negative `#D4553F` on `#FBEBE7`, warn `#BE8A2F` on `#F7EFDD`

## New variable pair: `--pop` / `--pop-soft`

A second accent for emotional moments — used by the treat-unlocked insight card, the "guilt-free ✓" tag, harvest confetti accents, and the Pulse "attention" dot. Wire those components to `var(--pop)` / `var(--pop-soft)` once; every palette then re-colors them. Deep-text variant `--pop-deep` for text on `--pop-soft`.

## The four palettes (replace forest/ocean/rose/mono in `PALETTES` + CSS)

**1. `indigo` — default, keep id.** page `#F7F5F0`, hero wash `#E9EAFB` (border `#DBDDF8`), accent `#6366F1`, deep `#4F46E5`, soft `#EEEFFD`. Pop: amber `#E9A13B`, soft `#FDEBD3`, deep `#A8681B`.

**2. `olive` — "Olive & oat".** page `#F6F1E7`, hero `#EFEDDC` (border `#E2DFC8`), accent `#7A8450`, deep `#5C6539`, soft `#EDF0E0`. Pop: pistachio `#B7CC8F`, soft `#DCE8C8`, deep `#556130`. Positive stays `#2F9E68` (cooler than the olive accent — must remain distinguishable).

**3. `sky` — "Sky & blush".** page `#F3F6FB`, hero `#E3EDFB` (border `#D3E1F5`), accent `#4E7DE0`, deep `#3B63B8`, soft `#EAF1FC`. Pop: blush `#E88BB4`, soft `#F6D9E5`, deep `#A34672`.

**4. `terra` — "Terracotta & sage".** page `#F8F2EC`, hero `#F5E3D7` (border `#EDD5C4`), accent `#C4704F`, deep `#9E5638`, soft `#F6EADF`. Pop: sage `#9DBB8E`, soft `#DEE8D8`, deep `#4F6647`. **Override: negative shifts to `#C13A2E`** (clearer red) in this palette only — the terracotta accent sits too close to the default negative and losses must never blur into brand color.

Swatches in the picker use each palette's accent; labels: Indigo, Olive, Sky, Terra. Migrate saved prefs: old `forest`→`olive`, `ocean`→`sky`, `rose`→`sky`, `mono`→`indigo` (read `PALETTE_KEY` once at boot, rewrite if legacy).

## Rules (enforce, don't interpret)

1. Pastel appears ONLY in: page bg, hero wash, soft pills/badges. Cards stay white. No grey-tinted card backgrounds in light mode.
2. Colored TEXT always uses the `deep` (or `*-deep`) variant; mid accents are for fills/icons/bars only. Every deep-on-white and deep-on-soft pairing must pass WCAG AA (4.5:1) — verify programmatically for all 4 palettes (small script, print the ratios).
3. Semantic colors always ship as deep-text-on-soft-tint pairs, never a mid-tone alone.
4. Dark mode: keep the existing dark token structure; only re-tint accent/pop hues per palette (dark surfaces unchanged). Verify charts re-color on palette switch (existing `setPalette` re-render already handles this — confirm the donut + tree pick up new accents).
5. The jade tree keeps its own fixed greens/gold (it is brand, not theme) — do NOT re-color the tree per palette; only its pot ribbon may use `--pop`.

## Verify

- Settings page in light mode, all 4 palettes: white inputs, legible labels (this exact page was the regression).
- Treat card + guilt-free tag + harvest render in `--pop` colors in all palettes.
- Contrast script output in the session log; HANDOFF.md updated per session-end convention.
