import Foundation

/// What money coming IN actually is. Decided with Karan, 2026-10-22: statements arrive
/// whole, and not every credit is income —
/// - **income**: earned or received for good (salary, interest, a client paying);
/// - **refund**: a shop paying back for goods returned — it REDUCES that category's
///   spending, in the cycle the refund arrives (closed cycles are never rewritten);
/// - **repaid**: a friend paying back their share of something paid for them — it also
///   reduces the category it paid for (a €100 dinner, €75 repaid → Eating out €25);
/// - **transfer**: between the user's own accounts — kept, not counted;
/// - **debt**: a loan received, or a loan repaid to the user — money in (D-founder-26);
///   debt links (C8) attach it to the person.
/// D-founder-29: the person sees refund and repaid as ONE choice, "Money back".
///
/// Storage keeps every total a plain sum, with no special case anywhere:
/// income/transfer/debt stay in `incomes` (only transfer `excluded`); refund/repaid live
/// in `transactions` as a NEGATIVE amount in the category they offset.
public enum CreditKind: String, CaseIterable, Sendable, Codable {
    case income, refund, repaid, transfer, debt

    public var label: String {
        switch self {
        case .income: return String(localized: "Income")
        // D-founder-29: one choice for the person; storage keeps refund (a shop) and repaid (a person) apart
        // only so a person's name is always masked and never shared
        case .refund, .repaid: return String(localized: "Money back")
        case .transfer: return String(localized: "Own transfer")
        case .debt: return String(localized: "Loan or debt")
        }
    }
    /// D-founder-29: what the person chooses from: Income, Money back, Moved, Loan.
    public static let choices: [CreditKind] = [.income, .refund, .transfer, .debt]
    /// The choice this kind shows as.
    public var asChoice: CreditKind { self == .repaid ? .refund : self }
    /// Money back: lives in `transactions`, negative, against a category.
    public var isMoneyBack: Bool { self == .refund || self == .repaid }
    /// Kept for the record, counted nowhere.
    /// D-founder-26: only an own transfer is moved. Borrowed money is money in (its repayments are money out); Debts tracks what is owed.
    public var isExcluded: Bool { self == .transfer }
}

public enum Credits {
    public struct Guess: Equatable, Sendable {
        public let kind: CreditKind
        /// For money back: the category it offsets.
        public let category: String?
        /// False when nothing on the phone could tell — those go to the AI (C3).
        public let sure: Bool
    }

    // whole-word or phrase matches (Classifier.keywordMatch), lowercased
    static let transferWords = ["umbuchung", "eigenübertrag", "eigenuebertrag", "übertrag", "uebertrag", "top-up", "topup",
                                "aufladung", "sparkonto", "savings", "own account", "eigenes konto", "exchanged to", "vault", "pocket"]
    // not "gutschrift": in German and Austrian bank text it means ANY money in ("Gutschrift Gehalt")
    static let refundWords = ["refund", "erstattung", "rückerstattung", "rueckerstattung", "retoure", "storno",
                              "chargeback", "return"]
    static let incomeWords = ["gehalt", "lohn", "salary", "payroll", "wages", "bezüge", "bezuege", "pension", "rente",
                              "zinsen", "interest", "dividend", "dividende", "honorar", "kindergeld", "familienbeihilfe", "ams"]
    static let debtWords = ["darlehen", "loan", "kreditauszahlung", "kredit auszahlung"]

    /// The phone's own reading of a credit, strongest signal first: the user's own rule, the
    /// bank's words (salary words FIRST), then the user's own name, then whether the sender is a shop.
    ///
    /// D-founder-19 (2026-12-13): the own-name check used to come first and be certain, so a salary
    /// whose payment text carried the holder's name ("GEHALT 11/2026 KARAN MODY") was filed as an
    /// own transfer and never counted, unseen. Now salary words win, and a name match alone is a
    /// suggestion (`sure: false`): it stays undecided and the import review asks.
    public static func guess(name: String, amount: Double, date: String, db: JadeDB, holder: String? = nil) -> Guess {
        let key = Corrections.key(name)
        let low = name.lowercased()
        let hits = { (words: [String]) in words.contains { Classifier.keywordMatch(low, $0) } }
        if let raw = db.creditRules[key], let k = CreditKind(rawValue: raw) {
            return Guess(kind: k, category: k.isMoneyBack ? category(for: k, name: name, amount: amount, date: date, db: db) : nil, sure: true)
        }
        if db.debtLinks[key] != nil { return Guess(kind: .debt, category: nil, sure: true) }     // a sender linked to a debt
        if hits(incomeWords) { return Guess(kind: .income, category: nil, sure: true) }
        if hits(transferWords) { return Guess(kind: .transfer, category: nil, sure: true) }
        if hits(debtWords) { return Guess(kind: .debt, category: nil, sure: true) }
        if hits(refundWords) { return Guess(kind: .refund, category: category(for: .refund, name: name, amount: amount, date: date, db: db), sure: true) }
        if let h = holder, isHolder(low, h) { return Guess(kind: .transfer, category: nil, sure: false) }
        // money in from somewhere the user BUYS from is a refund
        if let c = shopCategory(key, name: name, db: db) { return Guess(kind: .refund, category: c, sure: true) }
        return Guess(kind: .income, category: nil, sure: false)
    }

