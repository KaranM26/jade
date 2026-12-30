import Foundation

// The money model Karan agreed on 2026-12-14 (D-founder-24; product/journeys/all-flows Part 1):
// plain bookkeeping. Every payment is money in, money out, or moved between your own accounts.
// Money out is either a BILL (a regular commitment, its amount may vary) or EVERYDAY, decided by its
// category: a default per category that the user can change. The month is one sum:
//
//     left over = money in − bills − everyday
//
// What the user said in setup (income, usual bills, savings) is the PLAN. It is never subtracted
// from what happened; that was the double count (Engineering E1: €299 shown, €1,265.96 true).

extension Categories {
    /// Out of the standard list since 2026-12-14 but still counted wherever old rows carry them.
    public static let legacy: [String] = ["gambling", "gaming"]
    /// Every key a total must sum when it does not know the store: the standard set plus the legacy keys.
    public static let counted: [String] = builtIn + legacy

    /// Standard categories that are bills by default. Everything else, custom ones included, is everyday.
    public static let billsByDefault: Set<String> = ["housing", "utilities", "phone_internet", "insurance",
                                                     "subscriptions", "fitness", "debt_repayments", "bills"]

    public enum Group: String, Sendable, Equatable { case bills, everyday }

    /// A category's group: the user's choice when there is one, else the default.
    public static func group(_ key: String, overrides: [String: String]? = nil) -> Group {
        if let o = overrides?[key], let g = Group(rawValue: o) { return g }
        return billsByDefault.contains(key) ? .bills : .everyday
    }

    /// The classifier still files rent, energy, phone and insurance together as `bills` (its keyword
    /// lists are shared with Android and pinned by generated vectors). New rows are split here into
    /// the standard bill categories; what matches none stays `bills` ("Other bills").
    public static func refineBills(_ merchant: String) -> String {
        let m = merchant.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { m.contains($0) } }
        if has(["miete", "mietzins", "betriebskosten", "hausverwaltung", "wiener wohnen", "wohnbau", "genossenschaft", "landlord"]) { return "housing" }
        if has(["versicherung", "krankenkasse", "gesundheitskasse", "uniqa", "allianz", "wiener städtische", "wiener staedtische", "generali",
                "zurich", "ergo ", "insurance", "barmer", "techniker krankenkasse", "aok"]) { return "insurance" }
        if has(["a1 telekom", "a1telekom", "magenta", "telekom", "t-mobile", "drei.at", "hutchison", "yesss", "spusu", "hot telekom", "hofer telekom",
                "telering", "educom", "vodafone", "congstar", "o2 ", "telefonica", "telefónica", "1&1", "liwest", "kabelplus", "swisscom", "sunrise",
                "internet", "mobilfunk"]) { return "phone_internet" }
        if has(["energie", "wiener netze", "evn", "verbund", "fernwärme", "fernwaerme", "gasnetz", "strom", "stadtwerke", "kommunal", "abwasser",
                "müll", "muell", "kanal", "wasser", "gis", "orf-beitrag", "beitragsservice"]) { return "utilities" }
        return "bills"
    }

    /// `refineBills` for a classifier answer: only `bills` is split.
    public static func refined(_ category: String, merchant: String) -> String {
        category == "bills" ? refineBills(merchant) : category
    }
}

/// One cycle as a statement: the three lines and their result. Pure, from rows already in the store.
extension Categories {
    /// D-founder-28: pace, the usual curve and Treat read EVERYDAY spending only, so rent day never moves them.
    public static func everydayRows(_ txs: [Transaction], overrides: [String: String]?) -> [Transaction] {
        txs.filter { group($0.category, overrides: overrides) == .everyday }
    }
}

public struct Ledger: Sendable, Equatable {
    /// Money that arrived in the cycle (not excluded), maybe €0. Walk finding 1 / Flow 15 §1.4: the plan's income is
    /// never "in"; while none has arrived, `inIsExpected` is set and the plan's pay is `expectedIn`, its own line.
    public let moneyIn: Double
    public let inIsExpected: Bool
    /// The plan's pay for this cycle (its share in the first one) while nothing has come in yet; nil otherwise.
    public var expectedIn: Double?
    /// Flow 16 S7: false for "very irregular" pay, so the expected pay is shown without a day.
    public var expectedOnDay = true
    public let bills: Double
    public let everyday: Double
    public var out: Double { ((bills + everyday) * 100).rounded() / 100 }
    public var leftOver: Double { ((moneyIn - bills - everyday) * 100).rounded() / 100 }
    /// Bills paid last cycle that have not shown up in this one yet: name and last amount. A note, not part of the sum.
    public let stillToCome: [Due]
    /// The optional plan line: only when the user set what they want to save.
    public let savingsGoal: Double
    public var freeToSpend: Double? {
        guard savingsGoal > 0 else { return nil }
        return ((leftOver - dueTotal - savingsGoal) * 100).rounded() / 100
    }
    /// The bills still to come, summed: kept back from every "a day" figure (D-engineering-6, pilot fixes group 4).
    public var dueTotal: Double { (stillToCome.reduce(0) { $0 + $1.amount } * 100).rounded() / 100 }
    /// What is left over once the bills still to come are paid; the base of every "a day" figure.
    public var afterBills: Double { ((leftOver - dueTotal) * 100).rounded() / 100 }

