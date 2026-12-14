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
let again = preview(text, db)
line("V1", again.newCount == 0, "re-import of the same file adds \(again.newCount) rows (expect 0)")

// V2 (B14) identical rows inside one file are real payments; stored ones are matched one for one
let twin = "Buchungsdatum;Empfänger/Auftraggeber;Betrag\r\n02.12.2026;\"WIENER LINIEN TICKET AUTOMAT\";-2,40\r\n02.12.2026;\"WIENER LINIEN TICKET AUTOMAT\";-2,40\r\n03.12.2026;\"Lohn/Gehalt Test\";1,00\r\n"
let two = preview(twin, db)
let afterTwo = try StatementImport.commit(two, into: db).db
let tickets = { (d: JadeDB) in d.transactions.filter { $0.merchant == "WIENER LINIEN TICKET AUTOMAT" }.count }
line("V2a", tickets(afterTwo) == 2, "a file with two identical €2.40 tickets imports \(tickets(afterTwo)) (expect 2)")
line("V2b", preview(twin, afterTwo).rows.filter { !$0.duplicate && $0.merchant.contains("TICKET") }.count == 0, "re-importing that file adds \(preview(twin, afterTwo).rows.filter { !$0.duplicate && $0.merchant.contains("TICKET") }.count) tickets (expect 0)")
let one = "Buchungsdatum;Empfänger/Auftraggeber;Betrag\r\n02.12.2026;\"WIENER LINIEN TICKET AUTOMAT\";-2,40\r\n03.12.2026;\"Lohn/Gehalt Test\";1,00\r\n"
let afterOne = try StatementImport.commit(preview(one, db), into: db).db
let add = preview(twin, afterOne).rows.filter { !$0.duplicate && $0.merchant.contains("TICKET") }.count
line("V2c", tickets(afterOne) == 1 && add == 1, "store holds \(tickets(afterOne)) ticket, the two-ticket file adds \(add) (expect 1 and 1)")

// V3 (L2b) money to and from own savings is moved: counted nowhere
let sav = db.transactions.filter { $0.merchant.hasPrefix("Umbuchung") }
let savIn = db.incomes.filter { ($0.label ?? "").hasPrefix("Umbuchung") }
line("V3", sav.count == 4 && sav.allSatisfy { $0.excluded == true } && savIn.allSatisfy { $0.excluded == true },
     "own-savings debits excluded \(sav.filter { $0.excluded == true }.count)/\(sav.count), credits \(savIn.filter { $0.excluded == true }.count)/\(savIn.count) (expect 4/4, 1/1)")

// V4 (L10) left over = money in this cycle − all counted money out; no fixed-cost subtraction
if let ov = OverviewModel(db: db, today: today) {
    let left = ((expIn - expOut) * 100).rounded() / 100
    line("V4a", abs(ov.remaining - left) < 0.005, "left over on \(today.iso): app \(f(ov.remaining)), ledger \(f(expIn)) in − \(f(expOut)) out = \(f(left)) (card bill \(f(card)) counted, savings moved)")
    line("V4b", abs(ov.totals.spent - expOut) < 0.005, "this cycle's out: app \(f(ov.totals.spent)), ledger \(f(expOut))")
    line("V4c", abs(ov.totals.income - expIn) < 0.005, "this cycle's in: app \(f(ov.totals.income)), ledger \(f(expIn))")
    let synth = ov.totals.byCategory.keys.filter { $0.lowercased().contains("fixed") }
    line("V4d", synth.isEmpty, "no synthetic fixed-cost category in the totals: \(synth) (expect [])")
    let parts = (ov.totals.byCategory.values.reduce(0, +) * 100).rounded() / 100
    line("V4e", abs(parts - ov.totals.spent) < 0.005, "categories add up to the out total: \(f(parts)) vs \(f(ov.totals.spent))")
} else { line("V4", false, "OverviewModel did not build") }
print("cycle \(cycleStart)..\(cycleEnd), today \(today.iso)")
