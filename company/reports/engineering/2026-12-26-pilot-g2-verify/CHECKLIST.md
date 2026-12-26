# G2 verification checklist (written before checks ran). Worktree co-security-f72b20 on 3389cbf9 + uncommitted diff + PilotFixesGroup2Tests.swift
R1 XLSX.swift reader: 
 1.1 le16/le32/slice throw on OOB (negative or past end) - read code; every old u16/u32/subdata call replaced (grep shows no leftover .u16/.u32 callers).
 1.2 Caps: file 20 MB (rows), part 64 MB and total 128 MB checked on the CLAIMED size BEFORE read, entries <= 10,000, rows <= 100,000, columns < 1,000. Zip64/0xFFFFFFFF size -> tooLarge.
 1.3 Empty deflate part: size==0 -> Data(); compressed==0 with size>0 -> throw; no `baseAddress!` on empty buffer.
 1.4 column(ref): A-Z only, 1-3 letters, otherwise nil; col >= maxColumns -> overLimit.
 1.5 shared-string index: strings.indices.contains (negative and large Int).
 1.6 date serial: finite and 0...2,958,465 before Int().
 1.7 abortParsing from delegate callbacks; overLimit checked after parse -> throw.
 1.8 Residual trap/overflow hunt: Int(...) conversions, indexes, force unwraps, arithmetic; memory amplification (probe: 100k rows each with a cell in column 999).
R2 Put HEAD's XLSX.swift back (plus a shim for the new constants so the test file compiles) with the new test file kept; run --filter PilotFixesGroup2Tests; report which tests crash/fail; restore; shasum.
R3 isBrokerFile: rule = securities sign AND trade sign. Probe by running: German bank + Kurs column + 12-char ref; PayPal; Revolut bank; Revolut trading (Ticker/Quantity/Price per share, no ISIN); Trade-Republic-style; ISIN in description text; list wrongly refused / wrongly accepted.
R4 StatementImportSheet: both failures set phase .failed and return before `srcs.append`/`show` (nothing saved/previewed); texts equal the agreed EN/DE character for character (compare engineering-state.md G2 copy with source literal and catalogue); status() is a ScrollView with the button inside; note broker PDF via AI path.
R5 No personal data in the diff/tests; ANDROID_PENDING row accurate.
R6 Full `swift test` passes.
