import SwiftUI
import JadeCore
import CoreText

/// One theme, decided 2026-10-21: light is Zest, dark is Garden Party, the type is
/// Hanken Grotesk. No palette picker. Values and their contrast checks live in
/// `scratchpad/w0_palettes/`; `scratchpad/verify_native_palette.mjs` reads THIS file
/// and fails on any text pair under 4.5:1, so edit a hex here and re-run it.
///
/// Kept as a small explicit set instead of an asset catalogue so it can live in a
/// package with no Xcode project — the same reason JadeCore is standalone.
public enum Jade {
    public static let bg        = dyn(light: lightTrial(0xF3EFE2, plaster: 0xEFE7D7, moss: 0xEFE7D7), dark: trial(0x13110C, teal: 0x0A2328, navy: 0x0C0E29, plaster: 0x242321))
    public static let surface   = dyn(light: lightTrial(0xFFFDF7, plaster: 0xFBF7EF, moss: 0xFBF7EF), dark: trial(0x232018, teal: 0x113238, navy: 0x161A3E, plaster: 0x353432))
    public static let ink       = dyn(light: lightTrial(0x1F241E, plaster: 0x2B2A28, moss: 0x2B2A28), dark: trial(0xF1ECE4, teal: 0xE9E6DE, navy: 0xE6EEF2, plaster: 0xEDE4D2))
    public static let ink2      = dyn(light: lightTrial(0x525A50, plaster: 0x55534E, moss: 0x55534E), dark: trial(0xB5AC9C, teal: 0xB3BEBF, navy: 0xAEB8CF, plaster: 0xC4BAA8))
    public static let ink3      = dyn(light: lightTrial(0x676E64, plaster: 0x6A675F, moss: 0x6A675F), dark: trial(0x968E80, teal: 0x8FA0A2, navy: 0x8C95B4, plaster: 0xA59D8E))
    public static let accent    = dyn(light: lightTrial(0x424D40, plaster: 0x2E6E8E, moss: 0x45522F), dark: heroTrial(trial(0xCDBBE0, teal: 0xE08A52, navy: 0xDCE23A, plaster: 0xE8A33D), leaf: 0xE8A33D, moss: 0xB7C792, cream: 0xE7DCC8))
    /// Text and icons ON an accent fill. White on lavender is unreadable, so dark flips it.
    public static let onAccent  = dyn(light: lightTrial(0xFFFFFF, plaster: 0xFFFFFF, moss: 0xF2ECDD), dark: heroTrial(trial(0x13110C, teal: 0x0A2328, navy: 0x0C0E29, plaster: 0x242321), leaf: 0x242321, moss: 0x242321, cream: 0x242321))
    public static let positive  = dyn(light: lightTrial(0x3F6B3A, plaster: 0x4E6233, moss: 0x4E6233), dark: trial(0x9DC27A, teal: 0x9CCB8E, navy: 0x9FD68C, plaster: 0xAFC283))
    public static let negative  = dyn(light: lightTrial(0xB0402A, plaster: 0xA8321F, moss: 0xA8321F), dark: trial(0xF2846B, teal: 0xF2938A, navy: 0xFF8E7E, plaster: 0xF07F6E))
    public static let warn      = dyn(light: lightTrial(0x86611F, plaster: 0x8A5A10, moss: 0x8A5A10), dark: trial(0xE2B65A, teal: 0xE8BE6A, navy: 0xF1C45E, plaster: 0xD9B98C))
    public static let hairline  = dyn(light: lightTrial(0xE7E1CF, plaster: 0xE0D5C0, moss: 0xE0D5C0), dark: trial(0x363126, teal: 0x1D434A, navy: 0x262B57, plaster: 0x4C4A47))

