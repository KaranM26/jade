import Foundation

/// A 13th/14th salary or other large extra income: Jade says so and offers to count a share of it in
/// this cycle. The default stays conservative: the verdict ignores extra income unless the user adds some.
/// Native-owned (2026-10-27); the web has nothing like it, so the web vectors never see a row.
public struct CycleExtra: Sendable, Equatable {
    public let id: String
    /// ISO start of the cycle it was decided for. The start can move by a few days once the salary lands.
    public let start: String
    public let amount: Double
    /// "added" or "kept".
    public let status: String
    public var isAdded: Bool { status == "added" }
}

public enum ExtraPay {
    /// A row belongs to a cycle when its start is within this many days of the cycle's start.
    public static let matchDays = 6

    /// Income counted in the cycle: not excluded, kind "income" or not yet decided.
    public static func received(_ income: [IncomeEntry], bounds: CycleBounds) -> Double {
        income.filter { $0.excluded != true && ($0.kind == nil || $0.kind == "income") && bounds.contains(iso: $0.date) }
            .reduce(0) { $0 + $1.amount }
    }

    /// What came in beyond the usual income; never negative.
    public static func extra(income: [IncomeEntry], bounds: CycleBounds, profile: Profile) -> Double {
        max(0, received(income, bounds: bounds) - profile.income)
    }

    /// The offer floor: a quarter of the usual income, never under €100 (scaled to the currency).
    public static func offered(extra: Double, profile: Profile) -> Bool {
        profile.income > 0 && extra >= max(0.25 * profile.income, FX.threshold(100, currency: profile.currency))
    }

    public static func match(_ rows: [CycleExtra], bounds: CycleBounds) -> CycleExtra? {
        rows.filter { r in CalendarDay(iso: r.start).map { abs($0.serial - bounds.start.serial) <= matchDays } ?? false }
            .min { abs(CalendarDay(iso: $0.start)!.serial - bounds.start.serial) < abs(CalendarDay(iso: $1.start)!.serial - bounds.start.serial) }
    }

    /// What this cycle's discretionary budget gains: the matched row's amount when "added", clamped to the extra there is now.
    public static func budget(rows: [CycleExtra], income: [IncomeEntry], bounds: CycleBounds, profile: Profile) -> Double {
        guard let r = match(rows, bounds: bounds), r.isAdded else { return 0 }
        return max(0, min(r.amount, extra(income: income, bounds: bounds, profile: profile)))
    }

    public enum Card: Sendable, Equatable {
        /// `extra` is the shown figure: whole units, floored.
        case offer(extra: Int)
        case added(amount: Double, extra: Int)
    }

    public static func card(rows: [CycleExtra], income: [IncomeEntry], bounds: CycleBounds, profile: Profile) -> Card? {
        let x = extra(income: income, bounds: bounds, profile: profile)
        let r = match(rows, bounds: bounds)
        if let r, r.isAdded {
            let amt = budget(rows: rows, income: income, bounds: bounds, profile: profile)
            return amt > 0 ? .added(amount: amt, extra: Int(x.rounded(.down))) : nil
        }
        guard r == nil, offered(extra: x, profile: profile) else { return nil }
        return .offer(extra: Int(x.rounded(.down)))
    }
}

extension JadeDB {
    public var cycleExtras: [CycleExtra] {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [] }
        return Self.table(o, "cycle_extras").compactMap { r in
            guard let id = r["id"] as? String, let start = r["start"] as? String,
                  let s = r["status"] as? String, s == "added" || s == "kept" else { return nil }
            return CycleExtra(id: id, start: start, amount: max(0, JSONValue(any: r["amount"]).jsNumber ?? 0), status: s)
        }
    }

    /// What the cycle's budget gains from extra income the user counted; 0 for any cycle with no "added" row.
    public func extraBudget(for bounds: CycleBounds) -> Double {
        guard let p = profile else { return 0 }
        return ExtraPay.budget(rows: cycleExtras, income: incomes, bounds: bounds, profile: p)
    }

    /// The profile's budget for one cycle: `Budget(profile:)` plus that cycle's counted extra.
    public func budget(for bounds: CycleBounds) -> Budget? {
        profile.map { Budget(profile: $0).with(extra: extraBudget(for: bounds)).sharing(bounds) }
    }

    /// Writes the one row for the cycle (replacing any matched row); amount is clamped to ≥ 0, "kept" is always 0.
    public func settingCycleExtra(bounds: CycleBounds, amount: Double, status: String) throws -> JadeDB {
        let st = status == "added" ? "added" : "kept"
        let gone = Set(ExtraPay.match(cycleExtras, bounds: bounds).map { [$0.id] } ?? [])
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var rows = Self.table(o, "cycle_extras").filter { !gone.contains($0["id"] as? String ?? "") }
            rows.append(["id": UUID().uuidString.lowercased(), "start": bounds.start.iso, "amount": st == "added" ? max(0, amount) : 0, "status": st])
            o["cycle_extras"] = rows
        })
    }

    /// Undo: back to the offer.
    public func removingCycleExtra(bounds: CycleBounds) throws -> JadeDB {
        let gone = Set(ExtraPay.match(cycleExtras, bounds: bounds).map { [$0.id] } ?? [])
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["cycle_extras"] = Self.table(o, "cycle_extras").filter { !gone.contains($0["id"] as? String ?? "") }
        })
    }
}
