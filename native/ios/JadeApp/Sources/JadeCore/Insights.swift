import Foundation

/// D6 — the insights engine and the treat. Ported from `generateInsights`,
/// `histCatAverages`, `maybeSuggestTreat`, `treatInsight` and `applyTreatAbsolution` in
/// web/app.html, checked against `insights_vectors.json` (the real JS, model stubbed).
///
/// Overview shows the FIRST insight only, as the web does: ranked bad → warn → info →
/// good, with an unlocked treat jumping the queue (it can only exist while the cycle is
/// healthy). The copy lives here, not in the view, so the vector test checks the words.
public struct Insight: Equatable, Sendable {
    public enum Level: Int, Sendable { case bad, warn, info, good }
    public let level: Level
    /// The web's icon name (alert, check, wallet, cart, trend, calendar, coins, or a category's).
    public let icon: String
    public let title: String
    /// Markdown: the web's <strong> is **…** here.
    public let body: String
    /// Only the treat has one, and only the treat can be dismissed.
    public var emoji: String? = nil
    public var isTreat: Bool { emoji != nil }
}

public enum Insights {
    // MARK: - Copy

    static let templates: [String: String] = [
        "ins.short.title": "Spent more than came in",
        "ins.short.body": "**{amt}** more has gone out than came in so far, with **{n} days** to go.",
        "ins.track.titleTight": "Getting tight",
        "ins.track.titleOk": "Left over so far",
        "ins.track.body": "**{amt}** left over with {n} days to go. {tail}",   // Design re-walk 2026-12-14: no per-day figure
        "ins.track.tailTight": "Check what is still to come before spending more.",
        "ins.track.tailOk": "Comfortable at this rhythm.",
        "ins.weekly.title": "Suggested weekly allowance",
        "ins.weekly.body": "Based on your habits: **~{wG}/week groceries** and **~{wE}/week eating out**, keeping a buffer for subscriptions and surprises.",
        "ins.essentials.title": "Essentials-only plan",
        "ins.essentials.body": "Keep groceries to **~{amt}/week** (basics, cook at home) and pause eating out until the new cycle starts {date}.",
        "ins.pace.titleAhead": "Spending ahead of pace",
        "ins.pace.titleUnder": "Under pace, nice",
        "ins.pace.bodyAhead": "You've spent **{amt} more** than the even-pace line for day {n}. Slow down slightly to land on budget.",
        "ins.pace.bodyUnder": "You're **{amt} under** the even-pace line. Keep it up and you'll bank the difference.",
        "ins.catHigh.title": "{cat} trending high",
        "ins.catHigh.body": "On pace for **{proj}** this cycle vs your usual **{avg}** (+{pct}%). Worth a look.",
        "ins.bill.title": "Upcoming bill",
        "ins.bill.body": "{label} of **~{amt}** lands mid-month. Already counted in fixed costs - just don't let it surprise the bank balance.",
        "ins.incomeLow.title": "Income below normal",
        "ins.incomeLow.body": "Only **{amt}** in this cycle vs your usual {usual}. {tail}",
        "ins.incomeLow.tailDue": "Salary was expected around {date} - worth checking.",
        "ins.incomeLow.tailNone": "Fine if salary is pending; otherwise tighten discretionary spend.",
        "ins.salaryPending.title": "Salary not due yet",
        "ins.salaryPending.body": "Salary usually lands on the **last working day** ({date} this month), so income showing low right now is expected.",
        "ins.treat.title": "Treat unlocked",
        "ins.treat.body": "You're on course for **{amt}** left over at the end of the cycle. {treat} ({price}) is on the house. {why}",
    ]

