import SwiftUI
import Charts
import JadeCore

/// G7 — the Watchlist tab (`renderWatchlist`, `watchSectorStrip`, `secChip`) and its add sheet
/// (`openWatchModal`). A reading list, not a recommendation: notes and, on Max, live prices that
/// are never stored. The logic lives in `JadeCore/Watchlist.swift`.
struct WatchlistScreen: View {
    let revision: Int
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var items: [WatchItem] = []
    @State private var editing: WatchTarget?
    @State private var refreshing = false
    @State private var note: String?
    private var market: MarketCache { MarketCache.shared }
    private var api: MarketAPI { MarketAPI(client: bank.client) }

    struct WatchTarget: Identifiable { let item: WatchItem?; var id: String { item?.id ?? "new" } }

    var body: some View {
        List {
            Group {
                Section { hero }
                Section {
                    HStack(spacing: 10) {
                        // live prices are Max; with no paywall on the phone yet, other tiers don't see the button
                        if MarketCache.enabled, !items.isEmpty {
                            Button { Task { await refresh() } } label: {
                                Label(refreshing ? "Updating…" : "Refresh prices", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered).disabled(refreshing)
                        }
                        Button { editing = WatchTarget(item: nil) } label: {
                            Label("Add to watchlist", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .font(.jade(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    if let note { Text(note).font(.jade(size: 12)).foregroundStyle(Jade.warn) }
                }
                let strip = MarketCache.enabled ? Watchlist.strip(items, fund: market.fund) : []
                if !strip.isEmpty {
                    Section("By sector") {
                        FlowChips(chips: strip.map { (bold: "\($0.n)", text: $0.label) })
                    }
                }
                Section {
                    if items.isEmpty {
                        Text("Nothing on the watchlist yet. Ask \(Brand.name) to research something (\"what does VWCE track?\") and then say \"add it to my watchlist\".")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                    ForEach(items) { w in
                        Button { editing = WatchTarget(item: w) } label: { row(w) }.buttonStyle(.plain)
                            .swipeActions {
                                Button("Remove", role: .destructive) { _ = write { try $0.removingWatch(ids: [w.id]).db }; load() }
                            }
                    }
                } header: {
                    Text("Watching")
                } footer: {
                    Text("A watchlist is a reading list, not a recommendation. Ask \(Brand.name) to research any of these; it can use live web search.")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Watchlist")
        .task(id: revision) {
            load()
            await market.ensure(items.map(\.symbol), api: api, prices: market.quotes.mapValues(\.price))
        }
        .sheet(item: $editing) { t in
            NavigationStack {
                WatchForm(item: t.item) { sym, name, note in
                    editing = nil
                    _ = write { try $0.savingWatch(symbol: sym, name: name, note: note)?.db ?? $0 }
                    load()
                    Task { await market.ensure([sym], api: api) }
                } onCancel: { editing = nil }
            }
            .presentationDetents([.medium, .large])
        }
    }

    var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("STOCKS TO WATCH").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                if !items.isEmpty {
                    Text("\(items.count) tracked").font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.onAccent)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Jade.accent, in: Capsule())
                }
            }
            Text(items.isEmpty ? "–" : "\(items.count)").font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
            Text(items.isEmpty ? "your research radar - add something to follow" : "instruments on your research radar")
                .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    func row(_ w: WatchItem) -> some View {
        let q = market.quotes[w.key]
        let spark = MarketCache.enabled ? market.series[w.key] : nil
        let added = CalendarDay(iso: w.createdAt).map(shortDay) ?? ""
        return HStack(alignment: .top, spacing: 10) {
            Text(String(w.symbol.prefix(5))).font(.jade(size: 10.5, weight: .bold)).foregroundStyle(Jade.warn)
                .frame(width: 44, height: 34).background(Jade.warn.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(w.name.isEmpty ? w.symbol : w.name).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(1)
                if !w.note.isEmpty {
                    Text(w.note).font(.jade(size: 12)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
                }
                if !added.isEmpty { Text("added \(added)").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                if MarketCache.enabled, let c = Watchlist.chip(w.symbol, fund: market.fund) {
                    Text(c).font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.ink2)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(Jade.hairline, in: Capsule())
                }
            }
            Spacer(minLength: 4)
            if let s = spark, let up = Portfolio.sparkUp(s) {
                Chart(Array(s.enumerated()), id: \.offset) { i, p in
                    LineMark(x: .value("i", i), y: .value("c", p.c)).interpolationMethod(.catmullRom)
                        .foregroundStyle(up ? Jade.positive : Jade.negative).lineStyle(StrokeStyle(lineWidth: 1.6))
                }
                .chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: .automatic(includesZero: false))
                .frame(width: 54, height: 26).accessibilityHidden(true)
            }
            if let q {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("$" + JSNumber.toFixed(q.price, 2)).font(.jade(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
                    if let p = q.changePct {
                        Text((p >= 0 ? "+" : "−") + JSNumber.toFixed(abs(p), 2) + "%").font(.jade(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(p >= 0 ? Jade.positive : Jade.negative)
                    }
                }
            }
        }
        .contentShape(Rectangle())
    }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        items = db.watchlist
    }

    /// `refreshWatchQuotes`: the new quotes join the session's; none at all → say so.
    func refresh() async {
        refreshing = true; note = nil
        defer { refreshing = false }
        do {
            let q = try await api.quotes(items.map(\.symbol))
            market.quotes.merge(q) { _, new in new }
            if q.isEmpty { note = "Could not fetch live prices right now. These symbols may not be covered." }
        } catch CloudError.gate {
            note = "Live prices are part of Max."
        } catch CloudError.notSignedIn {
            note = "Sign in (Settings → Banks) to fetch live prices."
        } catch {
            note = "Could not fetch live prices right now."
        }
    }
}

/// "2 Technology · 1 ETFs" as wrapping chips.
struct FlowChips: View {
    let chips: [(bold: String, text: String)]
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { ForEach(chips.indices, id: \.self) { chip($0) } }
            VStack(alignment: .leading, spacing: 6) { ForEach(chips.indices, id: \.self) { chip($0) } }
        }
    }
    func chip(_ i: Int) -> some View {
        (Text(chips[i].bold).bold().foregroundColor(Jade.ink) + Text(" " + chips[i].text).foregroundColor(Jade.ink2))
            .font(.jade(size: 12)).padding(.horizontal, 9).padding(.vertical, 4).background(Jade.hairline, in: Capsule())
    }
}

/// `openWatchModal` + `saveWatch`. Opened on an existing entry it edits that entry's name and note
/// (the save is the same upsert by symbol).
struct WatchForm: View {
    let item: WatchItem?
    let onSave: (String, String, String) -> Void
    let onCancel: () -> Void
    @State private var symbol = ""
    @State private var name = ""
    @State private var note = ""
    @State private var error: String?

    var body: some View {
        Form {
            Group {
                Section {
                    LabeledContent("Symbol") {
                        TextField("VWCE", text: $symbol).multilineTextAlignment(.trailing).autocorrectionDisabled()
                            .onChange(of: symbol) { _, v in if v != v.uppercased() { symbol = v.uppercased() } }
                            .disabled(item != nil)
                    }
                    LabeledContent("Name (optional)") { TextField("Vanguard FTSE All-World", text: $name).multilineTextAlignment(.trailing) }
                }
                Section("Note (optional)") {
                    TextField("Why is it interesting?", text: $note, axis: .vertical).lineLimit(2...5)
                }
                if let error { Section { Text(error).foregroundStyle(Jade.negative) } }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(item == nil ? "Add to watchlist" : item!.symbol)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            ToolbarItem(placement: .confirmationAction) {
                Button(item == nil ? "Add" : "Save") {
                    guard !symbol.trimmingCharacters(in: .whitespaces).isEmpty else { error = "Symbol is required"; return }
                    onSave(symbol, name, note)
                }
            }
        }
        .onAppear { if let w = item { symbol = w.symbol; name = w.name; note = w.note } }
    }
}