    /// Every token of the holder's name (2+ letters) appears in the credit's name.
    static func isHolder(_ low: String, _ holder: String) -> Bool {
        let parts = holder.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 2 }
        return parts.count >= 2 && parts.allSatisfy { Classifier.keywordMatch(low, String($0)) }
    }

    /// The category of a merchant the user has spent with, or one the classifier knows as a shop.
    static func shopCategory(_ key: String, name: String, db: JadeDB) -> String? {
        if let t = db.transactions.last(where: { $0.amount > 0 && Corrections.key($0.merchant) == key && !Corrections.isUnplaced($0.category) }) {
            return t.category
        }
        let c = BankSync.classifier(for: db).classify(name)
        return Corrections.isUnplaced(c) ? nil : c
    }

    /// The category money back offsets. A refund: the shop's. Paid back: the most recent
    /// payment in the 30 days before that was at least as big — a friend pays back a share
    /// of something the user paid in full. "other" when nothing fits; the user can change it.
    public static func category(for kind: CreditKind, name: String, amount: Double, date: String, db: JadeDB) -> String {
        // D-founder-29: the shop's category first, else the payment a person paid back their share of
        if let c = shopCategory(Corrections.key(name), name: name, db: db) { return c }
        guard let d = CalendarDay(iso: date) else { return "other" }
        let from = CalendarDay(serial: d.serial - 30).iso
        let candidates = db.transactions.filter { $0.amount >= amount && $0.excluded != true && $0.kind == nil && $0.date >= from && $0.date <= date }
        let best = candidates.max { a, b in a.date != b.date ? a.date < b.date : a.amount > b.amount }
        return best.map(\.category) ?? "other"
    }
}

