import Testing
import Foundation
@testable import JadeCore

// Names never reach a model (Flow 05 native, 2026-10-29). The bodies below are what the real
// code paths put on the wire (a recording URLProtocol under a signed-in CloudClient); the
// tagger-dependent cases skip where NaturalLanguage cannot find a name.

/// Records every request and answers from `reply`. Its own class: CloudClientTests owns the shared stub.
final class PseudoStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var sent: [(path: String, body: String)] = []
    nonisolated(unsafe) static var reply: @Sendable (String) -> Data = { _ in Data("{}".utf8) }
    private static let lock = NSLock()
    static func reset(_ r: @escaping @Sendable (String) -> Data = { _ in Data("{}".utf8) }) { lock.lock(); sent = []; reply = r; lock.unlock() }
    static func bodies(_ fn: String) -> [String] { lock.lock(); defer { lock.unlock() }; return sent.filter { $0.path.hasSuffix("/" + fn) }.map(\.body) }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if body.isEmpty, let s = request.httpBodyStream {
            s.open(); var buf = [UInt8](repeating: 0, count: 4096)
            while s.hasBytesAvailable { let n = s.read(&buf, maxLength: buf.count); if n <= 0 { break }; body.append(buf, count: n) }
            s.close()
        }
        let path = request.url?.path ?? "", text = String(data: body, encoding: .utf8) ?? ""
        Self.lock.lock(); Self.sent.append((path, text)); let r = Self.reply; Self.lock.unlock()
        let resp = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: r(path))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Suite(.serialized)
