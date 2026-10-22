import Foundation

/// G9 — the Subscriptions audit, ported from `normalizeMerchant`, `detectSubscriptions`,
/// `setSubOverride` and `excludeSubscription` in web/app.html. Derived from transactions;
/// its only table is `subscription_overrides` (merchant key → "excluded" | "included").
/// Checked against subs_vectors.json (`scratchpad/gen_subs_vectors.mjs` runs the real JS).
public enum Subscriptions {
    public struct Sub: Sendable, Equatable, Identifiable {
        public let key: String
        public let label: String
        /// Total charged ÷ distinct months seen, to the cent.
        public let monthly: Double
        /// The upper median of the charges.
        public let perCharge: Double
        public let count: Int
        public let months: Int
        public let lastDate: String
        public let lastAmount: Double
        /// The latest charge is over 12% above every earlier one ("price up").
        public let crept: Bool
        public let isSubCat: Bool
        public var id: String { key }
    }

    /// `normalizeMerchant(m)`: lower-case, digits # * dropped, spaces squeezed, 28 characters.
    public static func key(_ merchant: String) -> String {
        let s = merchant.lowercased().replacingOccurrences(of: "[0-9#*]", with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        // `.slice(0,28)` counts UTF-16 units, as JS does
        return String(decoding: Array(s.utf16.prefix(28)), as: UTF16.self)
    }

    /// `detectSubscriptions()`: a merchant is recurring when it is filed under Subscriptions
    /// (or forced in), or when it has 2+ charges across 2+ months within a 12% spread.
    /// Natively also skips money IN (refunds and credits are negative rows here; the web's
    /// TX has none) and rows feeding a debt.
    public static func detect(_ db: JadeDB) -> [Sub] {
        let ovr = db.subscriptionOverrides
        var groups: [String: [Transaction]] = [:], order: [String] = [], seen = Set<String>()
        for t in db.transactions where t.excluded != true && t.amount > 0 && t.debtLinked == nil {
            let k = key(t.merchant)
            guard !k.isEmpty, seen.insert("\(k)|\(t.date)|\(JSNumber.toFixed(t.amount, 2))").inserted else { continue }
            if groups[k] == nil { order.append(k) }
            groups[k, default: []].append(t)
        }
        var subs: [Sub] = []
        for k in order {
            let txns = groups[k]!
            if ovr[k] == "excluded" { continue }
            let months = Set(txns.map { String($0.date.prefix(7)) }).count
            let isSubCat = txns.contains { $0.category == "subscriptions" } || ovr[k] == "included"
            if !isSubCat && (txns.count < 2 || months < 2) { continue }
            let amts = txns.map(\.amount).sorted()
            let median = amts[amts.count / 2]
            let spread = amts.count > 1 ? (amts.last! - amts[0]) / max(median, 0.01) : 0
            if !isSubCat && spread > 0.12 { continue }
            let last = txns.reduce(txns[0]) { $1.date > $0.date ? $1 : $0 }
            let total: Double = txns.reduce(0) { $0 + $1.amount }
            let monthly: Double = (total / Double(months) * 100).rounded() / 100
            let prevMax: Double? = txns.filter { $0.date < last.date }.map(\.amount).max()
            let crept: Bool = prevMax.map { last.amount > $0 * 1.12 } ?? false
            subs.append(Sub(key: k, label: txns[0].merchant, monthly: monthly, perCharge: median, count: txns.count,
                            months: months, lastDate: last.date, lastAmount: last.amount,
                            crept: crept, isSubCat: isSubCat))
        }
        // JS sort is stable: equal totals keep first-seen order
        let ranked = subs.enumerated().sorted { (a, b) -> Bool in
            a.element.monthly != b.element.monthly ? a.element.monthly > b.element.monthly : a.offset < b.offset
        }
        return ranked.map(\.element)
    }

    /// `pctOfBudget`: the recurring total against the discretionary cycle budget, rounded.
    public static func pctOfBudget(_ total: Double, budget: Budget) -> Int {
        budget.ccBudget > 0 ? Int((total / budget.ccBudget * 100 + 0.5).rounded(.down)) : 0
    }
}

extension JadeDB {
    /// `SUBOVR`, as merchant key → status.
    public var subscriptionOverrides: [String: String] {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [:] }
        var m: [String: String] = [:]
        for r in Self.table(o, "subscription_overrides") {
            if let k = r["merchant_key"] as? String, let s = r["status"] as? String { m[k] = s }
        }
        return m
    }

    /// `setSubOverride(key, status)`: one row per key (upsert); nil removes it — the way back.
    public func settingSubOverride(_ key: String, _ status: String?) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var rows = Self.table(o, "subscription_overrides").filter { $0["merchant_key"] as? String != key }
            if let status { rows.append(["id": UUID().uuidString.lowercased(), "merchant_key": key, "status": status]) }
            o["subscription_overrides"] = rows
        })
    }
}
