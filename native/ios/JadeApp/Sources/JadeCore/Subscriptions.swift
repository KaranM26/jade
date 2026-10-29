import Foundation

/// G9 — the Subscriptions audit, ported from `normalizeMerchant`, `detectSubscriptions`,
/// `setSubOverride` and `excludeSubscription` in web/app.html. Derived from transactions;
/// its only table is `subscription_overrides` (merchant key → "excluded" | "included").
/// Checked against subs_vectors.json (`scratchpad/gen_subs_vectors.mjs` runs the real JS).
public enum Subscriptions {
    public struct Sub: Sendable, Equatable, Identifiable {
        public let key: String
        public let label: String
        /// The usual charge turned into a monthly equivalent by its cadence (annual ÷ 12), to the cent.
        public let monthly: Double
        /// Days between charges (7, 30.44, 91.31 or 365.25); nil with fewer than two charge days.
        public let cadenceDays: Double?
        /// The latest charge is within 1.5 cadences (plus a week) of today. Cancelled ones go quiet.
        public let active: Bool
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
    /// Native diverges from the web (2026-10-27), on cadence and on the monthly figure:
    /// - Events (classification only): walking the merchant's charges by date, a charge joins the
    ///   current event if it is <= 5 days after that event's FIRST charge, else it starts a new one
    ///   (no chaining, so charges every 2-3 days cannot collapse into one). Events are dated at
    ///   their first charge and worth their largest charge.
    /// - Band from the LOWER median gap between events (a skipped month must not read as quarterly): <= 10 days frequent, <= 45 monthly,
    ///   <= 135 quarterly (91.31), else annual (365.25); under two events it is a single charge
    ///   (assumed monthly). A non-category merchant needs 2+ events over 2+ months, a spread <= 12%
    ///   over raw amounts, and must not be frequent (a bakery visited often is not a subscription).
    /// - `monthly` is what it costs now: the latest charge at its cadence, so a price rise shows at once
    ///   and a skipped month does not lower it. A real double charge in a month reads as the single price
    ///   (the list still shows the charge count). Single = total; frequent = total / (span + usual gap) x 30.44
    ///   (no single price); monthly = the last event's largest charge; quarterly/annual = that x 30.44 / cadence.
    /// - `count`, `perCharge` (median), `lastDate`/`lastAmount` and `months` are over raw charges;
    ///   `crept` compares the last event with the largest earlier one. `active` drops a cancelled one.
    public static func detect(_ db: JadeDB, today: CalendarDay) -> [Sub] {
        let ovr = db.subscriptionOverrides
        var groups: [String: [Transaction]] = [:], order: [String] = [], seen = Set<String>()
        // Flow 12: a split receipt (rows in several categories) is a shop visit, never a subscription
        var parts: [String: Int] = [:]
        for t in db.transactions { if let r = t.receiptID { parts[r, default: 0] += 1 } }
        for t in db.transactions where t.excluded != true && t.amount > 0 && t.debtLinked == nil && (t.receiptID.map { parts[$0] == 1 } ?? true) {
            let k = key(t.merchant)
            guard !k.isEmpty, seen.insert("\(k)|\(t.date)|\(JSNumber.toFixed(t.amount, 2))").inserted else { continue }
            if groups[k] == nil { order.append(k) }
            groups[k, default: []].append(t)
        }
        var subs: [Sub] = []
        for k in order {
            let txns = groups[k]!
            if ovr[k] == "excluded" { continue }
            if txns.allSatisfy({ $0.category == "cash" }) && ovr[k] != "included" { continue }   // an ATM habit is not a subscription
            let isSubCat = txns.contains { $0.category == "subscriptions" } || ovr[k] == "included"
            let raw = txns.sorted { $0.date < $1.date }   // stable: same-day ties keep their order
            // events: <= 5 days after the event's FIRST charge, no chaining
            var events: [(date: String, serial: Int?, amount: Double)] = []
            var firstSer: Int? = nil
            for t in raw {
                let sr = CalendarDay(iso: t.date)?.serial
                if let sr, let f = firstSer, sr - f <= 5, !events.isEmpty { events[events.count - 1].amount = max(events[events.count - 1].amount, t.amount) }
                else { events.append((t.date, sr, t.amount)); firstSer = sr }
            }
            func upperMedian(_ g: [Int]) -> Int? { g.isEmpty ? nil : g.sorted()[g.count / 2] }
            func lowerMedian(_ g: [Int]) -> Int? { g.isEmpty ? nil : g.sorted()[(g.count - 1) / 2] }
            let evDays = events.compactMap(\.serial)
            let eventGap = lowerMedian(zip(evDays, evDays.dropFirst()).map { $1 - $0 }.filter { (1...400).contains($0) })
            enum Band { case single, frequent, monthly, quarterly, annual }
            let band: Band = eventGap.map { $0 <= 10 ? .frequent : $0 <= 45 ? .monthly : $0 <= 135 ? .quarterly : .annual } ?? .single
            let months = Set(raw.map { String($0.date.prefix(7)) }).count
            if !isSubCat {
                if events.count < 2 || months < 2 || band == .frequent { continue }
                // stable (spread ≤ 12%), or a stable history of 2+ events then ONE price RISE of at most 60% that has
                // held: a price rise must not drop a subscription off the list (a fall is a shop, not a subscription)
                func stable(_ x: ArraySlice<Double>) -> Bool { let a = x.sorted(); return (a.last! - a[0]) / max(a[a.count / 2], 0.01) <= 0.12 }
                let amts = events.map(\.amount)
                func rise(_ k: Int) -> Bool {
                    let was = amts[..<k].max()!, now = amts[k...].min()!
                    return stable(amts[..<k]) && stable(amts[k...]) && now > was && now <= was * 1.6
                }
                if !stable(amts[...]) && !(2..<max(2, amts.count)).contains(where: rise) { continue }
            }
            let rawDays = raw.compactMap { CalendarDay(iso: $0.date)?.serial }
            let rawGap = upperMedian(zip(rawDays, rawDays.dropFirst()).map { $1 - $0 }.filter { $0 >= 1 }) ?? eventGap ?? 1
            let total = raw.reduce(0) { $0 + $1.amount }
            let span = Double((rawDays.last ?? 0) - (rawDays.first ?? 0))
            let cadence: Double?
            var monthly: Double
            switch band {
            case .single: cadence = nil; monthly = total
            case .frequent: cadence = Double(rawGap); monthly = total / (span + Double(rawGap)) * 30.44
            case .monthly:   // the latest price, times charges a month when it bills more than monthly (1st + 15th = ×2)
                cadence = 30.44
                // only when it is the pattern (≥ 3/4 of gaps ≤ 20 days), not one extra charge in a month
                let gaps = zip(evDays, evDays.dropFirst()).map { $1 - $0 }.filter { (1...400).contains($0) }
                let short = gaps.filter { $0 <= 20 }
                let perMonth = !gaps.isEmpty && short.count * 4 >= gaps.count * 3
                    ? max(1, (30.44 / Double(short.sorted()[(short.count - 1) / 2])).rounded()) : 1
                monthly = events[events.count - 1].amount * perMonth
            case .quarterly: cadence = 91.31; monthly = events[events.count - 1].amount * 30.44 / 91.31
            case .annual: cadence = 365.25; monthly = events[events.count - 1].amount * 30.44 / 365.25
            }
            monthly = (monthly * 100).rounded() / 100
            let amts = raw.map(\.amount).sorted()
            let median = amts[amts.count / 2]
            let last = raw[raw.count - 1]
            let lastSer = rawDays.last ?? today.serial
            let active = today.serial - lastSer <= Int(((cadence ?? 30.44) * 1.5).rounded()) + 7
            let prevMax: Double? = events.dropLast().map(\.amount).max()
            let crept: Bool = prevMax.map { events[events.count - 1].amount > $0 * 1.12 } ?? false
            subs.append(Sub(key: k, label: txns[0].merchant, monthly: monthly, cadenceDays: cadence, active: active, perCharge: median, count: raw.count,
                            months: months, lastDate: last.date, lastAmount: last.amount,
                            crept: crept, isSubCat: isSubCat))
        }
        // active first, then dearest first; ties keep first-seen order
        let ranked = subs.enumerated().sorted { (a, b) -> Bool in
            a.element.active != b.element.active ? a.element.active
                : a.element.monthly != b.element.monthly ? a.element.monthly > b.element.monthly : a.offset < b.offset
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
