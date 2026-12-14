import Foundation
@testable import JadeCore
// Launch-readiness logic probes (D-founder-21). usage: logic <pilot-statement.csv>
// Each probe prints PASS / FAIL / INFO with the numbers. Only the app's own JadeCore functions are called.
let csv = URL(fileURLWithPath: CommandLine.arguments[1])
let today = CalendarDay(year: 2026, month: 12, day: 13)
func r2(_ x: Double) -> Double { (x * 100).rounded() / 100 }
func f(_ x: Double) -> String { String(format: "%.2f", x) }
func onboard() throws -> JadeDB {
    var d = Onboarding.Draft()
    d.name = "Lena Huber"; d.country = "AT"; d.income = 3180; d.cycleDay = 28; d.stability = "steady"; d.goals = ["saving"]
    d.fixed = [FixedExpense(label: "Miete", amount: 890), FixedExpense(label: "Handy (A1)", amount: 25.90), FixedExpense(label: "Monatskarte", amount: 51)]
    return try Onboarding.finish(d, into: JadeDB.empty(), today: CalendarDay(year: 2026, month: 8, day: 28))
}
func preview(_ text: String, _ db: JadeDB) -> StatementImport.Preview {
    let rows = StatementImport.csv(text); return StatementImport.preview(rows, columns: StatementImport.detect(rows), existing: db)
}
func importText(_ text: String, into db: JadeDB) throws -> JadeDB { try StatementImport.commit(preview(text, db), into: db).db }
let text = StatementImport.decode(try Data(contentsOf: csv))!
let db = try importText(text, into: try onboard())
func line(_ id: String, _ ok: Bool?, _ msg: String) { print("\(id) \(ok == nil ? "INFO" : ok! ? "PASS" : "FAIL")  \(msg)") }

// L1 re-import doubles nothing (J1)
let again = preview(text, db)
let doubled = again.rows.filter { !$0.duplicate }
line("L1", doubled.isEmpty, "re-import of the same file: \(doubled.count) of \(again.rows.count) rows would import again; names over 80 chars: \(again.rows.filter { $0.merchant.count > 80 }.count)")
let db2 = try StatementImport.commit(again, into: db).db
line("L1b", nil, "after a careless second import: transactions \(db.transactions.count) -> \(db2.transactions.count), incomes \(db.incomes.count) -> \(db2.incomes.count)")

// L2 stored state of the special rows (J2)
func tx(_ s: String) -> [Transaction] { db.transactions.filter { $0.merchant.localizedCaseInsensitiveContains(s) } }
func inc(_ s: String) -> [IncomeEntry] { db.incomes.filter { ($0.label ?? "").localizedCaseInsensitiveContains(s) } }
let card = tx("Kreditkartenabrechnung")
line("L2a", card.allSatisfy { $0.excluded == true }, "card bill rows excluded after import: \(card.filter { $0.excluded == true }.count)/\(card.count)")
let sav = tx("Umbuchung auf Sparkonto")
line("L2b", sav.allSatisfy { $0.excluded == true }, "transfer OUT to own savings excluded: \(sav.filter { $0.excluded == true }.count)/\(sav.count), category \(Set(sav.map(\.category)))")
let back = inc("Umbuchung von Sparkonto")
line("L2c", back.allSatisfy { $0.excluded == true }, "transfer IN from own savings excluded: \(back.filter { $0.excluded == true }.count)/\(back.count) kind \(back.map { $0.kind ?? "-" })")
let sal = inc("Gehalt")
line("L2d", sal.allSatisfy { $0.excluded != true && $0.kind == "income" }, "salary rows counted as decided income: \(sal.filter { $0.excluded != true && $0.kind == "income" }.count)/\(sal.count)")
let ref = db.transactions.filter { $0.amount < 0 }
for r in ref { line("L2e", nil, "money back row: \(f(r.amount)) kind=\(r.kind ?? "-") category=\(r.category) \(r.merchant.prefix(50))") }
let friend = inc("Jakob Steiner")
line("L2f", nil, "friend's share: in incomes=\(friend.count) kind=\(friend.map { $0.kind ?? "undecided" }) counted as income=\(friend.filter { $0.excluded != true }.count)")

