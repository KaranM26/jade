# Ask Jade routing v3: final recommendation (Security & AI, 2026-11-02)
Evidence: evals/results/2026-11-02T22-19-54-both.md (act-holdings x10) and 2026-11-02T22-23-45-both.md (23 cases x5 x2, build d093e55). Synthetic data, no history, no search. Prices: pricing page read 2026-11-02 (Sonnet 5.5 $2/$10, Haiku 5.5 $0.10/$0.50 per MTok).

## Numbers (read from the report tables)
| | before (21:51, old prompt) | after (22:23, d093e55) | cost, after | per 1,000 questions |
|---|---|---|---|---|
| Haiku | 109/115 | 113/115 | $0.0290 | $0.25 |
| Sonnet | 108/115 | 111/115 | $0.4258 | $3.70 |
Per-1,000 = run cost / 115, lower bound (no history/cache/search). Ratio ~15x. act-holdings x10: 10/10 both, $0.065. Zero action failures in 230 replies; the two earlier silent-failure modes did not recur.
Correction to Founder's note: Sonnet on-track is 2/5 (three over-length: #2 #4 #5), not 3/5; per-day 4/5. Total Sonnet misses = 4, matching 111/115.

## Remaining misses are all length, none is wrong content
- Sonnet on-track (3 fails) and per-day (1): over the 140-word cap. Sonnet is wordier on a plain question. Fix is cheap and not Haiku-specific: raise this case cap to ~170 OR add "Plain questions: under 120 words" to the prompt; I recommend the cap, since 148 words of correct arithmetic is not a defect, and a prompt length rule costs every answer quality. Karan's call (house style).
- Haiku no-data: 3/5 (my read of the table; Founder wrote 2/5). Fails are 163 and 167 words vs cap 160 (3 and 7 words over). Did the longer prompt cause it? Unlikely: the prompt change added ~70 words of unrelated rules (fence, optional current_price); with n=5 per cell, 5/5 -> 3/5 is inside noise (Fisher exact p ~ 0.44). Not worth a fix. Content is right in all five; it is the bare-profile case where the model pads with sync advice. If it persists after a --repeat 10 on no-data (~$0.01), tighten the cap to 180 instead of touching the prompt.

## Final routing recommendation
- Haiku first: plain questions about the user's own numbers, German, empty-data, traps, injection-bearing contexts, and the three simple one-field actions (set_salary_timing, set_charts_include_fixed, enable_module). All 100% at n=5 after the fix.
- Sonnet first: planning ("plan my month"), multi-field/list actions (update_profile with fixed_expenses, add_pantry_items, recategorize_merchant, add_holdings, add_watchlist), and anything research/web-search flavoured (never evaluated), advice-boundary questions. Haiku also passed these 5/5 here, but they are where a wrong action costs the user data, and n=5 on one context set cannot show a 1-in-50 rate. Revisit after a larger run (see below).
- Always Sonnet if the reply came back with the guard tripping: `claimsDoneWithoutBlock` -> re-ask on Sonnet (already coded, dormant).
- Never route on cost alone for cycle_check/inline calls without their own cases (not in the suite).
Illustrative saving if 70% of questions go Haiku: 0.7*$0.25+0.3*$3.70 = $1.29 per 1,000 vs $3.70 (~65%). Real mix unknown (see telemetry below).
Limits: n=5, one synthetic context set, no history cases, no German actions, no research. Before Haiku-first ships: add history-poisoning + oversized-input + one German action case, and rerun --repeat 10 (~$0.90).

## How ask-finly picks the route WITHOUT new telemetry
Decide per request from the request alone and store nothing:
1. Pure function `routeFor(question, kind)` in guard.ts (or route.ts): default Sonnet; return Haiku only when `kind==="chat"`, no research regex hit (the existing wantsResearch test), and the question matches NONE of the Sonnet triggers (planning words: plan|budget for|how should I; list/edit verbs: add|move|change|recategor|update|track|own|bought|watch + a digit/ticker; ... ) . Unsure => Sonnet. Fail-closed, so a miss only costs money, never correctness.
2. The 3 simple Haiku actions are matched positively by a short phrase list (salary arrives, show fixed costs in charts, enable/track <module>); everything else with an action verb goes to Sonnet.
3. Escalation guard (already in d093e55) catches Haiku's rare silent failure.
4. Tested offline: a table of the 23 eval questions + 20 invented phrasings -> expected route (no network).
No counters, no logging of question text, no new tables. What would need Karan's sign-off (charter: no telemetry): ANY aggregate count of question types or routes, including putting "haiku/sonnet" in `logUsage` labels (today labels are ask-finly:chat/research/continuation; the model name in a label is a count of routes per user-day via the usage table). Without it we can't measure the true mix or the saving; the evals give correctness evidence only. Recommendation: allow the model name (not question content, not category) in the existing usage row, since it carries no personal data and enables the cost check; if he declines, we ship routing blind and judge by the monthly Anthropic invoice vs Finance's model.

## What Karan must do to ship d093e55
Do NOT merge my branch: it is cut from the boot checkpoint (96ff7e6) and drags the whole checkpoint snapshot (company/, HANDOFF edits, other uncommitted files) into main. Karan's checkout is on android-cloud-features with the same ask-finly files UNCOMMITTED; a merge would stop on "untracked files would be overwritten". Instead apply the 4-file delta, which I tested read-only with `git apply --check` against his tree (clean):
```
cd /Users/karanmody/Documents/Finance/finly-cloud
git apply "/Users/karanmody/Library/Application Support/Claude/side-session-notes/local_83f98f1b-eef6-4e3f-bb91-d0e8725c63c2/security-reports/d093e55-ask-finly.patch"
node supabase/functions/ask-finly/evals/grade.test.mjs && node supabase/functions/ask-finly/evals/guard.test.mjs
git add supabase/functions/ask-finly && git commit -m "ask-finly: prompt.ts split, evals, current_price optional, action guard"
supabase functions deploy ask-finly
```
(Staging only supabase/functions/ask-finly keeps the commit to this one change; the rest of his uncommitted work stays untouched.) The patch is the diff 96ff7e6..d093e55 (104 insertions, 5 deletions: index.ts, prompt.ts, guard.ts, evals/guard.test.mjs), on top of the identical-to-main uncommitted prompt/index/evals.
Type-check caveat: index.ts has NEVER been Deno type-checked (not before the prompt.ts split, not after). `supabase functions deploy` bundles with Deno and fails on syntax/import errors but may not fail on type errors. If `deno` is installed: `deno check supabase/functions/ask-finly/index.ts` first. Otherwise deploy, then send ONE Ask Jade question in the app (an action: "Show rent in my charts too") and watch `supabase functions logs ask-finly`; rollback = redeploy the previous commit's index.ts. Risk is low (the guard is a pure string function and escalation is dormant) but it is a statement of belief, not a check.
Routing itself is NOT in d093e55 and is not shipped by that deploy: after it, ask-finly still answers every question with Sonnet.

## Decisions for Karan
D-security-3 (ship): apply the patch, commit, deploy as above? Recommend YES (real fix: users no longer get a pointless price question; guard live).
D-security-4 (telemetry): may the model name (haiku/sonnet only) go into the existing usage row? Recommend YES; otherwise routing ships blind.
D-security-5 (house style): loosen the plain-answer cap to ~170 words rather than tighten Sonnet's prompt? Recommend YES.
D-security-6: approve building the router (`routeFor`, offline-tested, default Sonnet) on my branch, then a --repeat 10 rerun (~$0.90) before it ships? Recommend YES.
