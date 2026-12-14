import Testing
import Foundation
@testable import JadeCore

// H4. The vectors are the real notifications block (gen_notif_vectors.mjs, Europe/Vienna):
// what rescheduleNotifications() hands the platform for each scenario, and inQuiet/applyQuiet.

struct NudgesTests {
    static var json: [String: Any] {
        let url = Bundle.module.url(forResource: "notif_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static var scenarios: [[String: Any]] { json["scenarios"] as! [[String: Any]] }
    static var names: [String] { scenarios.map { $0["name"] as! String } }
    static let vienna: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Vienna")!; return c }()

    static func input(_ s: [String: Any]) -> (Nudges.Input, NudgePrefs) {
        let d = UserDefaults(suiteName: "nudges-test-\(UUID())")!
        let p = NudgePrefs(d)
        p.master = s["master"] as? Bool ?? true
        for (k, v) in s["rules"] as? [String: Bool] ?? [:] { p.setRule(k, v) }
        if let q = s["quiet"] as? [String: Any] { p.quiet = .init(on: q["on"] as! Bool, start: q["start"] as! Int, end: q["end"] as! Int) }
        let days = (s["days"] as! [String: Any])
        let today = CalendarDay(year: 2026, month: 1, day: 1)
        let cd = CycleDays(total: days["total"] as! Int, passed: days["passed"] as! Int, left: days["left"] as! Int,
                           isCurrent: days["isCurrent"] as! Bool, start: today, end: today)
        let banks = (s["banks"] as? [[String: Any]] ?? []).map { BankConnection(bankName: $0["bank_name"] as? String, lastSynced: nil, validUntil: $0["valid_until"] as? String) }
        let up = (s["upcoming"] as? [[String: Any]] ?? []).map {
            Upcoming(id: $0["id"] as! String, kind: $0["kind"] as! String, label: $0["label"] as! String,
                     amount: ($0["amount"] as! NSNumber).doubleValue, date: $0["date"] as! String, note: "")
        }
        let i = Nudges.Input(now: Date(timeIntervalSince1970: (s["now"] as! Double) / 1000), calendar: vienna,
                             demo: s["demo"] as? Bool ?? false, rule: CycleRule(day: s["cycleDay"] as! Int),
                             viewBudget: (s["viewBudget"] as! NSNumber).doubleValue,
                             days: cd, spent: (s["spent"] as! NSNumber).doubleValue, transactionCount: s["txCount"] as! Int,
                             setupDeferred: s["deferred"] as? String, banks: banks, upcoming: up, currency: "€")
        return (i, p)
    }
    static func run(_ s: [String: Any]) -> [Nudges.Item] {
        let (i, p) = input(s)
        return p.master ? Nudges.schedule(i, ruleOn: p.ruleOn, quiet: p.quiet) : []
    }

    @Test("every scenario schedules what the real rescheduleNotifications does", arguments: names)
    func vectors(_ name: String) {
        let sc = Self.scenarios.first { $0["name"] as? String == name }!, s = sc["input"] as! [String: Any]
        var want = (sc["scheduled"] as! [[String: Any]]).map { ($0["at"] as! Double, $0["title"] as! String, NativeWording.nudge($0["body"] as! String)) }
        if s["nativeFix"] as? String == "weekly-dst" {
            // the web's fixed 7×24h step lands at 10:00 after the spring change; native keeps 09:00
            want = want.map { w in
                guard w.1 == "This week’s spending" else { return w }
                let d = Date(timeIntervalSince1970: w.0 / 1000)
                return (Nudges.ms(Self.vienna.date(bySettingHour: 9, minute: 0, second: 0, of: d)!), w.1, w.2)
            }.sorted { $0.0 < $1.0 }
        }
        // D-founder-32: pay days 29–31 clamp to a short month's last day; the web rolled them over
        if (s["cycleDay"] as! Int) > 28 { return }
        // D-founder-28: the edge alert reads the ledger now (LedgerNudgeTests); the web's budget version is left out
        want = want.filter { $0.1 != "Watch your pace" }
        let got = Self.run(s).map { ($0.at, $0.title, $0.body) }.filter { $0.1 != "Check your left over" }
        #expect(got.count == want.count, "\(got.count) vs \(want.count)")
        for (g, w) in zip(got, want) {
            #expect(g.0 == w.0, "\(Date(timeIntervalSince1970: g.0 / 1000)) vs \(Date(timeIntervalSince1970: w.0 / 1000)) \(w.1)")
            #expect(g.1 == w.1 && g.2 == w.2, "\(g.2) vs \(w.2)")
        }
    }

    @Test("the spring scenario really does diverge, so the fix is tested")
    func springDiverges() {
        let sc = Self.scenarios.first { ($0["input"] as! [String: Any])["nativeFix"] != nil }!
        let web = (sc["scheduled"] as! [[String: Any]]).filter { $0["title"] as! String == "This week’s spending" }
        #expect(web.contains { Self.vienna.component(.hour, from: Date(timeIntervalSince1970: ($0["at"] as! Double) / 1000)) == 10 })
        let got = Self.run(sc["input"] as! [String: Any]).filter { $0.title == "This week’s spending" }
        #expect(got.count == 4 && got.allSatisfy { Self.vienna.component(.hour, from: Date(timeIntervalSince1970: $0.at / 1000)) == 9 })
    }

    @Test("inQuiet and applyQuiet match the web hour by hour")
    func quiet() {
        for v in Self.json["quiet"] as! [[String: Any]] {
            let q = v["q"] as! [String: Any], quiet = Nudges.Quiet(on: q["on"] as! Bool, start: q["start"] as! Int, end: q["end"] as! Int)
            #expect((0..<24).map(quiet.contains) == v["hours"] as! [Bool], "\(q)")
            for a in v["applied"] as! [[String: Any]] {
                #expect(quiet.apply(a["ms"] as! Double, calendar: Self.vienna) == a["out"] as! Double, "\(q) \(a)")
            }
        }
    }

    @Test("the rule list is the web's, in its order")
    func rules() {
        let web = (Self.json["rules"] as! [[String: Any]]).map { [$0["id"] as! String, $0["label"] as! String, $0["desc"] as! String] }
        #expect(Nudges.rules.map { [$0.id, $0.label, $0.desc] } == web)
    }

    @Test("prefs: master off by default, on for someone who went through the alerts ladder; rules default on")
    func prefs() {
        let d = UserDefaults(suiteName: "nudges-prefs-\(UUID())")!
        let p = NudgePrefs(d)
        #expect(!p.master && p.ruleOn("weekly") && p.quiet == .init())
        PriceTargetPrefs(d).ladderSeen = true
        #expect(p.master)
        p.master = false; p.setRule("weekly", false)
        #expect(!p.master && !p.ruleOn("weekly") && p.ruleOn("edge"))
        p.clear()
        #expect(p.master && p.ruleOn("weekly"))
    }
}
