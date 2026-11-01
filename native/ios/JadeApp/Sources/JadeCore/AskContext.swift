import Foundation

// ══════════════════════════════════════════════════════════════════════
// Flow 05 §6 · the one place the product sends financial data anywhere.
//
// Port of `buildAIContext()` in web/app.html: a computed SUMMARY, never the
// ledger. Checked line for line against context_vectors.json, generated from
// the real JS by scratchpad/gen_context_vectors.mjs.
//
// The native store does decode holdings and the watchlist, but they are
// deliberately left OUT of the model context, as are the tables it does not
// decode (pantry, debts, upcoming, modules, moods). Leaving lines out narrows
// what leaves the device and never widens it. Every
// line that IS sent is byte-identical to the web's. Any widening of this
// context is a privacy-policy change, not a refactor: it is Karan's call.
// ══════════════════════════════════════════════════════════════════════

public enum AskContext {

    /// Lines the web sends that this port deliberately does not, by prefix.
    /// The vector test removes exactly these from the JS output and then
    /// demands equality, so a new omission has to be declared here to pass.
    public static let omittedLinePrefixes = ["Available app modules the assistant can enable:"]

    public static func build(db: JadeDB, today: CalendarDay) -> String? {
        guard let p = db.profile else { return nil }
        let b = Budget(profile: p)
        let cur = currencySymbol(p.currency)
        var lines: [String] = []

        // Only what is set — an unset country or currency is left out rather than
        // sent as "undefined" (fixed on both sides 2026-10-21). EUR is the same
        // fallback the currency symbol uses.
        let curCode = (p.currency?.isEmpty == false ? p.currency : nil) ?? "EUR"
        let hasCountry = p.country?.isEmpty == false
        var parts: [String] = []
        if hasCountry, let c = p.country { parts.append("country \(countries[c] ?? c)") }
        parts.append("currency \(curCode)")
        if let a = p.ageBand, !a.isEmpty { parts.append("age \(a)") }
        if let g = p.goal, !g.isEmpty { parts.append("primary goal: \(goals[g] ?? g)") }
        lines.append("User demographics: \(parts.joined(separator: ", ")). Use the \(curCode) currency\(hasCountry ? " and norms of their country" : "") in answers.")

        let fx = b.fixedExpenses.map { "\($0.label) \(cur)\(JSNumber.string($0.amount))" }.joined(separator: ", ")
        lines.append("User profile: income \(cur)\(JSNumber.string(b.income))/mo, fixed costs: \(fx.isEmpty ? "none set" : fx) (total \(cur)\(JSNumber.string(b.fixed))), invest goal \(cur)\(JSNumber.string(b.investGoal)). Discretionary cycle budget: \(cur)\(JSNumber.toFixed(b.ccBudget, 2)) (billing cycle starts day \(b.cycleDay)).")

        if b.chartsIncludeFixed {
            lines.append("Chart setting: fixed costs ARE blended into the cycle totals and charts below (budget shown is income minus invest goal, \(cur)\(JSNumber.toFixed(b.viewBudget, 0))).")
        } else {
            lines.append("Chart setting: fixed costs are NOT included in cycle totals/charts (discretionary only). The user can ask you to change this.")
        }
        if p.salaryTiming == "month_end" {
            lines.append("Salary timing: the user is paid on the LAST WORKING DAY of the month (this month: \(lastWorkingDay(year: today.year, month: today.month).iso)). Low income figures before that date are normal and expected, never a concern.")
        }

        // computeCycles(): c1 (three back) … c4 (current), oldest first.
        let cats = chartCategories(db: db, budget: b), rule = db.cycleRule
        for offset in stride(from: 3, through: 0, by: -1) {
            let bounds = CycleBounds.offset(offset, rule: rule, today: today)
            let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds,
                                 budget: b, categoryKeys: db.categoryKeys)
            let top = breakdown(cats: cats, totals: t.byCategory, cur: cur)
            lines.append("\(offset == 0 ? "CURRENT cycle" : "Cycle") (\(period(bounds))): spent \(cur)\(JSNumber.toFixed(t.spent, 0)) of \(cur)\(JSNumber.toFixed(b.with(extra: db.extraBudget(for: bounds)).sharing(bounds).viewBudget, 0)) budget, income \(cur)\(JSNumber.toFixed(t.income, 0)). Breakdown: \(top.isEmpty ? "none" : top).")
        }
        let d = CycleDays.of(CycleBounds.offset(0, rule: rule, today: today), isCurrent: true, today: today)
        lines.append("Today is day \(d.passed) of \(d.total) in the current cycle (\(d.left) days left).")

