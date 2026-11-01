import Testing
import Foundation
@testable import JadeCore

/// Test-only: what the real Swift says for the treat gate, for Kotlin's differential. Off unless the env says where.
struct AndroidTreatFixtureTests {
    @Test("dump the treat gate's answers", .enabled(if: ProcessInfo.processInfo.environment["JADE_TREAT_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let input = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_TREAT_IN"]!))) as! [[String: Any]]
        let utc = TimeZone(identifier: "UTC")!
        let out: [[String: Any]] = try input.map { c in
            let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: c["store"]!))
            let iso = c["today"] as! String, today = CalendarDay(iso: iso)!
            let now = ISO8601DateFormatter().date(from: iso + "T12:00:00Z")!
            let rec = (c["rec"] as? [String: Any]).map { r in
                Treat.Record(ts: (r["ts"] as! NSNumber).doubleValue, cycleStart: r["cycle_start"] as! String, category: r["category"] as! String,
                             cap: (r["cap"] as! NSNumber).doubleValue, tagged: r["tagged"] as? String)
            }
            var o: [String: Any] = ["tag": Treat.absolution(record: rec, transactions: db.transactions, timeZone: utc) ?? NSNull()]
            if let a = Treat.ask(db: db, record: rec, today: today, now: now) {
                o["ask"] = ["surplus": a.surplus, "cap": a.cap, "currency": a.currency, "merchants": a.merchants.map { [$0.merchant, $0.category] }] as [String: Any]
                let s = Treat.clean(.init(treat: "A slice", emoji: "🍕", estPrice: a.cap * 2, reason: "you keep going", category: "shopping"), ask: a)!
                let low = Treat.clean(.init(treat: "A slice", emoji: "x", estPrice: 0.01, reason: nil, category: nil), ask: a)!
                o["price"] = [s.estPrice, low.estPrice]
            }
            return o
        }
        try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]).write(to: URL(fileURLWithPath: env["JADE_TREAT_OUT"]!))
    }
}
