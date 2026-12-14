import Foundation
import Synchronization

/// A7 · multi-market money: `FX_TO_EUR`, `fetchFxRates`, `toBase`, `normalizeCurrencies` and
/// `fixCurrenciesBtn`'s toast (`web/app.html:3329-3457`, `3901-3921`), checked against
/// `fx_vectors.json` (`scratchpad/gen_fx_vectors.mjs` runs the real functions).
///
/// The web converts a foreign row ONCE, in the store: amount → base currency, `currency` → base,
/// and the original "(32906.00 INR)" appended to a transaction's merchant. Every total then reads
/// the converted amount, so nothing downstream converts again — and nothing else does (holdings,
/// debts and bank balances are never touched). Runs at launch and after a bank sync that added
/// rows, as the web's boot and `importBankTransactions` do, and from Review's button.
///
/// The rates are the ECB's via Frankfurter (free, no key): one GET with nothing in it but
/// `from=EUR`. No amount, merchant or currency of the user's leaves the phone.
public enum FX {
    /// Rough EUR per unit; used when the live rates cannot be had.
    public static let staticToEUR: [String: Double] = [
        "EUR": 1, "USD": 0.92, "GBP": 1.17, "CHF": 1.06, "SEK": 0.088, "DKK": 0.134, "NOK": 0.086, "PLN": 0.23,
        "CZK": 0.040, "HUF": 0.0025, "RON": 0.20, "ISK": 0.0068, "CAD": 0.68, "AUD": 0.61, "INR": 0.011,
        "BGN": 0.51, "HRK": 0.133, "TRY": 0.028, "JPY": 0.0060,
        // native since 2026-10-27: the venue currencies holdings are listed in (ARS is left out on purpose: too volatile to guess)
        "HKD": 0.118, "CNY": 0.127, "NZD": 0.55, "SGD": 0.68, "KRW": 0.00067, "TWD": 0.028, "BRL": 0.165, "MXN": 0.05]

    /// The web's URL, as written. It 301s to api.frankfurter.dev/v1, which URLSession follows.
    public static let ratesURL = URL(string: "https://api.frankfurter.app/latest?from=EUR")!

    /// `fetchFxRates`' parse: Frankfurter's units per EUR turned into EUR per unit, EUR = 1.
    /// Nil unless more than five currencies came back (then the static table is used).
    public static func liveMap(_ data: Data) -> [String: Double]? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var m: [String: Double] = ["EUR": 1]
        for (k, v) in (o["rates"] as? [String: Any]) ?? [:] {
            if let n = (v as? NSNumber)?.doubleValue, n > 0 { m[k] = 1 / n }
        }
        return m.count > 5 ? m : nil
    }

    /// The ECB map once this run has fetched it, for code that cannot await (Overview, totals);
    /// nil until then, which means the static table.
    public static var cachedLive: [String: Double]? { liveBox.withLock { $0 } }
    static let liveBox = Mutex<[String: Double]?>(nil)

    static func code(_ c: String?) -> String? { (c?.isEmpty ?? true) ? nil : c!.uppercased() }
    /// `((P&&P.currency)||'EUR').toUpperCase()`
    public static func base(_ profileCurrency: String?) -> String { code(profileCurrency) ?? "EUR" }

    /// `toBase`: `amt` in `cur` → the base currency. Unknown on either side → unchanged.
    public static func toBase(_ amt: Double, _ cur: String?, base profileCurrency: String?, live: [String: Double]?) -> Double {
        let base = base(profileCurrency), cur = code(cur) ?? base
        if cur == base { return amt }
        let fx = live ?? staticToEUR
        guard let re = fx[cur], let rb = fx[base], re != 0, rb != 0 else { return amt }
        return amt * re / rb
    }

    /// `amt` in `from` → `to`; nil when either rate is missing (unlike `toBase`, which then returns it
    /// unchanged and so silently mixes currencies). The live map is tried first, the static table for a code it lacks.
    /// native since 2026-10-27: used by the invest totals, which leave an unconvertible holding out.
    public static func convert(_ amt: Double, from: String, to: String, live: [String: Double]?) -> Double? {
        guard let f = code(from), let t = code(to) else { return nil }
        if f == t { return amt }
        func rate(_ c: String) -> Double? { [live?[c], staticToEUR[c]].lazy.compactMap { $0 }.first { $0 > 0 } }
        guard let rf = rate(f), let rt = rate(t) else { return nil }
        return amt * rf / rt
    }

    /// A euro-denominated threshold in `currency`, from the static table, to two significant figures.
    /// EUR (or unknown) is unchanged. Native-owned since 2026-10-27: a flat €3 means nothing in HUF.
    public static func threshold(_ eur: Double, currency: String?) -> Double {
        guard let c = code(currency), c != "EUR", let r = staticToEUR[c], r > 0, eur > 0 else { return eur }
        let v = eur / r, e = Int(floor(log10(v))) - 1
        return e >= 0 ? (v / pow(10, Double(e))).rounded() * pow(10, Double(e)) : (v * pow(10, Double(-e))).rounded() / pow(10, Double(-e))
    }

    /// `Math.round(x*100)/100`: a half goes toward +∞ (−0.125 → −0.12), unlike `.rounded()`.
    public static func round2(_ x: Double) -> Double {
        let v = x * 100, f = v.rounded(.down)
        return (v - f >= 0.5 ? f + 1 : f) / 100
    }

    /// `fixCurrenciesBtn`'s toast.
    public static func toast(_ n: Int, base profileCurrency: String?) -> String {
        n > 0 ? (n == 1 ? String(localized: "Converted 1 foreign-currency entry to \(profileCurrency?.isEmpty == false ? profileCurrency! : "EUR"). Amounts now count correctly.")
                : String(localized: "Converted \(n) foreign-currency entries to \(profileCurrency?.isEmpty == false ? profileCurrency! : "EUR"). Amounts now count correctly."))
              : String(localized: "Nothing to convert - everything is already in your base currency.")
    }

    /// The idempotency marker `normalizeCurrencies` looks for: "(32906.00 INR)".
    static let marker = try! NSRegularExpression(pattern: "\\([0-9.,]+\\s[A-Z]{3}\\)")

    /// `+x||0` for a stored amount: a number, or a numeric string.
    static func amount(_ v: Any?) -> Double {
        let d: Double
        switch v {
        case let n as NSNumber: d = n.doubleValue
        case let s as String:
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            d = t.isEmpty ? 0 : (Double(t) ?? .nan)
        default: d = .nan
        }
        return d.isNaN ? 0 : d
    }

    /// `s.slice(0, n)` counts UTF-16 units; this never cuts a surrogate pair in half.
    static func slice16(_ s: String, _ n: Int) -> String {
        let u = Array(s.utf16)
        guard u.count > n else { return s }
        var k = n
        if k > 0, UTF16.isLeadSurrogate(u[k - 1]) { k -= 1 }
        return String(decoding: u[..<k], as: UTF16.self)
    }

    /// True when some row is still stored in another currency — the launch path asks for rates
    /// only then (the web asks on every open).
    public static func hasForeign(_ db: JadeDB) -> Bool {
        let b = base(db.profile?.currency)
        return db.transactions.contains { code($0.currency).map { $0 != b } ?? false }
            || db.incomes.contains { code($0.currency).map { $0 != b } ?? false }
    }
}