        // TX is loaded `.order('date', desc)`. Excluded rows (transfers, card
        // bills) are not purchases — fixed on both sides 2026-10-21.
        let groceries = loadOrder(db.transactions).filter { $0.category == "groceries" && $0.excluded != true }.prefix(10)
            .map { "\($0.merchant) \(cur)\(JSNumber.toFixed($0.amount, 0)) (\($0.date))" }
            .joined(separator: ", ")
        if !groceries.isEmpty { lines.append("Recent grocery purchases: \(groceries).") }
        return lines.joined(separator: "\n")
    }

    // MARK: - The pieces it reads

    /// `chartCats()`: built-ins, then custom, then Fixed costs when blended.
    static func chartCategories(db: JadeDB, budget: Budget) -> [(key: String, label: String)] {
        var out = Categories.builtIn.map { (key: $0, label: Categories.label($0)) }
        out += db.customCategories.map { (key: $0.key, label: $0.label) }
        if budget.chartsIncludeFixed { out.append((key: Categories.fixedCostsKey, label: Categories.label(Categories.fixedCostsKey))) }
        return out
    }

    /// `top` in buildAIContext: chart categories with spend, largest first.
    static func breakdown(cats: [(key: String, label: String)], totals: [String: Double], cur: String) -> String {
        struct Row { let index: Int; let label: String; let total: Double }
        var rows: [Row] = []
        for (i, c) in cats.enumerated() {
            let total = totals[c.key] ?? 0
            if total > 0 { rows.append(Row(index: i, label: c.label, total: total)) }
        }
        // JS sort is stable: equal totals keep chart order.
        rows.sort { a, b in a.total != b.total ? a.total > b.total : a.index < b.index }
        return rows.map { "\($0.label) \(cur)\(JSNumber.toFixed($0.total, 0))" }.joined(separator: ", ")
    }

    /// Date-descending, stable over the store's own order.
    static func loadOrder(_ tx: [Transaction]) -> [Transaction] {
        tx.enumerated().sorted { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }
            .map(\.element)
    }

    /// `"Sept 1 – Sept 30"`. The short names are the ones Node's ICU gives for
    /// `en-AT` (the vectors' source) — Apple's formatter says "Sep", so the list
    /// is written out rather than formatted.
    public static let shortMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]
    /// The same span for a person to read: the web's "Oct 1 – Oct 31" in English, "1. Okt. – 31. Okt." in German.
    public static func periodLabel(_ b: CycleBounds) -> String {
        L10n.isGerman ? "\(DayText.dm(b.start)) – \(DayText.dm(b.end))" : period(b)
    }
    public static func period(_ b: CycleBounds) -> String {
        "\(shortMonths[b.start.month - 1]) \(b.start.day) – \(shortMonths[b.end.month - 1]) \(b.end.day)"
    }

    /// `lastWorkingDay(y,m)`: the month's last day, stepped back off a weekend.
    static func lastWorkingDay(year: Int, month: Int) -> CalendarDay {
        var day = CalendarDay.rolled(year: year, month: month + 1, day: 0)
        while true {
            // 1970-01-01 (serial of its own) was a Thursday.
            let weekday = ((day.serial - CalendarDay(year: 1970, month: 1, day: 1).serial) % 7 + 7 + 4) % 7 // 0 = Sunday
            if weekday != 0 && weekday != 6 { return day }
            day = CalendarDay(serial: day.serial - 1)
        }
    }

    /// `CURRENCY_SYMBOLS[P.currency] || ((P.currency||'EUR')+' ')`.
    public static func currencySymbol(_ code: String?) -> String {
        if let code, let s = currencySymbols[code] { return s }
        return (code ?? "EUR") + " "
    }
    static let currencySymbols = ["EUR": "€", "USD": "$", "GBP": "£", "CHF": "CHF ", "SEK": "kr ", "DKK": "kr ",
                                  "NOK": "kr ", "PLN": "zł ", "CZK": "Kč ", "HUF": "Ft ", "RON": "lei ",
                                  "ISK": "kr ", "CAD": "$", "AUD": "$", "INR": "₹"]
    static let goals = ["budgeting": "Get spending under control", "bills": "Bills & subscriptions", "saving": "Build savings",
                        "debt": "Pay off debt", "investing": "Start investing"]
    static let countries: [String: String] = Dictionary(uniqueKeysWithValues: BankRail.countries.map { ($0.code, $0.name) } + [("OTHER", "Other")])
}

extension Categories {
    static let english = ["eating_out": "Eating out", "groceries": "Groceries", "subscriptions": "Subscriptions",
                          "shopping": "Shopping", "travel": "Travel", "fitness": "Fitness", "gambling": "Gambling",
                          "gaming": "Gaming", "gifting": "Gifting", "other": "Other", "fixed_costs": "Fixed costs"]
    /// What a category means, for a model choosing one (the on-device prompts). A key with no
    /// note is its own label.
    public static func hint(_ key: String) -> String {
        switch key {
        case "cash": return "cash withdrawn at an ATM or counter"
        case "household": return "cleaning, toiletries, drugstore and household goods"
        case "bills": return "electricity, gas, heating, phone, internet, TV licence, insurance, rent and bank fees"
        case "health": return "pharmacy, doctor, dentist, hospital, optician and therapy"
        case "transport": return "public transport in town, taxis and ride-hailing, fuel, parking, tolls and car costs"
        case "travel": return "trips: flights, long-distance trains and buses, hotels and car hire"
        default: return label(key)
        }
    }

