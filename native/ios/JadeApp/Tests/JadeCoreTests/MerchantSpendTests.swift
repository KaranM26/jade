import Testing
import Foundation
@testable import JadeCore

// The gate for History → By merchant: spellings fold into one shop, look-alikes do not,
// and a month's groups add up to exactly what the month's chart bar and period sheet say.
struct MerchantSpendTests {
    static func tx(_ d: String, _ a: Double, _ m: String, excluded: Bool? = nil, kind: String? = nil) -> Transaction {
        var t = try! JSONDecoder().decode(Transaction.self, from: Data(#"{"id":"\#(UUID().uuidString)","date":"\#(d)","amount":\#(a),"category":"other","merchant":"x"}"#.utf8))
        t.merchant = m; t.excluded = excluded; t.kind = kind
        return t
    }
    static func inc(_ d: String, _ a: Double, _ l: String?, excluded: Bool? = nil) -> IncomeEntry {
        var e = try! JSONDecoder().decode(IncomeEntry.self, from: Data(#"{"id":"\#(UUID().uuidString)","date":"\#(d)","amount":\#(a)}"#.utf8))
        e.label = l; e.excluded = excluded
        return e
    }
    static let oct = MerchantSpend.month(year: 2026, month: 10)

    @Test(arguments: [
        ("AMAZON EU SARL", "Amazon"), ("Amazon.de Marketplace", "Amazon"), ("AMZN Mktp DE*2K4", "Amazon"), ("PAYPAL *AMAZON", "Amazon"),
        ("IKEA Wien Nord", "IKEA"), ("IKEA FOOD 1234", "IKEA"),
        ("McDonald's 1120", "McDonald's"), ("MC DONALDS WIEN", "McDonald's"), ("MCDONALDS", "McDonald's"),
        ("WIENMOBIL", "Wien Mobil"), ("Wien Mobil App", "Wien Mobil"), ("WIENER LINIEN GMBH", "Wien Mobil"),
        ("BILLA DANKT 1234 WIEN", "BILLA"), ("BILLA PLUS 5678", "BILLA"),
        ("SPAR 1234", "SPAR"), ("INTERSPAR WIEN", "SPAR"), ("OBB TICKET", "ÖBB"), ("ÖBB Personenverkehr", "ÖBB"),
    ] as [(String, String)])
    func spellingsFoldIntoTheBrand(raw: String, brand: String) {
        #expect(MerchantSpend.identity(raw).label == brand)
    }

    @Test(arguments: ["Sparkasse Wien", "Billabong Store", "Risotto Bar", "Wiener Stadtwerke", "Ikeda Sushi"])
    func lookAlikesStayThemselves(raw: String) {
        #expect(MerchantSpend.identity(raw).label == raw)
    }

    @Test func aShopWithoutABrandFoldsItsNoise() {
        let a = MerchantSpend.identity("CAFE KAFKA 1070 WIEN"), b = MerchantSpend.identity("Cafe Kafka Wien"), c = MerchantSpend.identity("Cafe Kafka GmbH")
        #expect(a.key == "cafe kafka" && b.key == a.key && c.key == a.key)
        #expect(MerchantSpend.identity("Stadt Wien").key == "stadt wien")   // the city IS the name
        #expect(MerchantSpend.identity("Reisebüro (1200.00 INR)").key == "reisebüro")   // FX's marker is not a name
        #expect(MerchantSpend.identity("").key == "unknown")
    }

    @Test func groupsAddUpToTheMonth() {
        let txs = [Self.tx("2026-10-01", 40, "AMAZON EU"), Self.tx("2026-10-31", 60, "AMZN Mktp"), Self.tx("2026-10-15", 20, "IKEA"),
                   Self.tx("2026-10-16", -15, "Amazon.de", kind: "refund"),
                   Self.tx("2026-10-20", 500, "My Savings", excluded: true),      // not counted
                   Self.tx("2026-09-30", 99, "AMAZON"), Self.tx("2026-11-01", 99, "AMAZON")]   // other months
        let incs = [Self.inc("2026-10-25", 3000, "ACME GmbH"), Self.inc("2026-10-02", 100, "Acme"), Self.inc("2026-10-03", 700, "Own account", excluded: true)]
        let p = HistoryCharts.period(Self.oct, transactions: txs, incomes: incs)
        let g = MerchantSpend.groups(p)
        #expect(g.reduce(0) { $0 + $1.spent } == p.spent && p.spent == 105)
        #expect(g.reduce(0) { $0 + $1.received } == p.received && p.received == 3100)
        let amazon = g.first { $0.label == "Amazon" }!
        #expect(amazon.spent == 85 && amazon.count == 3 && amazon.received == 0)
        #expect(g.first { $0.key == "acme" }?.received == 3100)
        #expect(!g.contains { $0.label == "My Savings" || $0.label == "Own account" })
        // spending order, biggest first, and its rows are exactly that shop's
        #expect(MerchantSpend.spending(g).map(\.label) == ["Amazon", "IKEA"])
        #expect(MerchantSpend.income(g).map(\.key) == ["acme"])
        let rows = MerchantSpend.rows(of: amazon.key, in: p)
        #expect(rows.expenses.count == 3 && rows.spent == 85 && rows.incomes.isEmpty)
    }

    @Test func aSplitReceiptIsOneVisit() throws {
        var a = Self.tx("2026-10-05", 10, "BILLA"), b = Self.tx("2026-10-05", 5, "BILLA")
        a.receiptID = "r1"; b.receiptID = "r1"
        let g = MerchantSpend.groups(HistoryCharts.period(Self.oct, transactions: [a, b], incomes: []))
        #expect(g.count == 1 && g[0].count == 1 && g[0].spent == 15)
    }

    @Test func aMerchantThatOnlyRefundedStaysOnTheSpendingSide() {
        let g = MerchantSpend.groups(HistoryCharts.period(Self.oct, transactions: [Self.tx("2026-10-05", 30, "IKEA"), Self.tx("2026-10-06", -10, "Zalando", kind: "refund")], incomes: []))
        #expect(MerchantSpend.spending(g).map(\.spent) == [30, -10])
    }

    @Test func monthsRunFromTheFirstRowToToday() {
        let today = CalendarDay(year: 2026, month: 10, day: 30)
        let m = MerchantSpend.months(transactions: [Self.tx("2025-11-20", 1, "x")], incomes: [Self.inc("2026-08-01", 1, "y")], today: today)
        #expect(m.count == 12 && m.first?.start == "2026-10-01" && m.first?.end == "2026-10-31" && m.last?.start == "2025-11-01")
        #expect(MerchantSpend.months(transactions: [], incomes: [], today: today).map(\.start) == ["2026-10-01"])
        // a row dated in the future does not add a month to page back from
        #expect(MerchantSpend.months(transactions: [Self.tx("2027-01-01", 1, "x")], incomes: [], today: today).map(\.start) == ["2026-10-01"])
    }
}
