# Jade Co. — decision log

One line per decision Karan made in the Founder session. Newest last.

| Date | Id | Decision | Asked by |
|---|---|---|---|
| 2026-11-02 | D-0 | Company set up: departments as sessions, fully autonomous on own branches, nothing external without Karan. Markets AT+DE launch, SI+DK test. | founder |
| 2026-11-02 | D-engineering-1 | Worktree depts write state/reports to the shared notes folder; Founder syncs. No hook exception. | engineering (settled by Founder, operational) |
| 2026-11-02 | D-finance-1 | Yes: Tech Radar runs Mon + Thu 07:30 instead of daily (schedule updated). Karan: "Yes, Mon + Thu". | finance |
| 2026-11-03 | D-finance-2 | No Max: stay on Pro. Karan: "I do not need Max plan". | finance |
| 2026-11-03 | D-finance-3 | Company may use up to 75% of Karan's weekly Pro limit (was 25%). Karan: "you can use 75% of my weekly tokens". Finance re-set caps 2026-11-03 (state/finance.md). | Karan |
| 2026-11-03 | D-security-1 | Yes: run ask-finly evals --repeat 5 (~$0.58 est.); routing + fence guard decided after. Karan: "Running it". | security |
| 2026-11-03 | D-security-2 | Yes: ask-finly prompt fix (current_price optional in action 3, fence sentence) + server guard, built on security's branch, no deploy; proven by act-holdings --repeat 10 (bar 10/10) then a --repeat 5 rerun. Karan: "Yes, build it". | security |
| 2026-11-03 | D-security-3 | Shipped: patch applied on android-cloud-features, offline tests 32+13 pass, commit 1e9a8a0, `ask-finly` deployed to agdzhjmtainufezpgamx. Karan ran every step himself. Smoke test in app pending. | security |
| 2026-11-03 | D-security-5 | Yes: loosen the eval plain-answer word cap to ~170 (house style; not a prompt change). Karan: "Yes, both". | security |
| 2026-11-03 | D-security-6 | Yes: build router `routeFor` (pure, offline-tested, default Sonnet, no telemetry) on a branch cut from 1e9a8a0, then a --repeat 10 rerun (~$0.90) before shipping; ship is a separate decision. Karan: "Yes, both". | security |
| 2026-11-03 | D-security-7 | Haiku first for EVERY Ask question; Sonnet only (a) as the one-shot redo when Haiku drops/breaks an action block (settle) and (b) for research mode (web search, untested on Haiku). Replaces the allow-list router. Evidence: 22:23 run regraded at 170 cap, Haiku 115/115. Check before ship: offline tests + --model routed --repeat 5 (~$0.15). Karan: "Yes, do that". | security |
| 2026-11-03 | D-security-8 | cycle_check (end-of-cycle summary + recap check-in) also goes to Haiku, as built in 4422fdd; no eval cases yet. Karan: "No, Haiku too". | security |
| 2026-11-03 | D-design-1 | Explore a gradient app logo (within the decided moss family / coin-forest icon); show options, Karan picks before anything ships. Karan: "we should use some sort of a gradient ... most app logos do have a gradient and they look cooler than static colours". | design |
| 2026-11-03 | D-design-2 | Check Android home-page motion (emulator animator scale is 0, so set it to 1 first) and say what motion exists vs iOS and whether anything is needed. Karan: "for android on the home page is there no motion, or do we need something for the motion?" | design |
| 2026-11-03 | D-design-1 | Icon = B · Canopy light (radial #8C9C62 → #45522F → #232B19, top-lit pale-moss leaf #D8EAB0 → #93AF6E). Engineering ships it on iOS + Android from company/reports/design/2026-11-03-gradient-icon/ (b-canopy-light*.svg, options.json). Karan: "B · Canopy light". | design |
| 2026-11-03 | D-design-3 | Add the Android <monochrome> icon layer (themed icons, Android 13+) from company/reports/design/2026-11-03-gradient-icon/monochrome.svg, with the Canopy light icon. Karan: "Yes, add it". | design |
