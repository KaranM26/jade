import Foundation

/// Flow 06 — cycle close and recap. Ported from web/app.html: `closeCycle`, `streak`,
/// `pendingRecap`, `recapCards`, `saveMood`; checked against `recap_vectors.json`
/// (scratchpad/gen_recap_vectors.mjs runs the real JS).
///
/// THE STREAK NEVER LEAVES THE DEVICE. It is the agreed success signal, and on-device
/// only is the condition that makes measuring it legitimate at all.
///
/// Native fixes over the web, pinned in RecapTests:
/// - `actual` is the hero's own cycle total (`Cycle.totals`). The web summed the rows
///   itself, so with fixed costs blended into the charts it compared a budget that
///   includes the rent against spending that does not, and called it "under";
/// - "Your three biggest were Shopping, — and —." names only what there is;
/// - the mood answers live in the encrypted store (`mood_log`), not plain localStorage.
public struct CycleRecord: Codable, Equatable, Sendable {
    public struct Top: Codable, Equatable, Sendable { public let category: String; public let amount: Double }
    public let start: String, end: String
    public let budget: Double, actual: Double
    /// "under" | "over" — written once at close, so late data cannot rewrite a verdict.
    public let verdict: String
    public let top: [Top]
    public let closedAt: String?
    /// D-founder-28: records closed since 2026-12-14 are the month statement. `budget` then holds money in and
    /// `actual` money out, so "under" means money was left over. Older records keep their budget meaning and lack these.
    public var moneyIn: Double? = nil
    public var bills: Double? = nil
    public var everyday: Double? = nil
    /// Karan, 2026-12-14: the Recap tree grows with money moved to your own accounts (savings), net of money
    /// moved back, card bills left out. Nil on records closed before this, which then get no harvest.
    public var movedToSavings: Double? = nil

    public var isUnder: Bool { verdict == "under" }
    public var isStatement: Bool { moneyIn != nil }
    enum CodingKeys: String, CodingKey { case start, end, budget, actual, verdict, top, bills, everyday; case closedAt = "closed_at"; case moneyIn = "money_in"; case movedToSavings = "moved_to_savings" }
}

public struct Streak: Equatable, Sendable { public let current: Int, best: Int, total: Int }

public struct RecapCard: Equatable, Sendable {
    public enum Kind: Sendable { case verdict, shape, surprise, streak, mood }
    public enum Tone: String, Sendable { case pop, bad, neutral, info }
    public let kind: Kind, label: String, big: String, tone: Tone, line: String, sub: String
}

public enum Recap {
    /// `RECAP_MIN_TX`: a verdict on three transactions is not a verdict.
    public static let minTransactions = 4

    /// `closeCycle`: the record for one ended cycle, or nil when it is too thin to judge.
    public static func close(_ bounds: CycleBounds, transactions: [Transaction], income: [IncomeEntry],
                             budget: Budget, categoryKeys: [String], now: Date, groups: [String: String]? = nil) -> CycleRecord? {
        let rows = transactions.filter { $0.excluded != true && bounds.contains(iso: $0.date) }
        guard rows.count >= minTransactions else { return nil }
        let t = Cycle.totals(transactions: transactions, income: income, bounds: bounds, budget: budget, categoryKeys: categoryKeys)
        // D-founder-28: the month statement. Money in is what arrived (a closed cycle expects nothing).
        let actual = t.spent, view = t.income
        // R2 (Engineering setup stress test, 2026-12-14): the data starts inside this cycle and nothing came
        // in, so its pay most likely landed before the data does. A statement of "€0 in, more went out" would
        // be wrong; leave the cycle unclosed until older data arrives.
        let earliest = (transactions.map(\.date) + income.map(\.date)).min()
        // Only when the data does carry money in elsewhere: with none at all, there is no pay to have missed.
        let hasIncome = income.contains { $0.excluded != true }
        if view == 0, hasIncome, let e = earliest, e > bounds.start.iso { return nil }
        var bills = 0.0
        for (k, v) in t.byCategory where Categories.group(k, overrides: groups) == .bills { bills += v }
        let movedOut = transactions.filter { $0.excluded == true && $0.amount > 0 && $0.settledBy == nil && $0.debtLinked == nil && $0.category != "credit_card" && bounds.contains(iso: $0.date) }
            .reduce(0) { $0 + $1.amount }
        let movedBack = income.filter { $0.excluded == true && $0.debtLinked == nil && bounds.contains(iso: $0.date) }.reduce(0) { $0 + $1.amount }
        var order: [String] = [], byCat: [String: Double] = [:]
        for t in rows {
            let k = t.category.isEmpty ? "other" : t.category
            if byCat[k] == nil { order.append(k) }
            byCat[k, default: 0] += t.amount   // signed: a refund reduces its category
        }
        // JS sort is stable: ties keep first-seen order
        let top = order.enumerated().sorted { byCat[$0.1]! != byCat[$1.1]! ? byCat[$0.1]! > byCat[$1.1]! : $0.0 < $1.0 }
            .prefix(3).map { CycleRecord.Top(category: $0.1, amount: byCat[$0.1]!) }
        return CycleRecord(start: bounds.start.iso, end: bounds.end.iso,
                           budget: (view * 100).rounded() / 100, actual: (actual * 100).rounded() / 100,
                           verdict: (actual * 100).rounded() <= (view * 100).rounded() ? "under" : "over", top: top,   // in cents (X9)
                           closedAt: ISO8601DateFormatter().string(from: now),
                           moneyIn: (view * 100).rounded() / 100, bills: (bills * 100).rounded() / 100,
                           everyday: ((actual - bills) * 100).rounded() / 100,
                           movedToSavings: (max(0, movedOut - movedBack) * 100).rounded() / 100)
    }