// L3 per-cycle totals: parts add to the whole, every counted row lands in a category (J9, J2)
for off in [3, 2, 1, 0] {
    let b = CycleBounds.offset(off, rule: db.cycleRule, today: today)
    let budget = Budget(profile: db.profile!).sharing(b)
    let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: b, budget: budget, categoryKeys: db.categoryKeys)
    let rows = db.transactions.filter { $0.excluded != true && b.contains(iso: $0.date) }
    let raw = r2(rows.reduce(0) { $0 + $1.amount })
    let parts = r2(t.byCategory.values.reduce(0, +))
    let lost = rows.filter { !db.categoryKeys.contains($0.category) }
    let savOut = r2(rows.filter { $0.merchant.contains("Umbuchung auf Sparkonto") }.reduce(0) { $0 + $1.amount })
    line("L3[\(off)]", parts == t.spent && raw == t.spent && lost.isEmpty,
         "\(b.start.iso)..\(b.end.iso) share \(f(b.share)): spent \(f(t.spent)) parts \(f(parts)) rows \(f(raw)) uncategorised-dropped \(lost.count) | income \(f(t.income)) | of which savings transfer counted as spend \(f(savOut)) | budget \(f(budget.viewBudget))")
}

// L4 cycle maths (J8, J10)
let cur = CycleBounds.offset(0, rule: db.cycleRule, today: today)
line("L4a", cur.start.iso == "2026-11-27", "current cycle \(cur.start.iso)..\(cur.end.iso) (salary landed Fri 27.11, nominal day 28)")
let prev = CycleBounds.offset(1, rule: db.cycleRule, today: today)
line("L4b", prev.end.serial + 1 == cur.start.serial, "previous cycle \(prev.start.iso)..\(prev.end.iso) meets the current one with no gap or overlap")
if let ov = OverviewModel(db: db, today: today) {
    line("L4c", nil, "Overview budget \(f(ov.budget.viewBudget)) spent \(f(ov.totals.spent)) income this cycle \(f(ov.totals.income)) (profile income 3180; November paid 5630)")
}

// L5 a category fix sticks for future imports (J4)
let billaKey = Corrections.key("BILLA DANKT 6113 WIEN 1100 K1 18:02")
line("L5a", Corrections.key("BILLA DANKT 6113 WIEN 1100 K3 09:47") == billaKey, "two Billa till texts group as one merchant: '\(billaKey)'")
line("L5b", nil, "Billa vs Billa Plus keys: '\(Corrections.key("BILLA PLUS DANKT 7740 WIEN 1060"))' — separate merchants in Sorting")
let ppKey = Corrections.key(db.transactions.first { $0.merchant.hasPrefix("PayPal") && $0.amount > 0 }!.merchant)
var fixed = try db.settingMerchantCategory(key: ppKey, to: "clothing")
let nextMonth = "Buchungsdatum;Empfänger/Auftraggeber;Betrag\r\n05.01.2027;\"PayPal Europe S.a.r.l. et Cie S.C.A 1040098345223/PP.8213.PP/. ZALANDO SE, Ihr Einkauf bei ZALANDO SE\";-19,95\r\n06.01.2027;\"BILLA DANKT 6113 WIEN 1100 K2 12:10\";-12,30\r\n"
let pp2 = preview(nextMonth, fixed).rows
line("L5c", pp2.first?.category == "clothing", "PayPal/Zalando re-filed as clothing by the user; next month's identical text lands in '\(pp2.first?.category ?? "-")' (rule key from a name cut at 80 chars: '\(ppKey)')")
fixed = try db.settingMerchantCategory(key: billaKey, to: "eating_out")
line("L5d", preview(nextMonth, fixed).rows.last?.category == "eating_out", "Billa moved to eating_out (test); a new till text 'K2 12:10' lands in '\(preview(nextMonth, fixed).rows.last?.category ?? "-")'")

// L6 a credit decision sticks (J4)
let fid = Set(friend.map(\.id))
let decided = try db.settingCreditKind(ids: fid, .repaid, remember: true)
let fr = decided.transactions.filter { $0.merchant.contains("Jakob Steiner") }
line("L6a", fr.allSatisfy { $0.category == "eating_out" }, "friend paid back their share of Pizzeria Riva (68.40 on 11.09); marked Paid back it nets: \(fr.map { f($0.amount) + " " + $0.category })")
let nextFriend = "Buchungsdatum;Empfänger/Auftraggeber;Betrag\r\n09.01.2027;\"HOFER DANKT 0423 WIEN 1100\";-20,00\r\n10.01.2027;\"Jakob Steiner Kino Anteil\";12,00\r\n10.01.2027;\"Jakob Steiner Pizza Freitag Anteil\";24,00\r\n"
let nf = preview(nextFriend, decided).rows.filter { $0.credit != nil }
line("L6b", nf.allSatisfy { $0.credit == .repaid }, "next payments from the same friend: \(nf.map { "'\($0.merchant)' -> \($0.credit?.rawValue ?? "-")\($0.creditSure ? "" : "?")" })")

