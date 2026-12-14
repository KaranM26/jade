# Verifier: AskActions freq_days clamp (2026-11-15) -- CHECKLIST (written before running; results appended below)
1. git diff touches only AskActions.swift and AskActionsTests.swift.
2. In-range behaviour unchanged: 0,0.5,-0.5,14.9,121,-3,NaN/inf,strings (reasoned from parseFloat at AskActions.swift:81-90).
3. swift test --filter AskActionsTests passes with fix; with old line reverted it crashes/fails; after restore diff is byte-identical to the pre-run diff.
4. Kotlin parity (Ask.kt:269): Double.toInt saturates; 1e30,-1e30,1.7e308,0,30 give same freqDays as iOS.
5. No other Int(Double) in AskActions.swift fed by model output.

## RESULTS -- overall PASS (no FAIL lines)
1. PASS. `git --no-optional-locks diff --stat`: AskActions.swift (3 lines, +2/-1) and AskActionsTests.swift (+9). Nothing else modified.
2. PASS (reasoned, parseFloat at AskActions.swift:81-90). parseFloat returns Double? and never NaN: .number returns nil unless finite; .string uses a regex-prefix then Double(), so NaN is unreachable (nil -> 0 -> 14). A string like "1e999" can yield +inf; the clamp now maps that to 1e9, which the old code would also have trapped on. Int() truncates toward zero, and clamp to +-1e9 is a no-op for |x|<1e9:
   0 -> 0 -> 14 | 0.5 -> 0 -> 14 | -0.5 -> 0 -> 14 | 14.9 -> 14 | 121 -> 120 | -3 -> 1 | nil/NaN/non-number/array -> 0 -> 14 | "30abc" -> 30 | "abc" -> nil -> 14 | 1e30 -> 1e9 -> 120 | -1e30 -> -1e9 -> 1.
   All unchanged from before for in-range values; only previously-trapping inputs differ.
3. PASS. With fix: "Test run with 14 tests in 2 suites passed" (incl. pantryFreqOutOfRange). Old line `let freqRaw = Int(o["freq_days"]?.parseFloat ?? 0)` restored temporarily: process died with "Fatal error: Double value cannot be converted to Int because the result would be greater than Int.max", "JadeCoreTests reported failures" (red confirmed). Fix restored from a byte copy; `git diff | cmp` against the pre-run diff: DIFF_IDENTICAL. (Test was not re-run after restore; the file is byte-identical to the one that passed.)
4. PASS (reasoned, Gradle not run). Ask.kt:269 `parseFloat(...)?.toInt() ?: 0`, then max(1, min(120, if (fr == 0) 14 else fr)). Kotlin Double.toInt() saturates (NaN->0, >Int.MAX -> Int.MAX_VALUE, < Int.MIN -> Int.MIN_VALUE). Ask.kt parseFloat also drops non-finite number primitives.
   1e30 -> MAX -> 120 (iOS 120) | -1e30 -> MIN -> 1 (iOS 1) | 1.7e308 -> 120 (120) | 0 -> 14 (14) | 30 -> 30 (30). iOS values are asserted by pantryFreqOutOfRange, which passed. Truncation toward zero matches on both sides.
   Minor note: a string "1e999" gives Infinity on both (Double() / toDoubleOrNull) and lands on 120 / 1 on both. Matches.
5. PASS. grep for `Int(` and `toInt()` in AskActions.swift returns only line 184 (the fixed one). No other Int(Double) conversion in the file.
