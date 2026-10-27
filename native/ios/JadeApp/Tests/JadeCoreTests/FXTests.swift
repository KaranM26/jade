import Testing
import Foundation
@testable import JadeCore

// A7. The vectors are the real FX block of web/app.html (gen_fx_vectors.mjs): FX_TO_EUR,
// fetchFxRates against a Frankfurter snapshot / an outage / a too-short answer, toBase,
// normalizeCurrencies run through fixCurrenciesBtn, and its toast.

struct FXTests {
    nonisolated(unsafe) static let v: [String: Any] = {
        let url = Bundle.module.url(forResource: "fx_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()
    static var scenarios: [[String: Any]] { v["scenarios"] as! [[String: Any]] }
    static var names: [String] { scenarios.map { $0["name"] as! String } }
    static func json(_ o: Any) -> Data { try! JSONSerialization.data(withJSONObject: o) }
    static func feed(_ s: [String: Any]) -> [String: Double]? {
        switch s["feed"] as! String {
        case "live": FX.liveMap(json(v["live"]!))
        case "short": FX.liveMap(json(v["short"]!))
        default: nil
        }
    }
    static func db(_ s: [String: Any]) throws -> JadeDB {
        try JadeDB(plaintext: json(["profiles": [s["profile"]!], "transactions": s["tx"]!, "incomes": s["inc"]!]))
    }
    static func rows(_ db: JadeDB, _ t: String) -> [[String: Any]] {
        (try! JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any])[t] as! [[String: Any]]
    }
    static func same(_ a: Any?, _ b: Any?) -> Bool {
        switch (a, b) {
        case (nil, nil), (is NSNull, is NSNull): true
        case let (x as String, y as String): x == y
        case let (x as NSNumber, y as NSNumber): abs(x.doubleValue - y.doubleValue) < 1e-9
        default: false
        }
    }

    @Test("every scenario converts exactly the rows the web does", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let live = Self.feed(s)
        #expect((live != nil) == (e["live"] as! Bool))
        #expect(e["url"] as! String == FX.ratesURL.absoluteString)   // the one request, as the web makes it
        let (out, n) = try Self.db(s).normalizingCurrencies(live: live)
        #expect(n == e["n"] as! Int)
        let base = (s["profile"] as! [String: Any])["currency"] as? String
        #expect(FX.toast(n, base: base) == e["toast"] as! String)
        for (t, keys) in [("transactions", ["id", "amount", "currency", "merchant", "date", "category"]), ("incomes", ["id", "amount", "currency", "label", "date"])] {
            let got = Self.rows(out, t), want = e[t == "transactions" ? "tx" : "inc"] as! [[String: Any]]
            #expect(got.count == want.count)
            for (g, w) in zip(got, want) {
                for k in keys {
                    // native fix: an unparseable amount is noted as what was counted (0.00), not "NaN"
                    if k == "merchant", g["id"] as? String == "h" { #expect(g[k] as? String == "Bad amount (0.00 USD)"); continue }
                    #expect(Self.same(g[k], w[k]), "\(name) \(g["id"] ?? "?") \(k): \(g[k] ?? "nil") vs \(w[k] ?? "nil")")
                }
            }
        }
        for c in e["toBase"] as! [[String: Any]] {
            let got = FX.toBase((c["amt"] as! NSNumber).doubleValue, c["cur"] as? String, base: base, live: live)
            #expect(abs(got - (c["out"] as! NSNumber).doubleValue) < 1e-12, "\(c)")
        }
        // idempotent: a second pass finds nothing and leaves the bytes alone
        let (again, m) = try out.normalizingCurrencies(live: live)
        #expect(m == 0 && again.plaintext == out.plaintext)
    }

    @Test("the static table is the web's, and a short answer is not trusted")
    func table() {
        // native diverges since 2026-10-27: eight venue currencies (HKD CNY NZD SGD KRW TWD BRL MXN) join the web's 19, so holdings listed there convert
        #expect(FX.staticToEUR.count == 27 && FX.staticToEUR["INR"] == 0.011 && FX.staticToEUR["JPY"] == 0.0060)
        #expect(FX.liveMap(Self.json(Self.v["short"]!)) == nil)
        #expect(FX.liveMap(Data("nope".utf8)) == nil)
        #expect(FX.liveMap(Self.json(Self.v["live"]!))?.count == 30)
    }

    @Test("Math.round's ties go toward +∞")
    func rounding() {
        #expect(FX.round2(0.125) == 0.13 && FX.round2(-0.125) == -0.12 && FX.round2(2.675) == 2.68 && FX.round2(-0.005) == -0)
    }

    @Test("rates are fetched once, a failure is retried, and only the rates URL is asked")
    func fetchOnce() async {
        let asked = Asked()
        let rates = FXRates()
        let down: @Sendable (URL) async throws -> Data = { u in await asked.add(u); throw URLError(.notConnectedToInternet) }
        #expect(await rates.current(fetch: down) == nil)
        let liveData = Self.json(Self.v["live"]!)
        let up: @Sendable (URL) async throws -> Data = { u in await asked.add(u); return liveData }
        #expect(await rates.current(fetch: up)?["USD"] == 1 / 1.1193)
        #expect(await rates.current(fetch: up) != nil)
        #expect(await asked.urls == [FX.ratesURL, FX.ratesURL])
    }

    @Test("launch asks for rates only when a row is in another currency")
    func hasForeign() throws {
        let p: [String: Any] = ["currency": "eur"]
        func db(_ tx: [[String: Any]], _ inc: [[String: Any]] = []) throws -> JadeDB {
            try JadeDB(plaintext: Self.json(["profiles": [p], "transactions": tx, "incomes": inc]))
        }
        let row: (String?) -> [String: Any] = { c in ["id": "a", "date": "2026-10-01", "amount": 1, "merchant": "m", "category": "other", "currency": c ?? NSNull()] }
        #expect(!FX.hasForeign(try db([row("EUR"), row(nil), row("")])))
        #expect(FX.hasForeign(try db([row("usd")])))
        #expect(FX.hasForeign(try db([], [["id": "i", "date": "2026-10-01", "amount": 1, "currency": "GBP"]])))
    }

    @Test("a bank sync converts a foreign row before it is saved, and only when given rates")
    func bankSync() async throws {
        let live = FX.liveMap(Self.json(Self.v["live"]!))
        let rates: @Sendable () async -> [String: Double]? = { live }
        for withFX in [true, false] {
            let db = try JadeDB(plaintext: Data(BankSyncTests.twoConnections.utf8))
            let source = BankSyncTests.StubSource(steps: [
                { (rows: [FetchedTransaction(externalID: "x1", date: "2026-10-20", merchant: "Uber", amount: 12.5, currency: "USD", side: "DBIT", mcc: nil),
                          FetchedTransaction(externalID: "x2", date: "2026-10-20", merchant: "Lidl", amount: 40, currency: "EUR", side: "DBIT", mcc: nil)], from: "2026-10-01") },
                { (rows: [], from: "2026-10-01") },
            ])
            let saved = BankSyncTests.PersistLog()
            let (out, _) = await BankSync.run(db: db, source: source, userID: "u1", historyDays: 90,
                                              fx: withFX ? rates : nil, persist: { saved.record($0) })
            let uber = out.transactions.first { $0.externalID == "x1" }!
            if withFX {
                #expect(uber.amount == 11.17 && uber.currency == "EUR" && uber.merchant == "Uber (12.50 USD)")
                #expect(saved.all.first?.transactions.first { $0.externalID == "x1" }?.amount == 11.17)
            } else {
                #expect(uber.amount == 12.5 && uber.currency == "USD" && uber.merchant == "Uber")
            }
            #expect(out.transactions.first { $0.externalID == "x2" }?.amount == 40)
        }
    }

    @Test("a long name is cut on a character, never through an emoji")
    func slice() {
        #expect(FX.slice16("ab😀cd", 3) == "ab" && FX.slice16("ab😀cd", 4) == "ab😀" && FX.slice16("abc", 10) == "abc")
    }
}

actor Asked { var urls: [URL] = []; func add(_ u: URL) { urls.append(u) } }
