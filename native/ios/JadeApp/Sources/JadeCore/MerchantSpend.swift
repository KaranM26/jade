import Foundation

/// History → By merchant: one calendar month, per shop. Native only, read only, nothing stored:
/// a shop's name is worked out from the merchant string each time. Separate from `Corrections.key`,
/// which rules and exclusions are written against and must stay as it is.
///
/// Counts what `HistoryCharts.period` counts, so a month's groups add up to its chart bar: excluded
/// rows are out, money back (a negative row) nets against the shop, income is what is left of `incomes`.
public enum MerchantSpend {
    public struct Identity: Equatable, Sendable { public let key: String, label: String }

    public struct Group: Equatable, Sendable, Identifiable {
        public let key: String, label: String
        public let spent: Double, received: Double
        /// Visits: a split receipt is one.
        public let count: Int
        public var id: String { key }
    }

    /// Spellings of one shop. First hit wins, so a payment rail ("PAYPAL *AMAZON") never names the shop:
    /// no rail is listed. Short keywords match whole words only (`keywordMatch`): spar is not Sparkasse.
    static let brands: [(name: String, keywords: [String])] = [
        ("Amazon", ["amazon", "amzn"]), ("IKEA", ["ikea"]), ("McDonald's", ["mcdonald", "mc donald"]),
        ("Wien Mobil", ["wienmobil", "wien mobil", "wiener linien"]), ("ÖBB", ["öbb", "obb", "oebb"]), ("Westbahn", ["westbahn"]),
        ("BILLA", ["billa"]), ("SPAR", ["spar", "interspar", "eurospar"]), ("Hofer", ["hofer"]), ("Lidl", ["lidl"]), ("Penny", ["penny"]),
        ("MPREIS", ["mpreis"]), ("Aldi", ["aldi"]), ("Rewe", ["rewe"]), ("Edeka", ["edeka"]), ("dm", ["dm drogerie", "dm-drogerie", "dm fil"]),
        ("BIPA", ["bipa"]), ("Rossmann", ["rossmann"]), ("Burger King", ["burger king"]), ("KFC", ["kfc"]), ("Starbucks", ["starbucks"]),
        ("Subway", ["subway"]), ("Wolt", ["wolt"]), ("Lieferando", ["lieferando"]), ("foodora", ["foodora"]), ("Uber", ["uber"]), ("Bolt", ["bolt"]),
        ("Zalando", ["zalando"]), ("H&M", ["h&m"]), ("Zara", ["zara"]), ("Uniqlo", ["uniqlo"]), ("MediaMarkt", ["mediamarkt", "media markt"]),
        ("Saturn", ["saturn"]), ("Thalia", ["thalia"]), ("OBI", ["obi"]), ("Bauhaus", ["bauhaus"]), ("Hornbach", ["hornbach"]),
        ("Netflix", ["netflix"]), ("Spotify", ["spotify"]), ("Disney+", ["disney"]), ("Apple", ["apple.com", "apple services", "apple distribution", "itunes"]),
        ("Google", ["google play", "google one", "google storage"]), ("OMV", ["omv"]), ("BP", ["bp tank", "bp station"]), ("Shell", ["shell"]),
        ("Ryanair", ["ryanair"]), ("Booking.com", ["booking.com"]), ("Airbnb", ["airbnb"]),
    ]
    static let legal: Set<String> = ["gmbh", "gesmbh", "mbh", "ag", "kg", "og", "ltd", "llc", "inc", "sarl", "co", "dankt", "filiale", "&"]
    static let cities: Set<String> = ["wien", "vienna", "graz", "linz", "salzburg", "innsbruck", "klagenfurt", "berlin", "münchen"]