extension JadeDB {
    /// `profile.credit_rules`: sender key → kind, written when the USER decides, so the next
    /// statement from that sender lands the same way without asking.
    public var creditRules: [String: String] {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [:] }
        return (Self.table(o, "profiles").first?["credit_rules"] as? [String: String]) ?? [:]
    }

    /// The account holder's name, for spotting transfers to and from themselves. Never sent anywhere.
    public var holderName: String? {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any],
              let n = Self.table(o, "profiles").first?["display_name"] as? String,
              !n.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return n
    }

    /// Re-files credits as `kind`, moving rows between the two tables as needed and keeping
    /// each row's id, date, amount and source. `category` applies to money back (nil: guessed
    /// per row). `remember` writes the sender's rule — only for decisions the user made.
    public func settingCreditKind(ids: Set<String>, _ kind: CreditKind, category: String? = nil, remember: Bool = false) throws -> JadeDB {
        // nothing eligible (unknown ids, or rows a debt link owns): the store is left as it is
        let movable = incomes.contains { ids.contains($0.id) && $0.debtLinked == nil }
            || transactions.contains { ids.contains($0.id) && $0.debtLinked == nil && $0.amount < 0 }
        guard movable else { return self }
        let me = self
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var tx = Self.table(o, "transactions"), inc = Self.table(o, "incomes")
            var moved: [[String: Any]] = [], keys = Set<String>()
            // pull every matching credit out of whichever table holds it (a debt-linked row
            // belongs to its link and is left alone)
            inc.removeAll { r in
                guard let id = r["id"] as? String, ids.contains(id), r["debt_linked"] == nil else { return false }
                moved.append(r); return true
            }
            tx.removeAll { r in
                guard let id = r["id"] as? String, ids.contains(id), r["debt_linked"] == nil, (r["amount"] as? Double ?? 0) < 0 else { return false }
                moved.append(r); return true
            }
            for r in moved {
                let name = (r["merchant"] as? String) ?? (r["label"] as? String) ?? ""
                let amount = abs(r["amount"] as? Double ?? 0)
                let date = r["date"] as? String ?? ""
                keys.insert(Corrections.key(name))
                var out: [String: Any] = r
                for f in ["merchant", "label", "category", "excluded", "kind", "amount"] { out[f] = nil }
                // D-founder-29: Money back from a shop is a refund; from anyone else it is stored as repaid, so the name is masked
                let kind = kind.isMoneyBack ? (Credits.shopCategory(Corrections.key(name), name: name, db: me) != nil ? CreditKind.refund : .repaid) : kind
                out["kind"] = kind.rawValue
                if kind.isMoneyBack {
                    out["merchant"] = name
                    out["amount"] = -amount
                    out["category"] = category ?? Credits.category(for: kind, name: name, amount: amount, date: date, db: me)
                    tx.append(out)
                } else {
                    out["label"] = name
                    out["amount"] = amount
                    if kind.isExcluded { out["excluded"] = true }
                    inc.append(out)
                }
            }
            o["transactions"] = tx; o["incomes"] = inc
            if remember {
                var p = Self.table(o, "profiles")
                if !p.isEmpty {
                    var rules = (p[0]["credit_rules"] as? [String: Any]) ?? [:]
                    for k in keys { rules[k] = kind.rawValue }
                    p[0]["credit_rules"] = rules; o["profiles"] = p
                }
            }
        })
    }

    /// D-founder-19 repair: money in that the PHONE filed as an own transfer (no rule from the
    /// user, no transfer word such as "Umbuchung" in the name) goes back to undecided, so the
    /// import review shows it. Rows the user decided, and debt-linked rows, are left alone.
    /// Returns the new store and how many rows moved.
    public func undecidingGuessedTransfers() throws -> (db: JadeDB, count: Int) {
        let rules = creditRules
        let ids = Set(incomes.filter { e in
            guard e.kind == CreditKind.transfer.rawValue, e.debtLinked == nil else { return false }
            let name = e.label ?? ""
            if rules[Corrections.key(name)] != nil { return false }
            let low = name.lowercased()
            return !Credits.transferWords.contains { Classifier.keywordMatch(low, $0) }
        }.map(\.id))
        guard !ids.isEmpty else { return (self, 0) }
        let db = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var inc = Self.table(o, "incomes")
            for i in inc.indices {
                guard let id = inc[i]["id"] as? String, ids.contains(id) else { continue }
                inc[i]["kind"] = nil; inc[i]["excluded"] = nil
            }
            o["incomes"] = inc
        })
        return (db, ids.count)
    }

    /// Income rows back to undecided (no kind, counted). For Undo of an AI re-filing.
    public func undecidingCredits(_ ids: Set<String>) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var inc = Self.table(o, "incomes")
            for i in inc.indices where ids.contains(inc[i]["id"] as? String ?? "") && inc[i]["debt_linked"] == nil {
                inc[i]["kind"] = nil; inc[i]["excluded"] = nil
            }
            o["incomes"] = inc
        })
    }

    /// One sender's rule set to `raw`, or removed when nil.
    public func settingCreditRule(_ key: String, _ raw: String?) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var p = Self.table(o, "profiles"); guard !p.isEmpty else { return }
            var all = (p[0]["credit_rules"] as? [String: Any]) ?? [:]
            all[key] = raw
            p[0]["credit_rules"] = all; o["profiles"] = p
        })
    }

    /// Writes sender → kind rules without touching any row (the rows were filed already).
    public func rememberingCredits(_ rules: [String: CreditKind]) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var p = Self.table(o, "profiles"); guard !p.isEmpty else { return }
            var all = (p[0]["credit_rules"] as? [String: Any]) ?? [:]
            for (k, v) in rules { all[k] = v.rawValue }
            p[0]["credit_rules"] = all; o["profiles"] = p
        })
    }

    /// Credits still undecided (no `kind`): income rows nobody has looked at yet.
    public var undecidedCredits: [IncomeEntry] { incomes.filter { $0.kind == nil && $0.excluded != true } }

    /// After a bank sync: files every undecided credit the phone is SURE about. The rest
    /// stay income, undecided, for the AI (C3) or the user.
    public func sortingCredits() throws -> JadeDB {
        var db = self
        let holder = holderName
        for e in undecidedCredits {
            let g = Credits.guess(name: e.label ?? "", amount: e.amount, date: e.date, db: db, holder: holder)
            guard g.sure else { continue }
            db = try db.settingCreditKind(ids: [e.id], g.kind, category: g.category)
        }
        return db
    }
}
