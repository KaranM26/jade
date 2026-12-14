import SwiftUI
import Charts
import JadeCore

/// G4 — the stock sheet (`openStockDetail`, `renderStockDetail`, `getStockRead`): the 3-month
/// chart, the since-you-bought block, Jade's read, key stats and About. Opens from a holding, a
/// watchlist row, a Discover card or a search result. The logic is `JadeCore/StockDetail.swift`.
struct StockSymbol: Identifiable, Hashable { let symbol: String; var read = false; var id: String { symbol } }

/// The tile's ticker: as is up to five characters ("BRK.B"), else the part before the exchange
/// suffix ("SAP.DE" → "SAP", "VWCE.DE" → "VWCE") — the web's `slice(0,5)` showed "SAP.D".
func tickerBadge(_ s: String) -> String {
    guard s.count > 5 else { return s }
    return String((s.split(separator: ".").first.map(String.init) ?? s).prefix(5))
}

struct StockDetailSheet: View {
    let symbol: String
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    var onEditHolding: ((Holding) -> Void)? = nil
    /// `ptOpenRead`: opened from a crossing card — start the read straight away.
    var autoRead = false
    let onClose: () -> Void
    @State private var holdings: [Holding] = []
    @State private var watch: [WatchItem] = []
    @State private var currency = "EUR"
    @State private var loading = true
    @State private var reading = false
    @State private var readNote: String?
    /// D-legal-5: Allow / Not now before the stock's read leaves the phone.
    @StateObject private var consent = ConsentAsker()
    @State private var targetEdit: TargetEdit?
    @State private var ladder = false
    private var market: MarketCache { MarketCache.shared }
    private var api: MarketAPI { MarketAPI(client: bank.client) }
    private var today: CalendarDay { .today() }
    private var sym: String { symbol.uppercased() }

