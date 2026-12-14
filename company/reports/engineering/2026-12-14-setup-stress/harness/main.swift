import Foundation
@testable import JadeCore
// Setup stress test (D-founder-30). Real JadeCore: Onboarding.finish → StatementImport.preview/commit → OverviewModel,
// History.summary, closingPastCycles. Expected values come from the agreed rules (all-flows §1.5–1.7: "a month runs payday
// to payday"; D-founder-24 money in = what arrived, the setup answers are a plan; D-founder-28 alert/pace), worked out here.
func f(_ x: Double) -> String { String(format: "%.2f", x) }
nonisolated(unsafe) var fails = 0
func check(_ id: String, _ ok: Bool, _ msg: String) { if !ok { fails += 1 }; print("  \(id) \(ok ? "PASS" : "FAIL")  \(msg)") }
func day(_ s: String) -> CalendarDay { CalendarDay(iso: s)! }
func onboard(income: Double, payday: Int, on today: String, goals: [String] = ["saving"], invest: Double? = nil) throws -> JadeDB {
    var d = Onboarding.Draft()
    d.name = "Test"; d.country = "AT"; d.income = income; d.cycleDay = payday; d.stability = "steady"; d.goals = goals
    d.fixed = [FixedExpense(label: "Miete", amount: 890)]
    var db = try Onboarding.finish(d, into: JadeDB.empty(), today: day(today))
    if let invest { db = try db.settingProfileFields(["invest_goal": .number(invest)]) }
    return db
}
struct Row { let date: String; let name: String; let amount: Double }   // amount signed: + in, − out
func statement(from: String, to: String, salary: [(String, Double)], extra: [Row] = []) -> [Row] {
    var rows: [Row] = salary.map { Row(date: $0.0, name: "Gehalt Firma GmbH", amount: $0.1) } + extra
    var d = day(from)
    while d.serial <= day(to).serial {
        if d.day == 1 { rows.append(Row(date: d.iso, name: "Miete Hausverwaltung", amount: -890)) }
        if d.day == 5 { rows.append(Row(date: d.iso, name: "A1 Telekom", amount: -25.90)) }
        if d.serial % 3 == 0 { rows.append(Row(date: d.iso, name: "BILLA DANKT", amount: -35.40)) }
        d = CalendarDay(serial: d.serial + 1)
    }
    return rows.sorted { $0.date < $1.date }
}
func importing(_ rows: [Row], into db: JadeDB) throws -> JadeDB {
    let text = "Buchungsdatum;Empfänger;Betrag\n" + rows.map { r -> String in
        let p = r.date.split(separator: "-"); return "\(p[2]).\(p[1]).\(p[0]);\(r.name);\(String(format: "%.2f", r.amount).replacingOccurrences(of: ".", with: ","))"
    }.joined(separator: "\n")
    let t = StatementImport.csv(text)
    return try StatementImport.commit(StatementImport.preview(t, columns: StatementImport.detect(t), existing: db), into: db).db
}
func show(_ db: JadeDB, _ today: String, _ label: String = "") -> OverviewModel? {
    let m = OverviewModel(db: db, today: day(today))
    if let m {
        let b = CycleBounds.offset(0, rule: db.cycleRule, today: day(today))
        print("  \(label)app shows: cycle \(b.start.iso)..\(b.end.iso) share \(f(b.share)) · Day \(m.days.passed)/\(m.days.total) · in \(f(m.ledger.moneyIn))\(m.ledger.inIsExpected ? " (EXPECTED, nothing came in)" : "") · out \(f(m.ledger.out)) · left \(f(m.ledger.leftOver)) · alert \(m.ledger.isShort ? "on" : "off") · pace \(m.pace == nil ? "none" : "shown")")
    }
    return m
}
func cyclesCover(_ db: JadeDB, _ today: String, back: Int = 6) -> (gaps: [String], overlaps: [String]) {
    let r = db.cycleRule; var gaps: [String] = [], ov: [String] = []
    for o in 0..<back {
        let newer = CycleBounds.offset(o, rule: r, today: day(today)), older = CycleBounds.offset(o + 1, rule: r, today: day(today))
        if older.end.serial + 1 < newer.start.serial { gaps.append("\(CalendarDay(serial: older.end.serial + 1).iso)..\(CalendarDay(serial: newer.start.serial - 1).iso)") }
        if older.end.serial >= newer.start.serial { ov.append("\(newer.start.iso)..\(older.end.iso)") }
    }
    return (gaps, ov)
}
func shifted(_ db: JadeDB, firstFrom: String?) throws -> JadeDB { try db.settingProfileFields(["first_cycle_from": firstFrom.map(JSONValue.string) ?? .null]) }

