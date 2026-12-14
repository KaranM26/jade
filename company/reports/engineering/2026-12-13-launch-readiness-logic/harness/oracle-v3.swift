import Foundation
@testable import JadeCore
// Oracle for the money model (D-founder-24/25, all-flows §1.5–1.7). usage: oracle <pilot-statement.csv>
// Expected values are worked out HERE from the raw CSV with plain rules, never from the app's own logic.
// Only stable entry points are called: Onboarding.finish, StatementImport.preview/commit, OverviewModel.
let csvURL = URL(fileURLWithPath: CommandLine.arguments[1])
let today = CalendarDay(year: 2026, month: 12, day: 13)
func f(_ x: Double) -> String { String(format: "%.2f", x) }
func line(_ id: String, _ ok: Bool, _ msg: String) { print("\(id) \(ok ? "PASS" : "FAIL")  \(msg)") }
func onboard() throws -> JadeDB {
    var d = Onboarding.Draft()
    d.name = "Lena Huber"; d.country = "AT"; d.income = 3180; d.cycleDay = 28; d.stability = "steady"; d.goals = ["saving"]
    d.fixed = [FixedExpense(label: "Miete", amount: 890), FixedExpense(label: "Handy (A1)", amount: 25.90), FixedExpense(label: "Monatskarte", amount: 51)]
    return try Onboarding.finish(d, into: JadeDB.empty(), today: CalendarDay(year: 2026, month: 8, day: 28))
}
func preview(_ text: String, _ db: JadeDB) -> StatementImport.Preview {
    let rows = StatementImport.csv(text); return StatementImport.preview(rows, columns: StatementImport.detect(rows), existing: db)
}
let text = StatementImport.decode(try Data(contentsOf: csvURL))!
let db = try StatementImport.commit(preview(text, try onboard()), into: try onboard()).db

// ---- independent ledger from the raw file: date;valuta;"name";amount;cur;saldo
struct Raw { let date: String; let name: String; let amount: Double }
let raw: [Raw] = text.split(whereSeparator: \.isNewline).dropFirst().map { l in
    let c = l.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
    let p = c[0].split(separator: "."); let amt = Double(c[3].replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "."))!
    return Raw(date: "\(p[2])-\(p[1])-\(p[0])", name: c[2].replacingOccurrences(of: "\"", with: ""), amount: amt)
}
let moved: (Raw) -> Bool = { $0.name.hasPrefix("Umbuchung") }            // own savings, both directions (Rule 1)
// Rule 4: with only the current account, the card bill COUNTS as money out ("Credit card").
let cycleStart = "2026-11-27", cycleEnd = "2026-12-27"   // payday Fri 27.11 (28th is a Saturday)
let inCycle = raw.filter { $0.date >= cycleStart && $0.date <= today.iso && !moved($0) }
let expIn = (inCycle.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount } * 100).rounded() / 100
let expOut = (inCycle.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount } * 100).rounded() / 100
let card = inCycle.filter { $0.name.hasPrefix("Kreditkartenabrechnung") }.reduce(0) { $0 - $1.amount }

// V1 (L1) re-import adds nothing
// ===== D-founder-28 (2026-12-14): the other screens compare what happened with what happened =====
func edited(_ d: JadeDB, _ f: ([[String: Any]]) -> [[String: Any]], incomes g: (([[String: Any]]) -> [[String: Any]])? = nil) throws -> JadeDB {
    var o = try JSONSerialization.jsonObject(with: d.plaintext) as! [String: Any]
    o["transactions"] = f(o["transactions"] as? [[String: Any]] ?? [])
    if let g { o["incomes"] = g(o["incomes"] as? [[String: Any]] ?? []) }
    return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o))
}
let groups = db.profile?.categoryGroups
let isBill: ([String: Any]) -> Bool = { Categories.group($0["category"] as? String ?? "", overrides: groups) == .bills }
// V5a rent day never moves pace: the same store with every BILL row removed gives the same pace and usual
let noBills = try edited(db, { $0.filter { !isBill($0) } })
let a = OverviewModel(db: db, today: today), b = OverviewModel(db: noBills, today: today)
let billRows = db.transactions.filter { Categories.group($0.category, overrides: groups) == .bills && $0.excluded != true }.count
line("V5a", a?.pace != nil && a?.pace == b?.pace && a?.usualByNow == b?.usualByNow && billRows > 0,
     "pace with \(billRows) bill rows = pace without them: \(a?.pace.map { "\($0.mood) now \(f($0.now)) usual \(f($0.usual))" } ?? "nil") vs \(b?.pace.map { "\($0.mood) now \(f($0.now)) usual \(f($0.usual))" } ?? "nil")")
