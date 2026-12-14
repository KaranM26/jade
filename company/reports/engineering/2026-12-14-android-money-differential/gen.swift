import Foundation
@testable import JadeCore
// Swift side of the money-model differential (D-founder-24 Android port). Seeded adversarial stores go through the REAL
// JadeCore; Kotlin's MoneyDifferentialTest must answer the same. usage: gen <out-dir> [cases]
let outDir = CommandLine.arguments[1], N = Int(CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "400")!
nonisolated(unsafe) var seed: UInt64 = 0x5eed_2026_1214
func rnd(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
func pick<T>(_ a: [T]) -> T { a[rnd(a.count)] }
func f(_ x: Double) -> String { JSNumber.toFixed(x, 6) }
let names = ["Billa", "SPAR Wien", "Kreditkartenabrechnung 11/2026", "VISA Abrechnung", "Umbuchung Sparkonto", "Übertrag eigenes Konto",
             "Aufladung Handy", "Miete Dezember", "Wiener Wohnen", "A1 Telekom Austria", "Magenta Rechnung", "Wien Energie", "UNIQA Versicherung",
             "Netflix", "McFit", "Zalando Retoure", "Amazon", "Hofer", "Kino Anteil Jakob", "Savings pocket", "Revolut vault",
             "Kontoübertrag", "GIS Gebühr", "Kreditrate Bawag", "Bargeld Bankomat", "Lieferando", "  billa  ", "BILLA", "Generali", "ergo Leben",
             String(repeating: "PayPal Europe S.a.r.l. et Cie S.C.A ", count: 3)]
let cats = Categories.counted + ["fixed_costs", "", "bills", "other", "pets"]
let days = (0..<75).map { CalendarDay(serial: CalendarDay(year: 2026, month: 9, day: 20).serial + $0).iso }
func store() -> [String: Any] {
    var tx: [[String: Any]] = [], inc: [[String: Any]] = []
    let batches = ["2026-12-01T10:00:00Z", "2026-12-02T10:00:00Z", "2026-11-05T09:00:00Z"]
    for i in 0..<(5 + rnd(30)) {
        var r: [String: Any] = ["id": "t\(i)", "date": pick(days), "merchant": pick(names), "category": pick(cats),
                                "amount": Double(rnd(2) == 0 ? rnd(400) + 1 : rnd(60000)) / 100 * (rnd(9) == 0 ? -1 : 1)]
        if rnd(3) == 0 { r["amount"] = pick([412.30, 287.65, 100.0, 50.0, 25.5]) }
        r["source"] = pick(["bank", "import", "manual", "receipt"])
        if rnd(6) == 0 { r["excluded"] = rnd(2) == 0 }
        if rnd(10) == 0 { r["kind"] = pick(["refund", "paid_back", "income"]) }
        if rnd(3) != 0 { r["created_at"] = pick(batches) }
        if rnd(15) == 0 { r["debt_linked"] = "d1" }
        if rnd(20) == 0 { r["receipt_id"] = "r1" }
        if rnd(12) == 0 { r["settled_by"] = "r9" }   // D-founder-26: a receipt's twin is in neither moved total
        tx.append(r)
    }
    for i in 0..<rnd(4) {
        var r: [String: Any] = ["id": "i\(i)", "date": pick(days), "amount": pick([3180.0, 5630.0, 200.0, 24.0]), "label": pick(["Gehalt", "Umbuchung Sparkonto", "Jakob"])]
        if rnd(2) == 0 { r["created_at"] = pick(batches) }   // a batch with money in is a bank statement: never matched (V4a, 09:10)
        if rnd(4) == 0 { r["kind"] = pick(["debt", "transfer", "income"]) }   // D-founder-26: a loan is money in, only a transfer is moved
        if rnd(4) == 0 { r["excluded"] = true }
        inc.append(r)
    }
    var p: [String: Any] = ["id": "p", "income": pick([0.0, 2600.0, 3180.0]), "invest_goal": pick([0.0, 300.0]), "cycle_day": pick([1, 15, 28]), "currency": "EUR",
                            "fixed_expenses": rnd(2) == 0 ? [] : [["label": "Miete", "amount": 890.0]]]
    if rnd(2) == 0 { p["category_groups"] = Dictionary((0..<(1 + rnd(3))).map { _ in (pick(Categories.counted + ["pets"]), pick(["bills", "everyday", "nonsense"])) }, uniquingKeysWith: { a, _ in a }) }
    if rnd(3) == 0 { p["first_cycle_from"] = pick(days) }
    // D-founder-26: linked people, so repayments and loans run through the debt links (never hidden now)
    var debts: [[String: Any]] = []
    if rnd(2) == 0 {
        debts.append(["id": "d1", "label": "Bawag Kredit", "principal": 5000.0, "balance": 3000.0, "direction": "owe",
                      "linked_keys": [Corrections.key("Kreditrate Bawag")], "link_repay": rnd(3) != 0])
        debts.append(["id": "d2", "label": "Jakob", "principal": 100.0, "balance": 60.0, "direction": pick(["owe", "owed"]),
                      "linked_keys": [Corrections.key("Jakob"), Corrections.key("Kino Anteil Jakob")]])
    }
    if rnd(3) == 0 { p["fixed_expenses"] = [["label": "Kreditrate", "amount": 250.0], ["label": "Jakob", "amount": 50.0]] }   // the removed "budgeted" rule's trigger
    return ["profiles": [p], "transactions": tx, "incomes": inc, "debts": debts]
}
func js(_ d: JadeDB) -> Any { (try? JSONSerialization.jsonObject(with: d.plaintext)) ?? "BAD" }
func op(_ f: () throws -> JadeDB) -> Any { (try? f()).map(js) ?? "THROW" }
func ledger(_ l: Ledger) -> [String] { [f(l.movedOut), f(l.movedIn), f(l.moneyIn), l.inIsExpected ? "1" : "0", f(l.bills), f(l.everyday), f(l.out), f(l.leftOver), l.freeToSpend.map(f) ?? "-"] + l.stillToCome.map { "\($0.name)=\(f($0.amount))" } }

var inputs: [[String: Any]] = [], outs: [[String: Any]] = []
for _ in 0..<N {
    let s = store(), today = pick(days)
    let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: s)), day = CalendarDay(iso: today)!
    let key = pick(Categories.counted + ["pets"]), grp = pick([Categories.Group.bills, .everyday])
    inputs.append(["store": s, "today": today, "key": key, "group": grp.rawValue])
    var r: [String: Any] = [:]
    r["moved"] = op { try db.applyingMoved() }; r["cards"] = op { try db.applyingCardBills() }; r["after"] = op { try db.afterInsert(today: day) }
    r["setGroup"] = op { try db.settingCategoryGroup(key, to: grp) }
    r["unhide"] = op { try db.unhidingLoansAndRepayments() }; r["links"] = op { try db.applyingDebtLinks() }
    r["excludedKinds"] = CreditKind.allCases.map { "\($0.rawValue)=\($0.isExcluded ? 1 : 0)" }
    r["keys"] = db.categoryKeys; r["picker"] = db.pickerKeys
    if let p = db.profile {
        r["groups"] = (Categories.counted + ["pets"]).map { "\($0)=\(Categories.group($0, overrides: p.categoryGroups).rawValue)" }
        let rule = db.cycleRule, a = try db.afterInsert(today: day)
        for o in 0...2 {
            let b = CycleBounds.offset(o, rule: rule, today: day), prev = CycleBounds.offset(o + 1, rule: rule, today: day)
            r["ledger\(o)"] = ledger(Ledger.of(profile: p, transactions: a.transactions, income: a.incomes, bounds: b, previous: prev, categoryKeys: a.categoryKeys, share: b.share))
            let t = Cycle.totals(transactions: a.transactions, income: a.incomes, bounds: b, budget: Budget(profile: p), categoryKeys: a.categoryKeys)
            r["totals\(o)"] = [f(t.spent), f(t.income)] + t.byCategory.keys.sorted().map { "\($0)=\(f(t.byCategory[$0]!))" }
        }
        if let m = OverviewModel(db: a, today: day, now: Date(timeIntervalSince1970: 1_792_152_000)) { r["overview"] = [f(m.remaining), f(m.perDay), m.mood.rawValue] + ledger(m.ledger) }
    }
    outs.append(r)
}
// lines: classify + bills split + own-transfer, on the names plus every refineBills word in context
let corpus = names + ["Miete Hausverwaltung GmbH", "Betriebskosten Q4", "Wiener Städtische", "Techniker Krankenkasse", "ergo ", "o2 Rechnung", "1&1 Internet",
                      "EVN Strom", "Fernwärme Wien", "Kanal Gebühr", "ORF-Beitrag", "Beitragsservice", "Stadtwerke", "drei.at", "spusu", "Gemeinde Kommunalsteuer",
                      "Strom & Gas", "Eigenübertrag", "savings", "Own account transfer", "Kontouebertrag", "Pocket top-up", "Wasserwerk", "Telefónica", "Rechnung"]