// ---------- 1. pay on the 28th, setup on the 14th ----------
print("CASE 1  pay day 28, setup 2026-12-14, income 2678.57 (Karan's phone: expected €1,250 = 2678.57 × 14/30)")
let c1 = try onboard(income: 2678.57, payday: 28, on: "2026-12-14")
let m1 = show(c1, "2026-12-14", "no data   ")
// D-founder-31: the first cycle starts on the last pay day before setup, full pay expected
let b1a = CycleBounds.offset(0, rule: c1.cycleRule, today: day("2026-12-14"))
check("1a", b1a.start.iso == "2026-11-28" && b1a.end.iso == "2026-12-27" && m1?.days.passed == 17 && m1?.days.total == 30 && m1?.ledger.inIsExpected == true && abs((m1?.ledger.moneyIn ?? 0) - 2678.57) < 0.01,
      "D-31: \(b1a.start.iso)..\(b1a.end.iso), Day \(m1?.days.passed ?? -1)/\(m1?.days.total ?? -1), expected in \(f(m1?.ledger.moneyIn ?? 0)) (expect 28.11–27.12, Day 17/30, expected 2678.57)")
// statement 1 Nov – 14 Dec: 28 Nov 2026 is a Saturday, so the salary lands Friday 27 Nov; 28 Oct (Wed) is before the file
let s1 = statement(from: "2026-11-01", to: "2026-12-14", salary: [("2026-11-27", 2678.57)])
let c1s = try importing(s1, into: c1)
let m1s = show(c1s, "2026-12-14", "statement ")
let inFile = s1.filter { $0.date >= "2026-11-27" }, expIn = inFile.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }, expOut = -inFile.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount }
let b1 = CycleBounds.offset(0, rule: c1s.cycleRule, today: day("2026-12-14"))
check("1b", b1.start.iso == "2026-11-27", "the month runs payday to payday: expect 2026-11-27 (salary Fri 27.11), app starts \(b1.start.iso)")
check("1c", m1s.map { !$0.ledger.inIsExpected && abs($0.ledger.moneyIn - expIn) < 0.01 } ?? false,
      "money in = what arrived: expect \(f(expIn)) arrived, app \(f(m1s?.ledger.moneyIn ?? 0))\(m1s?.ledger.inIsExpected == true ? " and still says nothing has come in" : "")")
check("1d", m1s.map { abs($0.ledger.out - expOut) < 0.01 } ?? false, "money out since payday: expect \(f(expOut)), app \(f(m1s?.ledger.out ?? 0))")
let cov1 = cyclesCover(c1s, "2026-12-14")
check("1e", cov1.gaps.isEmpty && cov1.overlaps.isEmpty, "every day is in exactly one cycle: gaps \(cov1.gaps), overlaps \(cov1.overlaps)")
let orphan = s1.filter { $0.date >= "2026-11-27" && $0.date < "2026-12-14" }
print("  rows in the gap (in no cycle at all): \(orphan.count), in \(f(orphan.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount })), out \(f(-orphan.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount }))")
print("  ALTERNATIVE A, first cycle from the last pay day (first_cycle_from cleared):")
_ = show(try shifted(c1, firstFrom: nil), "2026-12-14", "  A no data   ")
_ = show(try shifted(c1s, firstFrom: nil), "2026-12-14", "  A statement ")
print("  ALTERNATIVE B, keep the setup-day start only until a statement or bank data reaches back past it (then as A):")
print("    no data: as today (Day 1/14, expected 1250.00); after the statement: as A")
// what History and Recap say for the cycles before setup
for o in 1...2 { if let s = History.summary(db: c1s, offset: o, today: day("2026-12-14")) { print("  History offset \(o): \(s.bounds.start.iso)..\(s.bounds.end.iso) in \(f(s.income)) out \(f(s.spent))") } }
let closed1 = try c1s.closingPastCycles(today: day("2026-12-14"))
for r in closed1.cycleHistory { print("  Recap record \(r.start)..\(r.end): in \(f(r.moneyIn ?? .nan)) out \(f(r.actual)) verdict \(r.verdict)") }
let firstClosed = closed1.cycleHistory.first { $0.start == "2026-10-28" }
check("1f", firstClosed == nil || (firstClosed?.moneyIn ?? 0) > 0, "a cycle the file only half covers (28.10–26.11, file starts 1.11, salary 28.10 not in it) is not closed as a loss: \(firstClosed.map { "in \(f($0.moneyIn ?? .nan)) out \(f($0.actual)) \($0.verdict)" } ?? "not closed")")

