import Foundation
@testable import JadeCore

// Shared helpers. Every case prints lines "R|<case>|<text>" so run.sh output is greppable.
func out(_ c: String, _ s: String) { print("R|\(c)|\(s)") }
func day(_ iso: String) -> CalendarDay { CalendarDay(iso: iso)! }
func mkdb(_ profile: [String: Any], tx: [[String: Any]] = [], inc: [[String: Any]] = [], banks: [[String: Any]] = [], more: [String: Any] = [:]) -> JadeDB {
    var p = profile; p["id"] = "p"; if p["currency"] == nil { p["currency"] = "EUR" }
    var o: [String: Any] = ["profiles": [p], "transactions": tx, "incomes": inc, "bank_connections": banks]
    for (k, v) in more { o[k] = v }
    return try! JadeDB(plaintext: JSONSerialization.data(withJSONObject: o))
}
nonisolated(unsafe) var txN = 0
func tx(_ date: String, _ amt: Double, _ cat: String, _ m: String = "M", extra: [String: Any] = [:]) -> [String: Any] {
    txN += 1
    var r: [String: Any] = ["id": "t\(txN)", "date": date, "amount": amt, "category": cat, "merchant": m]
    for (k, v) in extra { r[k] = v }; return r
}
func inc(_ date: String, _ amt: Double, _ label: String = "Salary", extra: [String: Any] = [:]) -> [String: Any] {
    txN += 1
    var r: [String: Any] = ["id": "i\(txN)", "date": date, "amount": amt, "label": label]
    for (k, v) in extra { r[k] = v }; return r
}
func f2(_ x: Double) -> String { String(format: "%.4f", x) }
/// UTC instant at noon of an ISO day.
func noon(_ iso: String) -> Date { Date(timeIntervalSince1970: Double(day(iso).serial) * 86_400 + 43_200) }
var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

/// The model the Overview shows for a store, as the app builds it.
func overview(_ db: JadeDB, today: String) -> OverviewModel { OverviewModel(db: db, today: day(today), now: noon(today), calendar: cal)! }