// L7 deleting a category loses nothing (J5)
let c = try db.addingCategory(CustomCategories.Draft(label: "Kleidung", emoji: "👗", color: "#7a5", keywords: "")!)
let ck = c.key; var cdb = c.db
let zIds = Set(cdb.transactions.filter { $0.merchant.hasPrefix("PayPal") && $0.amount > 0 }.map(\.id))
cdb = try cdb.settingCategory(rows: zIds, to: ck)
func spentAll(_ d: JadeDB) -> Double { [3, 2, 1, 0].reduce(0) { s, o in let b = CycleBounds.offset(o, rule: d.cycleRule, today: today); return s + Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: b, budget: Budget(profile: d.profile!).sharing(b), categoryKeys: d.categoryKeys).spent } }
let before = r2(spentAll(cdb)); let gone = try cdb.deletingCategory(key: ck); let after = r2(spentAll(gone))
line("L7", before == after && gone.transactions.count == cdb.transactions.count, "custom category with \(zIds.count) rows deleted: spend over 4 cycles \(f(before)) -> \(f(after)); rows \(cdb.transactions.count) -> \(gone.transactions.count); they now sit in '\(Set(gone.transactions.filter { zIds.contains($0.id) }.map { $0.category }))'")

// L8 exclude / delete move totals as expected (J7)
let b0 = CycleBounds.offset(0, rule: db.cycleRule, today: today)
func spent0(_ d: JadeDB) -> Double { Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: b0, budget: Budget(profile: d.profile!).sharing(b0), categoryKeys: d.categoryKeys).spent }
let pizza = db.transactions.first { $0.merchant.hasPrefix("Pizzeria") && b0.contains(iso: $0.date) }!
let ex = try db.settingExcluded(rows: [pizza.id], true).db
line("L8a", r2(spent0(db) - spent0(ex)) == pizza.amount, "excluding a \(f(pizza.amount)) pizza lowers this cycle by \(f(r2(spent0(db) - spent0(ex))))")
let rules = ex.excludedMerchants
line("L8b", rules.isEmpty, "excluding ONE Pizzeria row wrote a merchant-wide 'never count' rule: \(rules)")

// L9 backup round trip keeps everything (J12)
let sealed = try Backup.portable(db, passphrase: "jade-pilot-2026")
let reopened = try DeviceStore.decode(portableFile: sealed, passphrase: "jade-pilot-2026").db
line("L9", reopened.plaintext == db.plaintext, "portable backup reopens byte-identical (\(reopened.transactions.count) tx, \(reopened.incomes.count) incomes)")
let review = Backup.reviewCSV(db)
let rp = preview(review, try onboard())
line("L9b", nil, "the 'spreadsheet' export read back by the importer: \(rp.rows.count) rows, \(rp.rows.filter { $0.credit != nil }.count) read as money IN (export writes expenses as positive numbers)")

// L10 fixed costs counted twice (J8): the budget already takes fixed costs out; does the same payment, imported, count again?
if let ov = OverviewModel(db: db, today: today) {
    let fixed = Budget(profile: db.profile!).fixedExpenses
    let rows = db.transactions.filter { $0.excluded != true && ov.days.start.iso <= $0.date && $0.date <= today.iso && $0.amount > 0 }
    let twice = rows.filter { t in fixed.contains { Plan.keyMatch(Corrections.key($0.label), Corrections.key(t.merchant)) } }
    let byHand = rows.filter { $0.merchant.contains("Miete") || $0.merchant.contains("A1 Telekom") || $0.merchant.contains("Monatskarte") }
    let dbl = r2(byHand.reduce(0) { $0 + $1.amount })
    line("L10", byHand.isEmpty, "fixed costs \(fixed.map { "\($0.label) \(f($0.amount))" }) are taken out of the budget AND their imported payments count as spending: \(f(dbl)) this cycle (\(byHand.map { $0.merchant.prefix(24) })). Keys the app could match by name: \(twice.count)/\(byHand.count)")
    line("L10b", nil, "Overview today: left \(f(ov.remaining)), per day \(f(ov.perDay)) for \(ov.days.left) days. Without the double count: left \(f(ov.remaining + dbl)), per day \(f((ov.remaining + dbl) / Double(max(ov.days.left, 1))))")
}
