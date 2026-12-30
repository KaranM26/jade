import SwiftUI
import JadeCore
import CoreText

/// One theme, decided 2026-10-28 (Karan): the MOSS family, from the plaster palette (Tuesday Ochre,
/// Shopfront Red, Station Blue, Leaf in Shade, Warm Plaster, Afternoon Shadow). Light: a warm-plaster
/// page, a deep-moss hero card and deep-moss buttons. Dark: an afternoon-shadow page, plaster text, a
/// Warm Plaster hero card, and a pale moss for buttons and links (deep moss is unreadable as text on dark).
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
    public static let negative  = dyn(light: 0xA8321F, dark: 0xF2804F)   // dark: red-orange, not the old salmon
    public static let warn      = dyn(light: 0x8A5A10, dark: 0xD9B98C)
    public static let hairline  = dyn(light: 0xE0D5C0, dark: 0x4C4A47)

    // MARK: Hero card — deep moss in light; in dark a Warm Plaster card with dark text (Karan, 2026-10-28),
    // while dark buttons stay pale moss.
    // `darkHero = false` puts the plain card back (the branches in LedgerHero and StatStrip).
    public static let darkHero = true
    public static let hero      = dyn(light: 0x45522F, dark: 0xE7DCC8)
    public static let heroInk   = dyn(light: 0xF2ECDD, dark: 0x242321)
    public static let heroInk2  = dyn(light: 0xD5D8C2, dark: 0x4E4B45)
    public static let heroChip  = dyn(light: 0x56653D, dark: 0xD8CCB5)
    /// The number's status colours, lifted so they read on the moss fill.
    public static let heroPos   = dyn(light: 0xD8EAB0, dark: 0x3E5226)
    public static let heroWarn  = dyn(light: 0xFFDFA0, dark: 0x7A4E0C)
    public static let heroNeg   = dyn(light: 0xFFC7BC, dark: 0x9E2F1E)

    // Design 12-30 dark-values.md: edges that exist in dark only, so light mode does not change.
    /// A typing box's 1 pt outline: `ink3` at 75% in dark (3.15–3.73:1 on the page), none in light.
    public static let boxEdge = darkOnly(0xA59D8E, alpha: 0.75)
    /// A card's 1 pt outline in dark (the plan card), like the door cards; none in light.
    public static let cardEdge = darkOnly(0x4C4A47, alpha: 1)
    /// The setup doors' icon: the travel blue, its dark step in dark (2.03 → 3.86:1).
    public static let doorBlue = dyn(light: 0x2E6E8E, dark: 0x6FA6C4)
    /// A ticked list circle's tint: `otherCategory`'s light step in dark, so the white tick reads (1.81 → 3.66:1).
    public static let listTick = dyn(light: 0x45522F, dark: 0x7D8A6E)

    /// A typing box's hint: `ink3` in dark (4.63:1); light keeps the system's placeholder grey (light must not change).
    public static let hintInk: Color = {
        #if canImport(UIKit)
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0xA59D8E) : .placeholderText })
        #else
        Color.gray
        #endif
    }()

    /// Default text: `ink` in dark instead of pure white mixed with cream (Design 12-30, dark 5; 12.43:1);
    /// light keeps the system's label colour, so light does not change.
    public static let text: Color = {
        #if canImport(UIKit)
        Color(textUI)
        #else
        Color.primary
        #endif
    }()
    #if canImport(UIKit)
    static let textUI = UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: 0xEDE4D2) : .label }
    #endif

    static func darkOnly(_ rgb: UInt32, alpha: CGFloat) -> Color {
        #if canImport(UIKit)
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: rgb).withAlphaComponent(alpha) : .clear })
        #else
        Color.clear
        #endif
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
        // colour: cream `ink` in dark, not pure white (Design 12-30, dark 5); `.label` in light, as before
        nav.largeTitleTextAttributes = [.font: hanken(700, 34, .largeTitle), .foregroundColor: Jade.textUI]
        nav.titleTextAttributes = [.font: hanken(600, 17, .headline), .foregroundColor: Jade.textUI]
        UITabBarItem.appearance().setTitleTextAttributes([.font: hanken(500, 11, .caption2)], for: .normal)   // unselected labels are the system's own grey
        #endif
    }
}

