import Testing
import Foundation
@testable import JadeCore

// Overview's rail and pace card (D5). The vectors are the real JS (gen_pace_vectors.mjs);
// the tests below them pin where native deliberately differs, and the card editor.

struct PaceTests {
    struct File: Decodable { let scenarios: [Scenario] }
    struct Scenario: Decodable {
        struct Bar: Decodable { let cls: String; let h: Int }
        struct RailOut: Decodable { let bars: [Bar]; let todayLeft: String? }
        struct PaceOut: Decodable { let title, sub, now, usual, projected, act, usualPath: String }
        struct Days: Decodable { let total, passed: Int; let start, end: String }
        struct Expect: Decodable { let days: Days; let daily: [Double]; let typical: [Double]?; let usual: Double?; let rail: RailOut?; let pace: PaceOut? }
        let name, today: String
        let expect: Expect
    }
    static let file: File = {
        let url = Bundle.module.url(forResource: "pace_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    }()
    static func db(_ name: String) throws -> JadeDB {
        let url = Bundle.module.url(forResource: "pace_vectors", withExtension: "json")!
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let s = (raw["scenarios"] as! [[String: Any]]).first { $0["name"] as? String == name }!
        var profile = s["profile"] as! [String: Any]; profile["id"] = "p"; profile["currency"] = "EUR"
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [profile], "transactions": s["tx"]!]))
    }
    /// The web's echoed sentence → English, so the copy is checked too.
    static func english(_ echoed: String) -> String {
        let parts = echoed.split(separator: "|", maxSplits: 1).map(String.init)
        let v = parts.count > 1 ? (try! JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as! [String: Any]) : [:]
        return v.reduce(PaceCopy.templates[parts[0]]!) { $0.replacingOccurrences(of: "{\($1.key)}", with: "\($1.value)") }
    }
    /// The web's SVG path, rebuilt from the native points: checks the top of the chart as well as every value.
    static func path(_ vals: [Double], total: Int, top: Double) -> String {
        let last = total - 1
        return vals.enumerated().map { i, v in
            "\(i == 0 ? "M" : "L")\(JSNumber.toFixed(last > 0 ? Double(i) / Double(last) * 300 : 0, 1)) \(JSNumber.toFixed(80 - v / top * 76, 1))"
        }.joined(separator: " ")
    }

    @Test("every scenario matches the real JS: daily totals, usual curve, rail, pace card", arguments: file.scenarios.map(\.name))
    func vectors(_ name: String) throws {
        let s = Self.file.scenarios.first { $0.name == name }!, e = s.expect
        let db = try Self.db(name)
        let today = CalendarDay(iso: s.today)!
        let m = OverviewModel(profile: db.profile!, transactions: db.transactions, income: [], banks: [], today: today, now: Date())
        #expect(m.days.total == e.days.total); #expect(m.days.passed == e.days.passed)
        #expect(Pace.daily(db.transactions, bounds: CycleBounds(start: m.days.start, end: m.days.end)) == e.daily)
        let cv = Pace.typicalCurve(db.transactions, rule: CycleRule(day: m.budget.cycleDay), today: today)
        #expect(cv?.count == e.typical?.count)
        for (g, x) in zip(cv ?? [], e.typical ?? []) { #expect(abs(g - x) < 1e-9) }
        // D-founder-28: the Overview model feeds Pace everyday rows only (LedgerPaceTests); the engine is checked on every row here
        #expect(Pace.usualByNow(cv, days: m.days).map { JSNumber.toFixed($0, 6) } == e.usual.map { JSNumber.toFixed($0, 6) })

        let rail = Pace.rail(db.transactions, days: m.days, today: today)
        #expect(rail?.bars.map(\.kind.rawValue) == e.rail?.bars.map(\.cls))
        #expect(rail?.bars.map(\.height) == e.rail?.bars.map(\.h))
        #expect(rail?.todayAt.map { JSNumber.toFixed($0, 1) } == e.rail?.todayLeft)

        let card = Pace.card(db.transactions, days: m.days, curve: cv, currency: db.profile?.currency)
        #expect((card == nil) == (e.pace == nil))
        if let c = card, let x = e.pace {
            let copy = PaceCopy(card: c, days: m.days, currency: "€")
            #expect(copy.title == Self.english(x.title))
            #expect(copy.sub == Self.english(x.sub))
            #expect(copy.projected == Self.english(x.projected))
            #expect("€" + JSNumber.toFixed(c.now, 0) == x.now)
            #expect("€" + JSNumber.toFixed(c.usual, 0) == x.usual)
            #expect(Self.path(c.actual, total: m.days.total, top: c.top) == x.act)
            #expect(Self.path(c.curve, total: m.days.total, top: c.top) == x.usualPath)
        }
    }

    @Test("money back nets out of the day it lands on: the web would add a refund to spending")
    func signed() throws {
        let today = CalendarDay(iso: "2026-10-10")!
        func t(_ d: String, _ a: Double, kind: String? = nil) -> JadeCore.Transaction {
            var x = JadeCore.Transaction(id: d + "\(a)", date: d, amount: a, category: "shopping", merchant: "Zara"); x.kind = kind; return x
        }
        let txs = [t("2026-10-02", 89), t("2026-10-05", 40), t("2026-10-08", -89, kind: "refund")]
        let b = CycleBounds.offset(0, cycleDay: 1, today: today)
        let daily = Pace.daily(txs, bounds: b)
        #expect(daily[7] == -89)
        let rail = Pace.rail(txs, days: CycleDays.of(b, isCurrent: true, today: today), today: today)!
        #expect(rail.bars[7] == .init(kind: .none, height: 8))   // a refund day is not a spending day
        #expect(daily.reduce(0, +) == 40)                         // the web's abs() makes this 218
    }

    @Test("the card list: saved junk is tolerated, new cards arrive visible at the end, moves stay in range")
    func cards() throws {
        var c = OverviewCards(json: Data(#"{"v":1,"order":["ledger","weather","pace","pace"],"off":["recent","bogus"]}"#.utf8))
        #expect(c.order == [.ledger, .pace, .recent, .insights, .summary, .spending])
        #expect(c.visible == [.ledger, .pace, .insights, .summary, .spending])
        c.toggle(.recent); c.toggle(.pace)
        #expect(c.visible == [.ledger, .recent, .insights, .summary, .spending])
        c.move(0, by: -1); c.move(5, by: 1)                       // both out of range: nothing moves
        #expect(c.order == [.ledger, .pace, .recent, .insights, .summary, .spending])
        c.move(0, by: 1)
        #expect(c.order == [.pace, .ledger, .recent, .insights, .summary, .spending])
        let back = OverviewCards(json: try JSONEncoder().encode(c))
        #expect(back == c)
        #expect(OverviewCards(json: nil) == .standard)
        #expect(OverviewCards(json: Data("not json".utf8)) == .standard)
    }
}

struct MoneyTextTests {
    @Test("the sign goes before the currency, and a rounded zero has none")
    func money() {
        #expect(Money.text(-24.3, "€") == "−€24")
        #expect(Money.text(1485, "€") == "€1485")
        #expect(Money.text(-0.2, "€") == "€0")
        #expect(Money.text(-3.456, "£", digits: 2) == "−£3.46")
    }
}
