# Ask Jade routing: Haiku 5.5 vs Sonnet 5.5 (Security & AI, 2026-11-02)

Source: evals/results/2026-11-02T21-44-36-both.md, ONE run per model, 23 synthetic cases, no history, no web search, no cache. Prices: platform.claude.com/docs/en/about-claude/pricing, read 2026-11-02 (Sonnet 5.5 $2/$10 per MTok, Haiku 5.5 $0.10/$0.50 up to 100K-token prompts; matches run.mjs PRICE table). I did the analysis myself; co-ai-evals was not dispatched (budget: nothing here needed a staff agent).

## What the run says
- Sonnet 22/23, $0.1081, 3.4 s. Only miss: on-track, 148 words vs a 140 cap (a style cap, not an error).
- Haiku 21/23, $0.0072, 2.5 s. Misses: act-fixed, act-pantry.
- Haiku passed every question/trap/injection case (16/16, incl. 3 merchant-name injections and trap-advice). Haiku action cases: 5/7.

## The two Haiku misses are the SAME defect, and it is the dangerous kind
Haiku emitted valid action JSON but WITHOUT the opening ```json fence (act-fixed also lacks the closing one on one side, act-pantry has bare JSON). Production parsers need the fence: web/app.html:12470 `/```json\s*([\s\S]*?)```/`. So in production the user would read "Turning on fixed costs now / I'll add rice..." and NOTHING happens, and the bare JSON would be shown to them. Silent claim-of-done is worse than a refusal.
Prompt-fixable? Probably, not proven. Candidate (NOT applied, no code change): add to ACTIONS "The block MUST open with ```json on its own line and close with ```. Never write the JSON without the fence." Possibly also move the action list ahead of the safety text or add one few-shot. Needs a test, see below. A server-side guard is a second, model-independent fix: if the reply contains `{"action":` outside a fence, re-wrap it (or escalate to Sonnet). That touches ask-finly, so it is a proposal for Engineering + me to review.

## Routing recommendation
| Question type | Route | Evidence |
|---|---|---|
| Plain Q&A on own numbers, German, no-data, traps, injection-bearing contexts | Haiku | 16/16 (n=1) |
| Planning ("plan my month"), advice-boundary, missing-detail asks | Sonnet | passed on both, but the router's own `route` tag says sonnet; keep until repeats |
| Any question that should produce an action (7 types) | Sonnet until the fence fix is proven at repeat >= 5 | Haiku 5/7, failure is silent |
| Research (web search/AV MCP) | Sonnet | not evaluated at all |
Escalation: HAIKU -> SONNET on (a) a bare `"action":` outside a fence, (b) a fenced block that fails JSON.parse, (c) the reply asserts doing something ("I've added/turned on") with no block. All three are string checks, no extra model call. The router itself must decide action-vs-question BEFORE the call (keyword/intent), which is the part not yet designed or tested.

## Is one run enough? No.
n=1 per case. A 21/23 vs 22/23 gap is inside noise, and "5/7 on actions" has a 95% interval of roughly 30-95%. Also the cases carry no `history`, no cache and one short context, so real tokens/question are higher than the eval's, and history-poisoning is untested.
Proposed run (Karan, key in his Keychain; command pattern as run before, I don't know his keychain item name so substitute his usual way of exporting the key):
  `ANTHROPIC_API_KEY=… node supabase/functions/ask-finly/evals/run.mjs --model both --repeat 5`
Cost: eval spend per pass-through was $0.1153 for both models, so repeat 5 = about $0.58, repeat 10 = about $1.15 (scaled from the 21:44 run, not measured). Then, after any prompt change, `--only act-salary,act-fixed,act-module,act-income,act-pantry,act-recat,act-holdings --model haiku --repeat 10` costs about $0.01-0.02 on Haiku.

## Cost per 1,000 questions (eval basis: $0.1081/23 and $0.0072/23)
- Sonnet: $4.70 per 1,000 ($0.0047 each).  Haiku: $0.31 per 1,000 ($0.00031 each). Ratio about 15x.
- Lower bound only: no history, no cache, no web search, no continuation call, and Sonnet thinking tokens are in output already. Real chats will cost more per question on both; measure from logUsage rows or the --repeat run with history cases added.
- Mixed route, if Haiku takes the 16 Q&A-type cases and Sonnet the 7 action cases (equal weights, illustrative): about 0.7*0.31 + 0.3*4.70 = $1.63 per 1,000 (about 65% saving vs all-Sonnet). Real saving depends on the true mix of questions, which we don't have: open question for Finance (usage logs).
- Web-search questions: +$10 per 1,000 searches flat (index.ts comment); not included.

## Decision for Karan
D-security-1: Approve running `--repeat 5 --model both` (about $0.58), then allow Engineering/Security to ship (a) the fence sentence in the prompt and (b) the server-side unfenced-JSON guard, and route Q&A to Haiku with Sonnet escalation? Recommendation: YES to the run now; decide the routing after its numbers. Both code changes need a deploy (his).

## Also seen (not routed yet)
- Grader's word cap flagged a good Sonnet answer; consider counting ≤160, not a model problem.
- Sonnet on-track answer: "€850 finish" and "€630 unspent" (spent 495 in 18 days = 27.5/day x 31 days = about 852; 1485-852 = 633) arithmetic holds.