    public struct Due: Sendable, Equatable {
        public let name: String; public let amount: Double
        /// When it was paid last cycle: its usual day (walk finding 2: "may have been paid after …").
        public var lastDate: String? = nil
        /// A bill typed in setup (Flow 15 §1.4a): its key, and the payment Jade asks about, if any. nil for last cycle's bills.
        public var billKey: String? = nil
        public var question: TypedBills.Question? = nil
        public init(name: String, amount: Double, lastDate: String? = nil) { self.name = name; self.amount = amount; self.lastDate = lastDate }
    }
    /// Every typed bill this cycle, paid and skipped ones included: the "Bills still to come" sheet's source.
    public var typedBills: [TypedBills.Line] = []
    /// D-founder-26: nothing is hidden. Money moved between the user's own accounts is shown, outside in and out.
    /// A row that duplicates a receipt (`settled_by`) is the same payment, not moved, so it is in neither.
    public let movedOut: Double
    public let movedIn: Double
    /// B3: rows in this cycle still in another currency, left out of every total: count and their currency codes.
    /// D-founder-35: loan money that passed through (borrowed in, paid back out; or lent and returned). Moved, shown on its own.
    public var loanOut = 0.0
    public var loanIn = 0.0
    public var notCounted = 0
    public var notCountedCodes: [String] = []

    public init(moneyIn: Double, inIsExpected: Bool, bills: Double, everyday: Double, stillToCome: [Due], savingsGoal: Double,
                movedOut: Double = 0, movedIn: Double = 0) {
        self.moneyIn = moneyIn; self.inIsExpected = inIsExpected; self.bills = bills; self.everyday = everyday
        self.stillToCome = stillToCome; self.savingsGoal = savingsGoal; self.movedOut = movedOut; self.movedIn = movedIn
    }

    /// D-founder-28: the one alert test, for notifications and insights. Quiet while pay is still expected (left over is
    /// naturally low before payday); otherwise below €0, or below the savings goal when one is set.
    /// D-founder-32: a savings goal above what comes in can never be met, so the alert compares with €0 then.
    public var isShort: Bool { !inIsExpected && leftOver < (savingsGoal > moneyIn ? 0 : max(0, savingsGoal)) }

