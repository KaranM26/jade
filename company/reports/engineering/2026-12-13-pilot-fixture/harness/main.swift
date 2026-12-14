import Foundation
@testable import JadeCore
// usage: fixture <statement.csv> <out.finlybackup> <passphrase>
let a = CommandLine.arguments
let csvURL = URL(fileURLWithPath: a[1]), outURL = URL(fileURLWithPath: a[2]), pass = a[3]
let start = CalendarDay(year: 2026, month: 8, day: 28)
var d = Onboarding.Draft()
d.name = "Lena Huber"; d.country = "AT"; d.income = 3180; d.cycleDay = 28; d.stability = "steady"
d.goals = ["saving"]
d.fixed = [FixedExpense(label: "Miete", amount: 890), FixedExpense(label: "Handy (A1)", amount: 25.90), FixedExpense(label: "Monatskarte", amount: 51)]
var db = try Onboarding.finish(d, into: JadeDB.empty(), today: start)
func load(_ db: JadeDB) -> StatementImport.Preview {
    let text = StatementImport.decode(try! Data(contentsOf: csvURL))!
    let rows = StatementImport.csv(text)
    let cols = StatementImport.detect(rows)
    return StatementImport.preview(rows, columns: cols, existing: db)
}
let p = load(db)
print("PREVIEW rows=\(p.rows.count) new=\(p.newCount) unreadable=\(p.unreadable) skipped=\(p.skipped)")
for r in p.rows {
    let k = r.credit.map { "\($0.rawValue)\(r.creditSure ? "" : "?")" } ?? "out"
    print(String(format: "  %@ %9.2f %-9@ %-14@ %@%@", r.date, r.amount, k, r.category, r.merchant, r.duplicate ? "  [DUP]" : ""))
}
let (next, n) = try StatementImport.commit(p, into: db); db = next
print("COMMIT imported=\(n) transactions=\(db.transactions.count) incomes=\(db.incomes.count) stored-name-max=\(db.transactions.map{$0.merchant.count}.max() ?? 0)")
let again = load(db)
print("REIMPORT new=\(again.newCount) of \(again.rows.count) (0 = nothing doubled)")
for r in again.rows where !r.duplicate { print("  WOULD DOUBLE: \(r.date) \(r.amount) \(r.merchant)") }
try Backup.portable(db, passphrase: pass).write(to: outURL)
let back = try DeviceStore.decode(portableFile: try Data(contentsOf: outURL), passphrase: pass).db
print("BACKUP \(outURL.lastPathComponent) reopens: transactions=\(back.transactions.count) incomes=\(back.incomes.count) holder=\(back.holderName ?? "-") cycleDay=\(back.profile?.cycleDay ?? 0)")
