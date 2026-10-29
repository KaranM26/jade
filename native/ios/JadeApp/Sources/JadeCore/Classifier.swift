import Foundation

/// The transaction classifier. Port of `classify()` (and its neighbours
/// `cleanMerchant`, `kwMatch`, `mccToCat`, `txDupKey`) in `web/app.html`,
/// checked against vectors generated from the REAL JS
/// (`scratchpad/gen_classify_vectors.mjs`).
///
/// `classify()` reads three globals in the JS: `P.merchant_rules` (what the
/// user has taught it), `CUSTOM_CATS` (the user's own categories), and
/// `mdictGet()` — the crowd-built merchant dictionary. The crowd dictionary is
/// deliberately NOT ported here: it needs the `merchant-dict` edge function
/// plus a local cache built up over time, neither of which belongs inside a
/// pure decision port checked by static vectors. `crowd` is a closure that
/// defaults to always returning nil, so the seam exists without pretending the
/// dictionary itself has been carried over.
public struct Classifier: Sendable {
    /// A rule the user taught the app: a cleaned/lowercased merchant key maps
    /// to a category. `classify()` sorts these longest-key-first with a STABLE
    /// sort, so two rules of equal key length keep whatever order
    /// `Object.entries()` produced in the JS — insertion order. A plain
    /// `[String: String]` cannot reproduce that: Swift `Dictionary`'s iteration
    /// order is unspecified, not insertion order, so an equal-length tie would
    /// be broken arbitrarily instead of matching the shipping app. Kept as an
    /// ordered array for exactly that reason.
    public struct MerchantRule: Sendable, Equatable {
        public let key: String
        public let category: String
        public init(key: String, category: String) { self.key = key; self.category = category }
    }

    /// A user-defined category and the keywords that trigger it.
    public struct CustomRule: Sendable, Equatable {
        public let key: String
        public let keywords: [String]
        public init(key: String, keywords: [String]) { self.key = key; self.keywords = keywords }
    }

    public var merchantRules: [MerchantRule]
    public var customCategories: [CustomRule]
    public var crowd: (@Sendable (String) -> String?)?

    public init(merchantRules: [MerchantRule] = [], customCategories: [CustomRule] = [],
                crowd: (@Sendable (String) -> String?)? = nil) {
        self.merchantRules = merchantRules
        self.customCategories = customCategories
        self.crowd = crowd
    }

    /// Port of `classify(m)`.
    public func classify(_ merchant: String) -> String {
        let l = merchant.lowercased()
        let lc = Classifier.cleanMerchant(merchant)
        // 1) what the USER taught us wins over everything (longest rule first
        //    so a short learned key can't shadow a more specific one).
        let rules = merchantRules.sorted { $0.key.count > $1.key.count }
        for rule in rules where !rule.key.isEmpty {
            if Classifier.keywordMatch(lc, rule.key) || Classifier.keywordMatch(l, rule.key) {
                return rule.category
            }
        }
        // 2) community dictionary: the crowd answers cached in the store (Crowd, C2)
        if let crowd, let hit = crowd(lc) { return hit }
        // 3) the user's custom categories, then the built-in keyword map
        for cat in customCategories where cat.keywords.contains(where: { Classifier.keywordMatch(l, $0) }) {
            return cat.key
        }
        for entry in Classifier.keywordMap where entry.keywords.contains(where: { Classifier.keywordMatch(l, $0) }) {
            return entry.key
        }
        if Classifier.isCashWithdrawal(l) { return "cash" }
        return "other"
    }

