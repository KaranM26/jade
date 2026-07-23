# Prompt for Claude Code — History donut + chart cleanup

Copy everything below the line into Claude Code. Read CLAUDE.md and HANDOFF.md first as usual. Client-only change (app.html), no edge functions, no migrations, no deploys.

---

Rework the History tab's charts: add a per-cycle "Where it goes" donut and remove two redundant charts. Test everything in `app.html?demo=1`.

## Final chart lineup (top to bottom)

1. **Spending over time** (existing range bar with Week/Month/6M/Year pills + tap-to-drill) — keep unchanged.
2. **NEW: "Where it goes" donut** (below).
3. **Income vs spending** — keep unchanged.
4. **Compare categories** (line, legend-toggle) — keep unchanged.
5. **REMOVE:** the "Where it goes, cycle by cycle" stacked bar (`chartStack`) and the "Spend vs budget" bar (`chartSpend`) — delete their cards, their `PUSH(...)` configs, and any now-dead variables (e.g. the `budgeted` array; check `labels`/`spent`/`perCycle`/`topCatKeys` for remaining users before removing — `spent` feeds the Income-vs-spending outflow math and stays).
6. Cycle breakdown cards + Net savings card — keep unchanged.

## The donut

**Card**: `chart-card glass`, title "Where it goes", with a cycle `<select>` (styled like existing selects) listing the four cycles using the exact labels the cycle cards use (`CYCLES[cid].label==='Current' ? 'Current cycle' : period`). Default: current cycle (`c4`). Selection lives in `S.donutCycle` and survives re-render.

**Data**: `getCycleTotals(selectedCid)` with `chartCats()` configs — this makes it automatically respect the fixed-costs blend toggle (`P.charts_include_fixed` → a `fixed_costs` slice appears and the total matches the breakdown list). Slices sorted descending by amount, each using its category `color`.

**"Smaller categories" grouping**: any slice under 3% of the cycle total is merged into one grey slice labelled "Smaller categories" (do NOT reuse the label "Other" — a real category with that label already exists and they must not be conflated).

**Rendering**: Chart.js `doughnut` (already loaded), `cutout` ~62%, no built-in legend. Center overlay: an absolutely-positioned theme-aware div showing the cycle total (`CUR` + amount, `font-u` bold) over a small "spent" caption. Below the chart, a custom HTML legend: one row per slice — color dot, category icon (`catIcon`), label, percentage (1 decimal), amount. Legend rows and slices are both tappable.

**Drill-down (reuse, don't build)**: tapping a slice or legend row for a real category sets `S.cycleId = selectedCid`, `S.openCat = categoryKey`, then `setView('cycle')` — the existing Overview category drill-down shows the transactions. The "Smaller categories" slice does the same but with `S.openCat = null`. Show the pointer cursor on hover like `chartRange` does.

**Empty state**: if the selected cycle has no expenses, show a compact `emptyState()`-style message in the card instead of an empty donut.

**Chart lifecycle**: register the donut in `HCHARTS` like the others so `renderHistory()` destroys/recreates it cleanly; changing the dropdown re-renders History (or just the donut card if simpler — but no chart instance leaks; verify by switching cycles 10× and checking `HCHARTS` handling).

## Verify

- Demo mode: donut renders for all four cycles, percentages sum to ~100, drill-down lands on the right cycle + category and back-navigation works.
- Blend toggle on/off: donut total equals the Spending list total in both modes.
- Both themes, iPhone-width viewport, `prefers-reduced-motion` unaffected (no new animation needed beyond Chart.js defaults, `animation:false` per `tuneCharts`).
- `node --check` both script blocks (extract them) or equivalent syntax check.
- Update HANDOFF.md current-state per the session-end convention.
