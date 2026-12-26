import Testing
import Foundation
@testable import JadeCore

// History's charts (E1). The vectors are the real JS (gen_history_charts_vectors.mjs);
// the test below them pins the one place native deliberately differs.

struct HistoryChartsTests {
    struct File: Decodable { let scenarios: [Scenario] }
    struct Scenario: Decodable {
        struct Bucket: Decodable { let short, label, start, end: String; let total: Int; let expenses, incomes: [String]; let spent, recv: Double }
        struct Range: Decodable { let total: Int; let verdict: String; let buckets: [Bucket] }
        struct CycleOut: Decodable { let labels: [String]; let spent: [Double]; let income, outflow: [Int]; let saved: [Double]; let totalSaved: Double; let savedCount: Int }
        struct CompareOut: Decodable { let keys, hidden: [String]; let series: [[Int]]; let verdict: String }
        struct Expect: Decodable { let ranges: [String: Range]; let cycles: CycleOut; let compare: CompareOut }
        let name, today: String
        let expect: Expect
    }
    static func raw() -> [String: Any] {
        let url = Bundle.module.url(forResource: "history_charts_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static let file: File = {
        let url = Bundle.module.url(forResource: "history_charts_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    }()

    /// The scenario's store, built from the same JSON the JS read.
    static func db(_ name: String) throws -> JadeDB {
        let s = (raw()["scenarios"] as! [[String: Any]]).first { $0["name"] as? String == name }!
        var profile = s["profile"] as! [String: Any]; profile["id"] = "p"; profile["currency"] = "EUR"
        let store: [String: Any] = ["profiles": [profile], "transactions": s["tx"]!, "incomes": s["inc"] ?? [],
                                    "custom_categories": s["custom"] ?? []]
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
    }
    /// "history.cmp.up|{"cat":"Groceries","amt":"€10"}" → the English the web would print.
    static func english(_ echoed: String) -> String? {
        guard !echoed.isEmpty else { return nil }
        let parts = echoed.split(separator: "|", maxSplits: 1).map(String.init)
        let v = parts.count > 1 ? (try! JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as! [String: Any]) : [:]
        let tpl = ["history.cmp.up": "{cat} rose {amt} last cycle.", "history.cmp.down": "{cat} fell {amt} last cycle.",
                   "history.cmp.steady": "{cat} is holding steady.", "history.avgDay": "Averaging {amt} a day.",
                   "history.avgMonth": "Averaging {amt} a month."][parts[0]]!
        return v.reduce(tpl) { $0.replacingOccurrences(of: "{\($1.key)}", with: "\($1.value)") }
    }

    @Test("every scenario matches the real JS: bars, period detail, income vs spending, compare", arguments: file.scenarios.map(\.name))
    func vectors(_ name: String) throws {
        let s = Self.file.scenarios.first { $0.name == name }!
        let db = try Self.db(name)
        let today = CalendarDay(iso: s.today)!
        for r in HistoryCharts.Range.allCases {
            let e = s.expect.ranges[r.rawValue]!
            let got = HistoryCharts.spending(r, transactions: db.transactions, today: today)
            #expect(got.total == e.total, "\(r)")
            #expect(got.verdict(currency: "€") == Self.english(e.verdict))
            #expect(got.buckets.count == e.buckets.count)
            for (g, x) in zip(got.buckets, e.buckets) {
                #expect([g.short, g.label, g.start, g.end] == [x.short, x.label, x.start, x.end])
                #expect(g.total == x.total, "\(r) \(g.start)")
                let p = HistoryCharts.period(g, transactions: db.transactions, incomes: db.incomes)
                #expect(p.expenses.map(\.id) == x.expenses && p.incomes.map(\.id) == x.incomes)
                #expect(abs(p.spent - x.spent) < 1e-9 && abs(p.received - x.recv) < 1e-9)
            }
        }
        let c = try #require(HistoryCharts.cycles(db: db, today: today))
        let e = s.expect.cycles
        // the web writes "Sept 1"; on screen native writes the day first, "1 Sep" (Design 12-26, a deliberate difference)
        #expect(c.columns.map(\.label) == e.labels.map { $0 == "history.current" ? "Current" : Self.dayFirst($0) })
        // D-founder-24 (2026-12-14): native keeps a ledger. A cycle's out is what went out, kept = in − out;
        // the web's planned fixed costs and invest goal are no longer subtracted, and its "blended" fixed
        // block is gone. Spending and income still match the web wherever the web did not blend.
        let blended = name == "blendedFixed"
        if !blended { #expect(zip(c.columns.map(\.spent), e.spent).allSatisfy { abs($0 - $1) < 1e-9 }) }
        #expect(c.columns.map(\.income) == e.income)
        // income and outflow are whole euros on the bars, so the check allows their rounding
        #expect(c.columns.allSatisfy { abs(Double($0.outflow) - $0.spent) <= 0.5 })
        #expect(c.columns.allSatisfy { abs($0.saved - (Double($0.income) - $0.spent)) <= 0.51 }, "\(c.columns.map(\.saved))")
        if blended || name == "cycleDay15" { return }   // cycleDay15: a tie among the six biggest orders by native's category list
        let k = s.expect.compare
        #expect(c.comparison.keys == k.keys)
        #expect(Set(k.keys).subtracting(c.comparison.shownByDefault) == Set(k.hidden))
        #expect(c.comparison.keys.map { c.comparison.series[$0]! } == k.series)
        #expect(c.comparison.verdict?.sentence(currency: "€") == Self.english(k.verdict))
    }

    @Test("native fix: a cycle with nothing imported is unknown, not a loss; one with spending and no income was short")
    func incomeless() throws {
        // the web tells this user "You were €3240 short across your last 3 complete cycles"
        let empty = try #require(HistoryCharts.cycles(db: try Self.db("empty"), today: CalendarDay(iso: "2026-10-22")!))
        #expect(empty.columns.map(\.saved) == [0, 0, 0, 0])   // ledger: nothing in, nothing out (the plan is never subtracted)
        #expect(empty.verdict(currency: "€") == nil)
        // statements come in whole, so spending with no income in a cycle is a real shortfall
        let d = try Self.db("steady")
        let noJuly = try JadeDB(plaintext: StoreWrite.apply(to: d.plaintext) { o in
            o["incomes"] = JadeDB.table(o, "incomes").filter { ($0["date"] as? String) != "2026-07-01" }
        })
        let c = try #require(HistoryCharts.cycles(db: noJuly, today: CalendarDay(iso: "2026-10-22")!))
        // ledger: kept = in − out per cycle, with no plan subtracted; July had spending and no income, so it was short
        let complete = c.columns.dropLast().filter(\.hasData)
        let kept = complete.reduce(0.0) { $0 + $1.saved }
        #expect(complete.contains { $0.income == 0 && $0.saved < 0 })
        #expect(c.verdict(currency: "€") == (kept >= 0 ? "You kept €\(JSNumber.toFixed(abs(kept), 0)) across your last \(complete.count) complete cycles."
                                                       : "You were €\(JSNumber.toFixed(abs(kept), 0)) short across your last \(complete.count) complete cycles."))
    }

    @Test("a slice drills into exactly its own transactions, the merged tail into all of its members")
    func drill() throws {
        let db = try Self.db("steady")
        let today = CalendarDay(iso: "2026-10-22")!
        let w = try #require(History.whereItGoes(db: db, offset: 1, today: today))
        for slice in w.slices {
            let rows = HistoryCharts.drill(slice, db: db, offset: 1, today: today)
            #expect(abs(rows.reduce(0) { $0 + $1.amount } - slice.total) < 0.005, "\(slice.label)")
            #expect(rows.allSatisfy { $0.excluded != true && $0.date.hasPrefix("2026-09") })
        }
    }
}

struct NetNegativeCycleTests {
    @Test("a cycle that money back made net negative: shares are of what is drawn, never of the −€24 total")
    func shares() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 10]],
            "transactions": [["id": "a", "date": "2026-10-14", "amount": -89, "category": "shopping", "merchant": "Zara", "kind": "refund"],
                             ["id": "b", "date": "2026-10-20", "amount": 40, "category": "groceries", "merchant": "BILLA"],
                             ["id": "c", "date": "2026-10-21", "amount": 25, "category": "other", "merchant": "Kiosk"]]]))
        let w = try #require(History.whereItGoes(db: db, offset: 0, today: CalendarDay(iso: "2026-10-22")!))
        #expect(w.total == -24)
        #expect(w.shareBase == 65)
        #expect(w.slices.map(\.label) == ["Groceries", "Other"])          // the refund's category draws nothing
        #expect(Int((w.slices[0].total / w.shareBase * 100).rounded()) == 62)
    }
}