// ---------- 2. pay day 29, 30, 31 and February ----------
print("\nCASE 2  pay day 29/30/31 (the onboarding and Settings pickers offer 1…28 only; Ask can set salary_timing month_end)")
for pd in [29, 30, 31] {
    var db = try onboard(income: 3000, payday: 28, on: "2026-11-01")
    db = try db.settingProfileFields(["cycle_day": .number(Double(pd)), "first_cycle_from": .null])
    var lines: [String] = [], bad = false
    for t in ["2027-01-15", "2027-02-15", "2027-02-28", "2027-03-01", "2027-03-15"] {
        let b = CycleBounds.offset(0, rule: db.cycleRule, today: day(t)), len = b.end.serial - b.start.serial + 1
        if len < 28 || len > 31 { bad = true }
        lines.append("\(t)→\(b.start.iso)..\(b.end.iso)(\(len)d)")
    }
    let cov = cyclesCover(db, "2027-03-15", back: 14)
    check("2-\(pd)", !bad && cov.gaps.isEmpty && cov.overlaps.isEmpty, "stored day \(pd): " + lines.joined(separator: " ") + " gaps \(cov.gaps) overlaps \(cov.overlaps)")
}
// a person paid on the 30th who picks 28 (the nearest the picker allows): salary 2 days into the cycle
do {
    let db0 = try onboard(income: 3000, payday: 28, on: "2026-10-01")
    // the file ends on "today": nothing from the future
    let db = try importing(statement(from: "2026-10-01", to: "2026-11-29", salary: [("2026-10-30", 3000)]), into: db0)
    let m = show(db, "2026-11-29", "paid 30th, picked 28, on 29.11: ")
    check("2p", m.map { !($0.ledger.isShort) } ?? false, "two days before pay the alert stays quiet (pay is still to come): alert \(m?.ledger.isShort == true ? "ON" : "off"), in \(f(m?.ledger.moneyIn ?? 0)) expected \(m?.ledger.inIsExpected == true)")
}

// ---------- 3. pay early (Friday before a weekend pay day) or late ----------
print("\nCASE 3  pay arrives early or late (pay day 28)")
do {
    let db0 = try onboard(income: 3000, payday: 28, on: "2026-09-01")
    // 28 Nov 2026 = Saturday → Fri 27 Nov (early); 28 Dec 2026 = Monday; 28 Oct = Wed paid LATE on 30 Oct
    let db = try importing(statement(from: "2026-09-01", to: "2026-12-14", salary: [("2026-09-28", 3000), ("2026-10-30", 3000), ("2026-11-27", 3000)]), into: db0)
    let r = db.cycleRule
    let early = CycleBounds.offset(0, rule: r, today: day("2026-12-14")), late = CycleBounds.offset(1, rule: r, today: day("2026-12-14"))
    check("3a", early.start.iso == "2026-11-27", "early pay Fri 27.11 starts the cycle: \(early.start.iso)")
    let dbL = try importing(statement(from: "2026-09-01", to: "2026-10-29", salary: [("2026-09-28", 3000)]), into: db0)   // on 29.10 the late pay has not come
    let mL = show(dbL, "2026-10-29", "late pay, on 29.10: ")
    check("3b", mL.map { !$0.ledger.isShort } ?? false, "late pay (due 28.10, came 30.10): on 29.10 the alert stays quiet: alert \(mL?.ledger.isShort == true ? "ON" : "off"), in \(f(mL?.ledger.moneyIn ?? 0)) expected \(mL?.ledger.inIsExpected == true)")
    let oct = History.summary(db: db, offset: 2, today: day("2026-12-14"))
    check("3c", (oct?.income ?? 0) >= 3000, "the late October salary is counted in the October cycle \(late.start.iso.prefix(0))(\(oct.map { "\($0.bounds.start.iso)..\($0.bounds.end.iso) in \(f($0.income))" } ?? "nil"))")
}

