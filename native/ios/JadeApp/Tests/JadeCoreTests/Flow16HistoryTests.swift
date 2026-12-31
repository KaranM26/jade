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

    // H1 + 2026-12-31 (Karan): someone who never rearranged History gets the picker, the chart, the month's
    // figures, the payments, then "More charts".
    @Test func newDefaultOrder() {
        #expect(HistoryCards.standard.visible == [.cycle, .whereItGoes, .transactions, .incomeVsSpending, .overTime, .compare, .byMerchant])
        #expect(HistoryCards(json: nil).settled == .standard)
        #expect(HistoryCards.standard.settled == .standard)
        #expect(HistoryCardKey.slots(HistoryCards.standard.visible, nothingSpent: false)
                == [.picker, .card(.whereItGoes), .figures, .card(.transactions), .moreCharts([.incomeVsSpending, .overTime, .compare, .byMerchant])])
    }

    // "If there is nothing spent yet, the figures should not sit under an empty chart."
    @Test func nothingSpentPutsFiguresFirst() {
        #expect(HistoryCardKey.slots(HistoryCards.standard.visible, nothingSpent: true)
                == [.picker, .figures, .card(.whereItGoes), .card(.transactions), .moreCharts([.incomeVsSpending, .overTime, .compare, .byMerchant])])
    }

    // Karan's case: the default saved before Flow 16 put the charts first. It now reads as the new default.
    @Test func oldSavedDefaultBecomesNew() throws {
        let old = Data(#"{"order":["overTime","incomeVsSpending","compare","cycle","whereItGoes","byMerchant","transactions"],"off":[]}"#.utf8)
        let c = HistoryCards(json: old)
        #expect(c.order == HistoryCardKey.oldDefault)          // read as saved...
        #expect(c.settled == .standard)                        // ...and settled to the new default
        let hidden = HistoryCards(json: Data(#"{"order":["overTime","incomeVsSpending","compare","cycle","whereItGoes","byMerchant","transactions"],"off":["compare"]}"#.utf8)).settled
        #expect(hidden.order == HistoryCardKey.allCases && hidden.visible == [.cycle, .whereItGoes, .transactions, .incomeVsSpending, .overTime, .byMerchant])
        #expect(HistoryCardKey.slots(hidden.visible, nothingSpent: false).first == .picker)
        #expect(HistoryCardKey.slots(hidden.visible, nothingSpent: false).last == .moreCharts([.incomeVsSpending, .overTime, .byMerchant]))
    }

    // A saved order of its own keeps its order and hidden sections; only the charts move to the end.
    @Test func savedCustomOrderKeepsItsOrder() throws {
        let saved = Data(#"{"order":["transactions","overTime","cycle","byMerchant","whereItGoes","compare","incomeVsSpending"],"off":["compare"]}"#.utf8)
        let c = HistoryCards(json: saved).settled
        #expect(c.order == [.transactions, .cycle, .whereItGoes, .overTime, .byMerchant, .compare, .incomeVsSpending])
        #expect(c.visible == [.transactions, .cycle, .whereItGoes, .overTime, .byMerchant, .incomeVsSpending])
        #expect(!c.isOn(.compare))
        #expect(HistoryCardKey.slots(c.visible, nothingSpent: false)
                == [.card(.transactions), .picker, .card(.whereItGoes), .figures, .moreCharts([.overTime, .byMerchant, .incomeVsSpending])])
        // payments between the picker and the chart: the figures stay with the picker
        let apart = HistoryCards(order: [.cycle, .transactions, .whereItGoes], off: []).settled
        #expect(Array(HistoryCardKey.slots(apart.visible, nothingSpent: false).prefix(4)) == [.picker, .figures, .card(.transactions), .card(.whereItGoes)])
        // settling twice changes nothing, and what is saved reads back the same
        #expect(c.settled == c)
        #expect(HistoryCards(json: try JSONEncoder().encode(c)).settled == c)
    }

    // Hidden sections stay hidden: no chart, no picker (the figures go with it), or no charts at all.
    @Test func hiddenSectionsStayHidden() {
        func slots(off: [HistoryCardKey]) -> [HistorySlot] {
            HistoryCardKey.slots(HistoryCards(order: HistoryCardKey.allCases, off: off).settled.visible, nothingSpent: false)
        }
        #expect(slots(off: [.whereItGoes]) == [.picker, .figures, .card(.transactions), .moreCharts([.incomeVsSpending, .overTime, .compare, .byMerchant])])
        #expect(slots(off: [.cycle]) == [.card(.whereItGoes), .card(.transactions), .moreCharts([.incomeVsSpending, .overTime, .compare, .byMerchant])])
        #expect(slots(off: [.incomeVsSpending, .overTime, .compare, .byMerchant]) == [.picker, .card(.whereItGoes), .figures, .card(.transactions)])
        #expect(slots(off: HistoryCardKey.allCases) == [])
    }

    // Raw values are what is on disk: they never change.
    @Test func rawValuesUnchanged() {
        #expect(HistoryCardKey.allCases.map(\.rawValue) == ["cycle", "whereItGoes", "transactions", "incomeVsSpending", "overTime", "compare", "byMerchant"])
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