    /// The cycle at `bounds`, with `previous` (the cycle before) used only to find bills still to come.
    public static func of(profile: Profile, transactions: [Transaction], income: [IncomeEntry],
                          bounds: CycleBounds, previous: CycleBounds?, categoryKeys: [String], share: Double = 1) -> Ledger {
        let t = Cycle.totals(transactions: transactions, income: income, bounds: bounds,
                             budget: Budget(profile: profile), categoryKeys: categoryKeys)
        let groups = profile.categoryGroups
        var bills = 0.0, everyday = 0.0
        for (k, v) in t.byCategory {
            if Categories.group(k, overrides: groups) == .bills { bills += v } else { everyday += v }
        }
        let expected = t.income == 0 && profile.income > 0
        let base = FX.base(profile.currency)
        func own(_ c: String?) -> Bool { (FX.code(c) ?? base) == base }
        // last cycle's bill payees, seen again this cycle or not (only the unseen are still to come)
        var last: [TypedBills.LastCycle] = []
        if let previous {
            func billRows(_ b: CycleBounds) -> [Transaction] {
                transactions.filter { $0.excluded != true && $0.amount > 0 && b.contains(iso: $0.date)
                    && Categories.group($0.category, overrides: groups) == .bills && categoryKeys.contains($0.category) }
            }
            let seen = Set(billRows(bounds).map { Corrections.key($0.merchant) })
            var sum: [String: (name: String, amount: Double, date: String, category: String)] = [:]
            var order: [String] = []
            for r in billRows(previous) {
                let k = Corrections.key(r.merchant)
                if sum[k] == nil { order.append(k) }
                let prior = sum[k]
                let newer = r.date > (prior?.date ?? "")
                sum[k] = (r.merchant, (prior?.amount ?? 0) + r.amount,   // the last row's name, as before
                           newer ? r.date : prior!.date, newer ? r.category : prior!.category)
            }
            last = order.map { k in let v = sum[k]!
                return TypedBills.LastCycle(key: k, name: v.name, amount: (v.amount * 100).rounded() / 100, category: v.category, lastDate: v.date, stillToCome: !seen.contains(k)) }
        }
        // Flow 15 §1.4a: bills typed in setup, until their payment is in; nothing while there are no payments at all
        let typed = TypedBills.bills(profile)
        var resolved: TypedBills.Result?
        if !typed.isEmpty, !(transactions.isEmpty && income.isEmpty) {
            let payments = TypedBills.payments(transactions, bounds: bounds, currency: profile.currency, categoryKeys: categoryKeys)
            resolved = TypedBills.resolve(bills: typed, payments: payments, lastCycle: last, memory: profile.typedBillMemory, cycleStart: bounds.start.iso, groups: profile.categoryGroups)
        }
        let merged = resolved?.mergedLastCycle ?? []
        var due = last.filter { $0.stillToCome && !merged.contains($0.key) }.map { Due(name: $0.name, amount: $0.amount, lastDate: $0.lastDate) }
        for l in resolved?.lines ?? [] where l.held > 0 {
            var d = Due(name: l.name, amount: l.held, lastDate: l.lastDate)
            d.billKey = l.key; d.question = l.question
            due.append(d)
        }
        due.sort { $0.amount != $1.amount ? $0.amount > $1.amount : ($0.name.lowercased(), $0.name) < ($1.name.lowercased(), $1.name) }   // ties by name, any case (ledger-v1 stc_ties)
        // the cycle the user joined in expects only its part of a month's pay (`CycleBounds.share`)
        // B3: a row in another currency is in no total, moved and loan lines included (80 CHF is not €80 moved),
        // and the hero's "not counted" note lists it whether or not it is a move. A receipt-settled row is no payment at all.
        let foreign = (transactions.filter { $0.settledBy == nil && bounds.contains(iso: $0.date) }.map(\.currency)
                       + income.filter { bounds.contains(iso: $0.date) }.map(\.currency))
            .compactMap { FX.code($0) }.filter { $0 != base }
        var l = Ledger(moneyIn: t.income, inIsExpected: expected,
                      bills: (bills * 100).rounded() / 100, everyday: (everyday * 100).rounded() / 100,
                      stillToCome: due, savingsGoal: profile.investGoal,
                      movedOut: (transactions.filter { $0.excluded == true && $0.amount > 0 && $0.settledBy == nil && $0.debtLinked == nil && bounds.contains(iso: $0.date) && own($0.currency) }
                                    .reduce(0) { $0 + $1.amount } * 100).rounded() / 100,
                      movedIn: (income.filter { $0.excluded == true && $0.debtLinked == nil && bounds.contains(iso: $0.date) && own($0.currency) }.reduce(0) { $0 + $1.amount } * 100).rounded() / 100)
        l.expectedOnDay = !profile.payDayIsLoose   // Flow 16 S7
        l.loanOut = (transactions.filter { $0.excluded == true && $0.amount > 0 && $0.debtLinked != nil && bounds.contains(iso: $0.date) && own($0.currency) }.reduce(0) { $0 + $1.amount } * 100).rounded() / 100
        l.loanIn = (income.filter { $0.excluded == true && $0.debtLinked != nil && bounds.contains(iso: $0.date) && own($0.currency) }.reduce(0) { $0 + $1.amount } * 100).rounded() / 100
        l.notCounted = foreign.count; l.notCountedCodes = Array(Set(foreign)).sorted()
        l.typedBills = resolved?.lines ?? []
        l.expectedIn = expected ? (profile.income * share * 100).rounded() / 100 : nil
        return l
    }
}

extension JadeDB {
    /// Moves a category between Bills and Everyday. Only a choice that differs from the default is stored.
    public func settingCategoryGroup(_ key: String, to group: Categories.Group) throws -> JadeDB {
        var g = profile?.categoryGroups ?? [:]
        if Categories.group(key) == group { g[key] = nil } else { g[key] = group.rawValue }
        return try settingProfileFields(["category_groups": g.isEmpty ? .null : .object(g.mapValues { .string($0) })])
    }
}