    /// `catLabel`: a built-in's name in the app's language (the web's cat.* strings), a custom
    /// category's own name, else the key.
    public static func label(_ key: String) -> String {
        if key == "cash" { return String(localized: "Cash") }   // native-only: the web has no cat.cash
        if key == "household" { return String(localized: "Household") }   // native-only (2026-10-29): Flow 12
        if key == "bills" { return String(localized: "Bills") }             // native-only (2026-10-29)
        if key == "health" { return String(localized: "Health") }
        if key == "transport" { return String(localized: "Transport") }
        if let en = english[key] {
            return L10n.web("cat." + key, english: en)
        }
        return CategoryRegistry.custom(key)?.label ?? key
    }
}

/// Money with the sign in front of the currency: "−€24", never "€-24". Spending CAN go
/// below zero natively — money back counts in the cycle it arrives (decided 2026-10-22),
/// so a refund landing after its purchase's cycle closed makes this cycle net negative.
///
/// Numbers on screen follow the phone's own number format (Karan, 2026-10-29: "€1.560" in Germany,
/// "€1,560" in the US): `locale` is set to `Locale.current` at launch, so grouping and the decimal
/// mark match every other app — including the iPhone's Number Format setting. The rounding stays
/// the web's `toFixed`; only the separators change. Left nil (the tests, the AI's context, backups,
/// matching keys), numbers print the web's plain "1560.50".
public enum Money {
    nonisolated(unsafe) public static var locale: Locale?

    public static func text(_ v: Double, _ currency: String, digits: Int = 0) -> String {
        let s = JSNumber.toFixed(abs(v), digits)
        return (v < 0 && Double(s) != 0 ? "−" : "") + currency + num(abs(v), digits)
    }

    /// `toFixed(v, digits)` in the phone's format: "2470" → "2.470" / "2,470" / "2 470".
    public static func num(_ v: Double, _ digits: Int = 0, locale: Locale? = Money.locale) -> String {
        let plain = JSNumber.toFixed(v, digits)
        guard let locale, let d = Decimal(string: plain) else { return plain }
        return d.formatted(.number.locale(locale).precision(.fractionLength(digits)))
    }
}

/// JavaScript's number-to-string rules, where the context depends on them.
public enum JSNumber {
    /// `${n}` — integers print without a fraction; anything else uses the
    /// shortest round-tripping form, which Swift's `description` shares.
    public static func string(_ x: Double) -> String {
        if x == x.rounded(), abs(x) < 1e21 { return x == 0 ? "0" : String(Int64(x)) }
        return x.description
    }

    /// `Number.prototype.toFixed`: on an exact tie it picks the LARGER
    /// magnitude (12.5 → "13"), where printf rounds half-to-even (→ "12").
    /// Works on the double's exact decimal expansion, so a value like 1.005
    /// (really 1.00499…) rounds down exactly as the JS does.
    public static func toFixed(_ x: Double, _ digits: Int) -> String {
        let neg = x < 0                                      // JS: (-0.4).toFixed(0) is "-0", (-0).toFixed(0) is "0"
        let exact = String(format: "%.60f", abs(x))          // the binary value, written out
        let parts = exact.split(separator: ".", omittingEmptySubsequences: false)
        var intDigits = Array(parts[0]).map { Int(String($0))! }
        let frac = Array(parts.count > 1 ? parts[1] : "").map { Int(String($0))! }
        var keep = Array(frac.prefix(digits))
        let rest = Array(frac.dropFirst(digits))
        if let first = rest.first, first >= 5 {               // >= half (ties included) → round up
            var i = keep.count - 1
            var carry = 1
            while carry == 1 && i >= 0 { keep[i] += 1; if keep[i] == 10 { keep[i] = 0; i -= 1 } else { carry = 0 } }
            if carry == 1 {
                var j = intDigits.count - 1
                while carry == 1 && j >= 0 { intDigits[j] += 1; if intDigits[j] == 10 { intDigits[j] = 0; j -= 1 } else { carry = 0 } }
                if carry == 1 { intDigits.insert(1, at: 0) }
            }
        }
        let intStr = intDigits.map(String.init).joined()
        let body = digits > 0 ? intStr + "." + keep.map(String.init).joined() : intStr
        return (neg ? "-" : "") + body
    }
}
