import Testing
import Foundation
@testable import JadeCore

// Flow 16 §5 (D-research-2 H1–H4): History opens on the month, where it went, then the payments; the
// charts are one tap away; "By shop" follows the cycle on screen. Made-up names and figures.
struct Flow16HistoryTests {
    static let today = CalendarDay(year: 2026, month: 12, day: 20)

    /// Cycle day 28, so the current cycle is 28 Nov – 27 Dec and crosses a calendar month: a shop list on
    /// calendar months could not match it.
    static func db() throws -> JadeDB {
        func tx(_ id: String, _ date: String, _ amount: Double, _ cat: String, _ merchant: String,
                excluded: Bool? = nil, currency: String? = nil) -> [String: Any] {
            var t: [String: Any] = ["id": id, "date": date, "amount": amount, "category": cat, "merchant": merchant]
            if let excluded { t["excluded"] = excluded }
            if let currency { t["currency"] = currency }
            return t
        }
        let store: [String: Any] = [
            "profiles": [["income": 2050, "invest_goal": 0, "cycle_day": 28, "currency": "EUR", "fixed_expenses": [] as [Any]]],
            "transactions": [
                tx("1", "2026-11-29", 780, "housing", "Hausverwaltung Linde"),
                tx("2", "2026-12-02", 23.40, "groceries", "Lindenmarkt"),
                tx("3", "2026-12-09", 31.10, "groceries", "Lindenmarkt"),
                tx("4", "2026-12-05", 8.90, "dining", "Cafe Amsel"),
                tx("5", "2026-12-12", -5.00, "groceries", "Lindenmarkt"),          // money back nets the shop
                tx("6", "2026-12-14", 400, "other", "Own savings", excluded: true),  // own transfer: not spending
                tx("7", "2026-12-15", 3000, "shopping", "Marché Central", currency: "XAF"), // not counted until fixed
                tx("8", "2026-11-20", 55, "groceries", "Lindenmarkt"),             // the cycle before
            ],
            "incomes": [
                ["id": "i1", "date": "2026-11-28", "amount": 2050, "label": "Salary"],
                ["id": "i2", "date": "2026-12-03", "amount": 300, "label": "Own account", "excluded": true],
            ],
        ]
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
    }

    // H1: someone who never rearranged History gets the new order; the four charts come last.
    @Test func newDefaultOrder() {
        #expect(HistoryCards.standard.visible == [.cycle, .whereItGoes, .transactions, .incomeVsSpending, .overTime, .compare, .byMerchant])
        #expect(HistoryCardKey.groups(HistoryCards.standard.visible) == [[.cycle], [.whereItGoes], [.transactions], [.incomeVsSpending, .overTime, .compare, .byMerchant]])
        #expect(HistoryCards(json: nil) == .standard)
    }

    // H1 state: "Someone already rearranged History: their order stays."
    @Test func savedOrderStays() throws {
        let old = Data(#"{"order":["overTime","incomeVsSpending","compare","cycle","whereItGoes","byMerchant","transactions"],"off":["compare"]}"#.utf8)
        let c = HistoryCards(json: old)
        #expect(c.visible == [.overTime, .incomeVsSpending, .cycle, .whereItGoes, .byMerchant, .transactions])
        // charts that run together share one heading; one on its own gets its own
        #expect(HistoryCardKey.groups(c.visible) == [[.overTime, .incomeVsSpending], [.cycle], [.whereItGoes], [.byMerchant], [.transactions]])
        #expect(HistoryCards(json: try JSONEncoder().encode(c)) == c)
    }

    @Test func chartsAreTheFour() {
        #expect(HistoryCardKey.allCases.filter(\.isChart) == [.incomeVsSpending, .overTime, .compare, .byMerchant])
    }

    // §5: "History's donut total equals Money out for the same month."
    @Test func donutTotalIsMoneyOut() throws {
        let db = try Self.db()
        for offset in 0..<2 {
            let s = try #require(History.summary(db: db, offset: offset, today: Self.today))
            let w = try #require(History.whereItGoes(db: db, offset: offset, today: Self.today))
            #expect(abs(w.slices.reduce(0) { $0 + $1.total } - s.spent) < 0.005)
            #expect(abs(w.shareBase - s.spent) < 0.005)
        }
    }

    // §5 / H4: "By shop adds up to the same month's Money out" — the cycle, not the calendar month, and the
    // same rows: no own transfer, no foreign-currency row, refunds netted.
    @Test func shopsAddUpToMoneyOut() throws {
        let db = try Self.db()
        for offset in 0..<2 {
            let s = try #require(History.summary(db: db, offset: offset, today: Self.today))
            let shop = try #require(History.shops(db: db, offset: offset, today: Self.today))
            let rows = MerchantSpend.spending(MerchantSpend.groups(shop.period))
            #expect(abs(rows.reduce(0) { $0 + $1.spent } - s.spent) < 0.005)
            #expect(abs(shop.period.spent - s.spent) < 0.005)
            #expect(abs(shop.period.received - s.income) < 0.005)
        }
        let cur = try #require(History.shops(db: db, offset: 0, today: Self.today))
        #expect(cur.bucket.start == "2026-11-28" && cur.bucket.end == "2026-12-27")
        let names = MerchantSpend.spending(MerchantSpend.groups(cur.period)).map(\.label)
        #expect(!names.contains("Own savings") && !names.contains("Marché Central"))
        #expect(MerchantSpend.spending(MerchantSpend.groups(cur.period)).first { $0.label == "Lindenmarkt" }?.spent == 49.5)
    }

    @Test func tenNewestFirst() {
        #expect(History.firstPayments == 10)
    }
}
