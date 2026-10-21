import SwiftUI
import CoreText

/// One theme, decided 2026-10-21: light is Zest, dark is Garden Party, the type is
/// Hanken Grotesk. No palette picker. Values and their contrast checks live in
/// `scratchpad/w0_palettes/`; `scratchpad/verify_native_palette.mjs` reads THIS file
/// and fails on any text pair under 4.5:1, so edit a hex here and re-run it.
///
/// Kept as a small explicit set instead of an asset catalogue so it can live in a
/// package with no Xcode project — the same reason JadeCore is standalone.
public enum Jade {
    public static let bg        = dyn(light: 0xF3EFE2, dark: 0x13110C)
    public static let surface   = dyn(light: 0xFFFDF7, dark: 0x232018)
    public static let ink       = dyn(light: 0x1F241E, dark: 0xF1ECE4)
    public static let ink2      = dyn(light: 0x525A50, dark: 0xB5AC9C)
    public static let ink3      = dyn(light: 0x676E64, dark: 0x968E80)
    public static let accent    = dyn(light: 0x424D40, dark: 0xCDBBE0)
    /// Text and icons ON an accent fill. White on lavender is unreadable, so dark flips it.
    public static let onAccent  = dyn(light: 0xFFFFFF, dark: 0x13110C)
    public static let positive  = dyn(light: 0x3F6B3A, dark: 0x9DC27A)
    public static let negative  = dyn(light: 0xB0402A, dark: 0xF2846B)
    public static let warn      = dyn(light: 0x86611F, dark: 0xE2B65A)
    public static let hairline  = dyn(light: 0xE7E1CF, dark: 0x363126)

    static func dyn(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
        #else
        Color(rgb: light)
        #endif
    }

    /// Registers the bundled font once, on first use. A package has no Info.plist to
    /// list it in, so this is the package's equivalent of `UIAppFonts`.
    static let fontRegistered: Void = {
        if let url = Bundle.module.url(forResource: "HankenGrotesk", withExtension: "ttf", subdirectory: "Fonts") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()
}

extension Font {
    /// Hanken Grotesk. Unlike `.system(size:)`, a custom font scales with Dynamic Type.
    static func jade(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        _ = Jade.fontRegistered
        return .custom("Hanken Grotesk", size: size).weight(weight)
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
