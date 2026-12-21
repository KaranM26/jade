import Testing
import Foundation
@testable import JadeCore

// A4. The vectors are the real makeDemoSb + demoSeries of web/app.html (gen_demo_vectors.mjs),
// run with a frozen clock in Europe/Vienna on ten dates (month and year wraps, February, a leap
// year, the spring DST change, a cycle day clamped to 28) and one afternoon run that shows the
// web's tomorrow-dated row. Ids come from a counter on both sides, so tables compare exactly.

struct DemoTests {
    nonisolated(unsafe) static let v: [String: Any] = {
        let url = Bundle.module.url(forResource: "demo_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()
    static let vienna = TimeZone(identifier: "Europe/Vienna")!
    static var scenarios: [[String: Any]] { v["scenarios"] as! [[String: Any]] }
    static var dates: [String] { scenarios.map { $0["at"] as! String } }
    static func scenario(_ at: String) -> [String: Any] { scenarios.first { $0["at"] as! String == at }! }

    /// "2026-10-24T09:00:00", read as Vienna wall-clock time.
    static func instant(_ at: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = vienna; f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: at)!
    }
    static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = vienna; return c }
    static func tables(_ at: String) -> [String: Any] {
        var n = 0
        return Demo.tables(now: instant(at), calendar: calendar, uid: { n += 1; return "id\(n)" })
    }

    /// The first path at which two JSON values differ, or nil when they are the same.
    static func diff(_ a: Any?, _ b: Any?, _ path: String = "$") -> String? {
        switch (a, b) {
        case (nil, nil), (is NSNull, is NSNull): return nil
        case let (x as String, y as String): return x == y ? nil : "\(path): \(x) ≠ \(y)"
        case let (x as NSNumber, y as NSNumber):
            return abs(x.doubleValue - y.doubleValue) < 1e-9 ? nil : "\(path): \(x) ≠ \(y)"
        case let (x as [Any], y as [Any]):
            if x.count != y.count { return "\(path): \(x.count) items ≠ \(y.count)" }
            for i in x.indices { if let d = diff(x[i], y[i], "\(path)[\(i)]") { return d } }
            return nil
        case let (x as [String: Any], y as [String: Any]):
            if Set(x.keys) != Set(y.keys) { return "\(path): keys \(x.keys.sorted()) ≠ \(y.keys.sorted())" }
            for k in x.keys.sorted() { if let d = diff(x[k], y[k], "\(path).\(k)") { return d } }
            return nil
        default: return "\(path): \(String(describing: a)) ≠ \(String(describing: b))"
        }
    }
    static func json(_ o: Any) -> Any { try! JSONSerialization.jsonObject(with: JSONSerialization.data(withJSONObject: o)) }

    /// native diverges since 2026-10-27: the demo has one ATM withdrawal the web's demo lacks
    static func webLike(_ t: [String: Any]) -> [String: Any] {
        var t = t; t["transactions"] = (t["transactions"] as! [[String: Any]]).filter { $0["merchant"] as? String != "Bankomat Behebung" && $0["receipt_id"] == nil }
        t["receipt_lines"] = nil   // native diverges since 2026-10-29: one canned BILLA receipt, split three ways (Flow 12)
        return t
    }
    /// native diverges since 2026-10-27: the demo's holdings carry the listing currency the web never stored
    /// (VWCE in EUR, AAPL in USD, each with `currency_src: "listing"`; the web wrote the profile's EUR on both),
    /// and its canned quotes name each listing's own currency (the web said EUR for every one).
    static func webDB(_ at: String) -> Any? {
        var db = Self.scenario(at)["db"] as! [String: Any]
        db["holdings"] = (db["holdings"] as! [[String: Any]]).map { h in
            var h = h; h["currency_src"] = "listing"; h["currency"] = h["symbol"] as? String == "AAPL" ? "USD" : "EUR"; return h
        }
        return db
    }
    static let listingCurrency = ["VWCE": "EUR", "VUSA": "EUR", "AAPL": "USD", "NVDA": "USD"]

    @Test("the demo store is the web's, table for table, on every date", arguments: dates)
    func tablesMatch(_ at: String) {
        let d = Self.diff(Self.json(Self.webLike(Self.tables(at))), Self.webDB(at))
        #expect(d == nil, "\(at): \(d ?? "")")
    }

