import Foundation

/// A4 — demo mode: the web's `app.html?demo=1` (`makeDemoSb`, `demoSeries`).
///
/// A sample budget held in memory, never on disk: while `isOn`, `DeviceStore` reads and
/// writes `memory` instead of the sealed file (so every screen works and every edit is
/// real, and all of it evaporates on leaving), and `CloudClient.invoke` answers from
/// `respond` instead of the network. Nothing in the demo touches the user's store, the
/// Keychain session or an edge function.
///
/// Every date is derived from today, as on the web: the demo always sits ~20 days into its
/// current cycle, with three complete cycles behind it. Checked against `demo_vectors.json`
/// (`TZ=Europe/Vienna node scratchpad/gen_demo_vectors.mjs`, the real makeDemoSb + demoSeries).
///
/// Native fix: the web counts the current cycle's days by ROUNDING (now − cycle start at
/// midnight), so after midday it includes one row dated tomorrow. This counts whole days
/// (the web's morning answer).
public enum Demo {
    // MARK: - State

    final class Box: @unchecked Sendable {
        let lock = NSLock()
        var memory: Data?
    }
    private static let box = Box()
    /// Tests run the demo in a box of their own, so a test in flight never sees another's demo.
    @TaskLocal static var scoped: Box?
    private static var current: Box { scoped ?? box }

    /// True from `start` until `end`.
    public static var isOn: Bool { memory != nil }

    /// The demo store's plaintext. Only `DeviceStore` reads and writes it.
    static var memory: Data? {
        get { let b = current; b.lock.lock(); defer { b.lock.unlock() }; return b.memory }
        set { let b = current; b.lock.lock(); b.memory = newValue; b.lock.unlock() }
    }

    /// The signed-in user `currentSession()` reports while the demo runs, so the AI cards
    /// and Ask behave as they do for someone signed in. It is never saved or sent.
    public static let session = CloudSession(accessToken: "demo", refreshToken: "demo", expiresAt: .distantFuture,
                                             userID: userID, email: "demo@jade.app")
    static let userID = "demo-user"

    /// The device preferences as they were before the demo, kept under this key until `end`
    /// puts them back — so a recap marked seen, a dismissed card or a switch flipped in the
    /// demo never follows the user into their own data. Restored at the next launch too, if
    /// the app was closed mid-demo.
    static let prefsKey = "jade_demo_prefs"

    /// Builds the sample, saves the device's preferences aside, then switches the store over.
    /// The web's boot runs the debt links over the unmarked repayments; so does this.
    public static func start(now: Date = Date(), defaults: UserDefaults = .standard,
                             domain: String? = Bundle.main.bundleIdentifier) throws {
        guard !isOn else { return }
        let db = try database(now: now).afterInsert()
        if let domain, defaults.object(forKey: prefsKey) == nil {
            defaults.set(defaults.persistentDomain(forName: domain) ?? [:], forKey: prefsKey)
        }
        memory = db.plaintext
        CategoryRegistry.register(db.customCategories)
    }

    /// Drops the sample and puts the preferences back exactly as they were.
    public static func end(defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) {
        memory = nil
        CategoryRegistry.register([])
        restorePrefs(defaults: defaults, domain: domain)
    }

    /// At launch: a demo the app was closed in leaves its preferences behind; put them back.
    public static func recoverIfInterrupted(defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) {
        guard !isOn else { return }
        restorePrefs(defaults: defaults, domain: domain)
    }

    static func restorePrefs(defaults: UserDefaults, domain: String?) {
        guard let domain, let saved = defaults.dictionary(forKey: prefsKey) else { return }
        defaults.setPersistentDomain(saved, forName: domain)
    }

    // MARK: - The demo clock

    /// The cycle day that puts today ~20 days into the current cycle.
    static func cycleDay(_ today: CalendarDay) -> Int {
        let d = today.day
        if d >= 21 { return d - 19 }
        let prev = CalendarDay.rolled(year: today.year, month: today.month, day: 0).day
        return max(1, min(28, prev + d - 19))
    }