let c = Classifier()
let lines = corpus.map { m in [m, c.classify(m), Categories.refineBills(m), Categories.refined("bills", merchant: m), Categories.refined("groceries", merchant: m), JadeDB.isOwnTransfer(m) ? "1" : "0"] }
// RepeatMatcher: random key streams across batches
var rep: [[String: Any]] = []
for _ in 0..<200 {
    let store = (0..<rnd(5)).map { _ in "k\(rnd(3))" }
    let files = (0..<(1 + rnd(3))).map { _ in (0..<rnd(6)).map { _ in "k\(rnd(3))" } }
    var m = RepeatMatcher(store), e = RepeatMatcher([]), ans: [String] = [], acc: [String] = []
    for (n, file) in files.enumerated() {
        if n > 0 { e.nextBatch(adding: acc); acc = [] }
        for k in file { let inS = m.known(k); let rp = !inS && e.known(k); if !inS && !rp { acc.append(k) }; ans.append("\(k):\(inS ? 1 : 0)\(rp ? 1 : 0)") }
    }
    rep.append(["store": store, "files": files, "ans": ans])
}
// import: 1–3 CSV files with repeats, against a store holding some of them
var imp: [[String: Any]] = []
for _ in 0..<120 {
    let pool = (0..<4).map { _ in (pick(Array(days.prefix(20))), pick(names), Double(rnd(5000) + 1) / 100 * (rnd(5) == 0 ? -1 : 1)) }
    func csvLine() -> String {
        let (d, n, a) = pick(pool); let p = d.split(separator: "-")
        let amt: String = String(format: "%.2f", -a).replacingOccurrences(of: ".", with: ",")
        return "\(p[2]).\(p[1]).\(p[0]);\(n);\(amt)"
    }
    var files: [String] = []
    for _ in 0..<(1 + rnd(3)) { var ls: [String] = []; for _ in 0..<(1 + rnd(6)) { ls.append(csvLine()) }; files.append("Datum;Empfänger;Betrag\n" + ls.joined(separator: "\n")) }
    var tx: [[String: Any]] = []
    for (i, (d, n, a)) in pool.enumerated() where rnd(2) == 0 { tx.append(["id": "s\(i)", "date": d, "merchant": String(n.prefix(80)), "amount": a, "category": "other", "source": "import"]) }
    let s: [String: Any] = ["profiles": [["id": "p", "income": 2600.0, "invest_goal": 0.0, "cycle_day": 1, "currency": "EUR"]], "transactions": tx, "incomes": [Any]()]
    let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: s))
    let srcs = files.map { t -> StatementImport.Source in let rows = StatementImport.csv(t); return StatementImport.Source(rows: rows, columns: StatementImport.detect(rows)) }
    let p = StatementImport.preview(srcs, existing: db)
    imp.append(["store": s, "files": files, "rows": p.rows.map { [$0.date, $0.merchant, f($0.amount), $0.duplicate ? "1" : "0", $0.repeatInFile ? "1" : "0", $0.included ? "1" : "0"] }])
}
// ties in "still to come": equal amounts, names that sort differently by UTF-16 unit, unicode scalar or canonical form
// (Founder 2026-12-14: Swift String < vs Kotlin compareTo)
let tieNames = ["Österreichische Post", "Oebb", "Zalando", "Ärztekammer", "Apotheke", "O\u{308}AMTC", "Äpfel Hof", "äpfel klein", "Zürich Versicherung",
                "\u{1F600} Club", "\u{FB01}tness", "\u{1D538} Bank", "Ébène", "E\u{301}cole", "zebra", "Ångström"]