    /// `streak`: the run in progress and the best ever — the best survives a reset.
    public static func streak(_ history: [CycleRecord]) -> Streak {
        var cur = 0, best = 0
        for r in history.sorted(by: { $0.start < $1.start }) {
            if r.isUnder { cur += 1; best = max(best, cur) } else { cur = 0 }
        }
        return Streak(current: cur, best: best, total: history.count)
    }

    /// `pendingRecap`: the most recent closed cycle not yet shown. Three cycles late is ONE recap.
    public static func pending(_ history: [CycleRecord], seen: String?) -> CycleRecord? {
        guard let last = history.max(by: { $0.start < $1.start }), last.start != seen else { return nil }
        return last
    }

    /// `recapCards`: verdict, shape, surprise (only when there is one), streak, mood.
    public static func cards(for row: CycleRecord, history: [CycleRecord], transactions: [Transaction],
                             currency: String, label: (String) -> String = Categories.label) -> [RecapCard] {
        var cards: [RecapCard] = []
        let amt = currency + Money.num(abs(row.actual - row.budget), 0)
        if let inn = row.moneyIn, let b = row.bills, let e = row.everyday {
            // D-founder-28: the month statement, no under/over
            let m = { (v: Double) in currency + Money.num(v, 0) }
            cards.append(RecapCard(kind: .verdict, label: String(localized: "Your month"), big: amt, tone: row.isUnder ? .pop : .bad,
                                   line: row.isUnder ? String(localized: "\(amt) left over.") : String(localized: "\(amt) more went out than came in."),
                                   sub: String(localized: "In \(m(inn)), bills \(m(b)), everyday \(m(e)).")))
        } else {
            cards.append(RecapCard(kind: .verdict, label: String(localized: "The verdict"), big: amt, tone: row.isUnder ? .pop : .bad,
                                   line: row.isUnder ? String(localized: "You closed \(amt) under.") : String(localized: "You closed \(amt) over."), sub: ""))
        }

        if let first = row.top.first {
            let names = row.top.map { label($0.category) }
            let line: String
            switch names.count {
            case 1: line = String(localized: "Your biggest was \(names[0]).")
            case 2: line = String(localized: "Your two biggest were \(names[0]) and \(names[1]).")
            default: line = String(localized: "Your three biggest were \(names[0]), \(names[1]) and \(names[2]).")
            }
            var moved = ""
            let sorted = history.sorted { $0.start < $1.start }
            if let i = sorted.firstIndex(where: { $0.start == row.start }), i > 0 {
                let before = sorted[i - 1]
                var bestK: String?, bestD = 0.0
                for e in row.top {
                    let d = e.amount - (before.top.first { $0.category == e.category }?.amount ?? 0)
                    if abs(d) > abs(bestD) { bestD = d; bestK = e.category }
                }
                if let k = bestK {
                    moved = bestD > 0 ? String(localized: "\(label(k)) moved most — \(currency)\(Money.num(abs(bestD), 0)) up on last cycle.") : String(localized: "\(label(k)) moved most — \(currency)\(Money.num(abs(bestD), 0)) down on last cycle.")
                }
            }
            cards.append(RecapCard(kind: .shape, label: String(localized: "Where it went"), big: label(first.category), tone: .neutral, line: line, sub: moved))
        }

        // three honest cards beat four padded ones: no repeat merchant, no card
        var order: [String] = [], groups: [String: (label: String, n: Int, total: Double)] = [:], visited = Set<String>()
        for t in transactions where t.excluded != true && t.amount > 0 && t.date >= row.start && t.date <= row.end {
            let clean = Classifier.cleanMerchant(t.merchant)
            let k = clean.isEmpty ? t.merchant.trimmingCharacters(in: .whitespaces) : clean
            if k.isEmpty { continue }
            if groups[k] == nil { order.append(k); groups[k] = (t.merchant, 0, 0) }
            if visited.insert(k + "|" + Purchases.visitKey(t)).inserted { groups[k]!.n += 1 }   // Flow 12: a split receipt is one visit
            groups[k]!.total += abs(t.amount)
        }
        if let k = order.filter({ groups[$0]!.n >= 6 }).enumerated()
            .sorted(by: { groups[$0.1]!.total != groups[$1.1]!.total ? groups[$0.1]!.total > groups[$1.1]!.total : $0.0 < $1.0 }).first?.1,
           let g = groups[k] {
            cards.append(RecapCard(kind: .surprise, label: String(localized: "Worth a look"), big: "\(g.n)×", tone: .info,
                                   line: String(localized: "\(g.label) charged you \(g.n) times — \(currency)\(Money.num(g.total, 0)) in total."), sub: ""))
        }

        let st = streak(history)
        let line = st.total <= 1 ? String(localized: "Cycle one. \(Brand.name) will keep count from here.")
            : !row.isUnder ? (st.best == 1 ? String(localized: "New start. Your best is one cycle.") : String(localized: "New start. Your best is \(st.best) cycles."))
            : st.current == 1 ? String(localized: "One cycle with money left over.") : String(localized: "\(st.current) cycles in a row with money left over.")
        // Research §4 (2026-11-25): one word, "streak"; a reset already names the best, so no second line
        cards.append(RecapCard(kind: .streak, label: String(localized: "Your streak"), big: String(st.current),
                               tone: row.isUnder && st.current > 1 ? .pop : .neutral,
                               line: line, sub: row.isUnder && st.best > 1 ? String(localized: "Best run: \(st.best).") : ""))
        cards.append(RecapCard(kind: .mood, label: String(localized: "And you?"), big: "", tone: .info,
                               line: String(localized: "How do you feel about how this cycle went?"), sub: ""))
        return cards
    }