    // MARK: Dark hero card — TRIAL (Karan, 2026-10-23). The mock-ups' filled hero: Zest moss in
    // light; in dark, Garden Party apricot (Karan, 2026-10-24 — was olive), so its text is dark. `darkHero = false` puts the plain card back; to drop it
    // for good, delete this block and the `Jade.darkHero` branches in VerdictHero and StatStrip.
    // Contrast: `node scratchpad/hero_contrast.mjs` (every text colour ≥ 4.5:1 on the fill).
    public static let darkHero = true
    public static let hero      = dyn(light: lightTrial(0x424D40, plaster: 0x3B3A38, moss: 0x45522F), dark: heroTrial(trial(0xE9A5A1, teal: 0x8EA4C2, navy: 0x2C5BCF, plaster: 0x29627F), leaf: 0x7A8B57, moss: 0x45522F, cream: 0xE7DCC8))
    public static let heroInk   = dyn(light: lightTrial(0xF3EFE2, plaster: 0xF2EBDD, moss: 0xF2ECDD), dark: heroTrial(trial(0x13110C, teal: 0x0A2328, navy: 0xF4F7FB, plaster: 0xF6F0E4), leaf: 0x0E110A, moss: 0xF2ECDD, cream: 0x242321))
    public static let heroInk2  = dyn(light: lightTrial(0xD3D8CC, plaster: 0xD6CDBC, moss: 0xD5D8C2), dark: heroTrial(trial(0x4A3430, teal: 0x1A303A, navy: 0xE3EAF9, plaster: 0xDCE6EC), leaf: 0x161C0F, moss: 0xD5D8C2, cream: 0x4E4B45))
    public static let heroChip  = dyn(light: lightTrial(0x56614F, plaster: 0x4E4C49, moss: 0x56653D), dark: heroTrial(trial(0xD88F8A, teal: 0x7D93B2, navy: 0x4A74DA, plaster: 0x387392), leaf: 0x6C7C4B, moss: 0x56653D, cream: 0xD8CCB5))
    /// The number's status colours, lifted so they read on the dark fill (the usual green is 1.4:1 there).
    public static let heroPos   = dyn(light: lightTrial(0xBFE0A0, plaster: 0xC9DA9E, moss: 0xD8EAB0), dark: heroTrial(trial(0x1F4A1C, teal: 0x123F22, navy: 0xE3E85C, plaster: 0xDDEBB8), leaf: 0x0E110A, moss: 0xD8EAB0, cream: 0x3E5226))
    public static let heroWarn  = dyn(light: lightTrial(0xFADD43, plaster: 0xE8A33D, moss: 0xFFDFA0), dark: heroTrial(trial(0x5A3D06, teal: 0x45290A, navy: 0xFFE9B8, plaster: 0xFFE0A8), leaf: 0x2A1A02, moss: 0xFFDFA0, cream: 0x7A4E0C))
    public static let heroNeg   = dyn(light: lightTrial(0xFFB4A2, plaster: 0xF4A193, moss: 0xFFC7BC), dark: heroTrial(trial(0x6E1508, teal: 0x6E1508, navy: 0xFFDCD3, plaster: 0xFFD6CF), leaf: 0x380903, moss: 0xFFC7BC, cream: 0x9E2F1E))

    // MARK: Dark-palette TRIAL (Karan, 2026-10-28) — DEBUG only: launch with `-jadeDark teal` (deep teal,
    // slate-blue hero, burnt-orange accent, stone text) or `-jadeDark navy` (midnight navy, electric-blue hero,
    // chartreuse accent, ice-blue text). Release always gets Garden Party. Every text pair checked ≥ 4.5:1.
    static let darkTrial: String? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "jadeDark")
        #else
        return nil
        #endif
    }()
    static func trial(_ garden: UInt32, teal: UInt32, navy: UInt32, plaster: UInt32) -> UInt32 {
        darkTrial == "teal" ? teal : darkTrial == "navy" ? navy : darkTrial?.hasPrefix("plaster") == true ? plaster : garden
    }
    /// Plaster's hero card alternatives (2026-10-28): `-jadeDark plaster-leaf | plaster-moss | plaster-cream`.
    static func heroTrial(_ base: UInt32, leaf: UInt32, moss: UInt32, cream: UInt32) -> UInt32 {
        switch darkTrial { case "plaster-leaf": leaf; case "plaster-moss": moss; case "plaster-cream": cream; default: base }
    }
    // `-jadeDark plaster` / `-jadeLight plaster` (2026-10-28): ochre, shopfront red, station blue, leaf in
    // shade, warm plaster, afternoon shadow. Dark: shadow page, plaster text, station-blue hero, ochre accent.
    // Light: plaster page, shadow hero card, station-blue accent.
    static let lightTrialName: String? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "jadeLight")
        #else
        return nil
        #endif
    }()
    /// `-jadeLight moss` (2026-10-28): the plaster page with the deep-moss hero and buttons.
    static func lightTrial(_ zest: UInt32, plaster: UInt32, moss: UInt32) -> UInt32 {
        lightTrialName == "moss" ? moss : lightTrialName == "plaster" ? plaster : zest
    }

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