var ties: [[String: Any]] = []
for i in 0..<80 {
    var ns: [String] = []; while ns.count < 2 + rnd(5) { let n = pick(tieNames); if !ns.contains(n) { ns.append(n) } }
    let tx: [[String: Any]] = ns.enumerated().map { ["id": "b\($0.offset)", "date": "2026-11-0\(1 + $0.offset % 9)", "amount": 50.0, "merchant": $0.element, "category": "housing", "source": "bank"] }
    let s: [String: Any] = ["profiles": [["id": "p", "income": 2600.0, "invest_goal": 0.0, "cycle_day": 1, "currency": "EUR"]], "transactions": tx, "incomes": [Any]()]
    let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: s)), day = CalendarDay(year: 2026, month: 12, day: 14)
    let b = CycleBounds.offset(0, rule: db.cycleRule, today: day), prev = CycleBounds.offset(1, rule: db.cycleRule, today: day)
    let l = Ledger.of(profile: db.profile!, transactions: db.transactions, income: db.incomes, bounds: b, previous: prev, categoryKeys: db.categoryKeys)
    ties.append(["store": s, "dues": l.stillToCome.map { "\($0.name)=\(f($0.amount))" }, "n": i])
}
let file: [String: Any] = ["ties": ties, "inputs": inputs, "swift": outs, "lines": lines, "repeat": rep, "import": imp]
try JSONSerialization.data(withJSONObject: file, options: [.sortedKeys]).write(to: URL(fileURLWithPath: outDir + "/money_swift.json"))
print("wrote \(N) stores, \(lines.count) lines, \(rep.count) repeat streams, \(imp.count) imports")