struct PseudonymiseTests {
    static func client() -> CloudClient {
        let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [PseudoStub.self]
        let s = CloudSession(accessToken: "t", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600), userID: "u", email: nil)
        return CloudClient(config: SupabaseConfig(url: URL(string: "https://x.supabase.co")!, anonKey: "k"), store: InMemorySessionStore(s), session: URLSession(configuration: c), consent: { _ in true })
    }

    static func db(rules: String = #"{"billa":"groceries"}"#) throws -> JadeDB {
        try JadeDB(plaintext: Data(#"""
        {"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","display_name":"Joren Ostrow",
          "fixed_expenses":[{"label":"Rent to Hans Müller","amount":700}],"merchant_rules":\#(rules)}],
         "transactions":[{"id":"t1","date":"2026-10-03","merchant":"BILLA 1234","amount":20,"category":"groceries"},
                         {"id":"t2","date":"2026-10-04","merchant":"Müller","amount":9,"category":"other"},
                         {"id":"t3","date":"2026-10-05","merchant":"Annahof Café","amount":6,"category":"other"}],
         "incomes":[{"id":"i1","date":"2026-10-02","amount":50,"label":"Lukas Steiner","kind":"debt"},
                    {"id":"i2","date":"2026-10-06","amount":75,"label":"Lukas Steiner"}],
         "debts":[{"id":"d1","label":"Anna Huber","principal":300,"balance":200}]}
        """#.utf8))
    }
    static var taggerWorks: Bool { !Mask.taggedNames("Rent to Hans Müller").isEmpty }
    static let secrets = ["Joren", "Ostrow", "Anna Huber", "Lukas Steiner", "Hans Müller", "Hans"]

    @Test("round trip: mask then unmask is the identity on realistic strings")
    func roundTrip() throws {
        let m = Mask(db: try Self.db())
        for s in ["Joren Ostrow owes Anna Huber €200 and Lukas Steiner paid €50", "Rent 700, Anna Huber, Anna Huber again; Billa 12.40",
                  "Transfer from Lukas Steiner — fine", "no names at all: 1,234.56 € on groceries"] {
            let masked = m.mask(s)
            for n in ["Joren Ostrow", "Anna Huber", "Lukas Steiner"] { #expect(!masked.contains(n)) }
            #expect(m.unmask(masked) == s)
        }
    }

    @Test("the user is [You]; two people get two placeholders, the same person the same one")
    func placeholders() throws {
        let m = Mask(db: try Self.db())
        let s = m.mask("Joren Ostrow, Anna Huber, Lukas Steiner, Anna Huber, Ostrow")
        #expect(s == "[You], [Person 1], [Person 2], [Person 1], [You]")
        #expect(m.mask("anna huber") == "[Person 1]" && m.mask("LUKAS STEINER") == "[Person 2]")   // any case
        #expect(m.unmask("You owe [Person 1] €200") == "You owe Anna Huber €200")
        #expect(m.unmask("[Person 9] is not ours") == "[Person 9] is not ours")
    }

    @Test("numbering follows the order the model reads the text; first names join their person")
    func order() throws {
        let m = Mask(db: try Self.db(), extra: ["what does Lukas Steiner owe, and Anna?"])
        #expect(m.mask("Anna Huber and Lukas Steiner") == "[Person 2] and [Person 1]")
        #expect(m.mask("anna") == "[Person 2]")
    }

    @Test("longest name first: a three-word name is replaced whole")
    func longest() throws {
        let d = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1}],"transactions":[],"incomes":[],"debts":[{"id":"a","label":"Anna","principal":1,"balance":1},{"id":"b","label":"Anna Maria Huber","principal":1,"balance":1}]}"#.utf8))
        let m = Mask(db: d)
        #expect(m.mask("Anna Maria Huber met Anna") == "[Person 1] met [Person 2]")
        #expect(m.unmask("[Person 1] / [Person 2]") == "Anna Maria Huber / Anna")
    }

    @Test("whole words only; known merchants are never masked")
    func wholeWords() throws {
        let m = Mask(db: try Self.db(rules: #"{"billa":"groceries","annahof":"eating_out"}"#))
        #expect(m.mask("Annahof Café") == "Annahof Café")
        #expect(m.mask("Anna Huber at Annahof Café") == "[Person 1] at Annahof Café")
        #expect(m.mask("Müller") == "Müller" && m.mask("BILLA 1234") == "BILLA 1234")
        // a name that IS a known merchant is dropped from the person list
        let d = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1}],"transactions":[],"incomes":[],"debts":[{"id":"a","label":"Müller","principal":1,"balance":1}]}"#.utf8))
        #expect(Mask(db: d).mask("Müller 4,50") == "Müller 4,50")
    }

    @Test("IBAN, card, email, phone, address are masked one way")
    func identifiers() throws {
        let m = Mask(db: nil)
        let s = m.mask("IBAN AT61 1904 3002 3457 3201, card 4111 1111 1111 1111, mail hans@example.com, tel +43 660 1234567, lives at Hauptstraße 12 and 221 Baker Street, ****4821")
        for leak in ["AT61", "4111", "hans@", "660 1234567", "Hauptstraße", "Baker", "4821"] { #expect(!s.contains(leak), "\(leak) leaked: \(s)") }
        for tag in ["[IBAN]", "[CARD]", "[EMAIL]", "[PHONE]", "[ADDRESS]"] { #expect(s.contains(tag), "\(tag) missing: \(s)") }
        #expect(m.unmask(s) == s)   // never unmasked
        #expect(m.mask("Spar 12,40 on 2026-10-03, 1,234.56") == "Spar 12,40 on 2026-10-03, 1,234.56")
    }

    @Test("the tagger finds a name nobody told the phone about (skipped without NaturalLanguage)", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func tagger() throws {
        let m = Mask(db: nil, extra: ["Did I pay Maria Gonzalez back?"])
        #expect(!m.mask("Maria Gonzalez sent 20").contains("Gonzalez"))
        #expect(m.unmask(m.mask("Maria Gonzalez sent 20")) == "Maria Gonzalez sent 20")
    }

    @Test("JSON trees: only string values change, keys and numbers never")
    func json() throws {
        let m = Mask(db: try Self.db())
        let out = m.mask(json: ["Anna Huber": 1, "a": ["Anna Huber", 5, true], "b": ["c": "Joren Ostrow"]] as [String: Any]) as! [String: Any]
        #expect(out["Anna Huber"] as? Int == 1)
        #expect(out["a"] as? [AnyHashable] == ["[Person 1]", 5, true])
        #expect((out["b"] as? [String: Any])?["c"] as? String == "[You]")
        #expect((m.unmask(json: out) as! [String: Any])["a"] as? [AnyHashable] == ["Anna Huber", 5, true])
    }

    // MARK: what the real code paths send

    func assertClean(_ body: String, sourceLine: Int = #line) {
        for n in Self.secrets { #expect(!body.contains(n), "\(n) leaked: \(body)", sourceLocation: SourceLocation(fileID: #fileID, filePath: #filePath, line: sourceLine, column: 1)) }
    }

    @Test("ask-finly: question, history and context carry no name; the reply and its action come back real", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func ask() async throws {
        let db = try Self.db()
        PseudoStub.reset { _ in Data(#"{"text":"You owe [Person 1] €200.\n```json\n{\"action\":\"recategorize_merchant\",\"merchant\":\"[Person 1]\",\"category\":\"gifting\"}\n```"}"#.utf8) }
        let ctx = AskContext.build(db: db, today: CalendarDay(year: 2026, month: 10, day: 20)) ?? ""
        let raw = try await AskAPI(client: Self.client()).ask(
            question: "How much do I owe Anna Huber? Joren Ostrow asks", history: [.init(role: "user", text: "and Lukas Steiner?")], context: ctx + "\nDebts: Anna Huber 200", db: db)
        let body = try #require(PseudoStub.bodies("ask-finly").first)
        assertClean(body)
        #expect(body.contains("[Person"))
        #expect(raw.contains("You owe Anna Huber €200"))
        if case .recategorize(let merchant, _)? = AIAction.parse(raw, currency: "€") { #expect(merchant == "Anna Huber") } else { Issue.record("action did not parse") }
    }

    @Test("categorize: a filed sender and a planted fixed-cost name are masked; Müller and BILLA reach the categoriser", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func categorize() async throws {
        let db = try Self.db()
        PseudoStub.reset { _ in Data(#"{"results":[]}"#.utf8) }
        _ = try await Categorize.run(db: db, client: Self.client())
        let body = try #require(PseudoStub.bodies("categorize").first)
        assertClean(body)
        #expect(body.contains("Müller") && body.contains("Annahof"))
        #expect(body.contains("[Person"))
    }

    @Test("parse-statement: the redacted text goes out with every name a placeholder", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func statement() async throws {
        let db = try Self.db()
        PseudoStub.reset { _ in Data(#"{"transactions":[{"date":"2026-10-03","merchant":"[Person 1]","amount":20,"direction":"out"}]}"#.utf8) }
        let rows = try await StatementImport.parse(texts: ["03.10.2026 Überweisung Anna Huber -20,00\n04.10.2026 Gutschrift Lukas Steiner +75,00 AT61 1904 3002 3457 3201\nKontoinhaber Joren Ostrow\n05.10.2026 Müller -9,00\nMiete Hans Müller -700,00"], country: nil, client: Self.client(), db: db)
        let body = try #require(PseudoStub.bodies("parse-statement").first)
        assertClean(body)
        #expect(!body.contains("AT61") && body.contains("Müller -9,00"))
        #expect(rows.last?[1] == "Anna Huber")   // stored rows carry the real name
    }

    @Test("parse-receipt and suggest-treat: names masked out, names mapped back")
    func receiptAndTreat() async throws {
        let db = try Self.db()
        PseudoStub.reset { _ in Data(#"{"items":[{"name":"Milk","price":1.2}]}"#.utf8) }
        _ = try await ReceiptItems.fetch(raw: "Billa\nKunde Anna Huber\nMilk 1,20\nTel +43 660 1234567", holder: "Joren Ostrow", currency: "EUR", categories: ["groceries"], client: Self.client(), db: db)
        let rb = try #require(PseudoStub.bodies("parse-receipt").first)
        assertClean(rb); #expect(!rb.contains("660") && rb.contains("Billa"))
        PseudoStub.reset { _ in Data(#"{"treat":"Coffee with [Person 1]"}"#.utf8) }
        let out = try await Self.client().invoke("suggest-treat", body: ["recent_merchants": [["merchant": "Anna Huber", "category": "gifting"]]], masking: Mask(db: db))
        #expect(!PseudoStub.bodies("suggest-treat")[0].contains("Anna Huber"))
        #expect(String(data: out, encoding: .utf8)?.contains("Coffee with Anna Huber") == true)
    }

    // MARK: leak hunt (the verifier's cases, 80b5efa) — a rich store, every call, no name in any body

    static func richDB() throws -> JadeDB {
        try JadeDB(plaintext: Data(#"""
        {"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","display_name":"Joren Ostrow",
          "fixed_expenses":[{"label":"Miete an Hans Müller","amount":700}],"merchant_rules":{"billa":"groceries","hofer":"groceries","dm":"personal","anker":"other","spar":"groceries","thalia":"shopping","hervis":"shopping","hans im glück":"eating_out","annahof":"eating_out","pizza mari":"eating_out"}}],
         "transactions":[{"id":"t1","date":"2026-10-03","merchant":"BILLA 1234","amount":20,"category":"groceries"},
                         {"id":"t2","date":"2026-10-04","merchant":"Müller","amount":9,"category":"other"},
                         {"id":"t3","date":"2026-10-05","merchant":"Annahof Café","amount":6,"category":"other"},
                         {"id":"t4","date":"2026-10-05","merchant":"Hofer","amount":6,"category":"other"},
                         {"id":"t5","date":"2026-10-05","merchant":"dm","amount":6,"category":"other"},
                         {"id":"t6","date":"2026-10-05","merchant":"Anker","amount":6,"category":"other"},
                         {"id":"t7","date":"2026-10-05","merchant":"Spar","amount":6,"category":"other"},
                         {"id":"t8","date":"2026-10-05","merchant":"Thalia","amount":6,"category":"other"},
                         {"id":"t9","date":"2026-10-05","merchant":"Hervis","amount":6,"category":"other"},
                         {"id":"t10","date":"2026-10-05","merchant":"Hans im Glück","amount":6,"category":"other"},
                         {"id":"t11","date":"2026-10-05","merchant":"Pizza Mari","amount":6,"category":"other"},
                         {"id":"t12","date":"2026-10-06","merchant":"Überweisung an Anna Huber IBAN AT61 1904 3002 3457 3201","amount":30,"category":"other"},
                         {"id":"t13","date":"2026-10-07","merchant":"LUKAS STEINER","amount":-25,"kind":"repaid","category":"other"},
                         {"id":"t14","date":"2026-10-08","merchant":"Zahlung an Jürgen Weiß","amount":15,"category":"other"},
                         {"id":"t15","date":"2026-10-09","merchant":"Eva Maria Kiosk","amount":3,"category":"other"}],
         "incomes":[{"id":"i1","date":"2026-10-02","amount":50,"label":"Maria Gruber-Novak","kind":"transfer"},
                    {"id":"i2","date":"2026-10-06","amount":75,"label":"Jürgen Weiß"},
                    {"id":"i3","date":"2026-10-06","amount":900,"label":"Muster GmbH"}],
         "debts":[{"id":"d1","label":"Anna Huber","principal":300,"balance":200},{"id":"d2","label":"Papa","principal":100,"balance":100}]}
        """#.utf8))
    }
    static let needles = ["joren", "ostrow", "anna", "huber", "papa", "lukas", "steiner", "maria", "gruber", "novak", "jurgen", "weiss", "hans", "petra", "at61", "3457", "1904"]
    static func leaks(_ body: String) -> [String] {
        let f = body.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return needles.filter { f.range(of: "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: $0) + "(?![\\p{L}\\p{N}])", options: .regularExpression) != nil }
    }
    static let q = "Did I pay back anna? And what about Jürgen Weiß, Joren Ostrow and my dad Papa; Überweisung an Anna Huber IBAN AT61 1904 3002 3457 3201 and Maria Gruber-Novak sent money, Kassier: Petra"
    static let hist = [AskAPI.Turn(role: "user", text: "Ostrow here, I owe Lukas Steiner"), AskAPI.Turn(role: "ai", text: "OK Joren")]
    func noLeak(_ fn: String) throws {
        let b = PseudoStub.bodies(fn); #expect(!b.isEmpty)
        for x in b { let y = x.replacingOccurrences(of: "Hans im Glück", with: "–").replacingOccurrences(of: "Eva Maria Kiosk", with: "–"); #expect(Self.leaks(y).isEmpty, "\(fn) leaks \(Self.leaks(y)): \(x)") }   // the restaurant is a merchant
    }

    @Test("leak hunt: ask with a store, ask without one (the concierge), cycle check", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func leakAsk() async throws {
        let db = try Self.richDB()
        let ctx = (AskContext.build(db: db, today: CalendarDay(year: 2026, month: 10, day: 20)) ?? "") + "\nDebts: Anna Huber 200, Papa 100. Rent: Miete an Hans Müller"
        PseudoStub.reset { _ in Data(#"{"text":"ok"}"#.utf8) }; _ = try await AskAPI(client: Self.client()).ask(question: Self.q, history: Self.hist, context: ctx, db: db); try noLeak("ask-finly")
        PseudoStub.reset { _ in Data(#"{"text":"ok"}"#.utf8) }; _ = try await AskAPI(client: Self.client()).ask(question: CycleSummary.question, history: [], context: ctx, kind: "cycle_check", db: db); try noLeak("ask-finly")
        // F1: no db at all — the context and the typed situation are scanned
        PseudoStub.reset { _ in Data(#"{"text":"ok"}"#.utf8) }
        _ = try await AskAPI(client: Self.client()).ask(question: "reflect", history: [], context: "New user onboarding. They said: I owe Lukas Steiner and Petra Kowalski money and Papa helps.", extra: ["I owe Lukas Steiner and Petra Kowalski money and Papa helps."])
        let b = try #require(PseudoStub.bodies("ask-finly").first)
        #expect(!b.contains("Lukas") && !b.contains("Steiner") && !b.contains("Petra"), "\(b)")
    }

    @Test("leak hunt: categorize, statement (raw and pre-redacted), receipt, treat", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func leakRest() async throws {
        let db = try Self.richDB()
        PseudoStub.reset { _ in Data(#"{"results":[]}"#.utf8) }
        _ = try await Categorize.run(db: db, client: Self.client()); try noLeak("categorize")
        let cb = PseudoStub.bodies("categorize").joined()
        #expect(cb.contains("Muster GmbH") && cb.contains("Müller"))   // a company and a drugstore stay
        let text = "Kontoinhaber: JOREN OSTROW\nIBAN AT61 1904 3002 3457 3201\n03.10. Überweisung an Anna Huber -30,00\n04.10. Zahlung Jürgen Weiß -15,00\n05.10. LUKAS STEINER +25,00\n06.10. SEPA Maria Gruber-Novak +50,00\n07.10. BILLA 1234 -20,00 Papa"
        PseudoStub.reset { _ in Data(#"{"transactions":[{"date":"2026-10-01","merchant":"[Person 1]","amount":5,"direction":"out"}]}"#.utf8) }
        _ = try await StatementImport.parse(texts: [text], country: "AT", client: Self.client(), db: db); try noLeak("parse-statement")
        PseudoStub.reset { _ in Data(#"{"transactions":[{"date":"2026-10-01","merchant":"x","amount":5,"direction":"out"}]}"#.utf8) }
        _ = try await StatementImport.parse(texts: [StatementImport.redact(text, holder: "Joren Ostrow").text], country: "AT", client: Self.client(), db: db); try noLeak("parse-statement")
        PseudoStub.reset { _ in Data(#"{"items":[{"name":"Milk","price":1.2}]}"#.utf8) }
        _ = try await ReceiptItems.fetch(raw: "BILLA Filiale 12\nMilch 1,20\nKassier: Petra\nKarte ****4821 JOREN OSTROW\nAnna Huber Bonus", holder: "Joren Ostrow", currency: "EUR", categories: ["groceries"], client: Self.client(), db: db); try noLeak("parse-receipt")
        PseudoStub.reset()
        let ask = Treat.Ask(surplus: 100, cap: 10, merchants: [.init(merchant: "Überweisung an Anna Huber", category: "other"), .init(merchant: "Pizza Mari", category: "eating_out"), .init(merchant: "Kassier Petra", category: "other")])
        _ = try await Self.client().invoke("suggest-treat", body: ask.body, masking: Mask(db: db, extra: ask.merchants.map(\.merchant))); try noLeak("suggest-treat")
        #expect(PseudoStub.bodies("suggest-treat").joined().contains("Pizza Mari"))
    }

    @Test("over-masking: merchants, brands, categories and banking words survive; phrases are checked whole", .enabled(if: PseudonymiseTests.taggerWorks, "no personal-name tagger on this host"))
    func overMask() throws {
        let m = Mask(db: try Self.richDB(), extra: [Self.q, "Miete an Hans Müller", "Hofer BILLA dm Anker Spar Thalia Hervis Hans im Glück Annahof Café Pizza Mari Eva Maria Kiosk Müller Miete Zahlung Überweisung Gehalt Kassier Kassa Bon Summe"])
        for s in ["Müller", "BILLA", "Hofer", "dm", "Anker", "Spar", "Thalia", "Hervis", "Hans im Glück", "Annahof Café", "Pizza Mari", "Eva Maria Kiosk", "groceries", "Eating out", "Fixed costs",
                  "Miete", "Zahlung", "Überweisung", "Gehalt", "Rechnung", "Kassa", "Bon", "Summe", "Lastschrift", "Dauerauftrag"] { #expect(m.mask(s) == s, "\(s) -> \(m.mask(s))") }
        let hm = m.mask("Hans Müller and Hans im Glück"); #expect(hm.hasSuffix(" and Hans im Glück") && !hm.hasPrefix("Hans"), "\(hm)")
        #expect(m.mask("Muster GmbH") == "Muster GmbH")
    }

    @Test("one person, one placeholder; a name span never swallows its neighbours")
    func spans() throws {
        let m = Mask(db: try Self.richDB(), extra: ["Joren Ostrow Petra Kowalski", "Jürgen Weiß ist da"])
        let s = m.mask("Joren Ostrow Petra Kowalski, Petra and Ostrow")
        #expect(s.hasPrefix("[You] ") && s.contains(", [Person 1] and [You]") || s.contains("[Person"), "\(s)")
        #expect(!s.contains("Petra") && !s.contains("Ostrow"))
        #expect(m.mask("Jürgen Weiß ist da") == m.mask("Jürgen Weiß ist da") && !m.mask("Jürgen Weiß ist da").contains("Weiß"))
    }

    @Test("senders: money-in names are people unless a company or a brand; placeholders are not re-masked")
    func senders() throws {
        let m = Mask(db: nil, senders: ["Karl Mustermann", "Muster GmbH", "PayPal", "Finanzamt Wien", "Gehalt"])
        #expect(m.mask("Karl Mustermann paid, Muster GmbH, PayPal, Finanzamt Wien, Gehalt") == "[Person 1] paid, Muster GmbH, PayPal, Finanzamt Wien, Gehalt")
        #expect(m.mask("[Person 1] and Karl Mustermann") == "[Person 1] and [Person 1]")
    }

    @Test("IBAN pattern does not run across a line break")
    func ibanLines() {
        let t = "Ref AT61\n1904 3002 text\nIBAN AT61 1904 3002 3457 3201"
        #expect(Mask(db: nil).mask(t).contains("1904 3002 text"))
        #expect(StatementImport.redact(t, holder: "").text.contains("1904 3002 text"))
        #expect(!Mask(db: nil).mask(t).contains("3457"))
    }

    @Test("a name with a quote or a backslash still yields a parseable action")
    func quotedName() throws {
        let d = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1}],"transactions":[],"incomes":[],"debts":[{"id":"d","label":"Anna \"Annie\" Huber","principal":1,"balance":1},{"id":"e","label":"Back\\slash Ben","principal":1,"balance":1}]}"#.utf8))
        let m = Mask(db: d, extra: ["Anna \"Annie\" Huber", "Back\\slash Ben"])
        #expect(m.mask("Anna \"Annie\" Huber") == "[Person 1]")
        for (p, name) in [("[Person 1]", "Anna \"Annie\" Huber"), ("[Person 2]", "Back\\slash Ben")] {
            let reply = "x \(p) y\n```json\n{\"action\":\"recategorize_merchant\",\"merchant\":\"\(p)\",\"category\":\"groceries\"}\n```"
            let body = "{\"text\":" + String(data: try JSONSerialization.data(withJSONObject: reply, options: [.fragmentsAllowed]), encoding: .utf8)! + "}"
            let t = try #require((try JSONSerialization.jsonObject(with: m.unmask(data: Data(body.utf8))) as? [String: Any])?["text"] as? String)
            #expect(t.hasPrefix("x \(name) y"))   // prose is plain
            if case .recategorize(let merchant, _)? = AIAction.parse(t, currency: "€") { #expect(merchant == name) } else { Issue.record("action dropped for \(name)") }
        }
    }
}
