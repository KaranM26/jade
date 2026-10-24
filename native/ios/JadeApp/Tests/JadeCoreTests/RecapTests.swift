import Testing
import Foundation
@testable import JadeCore

// Flow 06 · cycle close and recap. The vectors are the real JS (gen_recap_vectors.mjs);
// the hand-written tests below them pin the places native deliberately differs.

struct RecapTests {
    struct File: Decodable { let scenarios: [Scenario] }
    struct Scenario: Decodable {
        struct Cyc: Decodable { let start: String, end: String }
        struct Tx: Decodable { let id: String, date: String, merchant: String, amount: Double, category: String, excluded: Bool? }
        struct Card: Decodable { let kind: String, label: String, big: String, tone: String, line: String, sub: String }
        struct Expect: Decodable { let history: [CycleRecord]; let closed: [String?]; let pending: String?; let streak: [String: Int]; let cards: [Card] }
        let name: String, budget: Double, seen: String?
        let history: [CycleRecord], cycles: [Cyc], tx: [Tx]
        let expect: Expect
    }
    static let file: File = {
        let url = Bundle.module.url(forResource: "recap_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    }()

    static func profile(income: Double, extra: String = "") throws -> Profile {
        try JSONDecoder().decode(Profile.self, from: Data(#"{"id":"p","income":\#(income),"invest_goal":0,"cycle_day":15,"currency":"EUR"\#(extra)}"#.utf8))
    }
    static func tx(_ id: String, _ date: String, _ m: String, _ a: Double, _ c: String, excluded: Bool? = nil) -> Transaction {
        try! JSONDecoder().decode(Transaction.self, from: Data(#"{"id":"\#(id)","date":"\#(date)","merchant":"\#(m)","amount":\#(a),"category":"\#(c)"\#(excluded == true ? #","excluded":true"# : "")}"#.utf8))
    }
    static func bounds(_ s: String, _ e: String) -> CycleBounds { CycleBounds(start: CalendarDay(iso: s)!, end: CalendarDay(iso: e)!) }

    @Test("every scenario matches the real JS: what closes, what is pending, the streak, the cards", arguments: file.scenarios.map(\.name))
    func vectors(_ name: String) throws {
        let s = Self.file.scenarios.first { $0.name == name }!
        let budget = Budget(profile: try Self.profile(income: s.budget))
        let txs = s.tx.map { Self.tx($0.id, $0.date, $0.merchant, $0.amount, $0.category, excluded: $0.excluded) }
        var history = s.history, closed: [String?] = []
        for c in s.cycles {
            let have = history.contains { $0.start == c.start }
            let r = have ? nil : Recap.close(Self.bounds(c.start, c.end), transactions: txs, income: [], budget: budget, categoryKeys: Categories.builtIn, now: Date())
            if let r { history.append(r) }
            closed.append(r?.start)
        }
        history.sort { $0.start < $1.start }
        #expect(closed == s.expect.closed)
        #expect(history.count == s.expect.history.count)
        for (a, b) in zip(history, s.expect.history) {
            #expect(a.start == b.start && a.end == b.end && a.verdict == b.verdict)
            #expect(abs(a.budget - b.budget) < 1e-9 && abs(a.actual - b.actual) < 1e-9, "\(a.actual) vs \(b.actual)")
            #expect(a.top.map(\.category) == b.top.map(\.category))
            #expect(zip(a.top, b.top).allSatisfy { abs($0.amount - $1.amount) < 1e-9 })
        }
        let st = Recap.streak(history)
        #expect([st.current, st.best, st.total] == [s.expect.streak["current"], s.expect.streak["best"], s.expect.streak["total"]])
        let p = Recap.pending(history, seen: s.seen)
        #expect(p?.start == s.expect.pending)
        let cards = p.map { Recap.cards(for: $0, history: history, transactions: txs, currency: "€") } ?? []
        #expect(cards.count == s.expect.cards.count)
        for (a, b) in zip(cards, s.expect.cards) {
            #expect(a.label == b.label && a.big == b.big && a.tone.rawValue == b.tone && a.sub == b.sub)
            // native fix: the web pads a short top list with "—"
            if b.line.contains("—") && b.line.hasPrefix("Your three") { #expect(a.line == "Your biggest was Shopping.") }
            else { #expect(a.line == b.line) }
        }
    }

    @Test("native fix: with fixed costs blended into the charts, the verdict counts them on BOTH sides")
    func blendedFixed() throws {
        // income 1000, rent 600 blended: the web compared 1000 against 450 of shopping and said "under";
        // the hero says 1050 spent of 1000, and so must the recap
        let p = try Self.profile(income: 1000, extra: #","charts_include_fixed":true,"fixed_expenses":[{"label":"Rent","amount":600}]"#)
        let b = Budget(profile: p)
        let txs = (1...5).map { Self.tx("t\($0)", "2026-09-2\($0)", "Zara", 90, "shopping") }
        let r = try #require(Recap.close(Self.bounds("2026-09-15", "2026-10-14"), transactions: txs, income: [], budget: b, categoryKeys: Categories.builtIn, now: Date()))
        #expect(r.budget == 1000 && r.actual == 1050 && r.verdict == "over")
        #expect(r.top.map(\.category) == ["shopping"])
    }

    @Test("boot close: idempotent, three cycles late writes three rows and shows ONE recap, late data never rewrites a verdict")
    func boot() throws {
        let today = CalendarDay(year: 2026, month: 10, day: 22)
        var rows: [String] = []
        for (i, m) in ["07", "08", "09"].enumerated() {
            for d in 16...20 { rows.append(#"{"id":"\#(m)\#(d)","date":"2026-\#(m)-\#(d)","merchant":"BILLA","amount":\#(20 + i * 30),"category":"groceries"}"#) }
        }
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":300,"invest_goal":0,"cycle_day":15,"currency":"EUR"}],"transactions":[\#(rows.joined(separator: ","))],"incomes":[],"cycle_history":[]}"#.utf8))
        let once = try db.closingPastCycles(today: today)
        #expect(once.cycleHistory.map(\.start) == ["2026-07-15", "2026-08-15", "2026-09-15"])
        #expect(once.cycleHistory.map(\.verdict) == ["under", "under", "over"])   // 100, 250, 400 against 300
        #expect(Recap.pending(once.cycleHistory, seen: nil)?.start == "2026-09-15")
        #expect(Recap.pending(once.cycleHistory, seen: "2026-09-15") == nil)
        #expect(try once.closingPastCycles(today: today).plaintext == once.plaintext)
        // a late correction that would flip September to "under" changes nothing already written
        let late = try once.settingExcluded(rows: Set((16...20).map { "09\($0)" }), true).db.closingPastCycles(today: today)
        #expect(late.cycleHistory.map(\.verdict) == ["under", "under", "over"])
        #expect(Recap.streak(late.cycleHistory) == Streak(current: 0, best: 2, total: 3))
    }

    @Test("the reflection: one answer per cycle, a second tap corrects it, encrypted with everything else")
    func mood() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[],"transactions":[]}"#.utf8))
        let a = try db.savingMood(2, cycle: "2026-09-15").savingMood(4, cycle: "2026-09-15").savingMood(5, cycle: "2026-08-15")
        #expect(a.moodLog.map(\.mood) == [4, 5])
        #expect(a.moodLog.first?.cycle == "2026-09-15")
    }

    // D8 — the monthly check-in folded into the recap
    static func rec(budget: Double, actual: Double) -> CycleRecord {
        CycleRecord(start: "2026-09-15", end: "2026-10-14", budget: budget, actual: actual,
                    verdict: actual <= budget ? "under" : "over", top: [], closedAt: nil)
    }

    @Test("harvest: the web's coins (one per €50, 1…5) and only when there is something to bank")
    func harvest() {
        #expect(Recap.harvest(for: Self.rec(budget: 1000, actual: 990), currency: "€") == .init(coins: 1, line: "€10 under budget. Your tree banked it."))
        #expect(Recap.harvest(for: Self.rec(budget: 1000, actual: 900), currency: "€")?.coins == 2)   // ceil(100/50)
        #expect(Recap.harvest(for: Self.rec(budget: 1000, actual: 899), currency: "€")?.coins == 3)   // ceil(101/50)
        #expect(Recap.harvest(for: Self.rec(budget: 1485, actual: 185.99), currency: "€")?.coins == 5)
        #expect(Recap.harvest(for: Self.rec(budget: 1000, actual: 1001), currency: "€") == nil)      // over: no harvest, as the web
        // native fix: the web harvests "€0 under" when a cycle closes exactly on budget
        #expect(Recap.harvest(for: Self.rec(budget: 1000, actual: 1000), currency: "€") == nil)
        #expect(Recap.harvest(for: Self.rec(budget: 1000, actual: 999.5), currency: "€") == nil)
    }

    @Test("check-in prose: names the closed cycle, cached per cycle in the encrypted store, six kept")
    func checkin() throws {
        #expect(Recap.checkinQuestion(for: Self.rec(budget: 1, actual: 0)).contains("from 2026-09-15 to 2026-10-14"))
        var db = try JadeDB(plaintext: Data(#"{"profiles":[],"transactions":[]}"#.utf8))
        #expect(db.recapCheckin(cycle: "2026-09-15") == nil)
        db = try db.settingRecapCheckin("first", cycle: "2026-09-15").settingRecapCheckin("again", cycle: "2026-09-15")
        #expect(db.recapCheckin(cycle: "2026-09-15") == "again")
        for m in 1...7 { db = try db.settingRecapCheckin("m\(m)", cycle: "2026-0\(m)-15") }
        #expect(db.recapCheckin(cycle: "2026-01-15") == nil)
        #expect(db.recapCheckin(cycle: "2026-07-15") == "m7")
        #expect(db.recapCheckin(cycle: "2026-09-15") == nil)   // oldest dropped first
    }
}