    // native diverges since 2026-10-27: cash withdrawals are their own category (the web files them under other).
    // Not in keywordMap: whole WORDS only (kwMatch substring-matches 6+ characters, so "Fehlerbehebung" would
    // hit "behebung"), checked after every keyword category, and vetoed by fee / deposit / card words.
    static let cashWords: [[String]] = ["bargeldbehebung", "bargeldauszahlung", "bargeldbezug", "barabhebung", "geldautomat", "bankomat",
                                        "bankomatbehebung", "behebung", "bancomat", "atm", "cash withdrawal", "atm withdrawal", "cash point",
                                        "cashpoint"].map { $0.split(separator: " ").map(String.init) }
    // Veto: a compound head vetoes as a word START ("Jahresentgelt", "Bankomatkarte…"); a short word only as a WHOLE word,
    // or "kasse" would veto "Kassel" and "fee" "Feestraße". "Karte" alone is no veto: "Behebung Karte 1" is a withdrawal.
    static let cashVetoPrefix = ["gebühr", "gebuehr", "entgelt", "jahresentgelt", "einzahlung", "bareinzahlung", "bankomatkarte",
                                 "kartenzahlung", "versicherung", "bezahlung"]
    // "Bezahlung Bankomat BILLA" / "Bankomat Kasse" is a card payment at a till in AT, not cash
    static let cashVetoWord: Set<String> = ["fee", "fees", "zahlung", "kasse", "kassa"]
    static func isCashWithdrawal(_ lowercased: String) -> Bool {
        let w = lowercased.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !w.contains(where: { t in cashVetoWord.contains(t) || cashVetoPrefix.contains { t.hasPrefix($0) } }) else { return false }
        return cashWords.contains { p in w.count >= p.count && (0...(w.count - p.count)).contains { Array(w[$0..<($0 + p.count)]) == p } }
    }

