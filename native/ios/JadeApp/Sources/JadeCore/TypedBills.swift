import Foundation

/// Flow 15 §1.4a (D-design-q2, Karan 2026-12-30): each bill typed in setup is held back from Free to spend, once a
/// cycle, until its real payment is in the app. It never changes Money in, Bills, Everyday or Left over: it goes into
/// `Ledger.stillToCome`, which Free to spend, Plan, every "a day" figure, the widget, Siri and the spare-money insight read.
/// When unsure it keeps holding back and asks ("Is this your Rent?"); the answers are remembered per payee on the phone.
public enum TypedBills {
    /// What the user told the app, stored on the profile (encrypted store, so in backups; gone with "Delete everything").
    public struct Memory: Sendable, Equatable {
        /// payee key (`Corrections.key`) → bill key (`Subscriptions.key`) → Yes (true) or No (false)
        public var answers: [String: [String: Bool]] = [:]
        /// cycle start (ISO) → bill keys the user marked "Not this cycle"
        public var skips: [String: [String]] = [:]
        /// cycle start (ISO) → bill key → the payment chosen for it ("Choose the payment…")
        public var picks: [String: [String: String]] = [:]
        public init(answers: [String: [String: Bool]] = [:], skips: [String: [String]] = [:], picks: [String: [String: String]] = [:]) {
            self.answers = answers; self.skips = skips; self.picks = picks
        }
    }

    /// A payment Jade wants the user to confirm or deny for one bill (rule 2, or rule 3's last-cycle look-alike).
    public struct Question: Sendable, Equatable {
        public let payeeKey: String, payee: String, date: String, amount: Double
        /// This cycle's payment; nil when the look-alike is last cycle's payment.
        public let transactionID: String?
    }

    /// One typed bill this cycle.
    public struct Line: Sendable, Equatable {
        public let key: String, name: String
        /// The typed amount, or the larger of it and last cycle's payment when they are one bill (rule 3).
        public let amount: Double
        /// What is still held back: the amount, the rest after a part payment, or 0 once paid or skipped.
        public let held: Double
        public let settledBy: String?
        public let skipped: Bool
        public let question: Question?
        /// Last cycle's payment merged into this line (rule 3): its usual day.
        public let lastDate: String?
        /// Design check 12-30: set when the user's own answer or pick settled it (not the name or the rent rule), so the
        /// sheet can list it as "Paid: …" with an Undo for a wrong Yes.
        public var answeredBy: Settlement? = nil
    }

    /// The payment a remembered answer or a pick matched to a typed bill.
    public struct Settlement: Sendable, Equatable {
        public let payeeKey: String, payee: String, date: String, amount: Double
    }

    /// A bill payee from last cycle, as `Ledger.of` sees it (seen again this cycle or not).
    public struct LastCycle: Sendable, Equatable {
        public let key: String, name: String, amount: Double, category: String, lastDate: String?
        /// false when the payee has already come this cycle (then it is no "still to come" line).
        public let stillToCome: Bool
        public init(key: String, name: String, amount: Double, category: String, lastDate: String?, stillToCome: Bool) {
            self.key = key; self.name = name; self.amount = amount; self.category = category; self.lastDate = lastDate; self.stillToCome = stillToCome
        }
    }

    public struct Result: Sendable, Equatable {
        public let lines: [Line]
        /// Last cycle's payees that are the same bill as a typed one (rule 3): not listed on their own.
        public let mergedLastCycle: Set<String>
    }

    static let rentNames: Set<String> = ["rent", "miete"]
    static let housing = "housing"

    /// The typed bills that count: a name and an amount above 0 (rule 9).
    public static func bills(_ p: Profile) -> [FixedExpense] {
        (p.fixedExpenses ?? []).filter { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty && $0.amount > 0 }
    }