    /// `cycStart(off)`: the start of the cycle `off` cycles back.
    static func cycleStart(_ off: Int, cycleDay cd: Int, today: CalendarDay) -> CalendarDay {
        var m = today.month
        if today.day < cd { m -= 1 }
        return CalendarDay.rolled(year: today.year, month: m - off, day: cd)
    }

    static func iso(_ day: String) -> String { day + "T00:00:00.000Z" }

    // MARK: - The data

    /// One ordinary cycle of Viennese life: [dayInCycle, merchant, amount, category].
    static let spine: [(Int, String, Double, String)] = [
        (0, "Spotify", 9.99, "subscriptions"), (0, "Billa", 46.80, "groceries"),
        (1, "iCloud+", 2.99, "subscriptions"), (7, "Disney+", 8.99, "subscriptions"),
        (1, "Cafe Central", 4.80, "eating_out"), (2, "ÖBB", 29.90, "travel"),
        (3, "Hofer", 33.25, "groceries"), (3, "Netflix", 13.99, "subscriptions"),
        (4, "Würstelstand", 9.20, "eating_out"), (5, "Billa", 41.10, "groceries"),
        (6, "Cafe Central", 4.80, "eating_out"), (6, "dm", 22.40, "groceries"),
        (7, "Amazon", 27.50, "shopping"), (8, "Leuwa Restaurant", 38.50, "eating_out"),
        (9, "Spar", 27.80, "groceries"), (10, "Wien Energie", 62.00, "other"),
        (10, "Billa", 44.75, "groceries"), (11, "ÖBB", 14.50, "travel"),
        (12, "McDonald's", 12.40, "eating_out"), (13, "Hofer", 29.35, "groceries"),
        (14, "Cafe Central", 4.80, "eating_out"), (14, "Steam", 19.99, "gaming"),
        (15, "Billa", 38.20, "groceries"), (16, "Bipa", 16.90, "shopping"),
        (17, "Spar", 31.15, "groceries"), (18, "Cafe Central", 4.80, "eating_out"),
        (19, "Billa", 40.30, "groceries"), (20, "H&M", 44.95, "shopping"),
        (21, "Hofer", 28.60, "groceries"), (22, "Cafe Central", 4.80, "eating_out"),
        (23, "ÖBB", 29.90, "travel"), (24, "Billa", 43.15, "groceries"),
        (25, "Leuwa Restaurant", 34.00, "eating_out"), (26, "Spar", 26.40, "groceries"),
        (27, "Cafe Central", 4.80, "eating_out"), (28, "Amazon", 22.75, "shopping"),
        (29, "Billa", 39.60, "groceries"),
    ]