    var body: some View {
        let s = market.series[sym], f = market.fund[sym]
        let hold = holdings.first { $0.key == sym }
        let rc = market.cur(sym, stored: hold?.listingCurrency)   // the price's currency: this listing's, never "$" by default
        let hero = StockDetail.hero(series: s, quote: market.quotes[sym], holding: hold)
        List {
            Group {
                Section { header(hero, f, rc) }
                actions(hold)
                if let h = hold { HoldSinceSection(holding: h, today: today, cur: rc) }
                PriceTargetSection(symbol: sym) { id in
                    let now = PriceAlerts.shared.priceNow(sym)
                    targetEdit = TargetEdit(draft: PriceTargets.draft(symbol: sym, existing: PriceAlerts.shared.targets.first { $0.id == id }, now: now))
                }
                if !MarketCache.enabled {
                    Section { Text("Charts, key stats and \(Brand.name)’s read are part of Max.").font(.jade(size: 13)).foregroundStyle(Jade.ink2) }
                } else if loading && s == nil {
                    Section { Text("Loading market data…").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity) }
                } else if let s, !s.isEmpty {
                    Section { chart(s, up: hero.up, rc) }
                    readSection(s)
                    statsSections(f?.widened(s.map(\.c) + (hero.price.map { [$0] } ?? [])))
                } else {
                    Section { Text("No market data available right now.").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity) }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .aiConsent(consent)
        .tint(Jade.accent)
        .navigationTitle(sym)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose) } }
        .task {
            load()
            await market.ensure([sym], api: api, prices: hold.map { [sym: $0.currentPrice] } ?? [:])
            loading = false
            if autoRead, MarketCache.enabled, market.reads[sym] == nil { await getRead() }
        }
        .sheet(item: $targetEdit) { e in
            NavigationStack {
                TargetEditorSheet(draft: e.draft, bank: bank, write: write) { saved in
                    targetEdit = nil
                    // the ladder is asked once, at the first target — the first moment the question is real
                    if saved, !PriceAlerts.shared.prefs.ladderSeen { Task { try? await Task.sleep(for: .milliseconds(500)); ladder = true } }
                }
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $ladder) { NavigationStack { LadderSheet { ladder = false } }.presentationDetents([.large]) }
    }

    func header(_ h: StockDetail.Hero, _ f: Portfolio.Fundamentals?, _ rc: Invest.Cur) -> some View {
        // the price's currency is this listing's, not that of figures borrowed from another listing
        let cur = f?.listedCurrency ?? f?.currency ?? ""
        let name = StockDetail.displayName(sym, fund: f, holdings: holdings, watch: watch)
        return VStack(alignment: .leading, spacing: 6) {
            Text(name + (cur.isEmpty ? "" : " · \(cur)")).font(.jade(size: 13)).foregroundStyle(Jade.ink3).lineLimit(1)
            HStack(alignment: .firstTextBaseline) {
                Text(h.price.map { market.money($0, rc) } ?? "—")
                    .font(.jade(size: 36, weight: .bold)).monospacedDigit().foregroundStyle(h.up ? Jade.positive : Jade.negative)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if let d = h.dayPct { change(String(localized: "Day"), d) }
                    if let m = h.moPct { change("3-mo", m) }
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    func change(_ label: String, _ p: Double) -> some View {
        Text("\(label) \(StockDetail.sPct(p))").font(.jade(size: 12.5, weight: .semibold)).monospacedDigit()
            .foregroundStyle(p >= 0 ? Jade.positive : Jade.negative)
    }

    func chart(_ s: [Portfolio.Close], up: Bool, _ rc: Invest.Cur) -> some View {
        let col = up ? Jade.positive : Jade.negative
        let pts = s.compactMap { p in CalendarDay(iso: p.d).map { (date: $0.localDate, c: p.c) } }
        let lo0 = s.map(\.c).min()!, hi0 = s.map(\.c).max()!, pad = max(0.01, (hi0 - lo0) * 0.08)
        let lo = lo0 - pad, hi = hi0 + pad
        return Chart {
            ForEach(pts, id: \.date) { p in
                AreaMark(x: .value(String(localized: "Day"), p.date), yStart: .value(String(localized: "Floor"), lo), yEnd: .value(String(localized: "Close"), p.c))
                    .foregroundStyle(LinearGradient(colors: [col.opacity(0.22), col.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value(String(localized: "Day"), p.date), y: .value(String(localized: "Close"), p.c)).foregroundStyle(col)
                    .lineStyle(StrokeStyle(lineWidth: 1.8)).interpolationMethod(.catmullRom)
            }
        }
        .chartYScale(domain: lo...hi)
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
            AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(market.axis(d, rc)) } }
        } }
        .frame(height: 172)
        .accessibilityLabel("Price over the last 3 months, from \(market.money(s[0].c, rc)) to \(market.money(s.last!.c, rc))")
    }

    // MARK: Jade's read

    @ViewBuilder func readSection(_ s: [Portfolio.Close]) -> some View {
        if let r = market.reads[sym] {
            if !r.moved.isEmpty {
                Section("What moved it") { Text(r.moved).font(.jade(size: 13.5)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true) }
            }
            if !r.read.isEmpty {
                Section("\(Brand.name)’s read") { Text(r.read).font(.jade(size: 13.5)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true) }
            }
        } else {
            Section {
                Button { Task { await getRead() } } label: {
                    HStack(spacing: 8) {
                        if reading { ProgressView() } else { Image(systemName: "sparkles") }
                        Text(reading ? String(localized: "Reading the numbers…") : String(localized: "Get \(Brand.name)’s read"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).disabled(reading).font(.jade(size: 14, weight: .semibold))
            } footer: {
                VStack(spacing: 6) {
                    // a read on a stock you hold sends your return and the month; the button that does it says so
                    if let p = Portfolio.since(sym, in: holdings, today: today) {
                        Text(p.basis == "bought" ? String(localized: "Because you hold this, the read also sends your return so far and the month you bought in — never how much you hold or what it is worth.") : String(localized: "Because you hold this, the read also sends your return so far and the month you added it — never how much you hold or what it is worth."))
                    }
                    if let readNote { Text(readNote).foregroundStyle(Jade.warn) }
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }

    /// `getStockRead`: headlines first (only when a read is asked for, so browsing spends nothing),
    /// best effort — without them the read describes the move and says it cannot name a cause.
    func getRead() async {
        guard !reading else { return }
        reading = true; readNote = nil
        defer { reading = false }
        #if DEBUG
        if MarketDemo.on { try? await Task.sleep(for: .seconds(1)); market.reads[sym] = MarketDemo.read(sym); return }
        #endif
        guard await consent.ensure(.invest) else { readNote = AiConsent.Path.invest.notNow; return }   // D-legal-5
        if market.news[sym] == nil, let n = try? await api.news(sym) { market.news[sym] = n }
        let f = market.fund[sym]
        let body = StockDetail.readPayload(symbol: sym, name: StockDetail.displayName(sym, fund: f, holdings: holdings, watch: watch),
                                           fund: f, series: market.series[sym], news: market.news[sym],
                                           position: Portfolio.since(sym, in: holdings, today: today), fallbackCurrency: currency,
                                           listing: market.cur(sym, stored: holdings.first { $0.key == sym }?.listingCurrency).code)
        do {
            market.reads[sym] = try await api.stockRead(body)
        } catch CloudError.gate(let g) {
            readNote = g.reason == "upgrade" ? String(localized: "\(Brand.name)’s read is part of Max.")
                : String(localized: "That’s all your stock reads for now. Resets \(g.resets.flatMap(CalendarDay.init(iso:)).map(shortDay) ?? "—").")
        } catch CloudError.notSignedIn {
            readNote = String(localized: "Sign in (Settings → Banks) to get a read.")
        } catch {
            readNote = String(localized: "Could not load a read right now. Tap to try again.")
        }
    }

    // MARK: Stats and About

    @ViewBuilder func statsSections(_ f: Portfolio.Fundamentals?) -> some View {
        if loading && f == nil {
            Section { Text("Loading market data…").font(.jade(size: 12)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity) }
        } else if let f, f.hasStats {
            Section {
                let cells = StockDetail.stats(f, currency: f.currency ?? "")
                if cells.contains(where: { !$0.wide }) {
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                        ForEach(cells.filter { !$0.wide }, id: \.label) { statCell($0) }
                    }
                    .padding(.vertical, 4)
                }
                ForEach(cells.filter(\.wide), id: \.label) { statCell($0) }
            } header: { Text("Key stats") } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if let at = f.staleAsOf { Text("Company figures from \(DayText.short(String(at.prefix(10)))). They update when our data provider allows.").foregroundStyle(Jade.warn) }
                    if let via = f.viaSymbol {
                        Text("Company figures are from the \(via) listing, reported in \(f.currency ?? "USD"). The price and chart above are your own listing.")
                    }
                }
            }
            if let d = f.description, !d.isEmpty {
                Section("About") { Text(StockDetail.clampDesc(d)).font(.jade(size: 12.5)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true) }
            }
        } else {
            Section {
                // no record at all means the server could not ask right now, and it asks again next time: not the same as "not published"
                Text(f == nil ? String(localized: "Key stats aren’t available right now. The price chart above is live. Open this again later.")
                     : f?.isFundLike == true
                     ? String(localized: "Fundamentals aren’t published for funds and ETFs, but the price chart above is live.")
                     : String(localized: "Our data provider doesn’t publish per-share fundamentals for this listing, which is common outside US exchanges. The price chart above is live."))
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
        }
    }

    func statCell(_ c: StockDetail.Stat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(c.label).font(.jade(size: 11)).foregroundStyle(Jade.ink3)
            // the provider's sector is SHOUTED ("TECHNOLOGY"); the chip's label form reads better
            Text(c.label == StockDetail.sectorLabel ? Portfolio.secLabel(c.value) : c.value).font(.jade(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
            if !c.sub.isEmpty { Text(c.label == StockDetail.sectorLabel ? Portfolio.secLabel(c.sub) : c.sub).font(.jade(size: 11)).foregroundStyle(Jade.ink2) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    @ViewBuilder func actions(_ hold: Holding?) -> some View {
        Section {
            if let hold, let onEditHolding {
                Button { onEditHolding(hold) } label: { Label("Edit holding", systemImage: "pencil") }
            }
            if !watch.contains(where: { $0.key == sym }) {
                Button {
                    let name = market.fund[sym]?.name ?? ""
                    _ = write { try $0.savingWatch(symbol: sym, name: name, note: "")?.db ?? $0 }
                    load()
                } label: { Label("Add to watchlist", systemImage: "plus") }
            } else {
                Label("On your watchlist", systemImage: "checkmark").foregroundStyle(Jade.ink2)
            }
        } footer: {
            Text("Prices and fundamentals may be delayed and are for information only, not investment advice.")
        }
    }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        holdings = db.holdings; watch = db.watchlist
        PriceAlerts.shared.reload()
        if let c = db.profile?.currency, !c.isEmpty { currency = c }
    }
}

// MARK: - Search

/// "apple" → AAPL, "vwce" → VWCE.DE. Debounced; results cached for the session. What is typed goes
/// to the data provider through the `market` function and is never stored (Max, as all market data).
/// The owner drives it with `.task(id: query) { await search.run(query, bank:) }` on a view that is
/// always there (a List row group that starts empty never runs its task).
@MainActor @Observable
final class SymbolSearchModel {
    var hits: [MarketAPI.SearchHit] = []
    var searching = false
    var note: String?
    private var market: MarketCache { MarketCache.shared }

    func run(_ raw: String, bank: BankModel) async {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        note = nil
        guard !q.isEmpty else { hits = []; return }
        if let c = market.searches[q.lowercased()] { hits = c; if c.isEmpty { note = String(localized: "No matches for “\(q)”.") }; return }
        try? await Task.sleep(for: .milliseconds(350))   // let the typing settle
        guard !Task.isCancelled else { return }
        searching = true
        defer { searching = false }
        do {
            #if DEBUG
            let r = MarketDemo.on ? MarketDemo.search(q) : try await MarketAPI(client: bank.client).search(q)
            #else
            let r = try await MarketAPI(client: bank.client).search(q)
            #endif
            guard !Task.isCancelled else { return }
            market.searches[q.lowercased()] = r
            hits = r
            if r.isEmpty { note = String(localized: "No matches for “\(q)”. Try the company name or the ticker.") }
        } catch is CancellationError {
        } catch CloudError.gate {
            hits = []; note = String(localized: "Search is part of Max. You can still type the symbol.")
        } catch CloudError.notSignedIn {
            hits = []; note = String(localized: "Sign in (Settings → Banks) to search.")
        } catch {
            guard !Task.isCancelled else { return }
            hits = []; note = String(localized: "Search isn’t available right now. You can still type the symbol.")
        }
    }
}

/// The result rows of a `SymbolSearchModel`.
struct SymbolSearchRows: View {
    let search: SymbolSearchModel
    let onPick: (MarketAPI.SearchHit) -> Void
    /// Watchlist: a one-tap add on each result, and a tick on what is already there.
    var added: Set<String> = []
    var onAdd: ((MarketAPI.SearchHit) -> Void)? = nil

    var body: some View {
        if search.searching && search.hits.isEmpty { HStack(spacing: 8) { ProgressView(); Text("Searching…").foregroundStyle(Jade.ink3) }.font(.jade(size: 13)) }
        if let note = search.note { Text(note).font(.jade(size: 12.5)).foregroundStyle(Jade.ink3) }
        ForEach(search.hits) { h in
            HStack(spacing: 12) {
                Button { onPick(h) } label: { SearchHitRow(hit: h) }.buttonStyle(.plain)
                if let onAdd {
                    if added.contains(h.symbol.uppercased()) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Jade.ink3)
                            .accessibilityLabel(Text("On your watchlist"))
                    } else {
                        Button { onAdd(h) } label: { Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Jade.accent) }
                            .buttonStyle(.borderless).accessibilityLabel(Text("Add to watchlist"))
                    }
                }
            }
        }
    }
}

struct SearchHitRow: View {
    let hit: MarketAPI.SearchHit
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.name).font(.jade(size: 14)).foregroundStyle(Jade.ink).lineLimit(1)
                Text([hit.type == "Common Stock" ? String(localized: "Stock") : hit.type == "American Depositary Receipt" ? "ADR" : hit.type, hit.exchange, hit.currency]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.jade(size: 11.5)).foregroundStyle(Jade.ink3)
            }
            Spacer(minLength: 6)
            Text(hit.symbol).font(.jade(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(Jade.warn)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Discover

/// G6 — `discoverHtml` + `runDiscover` + `addDiscoverToWatch`: related instruments for your own
/// research, two pros and two cons each. Only the watchlist's symbols and names are sent.
struct DiscoverSection: View {
    let items: [WatchItem]
    let bank: BankModel
    let onOpen: (String) -> Void
    let onAdd: (DiscoverItem) -> Void
    /// D-legal-5: owned by the screen (a Section cannot present a sheet itself).
    let consent: ConsentAsker
    @State private var running = false
    @State private var note: String?
    private var market: MarketCache { MarketCache.shared }

    var body: some View {
        Section {
            if running {
                HStack(spacing: 8) { ProgressView(); Text("Finding related instruments...") }
                    .font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity)
            } else if let list = market.discover, !list.isEmpty {
                ForEach(list) { d in card(d) }
                Button { Task { await run() } } label: { HStack(spacing: 6) { Image(systemName: "arrow.clockwise"); Text("Refresh ideas") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).font(.jade(size: 14, weight: .semibold))
            } else {
                Button { Task { await run() } } label: { HStack(spacing: 6) { Image(systemName: "sparkles"); Text("Find ideas like my watchlist") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).font(.jade(size: 14, weight: .semibold))
            }
        } header: { Text("Discover") } footer: {
            VStack(spacing: 6) {
                if let note { Text(note).foregroundStyle(Jade.warn) }
                Text(market.discover?.isEmpty == false
                     ? String(localized: "Discovery is information, not a recommendation. These relate to what you already track; any decision is your own, at your own risk. Tap one to chart it and read the numbers, or add it to your watchlist to keep an eye on it.")
                     : String(localized: "\(Brand.name) suggests instruments related to your watchlist, with pros and cons, for your own research."))
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }

    func card(_ d: DiscoverItem) -> some View {
        let on = items.contains { $0.key == d.symbol }   // the live list, so it flips on add
        return VStack(alignment: .leading, spacing: 8) {
            Button { onOpen(d.symbol) } label: {
                HStack(spacing: 9) {
                    Text(tickerBadge(d.symbol)).font(.jade(size: 10.5, weight: .bold)).foregroundStyle(Jade.warn)
                        .frame(width: 44, height: 34).background(Jade.warn.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.name.isEmpty ? d.symbol : d.name).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(1)
                        if !d.category.isEmpty { Text(d.category).font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !d.why.isEmpty { Text(d.why).font(.jade(size: 12.5)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true) }
            VStack(alignment: .leading, spacing: 3) {
                ForEach(d.pros, id: \.self) { Text("+ " + $0).foregroundStyle(Jade.positive) }
                ForEach(d.cons, id: \.self) { Text("– " + $0).foregroundStyle(Jade.negative) }
            }
            .font(.jade(size: 12))
            HStack {
                Spacer()
                if on {
                    Label("On your watchlist", systemImage: "checkmark").font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink2)
                } else {
                    Button { onAdd(d) } label: { Label("Add to watchlist", systemImage: "plus") }
                        .buttonStyle(.bordered).font(.jade(size: 12, weight: .semibold))
                }
            }
        }
        .padding(.vertical, 4)
    }

    func run() async {
        guard !running, !items.isEmpty else { return }
        running = true; note = nil
        defer { running = false }
        do {
            #if DEBUG
            if MarketDemo.on { try? await Task.sleep(for: .seconds(1)); market.discover = MarketDemo.discover(items); return }
            #endif
            guard await consent.ensure(.invest) else { note = AiConsent.Path.invest.notNow; return }   // D-legal-5
            market.discover = try await MarketAPI(client: bank.client).discover(items)
        } catch CloudError.gate(let g) {
            note = g.reason == "upgrade" ? String(localized: "Discover is part of Max.")
                : String(localized: "You have used this month's discovery. It resets on \(g.resets.flatMap(CalendarDay.init(iso:)).map(shortDay) ?? "—").")
        } catch CloudError.notSignedIn {
            note = String(localized: "Sign in (Settings → Banks) to use Discover.")
        } catch {
            note = String(localized: "Could not load discovery right now. Try again in a moment.")
        }
    }
}

// MARK: - The basics

/// `learnRow` / `openLearnList` / `openLearn`: static explainers, offline, nothing leaves the phone.
struct LearnRow: View {
    var body: some View {
        NavigationLink { LearnList() } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The basics").font(.jade(size: 15)).foregroundStyle(Jade.ink)
                    Text("Plain answers to the obvious questions").font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                }
            } icon: { Image(systemName: "book") }
        }
    }
}

struct LearnList: View {
    var body: some View {
        List {
            Group {
                Section {
                    ForEach(Learn.topics) { t in
                        NavigationLink(t.title) { LearnTopicView(topic: t) }.font(.jade(size: 15))
                    }
                } footer: { Text(Learn.blurb) }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("The basics")
    }
}

struct LearnTopicView: View {
    let topic: Learn.Topic
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(topic.body, id: \.self) { Text($0).font(.jade(size: 15)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true) }
                Text(Learn.foot).font(.jade(size: 12)).foregroundStyle(Jade.ink3).padding(.top, 4)
            }
            .padding(20)
        }
        .background(Jade.bg)
        .navigationTitle(topic.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#if DEBUG
/// Simulator-only (`-JadeMarketDemo YES`), like the web's demo shim: canned search hits, reads and
/// Discover cards so the screens can be looked at without a Max account. Never in a release build.
enum MarketDemo {
    static var on: Bool { UserDefaults.standard.bool(forKey: "JadeMarketDemo") }
    static let book: [MarketAPI.SearchHit] = [
        .init(symbol: "AAPL", name: "Apple Inc.", exchange: "NASDAQ", type: "Common Stock", currency: "USD"),
        .init(symbol: "APC.DE", name: "Apple Inc.", exchange: "XETR", type: "Common Stock", currency: "EUR"),
        .init(symbol: "MSFT", name: "Microsoft Corporation", exchange: "NASDAQ", type: "Common Stock", currency: "USD"),
        .init(symbol: "VWCE.DE", name: "Vanguard FTSE All-World UCITS ETF (USD) Accumulating", exchange: "XETR", type: "ETF", currency: "EUR"),
        .init(symbol: "IWDA.AS", name: "iShares Core MSCI World UCITS ETF USD (Acc)", exchange: "Euronext", type: "ETF", currency: "EUR"),
        .init(symbol: "SAP.DE", name: "SAP SE", exchange: "XETR", type: "Common Stock", currency: "EUR"),
        .init(symbol: "ASML.AS", name: "ASML Holding N.V.", exchange: "Euronext", type: "Common Stock", currency: "EUR"),
    ]
    static func search(_ q: String) -> [MarketAPI.SearchHit] {
        let l = q.lowercased()
        return book.filter { $0.name.lowercased().contains(l) || $0.symbol.lowercased().hasPrefix(l) }
    }
    static func read(_ sym: String) -> StockDetail.Read {
        .init(moved: String(localized: "\(sym) is up about 4% over the past month, most of it in two sessions. No headlines were supplied, so there is no cause to point to."),
              read: String(localized: "Demo text: a P/E around 31 means the price is about 31 years of current earnings, above the high-teens typical for its sector."))
    }
    static func discover(_ w: [WatchItem]) -> [DiscoverItem] {
        [.init(symbol: "VUAA", name: "Vanguard S&P 500 UCITS ETF", category: "Broad US ETF",
               why: String(localized: "Holds most of the large US companies already on your list in one fund."),
               pros: [String(localized: "Very low yearly fee"), String(localized: "Hundreds of companies at once")], cons: [String(localized: "Only US companies"), String(localized: "Heavy in a few tech names")]),
         .init(symbol: "SAP.DE", name: "SAP SE", category: "European software",
               why: String(localized: "A large European software company, a counterpart to the US names you watch."),
               pros: [String(localized: "Steady business software sales"), String(localized: "Listed in euros")], cons: [String(localized: "Priced well above its history"), String(localized: "One company, one risk")])]
            .filter { d in !w.contains { $0.key == d.symbol } }
    }
}
#endif