// ---------- 4. income edge cases ----------
print("\nCASE 4  no income; income set but none in the file; two incomes")
do {
    let none = try onboard(income: 0, payday: 1, on: "2026-12-14")
    let m = show(none, "2026-12-20", "income 0: ")
    check("4a", m.map { !$0.ledger.isShort } ?? false, "no income entered and nothing yet: no alarm on day one (alert \(m?.ledger.isShort == true ? "ON" : "off"))")
    let set = try importing(statement(from: "2026-12-01", to: "2026-12-14", salary: []), into: try onboard(income: 3000, payday: 1, on: "2026-12-01"))
    let m2 = show(set, "2026-12-14", "income set, file has none: ")
    check("4b", m2?.ledger.inIsExpected == true && m2?.ledger.isShort == false, "pay not in the file reads as expected, alert quiet: expected \(m2?.ledger.inIsExpected == true), alert \(m2?.ledger.isShort == true ? "ON" : "off")")
    let two = try importing(statement(from: "2026-11-01", to: "2026-12-14", salary: [("2026-12-01", 1800), ("2026-11-01", 1800), ("2026-11-15", 1200)]), into: try onboard(income: 3000, payday: 1, on: "2026-11-01"))
    let m3 = show(two, "2026-12-14", "two incomes 1800+1200: ")
    check("4c", m3.map { abs($0.ledger.moneyIn - 1800) < 0.01 && !$0.ledger.inIsExpected } ?? false, "money in is what arrived so far (1800; the second pay on 15.12 has not come): \(f(m3?.ledger.moneyIn ?? 0))")
    let nov = History.summary(db: two, offset: 1, today: day("2026-12-14"))
    check("4d", abs((nov?.income ?? 0) - 3000) < 0.01, "November counts both pays: \(f(nov?.income ?? 0))")
}

// ---------- 5. savings goal larger than income ----------
print("\nCASE 5  savings goal larger than income")
do {
    let db = try importing(statement(from: "2026-12-01", to: "2026-12-14", salary: [("2026-12-01", 2000)]), into: try onboard(income: 2000, payday: 1, on: "2026-12-01", invest: 2500))
    let m = show(db, "2026-12-14", "goal 2500 > income 2000: ")
    // D-founder-32: a goal above income alerts only below €0 (left 942.50 → quiet)
    check("5a", m?.ledger.isShort == false, "D-32: goal above income, left \(f(m?.ledger.leftOver ?? 0)) ≥ 0 → alert \(m?.ledger.isShort == true ? "ON" : "off") (expect off)")
    check("5b", m.flatMap { $0.ledger.freeToSpend }.map { $0 < 0 } ?? false, "free to spend is negative, not hidden: \(m.flatMap { $0.ledger.freeToSpend }.map(f) ?? "nil")")
    let ob = Onboarding.Draft(); _ = ob
}