    @Test("every canned edge-function answer is the web's", arguments: dates)
    func answersMatch(_ at: String) throws {
        for c in Self.scenario(at)["calls"] as! [[String: Any]] {
            let name = c["name"] as! String, body = c["body"] as! [String: Any]
            let out = try JSONSerialization.jsonObject(with: Demo.respond(name, body: body, now: Self.instant(at), calendar: Self.calendar))
            if name == "bank" {
                // the one deliberate difference: an error that says why, not the web's empty catch-all
                #expect((out as? [String: Any])?["error"] as? String == "Banks cannot be connected in the demo. Leave the demo to connect your own.")
                continue
            }
            var want = c["data"]
            if name == "quotes", var w = want as? [String: Any], var q = w["quotes"] as? [String: [String: Any]] {   // native diverges since 2026-10-27: each in its listing's currency
                for k in q.keys { q[k]?["currency"] = Self.listingCurrency[k] }
                w["quotes"] = q; want = w
            }
            let d = Self.diff(out, want)
            #expect(d == nil, "\(at) \(name) \(body): \(d ?? "")")
        }
    }

    @Test("native fix: an afternoon open has no row dated tomorrow (the web's 15:00 run does)")
    func afternoon() {
        let web = Self.v["afternoon"] as! [String: Any]
        let webTx = ((web["db"] as! [String: Any])["transactions"] as! [[String: Any]]).map { $0["date"] as! String }
        #expect(webTx.filter { $0 > "2026-10-24" }.count == 1, "the web bug this guards against")
        let native = Self.tables("2026-10-24T15:00:00")
        #expect(Self.diff(Self.json(Self.webLike(native)), Self.webDB("2026-10-24T09:00:00")) == nil)
        for at in Self.dates {
            let day = String(at.prefix(10))
            let dates = (Self.tables(at)["transactions"] as! [[String: Any]]).map { $0["date"] as! String }
            #expect(dates.allSatisfy { $0 <= day }, "\(at)")
        }
    }