    /// D8 — the web's monthly check-in harvest (`harvestHtml` + its line), attached to the
    /// streak card. Visual only, as on the web: NO money moves and the tree does not change, so the
    /// line says only the amount (Founder, 2026-11-22: no "banked", no "coin").
    /// Coins as the web: one per €50 under, at least 1, at most 5. Native fix: the web shows a
    /// harvest for a cycle closed exactly on budget ("€0 under"); Flow 06 says nothing to
    /// harvest drops the offer, so under a whole unit of currency there is none.
    public struct Harvest: Equatable, Sendable { public let coins: Int; public let line: String }

    public static func harvest(for row: CycleRecord, currency: String, code: String? = nil) -> Harvest? {
        // Karan, 2026-12-14: on statement records the coins are money moved to your own accounts, not left over
        if row.isStatement {
            guard let m = row.movedToSavings, m >= 1 else { return nil }
            return Harvest(coins: min(5, max(1, Int((m / FX.threshold(50, currency: code)).rounded(.up)))),
                           line: String(localized: "\(currency)\(Money.num(m, 0)) moved to your own accounts."))
        }
        let diff = row.budget - row.actual
        guard row.isUnder, diff >= 1 else { return nil }
        return Harvest(coins: min(5, max(1, Int((diff / FX.threshold(50, currency: code)).rounded(.up)))),
                       line: row.isStatement ? String(localized: "\(currency)\(Money.num(diff, 0)) left over.") : String(localized: "\(currency)\(Money.num(diff, 0)) under budget."))
    }

