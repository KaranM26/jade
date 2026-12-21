# Report
A PASS: diff touches only the 2 claimed hunks; CorpusGates (lines 7-9) not in diff; 0 removed/added #expect; the only guard/return is the pre-existing SKIP (var renamed raw).
B PASS: refined() = (category == "bills" ? refineBills : category) (MoneyModel.swift:49-51). Script b.py output:
rules: [(8, 'housing'), (14, 'insurance'), (25, 'phone_internet'), (18, 'utilities')]
A lines 258 expected=bills 30 changed 25 {('bills', 'utilities'): 10, ('bills', 'phone_internet'): 6, ('bills', 'insurance'): 6, ('bills', 'housing'): 3} non-bills changed 0
B lines 184 expected=bills 23 changed 19 {('bills', 'utilities'): 7, ('bills', 'phone_internet'): 6, ('bills', 'insurance'): 4, ('bills', 'housing'): 2} non-bills changed 0
C lines 242 expected=bills 25 changed 22 {('bills', 'utilities'): 7, ('bills', 'housing'): 3, ('bills', 'insurance'): 7, ('bills', 'phone_internet'): 5} non-bills changed 0
D lines 232 expected=bills 23 changed 14 {('bills', 'utilities'): 6, ('bills', 'insurance'): 5, ('bills', 'housing'): 2, ('bills', 'phone_internet'): 1} non-bills changed 0
C PASS: minRight A 258->259 gave "Expectation failed: right >= CorpusGates.minRight[n] ?? 0 ... right -> 258" (CategoriseCorpusTests.swift:64); restored, cmp identical.
D PASS WITH CONCERNS: with the guard line removed DemoTests still PASSED (8/8, keychain answers on this Mac), so the test does not bite here; restored, cmp identical. Code path: without guard createEmpty evaluates secret() (DeviceStore.swift:47, may create a real keychain key) before persist throws .demo.
 Entry points (order):
 - secret() :47 no Demo check, reads/creates key (public, callers must guard)
 - hasStore :94 Demo.isOn short-circuit (no keychain)
 - adopt(portableFile:) :103 decode, then secret() at :105 with NO Demo.isOn check -> reaches keychain in demo mode (persist throws .demo after). Same bug class as createEmpty. CONCERN.
 - load() :112 Demo.memory first, then readSecret (only if no demo) OK
 - decode :129 no keychain
 - persist :137 Demo guard first (takes secret as param)
 - read(secret:) :144 guard !Demo.isOn OK
 - save :156 Demo guard first
 - createEmpty :168 guard first (new), then secret()
 - clear :177 Demo guard first, then SecItemDelete
E PASS: full swift test x2: 668 tests, 116 suites, passed, 0 issues both runs (e1.out, e2.out).
Sources restored; git status shows only the 2 original modified files.