    /// The demo store as JSON tables, in the web's order and with the web's keys. `uid` is
    /// called in the same order as the web's, so a counter reproduces its ids exactly.
    public static func tables(now: Date = Date(), calendar: Calendar = .current,
                              uid: () -> String = { UUID().uuidString.lowercased() }) -> [String: Any] {
        let today = CalendarDay.today(now, in: calendar.timeZone)
        let cd = cycleDay(today)
        func plusDays(_ n: Int) -> String { CalendarDay(serial: today.serial + n).iso }
        func dayIn(_ off: Int, _ n: Int) -> String { CalendarDay(serial: cycleStart(off, cycleDay: cd, today: today).serial + n).iso }
        let daysIn = today.serial - cycleStart(0, cycleDay: cd, today: today).serial + 1
        let u = userID

        var rows: [(String, String, Double, String)] = []
        func push(_ off: Int, _ day: Int, _ merch: String, _ amt: Double, _ cat: String) {
            rows.append((dayIn(off, day), merch, (amt * 100).rounded() / 100, cat))
        }
        // a subscription costs what it costs; scaling it would also hide it from the recurring detector
        func scale(_ a: Double, _ c: String, _ f: Double) -> Double { c == "subscriptions" ? a : a * f }
        for (off, f) in [(1, 1.18), (2, 1.34), (3, 1.06)] {
            for (d, m, a, c) in spine { push(off, d, m, scale(a, c, f), c) }
        }
        for (d, m, a, c) in spine where d < daysIn { push(0, d, m, scale(a, c, 1.15), c) }
        // one deliberate splurge, so "more than usual on Shopping" has something to say
        push(0, 4, "H&M", 59.95, "shopping"); push(0, 16, "Amazon", 34.99, "shopping")
        // repayments to a linked sender, left unmarked so the debt links absorb them at start
        push(2, 20, "Milo Anselm Varnholt", 250, "other"); push(1, 20, "Milo Anselm Varnholt", 250, "other")
        let tx: [[String: Any]] = rows.map { r in
            ["id": uid(), "user_id": u, "date": r.0, "merchant": r.1, "amount": r.2, "category": r.3, "oneoff": false,
             "source": "manual", "currency": "EUR", "external_id": NSNull(), "created_at": iso(r.0)]
        }
        let sisterID = uid()
        let profile: [String: Any] = [
            "id": u, "display_name": "Alex (Demo)", "income": 2600, "rent": 780, "gym": 35, "phone": 25, "invest_goal": 300,
            "cycle_day": cd, "created_at": iso(plusDays(-210)), "country": "AT", "currency": "EUR", "locale": "de-AT",
            "age_band": "25-34", "goal": "saving", "onboarded": true,
            "enabled_modules": ["plan", "shop", "subscriptions", "savings", "debt", "portfolio", "watchlist"], "savings_extra": 1500,
        ]
        let incomes: [[String: Any]] = [0, 1, 2, 3].flatMap { off -> [[String: Any]] in
            let sal: [String: Any] = ["id": uid(), "user_id": u, "date": dayIn(off, 0), "label": "Salary - Acme GmbH", "amount": 2600,
                                      "currency": "EUR", "external_id": NSNull(), "created_at": iso(dayIn(off, 0))]
            // the sister's repayment: excluded from income, credited against the debt
            let rep: [String: Any] = ["id": uid(), "user_id": u, "date": dayIn(off, 18), "label": "Milo Anselm Varnholt", "amount": 400,
                                      "currency": "EUR", "external_id": NSNull(), "excluded": true, "debt_linked": sisterID,
                                      "created_at": iso(dayIn(off, 18))]
            return [sal, rep]
        }
        func pantry(_ emoji: String, _ name: String, _ freq: Int, _ last: Int, _ price: Double, _ made: Int) -> [String: Any] {
            ["id": uid(), "user_id": u, "emoji": emoji, "name": name, "freq_days": freq, "last_bought": plusDays(last),
             "price": price, "created_at": iso(dayIn(3, made))]
        }
        let pantryItems = [pantry("🥛", "Milk", 5, -3, 1.39, 0), pantry("🍞", "Bread", 4, -2, 2.20, 1),
                           pantry("🥚", "Eggs", 10, -9, 3.49, 2), pantry("☕", "Coffee beans", 21, -19, 8.99, 3)]
        // VWCE carries a confirmed buy date over a year back (the annualised line); AAPL is unconfirmed
        let holdings: [[String: Any]] = [
            ["id": uid(), "user_id": u, "symbol": "VWCE", "name": "Vanguard FTSE All-World", "qty": 12, "buy_price": 105.2,
             "current_price": 118.4, "currency": "EUR", "currency_src": "listing", "buy_date": plusDays(-575), "buy_date_confirmed": true, "created_at": iso(plusDays(-190))],
            ["id": uid(), "user_id": u, "symbol": "AAPL", "name": "Apple Inc.", "qty": 5, "buy_price": 180, "current_price": 212.5,
             "currency": "USD", "currency_src": "listing", "buy_date": NSNull(), "buy_date_confirmed": false, "created_at": iso(plusDays(-160))],
        ]
        let banks: [[String: Any]] = [
            ["id": uid(), "user_id": u, "session_id": "demo", "account_uid": "demo-acc-1", "bank_name": "Erste Bank", "bank_country": "AT",
             "account_name": "Girokonto", "iban_masked": "····4821", "currency": "EUR", "valid_until": iso(plusDays(60)),
             "last_synced": iso(plusDays(0)), "balance": 3920.55, "balance_at": iso(plusDays(0)), "balance_type": "CLBD",
             "balance_all": [["type": "CLBD", "amount": 3920.55], ["type": "ITAV", "amount": 5920.55]],
             "account_type": "CACC", "account_usage": "PRIV", "created_at": iso(plusDays(-120))],
            ["id": uid(), "user_id": u, "session_id": "demo", "account_uid": "demo-acc-2", "bank_name": "Erste Bank", "bank_country": "AT",
             "account_name": "Kreditkarte", "iban_masked": "····7733", "currency": "EUR", "valid_until": iso(plusDays(60)),
             "last_synced": iso(plusDays(0)), "balance": -240.10, "balance_at": iso(plusDays(0)), "balance_type": "CLBD",
             "balance_all": [["type": "CLBD", "amount": -240.10]], "account_type": "CARD", "account_usage": "PRIV",
             "created_at": iso(plusDays(-119))],
        ]
        let watchlist: [[String: Any]] = [
            ["id": uid(), "user_id": u, "symbol": "VUSA", "name": "Vanguard S&P 500", "note": "Tracks the S&P 500, TER 0.07%. Broad US large-cap.",
             "created_at": iso(plusDays(-55))],
            ["id": uid(), "user_id": u, "symbol": "NVDA", "name": "NVIDIA", "note": "Watching after the latest earnings.", "created_at": iso(plusDays(-50))],
        ]
        func target(_ s: String, _ p: Double, _ dir: String, _ note: String, _ made: Int, _ expires: Int) -> [String: Any] {
            ["id": uid(), "user_id": u, "symbol": s, "target_price": p, "direction": dir, "note": note, "created_at": iso(plusDays(made)),
             "expires_at": iso(plusDays(expires)), "fired_at": NSNull(), "fired_price": NSNull(), "ack_at": NSNull()]
        }
        // one already crossed (AAPL 214.30 ≥ 210), two still watching, one expired unreached (the stale prompt)
        let targets = [target("AAPL", 210, "above", "Trim if it gets here.", -12, 78),
                       target("NVDA", 118, "below", "Would start a position here.", -9, 81),
                       target("VUSA", 105, "above", "", -4, 86),
                       target("VWCE", 132, "above", "Only adding more above this.", -96, -6)]
        let debts: [[String: Any]] = [
            ["id": sisterID, "user_id": u, "label": "Sister", "principal": 5800, "balance": 5800, "currency": "EUR",
             "note": "Covering monthly shortfall", "linked_keys": ["milo anselm varnholt"], "link_repay": true, "created_at": iso(plusDays(-185))],
        ]
        let upcoming: [[String: Any]] = [
            ["id": uid(), "user_id": u, "kind": "in", "label": "13th salary", "amount": 1200, "date": plusDays(9), "note": "", "created_at": iso(plusDays(-25))],
            ["id": uid(), "user_id": u, "kind": "out", "label": "Zadar weekend trip", "amount": 250, "date": plusDays(5), "note": "", "created_at": iso(plusDays(-22))],
        ]
        // native diverges since 2026-10-27: one ATM withdrawal, last so no other id shifts (the web has none)
        let atm: [String: Any] = ["id": uid(), "user_id": u, "date": dayIn(0, 0), "merchant": "Bankomat Behebung", "amount": 100, "category": "cash",
                                  "oneoff": false, "source": "manual", "currency": "EUR", "external_id": NSNull(), "created_at": iso(dayIn(0, 0))]
        // native diverges since 2026-10-29 (Flow 12): one BILLA receipt split three ways, after the ATM row so no id shifts
        let rid = uid(), rday = dayIn(0, max(0, daysIn - 3))
        let receiptLines: [(String, Double, String)] = [("Milch 3,5% 1L", 1.29, "groceries"), ("Eier 10 Stk", 3.49, "groceries"), ("Brot", 2.20, "groceries"),
                                                         ("Klopapier", 4.99, "household"), ("Spülmittel", 1.89, "household"), ("Wein", 6.99, "other"), ("Pfand", -0.25, "groceries")]
        let receiptTx: [[String: Any]] = [("groceries", 6.73), ("household", 6.88), ("other", 6.99)].map { c, a in
            ["id": uid(), "user_id": u, "date": rday, "merchant": "BILLA", "amount": a, "category": c, "oneoff": false, "source": "ocr",
             "currency": "EUR", "external_id": NSNull(), "receipt_id": rid, "created_at": iso(rday)]
        }
        let receiptRows: [[String: Any]] = receiptLines.map { n, a, c in
            ["id": uid(), "user_id": u, "receipt_id": rid, "name": n, "amount": a, "category": c, "created_at": iso(rday)]
        }
        return ["profiles": [profile], "transactions": tx + [atm] + receiptTx, "receipt_lines": receiptRows, "incomes": incomes, "pantry_items": pantryItems, "custom_categories": [],
                "holdings": holdings, "bank_connections": banks, "subscription_overrides": [], "watchlist": watchlist,
                "price_targets": targets, "debts": debts, "upcoming": upcoming, "pf_reviews": []]
    }

