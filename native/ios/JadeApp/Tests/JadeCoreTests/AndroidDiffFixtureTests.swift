import Testing
import Foundation
@testable import JadeCore

// Runs the store operations through the REAL Swift on adversarial stores, so the Kotlin port can be compared result for result.
// scratchpad/verify_android_classifier.sh; skipped otherwise.
struct AndroidDiffFixtureTests {
    static func obj(_ d: JadeDB) -> Any { try! JSONSerialization.jsonObject(with: d.plaintext) }
    static func tryOp(_ f: () throws -> JadeDB) -> Any { (try? f()).map(obj) ?? "THROW" }

    @Test("dump every operation's result", .enabled(if: ProcessInfo.processInfo.environment["JADE_DIFF_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_DIFF_IN"]!))) as! [[String: Any]]
        var out: [[String: Any]] = []
        for c in cases {
            let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: c["store"]!))
            let today = CalendarDay(iso: c["today"] as! String)!, key = c["key"] as! String, cat = c["cat"] as! String
            let pick = Set(c["pick"] as! [String]), pickInc = Set(c["pickInc"] as! [String]), on = c["on"] as! Bool
            let kind = CreditKind(rawValue: c["kind"] as! String)!
            var r: [String: Any] = [:]
            r["afterInsert"] = Self.tryOp { try db.afterInsert(today: today) }
            r["sorting"] = Self.tryOp { try db.sortingCredits() }
            r["setCat"] = Self.tryOp { try db.settingMerchantCategory(key: key, to: cat) }
            r["fill"] = Self.tryOp { try db.fillingMerchantCategory(key: key, to: cat) }
            r["toggle"] = Self.tryOp { try db.togglingMerchantExcluded(key) }
            r["rows"] = Self.tryOp { try db.settingCategory(rows: pick, to: cat) }
            r["excl"] = Self.tryOp { try db.settingExcluded(rows: pick.union(pickInc), on).db }
            r["cards"] = Self.tryOp { try db.applyingCardBills() }
            r["links"] = Self.tryOp { try db.applyingDebtLinks() }
            r["kind"] = Self.tryOp { try db.settingCreditKind(ids: pick.union(pickInc), kind, remember: on) }
            r["linkS"] = Self.tryOp { try db.linkingSenders([key], to: "d1").db }
            r["unlink"] = Self.tryOp { try db.unlinking(bankIDs: pick) }
            let matches = db.reconcileMatches(today: today)
            r["matches"] = matches.map { [$0.receiptID, $0.bankID, $0.linked ? "1" : "0", $0.twin ? "1" : "0"] }
            r["proposal"] = db.reconcileProposal(today: today).map { [$0.receipt.id, $0.bank.id, $0.twin ? "1" : "0"] } ?? []
            r["merchants"] = Corrections.merchants(db.transactions).map { [$0.key, $0.label, "\($0.count)", JSNumber.toFixed($0.total, 6), $0.category, $0.excluded ? "1" : "0"] }
            let b = CycleBounds.offset(0, rule: db.cycleRule, today: today)
            let u = Corrections.unplaced(db.transactions, bounds: b, cycleSpend: 500)
            r["unplaced"] = ["\(u.count)", JSNumber.toFixed(u.amount, 6), JSNumber.toFixed(u.share, 6), u.reviewDue ? "1" : "0"] + u.byMerchant.map { $0.key + "=" + JSNumber.toFixed($0.total, 6) }
            r["guess"] = (db.incomes.map { $0.label ?? "" } + ["Storno Zara", "Billa", "Nobody Knows"]).map { n -> [String] in
                let g = Credits.guess(name: n, amount: 12.5, date: "2026-10-10", db: db, holder: db.holderName)
                return [n, g.kind.rawValue, g.category ?? "-", g.sure ? "1" : "0"]
            }
            // Insights.generate traps on Int(NaN) when the grocery and eating-out averages cancel exactly: gShare divides by zero. Kotlin guards it.
            let avg = db.profile.map { Insights.catAverages(db, budget: Budget(profile: $0), today: today) } ?? [:]
            let dflt = FX.threshold(60, currency: db.profile?.currency)
            let g = (avg["groceries"] ?? 0) != 0 ? avg["groceries"]! : dflt, e = (avg["eating_out"] ?? 0) != 0 ? avg["eating_out"]! : dflt
            // g + e == 0 used to trap in Insights (Int(-inf)); fixed 2026-11-24 (package A), so every store is compared now
            _ = (g, e)
            if let m = OverviewModel(db: db, today: today, now: Date(timeIntervalSince1970: 1_792_152_000)) {
                r["overview"] = [JSNumber.toFixed(m.remaining, 2), JSNumber.toFixed(m.perDay, 6), m.mood.rawValue, m.freshness.state.rawValue, "\(m.recent.count)", m.pace?.mood.rawValue ?? "-", m.unplaced.count.description, m.reconcile?.bank.id ?? "-", m.insights.map { $0.title + " :: " + $0.body }.joined(separator: " || "),
                                 m.whereItGoes?.slices.map { "\($0.key ?? "*")=\(JSNumber.toFixed($0.total, 2))" }.joined(separator: ",") ?? "-"]
            }
            out.append(r)
        }
        // the demo, on the web's vector dates, ids from a counter
        var demos: [String: Any] = [:]
        for d in ["2026-10-24", "2026-03-01", "2028-02-29", "2027-01-05"] {
            let day = CalendarDay(iso: d)!
            var n = 0
            var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
            var t = Demo.tables(now: Date(timeIntervalSince1970: Double(day.serial) * 86_400 + 43_200), calendar: cal, uid: { n += 1; return "id\(n)" })
            t["cycle_history"] = [Any]()
            demos[d] = Self.obj(try JadeDB(plaintext: JSONSerialization.data(withJSONObject: t)).afterInsert(today: day))
        }
        let file: [String: Any] = ["cases": out, "demos": demos]
        try JSONSerialization.data(withJSONObject: file, options: [.sortedKeys]).write(to: URL(fileURLWithPath: env["JADE_DIFF_OUT"]!))
    }
}
