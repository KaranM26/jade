import Testing
import Foundation
@testable import JadeCore

// The real Swift importer on adversarial files, for the Kotlin port to match. scratchpad/verify_android_classifier.sh; skipped otherwise.
struct AndroidImportFixtureTests {
    @Test("dump the importer's answers", .enabled(if: ProcessInfo.processInfo.environment["JADE_IMPORT_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let i = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_IMPORT_IN"]!))) as! [String: Any]
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: i["store"]!))
        var o: [String: Any] = [:]
        o["dates"] = (i["dates"] as! [String]).map { StatementImport.date($0) ?? "-" }
        o["amounts"] = (i["amounts"] as! [String]).map { StatementImport.amount($0).map { JSNumber.toFixed($0, 6) } ?? "-" }
        o["redact"] = (i["redact"] as! [[String: String]]).map { r -> [String: Any] in
            let x = StatementImport.redact(r["t"]!, holder: r["h"]!); return ["text": x.text, "counts": x.counts]
        }
        func columns(_ c: StatementImport.Columns) -> [String] {
            [c.date, c.merchant, c.amount ?? -1, c.moneyOut ?? -1, c.moneyIn ?? -1, c.sign ?? -1, c.category ?? -1, c.currency ?? -1, c.state ?? -1, c.header].map(String.init) + [c.detected ? "1" : "0", c.amountCurrency ?? "-"]
        }
        o["csv"] = (i["csv"] as! [String]).map { t -> [String: Any] in
            let rows = StatementImport.csv(t), c = StatementImport.detect(rows)
            if rows.isEmpty { return ["rows": rows, "cols": [String]()] }
            let p = StatementImport.preview(rows, columns: c, existing: db)
            let committed = try! StatementImport.commit(p, into: db)
            return ["rows": rows, "cols": columns(c), "bad": p.unreadable, "skipped": p.skipped, "count": committed.count,
                    "preview": p.rows.map { [$0.date, $0.merchant, JSNumber.toFixed($0.amount, 6), $0.category, $0.duplicate ? "1" : "0", $0.credit?.rawValue ?? "-", $0.creditSure ? "1" : "0", $0.included ? "1" : "0", $0.currency ?? "-", $0.repeatInFile ? "1" : "0"] },
                    "tx": committed.db.transactions.map { [$0.date, $0.merchant, JSNumber.toFixed($0.amount, 6), $0.category, $0.kind ?? "-", $0.excluded == true ? "1" : "0", $0.source ?? "-", $0.currency ?? "-"] },
                    "inc": committed.db.incomes.map { [$0.date, $0.label ?? "", JSNumber.toFixed($0.amount, 6), $0.kind ?? "-", $0.excluded == true ? "1" : "0"] }]
        }
        o["xlsx"] = try XLSX.rows(Data(contentsOf: Bundle.module.url(forResource: "sample", withExtension: "xlsx")!))
        var d = Onboarding.Draft(); d.name = " Max "; d.country = "CH"; d.goals = ["investing", "budgeting"]; d.income = 3333; d.cycleDay = 28; d.stability = "irregular"
        d.fixed = [FixedExpense(label: "Rent", amount: 900), FixedExpense(label: "  ", amount: 5)]; d.gap = "no"
        let done = try Onboarding.finish(d, into: .empty(), today: CalendarDay(iso: "2026-10-16")!)
        var p2 = d; p2.gap = "family"; var p3 = d; p3.goals = ["saving"]; p3.stability = "steady"
        o["onboarding"] = ["modules": Onboarding.writtenModules(d), "invest": JSNumber.toFixed(d.preset.invest, 2), "perDay": JSNumber.toFixed(Onboarding.perDay(d) ?? -1, 6),
                           "gapMods": p2.preset.mods, "gapInvest": JSNumber.toFixed(p2.preset.invest, 2), "saveInvest": JSNumber.toFixed(p3.preset.invest, 2),
                           "store": try JSONSerialization.jsonObject(with: done.plaintext)]
        try JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]).write(to: URL(fileURLWithPath: env["JADE_IMPORT_OUT"]!))
    }
}
