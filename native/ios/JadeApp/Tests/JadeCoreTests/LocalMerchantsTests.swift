import Testing
import Foundation
@testable import JadeCore

// Classifier.localMap (Karan, 2026-10-29: "I had to recategorise almost everything by hand"). Bank lines in the
// shapes Austrian and German statements use, each with the category a person would pick, and traps that must
// NOT match. `report` prints the web map alone against web + local, the before/after for these lines.
struct LocalMerchantsTests {
    static let lines: [(String, String)] = [
        ("BILLA DANKT 1234 WIEN 1050", "groceries"), ("SPAR DANKT 5521", "groceries"), ("HOFER DANKT 0815", "groceries"),
        ("UNIMARKT 2231 LINZ", "groceries"), ("MPREIS FIL 112 INNSBRUCK", "groceries"), ("ADEG KAUFMANN GMBH", "groceries"),
        ("EUROSPAR 4411", "groceries"), ("DENNS BIOMARKT WIEN", "groceries"), ("Gurkerl.at", "groceries"),
        ("KAUFLAND 0123 MUENCHEN", "groceries"), ("EDEKA CENTER", "groceries"),
        ("STARBUCKS 4471 WIEN", "eating_out"), ("MCDONALDS 233", "eating_out"), ("BURGER KING 6611", "eating_out"),
        ("Foodora Austria GmbH", "eating_out"), ("MJAM GMBH", "eating_out"), ("UBER *EATS", "eating_out"),
        ("STROECK BROT 12", "eating_out"), ("Cafe Landtmann", "eating_out"), ("Café Sperl", "eating_out"),
        ("PIZZERIA DA MARIO", "eating_out"), ("NORDSEE 044", "eating_out"), ("Wirtshaus zum Hirschen", "eating_out"),
        ("WIEN ENERGIE GMBH", "bills"), ("Wiener Netze GmbH", "bills"), ("EVN ENERGIEVERTRIEB", "bills"),
        ("A1 Telekom Austria AG", "bills"), ("Magenta Telekom", "bills"), ("Hutchison Drei Austria GmbH", "bills"),
        ("SPUSU MOBILFUNK", "bills"), ("GIS Gebuehren Info Service", "bills"), ("UNIQA Oesterreich Versicherungen", "bills"),
        ("Wiener Staedtische Versicherung", "bills"), ("Generali Versicherung AG", "bills"), ("ALLIANZ ELEMENTAR", "bills"),
        ("Miete Oktober Top 12", "bills"), ("Hausverwaltung Mueller", "bills"), ("Kontoführung 3. Quartal", "bills"),
        ("Sozialversicherung der Selbstaendigen", "bills"), ("OEGK Beitrag", "bills"),
        ("APOTHEKE ZUM ROTEN KREBS", "health"), ("Shop-Apotheke", "health"), ("Dr. Huber Zahnarzt", "health"),
        ("Ordination Dr Gruber", "health"), ("FIELMANN 112", "health"), ("Physio Wien Mitte", "health"),
        ("WIENER LINIEN GMBH", "transport"), ("WIENMOBIL", "transport"), ("UBER *TRIP", "transport"),
        ("BOLT.EU/O/2210", "transport"), ("Taxi 40100", "transport"), ("OMV 2501 WIEN", "transport"),
        ("BP 4411 TANKSTELLE", "transport"), ("SHELL 1234", "transport"), ("JET TANKSTELLE 22", "transport"),
        ("WIPARK GARAGE OPERNRING", "transport"), ("ASFINAG VIGNETTE", "transport"), ("OEAMTC MITGLIEDSBEITRAG", "transport"),
        ("LIME*RIDE", "transport"), ("Handyparken Wien", "transport"),
        ("OEBB PERSONENVERKEHR AG", "travel"), ("Austrian Airlines", "travel"), ("HOTEL SACHER", "travel"), ("SIXT GMBH", "travel"),
        ("MEDIAMARKT 512", "shopping"), ("SATURN WIEN MITTE", "shopping"), ("ZALANDO SE", "shopping"), ("XXXLUTZ", "shopping"),
        ("HORNBACH BAUMARKT", "shopping"), ("THALIA 044", "shopping"), ("TEMU.COM", "shopping"),
        ("YOUTUBE PREMIUM", "subscriptions"), ("MICROSOFT*365", "subscriptions"), ("AUDIBLE GMBH", "subscriptions"),
        ("McFIT GmbH", "fitness"), ("JOHN HARRIS FITNESS", "fitness"), ("Urban Sports Club", "fitness"),
        ("DM DROGERIE 0512", "household"), ("BIPA 221", "household"),
    ]
    /// Look-alikes that must stay where the web left them (other, or a transfer the AI decides).
    static let traps: [String] = [
        "Netto-Betrag Gehalt", "Raiffeisenbank Wien registrierte Genossenschaft", "Zahlungsavis 2210", "Tierarzt Dr. Weber",
        "Zurich Airport Duty Free", "Sparkasse Ueberweisung", "Mietwagen Rueckzahlung Anna", "Umbuchung Sparkonto",
        "Fressnapf Tierbedarf", "Aktion Rabatt Gutschrift",
    ]

    @Test func everyLineLandsWhereAPersonWouldPutIt() {
        let c = Classifier(merchantRules: [], customCategories: [])
        for (m, want) in Self.lines { #expect(c.classify(m) == Categories.refined(want, merchant: m), "\(m)") }   // D-founder-24 bills split
    }

    @Test func theLookAlikesDoNotMatch() {
        let c = Classifier(merchantRules: [], customCategories: [])
        for m in Self.traps { #expect(c.classify(m) == "other", "\(m)") }
    }

    @Test func report() {
        let c = Classifier(merchantRules: [], customCategories: [])
        func webOnly(_ m: String) -> String {
            let l = m.lowercased()
            for e in Classifier.keywordMap where e.keywords.contains(where: { Classifier.keywordMatch(l, $0) }) { return e.key }
            return Classifier.isCashWithdrawal(l) ? "cash" : "other"
        }
        let before = Self.lines.filter { webOnly($0.0) == $0.1 }.count, after = Self.lines.filter { c.classify($0.0) == $0.1 }.count
        print("LOCALMAP right before \(before)/\(Self.lines.count), after \(after)/\(Self.lines.count); in Other before \(Self.lines.filter { webOnly($0.0) == "other" }.count), after \(Self.lines.filter { c.classify($0.0) == "other" }.count)")
        for (m, want) in Self.lines where c.classify(m) != want { print("LOCALMAP miss: \(m) → \(c.classify(m)), want \(want)") }
    }
}
