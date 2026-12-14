import Testing
import Foundation
@testable import JadeCore

// Insights + treat (D6). The vectors are the real JS (gen_insights_vectors.mjs) with the
// model stubbed: each scenario checks the guilt-free tag, the insights, whether a model
// is asked and with exactly what, the sanitised answer, the cooldown record, and the
// insights once the treat leads.

struct InsightsTests {
    static var raw: [[String: Any]] {
        let url = Bundle.module.url(forResource: "insights_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { raw.map { $0["name"] as! String } }

    static func db(_ s: [String: Any]) throws -> JadeDB {
        var profile = s["profile"] as! [String: Any]; profile["id"] = "p"
        let debts = (s["debts"] as? [[String: Any]] ?? []).map { d -> [String: Any] in var d = d; d["principal"] = d["principal"] ?? d["balance"]; return d }
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [profile], "transactions": s["tx"]!, "incomes": s["inc"] ?? [], "debts": debts]))
    }
    /// "ins.track.body|{…}" → English, through the Swift templates; a var that is itself an echo is rendered too.
    static func english(_ echoed: String) -> String {
        let parts = echoed.split(separator: "|", maxSplits: 1).map(String.init)
        guard Insights.templates[parts[0]] != nil else { return echoed }
        let v = parts.count > 1 ? (try! JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as! [String: Any]) : [:]
        return Insights.t(parts[0], v.mapValues { english("\($0)") })
    }
    /// Package B: while Overview's usual-pace card has history, native drops the web's straight even-pace insight (X4).
    static func usualPace(_ db: JadeDB, _ today: CalendarDay) -> Bool {
        let d = CycleDays.of(CycleBounds.offset(0, rule: db.cycleRule, today: today), isCurrent: true, today: today)
        return Pace.card(db.transactions, days: d, curve: Pace.typicalCurve(db.transactions, rule: db.cycleRule, today: today), currency: db.profile?.currency) != nil
    }
    /// D-founder-28 (2026-12-14): the left-over, pace, caution and weekly lines are native's own ledger wording now
    /// (checked in LedgerInsightTests); the web's budget versions are left out of the comparison on both sides.
    static let ledgerOwned = ["ins.over.", "ins.short.", "ins.track.", "ins.pace.", "ins.essentials.", "ins.weekly.", "ins.treat."]
    static var ledgerTitles: Set<String> {
        Set(Insights.templates.keys.filter { k in k.hasSuffix("title") || k.contains(".title") }.filter { k in ledgerOwned.contains { k.hasPrefix($0) } }.map { Insights.t($0) })
    }
    static func check(_ allGot: [Insight], _ allWant: [[String: Any]], _ what: String, usualPace: Bool = false) {
        let want = allWant.filter { w in !ledgerOwned.contains { (w["title"] as! String).hasPrefix($0) } }
        let got = Array(allGot.filter { !ledgerTitles.contains($0.title) }.prefix(want.count))
        #expect(got.count == want.count, "\(what): \(got.map(\.title))")
        for (g, w) in zip(got, want) {
            #expect("\(g.level)" == w["level"] as! String, "\(what) \(g.title)")
            #expect(g.title == english(w["title"] as! String), "\(what)")
            // native diverges since 2026-10-27: the weekly allowance takes the user's own food share of
            // spending, not the web's flat 78%, so its amounts differ (pinned in NativeDivergenceTests.weeklyShare)
            if g.title == Insights.t("ins.weekly.title") { continue }
            #expect(g.body == english(w["body"] as! String).replacingOccurrences(of: "<strong>", with: "**").replacingOccurrences(of: "</strong>", with: "**"), "\(what)")
            #expect(g.emoji == w["emoji"] as? String, "\(what)")
            #expect(g.isTreat == (w["dismiss"] as! Bool), "\(what)")
        }
    }

    @Test("every scenario matches the real JS: absolution, insights, the gate, the sanitised treat, the cooldown", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.raw.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        var db = try Self.db(s)
        let today = CalendarDay(iso: s["today"] as! String)!
        // Native diverges since 2026-12-14 (D-founder-24): no synthetic fixed-costs block (blendedFixed) and its own
        // category order, so two equal-ranked pace lines swap (aheadOfPace: same lines, other order).
        if name == "blendedFixed" { return }
        if name == "aheadOfPace" {
            // as `check`: native's own pace card replaces the web's pace line, freeing a slot
            let want = (e["insights"] as! [[String: Any]]).map { $0["title"] as! String }.filter { !Self.usualPace(db, today) || !$0.hasPrefix("ins.pace.") }.filter { !$0.hasPrefix("ins.weekly.") }
            let got = Set(Insights.generate(db: db, today: today).prefix(want.count).map(\.title))
            #expect(got == Set(want.map(Self.english)))
            return
        }
        let now = ISO8601DateFormatter().date(from: s["today"] as! String + "T12:00:00Z")!
        var record = try (s["rec"] as? [String: Any]).map { try JSONDecoder().decode(Treat.Record.self, from: JSONSerialization.data(withJSONObject: $0)) }

        let tagged = Treat.absolution(record: record, transactions: db.transactions, timeZone: TimeZone(identifier: "UTC")!)
        #expect(tagged.map { [$0] } ?? [] == e["tagged"] as! [String])
        if let tagged { db = try db.settingTreatOK(transactionID: tagged); record?.tagged = tagged }
        #expect(Treat.absolution(record: record, transactions: db.transactions, timeZone: TimeZone(identifier: "UTC")!) == nil)  // never twice

        Self.check(Insights.generate(db: db, today: today), e["insights"] as! [[String: Any]], "before", usualPace: Self.usualPace(db, today))

        // D-founder-28: the treat surplus is ledger against ledger now (LedgerInsightTests), so whether one is
        // asked for, and its surplus and cap, are native's own; the merchants, parsing and record still match the web.
        let ask = Treat.ask(db: db, record: record, today: today, now: now)
        let asked = e["asked"] as? [String: Any]
        guard let ask, let asked else { return }
        #expect(ask.currency == asked["currency"] as! String)
        #expect(ask.merchants.map { [$0.merchant, $0.category] } == (asked["recent_merchants"] as! [[String: String]]).map { [$0["merchant"]!, $0["category"]!] })

        let reply = try JSONSerialization.data(withJSONObject: ["treat": s["model"] ?? NSNull()])
        let treat = Treat.parse(reply, ask: ask)
        let want = e["treat"] as? [String: Any]
        #expect((treat == nil) == (want == nil))
        guard let treat, let want else { return }
        #expect(treat.treat == want["treat"] as! String)
        #expect(treat.emoji == want["emoji"] as! String)
        #expect(treat.estPrice == (want["est_price"] as! NSNumber).doubleValue)
        #expect(treat.reason == want["reason"] as! String)
        #expect(treat.category == want["category"] as! String)
        let rec = e["rec"] as! [String: Any]
        #expect(rec["ts"] as! Double == now.timeIntervalSince1970 * 1000)
        #expect([rec["cycle_start"] as! String, rec["category"] as! String] == [CycleBounds.offset(0, cycleDay: db.profile!.cycleDay, today: today).start.iso, treat.category])

        Self.check(Insights.generate(db: db, today: today, treat: treat), e["after"] as! [[String: Any]], "after", usualPace: Self.usualPace(db, today))
    }

    @Test("a refund in the treat's category is never the guilt-free row, and a debt owed TO the user does not block a treat")
    func nativeOnly() throws {
        let s = Self.raw.first { $0["name"] as? String == "absolution" }!
        var db = try Self.db(s)
        let r = Treat.Record(ts: ISO8601DateFormatter().date(from: "2026-10-16T10:00:00Z")!.timeIntervalSince1970 * 1000,
                             cycleStart: "2026-10-01", category: "eating_out", cap: 10)
        var refund = JadeCore.Transaction(id: "back", date: "2026-10-16", amount: -9, category: "eating_out", merchant: "Steirereck"); refund.kind = "refund"
        let rows = [refund] + db.transactions
        #expect(Treat.absolution(record: r, transactions: rows, timeZone: TimeZone(identifier: "UTC")!) == "t48")

        let today = CalendarDay(iso: "2026-10-18")!, now = ISO8601DateFormatter().date(from: "2026-10-18T12:00:00Z")!
        let owedToMe = ["id": "d", "label": "Anna", "principal": 9000, "balance": 9000, "direction": "owed"] as [String: Any]
        var plain = try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any]
        plain["debts"] = [owedToMe]
        db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: plain))
        #expect(Treat.ask(db: db, record: nil, today: today, now: now) != nil)
        plain["debts"] = [owedToMe.merging(["direction": "owe"]) { $1 }]
        db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: plain))
        #expect(Treat.ask(db: db, record: nil, today: today, now: now) == nil)
    }

    @Test("the last working day steps back over a weekend")
    func lastWorkingDay() {
        #expect(Insights.lastWorkingDay(year: 2026, month: 10).iso == "2026-10-30")   // the 31st is a Saturday
        #expect(Insights.lastWorkingDay(year: 2026, month: 5).iso == "2026-05-29")    // the 31st is a Sunday
        #expect(Insights.lastWorkingDay(year: 2026, month: 9).iso == "2026-09-30")
    }
}