    /// D8 — `monthlyReviewWithAI`'s question, now card 1's optional prose for the cycle that
    /// closed. Same `ask-finly` call and gate as D7 (`kind: "cycle_check"`); the recap never
    /// waits for it and shows nothing when it is gated, offline or signed out.
    public static func checkinQuestion(for row: CycleRecord) -> String {
        String(localized: "My cycle from \(row.start) to \(row.end) just closed. Give me a short, encouraging check-in on it in at most 70 words: how much was left over (money in minus bills and everyday), my biggest movable cost, how I am doing on debt if I have any, and one concrete thing to try this cycle. Plain text only.")
    }

    /// The five faces of the reflection, with their spoken names.
    public static let moods: [(value: Int, face: String, name: String)] =
        [(1, "😖", String(localized: "Rough")), (2, "😕", String(localized: "Not great")), (3, "😐", String(localized: "Okay")), (4, "🙂", String(localized: "Good")), (5, "😄", String(localized: "Really good"))]
}

public struct MoodEntry: Codable, Equatable, Sendable { public let cycle: String; public let mood: Int; public let at: String }

extension JadeDB {
    public var cycleHistory: [CycleRecord] {
        struct Raw: Decodable { let cycle_history: [Failable<CycleRecord>]? }
        return ((try? JSONDecoder().decode(Raw.self, from: plaintext))?.cycle_history?.compactMap(\.value) ?? [])
            .sorted { $0.start < $1.start }
    }

    /// Boot's close: the past three cycles, oldest first, each written once (keyed on
    /// start) and never recomputed. Returns self untouched when nothing new closed.
    public func closingPastCycles(today: CalendarDay = .today(), now: Date = Date()) throws -> JadeDB {
        guard let profile else { return self }
        let budget = Budget(profile: profile)
        // Recorded already = a record starting within 6 days of the candidate: learning the
        // salary day (or switching it on) moves a start by at most 5, and must never write a
        // second, overlapping record for the same cycle.
        let have = cycleHistory.compactMap { CalendarDay(iso: $0.start)?.serial }
        let rule = cycleRule
        let rows = [3, 2, 1].map { CycleBounds.offset($0, rule: rule, today: today) }
            .filter { c in !have.contains { abs($0 - c.start.serial) <= 6 } }
            .compactMap { Recap.close($0, transactions: transactions, income: incomes, budget: budget.with(extra: extraBudget(for: $0)).sharing($0), categoryKeys: categoryKeys, now: now, groups: profile.categoryGroups) }
        guard !rows.isEmpty else { return self }
        let dicts = try rows.map { try Self.asDict($0) }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["cycle_history"] = Self.table(o, "cycle_history") + dicts
        })
    }

    /// D8: the check-in prose per closed cycle, in the ENCRYPTED store (`recap_checkin`) — a
    /// paragraph about someone's money, and a rationed check is not spent twice on one cycle.
    public func recapCheckin(cycle: String) -> String? {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any],
              let rows = o["recap_checkin"] as? [[String: Any]] else { return nil }
        return rows.first { $0["cycle"] as? String == cycle }?["text"] as? String
    }

    /// One per cycle, the last 6 kept.
    public func settingRecapCheckin(_ text: String, cycle: String) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            let rows = Self.table(o, "recap_checkin").filter { $0["cycle"] as? String != cycle } + [["cycle": cycle, "text": text]]
            o["recap_checkin"] = Array(rows.suffix(6))
        })
    }

    public var moodLog: [MoodEntry] {
        struct Raw: Decodable { let mood_log: [Failable<MoodEntry>]? }
        return (try? JSONDecoder().decode(Raw.self, from: plaintext))?.mood_log?.compactMap(\.value) ?? []
    }

    /// `saveMood`: one answer per cycle (a second tap corrects it), the last 24 kept.
    public func savingMood(_ mood: Int, cycle: String, today: CalendarDay = .today()) throws -> JadeDB {
        let log = moodLog.filter { $0.cycle != cycle } + [MoodEntry(cycle: cycle, mood: mood, at: today.iso)]
        let rows = try log.suffix(24).map { try Self.asDict($0) }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["mood_log"] = rows })
    }
}