    static func t(_ key: String, _ vars: [String: String] = [:]) -> String {
        vars.reduce(L10n.web(key, english: templates[key]!)) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    /// The web's fmtDate under en-AT: "31 Oct", "30 Sept".
    public static func fmtDate(_ iso: String) -> String {
        guard let d = CalendarDay(iso: iso) else { return "–" }
        return DayText.dm(d)
    }

    /// The last Monday–Friday of a month (`lastWorkingDay`).
    static func lastWorkingDay(year: Int, month: Int) -> CalendarDay {
        var d = CalendarDay.rolled(year: year, month: month + 1, day: 0)
        // serial 0 is 1970-01-01, a Thursday: (serial + 4) % 7 is 0 on a Sunday
        while [0, 6].contains(((d.serial + 4) % 7 + 7) % 7) { d = CalendarDay(serial: d.serial - 1) }
        return d
    }

    // MARK: - The engine

    /// Each category's average over those of the last three cycles that have any spending at all
    /// (a non-excluded transaction in any category). Native diverges from the web since 2026-10-27,
    /// which always divides by three and so reads one month of history as a third of the truth.
    /// No such cycle: all zeros, so the callers' "no history" fallbacks apply.
    static func catAverages(_ db: JadeDB, budget: Budget, today: CalendarDay) -> [String: Double] {
        var sums: [String: Double] = [:], n = 0
        let rule = db.cycleRule
        for offset in [3, 2, 1] {
            let b = CycleBounds.offset(offset, rule: rule, today: today)
            if db.transactions.contains(where: { $0.excluded != true && b.contains(iso: $0.date) }) { n += 1 }
            for k in db.categoryKeys {
                sums[k, default: 0] += db.transactions.filter { $0.excluded != true && $0.category == k && b.contains(iso: $0.date) }
                    .reduce(0) { $0 + $1.amount }
            }
        }
        return sums.mapValues { n > 0 ? $0 / Double(n) : 0 }
    }

    /// Up to five, most urgent first. A treat, when there is one, leads.
    public static func generate(db: JadeDB, today: CalendarDay, treat: Treat.Suggestion? = nil, currency c: String = "€") -> [Insight] {
        guard let p = db.profile else { return [] }
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let budget = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let d = CycleDays.of(bounds, isCurrent: true, today: today)
        let totals = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: budget, categoryKeys: db.categoryKeys)
        // D-founder-28: the hero's own number, never a budget built from the plan
        let ledger = Ledger.of(profile: p, transactions: db.transactions, income: db.incomes, bounds: bounds,
                               previous: CycleBounds.offset(1, rule: db.cycleRule, today: today), categoryKeys: db.categoryKeys, share: budget.share)
        let remaining = ledger.leftOver
        let avg = catAverages(db, budget: budget, today: today)
        let weeksLeft = max(Double(d.left) / 7, 0.15)
        let money = { (v: Double, n: Int) in c + Money.num(v, n) }
        var out: [Insight] = []
        // Walk finding 2 (Flow 15 §2): after a statement that ends early, every "this month" alert is quiet (the
        // missing days may hold spending and the pay). Finding 3: no left-over alert until there is a payment, and
        // none while the pay is still expected.
        let ended = DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: today) != nil
        let anyPayment = !db.transactions.isEmpty

