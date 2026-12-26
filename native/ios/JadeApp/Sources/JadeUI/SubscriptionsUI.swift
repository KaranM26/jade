import SwiftUI
import JadeCore

/// G9 — the Subscriptions tab (`renderSubsAudit`). Detection lives in `JadeCore/Subscriptions.swift`.
struct SubscriptionsScreen: View {
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var subs: [Subscriptions.Sub] = []
    @State private var pct = 0
    @State private var currency = "€"
    /// The one just taken off the list, offered back for a few seconds, then gone for good
    /// (Karan 2026-12-15: a standing "Put back" list asked the same question forever).
    @State private var justHidden: (key: String, label: String)?
    @State private var undoTask: Task<Void, Never>?

    private var total: Double { subs.filter(\.active).reduce(0) { $0 + $1.monthly } }
    private func whole(_ v: Double) -> String { currency + Money.num(v, 0) }

    var body: some View {
        List {
            GroupHeaderRow()
            Group {
                Section { hero }
                Section("Found in your payments") {
                    if subs.isEmpty {
                        Text("No subscriptions yet. A payment shows here once it repeats and its category is Subscriptions.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                    ForEach(subs) { s in
                        row(s).swipeActions {
                            Button("Not a subscription", role: .destructive) { hide(s) }
                        }
                    }
                }
                if let h = justHidden {
                    Section {
                        HStack {
                            Text("\(h.label) taken off the list").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                            Spacer()
                            Button("Undo") { undoTask?.cancel(); justHidden = nil; _ = write { try $0.settingSubOverride(h.key, nil) }; load() }
                                .font(.jade(size: 14, weight: .semibold))
                        }
                    }
                }
            }
            .listRowBackground(Jade.surface)
            Section {} footer: {
                Text("Detected from your imported transactions: same merchant, steady amount, multiple months. \"Price up\" means the latest charge is over 12% higher than before. Only payments in the Subscriptions category are listed; a gym or a phone plan shows here once you give it that category. Swipe left on anything that is not a subscription, or ask \(Brand.name) to clean the list.")
            }
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Subscriptions")
        .task(id: revision) { load() }
    }

    private func hide(_ s: Subscriptions.Sub) {
        guard write({ try $0.settingSubOverride(s.key, "excluded") }) else { return }
        load()
        withAnimation { justHidden = (s.key, s.label) }
        undoTask?.cancel()
        undoTask = Task { try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled { withAnimation { justHidden = nil } } }
    }

    var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SUBSCRIPTIONS").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                if !subs.isEmpty {
                    Text("\(pct)% of budget").font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.onAccent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(pct > 20 ? Jade.warn : Jade.positive, in: Capsule())
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(whole(total)).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
                Text("/mo").font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink2)
            }
            Text("\(whole(total * 12)) a year across your subscriptions").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            StatStrip(cells: [StatCell(label: String(localized: "Per month"), value: whole(total)),
                              StatCell(label: String(localized: "Per year"), value: whole(total * 12)),
                              StatCell(label: String(localized: "Active"), value: String(subs.filter(\.active).count))]).padding(.top, 8)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    func row(_ s: Subscriptions.Sub) -> some View {
        let last = CalendarDay(iso: s.lastDate).map(shortDay) ?? s.lastDate
        return HStack(spacing: 12) {
            Image(systemName: "repeat").font(.jade(size: 15)).foregroundStyle(Jade.accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(s.label).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(1)
                    if s.crept {
                        Text("price up").font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.warn)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Jade.warn.opacity(0.14), in: Capsule())
                    }
                }
                Text("\(s.count == 1 ? String(localized: "1 charge") : String(localized: "\(s.count) charges")) across \(s.months == 1 ? String(localized: "1 month") : String(localized: "\(s.months) months")) · last \(last)")
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                if !s.active { Text("No charge since \(last)").font(.jade(size: 12)).foregroundStyle(Jade.ink2) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(localized: "\(currency + Money.num(s.monthly, 2))/mo")).font(.jade(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
                Text(String(localized: "\(whole(s.monthly * 12))/year")).font(.jade(size: 11)).foregroundStyle(Jade.ink3)
            }
        }
        .opacity(s.active ? 1 : 0.6)
    }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        currency = AskContext.currencySymbol(db.profile?.currency)
        // Karan 2026-12-15: a payment that repeats is not always a subscription (rent, insurance).
        // Only what sits in the Subscriptions category, or what the user added, is listed here.
        subs = Subscriptions.detect(db, today: .today()).filter(\.isSubCat)
        if let p = db.profile { pct = Subscriptions.pctOfBudget(total, budget: Budget(profile: p)) }
    }
}
