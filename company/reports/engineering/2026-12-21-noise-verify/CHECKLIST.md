# Checklist (written before running)
A. git diff HEAD: CorpusGates values unchanged; no removed #expect; no new skip/return path. (cmd: git diff HEAD | grep '^[-+]')
B. Categories.refined changes only `bills`; per corpus A-D count changed labels, each was `bills` (script noise-verify/b.py, python3 -I).
C. Raise CorpusGates.minRight["A"] by 1 -> `swift test --filter CategoriseCorpusTests` must fail; restore byte-for-byte (cmp vs backup).
D. Remove `if Demo.isOn { throw StoreError.demo }` in createEmpty -> `swift test --filter DemoTests`; report; restore (cmp). List every public static func in DeviceStore with order of Demo.isOn vs secret()/SecItem*.
E. Full `swift test` x2: totals + all issues.