        if ended || !anyPayment || ledger.inIsExpected {
            // nothing to say about this cycle's left over yet
        } else if remaining < 0 {
            out.append(Insight(level: .bad, icon: "alert", title: t("ins.short.title"),
                               body: t("ins.short.body", ["amt": money(abs(remaining), 0), "n": "\(d.left)"])))
        } else {
            let daily = ledger.afterBills / Double(max(d.left, 1)), tight = daily < FX.threshold(8, currency: p.currency)
            out.append(Insight(level: tight ? .warn : .good, icon: tight ? "alert" : "check",
                               title: t(tight ? "ins.track.titleTight" : "ins.track.titleOk"),
                               body: t("ins.track.body", ["amt": money(remaining, 0), "n": "\(d.left)", "daily": money(daily, 2),
                                                          "tail": t(tight ? "ins.track.tailTight" : "ins.track.tailOk")])))
        }
        // `|| 60`: a category with no history (or exactly zero) counts as €60 (scaled to the currency)
        let dflt = FX.threshold(60, currency: p.currency)
        let food = (avg["groceries"] ?? 0) + (avg["eating_out"] ?? 0), all = avg.values.reduce(0, +)
        // the user's own food share of what they spend (raw averages, not the fallbacks), kept in 20-80%
        let share = all > 0 && food > 0 ? min(0.8, max(0.2, food / all)) : 0.5
        let gAvg = (avg["groceries"] ?? 0) != 0 ? avg["groceries"]! : dflt
        let eAvg = (avg["eating_out"] ?? 0) != 0 ? avg["eating_out"]! : dflt
        // refunds can net a category below zero, or the two to zero: an even split says something true (Int(-inf) traps)
        let gShare = gAvg <= 0 || gAvg + eAvg <= 0 ? 0.5 : min(1, gAvg / (gAvg + eAvg))
        // Design pilot walk M6 (2026-12-14): no "suggested weekly allowance": it is the old budget model and, with no
        // data, invented "your habits". D-founder-28: no "essentials only" caution mode either.
        _ = (share, gShare, weeksLeft)
        // D-founder-28: no even-pace line against a plan budget. Overview's pace card (everyday vs usual) is the one pace message.
        let labels = Dictionary(AskContext.chartCategories(db: db, budget: budget).map { ($0.key, $0.label) }, uniquingKeysWith: { a, _ in a })
        for k in db.categoryKeys where !ended {
            let cur = totals.byCategory[k] ?? 0, a = avg[k] ?? 0
            if a < FX.threshold(25, currency: p.currency) || cur < FX.threshold(15, currency: p.currency) { continue }
            let projected = cur / Double(d.passed) * Double(d.total)
            if projected > a * 1.35 {
                out.append(Insight(level: .warn, icon: k, title: t("ins.catHigh.title", ["cat": labels[k] ?? k]),
                                   body: t("ins.catHigh.body", ["proj": money(projected, 0), "avg": money(a, 0), "pct": "\(jsRound((projected / a - 1) * 100))"])))
            }
        }
        let phone = budget.fixedExpenses.first { $0.label.range(of: "phone|mobile|handy|sim|telekom|magenta|drei|yesss", options: [.regularExpression, .caseInsensitive]) != nil }
        if (8..<15).contains(today.day), let phone, phone.amount > 0 {
            out.append(Insight(level: .info, icon: "calendar", title: t("ins.bill.title"),
                               body: t("ins.bill.body", ["label": phone.label, "amt": money(phone.amount, 2)])))
        }
        // not in the cycle the user joined in: its salary landed before they did, and may not be imported
        // (D-founder-31: that cycle is now a full one, so the join day is read from the profile)
        let joinedHere = db.profile?.firstCycleFrom.map { bounds.contains(iso: $0) } ?? false
        if bounds.share == 1, !joinedHere, !ended, totals.income < budget.income * 0.95 {
            // salary paid at month end: do not nag before it is due
            let due = p.salaryTiming == "month_end" ? lastWorkingDay(year: today.year, month: today.month).iso : nil
            if due == nil || today.iso >= due! {
                out.append(Insight(level: .warn, icon: "coins", title: t("ins.incomeLow.title"),
                                   body: t("ins.incomeLow.body", ["amt": money(totals.income, 0), "usual": money(budget.income, 0),
                                                                  "tail": due.map { t("ins.incomeLow.tailDue", ["date": fmtDate($0)]) } ?? t("ins.incomeLow.tailNone")])))
            } else {
                out.append(Insight(level: .info, icon: "coins", title: t("ins.salaryPending.title"),
                                   body: t("ins.salaryPending.body", ["date": fmtDate(due!)])))
            }
        }
        // JS sort is stable: equal levels keep the order they were added in
        out = out.enumerated().sorted { $0.element.level.rawValue != $1.element.level.rawValue
            ? $0.element.level.rawValue < $1.element.level.rawValue : $0.offset < $1.offset }.map(\.element)
        if let treat { out.insert(treatInsight(treat, currency: c), at: 0) }
        return Array(out.prefix(5))
    }

    public static func treatInsight(_ tc: Treat.Suggestion, currency c: String = "€") -> Insight {
        let why = tc.reason.isEmpty ? "" : tc.reason.prefix(1).uppercased() + tc.reason.dropFirst()
        let why2 = why + (why.range(of: "[.!?]$", options: .regularExpression) != nil ? "" : ".")
        return Insight(level: .good, icon: "gift", title: t("ins.treat.title"),
                       body: t("ins.treat.body", ["amt": c + Money.num(Double(tc.surplus), 0), "treat": tc.treat, "price": c + Money.num(tc.estPrice, 2), "why": why2]),
                       emoji: tc.emoji)
    }

    /// JavaScript's Math.round: halves go UP, also below zero (Swift's rounded() goes away from zero).
    static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
}

/// The treat: a small, specific thing the user demonstrably enjoys, offered only when the
/// cycle is healthy and never when a debt matters more. The phone decides IF; a model
/// (Apple's on-device first, the `suggest-treat` edge function only when signed in) picks
/// WHAT from the user's own merchant names — names and categories only, never amounts.
public enum Treat {
    public static let categories = ["eating_out", "groceries", "shopping", "travel", "fitness", "gaming", "gifting"]

