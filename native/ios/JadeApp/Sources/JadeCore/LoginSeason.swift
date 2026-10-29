import Foundation

/// What surrounds the login tree: the time of year where the phone is (Karan, 2026-10-29).
/// Fallen leaves in autumn, snow and lights over Christmas, flowers in spring, sun in summer,
/// wind and rain in the monsoon. The region is the phone's locale: a signed-out phone has no
/// profile to ask, and nothing here leaves the device.
public enum LoginSeason: String, CaseIterable, Sendable {
    case spring, summer, monsoon, autumn, winter, festive

    /// The South Asian monsoon, June to September. Their December to February is the flower
    /// season, not snow, so it gets spring.
    static let monsoonRegions: Set<String> = ["IN", "BD", "NP", "PK", "LK", "BT", "MM"]
    /// Seasons six months out; Christmas there is lights without snow.
    static let southernRegions: Set<String> = ["AU", "NZ", "ZA", "AR", "CL", "UY", "PY", "BR", "BO", "PE",
                                               "NA", "BW", "LS", "SZ", "MZ", "ZW", "MG", "MU", "FJ"]

    /// 1 December – 6 January is festive everywhere; otherwise meteorological seasons.
    public static func on(month m: Int, day d: Int, region: String?) -> LoginSeason {
        if m == 12 || (m == 1 && d <= 6) { return .festive }
        let r = region?.uppercased() ?? ""
        if monsoonRegions.contains(r) {
            switch m { case 3...5: return .summer; case 6...9: return .monsoon; case 10, 11: return .autumn; default: return .spring }
        }
        let n = southernRegions.contains(r) ? (m + 5) % 12 + 1 : m
        switch n { case 3...5: return .spring; case 6...8: return .summer; case 9...11: return .autumn; default: return .winter }
    }

    public static func on(_ date: Date, region: String?, calendar: Calendar = .current) -> LoginSeason {
        let c = calendar.dateComponents([.month, .day], from: date)
        return on(month: c.month ?? 1, day: c.day ?? 1, region: region)
    }

    /// Whether snow falls: winter, and Christmas where Christmas is cold.
    public static func snows(_ s: LoginSeason, region: String?) -> Bool {
        let r = region?.uppercased() ?? ""
        return s == .winter || (s == .festive && !monsoonRegions.contains(r) && !southernRegions.contains(r))
    }
}
