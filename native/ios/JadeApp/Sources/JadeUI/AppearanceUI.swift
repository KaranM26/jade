import SwiftUI
import JadeCore

/// H2 — light, dark, or follow the phone. Set on the WINDOWS rather than with
/// `preferredColorScheme`, so the lock screen's own window, sheets, alerts and every
/// `Jade.dyn` colour (a UIColor that reads the trait collection) all switch together.
/// Per device, like the web's theme key: UserDefaults, never the encrypted store.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { switch self { case .system: String(localized: "System"); case .light: String(localized: "Light"); case .dark: String(localized: "Dark") } }

    static let key = "jade_appearance"
    @MainActor static var current: Appearance {
        get { UserDefaults.standard.string(forKey: key).flatMap(Appearance.init) ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key); apply() }
    }

    #if canImport(UIKit)
    var style: UIUserInterfaceStyle { switch self { case .system: .unspecified; case .light: .light; case .dark: .dark } }
    #endif

    /// Every window of every scene, including ones made later (CoverWindow calls this too).
    @MainActor static func apply() {
        #if canImport(UIKit)
        for case let s as UIWindowScene in UIApplication.shared.connectedScenes {
            for w in s.windows { w.overrideUserInterfaceStyle = current.style }
        }
        #endif
    }
}

struct AppearanceSection: View {
    @State private var pick = Appearance.current
    var body: some View {
        Section {
            Picker("Appearance", selection: Binding(get: { pick }, set: { pick = $0; Appearance.current = $0 })) {
                ForEach(Appearance.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Appearance")
        } footer: {
            Text("System follows your phone’s light and dark setting.")
        }
    }
}

/// A8 — the language. iOS owns the choice (Settings → this app → Language, shown once the app
/// ships two localizations), so this opens that page rather than keeping a second setting that
/// could disagree with it — the web's `setLang`, in the phone's own place for it.
struct LanguageSection: View {
    var body: some View {
        #if canImport(UIKit)
        Section {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                LabeledContent("Language", value: L10n.isGerman ? "Deutsch" : "English")
            }
        } footer: {
            Text("\(Brand.name) speaks English and German. Change it in iOS Settings → \(Brand.name) → Language.")
        }
        #endif
    }
}