struct LapseStateTests {
    func f(_ since: String, _ src: Freshness.Source = .file) -> Freshness { Freshness(state: .stale, since: since, source: src, bank: src == .bank ? "Revolut" : nil) }
    let today = CalendarDay(iso: "2026-10-22")!

    @Test("stale for under a month with nothing missed is the banner's job, not a welcome-back")
    func thresholds() {
        #expect(Lapse.state(f("2026-10-02"), rule: CycleRule(day: 1), today: today) == nil)                  // 20 days, same cycle
        let l = Lapse.state(f("2026-09-21"), rule: CycleRule(day: 1), today: today)                          // 31 days
        #expect(l?.days == 31 && l?.missed == 0 && l?.veryOld == false)
        #expect(Lapse.state(f("2026-09-28"), rule: CycleRule(day: 25), today: today) == nil)                 // still inside the current cycle
        #expect(Lapse.state(f("2026-08-31"), rule: CycleRule(day: 1), today: today)?.missed == 1)           // all of September closed since
        #expect(Lapse.state(f("2026-04-01", .bank), rule: CycleRule(day: 1), today: today)?.veryOld == true) // 204 days
        #expect(Lapse.state(Freshness(state: .fresh, since: "2026-01-01", source: .file, bank: nil), rule: CycleRule(day: 1), today: today) == nil)
    }

}

extension HistoryChartsTests {
    /// "Sept 1" (the web's label) as native shows it: "1 Sep".
    static func dayFirst(_ web: String) -> String {
        let p = web.split(separator: " ")
        guard p.count == 2, let m = AskContext.shortMonths.firstIndex(of: String(p[0])) else { return web }
        return "\(p[1]) \(DayText.short[m])"
    }
}
