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

    // 2026-10-30 (perf): rules and custom keywords are compiled ONCE when set (sorted longest-key-first, stable), not per call.
    public var merchantRules: [MerchantRule] { didSet { sortedRules = Classifier.compileRules(merchantRules) } }
    public var customCategories: [CustomRule] { didSet { customC = Classifier.compileCustom(customCategories) } }
    public var crowd: (@Sendable (String) -> String?)?
    private var sortedRules: [(category: String, kw: KW)]
    private var customC: [(key: String, kws: [KW])]

    public init(merchantRules: [MerchantRule] = [], customCategories: [CustomRule] = [],
                crowd: (@Sendable (String) -> String?)? = nil) {
        self.merchantRules = merchantRules
        self.customCategories = customCategories
        self.crowd = crowd
        self.sortedRules = Classifier.compileRules(merchantRules)
        self.customC = Classifier.compileCustom(customCategories)
    }
    static func compileRules(_ r: [MerchantRule]) -> [(category: String, kw: KW)] {
        r.sorted { $0.key.count > $1.key.count }.map { ($0.category, KW($0.key)) }
    }
    static func compileCustom(_ c: [CustomRule]) -> [(key: String, kws: [KW])] { c.map { ($0.key, $0.keywords.map { KW($0) }) } }

    /// Port of `classify(m)`.
    public func classify(_ merchant: String) -> String {
        let l = merchant.lowercased()
        let hl = Hay(l)
        // 1) what the USER taught us wins over everything (longest rule first
        //    so a short learned key can't shadow a more specific one).
        var lc = ""
        if !sortedRules.isEmpty || crowd != nil {
            lc = Classifier.cleanLowered(l)
            let hc = Hay(lc)
            for r in sortedRules where Classifier.hit(hc, r.kw) || Classifier.hit(hl, r.kw) { return r.category }
        }
        // 2) community dictionary: the crowd answers cached in the store (Crowd, C2)
        if let crowd, let hit = crowd(lc) { return hit }
        // 3) the user's custom categories, then the built-in keyword map
        for cat in customC where cat.kws.contains(where: { Classifier.hit(hl, $0) }) { return cat.key }
        // D-founder-24 (2026-12-14): the keyword maps still say `bills` for rent, energy, phone and insurance (shared
        // with Android, pinned by the web vectors); the standard set splits that here, and only here.
        return Categories.refined(Self.keywords(l, hl), merchant: l)
    }

    /// The built-in keyword map: steps 4 onward of `classify`, before the bills split.
    static func keywords(_ l: String, _ hl: Hay) -> String {
        // native since 2026-10-30: everything native compares on the FOLDED form (Ä->ae, é->e, ß->ss) of both text and keyword (the web map stays on the
        // unfolded text: folding made "Mueller GmbH" hit the web's "müller"). Words starting "tier" (Tierarzt, Tierklinik) are vets, not health: hidden from the native maps.
        let lf = Classifier.fold(l)
        let hf = Hay(lf)
        let (lx, hx) = Classifier.stripTier(lf, hf)
        // native diverges since 2026-10-30: longest keyword wins, so "Linz AG Linien" beats "linz ag" and "HoT Hofer Telekom" beats "hofer".
        // The web map still goes first as today; a local keyword only overrides it when STRICTLY longer than the web's match.
        let local = Classifier.bestMatch(Classifier.localC, lx, hx, firstEntry: false)
        let head = Classifier.compoundHead(lx)
        let web = Classifier.bestMatch(Classifier.webC, l, hl, firstEntry: true, demote: local != nil || head != nil)
        // transfer wording means the money moved, it wasn't spent at the brand named. Strong person/own-account markers always veto (unless a bill word
        // like "Miete"/"Kontoführung" is there); the generic payment-method ones (Überweisung, Dauerauftrag) only when nothing else matched
        // (a payment by transfer to a known biller is still that biller). Other is the safe answer (it goes to the AI pass).
        if Classifier.salaryC.contains(where: { Classifier.hit(hf, $0) }) { return "other" }  // salary is never a bill
        if Classifier.transferC.contains(where: { Classifier.hit(hf, $0) }) && !Classifier.billC.contains(where: { Classifier.hit(hf, $0) }) { return "other" }
        if Classifier.genericC.contains(where: { Classifier.hit(hf, $0) }) && local == nil && head == nil && (web?.weak ?? true) { return "other" }
        // 2026-10-30: a cash withdrawal beats local keywords and heads ("Geldautomat Flughafen Wien"); a strong web keyword still goes first.
        if web?.weak ?? true, Classifier.isCashWithdrawal(l) { return "cash" }
        // native diverges since 2026-10-30: a WEAK web hit (keyword only mid-word: "burger" in "hamburger") loses to any local or compound-head match.
        if let web, web.weak { if let local { return local.key }; if let head { return head }; return web.key }
        if let local, local.len > (web?.len ?? 0) { return local.key }
        if let web { return web.key }
        if let head { return head }
        return "other"
    }

    /// A keyword compiled once: lowercased/trimmed scalars, and how it matches (substring for phrases and 6+ letters, else whole word).
    struct KW: Sendable {
        let raw: String, n: Int, u: [Unicode.Scalar], substr: Bool
        init(_ raw: String, whole: Bool = false) {
            let t = raw.trimmingCharacters(in: .whitespaces), k = t.lowercased().trimmingCharacters(in: .whitespaces)
            self.raw = raw; n = t.count; u = Array(k.unicodeScalars); substr = !whole && (k.contains(" ") || k.count >= 6)
        }
    }
    /// A text as scalars plus a bitmap of which ASCII scalars occur, so a keyword whose first letter is absent is skipped without a scan.
    struct Hay {
        let u: [Unicode.Scalar], lo: UInt64, hi: UInt64
        init(_ s: String) { self.init(Array(s.unicodeScalars)) }
        init(_ u: [Unicode.Scalar]) {
            var lo: UInt64 = 0, hi: UInt64 = 0
            for c in u { let v = c.value; if v < 64 { lo |= 1 << UInt64(v) } else if v < 128 { hi |= 1 << UInt64(v - 64) } }
            self.u = u; self.lo = lo; self.hi = hi
        }
        func may(_ v: UInt32) -> Bool { v >= 128 || (v < 64 ? lo & (1 << UInt64(v)) != 0 : hi & (1 << UInt64(v - 64)) != 0) }
    }
    static func isWord(_ c: Unicode.Scalar) -> Bool { let v = c.value; return (v >= 97 && v <= 122) || (v >= 48 && v <= 57) || (v >= 0xE0 && v <= 0x17F) }
    /// Same answer as the old regex "(^|[^a-zà-ſ0-9])kw($|[^a-zà-ſ0-9])" (or a plain substring test for `substr`), without compiling one per call.
    static func hit(_ hay: Hay, _ k: KW) -> Bool {
        let m = k.u.count, h = hay.u, n = h.count
        if m == 0 || m > n { return false }
        let f = k.u[0]
        if !hay.may(f.value) { return false }
        var i = 0
        while i <= n - m {
            if h[i] == f {
                var j = 1
                while j < m && h[i + j] == k.u[j] { j += 1 }
                if j == m && (k.substr || ((i == 0 || !isWord(h[i - 1])) && (i + m == n || !isWord(h[i + m])))) { return true }
            }
            i += 1
        }
        return false
    }
    /// Blank out words starting "tier" + more letters/digits (regex "(^|[^a-z0-9])tier[a-z0-9]+" -> keep the boundary, put a space for the word).
    static func stripTier(_ lf: String, _ hay: Hay) -> (String, Hay) {
        let h = hay.u
        func w(_ c: Unicode.Scalar) -> Bool { let v = c.value; return (v >= 97 && v <= 122) || (v >= 48 && v <= 57) }
        var out: [Unicode.Scalar] = [], i = 0, changed = false
        let n = h.count
        while i < n {
            if i + 4 < n, h[i] == "t", h[i + 1] == "i", h[i + 2] == "e", h[i + 3] == "r", w(h[i + 4]), i == 0 || !w(h[i - 1]) {
                var j = i + 5
                while j < n && w(h[j]) { j += 1 }
                out.append(" "); i = j; changed = true
            } else { out.append(h[i]); i += 1 }
        }
        if !changed { return (lf, hay) }
        var v = String.UnicodeScalarView(); v.append(contentsOf: out)
        return (String(v), Hay(out))
    }

    // 2026-10-30: whole WORDS only (not inside "Datenübertragung", "Gehaltskonto"), substring markers, and the generic payment-method ones.
    static let salaryWords = ["lohn", "gehalt"]
    static let salaryMarkers = ["gehaltseingang", "lohnbuchung", "lohnzahlung", "gehaltszahlung"]
    // kinship words: a line naming a family member is a transfer between people
    static let transferWords = ["umbuchung", "übertrag", "uebertrag", "sparbuch", "sparkonto", "mama", "papa", "mutter", "vater", "schwester", "bruder", "oma", "opa",
                                "anteil", "tante", "onkel", "cousin", "cousine", "tochter", "schwiegermutter", "schwiegervater"]
    static let transferMarkers = ["urlaubskonto", "geld zurück", "geld zurueck", "rückbuchung", "rueckbuchung", "rücküberweisung",
                                  "überweisung an", "ueberweisung an", "kontoübertrag", "eigenes konto", "kreditkartenabrechnung", "eigenübertrag", "kaffeekasse",
                                  // money moved between people ("verauslagt", "Rückzahlung", "Anteil"), not spent at a brand
                                  "verauslagt", "ausgelegt", "geteilt", "schulden", "rückzahlung", "zurückgezahlt"]
    static let genericTransfer = ["dauerauftrag", "überweisung", "ueberweisung"]
    static let billWords = ["miete", "mietzins", "betriebskosten", "hausverwaltung", "versicherung", "wohnbau", "wiener wohnen", "kontoführung", "kontofuehrung"]
    /// Fold: lowercase, ä/ö/ü/ß to ae/oe/ue/ss, any other diacritic stripped (é->e, ñ->n). Word characters are plain ascii afterwards.
    static func fold(_ s: String) -> String {
        if s.utf8.allSatisfy({ $0 < 128 }) { return s.lowercased() }
        var t = s.precomposedStringWithCanonicalMapping.lowercased()
        for (a, b) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")] { t = t.replacingOccurrences(of: a, with: b) }
        return t.folding(options: .diacriticInsensitive, locale: nil)
    }
    static let salaryC = salaryWords.map(fold).map { KW($0, whole: true) } + salaryMarkers.map(fold).map { KW($0) }
    static let transferC = transferWords.map(fold).map { KW($0, whole: true) } + transferMarkers.map(fold).map { KW($0) }
    static let genericC = genericTransfer.map(fold).map { KW($0) }
    static let billC = billWords.map(fold).map { KW($0) }
    // 2026-10-30: keywords that must match as a WHOLE word ("praxis" is not Anwaltspraxis, "action" not Transaction, "apotheke" not Apothekergasse)
    static let wholeWordF = Set(["blumen", "praxis", "spital", "hospital", "action", "markta", "apotheke", "apotheker", "avanti", "obst", "gemüse"].map(fold))
    static let weakIfOther: Set<String> = ["müller"]   // a surname: loses to any local keyword or head ("Praxis Dr. Müller")
    static let localMapF = localMap.map { (key: $0.key, keywords: $0.keywords.map(fold)) }
    // native since 2026-10-30: one person's favourite venues in the web map that are also surnames/brands ("Otto", "Karma", "Meixner").
    // A web hit on one of them is WEAK: it loses to any local keyword or compound head, and stands only when nothing else says otherwise.
    static let personalVenues: Set<String> = ["otto", "meixner", "karma", "loco", "eloa", "danube", "golden harp", "long hall", "il toro", "cocore", "zattl",
                                              "palmenhaus", "figlmüller", "steirereck", "zum wohl", "sky garden", "mouse cafe", "leburger", "ankerbrot"]
    static let personalVenuesF = Set(personalVenues.map(fold))
    /// A keyword map flattened in iteration order, with an index by the first two scalars of each keyword: a text only visits keywords whose
    /// opening pair occurs in it (about 50 of 1,400), in the original order, so tie-breaking and "first entry wins" behave exactly as a full scan.
    struct CMap: Sendable {
        let flat: [KW], ent: [Int32], keys: [String], pairs: [UInt64: [Int32]], singles: [Int32]
        init(_ m: [(key: String, keywords: [String])]) {
            var flat: [KW] = [], ent: [Int32] = [], pairs: [UInt64: [Int32]] = [:], singles: [Int32] = []
            for (ei, e) in m.enumerated() {
                for k in e.keywords {
                    let w = KW(k, whole: Classifier.wholeWordF.contains(k)), ix = Int32(flat.count)
                    flat.append(w); ent.append(Int32(ei))
                    if w.u.count >= 2 { pairs[UInt64(w.u[0].value) << 32 | UInt64(w.u[1].value), default: []].append(ix) } else if w.u.count == 1 { singles.append(ix) }
                }
            }
            self.flat = flat; self.ent = ent; self.keys = m.map(\.key); self.pairs = pairs; self.singles = singles
        }
    }
    static let webC = CMap(keywordMap)
    static let localC = CMap(localMapF)
    /// Longest matching keyword in a map. `firstEntry`: stop at the first matching entry (web order); else the longest across all entries (earlier wins a tie).
    static func bestMatch(_ map: CMap, _ l: String, _ h: Hay, firstEntry: Bool, demote: Bool = false) -> (key: String, len: Int, weak: Bool)? {
        var cand = map.singles
        let u = h.u
        if u.count >= 2 { for i in 0..<(u.count - 1) { if let c = map.pairs[UInt64(u[i].value) << 32 | UInt64(u[i + 1].value)] { cand.append(contentsOf: c) } } }
        cand.sort()
        var best: (key: String, len: Int, weak: Bool)?
        var cur: Int32 = -1, strong = false, last: Int32 = -1
        for ci in cand where ci != last {
            last = ci
            let e = map.ent[Int(ci)]
            if e != cur {
                if firstEntry && best != nil { break }
                cur = e; strong = false
            }
            let k = map.flat[Int(ci)]
            guard hit(h, k) else { continue }
            if !isWeak(l, k.raw) && !(demote && weakIfOther.contains(k.raw)) && !personalVenues.contains(k.raw) && !personalVenuesF.contains(k.raw) { strong = true }
            if k.n > (best?.len ?? 0) { best = (map.keys[Int(e)], k.n, false) }
        }
        if firstEntry && best != nil { best!.weak = !strong }
        return best
    }
    /// A matched keyword is weak when it only occurs inside a word: not whole-word, never starting at a word start.
    static func isWeak(_ l: String, _ keyword: String) -> Bool {
        let kw = keyword.lowercased().trimmingCharacters(in: .whitespaces)
        if kw.isEmpty || (!kw.contains(" ") && kw.count < 6) { return false }
        var from = l.startIndex
        while let r = l.range(of: kw, range: from..<l.endIndex) {
            if r.lowerBound == l.startIndex { return false }
            let p = l[l.index(before: r.lowerBound)]
            if !(p.isLetter || p.isNumber) { return false }
            from = l.index(after: r.lowerBound)
        }
        return true
    }
    // native since 2026-10-30: German names a business by its kind as the END of one compound word (Kinderarzt, Parkhaus, Straßenbahn).
    // A word ending in a head files the category. Only after the brand maps; curated to heads that are not names or everyday words.
    // 2026-10-30: words that merely START like a modifier (Blumenau, Blumenthal, Obstruktion) are not that kind of shop; heads still apply to them
    static let modExcl = ["blumenau", "blumenthal", "blumenstock", "obstru"]
    static func compoundHead(_ l: String) -> String? {
        let w = l.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { !$0.hasPrefix("tier") }  // vets are not health spending (Tierarzt stays Other)
        var best = Int.max
        for x in w {
            let c = x.count
            for n in headIdx.sufLens where c >= n { if let i = headIdx.suf[String(x.suffix(n))], i < best { best = i } }
            if modExcl.contains(where: { x.hasPrefix($0) }) { continue }
            for n in headIdx.preLens where c > n { if let i = headIdx.pre[String(x.prefix(n))], i < best { best = i } }
        }
        return best == Int.max ? nil : compoundHeadsF[best].key
    }
    // 2026-10-30: a head also matches inflected (Hotels, Apotheken, Versicherungen); a modifier matches at the START of a word (Yogastudio,
    // Radiologiezentrum). All folded. Categories are visited in compoundHeads order, so health modifiers beat "gastro" (Gastroenterologie).
    static let headEndings = ["", "s", "e", "n", "en", "er", "es"]
    static let compoundHeadsF: [(key: String, heads: [String], mods: [String])] = compoundHeads.map { e in
        (e.key, e.heads.map(fold).flatMap { h in headEndings.map { h + $0 } }, (compoundModifiers.first { $0.key == e.key }?.prefixes ?? []).map(fold))
    }
    // suffix/prefix -> index of the FIRST category (compoundHeads order) that has it; heads match as a word END, modifiers as a word START
    static let headIdx: (suf: [String: Int], sufLens: [Int], pre: [String: Int], preLens: [Int]) = {
        var suf: [String: Int] = [:], pre: [String: Int] = [:]
        for (i, e) in compoundHeadsF.enumerated() {
            for h in e.heads { suf[h] = min(suf[h] ?? i, i) }
            for m in e.mods { pre[m] = min(pre[m] ?? i, i) }
        }
        return (suf, Set(suf.keys.map(\.count)).sorted(), pre, Set(pre.keys.map(\.count)).sorted())
    }()
    // Conservative: prefixes of 4+ letters that no common non-category word starts with. Rejected: "turn" (Turnier), "muell" ("Müller" folds to
    // mueller), "kaese" (Käsekrainer is a snack), so the bills/groceries ones below are the specific compounds only.
    static let compoundModifiers: [(key: String, prefixes: [String])] = [
        ("health", ["radiolog", "kardiolog", "dermatolog", "orthopäd", "gynäkolog", "urolog", "neurolog", "physiotherap", "psychotherap", "zahnarzt", "gastroenterolog"]),
        ("eating_out", ["pizz", "kebap", "kebab", "döner", "gastro", "heurig"]),
        ("groceries", ["käsehandel", "käserei", "feinkost", "biohof", "obst", "gemüse"]),
        ("transport", ["karosserie", "spengler", "autowasch", "waschpark", "waschstraße", "reifen", "abschlepp"]),
        ("bills", ["kommunal", "abwasser", "müllabfuhr", "müllentsorg", "müllgebühr", "fernwärme"]),
        ("fitness", ["yoga", "pilates", "kletter", "boulder", "schwimm", "fitness", "crossfit"]),
        ("gifting", ["blumen", "floristik"]),
        ("household", ["drogerie"]),
    ]
    static let compoundHeads: [(key: String, heads: [String])] = [
        ("health", ["arzt", "ärztin", "aerztin", "apotheke", "optik", "arztpraxis", "ärztepraxis", "aerztepraxis", "gemeinschaftspraxis", "klinik", "klinikum", "zahnklinik", "physiotherapie", "ergotherapie", "dental"]),
        ("eating_out", ["bäckerei", "baeckerei", "konditorei", "gaststätte", "gaststaette", "restaurant", "pizzeria", "trattoria", "imbiss", "kantine",
                        "eissalon", "grill", "brauhaus", "wirtshaus", "beisl", "heuriger"]),
        ("groceries", ["supermarkt", "biomarkt", "bioladen", "metzgerei", "fleischerei", "hofladen", "getränkemarkt", "getraenkemarkt"]),
        ("transport", ["strassenbahn", "straßenbahn", "hochbahn", "schnellbahn", "untergrundbahn", "lokalbahn", "stadtbahn", "verkehrsbetriebe", "verkehrsgesellschaft", "verkehrsbetrieb", "verkehrsverbund", "parkhaus", "parkgarage", "parkplatz",
                       "parkgebühr", "parkgebuehr", "kurzparkzone", "tankstelle", "autowerkstatt", "kfzwerkstatt", "fahrzeugwerkstatt", "motorradwerkstatt", "autohaus", "reifenservice", "waschstraße", "waschstrasse"]),
        ("bills", ["versicherung", "versicherungen", "krankenkasse", "gesundheitskasse", "beitragsservice", "grundsteuer", "kanalgebühr", "kanalgebuehr",
                   "müllgebühr", "muellgebuehr", "stadtwerke", "telecom", "telekom", "wohnungsmiete", "büromiete", "garagenmiete"]),
        ("shopping", ["möbelhaus", "möbeldiscount", "moebelhaus", "einrichtungshaus", "wohnungseinrichtung", "büroeinrichtung", "baumarkt", "gartencenter", "elektro", "elektrofachmarkt",
                      "elektromarkt", "buchhandlung", "spielwaren", "schuhhaus", "modehaus", "kaufhaus", "warenhaus"]),
        ("subscriptions", ["digitalabo", "zeitung"]),
        ("travel", ["reisebüro", "reisebuero", "hotel", "motel", "hostel", "flughafen", "airlines", "airline", "gästehaus", "gaestehaus", "frühstückspension", "fruehstueckspension", "gästepension", "gaestepension", "seilbahn", "bergbahn", "gondelbahn", "zahnradbahn"]),
        ("fitness", ["fitnessstudio", "fitness", "turnverein", "sportverein", "schwimmbad", "hallenbad", "kletterhalle", "boulderhalle", "tennisclub"]),
        ("gambling", ["spielothek", "spielhalle", "wettbüro", "wettbuero", "casino", "sportwetten"]),
        ("gifting", []), ("household", []),
    ]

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
    public static func cleanMerchant(_ s: String) -> String { cleanLowered(s.lowercased()) }
    /// Digits, punctuation and runs of spaces collapse to one space; letters (a-z, U+00C0...U+017F) and & stay; trimmed.
    static func cleanLowered(_ t: String) -> String {
        var out = String.UnicodeScalarView(), gap = false
        for u in t.unicodeScalars {
            let v = u.value
            if (v >= 97 && v <= 122) || (v >= 0xC0 && v <= 0x17F) || v == 38 {
                if gap && !out.isEmpty { out.append(" ") }
                gap = false; out.append(u)
            } else { gap = true }
        }
        return String(out)
    }

    /// Port of `kwMatch(text,kw)`. Word-boundary-aware keyword matching. Short
    /// single-word keywords ('bet','dm','otto','cos','pho') must match whole
    /// words only — plain substring matching used to classify 'Betriebskosten'
    /// as gambling and 'risotto' as eating out. Phrases and long keywords keep
    /// substring behaviour ('mcdonald' in 'mcdonalds'). `text` is assumed
    /// already lowercased by the caller, exactly as in the JS.
    public static func keywordMatch(_ text: String, _ keyword: String) -> Bool { hit(Hay(text), KW(keyword)) }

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
        // native diverges since 2026-10-29: Wiener Linien and Nextbike are getting about town — Transport
        ("travel", ["öbb", "airline", "airbnb", "booking.com", "flixbus", "westbahn",
                    "ryanair", "easyjet", "regiojet"]),
        ("fitness", ["yoga", "gym", "fitness", "sport", "padel", "crossfit"]),
        ("gambling", ["bet", "betting", "casino", "poker", "wett", "tipico"]),
        ("gaming", ["steam", "playstation", "xbox", "nintendo", "game purchase", "epic"]),
        ("gifting", ["gift", "geschenk", "treatwell", "flowers"]),
        // native diverges since 2026-10-29: Household is a built-in (Flow 12). The drugstore chains (dm, Bipa, Müller, Rossmann)
        // moved here from shopping/groceries; the web files dm and Müller under shopping and Bipa under groceries.
        ("household", ["dm", "bipa", "müller", "rossmann", "drogerie", "haushalt", "putzmittel", "waschmittel", "reinigung"]),
    ]

    /// Native only (Karan, 2026-10-29: "I had to recategorise almost everything by hand"). The web's map
    /// is ~120 words, many of them one person's cafés; this is the chains and billers an Austrian or
    /// German statement is made of, and the three categories that had no home. Checked AFTER the web's
    /// map, so every web vector still holds; first match wins, so eating out (Uber Eats) comes before
    /// transport (Uber). Same matching as the web's: under 6 letters with no space = whole word only.
    public static let localMap: [(key: String, keywords: [String])] = [
        ("eating_out", ["uber eats", "uber *eats", "ubereats", "foodora", "mjam", "deliveroo", "just eat", "starbucks", "kfc", "burger king",
                        "nordsee", "vapiano", "dean & david", "dean&david", "wienerwald", "rosenberger", "pizza hut", "domino",
                        "dunkin", "costa coffee", "coffeeshop company", "ströck", "stroeck", "felber", "aida", "oberlaa", "demel",
                        "café", "kaffee", "kaffeehaus", "trattoria", "osteria", "pizzeria", "bistro", "brasserie", "kantine",
                        "mensa", "cafeteria", "kebab", "kebap", "schnitzel", "steakhouse", "wirtshaus", "gasthof", "taverne",
                        "bakery", "backhaus", "konditorei", "eissalon", "le pain quotidien", "wagamama", "nando", "pret a manger",
                    "delivery hero", "anker brot", "anker filiale", "joe & the juice", "mc donald", "wiazhaus", "gaststätte", "gaststaette", "buschenschank", "bäckerei", "baeckerei", "imbiss", "lieferservice"]),
        ("groceries", ["unimarkt", "nah&frisch", "nah & frisch", "mpreis", "adeg", "eurospar", "maximarkt", "denn's", "denns",
                       "basic bio", "edeka", "kaufland", "netto marken", "netto filiale", "norma", "metro cash", "sutterlüty", "markta", "gurkerl",
                       "alfies", "flink", "fleischerei", "metzgerei", "supermarkt", "lebensmittel", "biomarkt", "bio-laden",
                    "naturkost", "biobauer", "rewe international", "spar österreichische", "spar oesterreichische", "hofer kg", "billa ag", "lidl österreich", "lidl oesterreich", "bauernladen", "hofladen", "feinkost", "obst", "gemüse"]),
        ("health", ["apotheke", "pharmacy", "pharmacie", "arzt", "zahnarzt", "fachärzt", "ordination", "praxis", "apotheker", "klinik",
                    "krankenhaus", "spital", "hospital", "labor", "physio", "psychotherap", "optiker", "fielmann", "pearle",
                    "brillen", "hörgerät", "hoergeraet", "dental", "medizin", "sanitätshaus", "bandagist", "shop-apotheke",
                    "docmorris", "mediq",
                    "gesundheitsverbund"]),
        ("bills", ["wien energie", "wienenergie", "wiener netze", "evn", "verbund", "energie ag", "energie steiermark",
                   "kelag", "salzburg ag", "linz ag", "tiwag", "illwerke", "e.on", "vattenfall", "stadtwerke", "fernwärme",
                   "fernwaerme", "gasnetz", "maxenergy", "goldgas", "oekostrom", "ökostrom", "a1 telekom", "a1telekom",
                   "magenta telekom", "t-mobile", "hutchison", "drei.at", "yesss", "spusu", "hot telekom", "telering",
                   "educom", "fonic", "vodafone", "telekom", "congstar", "liwest", "kabelplus", "gis", "orf-beitrag",
                   "orf beitrag", "rundfunk", "uniqa", "wiener städtische", "wiener staedtische", "generali", "allianz",
                   "zurich versicherung", "zurich insurance", "grawe", "donau versicherung", "helvetia", "ergo", "axa", "versicherung", "insurance",
                   "miete", "mietzins", "hausverwaltung", "betriebskosten", "wiener wohnen", "wohnbau", "siedlungsgenossenschaft",
                   "kontoführung", "kontofuehrung", "kontoentgelt", "kartenentgelt", "jahresentgelt", "finanzamt",
                   "sozialversicherung", "svs", "oegk", "ögk", "strom",
                    "hofer telekom", "hot hofer", "kfz-steuer", "bundesministerium für finanzen", "bundesministerium fuer finanzen", "gesundheitskasse", "magenta", "kontopaket", "gehaltskonto", "spesen und entgelt", "rundfunkgebühr", "rundfunkgebuehr", "gez ", "sozialversicherungsanstalt", "krankenkasse", "wiener wasser", "müllabfuhr", "muellabfuhr"]),
        ("transport", ["wiener linien", "wienmobil", "nextbike", "citybike", "uber", "bolt", "taxi", "freenow", "free now",
                       "lime", "tier mobility", "voi technology", "omv", "bp", "shell", "eni", "avanti", "jet tankstelle", "turmöl", "tankstelle",
                       "esso", "aral", "agip", "parken", "parkgarage", "apcoa", "wipark", "contipark", "handyparken",
                       "parkometer", "asfinag", "vignette", "maut", "öamtc", "oeamtc", "arbö", "adac", "kfz", "reifen",
                       "autowerkstatt", "share now", "sharenow", "getaround", "verkehrsverbund", "postbus",
                    "linz ag linien", "graz linien", "easypark", "lokalbahn", "s-bahn", "u-bahn", "kfz-werkstatt", "wien mobil", "auto-teile", "autoteile", "parkschein", "tankstellen", "autobahn", "carsharing", "leihrad"]),
        ("subscriptions", ["youtube", "google one", "google storage", "microsoft", "audible", "kindle unlimited", "paramount",
                           "sky deutschland", "sky österreich", "wow tv", "joyn", "waipu", "zattoo", "deezer", "tidal",
                           "der standard", "die presse", "kurier", "patreon", "github", "notion", "dropbox", "1password",
                           "nordvpn", "expressvpn", "duolingo", "headspace", "strava", "tinder", "bumble",
                    "apple distribution", "standard verlag", "canva", "amzn digital"]),
        ("fitness", ["mcfit", "john harris", "fitinn", "fit inn", "clever fit", "holmes place", "urban sports", "urbansportsclub",
                     "myclubs", "eversports", "boulder", "kletterhalle", "hallenbad", "schwimmbad"]),
        ("household", ["ikea food"]),
        ("gambling", ["sportwett", "win2day", "lotterie", "bwin", "bet365", "bet-at-home", "interwetten", "casinos austria", "spielkonto"]),
        ("gaming", ["sony interactive", "playstation network", "steamgames", "steampowered", "riot games", "epic games", "blizzard",
                    "xbox game pass", "game pass"]),
        ("gifting", ["blumen", "blumenhandel", "blumengeschäft", "blumenhaus", "fleurop", "interflora", "florist", "floristik", "geschenk"]),
        ("shopping", ["mediamarkt", "media markt", "saturn", "conrad", "cyberport", "e-tec", "hartlauer", "libro", "thalia",
                      "morawa", "pagro", "tedi", "kik", "deichmann", "humanic", "zalando", "about you", "shein", "temu",
                      "aliexpress", "ebay", "etsy", "peek & cloppenburg", "tk maxx", "new yorker", "bershka", "pull&bear",
                      "stradivarius", "massimo dutti", "snipes", "foot locker", "intersport", "hervis", "eybl", "decathlon",
                      "xxxlutz", "möbelix", "moebelix", "mömax", "moemax", "kika", "leiner", "jysk", "butlers", "bauhaus",
                      "sport eybl", "hornbach", "hagebau", "lagerhaus", "galaxus", "apple store", "tchibo", "action",
                    "obi bau", "heimwerker", "baumarkt", "willhaben", "amzn"]),
        ("travel", ["oebb", "austrian airlines", "lufthansa", "wizz", "eurowings", "vueling", "klm", "air france", "emirates",
                    "hotel", "hostel", "expedia", "trivago", "sixt", "europcar", "hertz", "avis budget", "avis rent", "rentalcars", "trainline",
                    "deutsche bahn", "bahn.de", "sbb",
                    "bundesbahnen", "flughafen", "reisebüro", "reisebuero"]),
        // brands from general knowledge, 2026-10-30 (AT/DE/CH chains and billers); same matching as above, longest wins, earlier wins a tie
        ("eating_out", ["kamps", "backwerk", "ditsch", "brezelkönig", "brezelkoenig", "back-factory", "le crobag", "balzac", "san francisco coffee", "coffee fellows", "mövenpick", "movenpick", "segafredo", "mccafe", "mccafé", "mcdonalds", "burgerme", "peter pane", "hans im glück", "hans im glueck", "l'osteria", "losteria", "block house", "blockhouse", "maredo", "enchilada", "yormas", "hesburger", "kentucky fried", "taco bell", "popeyes", "tim hortons", "gloria jean", "smood", "takeaway.com", "pyszne", "gorillas", "coop restaurant", "migros restaurant", "manor restaurant", "aida café", "hello fresh", "hellofresh", "marley spoon", "eisdiele", "eiscafe", "eiscafé", "biergarten", "brauhaus"]),
        ("groceries", ["tegut", "famila", "marktkauf", "e-center", "e center", "hit markt", "migros", "coop", "denner", "volg", "aldi süd", "aldi sued", "aldi nord", "aldi suisse", "zielpunkt", "transgourmet", "selgros", "bio company", "alnatura", "vollcorner", "veganz", "reformhaus", "flaschenpost", "knuspr", "picnic", "rewe markt", "rewe city", "rewe to go", "penny markt", "lidl schweiz", "nahkauf", "getränkemarkt", "getraenkemarkt", "spar express", "spar gourmet", "billa plus", "billa regal", "ihr kaufmann"]),
        ("health", ["asklepios", "helios", "sana kliniken", "fresenius", "charité", "charite", "vivantes", "ameos", "uniklinik", "universitätsklinik", "universitaetsklinik", "lkh", "akh", "barmherzige brüder", "sanatorium", "ordensklinikum", "medicover", "synlab", "lifebrain", "bioscientia", "teleclinic", "doctolib", "jameda", "zava", "aponeo", "apodiscounter", "sanicare", "benu", "amavita", "sunstore", "coop vitality", "dropa", "toppharm", "mister spex", "mr. spex", "apollo optik", "amplifon", "neuroth", "kind hörgeräte", "geers", "osteopath", "heilpraktiker", "logopäd", "logopaed", "podolog", "kieferorthop",]),
        ("bills", ["barmer", "techniker krankenkasse", "dak-gesundheit", "dak gesundheit", "ikk", "kkh", "hkk", "bkk", "knappschaft", "viactiv", "mhplus", "beitragsservice", "ard zdf", "serafe", "billag", "helsana", "sanitas", "swica", "concordia", "visana", "groupe mutuel", "kpt", "assura", "mobiliar", "swisscom", "sunrise", "salt mobile", "upc", "quickline", "yallo", "wingo", "lycamobile", "telefonica", "telefónica", "drillisch", "mobilcom", "klarmobil", "freenet", "sipgate", "pyur", "unitymedia", "kabel deutschland", "deutsche glasfaser", "m-net", "netcologne", "tele columbus", "1&1", "1und1", "eon", "enbw", "rwe", "eprimo", "yello strom", "naturstrom", "lichtblick", "tibber", "octopus energy", "ewz", "bkw", "axpo", "innogy", "mainova", "rheinenergie", "entega", "n-ergie", "gasag", "wasserbetriebe", "wasserwerke", "abwasser", "grundsteuer", "kanalgebühr", "kanalgebuehr", "huk", "huk-coburg", "devk", "r+v", "debeka", "signal iduna", "gothaer", "württembergische", "wuerttembergische", "provinzial", "lvm", "nürnberger", "nuernberger", "hdi", "alte leipziger", "barmenia", "hansemerkur", "continentale", "cosmos direkt", "vienna insurance", "merkur versicherung", "dkv", "swiss life", "baloise", "vaudoise", "suva", "verti", "rundfunkbeitrag", "haftpflicht", "hausrat", "rechtsschutz"]),
        ("transport", ["bvg", "mvg", "hvv", "rmv", "mvv", "vbb", "kvb", "vgn", "vrr", "vvs", "rnv", "avv", "bogestra", "üstra", "uestra", "bsag", "rheinbahn", "deutschlandticket", "deutschland-ticket", "deutschland ticket", "klimaticket", "vvt", "ivb", "grazer verkehrsbetriebe", "holding graz", "stadtbus", "vbz", "bernmobil", "bls", "tpg", "zvv", "postauto", "mobility genossenschaft", "mobility.ch", "flinkster", "miles mobility", "cambio", "stadtmobil", "drivenow", "dott", "blablacar", "ioki", "moia", "mytaxi", "my taxi", "q-park", "qpark", "parkster", "ampido", "paybyphone", "park now", "parkmobile", "parkraumgesellschaft", "parkplatz", "totalenergies", "total energies", "avia", "star tankstelle", "hem tankstelle", "orlen", "bft", "tamoil", "allguth", "genol", "tankstopp", "tank & rast", "tank&rast", "autohof", "migrol", "coop pronto", "agrola", "socar", "tüv", "tuev", "dekra", "pickerl", "toll collect", "go-maut", "e-vignette", "ionity", "ladestrom", "chargepoint", "enbw mobility", "supercharger", "aral pulse"]),
        ("subscriptions", ["abo", "apple tv", "apple music", "apple one", "rtl+", "rtl plus", "magenta tv", "crunchyroll", "twitch", "youtube premium", "anthropic", "midjourney", "perplexity", "cursor", "figma", "slack technologies", "zoom.us", "atlassian", "jetbrains", "evernote", "todoist", "grammarly", "lastpass", "bitwarden", "office 365", "microsoft 365", "xing", "parship", "elitepartner", "elite partner", "substack", "storytel", "bookbeat", "skoobe", "blinkist", "babbel", "mubi", "surfshark", "mullvad", "spiegel", "zeit online", "die zeit", "zeit verlag", "süddeutsche", "sueddeutsche", "faz", "frankfurter allgemeine", "handelsblatt", "welt.de", "bild plus", "bild.de", "nzz", "tamedia", "tages-anzeiger", "falter verlag", "heise", "golem", "t3n", "economist", "new york times", "nytimes", "financial times", "wall street journal", "wsj", "bloomberg", "kronen zeitung", "wiener zeitung", "digitalabo", "sky ticket", "prime video", "paramount+"]),
        // foreign generic shop words, public bodies, and statutory insurers (AOK is a contribution = bills), 2026-10-30
        ("groceries", ["supermercato", "supermarché", "supermercado", "épicerie", "alimentari"]),
        ("eating_out", ["boulangerie", "pâtisserie", "ristorante", "pasticceria", "panificio"]),
        ("bills", ["aok", "magistrat", "gemeinde", "kommunalabgaben"]),
        ("transport", ["verkehrsbetriebe", "verkehrs-betriebe", "verkehrsgesellschaft"]),
        ("travel", ["flixtrain", "gästehaus"]),
        ("health", ["radiologie"]),
        ("shopping", ["otto gmbh", "otto (gmbh", "otto group", "otto.de"]),
        ("fitness", ["fitx", "fit x", "john reed", "anytime fitness", "fitness first", "kieser", "basic-fit", "basic fit", "fitnesspark", "migros fitnesspark", "update fitness", "injoy", "curves", "gold's gym", "easyfit", "elixia", "meridian spa", "aspria", "peloton", "classpass", "wellpass", "gympass", "egym", "hansefit", "sportunion", "kletterwelt", "bouldern", "bouldering", "boulderwelt", "turnverein", "sportverein", "tennisclub", "tennishalle", "schwimmhalle"]),
        ("gambling", ["lotto", "lotto24", "lottoland", "tipp24", "eurojackpot", "euromillionen", "jackpot", "oddset", "betano", "unibet", "betway", "admiral casino", "novomatic", "merkur spiel", "merkur casino", "merkur bets", "pokerstars", "partypoker", "mr green", "bet3000", "sportingbet", "swisslos", "loterie romande", "klassenlotterie", "spielbank", "spielcasino", "glücksspirale", "gluecksspirale", "postcode lotterie", "deutsche fernsehlotterie", "tipp3", "spielothek", "spielhalle", "wettbüro", "wettbuero"]),
        ("gaming", ["ubisoft", "electronic arts", "ea games", "ea sports", "ea play", "activision", "battle.net", "gog.com", "humble bundle", "g2a", "instant gaming", "greenmangaming", "roblox", "supercell", "king digital", "zynga", "mojang", "minecraft", "fortnite", "rockstar games", "take-two", "bethesda", "square enix", "bandai namco", "sega", "capcom", "konami", "paradox interactive", "google play games", "geforce now", "gamestop", "gamesplanet", "mmoga", "jagex", "runescape", "wargaming", "hoyoverse", "mihoyo", "nexon", "netease", "valve corporation", "steam purchase", "steam games"]),
        ("shopping", ["poco", "segmüller", "segmueller", "höffner", "hoeffner", "porta möbel", "porta moebel", "möbel kraft", "moebel kraft", "kare design", "home24", "wayfair", "westwing", "xenos", "sconto", "möbel boss", "moebel boss", "dänisches bettenlager", "daenisches bettenlager", "bettenlager", "matratzen concord", "dormando", "emma matratze", "pfister", "micasa", "conforama", "fly möbel", "euronics", "notebooksbilliger", "alternate", "mindfactory", "digitec", "interdiscount", "fust", "melectronics", "brack", "reichelt", "gravis", "samsung", "xiaomi", "huawei", "lenovo", "kleinanzeigen", "vinted", "momox", "rebuy", "medimops", "bonprix", "baur", "hessnatur", "ernstings", "takko", "orsay", "s.oliver", "tom tailor", "esprit", "gerry weber", "olymp", "weekday", "pimkie", "jack & jones", "vero moda", "reserved", "bonita", "hunkemöller", "hunkemoeller", "calzedonia", "tezenis", "intimissimi", "wöhrl", "woehrl", "breuninger", "galeria", "karstadt", "kaufhof", "manor", "jelmoli", "ochsner sport", "sport 2000", "bründl", "bruendl", "sport schuster", "sportscheck", "sport scheck", "rose bikes", "bike24", "fahrrad xxl", "canyon", "obi", "toom", "hellweg", "globus baumarkt", "bauspezi", "starkl", "bellaflora", "dehner", "pflanzen kölle", "pflanzen koelle", "garten-center", "gartencenter", "coop bau", "landi", "hugendubel", "osiander", "orell füssli", "orell fuessli", "ex libris", "weltbild", "buch.de", "smyths", "toys r us", "lego", "playmobil", "mytoys", "babymarkt", "baby-markt", "babyone", "zooplus", "zoo & co", "zoo und co", "futterhaus", "qualipet", "maxizoo", "parfümerie", "parfuemerie", "notino", "flaconi", "elektrofachmarkt", "elektromarkt", "moebelhaus", "möbelhaus", "einrichtungshaus", "mercateo", "idealo"]),
        ("travel", ["swiss international", "swiss air", "edelweiss", "brussels airlines", "iberia", "tap air", "tap portugal", "turkish airlines", "ita airways", "alitalia", "norwegian air", "scandinavian airlines", "finnair", "aer lingus", "condor", "tui", "tui cruises", "discover airlines", "laudamotion", "lauda", "transavia", "volotea", "pegasus", "czech airlines", "etihad", "qatar airways", "singapore airlines", "delta air", "united airlines", "american airlines", "air canada", "cathay", "thai airways", "aegean", "croatia airlines", "luxair", "db fernverkehr", "db vertrieb", "db regio", "db bahn", "flixtrain", "railjet", "trenitalia", "italo", "sncf", "ouigo", "thalys", "eurostar", "renfe", "nightjet", "interrail", "eurail", "rail europe", "omio", "cff", "motel", "hrs", "hotel.de", "hotels.com", "agoda", "kayak.com", "momondo", "skyscanner", "opodo", "lastminute", "ltur", "weg.de", "holidaycheck", "fti", "dertour", "der touristik", "schauinsland", "alltours", "ruefa", "rüfa", "ruf reisen", "gebeco", "studiosus", "neckermann reisen", "thomas cook", "jahn reisen", "sonnenklar", "marriott", "hilton", "hyatt", "accor", "ibis", "novotel", "mercure", "sofitel", "radisson", "holiday inn", "intercontinental", "best western", "wyndham", "motel one", "a&o", "meininger", "25hours", "steigenberger", "maritim", "nh hotel", "melia", "leonardo hotel", "arcotel", "austria trend", "falkensteiner", "b&b hotel", "premier inn", "jugendherberge", "naturfreunde", "campingplatz", "ferienwohnung", "ferienhaus", "vrbo", "homeaway", "interhome", "novasol", "center parcs", "europa-park", "europapark", "legoland", "disneyland", "enterprise rent", "buchbinder", "rent a car", "sunny cars", "aida cruises", "costa crociere", "msc cruises"]),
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

/// One-for-one repeat matching (B14, Karan 2026-12-14). Two identical rows (same day, amount and
/// name) are two real payments, two coffees, so a repeat is never dropped because it repeats.
/// A row is "already known" only while an existing copy is left to cover it: the store holds
/// one, the file holds two → one is known, one is new. Keyed by `Classifier.dupKey`.
public struct RepeatMatcher: Sendable {
    private var covered: [String: Int]
    private var used: [String: Int] = [:]
    public init(_ keys: [String]) { covered = keys.reduce(into: [:]) { $0[$1, default: 0] += 1 } }
    /// True (and uses up one copy) when an existing copy still covers `key`.
    public mutating func known(_ key: String) -> Bool {
        guard used[key, default: 0] < covered[key, default: 0] else { return false }
        used[key, default: 0] += 1; return true
    }
    /// Starts a new batch (the next file of the same import): `accepted` keys are now covered too,
    /// and the copies used up so far are free again, since each file is matched against everything before it.
    public mutating func nextBatch(adding accepted: [String]) {
        for k in accepted { covered[k, default: 0] += 1 }
        used = [:]
    }
}