    static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 0.1 * b + 1e-9 }

    /// - Parameters:
    ///   - payments: this cycle's money out that can settle a bill (counted as spending: not moved, not a loan,
    ///     in the home currency, not a receipt's duplicate), oldest first.
    ///   - cycleStart: the cycle's first day (ISO), the key for "Not this cycle" and chosen payments.
    ///   - groups: the user's Bills/Everyday choices (`Profile.categoryGroups`), for who may be asked about.
    public static func resolve(bills: [FixedExpense], payments: [Transaction], lastCycle: [LastCycle],
                               memory: Memory, cycleStart: String, groups: [String: String]? = nil) -> Result {
        struct Bill { let key: String; let name: String; var amount: Double; var lastDate: String?; var lastKeys: Set<String> }
        let skipped = Set(memory.skips[cycleStart] ?? [])
        let picks = memory.picks[cycleStart] ?? [:]
        func said(_ payee: String, _ bill: String) -> Bool? { memory.answers[payee]?[bill] }
        func isRent(_ b: String) -> Bool { rentNames.contains(b) }

        // rule 1, for any payee: the user said so, the names match, or it is rent paid to housing within 10%
        func matches(_ bill: Bill, payeeKey: String, merchant: String, category: String, amount: Double) -> Bool {
            if let s = said(payeeKey, bill.key) { return s }
            if Plan.keyMatch(bill.key, Subscriptions.key(merchant)) { return true }
            return isRent(bill.key) && category == housing && near(amount, bill.amount)
        }

        var list: [Bill] = []
        var merged = Set<String>()
        for f in bills {
            let k = Subscriptions.key(f.label)
            guard !k.isEmpty, !list.contains(where: { $0.key == k }) else { continue }
            var b = Bill(key: k, name: f.label.trimmingCharacters(in: .whitespaces), amount: (f.amount * 100).rounded() / 100, lastDate: nil, lastKeys: [])
            // rule 3: last cycle's payment of the same bill is one line, the larger amount
            for l in lastCycle where !merged.contains(l.key) && matches(b, payeeKey: l.key, merchant: l.name, category: l.category, amount: l.amount) {
                merged.insert(l.key); b.lastKeys.insert(l.key)
                b.amount = max(b.amount, l.amount)
                if l.stillToCome { b.lastDate = max(b.lastDate ?? "", l.lastDate ?? "") }
            }
            list.append(b)
        }

        // rule 1, strongest first; one payment settles one bill; closest amount, then the earlier date
        var used = Set<String>()
        var settled: [String: Transaction] = [:]
        func claim(_ ok: (Bill, Transaction) -> Bool) {
            for b in list where settled[b.key] == nil && !skipped.contains(b.key) {
                let fit = payments.filter { !used.contains($0.id) && ok(b, $0) }
                    .min { (abs($0.amount - b.amount), $0.date) < (abs($1.amount - b.amount), $1.date) }
                if let t = fit { used.insert(t.id); settled[b.key] = t }
            }
        }
        claim { b, t in picks[b.key] == t.id }
        claim { b, t in said(Corrections.key(t.merchant), b.key) == true || b.lastKeys.contains(Corrections.key(t.merchant)) }
        claim { b, t in said(Corrections.key(t.merchant), b.key) == nil && Plan.keyMatch(b.key, Subscriptions.key(t.merchant)) }
        claim { b, t in said(Corrections.key(t.merchant), b.key) == nil && isRent(b.key) && t.category == housing && near(t.amount, b.amount) }

        var asked = Set<String>()
        let lines = list.map { b -> Line in
            if skipped.contains(b.key) {
                return Line(key: b.key, name: b.name, amount: b.amount, held: 0, settledBy: nil, skipped: true, question: nil, lastDate: b.lastDate)
            }
            if let t = settled[b.key] {
                // rule 4: the real payment replaces the typed amount; half or less is a part payment, the rest stays
                let held = t.amount <= b.amount / 2 ? ((b.amount - t.amount) * 100).rounded() / 100 : 0
                var line = Line(key: b.key, name: b.name, amount: b.amount, held: held, settledBy: t.id, skipped: false, question: nil, lastDate: b.lastDate)
                if picks[b.key] == t.id || said(Corrections.key(t.merchant), b.key) == true {
                    line.answeredBy = Settlement(payeeKey: Corrections.key(t.merchant), payee: t.merchant, date: t.date, amount: t.amount)
                }
                return line
            }
            // rule 2: a payment that settles nothing else, within 10%, not answered for this bill: ask once
            // Design check 12-30: never about a payment in an Everyday category ("other" excepted): a cafe is not a bill
            func askable(_ t: Transaction) -> Bool { t.category == "other" || Categories.group(t.category, overrides: groups) == .bills }
            var q: Question?
            if let t = payments.filter({ askable($0) && !used.contains($0.id) && !asked.contains($0.id) && said(Corrections.key($0.merchant), b.key) == nil && near($0.amount, b.amount) })
                .min(by: { (abs($0.amount - b.amount), $0.date) < (abs($1.amount - b.amount), $1.date) }) {
                asked.insert(t.id)
                q = Question(payeeKey: Corrections.key(t.merchant), payee: t.merchant, date: t.date, amount: t.amount, transactionID: t.id)
            } else if let l = lastCycle.first(where: { $0.stillToCome && !merged.contains($0.key) && said($0.key, b.key) == nil && near($0.amount, b.amount) }) {
                // rule 3: only a similar amount last cycle: both stay, and the question is about that payee
                q = Question(payeeKey: l.key, payee: l.name, date: l.lastDate ?? "", amount: l.amount, transactionID: nil)
            }
            return Line(key: b.key, name: b.name, amount: b.amount, held: b.amount, settledBy: nil, skipped: false, question: q, lastDate: b.lastDate)
        }
        return Result(lines: lines, mergedLastCycle: merged)
    }
}