extension JadeDB {
    /// `normalizeCurrencies`, minus the fetch: converts every transaction and income stored in
    /// a currency both the active rate map (`live`, else the static table) and the base are in.
    /// Idempotent: a converted row carries the base currency. Returns how many rows changed.
    public func normalizingCurrencies(live: [String: Double]?) throws -> (db: JadeDB, count: Int) {
        let fx = live ?? FX.staticToEUR
        var base = "EUR"
        func convertible(_ row: [String: Any]) -> String? {
            let cur = FX.code(row["currency"] as? String) ?? base
            return cur != base && fx[cur] != nil && fx[cur] != 0 && fx[base] != nil && fx[base] != 0 ? cur : nil
        }
        var n = 0
        let db = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            // the stored row, as `P.currency` is: a profile that does not decode still has a currency
            base = FX.base(Self.table(o, "profiles").first?["currency"] as? String)
            var tx = Self.table(o, "transactions")
            for i in tx.indices {
                guard let cur = convertible(tx[i]) else { continue }
                let amt = FX.amount(tx[i]["amount"])
                let conv = FX.round2(FX.toBase(amt, cur, base: base, live: live))
                let orig = "\(JSNumber.toFixed(amt, 2)) \(cur)"
                // truncate the NAME, never the "(amount CUR)" marker: the marker is what keeps this idempotent
                let m = tx[i]["merchant"] as? String ?? ""
                let has = FX.marker.firstMatch(in: m, range: NSRange(m.startIndex..., in: m)) != nil
                tx[i]["amount"] = conv; tx[i]["currency"] = base
                tx[i]["merchant"] = has ? m : FX.slice16(m, max(10, 77 - orig.utf16.count)) + " (" + orig + ")"
                n += 1
            }
            var inc = Self.table(o, "incomes")
            for i in inc.indices {
                guard let cur = convertible(inc[i]) else { continue }
                inc[i]["amount"] = FX.round2(FX.toBase(FX.amount(inc[i]["amount"]), cur, base: base, live: live))
                inc[i]["currency"] = base
                n += 1
            }
            o["transactions"] = tx; o["incomes"] = inc
        })
        return (n > 0 ? db : self, n)
    }
}

/// `FX_LIVE`: fetched once per run of the app and kept; a failure is not kept, so the next
/// conversion asks again. Nil means "use the static table".
public actor FXRates {
    public static let shared = FXRates()
    private var live: [String: Double]?

    public func current(fetch: @Sendable (URL) async throws -> Data = FXRates.get) async -> [String: Double]? {
        if let live { return live }
        if Demo.isOn { return nil }   // A4: the demo is all euros; it asks nothing of anyone
        if let data = try? await fetch(FX.ratesURL), let m = FX.liveMap(data) { live = m; FX.liveBox.withLock { $0 = m } }
        return live
    }

    /// A bare GET on an ephemeral session: no cookies, no cache, nothing but the URL.
    public static let get: @Sendable (URL) async throws -> Data = { url in
        let s = URLSession(configuration: .ephemeral)
        defer { s.finishTasksAndInvalidate() }
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.httpMethod = "GET"
        let (d, resp) = try await s.data(for: r)
        guard let c = (resp as? HTTPURLResponse)?.statusCode, (200..<300).contains(c) else { throw URLError(.badServerResponse) }
        return d
    }
}