    /// Which shop a merchant string is. A shop with no brand keeps its own name, less what varies
    /// between its rows: FX's "(32906.00 INR)", digits, legal form, a trailing city. A wrong merge is
    /// worse than a split, so the city only goes when two words stay ("Stadt Wien" is a name).
    public static func identity(_ merchant: String) -> Identity {
        let raw = merchant.replacingOccurrences(of: #"\s*\([\d.,]+ [A-Za-z]{3}\)\s*$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        let low = raw.lowercased()
        for b in brands where b.keywords.contains(where: { Classifier.keywordMatch(low, $0) }) { return Identity(key: b.name.lowercased(), label: b.name) }
        var words = Classifier.cleanMerchant(raw).split(separator: " ").map(String.init)
        while let w = words.last, (legal.contains(w) && words.count > 1) || (cities.contains(w) && words.count > 2) { words.removeLast() }
        if words.isEmpty { return Identity(key: "unknown", label: raw.isEmpty ? String(localized: "Unknown") : raw) }
        return Identity(key: words.joined(separator: " "), label: raw)
    }

    /// Every shop in a month's counted rows. The label is the shortest spelling seen: the tidiest.
    public static func groups(_ p: HistoryCharts.Period) -> [Group] {
        var order: [String] = []
        var g: [String: (label: String, spent: Double, received: Double, visits: Set<String>)] = [:]
        func add(_ name: String, spent: Double, received: Double, visit: String) {
            let i = identity(name)
            if g[i.key] == nil { order.append(i.key); g[i.key] = (i.label, 0, 0, []) }
            if i.label.count < g[i.key]!.label.count { g[i.key]!.label = i.label }
            g[i.key]!.spent += spent; g[i.key]!.received += received; g[i.key]!.visits.insert(visit)
        }
        for t in p.expenses { add(t.merchant, spent: t.amount, received: 0, visit: Purchases.visitKey(t)) }
        for e in p.incomes { add(e.label ?? String(localized: "Income"), spent: 0, received: e.amount, visit: e.id) }
        return order.map { let x = g[$0]!; return Group(key: $0, label: x.label, spent: x.spent, received: x.received, count: x.visits.count) }
    }

    /// Biggest first; a shop that only paid back (net negative) comes last. Equal ones keep first-seen order.
    public static func spending(_ g: [Group]) -> [Group] {
        g.enumerated().filter { $0.element.spent != 0 }.sorted { $0.element.spent != $1.element.spent ? $0.element.spent > $1.element.spent : $0.offset < $1.offset }.map(\.element)
    }
    public static func income(_ g: [Group]) -> [Group] {
        g.enumerated().filter { $0.element.received != 0 }.sorted { $0.element.received != $1.element.received ? $0.element.received > $1.element.received : $0.offset < $1.offset }.map(\.element)
    }

    /// One shop's rows out of a month.
    public static func rows(of key: String, in p: HistoryCharts.Period) -> HistoryCharts.Period {
        HistoryCharts.Period(expenses: p.expenses.filter { identity($0.merchant).key == key },
                             incomes: p.incomes.filter { identity($0.label ?? String(localized: "Income")).key == key })
    }

    public static func month(year: Int, month: Int) -> HistoryCharts.Bucket {
        let first = CalendarDay.rolled(year: year, month: month, day: 1), last = CalendarDay.rolled(year: first.year, month: first.month + 1, day: 0)
        return HistoryCharts.Bucket(short: DayText.short[first.month - 1], label: "\(HistoryCharts.months[first.month - 1]) \(first.year)", start: first.iso, end: last.iso, total: 0)
    }

    /// One shop's month, titled for the period sheet.
    public static func titled(_ g: Group, _ m: HistoryCharts.Bucket) -> HistoryCharts.Bucket {
        HistoryCharts.Bucket(short: m.short, label: "\(g.label) · \(m.label)", start: m.start, end: m.end, total: 0)
    }

    /// This month back to the one holding the oldest row, newest first.
    public static func months(transactions: [Transaction], incomes: [IncomeEntry], today: CalendarDay) -> [HistoryCharts.Bucket] {
        let thisMonth = String(today.iso.prefix(7))
        let oldest = (transactions.map(\.date) + incomes.map(\.date)).filter { !$0.isEmpty }.min().map { String($0.prefix(7)) } ?? thisMonth
        var out: [HistoryCharts.Bucket] = [], i = 0
        while true {
            let m = month(year: today.year, month: today.month - i)
            out.append(m)
            if m.start.prefix(7) <= oldest || oldest >= thisMonth { return out }
            i += 1
        }
    }
}
