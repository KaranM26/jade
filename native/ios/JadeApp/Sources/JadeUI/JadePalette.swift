import SwiftUI

/// The palette, taken from the `:root` and `[data-theme="dark"]` token blocks in
/// `web/app.html`. Values are copied rather than approximated: the two builds are
/// the same product, and a hero number that is a slightly different green in the
/// native app is the kind of drift nobody files but everybody sees.
///
/// Kept as a small explicit set instead of an asset catalogue so it can live in a
/// package with no Xcode project — the same reason JadeCore is standalone.
public enum Jade {
    public static let bg        = dyn(light: 0xF4F2ED, dark: 0x0F0F18)
    public static let surface   = dyn(light: 0xFFFFFF, dark: 0x1A1A29)
    public static let ink       = dyn(light: 0x20222B, dark: 0xE8E8F2)
    public static let ink2      = dyn(light: 0x565B67, dark: 0xA4A4B8)
    public static let ink3      = dyn(light: 0x8B8F9C, dark: 0x6E6E82)
    public static let forest    = dyn(light: 0x5A7264, dark: 0x8CAE9B)
    public static let positive  = dyn(light: 0x3F7047, dark: 0x73B87D)
    public static let negative  = dyn(light: 0xBF412B, dark: 0xEB8375)
    public static let warn      = dyn(light: 0x8D6623, dark: 0xE2B65A)
    public static let gold      = dyn(light: 0xB6892F, dark: 0xD4A94E)
    public static let hairline  = dyn(light: 0xE6E7EC, dark: 0x2A2A3C)

    static func dyn(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
        #else
        Color(rgb: light)
        #endif
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

#if canImport(UIKit)
extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
#endif
