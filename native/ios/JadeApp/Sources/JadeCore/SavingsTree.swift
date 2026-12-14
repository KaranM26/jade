import Foundation

/// The Savings tree (journey `watch-my-safety-net-grow`, 2026-11-07): the login tree, grown as
/// far as the safety net is full. Health sets how much tree there is; the season only dresses it.
/// Android's `jade.core.SavingsTree` carries the same numbers — change both together.
public enum SavingsTree {
    /// The login growth clock (seconds before `LoginTree.pace`) at which a sapling stands: the
    /// trunk and four main limbs mostly grown, the first few leaves open. Never bare at `h = 0`.
    public static let clockFloor = 1.2
    /// Every limb grown and every leaf fully open (the last leaf opens at 1.94 + 0.28).
    public static let clockFull = 2.25
    /// The whole tree is drawn this much smaller at `h = 0`, about its foot.
    public static let scaleFloor = 0.62

    public struct Growth: Equatable, Sendable {
        /// Login growth clock, before `LoginTree.pace`.
        public let clock: Double
        /// Size about the foot, 0.62…1.
        public let scale: Double
    }

    public static func growth(_ h: Double) -> Growth {
        let x = h.isFinite ? max(0, min(1, h)) : 0
        return Growth(clock: clockFloor + x * (clockFull - clockFloor), scale: scaleFloor + x * (1 - scaleFloor))
    }

    public enum Change: String, Equatable, Sendable { case first, same, grew, shrank }

    /// Cash moves under €10 (currency-scaled) are noise, not growth.
    public static let threshold = 10.0

    /// Since the last visit, in cash (bank + other savings), never health or the total: a raise
    /// that lifts the goal is not shrinking, and a stock rally alone is not growth (X17).
    public static func change(lastCash: Double?, nowCash: Double, currency: String?) -> Change {
        guard let last = lastCash, last.isFinite, nowCash.isFinite else { return .first }
        let t = FX.threshold(threshold, currency: currency)
        if nowCash > last + t { return .grew }
        if nowCash < last - t { return .shrank }
        return .same
    }
}