    /// What a model is given. Nothing else leaves the phone.
    public struct Ask: Equatable, Sendable {
        public let surplus: Int
        public let cap: Double
        public let merchants: [Merchant]
        public var currency = "EUR"
        public struct Merchant: Equatable, Sendable { public let merchant: String; public let category: String }

        public var body: [String: Any] {
            ["surplus": surplus, "cap": cap, "currency": currency, "lang": L10n.language,
             "recent_merchants": merchants.map { ["merchant": $0.merchant, "category": $0.category] }]
        }
    }

    /// A model's answer, after the phone has checked every field.
    public struct Suggestion: Codable, Equatable, Sendable {
        public let treat: String
        public let emoji: String
        public let estPrice: Double
        public let reason: String
        public let category: String
        public let surplus: Int
    }

    /// Shown → the 7-day cooldown and the 5-day guilt-free window start. The web's
    /// `finly_treat_<user>` record, field for field (`ts` in milliseconds).
    public struct Record: Codable, Equatable, Sendable {
        public var ts: Double
        public var cycleStart: String
        public var category: String
        public var cap: Double
        public var tagged: String?
        enum CodingKeys: String, CodingKey { case ts, cycleStart = "cycle_start", category, cap, tagged }
        public init(ts: Double, cycleStart: String, category: String, cap: Double, tagged: String? = nil) {
            self.ts = ts; self.cycleStart = cycleStart; self.category = category; self.cap = cap; self.tagged = tagged
        }
    }