    /// Port of `cleanMerchant(s)`. Strip card-reference noise (digits,
    /// punctuation, locations vary) down to a stable key, so "BILLA DANKT 1234
    /// WIEN" and "BILLA DANKT 5678 WIEN" learn as the same merchant. Runs on
    /// the string AFTER lowercasing, exactly as the JS does — the surviving
    /// character range `À-ſ` (U+00C0…U+017F) is written literally, matching
    /// the JS source rather than re-encoding it as an escape.
    public static func cleanMerchant(_ s: String) -> String {
        var t = s.lowercased()
        t = t.replacingOccurrences(of: "[0-9]+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "[^a-zÀ-ſ& ]+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Port of `kwMatch(text,kw)`. Word-boundary-aware keyword matching. Short
    /// single-word keywords ('bet','dm','otto','cos','pho') must match whole
    /// words only — plain substring matching used to classify 'Betriebskosten'
    /// as gambling and 'risotto' as eating out. Phrases and long keywords keep
    /// substring behaviour ('mcdonald' in 'mcdonalds'). `text` is assumed
    /// already lowercased by the caller, exactly as in the JS.
    public static func keywordMatch(_ text: String, _ keyword: String) -> Bool {
        let kw = keyword.lowercased().trimmingCharacters(in: .whitespaces)
        if kw.isEmpty { return false }
        if kw.contains(" ") || kw.count >= 6 { return text.contains(kw) }
        let escaped = NSRegularExpression.escapedPattern(for: kw)
        let pattern = "(^|[^a-zà-ſ0-9])" + escaped + "($|[^a-zà-ſ0-9])"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// The built-in keyword map. Order matters: `classify()` iterates
    /// `Object.entries(KEYWORD_MAP)` in the JS's own insertion order, and the
    /// first category whose keyword list matches wins — so a merchant that
    /// happens to trip two categories' keywords resolves to whichever one
    /// this array visits first. Keep this in the exact order it appears in
    /// `web/app.html`; do not alphabetise or regroup it.
    public static let keywordMap: [(key: String, keywords: [String])] = [
        ("eating_out", ["wolt", "lieferando", "mcdonald", "subway", "pita pita", "bao bar", "ramen",
                        "ankerbrot", "cafe ", "gasthaus", "pub ", "pizza", "burger", "sushi", "zattl",
                        "cocore", "il toro", "eloa", "danube", "golden harp", "long hall", "karma",
                        "loco", "würstelstand", "palmenhaus", "figlmüller", "meixner", "steirereck",
                        "otto", "zum wohl", "pho", "döner", "burgerista", "heuriger", "beisl",
                        "bäckerei", "leburger", "five guys", "gelateria", "imbiss", "mouse cafe",
                        "sky garden", "restaurant"]),
        ("groceries", ["billa", "spar", "hofer", "aldi", "lidl", "asia supermarkt", "merkur",
                       "penny", "rewe", "interspar", "bio-markt", "bio markt"]),
        ("subscriptions", ["claude.ai", "proton", "linkedin", "netflix", "spotify", "apple.com",
                           "google play", "amazon prime", "adobe", "chatgpt", "openai", "dazn", "hbo",
                           "disney", "icloud", "playpadel"]),
        ("shopping", ["amazon", "c&a", "zara", "h&m", "ikea", "manner", "douglas", "uniqlo",
                      "primark", "cos", "arket", "mango", "& other stories", "lush"]),
        ("travel", ["öbb", "wiener linien", "airline", "airbnb", "booking.com", "flixbus", "westbahn",
                    "ryanair", "easyjet", "regiojet", "nextbike"]),
        ("fitness", ["yoga", "gym", "fitness", "sport", "padel", "crossfit"]),
        ("gambling", ["bet", "betting", "casino", "poker", "wett", "tipico"]),
        ("gaming", ["steam", "playstation", "xbox", "nintendo", "game purchase", "epic"]),
        ("gifting", ["gift", "geschenk", "treatwell", "flowers"]),
        // native diverges since 2026-10-29: Household is a built-in (Flow 12). The drugstore chains (dm, Bipa, Müller, Rossmann)
        // moved here from shopping/groceries; the web files dm and Müller under shopping and Bipa under groceries.
        ("household", ["dm", "bipa", "müller", "rossmann", "drogerie", "haushalt", "putzmittel", "waschmittel", "reinigung"]),
    ]

    /// Merchant Category Codes — the standard code banks attach to every card
    /// purchase. Order does not change the result (codes don't overlap between
    /// categories), but is kept matching `web/app.html` regardless.
    public static let mccMap: [(key: String, codes: [String])] = [
        ("groceries", ["5411", "5422", "5441", "5451", "5462", "5499"]),
        ("eating_out", ["5811", "5812", "5813", "5814"]),
        ("travel", ["4011", "4111", "4112", "4121", "4131", "4411", "4511", "4582", "4722", "4789",
                    "5541", "5542", "7011", "7512", "7513", "7523"]),
        ("shopping", ["5200", "5211", "5251", "5311", "5331", "5611", "5621", "5631", "5641", "5651",
                      "5655", "5661", "5691", "5699", "5722", "5732", "5733", "5734", "5735", "5912",
                      "5942", "5944", "5945", "5946", "5947", "5948", "5949", "5977", "5999"]),
        ("fitness", ["7941", "7991", "7997", "5940", "5941"]),
        ("subscriptions", ["4814", "4816", "4899", "5815", "7311", "7372"]),
        ("gaming", ["5816"]),
        ("gambling", ["7995", "7800", "7801", "7802"]),
        ("cash", ["6010", "6011"]),   // native diverges since 2026-10-27: cash withdrawals are their own category
    ]

    /// Port of `mccToCat(mcc)` for a string MCC (as stored/imported).
    public static func mccCategory(_ mcc: String?) -> String? {
        guard let mcc else { return nil }
        let padded = mcc.count >= 4 ? mcc : String(repeating: "0", count: 4 - mcc.count) + mcc
        for entry in mccMap where entry.codes.contains(padded) { return entry.key }
        return nil
    }

    /// Port of `mccToCat(mcc)` for a numeric MCC — the JS coerces via
    /// `String(mcc)` before `padStart`, so `811` becomes `"0811"`, not `"811"`.
    public static func mccCategory(_ mcc: Int?) -> String? {
        guard let mcc else { return nil }
        return mccCategory(String(mcc))
    }

    /// Port of `txDupKey(date,amount,merchant)`. A transaction is a duplicate
    /// when date + amount + normalised merchant match an existing one. The JS
    /// coerces `amount` with `+amount||0` before taking the absolute value,
    /// to tolerate a non-numeric import value; the Swift signature takes a
    /// `Double` directly, so only the NaN case (which a bad coercion would
    /// have produced) needs the same `||0` fallback.
    public static func dupKey(date: String, amount: Double, merchant: String) -> String {
        let a = amount.isNaN ? 0 : abs(amount)
        let normalised = merchant.trimmingCharacters(in: .whitespaces).lowercased()
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return "\(date)|\(String(format: "%.2f", a))|\(normalised)"
    }
}