extension View {
    /// A system List or Form on the theme: the page colour behind it, card-coloured rows.
    /// Without this a List draws iOS's own grey and ignores `Jade.bg`.
    func jadeList() -> some View {
        scrollContentBackground(.hidden).background(Jade.bg)
            .modifier(ListInk())   // rows with no colour of their own: cream in dark, not pure white (Design 12-30, dark 5)
    }
}

/// `.primary` in light is the default style, so light is unchanged; no branch, so a theme switch keeps the screen's state.
struct ListInk: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.foregroundStyle(scheme == .dark ? AnyShapeStyle(Jade.text) : AnyShapeStyle(.primary))
    }
}

/// Applies `change` in dark mode only, so light renders through exactly the code it did before.
struct DarkOnly<V: View>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let change: (AnyView) -> V
    init(_ change: @escaping (AnyView) -> V) { self.change = change }
    func body(content: Content) -> some View {
        if scheme == .dark { change(AnyView(content)) } else { content }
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
    /// Category colours for charts, re-tuned to the moss family (2026-10-28): earthy hues from the plaster
    /// palette's world instead of the web's candy `--sec-*` slots. Each is ≥ 3:1 on the card in its mode and
    /// the nearest pair is ≥ 11 ΔE apart. Custom categories still STORE the web's slot hexes
    /// (`CustomCategories.palette`, web-pinned); `slotTwin` draws them in these colours.
    static let categoryColors: [String: Color] = [
        "eating_out": dyn(light: 0xB5472F, dark: 0xE07A5F), "groceries": dyn(light: 0x5F7A3A, dark: 0x9DB06E),
        "subscriptions": dyn(light: 0x7A5A8C, dark: 0xB497C4), "shopping": dyn(light: 0xC07A3A, dark: 0xE0A060),
        "travel": dyn(light: 0x2E6E8E, dark: 0x6FA6C4), "fitness": dyn(light: 0x2F7F70, dark: 0x6CB8A6),
        "gambling": dyn(light: 0xA88A1E, dark: 0xD8BE4A), "gaming": dyn(light: 0x4A5A9A, dark: 0x95A3DA),
        "gifting": dyn(light: 0x9A3F63, dark: 0xD07A9C), "other": dyn(light: 0x8F8676, dark: 0xA89C88),
        "fixed_costs": dyn(light: 0x50606E, dark: 0x8396AE), "cash": dyn(light: 0x6E6A2C, dark: 0xB4AE5E),
        // household (2026-10-29): clover green; light 4.79:1 / dark 5.76:1 on surface, nearest category 15.9 / 18.0 ΔE76 (groceries)
        "household": dyn(light: 0x3F7A4E, dark: 0x7FBF8A),
        // bills, health, transport (2026-10-29): umber, raspberry, petrol. On surface: light 7.06 / 5.58 / 3.69:1, dark
        // 4.85 / 4.48 / 8.01:1; nearest other category ≥ 11.5 ΔE76 (scratchpad/catcol.py)
        "bills": dyn(light: 0x6B4E3D, dark: 0xC09A82), "health": dyn(light: 0xB0384F, dark: 0xE8798F),
        "transport": dyn(light: 0x608789, dark: 0xA9D8DB),
        // the standard set (D-founder-24, 2026-12-14). Light hues ≥ 11 ΔE76 from every colour above and ≥ 4.5:1 on surface;
        // Dark steps checked by Design 2026-12-14 (≥ 3:1 on the dark card, ≥ 11 ΔE76 apart). utilities dark sits near the warn colour: chart use only, never a chip beside a warning.
        "housing": dyn(light: 0x50606E, dark: 0xA2B8D8), "utilities": dyn(light: 0x8C6623, dark: 0xE0C89D),
        "phone_internet": dyn(light: 0x1A6166, dark: 0x5AD7E0), "insurance": dyn(light: 0x995C8A, dark: 0xD49AC4),
        "debt_repayments": dyn(light: 0x8C3A2A, dark: 0xD98A78), "fun": dyn(light: 0xC2306A, dark: 0xF27FB8),
        "credit_card": dyn(light: 0x46505A, dark: 0x8E959C),
    ]
    /// A custom category, or the merged "Smaller categories" slice (nil).
    static let otherCategory = dyn(light: 0x7D8A6E, dark: 0x9AA68A)
    static let smallerCategories = dyn(light: 0xB9B1A2, dark: 0x6F6A62)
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