    /// The demo store, decoded. `cycle_history` starts empty, as on the web: the first open
    /// closes the three past cycles, which is what plays the recap.
    public static func database(now: Date = Date(), calendar: Calendar = .current) throws -> JadeDB {
        var t = tables(now: now, calendar: calendar)
        t["cycle_history"] = [Any]()
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: t, options: [.sortedKeys]))
    }

    // MARK: - Canned edge functions

    /// `demoSeries`: a deterministic ~90-day price series ending exactly at `last`, seeded by symbol.
    public static func series(_ seed: String, last: Double, today: CalendarDay) -> [[String: Any]] {
        var h = Int32(bitPattern: 2166136261)
        for c in seed.utf16 { h ^= Int32(c); h = h &* 16777619 }
        func rnd() -> Double { h = (h &* 1103515245 &+ 12345) & 0x7fffffff; return Double(h) / Double(0x7fffffff) }
        let n = 90
        var raw: [Double] = []
        var v = last * (0.85 + rnd() * 0.07)   // start ~8-15% below the last price
        for _ in 0..<n { v = v * (1 + (rnd() - 0.455) * 0.021); raw.append(v) }
        let f = last / raw[n - 1]
        return raw.enumerated().map { i, c in
            ["d": CalendarDay(serial: today.serial - (n - 1 - i)).iso, "c": (c * f * 100).rounded() / 100]
        }
    }

    /// The canned answer `makeDemoSb().functions.invoke(name, {body})` gives, as JSON bytes.
    /// One deliberate difference: `bank` answers with an error (the web's catch-all returns an
    /// empty list), so a connect attempt says why it cannot instead of failing to decode.
    public static func respond(_ name: String, body: [String: Any], now: Date = Date(), calendar: Calendar = .current) -> Data {
        let obj = answer(name, body: body, today: CalendarDay.today(now, in: calendar.timeZone))
        return (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    static func answer(_ name: String, body: [String: Any], today: CalendarDay) -> [String: Any] {
        let syms = (body["symbols"] as? [Any] ?? []).map { String(describing: $0).uppercased() }
        func ago(_ n: Int) -> String { CalendarDay(serial: today.serial - n).iso }
        switch name {
        case "quotes":
            let mp: [String: (Double, Double)] = ["VWCE": (119.40, 0.72), "AAPL": (214.30, 0.66), "VUSA": (98.55, 0.41), "NVDA": (131.20, -1.10)]
            var q: [String: Any] = [:]
            // each in its own listing's currency (as the fundamentals below say): the two ETFs in euros, the two stocks in dollars
            let cc = ["VWCE": "EUR", "VUSA": "EUR", "AAPL": "USD", "NVDA": "USD"]
            for k in syms { if let p = mp[k] { q[k] = ["price": p.0, "changePct": p.1, "currency": cc[k] ?? "EUR"] } }
            return ["quotes": q]
        case "market":
            let op = body["op"] as? String ?? "history"
            if op == "fundamentals" {
                var out: [String: Any] = [:]
                for k in syms { if let f = fundamentals[k] { out[k] = f } }
                return ["fundamentals": out]
            }
            if op == "news" {
                // index funds get [] on purpose: the empty case must degrade, not invent
                var out: [String: Any] = [:]
                for k in syms { out[k] = (news[k] ?? []).map { ["title": $0.1, "date": ago($0.0), "source": "Demo Wire", "sentiment": ""] } }
                return ["news": out]
            }
            let base: [String: Double] = ["VWCE": 118.4, "AAPL": 212.5, "VUSA": 98.55, "NVDA": 131.2]
            var s: [String: Any] = [:]
            for k in syms { s[k] = series(k, last: base[k] ?? 100, today: today) }
            return ["series": s]
        case "stock-read":
            let sym = String(describing: body["symbol"] ?? "").uppercased()
            var mv = moved[sym] ?? ""
            if let po = body["position"] as? [String: Any], !mv.isEmpty {
                let pct = (po["pct"] as? NSNumber)?.doubleValue ?? 0
                let month = Int(String(describing: po["month"] ?? "").split(separator: "-").dropFirst().first ?? "") ?? 0
                let name = (1...12).contains(month) ? months[month - 1] : "Invalid Date"   // toLocaleDateString('en'), whatever the phone's language
                mv += " Set against your own holding, that leaves you \(pct >= 0 ? "up" : "down") about \(JSNumber.string(abs(pct)))% since you \(po["basis"] as? String == "bought" ? "bought in" : "added it in") \(name)."
            }
            return ["moved": mv, "read": reads[sym] ?? "A quick read of \(sym): the figures shown are recent and for information only, not advice. (Demo mode: sign in for a live read.)"]
        case "discover":
            return ["discover": discover]
        case "merchant-dict":
            return ["mappings": [String: Any](), "accepted": 0]
        case "entitlement":
            return ["tier": "max", "source": "demo", "usage": [String: Any](), "bank": ["cap": 5, "used": 1]]
        case "suggest-treat":
            return ["treat": ["treat": "A mélange at Cafe Central", "emoji": "☕", "est_price": 4.80, "reason": "you love Cafe Central", "category": "eating_out"]]
        case "analyze-portfolio":
            return ["report": portfolioReport]
        case "ask-finly":
            return ["text": "You've spent about €610 of your cycle budget and you're under pace, so there's room this month. (Demo mode: this is a fixed sample in the real \(Brand.name) AI's style.) The €5,000 you owe your sister comes first - point spare room or one-off income like your 13th salary at it before extra spending. Sign in to get this on your own numbers. Want the detail?"]
        case "parse-statement":
            let rows: [(Int, String, Double, String)] = [(1, "Billa", 23.90, "out"), (2, "Spar", 41.15, "out"), (3, "ÖBB", 8.90, "out"),
                (4, "Cafe Central", 12.40, "out"), (6, "Netflix", 12.99, "out"), (8, "Gehalt Arbeitgeber GmbH", 2600.00, "in")]
            return ["transactions": rows.map { ["date": ago($0.0), "merchant": $0.1, "amount": $0.2, "direction": $0.3] }]
        case "parse-receipt":
            return ["items": [
                ["name": "Fresh Milk", "emoji": "🥛", "price": 1.29, "freq_days": 5, "category": "groceries"],
                ["name": "Whole Wheat Bread", "emoji": "🍞", "price": 2.20, "freq_days": 4, "category": "groceries"],
                ["name": "Free-Range Eggs", "emoji": "🥚", "price": 3.49, "freq_days": 10, "category": "groceries"],
                ["name": "Bin Bags", "emoji": "🗑️", "price": 2.18, "freq_days": 45, "category": "groceries"],
            ]]
        case "bank":
            return ["error": "Banks cannot be connected in the demo. Leave the demo to connect your own."]
        default:
            return ["balances": [Any]()]
        }
    }

    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    static var fundamentals: [String: [String: Any]] { [
        "AAPL": ["type": "equity", "name": "Apple Inc.", "sector": "Technology", "industry": "Consumer Electronics", "currency": "USD", "exchange": "NASDAQ",
                 "eps": 6.13, "pe": 34.8, "peg": 2.9, "pb": 48.2, "marketCap": 3.26e12, "divYield": 0.0044, "profitMargin": 0.247, "beta": 1.21,
                 "wk52hi": 237.2, "wk52lo": 164.1, "ma50": 208.4, "ma200": 198.7,
                 "description": "Apple designs and sells consumer electronics, software and services worldwide. (Demo data — sign in for live fundamentals.)"],
        "NVDA": ["type": "equity", "name": "NVIDIA Corporation", "sector": "Technology", "industry": "Semiconductors", "currency": "USD", "exchange": "NASDAQ",
                 "eps": 2.94, "pe": 44.6, "peg": 1.3, "pb": 49.1, "marketCap": 3.23e12, "divYield": 0.0002, "profitMargin": 0.512, "beta": 1.68,
                 "wk52hi": 153.1, "wk52lo": 86.6, "ma50": 124.9, "ma200": 118.2,
                 "description": "NVIDIA designs GPUs and accelerated-computing platforms for gaming, data centre and AI. (Demo data — sign in for live fundamentals.)"],
        // genuinely ETFs; anything else unknown stays untyped (omitted), never "fund"
        "VWCE": ["type": "etf", "name": "Vanguard FTSE All-World UCITS ETF", "currency": "EUR"],
        "VUSA": ["type": "etf", "name": "Vanguard S&P 500 UCITS ETF", "currency": "EUR"],
    ] }

    static let news: [String: [(Int, String)]] = [
        "AAPL": [(4, "Apple lifts services revenue outlook at quarterly results"), (9, "Analysts raise price targets after stronger iPhone shipments")],
        "NVDA": [(3, "NVIDIA data-centre revenue beats expectations again"), (11, "Chip export restrictions reported under review")],
    ]

    static let reads: [String: String] = [
        "AAPL": "EPS near 6.1 means Apple earned about $6.10 per share last year, and a P/E around 35 means the market pays roughly 35x those earnings, richer than the ~20 typical for big US stocks, so a lot of future growth is already priced in. Its ~25% profit margin shows it keeps a large slice of every sale.",
        "NVDA": "A P/E in the mid-40s means investors pay about 45x current earnings, well above the market average, because they expect rapid growth to keep coming. That makes the price very sensitive to any shift in the AI-demand story, so it can swing hard both ways.",
        "VWCE": "As a fund it has no single EPS or P/E; what matters is its low ~0.22% expense ratio (about €2.20 a year per €1,000) and that it spreads your money across ~3,900 companies worldwide, which smooths out any single stock.",
        "VUSA": "This tracks the S&P 500, the 500 largest US listed companies, at a very low ~0.07% fee. Your return mirrors that index, so it rises and falls with the broad US market rather than any one company.",
    ]

    static let moved: [String: String] = [
        "AAPL": "Up about 3.4% over the past week, roughly $7 a share, with most of that arriving in one session four days ago. That day lines up with the quarterly results and the raised services outlook in the recent headlines, though a single day never has just one cause.",
        "NVDA": "Down around 5% over the past month even after a strong week, so the three-month line is far choppier than it was: daily swings have roughly doubled. The recent bounce coincides with the data-centre revenue report, while the earlier slide sits near the export-restriction story.",
        "VWCE": "Up about 1.8% over three months, drifting rather than jumping, with no single session moving it more than 1%. That is what a fund holding roughly 3,900 companies tends to look like, and nothing in the recent headlines explains the drift.",
        "VUSA": "Broadly flat over the past month after a firmer quarter, sitting near the middle of its three-month range. There are no ticker headlines for a fund like this, so there is nothing to attribute the move to beyond the broad US market it tracks.",
    ]

    static var discover: [[String: Any]] { [
        ["symbol": "VUAA", "name": "Vanguard S&P 500 UCITS ETF", "category": "Broad US ETF",
         "why": "A euro-friendly way to hold the same 500 US companies your VUSA already tracks, in an accumulating share class.",
         "pros": ["Very low ~0.07% yearly fee", "Reinvests dividends automatically"], "cons": ["Still 100% US, no diversification outside it", "Fully exposed to the US dollar"]],
        ["symbol": "SMH", "name": "VanEck Semiconductor ETF", "category": "Chip-sector ETF",
         "why": "Spreads your NVIDIA interest across the whole chip industry instead of one company.",
         "pros": ["Owns many chipmakers, not just one", "Rides the broad AI-hardware theme"], "cons": ["Concentrated in a single volatile sector", "Higher fee than a broad index fund"]],
        ["symbol": "AMD", "name": "Advanced Micro Devices", "category": "Semiconductor stock",
         "why": "NVIDIA's closest listed competitor in AI and data-centre chips.",
         "pros": ["Direct rival gaining data-centre share", "Growing AI product line"], "cons": ["Single stock, swings hard", "Trades at a high earnings multiple"]],
        ["symbol": "MSFT", "name": "Microsoft", "category": "Large-cap tech",
         "why": "A major buyer of NVIDIA chips and a broad way to hold the AI build-out through software and cloud.",
         "pros": ["Diversified across cloud, software, AI", "Steady profits and a dividend"], "cons": ["Large size limits fast growth", "Priced for continued AI success"]],
    ] }

    /// Not read natively (the AI report is not ported, decided 2026-09-06); kept so the shim answers as the web's does.
    static var portfolioReport: [String: Any] { [
        "summary": "Demo sample: your two holdings are up overall, led by AAPL. Nothing here needs urgent attention; sign in to run a live review on your real portfolio.",
        "holdings": [
            ["symbol": "VWCE", "price": 119.40, "vs_cost_pct": 13.5, "note": "Broad global ETF tracking ~3900 stocks. Up versus your average buy price; no notable fund changes.",
             "fundamentals_read": "As a fund it has no single EPS or P/E; its ~0.22% expense ratio (~€2.20 a year per €1,000) and ~3,900-company spread are what matter, smoothing out any one stock.", "attention": false],
            ["symbol": "AAPL", "price": 214.30, "vs_cost_pct": 19.1, "note": "Up strongly since purchase. Latest earnings beat expectations (demo text).",
             "fundamentals_read": "EPS near 6.1 means about $6.10 earned per share last year; a P/E around 35 means the market pays ~35x earnings, richer than the ~20 typical for big US stocks, so growth is already priced in.", "attention": false],
        ],
        "concentration": "AAPL is a single-company position next to a broad index fund; single stocks swing much harder than diversified ETFs.",
        "currency_exposure": "Both holdings are heavily USD-exposed, while your spending is in EUR, so EUR/USD moves affect your returns.",
        "fees": "VWCE has a low ongoing fee (TER ~0.22%), which is cheap for global exposure.",
        "watchlist": [["symbol": "VUSA", "note": "Tracks the S&P 500; nothing new relevant to your note."]],
        "changes_since_last": "", "nothing_urgent": true,
    ] }
}
