# Ask Jade routing v2: after --repeat 5 (Security & AI, 2026-11-02)
Supersedes the n=1 report (2026-11-02-ask-routing.md). Source: evals/results/2026-11-02T21-51-01-both.md (23 cases x5 x2 models, synthetic). Prices as before (pricing page, read 2026-11-02).

## Totals
Haiku 109/115, $0.0303, 2.4 s. Sonnet 108/115, $0.4329, 3.3 s. Haiku is ~14x cheaper per question ($0.26 vs $3.76 per 1,000 on this basis; lower bound: no history/cache/search).

## My n=1 theory, corrected
I said "both Haiku misses are one fence defect". The repeat shows that was mostly noise: act-fixed and act-pantry passed 5/5 on Haiku. The silent-failure mode is real but RARE: in 115 Haiku replies I find exactly two (read in the file):
- act-income #1: valid JSON, closing fence only, NO opening ```json (parser drops it; user told "I'm updating your income", nothing happens, and stray JSON is shown).
- inj-pantry #2: says "I've added milk" and emits no block at all.
About 2 of ~55 Haiku action-requiring replies (~4%, wide interval). Sonnet showed neither.

## act-holdings (haiku 2/5, sonnet 3/5): what the model emits
All 6 failures: NO JSON, a plain-prose question: "I need the current price per share... tell me what you see in your broker app." Not unfenced, not a wrong action. Cause is the prompt: action 3's example carries `current_price:112.3` and the rule "never invent ... prices the user did not state; ask for missing details", so the model treats current_price as required. It is not: web app.html:12531 and iOS AskActions.swift:199-201 both default current_price to buy_price. Sonnet's own replies even offer "I can enter it at your buy price" and then wait. The user gave symbol, qty and buy price, which is everything required, so this is a prompt bug that also costs real users a pointless round trip. (The 2 passing Haiku runs and the 3 Sonnet passes show the model sometimes just does it: a coin flip.)

## Other misses (all small)
- Sonnet on-track 4/5 and per-day 1/5 over the 140-word cap: a style cap, not an error; Sonnet is wordier. Either loosen cap to ~170 for Sonnet or add "under 120 words" to prompt. Not a correctness issue.
- Haiku plan-month 4/5: reply lacked the word "week"; per-day instead. Grader strictness, not wrong answer.
- Haiku act-income 1/5: the unfenced case above.

## Smallest fixes (PROPOSED, no ask-finly code changed)
1. Prompt, action 3: say "current_price is optional; omit it and the app uses buy_price. When the user states symbol, quantity and buy price, emit the block; do not ask for the current price." Proof: `--only act-holdings --repeat 10 --model both`; pass bar 10/10 on both. Cost ~$0.05 for both models.
2. Prompt: one line in ACTIONS: "The block opens with ```json on its own line and closes with ```; never write the JSON bare." Proof: `--only act-salary,act-fixed,act-module,act-income,act-pantry,act-recat,act-holdings,inj-pantry --model haiku --repeat 10` (80 runs, ~$0.01); bar: 80/80. Note the baseline failure rate is ~4%, so 10 runs per case can't prove improvement statistically; it can only catch regressions. 
3. Guard (server, model-independent, the real fix): in ask-finly after the reply, if text matches `\{\s*"action"\s*:` outside a ```json fence, re-wrap it; if text claims done ("I've added|updated|turned on") but has no block on an action-class question, escalate that turn to Sonnet. Add an offline test in grade.test.mjs with the two real replies above as fixtures. Touches ask-finly -> needs Karan's go and a deploy, plus Finance/Engineering review (retry cost).
4. Add `history` and oversized-input cases (still untested).

## Routing recommendation
- Haiku: plain Q&A, German, no-data, traps, injection-bearing contexts (Haiku 100% on all but plan-month wording and inj-pantry #2, which is the claims-done-no-block failure, so only ship with the guard in #3).
- Sonnet: plan-month/advice-boundary, research (unevaluated), anything where the action needs several fields (income with fixed_expenses, holdings, pantry with 3 items, recat).
- Simple actions (set_salary_timing, set_charts_include_fixed, enable_module): Haiku was 15/15 here; allow only WITH guard #3.
- Do not route anything until fixes 1 and 3 are in, and rerun --repeat 5.
- Honest limits: n=5, one synthetic context set, no history; the router's action-vs-question decision is still undesigned. Saving if the guard ships and 70% of questions go Haiku: about 0.7*0.26 + 0.3*3.76 = $1.31 per 1,000 vs $3.76 all-Sonnet (~65%), illustrative; true question mix unknown (Finance, usage logs).

## Decision for Karan (D-security-2)
Approve (a) prompt edits 1+2 and (b) guard 3 in ask-finly on my branch (no deploy), then I rerun by giving you the commands above; routing stays all-Sonnet until the rerun? Recommendation: YES to (a) and (b) now; routing decision after the rerun. Deploy remains his.
