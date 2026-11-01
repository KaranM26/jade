import Testing
import Foundation
@testable import JadeCore

// 2026-10-30: a year's bank sync classifies thousands of lines; classify() must stay in the microseconds.
struct ClassifierPerformanceTests {
    static let base = ["BILLA DANKT 1234 WIEN", "Überweisung Wien Energie", "Café Müller Wien", "Praxis Dr. Müller", "Hotel Blumenhof", "SPAR Danke",
        "Uber Eats", "Netflix.com", "Apple Pay AVANTI 0771 ST PÖLTEN", "Geldautomat Flughafen Wien", "Gehalt Oktober Bäckerei Mayerhofer GmbH",
        "Dauerauftrag McFit", "Amazon EU SARL", "Tierarztpraxis Dr. Berger", "Stadtapotheke", "Wiener Linien Jahreskarte", "Hornbach Baumarkt",
        "Kontoführung Gehaltskonto", "Zahnarzt Dr. Huber", "OMV 2501 WIEN", "Starbucks 4471", "Miete Oktober Top 12", "Foreign Transaction Fee",
        "Max Mustermann", "Rückerstattung Zalando", "A1 Telekom Austria AG", "Spotify AB", "IKEA Vösendorf", "dm drogerie markt", "Kegelbahn Huber",
        "Heuriger Zum Wohl", "Yogastudio Lotus", "Radiologiezentrum Wien", "Lieferando", "Booking.com Hotel", "Bolt.eu", "Steam Games", "Tipico",
        "Blumen Risse Innsbruck", "Pension Eder", "Wiener Straßenbahn", "Kreativwerkstatt Wien", "Foodora", "Unknown Shop 12", "ÖBB Ticket Shop",
        "Lidl Österreich", "Hofer KG", "Müller Drogerie", "Praxis Dr. Gruber", "Intersport Eybl"]

    @Test func fiveThousandLinesAreFast() {
        let rules = (0..<50).map { Classifier.MerchantRule(key: "learned merchant \($0)", category: "shopping") }
        let c = Classifier(merchantRules: rules, customCategories: [.init(key: "pets", keywords: ["futterhaus", "fressnapf"]), .init(key: "kids", keywords: ["spielplatz"])])
        let lines = (0..<5000).map { "\(Self.base[$0 % Self.base.count]) \($0)" }
        let t = Date()
        var n = 0
        for m in lines where c.classify(m) == "other" { n += 1 }
        let ms = Date().timeIntervalSince(t) * 1000
        print("PERF classify x5000: \(Int(ms)) ms (\(n) other)")
        #expect(ms < 1500, "5,000 classify calls took \(Int(ms)) ms")
    }
}
