import SwiftUI
import JadeCore

/// C7 — Settings → Categories: the user's own categories. Every write goes through
/// `write`, the root's one load → change → save → reload path.
struct CategoriesScreen: View {
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var db: JadeDB?
    @State private var editing: Editing?

    struct Editing: Identifiable {
        let category: CustomCategory?
        var id: String { category?.key ?? "+new" }
    }

    var body: some View {
        List {
            Group {
                Section {
                    if (db?.customCategories ?? []).isEmpty {
                        Text("No custom categories yet. Add one for spending the built-in list doesn't cover.").foregroundStyle(Jade.ink3)
                    }
                    ForEach(db?.customCategories ?? [], id: \.key) { c in
                        Button { editing = Editing(category: c) } label: { row(c) }.buttonStyle(.plain)
                    }
                } footer: {
                    Text("The built-in categories (Groceries, Eating out, …) are always available. Here you add your own.")
                }
                Section { Button { editing = Editing(category: nil) } label: { Label("Add category", systemImage: "plus") } }
                // D-founder-24: every category is a bill or everyday spending; the default is a suggestion
                if let db {
                    Section {
                        ForEach(db.pickerKeys, id: \.self) { k in
                            Picker(selection: Binding(get: { Categories.group(k, overrides: db.profile?.categoryGroups) },
                                                      set: { g in _ = write { try $0.settingCategoryGroup(k, to: g) }; self.db = (try? DeviceStore.load()) ?? nil })) {
                                Text("Bills").tag(Categories.Group.bills)
                                Text("Everyday").tag(Categories.Group.everyday)
                            } label: {
                                HStack(spacing: 10) {
                                    Circle().fill(Jade.category(k)).frame(width: 10, height: 10)
                                    Text(Categories.label(k)).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                                }
                            }
                        }
                    } header: { Text("Bills or everyday") } footer: {
                        Text("Bills are the regular payments you commit to, even when the amount changes (energy, a loan to family). Everyday is the rest. It only changes how your month is split, never the total.")
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Categories")
        .task(id: revision) { db = (try? DeviceStore.load()) ?? nil }
        .sheet(item: $editing) { e in
            NavigationStack {
                CategoryEditor(category: e.category, db: db) { draft in
                    editing = nil
                    guard let draft else { return }
                    _ = write { db in
                        if let c = e.category { return try db.updatingCategory(key: c.key, draft) }
                        return try db.addingCategory(draft).db
                    }
                    db = (try? DeviceStore.load()) ?? nil
                } onDelete: {
                    editing = nil
                    if let c = e.category { _ = write { try $0.deletingCategory(key: c.key) } }
                    db = (try? DeviceStore.load()) ?? nil
                }
            }
        }
    }

    func row(_ c: CustomCategory) -> some View {
        HStack(spacing: 12) {
            Text(c.emoji ?? "🏷️").font(.system(size: 17))
                .frame(width: 34, height: 34)
                .background(Jade.category(c.key).opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(c.label).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                if let k = c.keywords, !k.isEmpty {
                    Text(k.joined(separator: ", ")).font(.jade(size: 12)).foregroundStyle(Jade.ink3).lineLimit(1)
                }
            }
            Spacer()
            Circle().fill(Jade.category(c.key)).frame(width: 10, height: 10)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
        }
        .contentShape(Rectangle())
    }
}

/// New / edit. The colour defaults to the slot furthest from what is already on screen,
/// and a slot already in use says so — two categories in one colour read as one wedge.
struct CategoryEditor: View {
    let category: CustomCategory?
    let db: JadeDB?
    /// nil = cancelled
    let onSave: (CustomCategories.Draft?) -> Void
    let onDelete: () -> Void
    @State private var name: String
    @State private var emoji: String
    @State private var color: String
    @State private var keywords: String
    @State private var confirmingDelete = false

    init(category: CustomCategory?, db: JadeDB?, onSave: @escaping (CustomCategories.Draft?) -> Void, onDelete: @escaping () -> Void) {
        self.category = category; self.db = db; self.onSave = onSave; self.onDelete = onDelete
        _name = State(initialValue: category?.label ?? "")
        _emoji = State(initialValue: category?.emoji ?? "🏷️")
        _color = State(initialValue: category?.color ?? db.map { CustomCategories.nextColor($0) } ?? CustomCategories.palette[0])
        _keywords = State(initialValue: (category?.keywords ?? []).joined(separator: ", "))
    }

    var used: Set<String> { Set(db.map { CustomCategories.liveColors($0, skipKey: category?.key) } ?? []) }
    var draft: CustomCategories.Draft? { CustomCategories.Draft(label: name, emoji: emoji, color: color, keywords: keywords) }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    TextField("🏷️", text: $emoji)
                        .font(.system(size: 22)).multilineTextAlignment(.center)
                        .frame(width: 48, height: 44)
                        .background(Jade.hairline, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityLabel("Emoji")
                        .onChange(of: emoji) { _, v in if v.count > 1 { emoji = String(v.suffix(1)) } }   // the newest pick wins
                    TextField("Name, e.g. Pet care", text: $name).font(.jade(size: 16))
                }
            }
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                    ForEach(CustomCategories.palette, id: \.self) { c in
                        Button { color = c } label: { swatch(c) }.buttonStyle(.plain)
                            .accessibilityLabel(used.contains(c) ? String(localized: "Colour, already used") : String(localized: "Colour"))
                            .accessibilityAddTraits(color == c ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            } header: { Text("Colour") } footer: {
                if used.contains(color.uppercased()) {
                    Text("Already used by another category — the two will look the same in charts.")
                }
            }
            Section {
                TextField("e.g. vet, petshop", text: $keywords)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
            } header: { Text("Keywords (optional)") } footer: {
                Text("Comma-separated. Transactions matching these auto-file here.")
            }
            if category != nil {
                Section { Button("Delete category", role: .destructive) { confirmingDelete = true } }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Jade.bg)
        .navigationTitle(category == nil ? String(localized: "New category") : String(localized: "Edit category"))
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { onSave(nil) } }
            ToolbarItem(placement: .confirmationAction) { Button(category == nil ? String(localized: "Add") : String(localized: "Save")) { onSave(draft) }.disabled(draft == nil) }
        }
        .confirmationDialog("Delete \(category?.label ?? "this category")?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: onDelete)
        } message: {
            Text("Its transactions move to “Other”.")
        }
    }

    func swatch(_ c: String) -> some View {
        let v = UInt32(c.dropFirst(), radix: 16) ?? 0
        return ZStack {
            Circle().fill(Jade.slotTwin[c] ?? Jade.dyn(light: v, dark: v)).frame(width: 30, height: 30)
            if color == c { Circle().strokeBorder(Jade.ink, lineWidth: 2.5).frame(width: 38, height: 38) }
            if used.contains(c) && color != c { Circle().fill(Jade.surface).frame(width: 8, height: 8) }   // "taken" dot
        }
        .frame(height: 40)
    }
}

/// C7 · "+ New category…" wherever a category is chosen: makes it in the store and hands
/// back its key, so the caller can pick it in the same move. nil = cancelled.
struct NewCategorySheet: View {
    let onDone: (String?) -> Void
    @State private var db = (try? DeviceStore.load()) ?? nil
    @State private var error: String?

    var body: some View {
        NavigationStack {
            CategoryEditor(category: nil, db: db) { draft in
                guard let draft, let fresh = (try? DeviceStore.load()) ?? nil else { onDone(nil); return }
                do {
                    let (next, key) = try fresh.addingCategory(draft)
                    try DeviceStore.save(next)
                    onDone(key)
                } catch {
                    onDone(nil)
                }
            } onDelete: {}
        }
    }

    /// The picker row's tag. Not a key `newKey` can mint (it never makes a leading "_").
    static let tag = "__new_category__"
}
