# REPORT: ledger vectors + Ledger.of fix (worktree co-security-f72b20)
Verdict: PASS WITH CONCERNS

A1 PASS  `python3 -I scratchpad/gen_ledger_vectors.py` wrote 38 cases; `cmp` of the output against Tests/JadeCoreTests/ledger-v1.json: IDENTICAL.
A2 PASS  json source = ledger_ref.py@e152c713...c5027 = `shasum -a 256 scratchpad/ledger_ref.py`.
B  PASS  `swift test`: 668 tests / 116 suites, 9 issues, all known noise: DemoTests.swift:156 keychain -25320 (1), CategoriseCorpusTests corpus A/B/C/D (8 = 4x2). fiveThousandLinesAreFast passed (955 ms). LedgerVectorTests, LedgerTests, LedgerSecondaryTests, LedgerExportTests, ForeignNotCountedTests all passed. Log: ledger-verify/full.log
C  PASS  each mutation fails >=1 case (logs mut1..6.log). Restored: MoneyModel.swift sha256 ad872ea9... same as saved copy; git diff still the intended change only in that file.
   1 drop own() from movedOut: foreign_excluded_row (moved_out)
   2 billsByDefault minus fitness: anchor_1_5 (bills, everyday)
   3 leftOver minus stillToCome: stc_case_and_spaces, anchor_1_5, stc_ignores_everyday_and_overridden, stc_ties, no_goal_no_free, free_to_spend_negative (+free_to_spend)
   4 isShort <=: short_exactly_goal, short_exactly_zero_no_goal
   5 case-sensitive tie sort: stc_ties
   6 inIsExpected ignores profile.income: no_income_no_plan (in_is_expected, is_short)
   Note: only movedOut's own() is mutation-tested; movedIn/loanOut/loanIn own() are not (case foreign_excluded_row covers only a tx).
D  PASS WITH CONCERNS  Structure differs from Swift: one `sweep` pass with an ordered bucket decision, Decimal half-up arithmetic, string dates, no Foundation/Corrections reuse; not a transliteration.
   CONCERN 1 (assumption matches ref, but ref disagrees with Swift and the stated intent): a row that is BOTH foreign and settled_by. Ref checks foreign first, so it counts it in not_counted (ref_ledger run: not_counted=1, CHF). Swift (`settledBy == nil` filter) does not count it. The assumptions array states the ref order ("foreign currency -> settled_by"), so the doc is honest, but the brief says settled is not counted as foreign. No vector has a foreign settled row (no case combines settled_by with currency), so this is untested and would diverge the moment one is added or Android ports from the ref.
   CONCERN 2: ref sums an excluded tx with amount <= 0 into moved_out (ref: -50.0); Swift requires `amount > 0` so ignores it. No case has an excluded non-positive tx. Not in the assumptions array.
   Ties: assumption (trimmed, lower-cased key, code-point order) matches ref code; Swift sorts (lowercased, raw) and the test compares normalised names. Match on stc_ties.
   foreign excluded rows: assumption and ref agree with Swift (not counted, in no moved sum).
E  PASS  Callers outside MoneyModel.swift: JadeUI/LedgerHero.swift:51,62,73,84-87 (display only), Plan.swift:72, Insights.swift:243 (stillToCome sum; order irrelevant), ImportReview.swift (its own notCounted, unrelated type), tests LedgerTests:32,183,331, DebtsCrowdTests:67, ImportReviewTests:27. None assumed foreign moved rows summed or case-sensitive tie order; all pass. LedgerTests:331 (foreign non-excluded, XAF, count 1) unchanged. UI change is visible: a foreign move now shows in the "not counted" hero note.
   Behaviour note: the old count skipped excluded foreign rows; the new count includes them (intended, B3).

Other
- docs/plans/ANDROID_PENDING.md has an uncommitted +1 line (D-engineering-11 Android debt) that was not in the starting git status; I did not make it. It describes this change accurately. Include it in the commit.
- Nothing committed, no stash, main checkout untouched; no servers started.