// ---------- 6. statement before / after setup ----------
print("\nCASE 6  setup 2026-12-10 (pay day 1); statement that starts before setup; one that ends before it")
do {
    let base = try onboard(income: 3000, payday: 1, on: "2026-12-10")
    let before = try importing(statement(from: "2026-11-01", to: "2026-12-12", salary: [("2026-11-01", 3000), ("2026-12-01", 3000)]), into: base)
    let m = show(before, "2026-12-12", "file 1.11–12.12: ")
    check("6a", m.map { !$0.ledger.inIsExpected && abs($0.ledger.moneyIn - 3000) < 0.01 } ?? false, "December's salary (1.12, before setup on 10.12) is this month's money in: \(f(m?.ledger.moneyIn ?? 0))\(m?.ledger.inIsExpected == true ? " EXPECTED" : "")")
    let ended = try importing(statement(from: "2026-10-01", to: "2026-11-30", salary: [("2026-10-01", 3000), ("2026-11-01", 3000)]), into: base)
    let m2 = show(ended, "2026-12-12", "file 1.10–30.11: ")
    check("6b", m2?.ledger.inIsExpected == true && m2?.ledger.isShort == false, "a file that ends before this month leaves it empty: pay expected, no alert (expected \(m2?.ledger.inIsExpected == true), alert \(m2?.ledger.isShort == true ? "ON" : "off"))")
    let h = History.summary(db: ended, offset: 1, today: day("2026-12-12"))
    check("6c", abs((h?.income ?? 0) - 3000) < 0.01, "History shows November whole: \(h.map { "\($0.bounds.start.iso)..\($0.bounds.end.iso) in \(f($0.income)) out \(f($0.spent))" } ?? "nil")")
}

// ---------- 7. change the pay day after setup ----------
print("\nCASE 7  pay day 28 → 1 after setup (2026-12-14), with a statement 1.11–14.12")
do {
    let db = try importing(statement(from: "2026-11-01", to: "2026-12-14", salary: [("2026-11-27", 3000)]), into: try onboard(income: 3000, payday: 28, on: "2026-12-14"))
    var d = SettingsEdit.BudgetDraft(db.profile!); d.cycleDay = 1
    let moved = try db.settingProfileFields(SettingsEdit.budgetFields(d))
    let m = show(moved, "2026-12-14", "after the change: ")
    let b = CycleBounds.offset(0, rule: moved.cycleRule, today: day("2026-12-14"))
    check("7a", b.start.iso == "2026-11-27" && b.end.iso == "2026-12-31", "the new month runs from the 1st, pulled to 27.11 by the pay that landed 4 days early: \(b.start.iso)..\(b.end.iso) (expect 2026-11-27..2026-12-31)")
    let cov = cyclesCover(moved, "2026-12-14")
    check("7b", cov.gaps.isEmpty && cov.overlaps.isEmpty, "no day lost or doubled: gaps \(cov.gaps) overlaps \(cov.overlaps)")
    _ = m
    let closedA = try db.closingPastCycles(today: day("2026-12-14")), closedB = try closedA.settingProfileFields(SettingsEdit.budgetFields(d)).closingPastCycles(today: day("2027-01-02"))
    print("  Recap records before the change: \(closedA.cycleHistory.map { "\($0.start)..\($0.end)" }); after: \(closedB.cycleHistory.map { "\($0.start)..\($0.end)" })")
    let recs = closedB.cycleHistory.compactMap { r -> (Int, Int)? in guard let s = CalendarDay(iso: r.start), let e = CalendarDay(iso: r.end) else { return nil }; return (s.serial, e.serial) }.sorted { $0.0 < $1.0 }
    let overl = zip(recs, recs.dropFirst()).filter { $0.0.1 >= $0.1.0 }.count
    check("7c", overl == 0, "Recap records never overlap after the change: \(overl) overlapping")
}