    @Test("the demo decodes whole, onto a budget ~20 days in, with the repayments absorbed by the debt")
    func decodes() throws {
        let now = Self.instant("2026-10-24T09:00:00")
        let raw = try Demo.database(now: now, calendar: Self.calendar)
        #expect(raw.skipped.isEmpty)
        let db = try raw.afterInsert()
        #expect(db.profile?.cycleDay == 5)
        #expect(db.holdings.count == 2 && db.watchlist.count == 2 && db.priceTargets.count == 4 && db.debts.count == 1)
        #expect(db.pantry.count == 4 && db.upcoming.count == 2 && db.bankConnections.count == 2)
        #expect(db.cycleHistory.isEmpty, "the first open closes the past cycles, which plays the recap")
        let today = CalendarDay.today(now, in: Self.vienna)
        #expect(OverviewModel(db: db, today: today, now: now) != nil)
        let raws = try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any]
        let marius = (raws["transactions"] as! [[String: Any]]).filter { $0["merchant"] as? String == "Marius Adam Uhrig" }
        #expect(marius.count == 2 && marius.allSatisfy { $0["debt_linked"] as? String != nil }, "the web's boot links them; so does start")
    }

    @Test("the series ends exactly on the last price and is the same every time")
    func series() {
        let today = CalendarDay(year: 2026, month: 10, day: 24)
        let s = Demo.series("AAPL", last: 212.5, today: today)
        #expect(s.count == 90 && s.last?["c"] as? Double == 212.5 && s.last?["d"] as? String == "2026-10-24")
        #expect(Self.diff(Self.json(s), Self.json(Demo.series("AAPL", last: 212.5, today: today))) == nil)
    }

    // MARK: - The store and the cloud while the demo runs

    static func suite() -> (UserDefaults, String) {
        let name = "jade.demo.test.\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test("in the demo the store is memory: reads and saves land there, the real file is never written or cleared")
    func storeIsMemory() throws {
        try Demo.$scoped.withValue(Demo.Box()) {
            let fileBefore = FileManager.default.fileExists(atPath: DeviceStore.fileURL.path)
            let (d, name) = Self.suite()
            #expect(!Demo.isOn)
            try Demo.start(defaults: d, domain: name)
            #expect(Demo.isOn && DeviceStore.hasStore)
            let db = try #require(try DeviceStore.load())
            #expect(db.profile?.cycleDay != nil && db.transactions.count > 100)
            try DeviceStore.save(try db.inserting(transactions: [NewTransaction(date: "2026-10-24", merchant: "Test", amount: 1, category: "other")], incomes: [], userID: nil))
            #expect(try DeviceStore.load()?.transactions.count == db.transactions.count + 1)
            #expect(throws: DeviceStore.StoreError.demo) { try DeviceStore.persist(plaintext: db.plaintext, secret: "x") }
            #expect(throws: DeviceStore.StoreError.demo) { try DeviceStore.clear() }
            #expect(throws: DeviceStore.StoreError.demo) { try DeviceStore.createEmpty() }
            // the real keychain key is never read or made in the demo; this bites whether or not this Mac's keychain answers
            #expect(throws: DeviceStore.StoreError.demo) { try DeviceStore.secret() }
            #expect(throws: DeviceStore.StoreError.demo) { try DeviceStore.adopt(portableFile: Data("{}".utf8), passphrase: "x") }
            #expect(try DeviceStore.read(secret: "x") == nil)
            Demo.end(defaults: d, domain: name)
            #expect(!Demo.isOn)
            #expect(FileManager.default.fileExists(atPath: DeviceStore.fileURL.path) == fileBefore, "the device's own store was not touched")
            d.removePersistentDomain(forName: name)
        }
    }

    @Test("preferences changed in the demo are put back on leaving, and at the next launch after a closed-mid-demo app")
    func prefsRestored() throws {
        try Demo.$scoped.withValue(Demo.Box()) {
            let (d, name) = Self.suite()
            d.set(1, forKey: "kept"); d.set("light", forKey: "jade_appearance")
            try Demo.start(defaults: d, domain: name)
            d.set(2, forKey: "kept"); d.set(true, forKey: "recap_seen"); d.removeObject(forKey: "jade_appearance")
            Demo.end(defaults: d, domain: name)
            #expect(d.integer(forKey: "kept") == 1 && d.object(forKey: "recap_seen") == nil && d.string(forKey: "jade_appearance") == "light")
            #expect(d.object(forKey: Demo.prefsKey) == nil)

            try Demo.start(defaults: d, domain: name)
            d.set(3, forKey: "kept")
            Demo.memory = nil                                   // the app was closed mid-demo
            Demo.recoverIfInterrupted(defaults: d, domain: name)  // …and opened again
            #expect(d.integer(forKey: "kept") == 1 && d.object(forKey: Demo.prefsKey) == nil)
            Demo.recoverIfInterrupted(defaults: d, domain: name)  // no demo, nothing saved: nothing happens
            #expect(d.integer(forKey: "kept") == 1)
            d.removePersistentDomain(forName: name)
        }
    }

    @Test("in the demo the cloud client answers canned, signed out, and never signs in, out or sends")
    func cloudIsCanned() async throws {
        let store = InMemorySessionStore()
        let mine = CloudSession(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture, userID: "me", email: "me@x.y")
        try store.save(mine)   // someone already signed in on this phone
        // a URL nothing listens on: any request that escaped would fail the call
        let client = CloudClient(config: SupabaseConfig(url: URL(string: "http://127.0.0.1:9")!, anonKey: "k"), store: store)
        try await Demo.$scoped.withValue(Demo.Box()) {
            let (d, name) = Self.suite()
            try Demo.start(defaults: d, domain: name)
            #expect(await client.currentSession() == Demo.session)
            let text = try await AskAPI(client: client).ask(question: "How am I doing?", history: [], context: "")
            #expect(text.contains("Demo mode"))
            let quotes = try await MarketAPI(client: client).quotes(["AAPL"])
            #expect(quotes["AAPL"]?.price == 214.30)
            await #expect(throws: CloudError.auth(CloudClient.demoNote)) { try await client.signIn(email: "a@b.c", password: "x") }
            await client.signOut()
            #expect(try store.load() == mine, "signing out of the demo leaves the real session, and the demo's is never saved")
            await #expect(throws: CloudError.self) { _ = try await BankAPI(client: client).listBanks(country: "AT") }
            Demo.end(defaults: d, domain: name)
            #expect(await client.currentSession() == mine, "out of the demo, the real session again")
            d.removePersistentDomain(forName: name)
        }
    }
}