extension TypedBills {
    /// The payments that can settle a bill this cycle (rule 1): money out counted as spending, oldest first.
    /// `categoryKeys`: only rows in a counted category (as `Cycle.totals`), so a payment outside Left over settles nothing.
    public static func payments(_ transactions: [Transaction], bounds: CycleBounds, currency: String?, categoryKeys: [String]? = nil) -> [Transaction] {
        let base = FX.base(currency)
        return transactions.filter { $0.excluded != true && $0.amount > 0 && $0.debtLinked == nil && $0.settledBy == nil
            && bounds.contains(iso: $0.date) && (FX.code($0.currency) ?? base) == base
            && (categoryKeys?.contains($0.category) ?? true) }.sorted { $0.date < $1.date }
    }

    /// "Choose the payment…": this cycle's money out, closest amount to the bill first, then the earlier date.
    public static func choices(for line: Line, payments: [Transaction]) -> [Transaction] {
        payments.sorted { (abs($0.amount - line.amount), $0.date) < (abs($1.amount - line.amount), $1.date) }
    }
}

extension TypedBills.Memory {
    /// "Is this your Rent?" Yes or No, remembered for that payee and that bill.
    public mutating func answer(payeeKey: String, bill: String, yes: Bool) {
        answers[payeeKey, default: [:]][bill] = yes
    }
    /// "Choose the payment…": settles the bill this cycle, and is remembered for that payee unless it is a card bill,
    /// which can hold many things.
    public mutating func choose(_ payment: Transaction, bill: String, cycleStart: String) {
        picks[cycleStart, default: [:]][bill] = payment.id
        if payment.category != "credit_card" { answer(payeeKey: Corrections.key(payment.merchant), bill: bill, yes: true) }
    }
    /// Design check 12-30: takes back a wrong Yes or pick: the bill is held again this cycle and the payee's answer is
    /// forgotten, so Jade asks again.
    public mutating func unsettle(_ bill: String, payeeKey: String, cycleStart: String) {
        picks[cycleStart]?[bill] = nil
        if picks[cycleStart]?.isEmpty == true { picks[cycleStart] = nil }
        answers[payeeKey]?[bill] = nil
        if answers[payeeKey]?.isEmpty == true { answers[payeeKey] = nil }
    }
    /// "Not this cycle", and its Undo.
    public mutating func skip(_ bill: String, cycleStart: String) {
        if !(skips[cycleStart] ?? []).contains(bill) { skips[cycleStart, default: []].append(bill) }
    }
    public mutating func undoSkip(_ bill: String, cycleStart: String) {
        skips[cycleStart]?.removeAll { $0 == bill }
    }
}

extension Profile {
    /// The remembered answers, skips and picks (§1.4a); empty in a store or backup written before them.
    public var typedBillMemory: TypedBills.Memory {
        TypedBills.Memory(answers: billAnswers ?? [:], skips: billSkips ?? [:], picks: billPicks ?? [:])
    }
}

extension JadeDB {
    /// Stores the memory, keeping skips and picks for `cycleStart` only: nothing unpaid carries over (rule 6).
    public func settingTypedBillMemory(_ m: TypedBills.Memory, cycleStart: String) throws -> JadeDB {
        let skips = (m.skips[cycleStart] ?? []).isEmpty ? [:] : [cycleStart: m.skips[cycleStart]!]
        let picks = (m.picks[cycleStart] ?? [:]).isEmpty ? [:] : [cycleStart: m.picks[cycleStart]!]
        let answers = JSONValue.object(m.answers.mapValues { .object($0.mapValues { .bool($0) }) })
        let sk = JSONValue.object(skips.mapValues { .array($0.map { .string($0) }) })
        let pk = JSONValue.object(picks.mapValues { .object($0.mapValues { .string($0) }) })
        return try settingProfileFields([
            "bill_answers": m.answers.isEmpty ? .null : answers,
            "bill_skips": skips.isEmpty ? .null : sk,
            "bill_picks": picks.isEmpty ? .null : pk,
        ])
    }
}