    /// Whether to ask a model at all, and with what. Nil is the normal answer.
    public static func ask(db: JadeDB, record: Record?, today: CalendarDay, now: Date) -> Ask? {
        guard let p = db.profile else { return nil }
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let budget = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let d = CycleDays.of(bounds, isCurrent: true, today: today)
        guard d.passed >= 8 else { return nil }   // a week in, or it is noise
        // D-founder-28, ledger against ledger: what is projected to be left at the cycle's end — left over now, minus the
        // bills still to come, minus the everyday spending a usual cycle still does from today, minus the savings goal.
        // No usual history, or pay still expected: no treat (never a guess).
        let ledger = Ledger.of(profile: p, transactions: db.transactions, income: db.incomes, bounds: bounds,
                               previous: CycleBounds.offset(1, rule: db.cycleRule, today: today), categoryKeys: db.categoryKeys, share: budget.share)
        // walk finding 2: after a statement that ends early the left over is overstated: no treat
        guard !ledger.inIsExpected,
              DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: today) == nil,
              let curve = Pace.typicalCurve(Categories.everydayRows(db.transactions, overrides: p.categoryGroups), rule: db.cycleRule, today: today),
              let usualNow = Pace.usualByNow(curve, days: d) else { return nil }
        let usualRest = max(0, curve[min(d.total - 1, curve.count - 1)] - usualNow)
        let surplus = Insights.jsRound(ledger.leftOver - ledger.stillToCome.reduce(0) { $0 + $1.amount } - usualRest - ledger.savingsGoal)
        guard Double(surplus) >= FX.threshold(15, currency: p.currency) else { return nil }
        // debt first, always — a debt the user is OWED is not one
        guard !db.debts.contains(where: { !$0.isOwed && $0.balance > 0 && $0.balance > 3 * Double(surplus) }) else { return nil }
        if let r = record, now.timeIntervalSince1970 * 1000 - r.ts < 7 * 864e5 || r.cycleStart == bounds.start.iso { return nil }
        let cap = min(FX.threshold(10, currency: p.currency), (Double(surplus) * 0.10 * 100).rounded() / 100)
        guard cap >= FX.threshold(1, currency: p.currency) else { return nil }
        var seen = Set<String>(), rm: [Ask.Merchant] = []
        for t in AskContext.loadOrder(db.transactions) where t.excluded != true && categories.contains(t.category) {
            let m = t.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !m.isEmpty, seen.insert(m.lowercased()).inserted else { continue }
            rm.append(.init(merchant: String(m.prefix(60)), category: t.category))
            if rm.count >= 15 { break }
        }
        return rm.isEmpty ? nil : Ask(surplus: surplus, cap: cap, merchants: rm, currency: String((p.currency ?? "EUR").prefix(3)))
    }

    /// A model's answer as it came back: every field may be missing or wrong.
    public struct Raw: Sendable {
        public var treat, emoji: String?
        public var estPrice: Double?
        public var reason, category: String?
        public init(treat: String?, emoji: String?, estPrice: Double?, reason: String?, category: String?) {
            self.treat = treat; self.emoji = emoji; self.estPrice = estPrice; self.reason = reason; self.category = category
        }
    }

    /// Never trust a model's shapes or ranges (the same posture as AI actions).
    public static func clean(_ raw: Raw, ask: Ask) -> Suggestion? {
        let (treat, emoji, estPrice, reason, category) = (raw.treat, raw.emoji, raw.estPrice, raw.reason, raw.category)
        guard let treat, !treat.isEmpty else { return nil }
        let e = emoji ?? ""
        let pictographic = e.range(of: "^\\p{Extended_Pictographic}", options: .regularExpression) != nil
        let words = (reason ?? "").split(separator: /\s+/, omittingEmptySubsequences: false).prefix(12).joined(separator: " ")
        let price = estPrice.flatMap { $0 > 0 ? $0 : nil } ?? ask.cap   // the web's `+x || cap`
        return Suggestion(treat: utf16Prefix(treat, 60),
                          emoji: pictographic ? utf16Prefix(e, 4) : "🎁",
                          estPrice: min(ask.cap, max(FX.threshold(0.5, currency: ask.currency), price)),
                          reason: utf16Prefix(words, 90),
                          category: categories.contains(category ?? "") ? category! : "eating_out",
                          surplus: ask.surplus)
    }

    /// JS `slice` counts UTF-16 units; never split a pair in half.
    static func utf16Prefix(_ s: String, _ n: Int) -> String {
        var out = "", count = 0
        for ch in s { let w = ch.utf16.count; if count + w > n { break }; out.append(ch); count += w }
        return out
    }

    /// The `suggest-treat` reply → a checked suggestion. `{"treat": null}` is a valid "nothing".
    public static func parse(_ data: Data, ask: Ask) -> Suggestion? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let tr = o["treat"] as? [String: Any] else { return nil }
        return clean(Raw(treat: tr["treat"].map { "\($0)" }, emoji: tr["emoji"] as? String, estPrice: (tr["est_price"] as? NSNumber)?.doubleValue,
                         reason: tr["reason"] as? String, category: tr["category"] as? String), ask: ask)
    }

    /// The guilt-free tag: within five days of a shown treat, ONE matching row (same
    /// category, at most 1.5× the cap) — the earliest — and never a second.
    public static func absolution(record r: Record?, transactions: [Transaction], timeZone: TimeZone = .current) -> String? {
        guard let r, r.tagged == nil, !r.category.isEmpty else { return nil }
        let from = CalendarDay.today(Date(timeIntervalSince1970: r.ts / 1000), in: timeZone).iso
        let until = CalendarDay.today(Date(timeIntervalSince1970: (r.ts + 5 * 864e5) / 1000), in: timeZone).iso
        let cap = r.cap > 0 ? r.cap : 10
        return AskContext.loadOrder(transactions)
            // amount > 0: native stores money back negative, and a refund is not a treat
            .filter { $0.excluded != true && $0.treatOk != true && $0.amount > 0 && $0.category == r.category && $0.date >= from && $0.date <= until && $0.amount <= cap * 1.5 }
            .enumerated().min { $0.element.date != $1.element.date ? $0.element.date < $1.element.date : $0.offset < $1.offset }?.element.id
    }
}

/// The phone's own treat model (Apple's, in JadeUI). Nil when it cannot or will not answer.
public protocol LocalTreatSuggester: Sendable {
    var isAvailable: Bool { get }
    func suggest(_ ask: Treat.Ask) async -> Treat.Raw?
}

extension JadeDB {
    /// Marks one row guilt-free (`treat_ok`), leaving every other field as stored.
    public func settingTreatOK(transactionID id: String) throws -> JadeDB {
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "transactions")
            for i in table.indices where table[i]["id"] as? String == id { table[i]["treat_ok"] = true }
            object["transactions"] = table
        }
        return try JadeDB(plaintext: edited)
    }
}
