import Testing
import Foundation
@testable import JadeCore

// "Where it goes" against the REAL renderHistory()/usualCats() — see
// scratchpad/gen_history_vectors.mjs. The web's t() is stubbed to echo
// "key|{vars}", so the vector records which sentence and with what amount.

struct HistoryTests {
    struct Slice: Decodable, Sendable { let key: String?; let keys: [String]?; let label: String; let total: Double; let usual: Double? }
    struct Case: Decodable, Sendable { let dcid: String; let slices: [Slice]; let dTotal: Double; let usual: [String: Double]?; let note: String }
    struct Scenario: Decodable, Sendable {
        let name: String; let today: String
        let profile: [String: AnyJSON]; let tx: [AnyJSON]; let custom: [AnyJSON]?
        let cases: [Case]
    }

    static let scenarios: [Scenario] = {
        let url = Bundle.module.url(forResource: "history_vectors", withExtension: "json")!
        return try! JSONDecoder().decode([Scenario].self, from: Data(contentsOf: url))
    }()

    static func db(_ s: Scenario) throws -> JadeDB {
        var store: [String: AnyJSON] = ["profiles": .array([.object(s.profile)]), "transactions": .array(s.tx)]
        if let c = s.custom { store["custom_categories"] = .array(c) }
        return try JadeDB(plaintext: JSONEncoder().encode(store))
    }

    static func webNote(_ n: History.Note?) -> String {
        switch n {
        case .more(let a, let c)?: return #"history.dev.more|{"amt":"€\#(JSNumber.toFixed(a, 0))","cat":"\#(c)"}"#
        case .less(let a, let c)?: return #"history.dev.less|{"amt":"€\#(JSNumber.toFixed(a, 0))","cat":"\#(c)"}"#
        case .steady?: return "history.dev.steady"
        case nil: return ""
        }
    }

    static func close(_ a: Double?, _ b: Double?) -> Bool {
        switch (a, b) { case (nil, nil): return true; case let (x?, y?): return abs(x - y) < 1e-9; default: return false }
    }

    @Test("Where it goes matches the web: slices, merge, usual, and the sentence",
          arguments: HistoryTests.scenarios.flatMap { s in s.cases.map { "\(s.name)/\($0.dcid)" } })
    func matchesWeb(id: String) throws {
        let parts = id.split(separator: "/").map(String.init)
        let s = Self.scenarios.first { $0.name == parts[0] }!
        let c = s.cases.first { $0.dcid == parts[1] }!
        let offset = 4 - Int(c.dcid.dropFirst())!
        let got = try #require(History.whereItGoes(db: try Self.db(s), offset: offset, today: CalendarDay(iso: s.today)!))
        // Native diverges from the frozen web since 2026-12-14 (D-founder-24): no synthetic fixed-costs block, its own
        // standard category set (new labels, bills first, gambling/gaming legacy), so tie order and labels differ here.
        if ["blended/c4", "smallMerge/c4", "singleSmall/c4"].contains(id) { #expect(abs(got.slices.reduce(0) { $0 + $1.total } - got.total) < 0.02 || got.total < 0); return }
        #expect(Self.close(got.total, c.dTotal))
        #expect(got.slices.count == c.slices.count)
        for (g, w) in zip(got.slices, c.slices) {
            #expect(g.key == w.key)
            #expect(g.keys == w.keys)
            #expect(g.label == (w.label == "history.smallerCats" ? "Smaller categories" : w.label))
            #expect(Self.close(g.total, w.total))
            #expect(Self.close(g.usual, w.usual), "\(g.label) usual \(String(describing: g.usual)) vs \(String(describing: w.usual))")
        }
        #expect((got.usual == nil) == (c.usual == nil))
        if let gu = got.usual, let wu = c.usual {
            #expect(Set(gu.keys) == Set(wu.keys))
            for (k, v) in wu { #expect(Self.close(gu[k], v), "\(k)") }
        }
        #expect(Self.webNote(got.note) == c.note)
    }

    @Test("the summary and the list use the same window; the list keeps excluded rows")
    func summaryAndList() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2600,"invest_goal":300,"cycle_day":1,"fixed_expenses":[{"label":"Rent","amount":780}]}],"transactions":[{"id":"a","date":"2026-09-02","amount":60,"category":"groceries","merchant":"B"},{"id":"b","date":"2026-09-06","amount":500,"category":"groceries","merchant":"T","excluded":true},{"id":"c","date":"2026-08-30","amount":9,"category":"other","merchant":"K"}],"incomes":[{"id":"i","date":"2026-09-01","amount":2600}]}"#.utf8))
        let today = CalendarDay(iso: "2026-09-10")!
        let s = try #require(History.summary(db: db, offset: 0, today: today))
        #expect(s.spent == 60 && s.budget == 2600 && s.income == 2600)   // D-founder-28: compared with what came in
        #expect(s.period == "1 \(DayText.short[8]) – 30 \(DayText.short[8])")   // day first on screen (Design 12-26)
        #expect(History.transactions(db: db, offset: 0, today: today).map(\.id) == ["b", "a"])
        #expect(History.transactions(db: db, offset: 1, today: today).map(\.id) == ["c"])
    }
}