// ---------- 8. cycle shown vs History vs Recap ----------
print("\nCASE 8  the same cycle in Overview, History and Recap (pilot-like store, pay day 28, setup 2026-09-01)")
do {
    let db = try importing(statement(from: "2026-09-01", to: "2026-12-14", salary: [("2026-09-28", 3000), ("2026-10-28", 3000), ("2026-11-27", 3000)]), into: try onboard(income: 3000, payday: 28, on: "2026-09-01"))
    let closed = try db.closingPastCycles(today: day("2026-12-14"))
    for r in closed.cycleHistory {
        let o = (1...4).first { CycleBounds.offset($0, rule: db.cycleRule, today: day("2026-12-14")).start.iso == r.start }
        let h = o.flatMap { History.summary(db: db, offset: $0, today: day("2026-12-14")) }
        let ok = h.map { abs($0.income - (r.moneyIn ?? .nan)) < 0.01 && abs($0.spent - r.actual) < 0.01 && $0.bounds.end.iso == r.end } ?? false
        check("8-\(r.start)", ok, "Recap \(r.start)..\(r.end) in \(f(r.moneyIn ?? .nan)) out \(f(r.actual)) vs History \(h.map { "\($0.bounds.start.iso)..\($0.bounds.end.iso) in \(f($0.income)) out \($0.spent)" } ?? "no matching cycle")")
    }
    let first = CycleBounds.offset(3, rule: db.cycleRule, today: day("2026-12-14"))
    print("  first cycle (setup 01.09 falls in 28.08–27.09): \(first.start.iso)..\(first.end.iso) share \(f(first.share))")
    let fr = closed.cycleHistory.first { $0.start == first.start.iso }
    check("8f", fr == nil || (fr?.moneyIn ?? 0) > 0 || fr?.verdict != "over", "the setup cycle, whose pay came before the user's data starts, is not closed as a loss: \(fr.map { "in \(f($0.moneyIn ?? .nan)) out \(f($0.actual)) \($0.verdict)" } ?? "not closed")")
}
// ---------- 9. setup with no data, then a bank sync brings the salary in ----------
print("\nCASE 9  setup 2026-12-14 with no data, pay day 28, then a bank sync (Founder, D-founder-31)")
func conn() throws -> BankConnection { try JSONDecoder().decode(BankConnection.self, from: Data(#"{"account_type":"CACC"}"#.utf8)) }
func synced(_ db: JadeDB, _ rows: [FetchedTransaction]) throws -> JadeDB {
    let p = BankSync.plan(fetched: rows, connection: try conn(), db: db, classifier: BankSync.classifier(for: db))
    return try db.inserting(transactions: p.transactions, incomes: p.incomes, userID: nil).afterInsert(today: day("2026-12-14"))
}
for payDate in ["2026-11-28", "2026-11-27"] {
    let start = try onboard(income: 2678.57, payday: 28, on: "2026-12-14")
    let m0 = show(start, "2026-12-14", "before sync         ")
    var fetched = [FetchedTransaction(externalID: "s1", date: payDate, merchant: "Gehalt Firma GmbH", amount: 2678.57, currency: "EUR", side: "CRDT", mcc: nil)]
    var out = 0.0
    for (i, d) in ["2026-11-30", "2026-12-01", "2026-12-05", "2026-12-10", "2026-12-13"].enumerated() {
        let a = [35.40, 890, 25.90, 61.20, 18.75][i]; out += a
        fetched.append(FetchedTransaction(externalID: "d\(i)", date: d, merchant: ["BILLA DANKT", "Miete Hausverwaltung", "A1 Telekom", "SPAR", "Café Central"][i], amount: a, currency: "EUR", side: "DBIT", mcc: nil))
    }
    let after = try synced(start, fetched)
    let m = show(after, "2026-12-14", "after sync (\(payDate)) ")
    check("9a-\(payDate.suffix(2))", m0?.ledger.inIsExpected == true && m.map { !$0.ledger.inIsExpected && abs($0.ledger.moneyIn - 2678.57) < 0.01 } ?? false,
          "money in switches from expected \(f(m0?.ledger.moneyIn ?? 0)) to actual \(f(m?.ledger.moneyIn ?? 0)) (expect 2678.57 once, not 5357.14)")
    check("9b-\(payDate.suffix(2))", m.map { abs($0.ledger.out - out) < 0.01 && abs($0.ledger.leftOver - (2678.57 - out)) < 0.01 } ?? false, "out \(f(m?.ledger.out ?? 0)) (expect \(f(out))), left \(f(m?.ledger.leftOver ?? 0)) (expect \(f(2678.57 - out)))")
    let again = try synced(after, fetched), m2 = show(again, "2026-12-14", "same sync again     ")
    check("9c-\(payDate.suffix(2))", again.incomes.count == after.incomes.count && again.transactions.count == after.transactions.count && m2?.ledger.moneyIn == m?.ledger.moneyIn,
          "a second sync of the same rows adds nothing: incomes \(after.incomes.count)→\(again.incomes.count), rows \(after.transactions.count)→\(again.transactions.count)")
    let bnd = CycleBounds.offset(0, rule: after.cycleRule, today: day("2026-12-14"))
    check("9d-\(payDate.suffix(2))", bnd.start.iso == payDate, "the month starts on the day the pay landed: \(bnd.start.iso)..\(bnd.end.iso)")
}
print("\n\(fails) FAIL")
