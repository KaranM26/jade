import SwiftUI
import JadeCore
import CoreText

/// One theme, decided 2026-10-28 (Karan): the MOSS family, from the plaster palette (Tuesday Ochre,
/// Shopfront Red, Station Blue, Leaf in Shade, Warm Plaster, Afternoon Shadow). Light: a warm-plaster
/// page, a deep-moss hero card and deep-moss buttons. Dark: an afternoon-shadow page, plaster text, the
/// same deep-moss hero, and a pale moss for buttons and links (deep moss is unreadable as text on dark).
/// Replaced Zest / Garden Party. Type is Hanken Grotesk. No palette picker. Every text pair was checked
/// ≥ 4.5:1; `scratchpad/verify_native_palette.mjs` reads THIS file — re-run it after editing a hex.
/// The trials that led here: design/dark-trial-, plaster-trial-, plaster-hero-trial-, moss-plaster-trial-2026-10-28.png.
///
/// Kept as a small explicit set instead of an asset catalogue so it can live in a
/// package with no Xcode project — the same reason JadeCore is standalone.
public enum Jade {
    public static let bg        = dyn(light: 0xEFE7D7, dark: 0x242321)
    public static let surface   = dyn(light: 0xFBF7EF, dark: 0x353432)
    public static let ink       = dyn(light: 0x2B2A28, dark: 0xEDE4D2)
    public static let ink2      = dyn(light: 0x55534E, dark: 0xC4BAA8)
    public static let ink3      = dyn(light: 0x6A675F, dark: 0xA59D8E)
    public static let accent    = dyn(light: 0x45522F, dark: 0xB7C792)
    /// Text and icons ON an accent fill: cream on deep moss, shadow on pale moss.
    public static let onAccent  = dyn(light: 0xF2ECDD, dark: 0x242321)
    public static let positive  = dyn(light: 0x4E6233, dark: 0xAFC283)
    public static let negative  = dyn(light: 0xA8321F, dark: 0xF07F6E)
    public static let warn      = dyn(light: 0x8A5A10, dark: 0xD9B98C)
    public static let hairline  = dyn(light: 0xE0D5C0, dark: 0x4C4A47)

    // MARK: Hero card — the deep-moss fill in both modes, so its text is light in both.
    // `darkHero = false` puts the plain card back (the branches in VerdictHero and StatStrip).
    public static let darkHero = true
    public static let hero      = dyn(light: 0x45522F, dark: 0x45522F)
    public static let heroInk   = dyn(light: 0xF2ECDD, dark: 0xF2ECDD)
    public static let heroInk2  = dyn(light: 0xD5D8C2, dark: 0xD5D8C2)
    public static let heroChip  = dyn(light: 0x56653D, dark: 0x56653D)
    /// The number's status colours, lifted so they read on the moss fill.
    public static let heroPos   = dyn(light: 0xD8EAB0, dark: 0xD8EAB0)
    public static let heroWarn  = dyn(light: 0xFFDFA0, dark: 0xFFDFA0)
    public static let heroNeg   = dyn(light: 0xFFC7BC, dark: 0xFFC7BC)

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
