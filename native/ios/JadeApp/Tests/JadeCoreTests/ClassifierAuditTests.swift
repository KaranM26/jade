import Testing
@testable import JadeCore

// 2026-10-30 adversarial audit of Classifier.classify: transfer veto, substring bleed, tie rules, narrowed heads, cash precedence.
struct ClassifierAuditTests {
    static let cases: [(String, String)] = [
        // 1 transfer veto: generic payment-method words only veto when nothing else matched
        ("Überweisung Wien Energie", "bills"), ("Überweisung A1 Telekom Austria", "bills"), ("Überweisung Zahnarzt Dr. Huber", "health"),
        ("Ueberweisung Ordination Dr Maier", "health"), ("Überweisung Hornbach Rechnung", "shopping"), ("Überweisung Netflix", "subscriptions"),
        ("Überweisung Wiener Linien Jahreskarte", "transport"), ("Dauerauftrag Wiener Wohnen", "bills"), ("Dauerauftrag McFit", "fitness"),
        ("Kontoführung Gehaltskonto", "bills"), ("Kontoführung Sparkonto Erste Bank", "bills"), ("Datenübertragung Magenta", "bills"),
        ("Überweisung an Max Mustermann", "other"), ("Umbuchung Sparkonto", "other"), ("Gehalt Oktober Bäckerei Mayerhofer GmbH", "other"),
        // 2 "danke" is a thank-you on a till slip
        ("BILLA DANKE FUER IHREN EINKAUF", "groceries"), ("SPAR Danke 1234", "groceries"), ("Cafe Danke Wien", "eating_out"),
        // 3 money back nets its category
        ("Rückerstattung Zalando", "shopping"), ("Erstattung Amazon", "shopping"),
        // 4 substring bleed
        ("Hotel Blumenhof", "travel"), ("Café Blumenstock", "eating_out"), ("Blumen Risse Innsbruck", "gifting"),
        ("Anwaltspraxis Dr. Berger", "other"), ("Steuerberaterpraxis Haas", "other"), ("Spitalgasse Kiosk", "other"),
        ("Stripe Transaction Fee", "other"), ("Foreign Transaction Fee", "other"), ("Avanti Tankstelle 22", "transport"), ("Marktamt Wien", "other"), ("Apothekergasse Kiosk", "other"),
        ("Stadtapotheke", "health"), ("Apotheke zum Mohren", "health"), ("Hospital St. Josef", "health"),
        ("Hospitality Services GmbH", "other"), ("Arztpraxis Dr. Gruber", "health"),
        // 5 vets
        ("Tierarztpraxis", "other"), ("Tierklinik", "other"), ("Tierapotheke", "other"), ("Tierarzt Dr. Berger", "other"),
        // 6 surname ties
        ("Praxis Dr. Müller", "health"), ("Dr. Müller Arzt", "health"), ("Café Müller Wien", "eating_out"),
        ("Müller Drogerie", "household"), ("MÜLLER WIEN SCS", "household"),
        // 7 narrowed heads
        ("Kegelbahn Huber", "other"), ("Bowlingbahn Prater", "other"), ("Wiener Straßenbahn", "transport"), ("Kreativwerkstatt Wien", "other"),
        ("Autowerkstatt Kral", "transport"), ("PVA Pension Oktober 2026", "other"), ("Betriebspension", "other"),
        ("Frühstückspension Edelweiß", "travel"), ("Betreuungseinrichtung Kindergarten Wien", "other"), ("Skimiete Intersport", "shopping"),
        ("Kostümmiete", "other"), ("Wohnungsmiete November", "bills"), ("Miete Oktober", "bills"), ("Skimiete", "other"),
        ("Bahnhofstraße Kiosk", "other"), ("Linz AG Linien", "transport"), ("Uber Eats", "eating_out"),
        ("Überweisung an Max Mustermann Pizzaabend", "other"), ("Überweisung Mama Lebensmittel Einkauf bezahlt", "other"),
        ("Geburtstag Blumen Überweisung Schwester Katrin", "other"), ("Kontoübertrag eigenes Konto Haushaltsbudget", "other"),
        ("Lohn Entgelt 10/2026 Café Kratochwil OG", "other"), ("Apple Pay AVANTI 0771 ST PÖLTEN", "transport"),
        ("Gutschrift Retoure Rückerstattung Apotheke", "health"),
        // round 5
        ("Apotheker Mag. Huber", "health"), ("Seilbahn Rax", "travel"), ("Obstruktion GmbH", "other"), ("Pension Blumenau", "other"),
        ("Blumenthal GmbH", "other"), ("Obst Gemüse Naschmarkt", "groceries"), ("Anteilnahme Blumen Huber", "gifting"),
        ("Sport Eybl", "shopping"), ("Entgelt Gehaltskonto Raiffeisen", "bills"), ("Gehalt Oktober Bäckerei Mayerhofer GmbH", "other"),
        // 8 cash beats local keywords and heads
        ("Geldautomat Flughafen Wien", "cash"), ("Bargeldbehebung Hotel Imperial", "cash"),
    ]

    @Test func audit() {
        let c = Classifier()
        var bad: [String] = []
        // D-founder-24: a keyword `bills` is split into the standard bill categories
        for (m, w) in Self.cases { let want = Categories.refined(w, merchant: m); let got = c.classify(m); if got != want { bad.append("\(m): want \(want), got \(got)") } }
        #expect(bad.isEmpty, "\(bad.joined(separator: "\n"))")
    }
}
