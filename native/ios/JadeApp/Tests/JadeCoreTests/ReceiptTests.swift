import Testing
import Foundation
@testable import JadeCore

// B5. Under test: Receipt.read matches the web's parseReceipt on every receipt in
// receipt_vectors.json (the real JS, "today" pinned), except where the native port
// fixes a web bug, and those fixes are pinned here on their own.

struct ReceiptTests {
    struct V: Decodable {
        struct R: Decodable { let name: String; let text: String; let date: String; let merchant: String; let amount: Double? }
        let today: String; let receipts: [R]
    }
    static let v: V = {
        let url = Bundle.module.url(forResource: "receipt_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(V.self, from: Data(contentsOf: url))
    }()
    /// The web's wrong answers the native port deliberately does not reproduce.
    static let fixed: [String: (date: String?, merchant: String?, amount: Double?)] = [
        "noTotalWord": ("2026-10-19", "Cafe", nil),   // web: 2019-10-26, "Cafe "
        "bigNumbers": (nil, nil, 12345.67),            // web: 2345.67
    ]

    @Test("matches the web's parseReceipt on every receipt, bar the pinned fixes")
    func vectors() {
        let today = CalendarDay(iso: Self.v.today)!
        #expect(Self.v.receipts.count >= 10)
        for r in Self.v.receipts {
            let got = Receipt.read(r.text, today: today), fix = Self.fixed[r.name]
            #expect(got.date == (fix?.date ?? r.date), "\(r.name)")
            #expect(got.merchant == (fix?.merchant ?? r.merchant), "\(r.name)")
            #expect(got.amount == (fix?.amount ?? r.amount), "\(r.name)")
        }
    }

    @Test("a thousands-separated total is read whole, and the larger total line wins")
    func thousands() {
        let r = Receipt.read("Elektro Markt\nTV 1.234,56\nSumme 1.234,56\nGegeben 1.300,00", today: CalendarDay(year: 2026, month: 10, day: 22))
        #expect(r.amount == 1234.56)
    }
}
