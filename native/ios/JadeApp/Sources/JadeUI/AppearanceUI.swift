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

#if canImport(UIKit)
/// Sets the stored appearance on its window the moment the view joins it — before the first frame is drawn. `apply()`
/// on `scenePhase == .active` comes a frame or more later, which showed the phone's style first (dark, then light).
struct WindowAppearanceHook: UIViewRepresentable {
    final class Hook: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            MainActor.assumeIsolated { window?.overrideUserInterfaceStyle = Appearance.current.style }
        }
    }
    func makeUIView(context: Context) -> Hook { let v = Hook(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Hook, context: Context) {}
}
#endif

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
/// English or Deutsch, chosen in the app. iOS only offers a per-app Language row in its Settings when the phone has
/// two or more preferred languages, so most people never see it; this sets the same thing (the app's own
/// `AppleLanguages`), which the system reads at launch — so the change shows the next time Jade opens.
struct LanguageSection: View {
    enum Choice: String, CaseIterable, Identifiable { case phone, en, de; var id: String { rawValue } }
    static let key = "AppleLanguages"
    @State private var pick: Choice = Self.stored
    @State private var changed = false

    static var stored: Choice {
        guard let l = (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] as? [String])?.first else { return .phone }
        return l.hasPrefix("de") ? .de : .en
    }

    var body: some View {
        Section {
            Picker("Language", selection: $pick) {
                Text("Phone's language").tag(Choice.phone)
                Text(verbatim: "English").tag(Choice.en)
                Text(verbatim: "Deutsch").tag(Choice.de)
            }
            .onChange(of: pick) { _, c in
                if c == .phone { UserDefaults.standard.removeObject(forKey: Self.key) } else { UserDefaults.standard.set([c.rawValue], forKey: Self.key) }
                changed = true
            }
        } footer: {
            if changed {
                Text("Close \(Brand.name) and open it again to see it in the new language.")
            } else {
                Text("\(Brand.name) speaks English and German.")
            }
        }
    }
}
