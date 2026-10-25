import SwiftUI
import JadeCore

/// A10 — the module tabs: a group's member row, a module that is not native yet, and
/// Settings → Modules. The switches themselves live in `JadeCore/Modules.swift`.

/// Which member each group last showed (`finly_group_<id>` on the web). Flags only,
/// nothing personal, so UserDefaults; cleared with the store.
enum GroupPick {
    static let key = "jade.groupPick.v1"
    static func load() -> [String: String] { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }
    static func save(_ v: [String: String]) { UserDefaults.standard.set(v, forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// The web's sub-tab row: one chip per member present, scrolling when Money has all six.
/// What a grouped page needs to draw its chips (handed down by the root).
struct GroupHeader {
    let present: [String]
    let selection: String
    let onPick: (String) -> Void
}

extension EnvironmentValues {
    @Entry var groupHeader: GroupHeader? = nil
}

/// The group's chips as the first row of a page's List, so they scroll with the page. Nothing
/// when the page is not in a group.
struct GroupHeaderRow: View {
    @Environment(\.groupHeader) private var header
    var body: some View {
        if let h = header {
            GroupBar(present: h.present, selection: h.selection, onPick: h.onPick, inset: 0)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
        }
    }
}

struct GroupBar: View {
    let present: [String]
    let selection: String
    let onPick: (String) -> Void
    /// Side padding: 16 on its own, 0 as a List row (the list's own margin lines it up with the cards).
    var inset: CGFloat = 16

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(present, id: \.self) { v in
                    let t = JadeRootView.Tab(view: v), on = v == selection
                    Button { onPick(v) } label: {
                        Label(t.title, systemImage: t.icon)
                            .font(.jade(size: 13, weight: .semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(on ? Jade.onAccent : Jade.ink2)
                            .background(on ? Jade.accent : Jade.surface, in: Capsule())
                            .overlay(Capsule().stroke(on ? Color.clear : Jade.hairline))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, inset).padding(.vertical, 8)
        }
        .background(Jade.bg)
    }
}

/// A module switched on whose screen is not native yet: what it does, and that nothing is lost.
struct ModuleComingScreen: View {
    let id: String

    var body: some View {
        let m = Modules.info(id)
        VStack(spacing: 12) {
            Image(systemName: m?.icon ?? "square.grid.2x2").font(.jade(size: 32)).foregroundStyle(Jade.accent)
            Text(m?.description ?? "").multilineTextAlignment(.center)
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            Text("Coming to the iPhone app. Anything you have in it is kept as it is. Turn it off in Settings → Modules.")
                .multilineTextAlignment(.center)
                .font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // nothing scrolls here, so the chips simply sit on top
        .safeAreaInset(edge: .top, spacing: 0) { GroupHeaderRow() }
        .background(Jade.bg)
        .navigationTitle(m?.label ?? id)
    }
}

/// `pageModules()`: every module, its switch, and what it does.
struct ModulesSettingsScreen: View {
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var on: [String] = []

    var body: some View {
        List {
            Group {
                ForEach(Modules.all) { m in
                    Section { row(m) }
                }
            }
            .listRowBackground(Jade.surface)
            Section {} footer: {
                Text(String(localized: "\(Modules.footnote) Turning one off only hides its tab: nothing in it is deleted."))
            }
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Modules")
        .task(id: revision) { load() }
    }

    @ViewBuilder func row(_ m: Modules.Info) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: m.icon).font(.jade(size: 17)).foregroundStyle(Jade.accent).frame(width: 24)
                Text(m.label).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                Spacer(minLength: 8)
                if Modules.locked(m.id) {
                    // Free hides Portfolio rather than teasing it (Flow 08)
                    Text("Plus").font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                } else {
                    Toggle(m.label, isOn: Binding(get: { on.contains(m.id) }, set: { v in
                        if write({ try $0.settingModule(m.id, on: v) }) { load() }
                    })).labelsHidden()
                }
            }
            Text(m.description).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            if !m.built { Text("Coming to the iPhone app.").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
        }
        .padding(.vertical, 4)
    }

    func load() { on = ((try? DeviceStore.load()) ?? nil)?.enabledModules ?? [] }
}