extension Jade {
    /// The bars UIKit draws (navigation titles, tab labels) ignore SwiftUI's `.font`,
    /// so they get Hanken through appearance. Called once, before the first bar exists.
    static func styleSystemBars() {
        #if canImport(UIKit)
        _ = fontRegistered
        // iOS only exposes a variable font's default instance by name, so the weight is
        // set on the `wght` axis directly rather than asking for "HankenGrotesk-Bold".
        func hanken(_ weight: Int, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
            let axis = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
            let d = UIFontDescriptor(name: "HankenGrotesk-Regular", size: size)
                .addingAttributes([axis: [0x77676874: weight]])   // 'wght'
            return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: d, size: size))
        }
        let nav = UINavigationBar.appearance()
        nav.largeTitleTextAttributes = [.font: hanken(700, 34, .largeTitle)]
        nav.titleTextAttributes = [.font: hanken(600, 17, .headline)]
        UITabBarItem.appearance().setTitleTextAttributes([.font: hanken(500, 11, .caption2)], for: .normal)
        #endif
    }
}

extension View {
    /// A system List or Form on the theme: the page colour behind it, card-coloured rows.
    /// Without this a List draws iOS's own grey and ignores `Jade.bg`.
    func jadeList() -> some View {
        scrollContentBackground(.hidden).background(Jade.bg)
    }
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

extension Jade {
    /// Category colours for charts: the web's CATS slots (`--sec-*`), light and dark.
    /// Ported as they are; the W0 palette review has not been over these yet.
    static let categoryColors: [String: Color] = [
        "eating_out": dyn(light: 0xBB6546, dark: 0xBE5833), "groceries": dyn(light: 0x749742, dark: 0x698E2E),
        "subscriptions": dyn(light: 0x9862A4, dark: 0xB273C0), "shopping": dyn(light: 0xC66B89, dark: 0xB25474),
        "travel": dyn(light: 0x01785B, dark: 0x19AB83), "fitness": dyn(light: 0x3275B4, dark: 0x4F8DCC),
        "gambling": dyn(light: 0xC5953B, dark: 0x9B6E08), "gaming": dyn(light: 0x35AFC9, dark: 0x00A4BF),
        "gifting": dyn(light: 0x8F5F7E, dark: 0x8F5F7E), "other": dyn(light: 0x8494A8, dark: 0x848B93),
        "fixed_costs": dyn(light: 0x536B89, dark: 0x536B89),
    ]
    /// A custom category, or the merged "Smaller categories" slice (nil).
    static let otherCategory = dyn(light: 0x8A917D, dark: 0x8A917D)
    static let smallerCategories = dyn(light: 0xB7BCC4, dark: 0x6E7480)
    static func category(_ key: String?) -> Color {
        guard let key else { return smallerCategories }
        if let c = categoryColors[key] { return c }
        guard let hex = CategoryRegistry.custom(key)?.color?.uppercased(), let v = UInt32(hex.dropFirst(), radix: 16) else { return otherCategory }
        // a palette slot is a built-in's light hue: borrow that built-in's dark step too
        if let twin = CustomCategories.palette.firstIndex(of: hex).flatMap({ i in Self.slotTwin[CustomCategories.palette[i]] }) { return twin }
        return dyn(light: v, dark: v)
    }
    /// Each palette slot → the built-in that owns its light hue (and so its dark one).
    static let slotTwin: [String: Color] = [
        "#01785B": categoryColors["travel"]!, "#C5953B": categoryColors["gambling"]!, "#9862A4": categoryColors["subscriptions"]!,
        "#749742": categoryColors["groceries"]!, "#3275B4": categoryColors["fitness"]!, "#BB6546": categoryColors["eating_out"]!,
        "#35AFC9": categoryColors["gaming"]!, "#C66B89": categoryColors["shopping"]!,
    ]
}