// V5b no history means no pace line: keep only this cycle's rows
let onlyNow = try edited(db, { $0.filter { ($0["date"] as? String ?? "") >= cycleStart } }, incomes: { $0.filter { ($0["date"] as? String ?? "") >= cycleStart } })
let c = OverviewModel(db: onlyNow, today: today)
line("V5b", c != nil && c?.pace == nil, "first cycle, no history: pace \(c?.pace == nil ? "absent" : "SHOWN") (expect absent)")
// V5c the alert: below €0 (or below the savings goal), quiet while pay is still expected. Expected from the raw ledger.
let goal = db.profile?.investGoal ?? 0, rawLeft = expIn - expOut
line("V5c1", a.map { $0.ledger.isShort == (rawLeft < max(0, goal)) } ?? false, "pilot today: left \(f(rawLeft)), goal \(f(goal)), alert \(a?.ledger.isShort == true ? "on" : "off") (expect \(rawLeft < max(0, goal) ? "on" : "off"))")
let big = try edited(db, { $0 + [["id": "v5big", "date": "2026-12-10", "amount": rawLeft + 50, "merchant": "Oracle Big Spend", "category": "shopping", "source": "manual"]] })
let d = OverviewModel(db: big, today: today)
line("V5c2", d?.ledger.isShort == true && (d.map { abs($0.ledger.leftOver - (-50)) < 0.005 } ?? false), "spend €\(f(rawLeft + 50)) more: left \(d.map { f($0.ledger.leftOver) } ?? "nil") (expect -50.00), alert \(d?.ledger.isShort == true ? "on" : "off") (expect on)")
let unpaid = try edited(big, { $0 }, incomes: { $0.filter { !(($0["date"] as? String ?? "") >= cycleStart) } })
let e = OverviewModel(db: unpaid, today: today)
line("V5c3", e?.ledger.inIsExpected == true && e?.ledger.isShort == false, "same, salary not in yet: pay expected \(e?.ledger.inIsExpected == true ? "yes" : "no"), alert \(e?.ledger.isShort == true ? "ON" : "off") (expect quiet)")
// V5d Recap is the month statement: last cycle's money in − money out equals the raw file's sum of every non-moved row
if let m = OverviewModel(db: db, today: today) {
    let rule = Payday.rule(profile: db.profile!, incomes: db.incomes)
    let last = CycleBounds.offset(1, rule: rule, today: today)
    let rawNet = raw.filter { $0.date >= last.start.iso && $0.date <= last.end.iso && !moved($0) }.reduce(0) { $0 + $1.amount }
    if let r = Recap.close(last, transactions: db.transactions, income: db.incomes, budget: Budget(profile: db.profile!), categoryKeys: db.categoryKeys, now: Date(), groups: groups) {
        let net = (r.moneyIn ?? .nan) - r.actual
        line("V5d", abs(net - rawNet) < 0.005 && r.isUnder == (rawNet >= 0) && abs((r.bills ?? .nan) + (r.everyday ?? .nan) - r.actual) < 0.005,
             "\(last.start.iso)..\(last.end.iso): in \(f(r.moneyIn ?? .nan)) − out \(f(r.actual)) = \(f(net)); raw file \(f(rawNet)); verdict \(r.verdict) (expect \(rawNet >= 0 ? "under" : "over")); bills+everyday = out")
    } else { line("V5d", false, "Recap.close returned nil") }
    _ = m
} else { line("V5", false, "OverviewModel did not build") }
