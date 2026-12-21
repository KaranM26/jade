# Checklist (worktree co-security-f72b20)
A1 `python3 -I scratchpad/gen_ledger_vectors.py` -> scratchpad/ledger-v1.json byte-identical (cmp) to Tests/JadeCoreTests/ledger-v1.json
A2 json `source` sha256 == `shasum -a 256 scratchpad/ledger_ref.py`
B1 `swift test` all pass except known noise (4 CategoriseCorpus, DemoTests:156 keychain -25320, fiveThousandLinesAreFast); report counts
C1-6 each mutation of MoneyModel.swift makes >=1 LedgerVectorTests case fail; file restored (sha256 ad872ea9... == saved copy)
  1 drop `&& own($0.currency)` from movedOut; 2 billsByDefault loses "fitness"; 3 leftOver subtracts stillToCome;
  4 isShort `<` -> `<=`; 5 tie sort back to `$0.name < $1.name`; 6 inIsExpected ignores profile.income
D1 ledger_ref.py structurally independent (Decimal, single sweep) not a transliteration
D2 assumptions array matches behaviour for settled_by, foreign excluded, ties
E1 grep callers of movedOut/movedIn/loanOut/loanIn/notCounted/stillToCome in native/ios; any test/UI assuming old behaviour
