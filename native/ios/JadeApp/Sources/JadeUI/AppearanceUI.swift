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

/// H3 — the home-screen icon (`setAppIcon`). Its own deliberate choice, never a side effect:
/// iOS shows "You have changed the icon" on every change and it cannot be silenced. The icons
/// are the Capacitor app's; the main one is Jade's green, the rest are alternates declared by
/// ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES in the device project. The phone remembers
/// which is in use, so nothing is stored here.
struct AppIconChoice: Identifiable, Equatable {
    let id: String?   // nil = the main icon
    let label: String
    let swatch: Color
    static let all = [AppIconChoice(id: nil, label: String(localized: "Jade"), swatch: Color(red: 0.28, green: 0.36, blue: 0.31)),
                      AppIconChoice(id: "AppIcon-Amber", label: String(localized: "Amber"), swatch: Color(red: 0.67, green: 0.47, blue: 0.0)),
                      AppIconChoice(id: "AppIcon-Dusk", label: String(localized: "Dusk"), swatch: Color(red: 0.16, green: 0.45, blue: 0.80)),
                      AppIconChoice(id: "AppIcon-Rouge", label: String(localized: "Rouge"), swatch: Color(red: 0.80, green: 0.32, blue: 0.32)),
                      AppIconChoice(id: "AppIcon-Orchid", label: String(localized: "Orchid"), swatch: Color(red: 0.53, green: 0.35, blue: 0.75))]
}

struct AppIconSection: View {
    @State private var current: String?
    @State private var failure: String?
    var body: some View {
        #if canImport(UIKit)
        if UIApplication.shared.supportsAlternateIcons {
            Section {
                HStack(spacing: 10) {
                    ForEach(AppIconChoice.all) { c in
                        Button { set(c.id) } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 10).fill(c.swatch).frame(width: 44, height: 44)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Jade.ink, lineWidth: current == c.id ? 2 : 0).padding(-3))
                                Text(c.label).font(.jade(size: 11)).foregroundStyle(Jade.ink2)
                            }.frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(c.label) app icon")
                        .accessibilityAddTraits(current == c.id ? .isSelected : [])
                    }
                }.padding(.vertical, 4)
            } header: {
                Text("App icon")
            } footer: {
                Text(failure ?? String(localized: "Changes the icon on your home screen. iOS will tell you it changed."))
            }
            .onAppear { current = UIApplication.shared.alternateIconName }
        }
        #endif
    }

    private func set(_ id: String?) {
        #if canImport(UIKit)
        // setting the icon already in use still shows the system alert, so skip it
        guard id != UIApplication.shared.alternateIconName else { return }
        UIApplication.shared.setAlternateIconName(id) { e in
            Task { @MainActor in
                if let e { failure = String(localized: "Could not change the app icon: \(e.localizedDescription)") }
                else { failure = nil; current = id }
            }
        }
        #endif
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
