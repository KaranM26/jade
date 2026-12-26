import SwiftUI
import Charts
import JadeCore

/// G3 — the Portfolio tab (`renderPortfolio`), its charts (`portfolioLineHtml`, `returnBarsHtml`,
/// `divCardHtml`, `sparkCell`) and the holding sheet (`openHoldingModal`, `holdSinceHtml`). The
/// figures live in `JadeCore/Portfolio.swift`. Portfolio is Plus: on Free the tab never shows.

extension CalendarDay {
    /// Local midnight of this day, for a chart axis or a date picker — never stored.
    var localDate: Date { Calendar.current.date(from: DateComponents(year: year, month: month, day: day)) ?? Date() }
}

// The web's `INVCUR` ("$" for every holding) is gone: figures per holding are in the listing's currency,
// totals in the base currency (`Invest`, in JadeCore).
func signedPct(_ v: Double) -> String { (v >= 0 ? "+" : "−") + Money.num(abs(v), 1) + "%" }

/// "Prices as of 16:40" today, "Prices as of Oct 21" before: the OLDEST stamp among the quotes shown.
/// nil when none carries one (a stored `current_price` has no time, and none is invented).
func pricesAsOf(_ qs: [Quote]) -> String? {
    guard let o = Quote.oldestAsOf(qs) else { return nil }
    let when = o.hasTime && Calendar.current.isDateInToday(o.date) ? o.date.formatted(date: .omitted, time: .shortened)
                                                                 : shortDay(CalendarDay.today(o.date))
    return String(localized: "Prices as of \(when)")
}

/// `MARKET_SERIES` / `MARKET_FUND`: market data cached for the session, in memory only, as on
/// the web. Live data is Max (`marketEnabled()`); a gate from the server stops asking until relaunch.
@MainActor @Observable
final class MarketCache {
    static let shared = MarketCache()
    var series: [String: [Portfolio.Close]] = [:]
    var fund: [String: Portfolio.Fundamentals] = [:]
    /// `WATCH_QUOTES`: the watchlist's last live quotes (price and day change), never stored.
    var quotes: [String: Quote] = [:]
    /// `MARKET_READ` / `MARKET_NEWS` / `MARKET_DISCOVER`: Jade's reads, the headlines behind them
    /// and the last Discover list — all for this session only.
    var reads: [String: StockDetail.Read] = [:]
    var news: [String: [StockDetail.Headline]] = [:]
    var discover: [DiscoverItem]?
    /// Search results by the lower-cased query, so retyping costs nothing (never stored).
    var searches: [String: [MarketAPI.SearchHit]] = [:]
    private(set) var gated = false
    private var asking = Set<String>()

    static var enabled: Bool { Modules.phoneTier == "max" }

    /// A symbol's currency from what this session knows (quote, market record), else `stored` (a trusted listing marker), else the ticker.
    func cur(_ symbol: String, stored: String? = nil) -> Invest.Cur {
        let k = symbol.uppercased()
        return Invest.currency(symbol: k, fund: Self.enabled ? fund[k] : nil, quote: quotes[k], stored: stored)
    }
    func cur(_ h: Holding) -> Invest.Cur { cur(h.symbol, stored: h.listingCurrency) }
    /// The user's profile currency, kept fresh by `PriceAlerts.reload()`: a shared symbol ("$", "kr") away from it is shown as the code.
    var base: String?
    func money(_ v: Double, _ c: Invest.Cur, digits: Int = 2) -> String { Invest.money(v, c, digits: digits, base: base) }
    func signed(_ v: Double, _ c: Invest.Cur, digits: Int = 2) -> String { Invest.signed(v, c, digits: digits, base: base) }
    func axis(_ v: Double, _ c: Invest.Cur) -> String { Invest.axis(v, c, base: base) }
    /// The context every base-currency total reads.
    func ctx(base: String?, live: [String: Double]?) -> Invest.Ctx {
        Invest.Ctx(base: base, live: live, fund: Self.enabled ? fund : [:], quotes: quotes)
    }

    /// `ensureMarketHistory` + `ensureMarketFundamentals`: only symbols not yet settled. A failed
    /// call leaves them unmarked so a later visit retries; a symbol the server omitted stays unmarked too (retried).
    private var inPounds = Set<String>()
    func ensure(_ symbols: [String], api: MarketAPI, prices: [String: Double] = [:]) async {
        guard Self.enabled, !gated else { return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "JadeMarketDemo") { demo(symbols, prices: prices); return }
        #endif
        let wantS = MarketAPI.symbols(symbols).filter { series[$0] == nil && !asking.contains("s" + $0) }
        let wantF = MarketAPI.symbols(symbols).filter { fund[$0] == nil && !asking.contains("f" + $0) }
        wantS.forEach { asking.insert("s" + $0) }; wantF.forEach { asking.insert("f" + $0) }
        defer { wantS.forEach { asking.remove("s" + $0) }; wantF.forEach { asking.remove("f" + $0) } }
        do {
            if !wantS.isEmpty { for (k, v) in try await api.history(wantS) { series[k] = v } }
            if !wantF.isEmpty { for (k, v) in try await api.fundamentals(wantF) { fund[k] = v } }
        } catch CloudError.gate { gated = true } catch {}
        // a pence listing's closes are pence: put them in pounds once, whichever of the two arrived first
        for k in MarketAPI.symbols(symbols) where fund[k]?.pence == true && !inPounds.contains(k) {
            if let s = series[k] { series[k] = Invest.pounds(s); inPounds.insert(k) }
        }
    }

    #if DEBUG
    /// Simulator-only (`-JadeMarketDemo YES`): canned history and sectors, like the web's demo
    /// mode, so the charts can be looked at without a Max account. Never in a release build.
    func demo(_ symbols: [String], prices: [String: Double]) {
        let today = CalendarDay.today()
        let sectors = ["Technology", "Health Care", "Financial Services", "Energy", "Consumer Cyclical"]
        for (i, s) in MarketAPI.symbols(symbols).enumerated() where series[s] == nil {
            let seed = Double(s.unicodeScalars.reduce(0) { $0 + Int($1.value) })
            let shape = { (d: Int) in 0.86 + 0.0016 * Double(d) + 0.03 * sin(Double(d) / 7 + seed) }
            let scale = (prices[s] ?? 100) / shape(89)   // the last close is the holding's own price
            series[s] = (0..<90).map { d in Portfolio.Close(d: CalendarDay(serial: today.serial - 89 + d).iso, c: scale * shape(d)) }
            if ["VWCE", "VOO", "SPY", "QQQ", "IWDA"].contains(s) { fund[s] = .init(type: "etf"); continue }
            var f = Portfolio.Fundamentals(type: "equity", sector: sectors[i % sectors.count])
            f.eps = 6.42; f.pe = 31.27; f.peg = 2.1; f.marketCap = 3.1e12; f.divYield = 0.0045; f.profitMargin = 0.2531
            f.beta = 1.24; f.pb = 47.3; f.wk52lo = scale * 0.8; f.wk52hi = scale * 1.05; f.industry = "Consumer Electronics"; f.currency = "USD"
            f.description = "Demo text standing in for the provider's company description, which arrives cut at about six hundred characters."
            fund[s] = f
        }
    }
    #endif
}

struct PortfolioScreen: View {
    let revision: Int
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var holdings: [Holding] = []
    @State private var baseCurrency: String?
    /// The ECB map if this run already holds it (it is fetched only when a foreign transaction needs it), else nil: the static table.
    @State private var live: [String: Double]?
    @State private var editing: HoldingTarget?
    @State private var divOpen = true
    @State private var refreshing = false
    @State private var note: String?
    private var market: MarketCache { MarketCache.shared }
    private var api: MarketAPI { MarketAPI(client: bank.client) }
    private var today: CalendarDay { .today() }

    /// One sheet slot: the stock sheet or the holding form. Swapping the item swaps the sheet, so
    /// "Edit holding" inside the stock sheet hands over to the form.
    struct HoldingTarget: Identifiable {
        let holding: Holding?
        var detail: String? = nil
        var read = false
        var id: String { detail.map { "d:" + $0 } ?? holding?.id ?? "new" }
    }

    var body: some View {
        let x = market.ctx(base: baseCurrency, live: live), tot = Invest.totals(holdings, x)
        List {
            GroupHeaderRow()
            Group {
                Section { hero(tot, x) }
                PriceTargetCards(scope: holdings.map(\.key), write: write) { sym in
                    editing = HoldingTarget(holding: holdings.first { $0.key == sym }, detail: sym, read: true)
                }
                if MarketCache.enabled, let ser = Portfolio.series(holdings, history: market.series, today: today, ctx: x) {
                    Section { valueLine(ser, cost: tot.cost, x) }
                }
                if let bars = Portfolio.returnBars(holdings, ctx: x) { Section { returnBars(bars) } }
                // G5: the local cards that replaced Portfolio Pulse — Plus, nothing leaves the phone
                if let c = Pulse.concentration(holdings, fund: MarketCache.enabled ? market.fund : [:], ctx: x) { Section { concentration(c, x.baseCur) } }
                if let c = Pulse.currencies(holdings, base: baseCurrency, fund: MarketCache.enabled ? market.fund : [:], quotes: market.quotes, live: live) { Section { currencies(c, x.baseCur) } }
                if MarketCache.enabled, holdings.count >= 2 {
                    let sp = Portfolio.sectorSplit(holdings, fund: market.fund, ctx: x)
                    if !sp.buckets.isEmpty { Section { diversification(sp, x) } }
                }
                Section {
                    if holdings.isEmpty {
                        Text("No holdings yet. Add what you own, or ask \(Brand.name) to add them for you.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                    ForEach(holdings) { h in
                        Button { editing = HoldingTarget(holding: h, detail: h.key) } label: { row(h) }.buttonStyle(.plain)
                    }
                    Button { editing = HoldingTarget(holding: nil) } label: { Label("Add holding", systemImage: "plus") }
                } header: {
                    HStack {
                        Text("Holdings")
                        Spacer()
                        // live prices are Max; with no paywall on the phone yet, Free and Plus don't see the button
                        if MarketCache.enabled, !holdings.isEmpty {
                            Button(refreshing ? String(localized: "Updating…") : String(localized: "Refresh prices")) { Task { await refresh() } }
                                .font(.jade(size: 12, weight: .semibold)).disabled(refreshing).textCase(nil)
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let note { Text(note).foregroundStyle(Jade.warn) }
                        Text("Tap a holding for its chart, key stats and \(Brand.name)’s read, or to edit it. \(Brand.name) tracks and explains, it does not advise.")
                    }
                }
                Section { LearnRow() }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Portfolio")
        .task(id: revision) { load(); live = await FXRates.shared.current(); await market.ensure(holdings.map(\.symbol), api: api, prices: prices); backfillListing() }
        .sheet(item: $editing) { t in
            NavigationStack {
                if let sym = t.detail {
                    StockDetailSheet(symbol: sym, bank: bank, write: write, onEditHolding: { h in editing = HoldingTarget(holding: h) },
                                     autoRead: t.read, onClose: { editing = nil })
                } else {
                HoldingForm(holding: t.holding, holdings: holdings, today: today, bank: bank, onSave: { draft in
                    await save(id: t.holding?.id, draft)
                }, onDelete: { id in
                    editing = nil
                    _ = write { try $0.deletingHoldings(ids: [id]).db }
                    load()
                }, onCancel: { editing = nil })
                }
            }
            .presentationDetents([.large])
        }
    }

    // MARK: Hero

    func hero(_ t: Invest.BaseTotals, _ x: Invest.Ctx) -> some View {
        let up = t.pl >= 0, b = x.baseCur
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("PORTFOLIO VALUE").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                if !holdings.isEmpty {
                    Text(signedPct(t.plp)).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.onAccent)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(up ? Jade.positive : Jade.negative, in: Capsule())
                }
            }
            Text(Invest.money(t.val, b, digits: 0)).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
            Text(holdings.isEmpty ? String(localized: "add your first holding below") : holdings.count == 1 ? String(localized: "tracking 1 holding") : String(localized: "tracking \(holdings.count) holdings"))
                .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            if !holdings.isEmpty {
                StatStrip(cells: [StatCell(label: String(localized: "Invested"), value: Invest.money(t.cost, b, digits: 0)),
                                  StatCell(label: String(localized: "Value"), value: Invest.money(t.val, b, digits: 0)),
                                  StatCell(label: "P / L", value: Invest.signed(t.pl, b, digits: 0), tint: up ? Jade.positive : Jade.negative),
                                  StatCell(label: String(localized: "Holdings"), value: "\(holdings.count)")]).padding(.top, 8)
                if let n = Invest.mixedFootnote(t, base: x.base) { Text(n).font(.jade(size: 11)).foregroundStyle(Jade.ink3).fixedSize(horizontal: false, vertical: true) }
                if let n = Invest.excludedLine(t) { Text(n).font(.jade(size: 11)).foregroundStyle(Jade.warn).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    // MARK: Value over time

    func valueLine(_ s: (dates: [String], vals: [Double]), cost: Double, _ x: Invest.Ctx) -> some View {
        let now = s.vals.last!, pl = now - cost, up = now >= cost, b = x.baseCur
        let col = up ? Jade.positive : Jade.negative
        let pts = zip(s.dates, s.vals).compactMap { d, v in CalendarDay(iso: d).map { (date: $0.localDate, v: v) } }
        // Chart.js scales to the data and the cost line; an AreaMark alone would pull the axis to zero
        let lo0 = min(s.vals.min()!, cost), hi0 = max(s.vals.max()!, cost), pad = max(1, (hi0 - lo0) * 0.08)
        let lo = lo0 - pad, hi = hi0 + pad
        return VStack(alignment: .leading, spacing: 8) {
            Text("Value over time").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            Text("\(pl >= 0 ? "Up" : "Down") \(Invest.money(abs(pl), b, digits: 0)) on what you paid.")
                .font(.jade(size: 13, weight: .semibold)).foregroundStyle(col)
            // only quotes whose price IS the holding's shown price; a stored price has no time to show
            if let a = pricesAsOf(holdings.compactMap { h in market.quotes[h.key].flatMap { $0.price == h.currentPrice ? $0 : nil } }) {
                Text(a).font(.jade(size: 11)).foregroundStyle(Jade.ink3)
            }
            Chart {
                ForEach(pts, id: \.date) { p in
                    AreaMark(x: .value(String(localized: "Day"), p.date), yStart: .value(String(localized: "Floor"), lo), yEnd: .value(String(localized: "Value"), p.v)).foregroundStyle(col.opacity(0.13)).interpolationMethod(.catmullRom)
                    LineMark(x: .value(String(localized: "Day"), p.date), y: .value(String(localized: "Value"), p.v)).foregroundStyle(col).interpolationMethod(.catmullRom)
                }
                RuleMark(y: .value(String(localized: "What you paid"), cost)).foregroundStyle(Jade.ink3).lineStyle(StrokeStyle(lineWidth: 1.4, dash: [4, 4]))
            }
            .chartYScale(domain: lo...hi)
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 5)) { v in
                AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(Invest.axis(d, b)) } }
            } }
            .frame(height: 150)
            .drawOn()
            .accessibilityLabel("Portfolio value over the last 90 days, now \(Invest.money(now, b, digits: 0)) against \(Invest.money(cost, b, digits: 0)) paid")
            Label { Text("What you paid: \(Invest.money(cost, b, digits: 0))") } icon: {
                Rectangle().fill(Jade.ink3).frame(width: 12, height: 1.5)
            }.font(.jade(size: 11)).foregroundStyle(Jade.ink2)
            Text("Last 90 days, valuing the holdings you have today. Not a record of past trades.")
                .font(.jade(size: 11)).foregroundStyle(Jade.ink3)
        }
        .padding(.vertical, 6)
    }

    // MARK: Return by holding

    func returnBars(_ b: Portfolio.Bars) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Return by holding").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            Text(PortfolioCopy.barsVerdict(b)).font(.jade(size: 13, weight: .semibold))
                .foregroundStyle(b.best.plp >= 0 ? Jade.positive : Jade.negative)
            VStack(spacing: 7) {
                ForEach(b.rows) { r in
                    HStack(spacing: 8) {
                        Text(r.symbol).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink).frame(width: 58, alignment: .leading).lineLimit(1)
                        GeometryReader { g in
                            let w = g.size.width / 100
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Jade.hairline).frame(width: 1).offset(x: b.zero * w)
                                RoundedRectangle(cornerRadius: 3).fill(r.plp >= 0 ? Jade.positive : Jade.negative)
                                    .frame(width: max(1, r.width * w), height: 10).offset(x: r.left * w)
                                Rectangle().fill(Jade.ink3).frame(width: 1.5, height: 16).offset(x: b.ref * w)
                            }
                            .frame(height: 16)
                        }
                        .frame(height: 16)
                        Text(PortfolioCopy.pct(r.plp)).font(.jade(size: 12, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(r.plp >= 0 ? Jade.positive : Jade.negative).frame(width: 66, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(r.symbol) \(PortfolioCopy.pct(r.plp))")
                }
            }
            Label { Text(PortfolioCopy.barsRef(b.total)) } icon: { Rectangle().fill(Jade.ink3).frame(width: 1.5, height: 11) }
                .font(.jade(size: 11)).foregroundStyle(Jade.ink2)
        }
        .padding(.vertical, 6)
    }

    // MARK: Concentration and currency (G5)

    func shareBar(_ label: String, _ pct: Double, _ value: Double, _ col: Color, _ b: Invest.Cur) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink).frame(width: 58, alignment: .leading).lineLimit(1)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(Jade.hairline).frame(height: 10)
                    RoundedRectangle(cornerRadius: 3).fill(col).frame(width: max(1, g.size.width * pct / 100), height: 10)
                }
                .frame(height: 16)
            }
            .frame(height: 16)
            Text("\(Money.num(pct, 0))%").font(.jade(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink).frame(width: 40, alignment: .trailing)
            Text(Invest.money(value, b, digits: 0)).font(.jade(size: 11)).monospacedDigit().foregroundStyle(Jade.ink3).frame(width: 62, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Money.num(pct, 0)) percent")
    }

    func concentration(_ c: Pulse.Concentration, _ b: Invest.Cur) -> some View {
        let shown = Array(c.shares.prefix(5)), rest = c.shares.dropFirst(5)
        return VStack(alignment: .leading, spacing: 8) {
            Text("How concentrated").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            Text(PulseCopy.concentrationHeadline(c)).font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.ink)
            VStack(spacing: 7) {
                ForEach(shown) { s in shareBar(s.symbol, s.pct, s.value, s.fund == true ? Jade.categoryColors["other"]! : Jade.accent, b) }
                if !rest.isEmpty {
                    shareBar("\(rest.count) more", rest.reduce(0) { $0 + $1.pct }, rest.reduce(0) { $0 + $1.value }, Jade.ink3, b)
                }
            }
            Text(PulseCopy.concentrationBody(c)).font(.jade(size: 12)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            Text(PulseCopy.footnote).font(.jade(size: 11)).foregroundStyle(Jade.ink3)
        }
        .padding(.vertical, 6)
    }

    func currencies(_ c: Pulse.Currencies, _ b: Invest.Cur) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Which currencies").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            Text(PulseCopy.currencyHeadline(c)).font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 7) {
                ForEach(c.slices) { s in shareBar(s.code, s.pct, s.value, s.code == c.base ? Jade.accent : Jade.categoryColors["travel"]!, b) }
            }
            if let b = PulseCopy.currencyBody(c) {
                Text(b).font(.jade(size: 12)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let f = PulseCopy.currencyFootnote(c) {
                Text(f).font(.jade(size: 11)).foregroundStyle(Jade.ink3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Diversification

    static func color(_ s: Portfolio.Bucket.Slot) -> Color {
        switch s {
        case .sector(let i): return [Jade.categoryColors["travel"]!, Jade.categoryColors["gambling"]!, Jade.categoryColors["subscriptions"]!,
                                     Jade.categoryColors["groceries"]!, Jade.categoryColors["fitness"]!, Jade.categoryColors["eating_out"]!,
                                     Jade.categoryColors["gaming"]!, Jade.categoryColors["shopping"]!][min(8, max(1, i)) - 1]
        case .etf: return Jade.categoryColors["other"]!
        case .unclassified: return Jade.dyn(light: 0xB3BFCE, dark: 0x4B4E57)
        }
    }

    func diversification(_ sp: Portfolio.Split, _ x: Invest.Ctx) -> some View {
        let top = sp.buckets[0], bc = x.baseCur
        return VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { divOpen.toggle() } } label: {
                HStack {
                    Text("Diversification").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text("· \(top.label) \(Money.num(top.pct, 0))%").font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                    Spacer()
                    Image(systemName: "chevron.down").rotationEffect(.degrees(divOpen ? 180 : 0)).foregroundStyle(Jade.ink3)
                }
            }
            .buttonStyle(.plain)
            if divOpen {
                HStack(alignment: .center, spacing: 14) {
                    Chart(Array(sp.buckets.enumerated()), id: \.offset) { _, b in
                        SectorMark(angle: .value(String(localized: "Value"), b.value), innerRadius: .ratio(0.62), angularInset: 1)
                            .cornerRadius(4).foregroundStyle(Self.color(b.slot))
                    }
                    .frame(width: 110, height: 110)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(sp.buckets.enumerated()), id: \.offset) { _, b in
                            HStack(spacing: 6) {
                                Circle().fill(Self.color(b.slot)).frame(width: 8, height: 8)
                                Text(b.label).font(.jade(size: 12)).foregroundStyle(Jade.ink).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(Money.num(b.pct, 0))%").font(.jade(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
                                Text("· \(Invest.money(b.value, bc, digits: 0))").font(.jade(size: 11)).monospacedDigit().foregroundStyle(Jade.ink3)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if sp.classified < sp.n {
                    Text("Sector known for \(sp.classified) of \(sp.n) holdings so far.").font(.jade(size: 11)).foregroundStyle(Jade.ink3)
                }
                Text("By value. ETFs are grouped together (funds already spread across sectors).").font(.jade(size: 11)).foregroundStyle(Jade.ink3)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Rows

    func row(_ h: Holding) -> some View {
        let c = Portfolio.calc(h), up = c.pl >= 0, cu = market.cur(h)
        let held = Portfolio.daysHeld(h, today: today).map { " · held \(Portfolio.heldLabel($0))" } ?? ""
        let spark = MarketCache.enabled ? market.series[h.key] : nil
        return HStack(spacing: 10) {
            Text(tickerBadge(h.symbol)).font(.jade(size: 10.5, weight: .bold)).foregroundStyle(Jade.accent)
                .frame(width: 44, height: 34).background(Jade.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(h.name.isEmpty ? h.symbol : h.name).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(1)
                PriceTargetMarker(symbol: h.key)
                Text("\(JSNumber.string(h.qty)) × \(market.money(h.currentPrice, cu)) · paid \(market.money(h.buyPrice, cu))\(held)")
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let s = spark, let upS = Portfolio.sparkUp(s) {
                Chart(Array(s.enumerated()), id: \.offset) { i, p in
                    LineMark(x: .value("i", i), y: .value("c", p.c)).interpolationMethod(.catmullRom)
                        .foregroundStyle(upS ? Jade.positive : Jade.negative).lineStyle(StrokeStyle(lineWidth: 1.6))
                }
                .chartXAxis(.hidden).chartYAxis(.hidden).chartYScale(domain: .automatic(includesZero: false))
                .frame(width: 54, height: 26).accessibilityHidden(true)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(market.money(c.val, cu)).font(.jade(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
                Text("\(market.signed(c.pl, cu)) (\(signedPct(c.plp)))")
                    .font(.jade(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(up ? Jade.positive : Jade.negative)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: Actions

    private var prices: [String: Double] { Dictionary(holdings.map { ($0.key, $0.currentPrice) }, uniquingKeysWith: { a, _ in a }) }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        holdings = db.holdings
        baseCurrency = db.profile?.currency
        PriceAlerts.shared.reload()
    }

    /// A holding whose listing currency the market record has now told us gets it written once (`currency_src: "listing"`); no write when nothing is new.
    func backfillListing() {
        let b = Invest.backfill(holdings: holdings, fund: MarketCache.enabled ? market.fund : [:])
        guard !b.isEmpty else { return }
        _ = write { try $0.settingHoldingCurrencies(b) }
        load()
    }

    /// `refreshPrices`: every holding with a quote takes it; none → say so, prices unchanged.
    func refresh() async {
        refreshing = true; note = nil
        defer { refreshing = false }
        do {
            let q = try await api.quotes(holdings.map(\.symbol))
            var n = 0
            // a currency learned from a quote or the market record is kept on the row (a guess never is)
            let learned = Dictionary(uniqueKeysWithValues: q.keys.compactMap { k in Invest.learned(symbol: k, fund: MarketCache.enabled ? market.fund[k] : nil, quote: q[k]).map { (k, $0) } })
            _ = write { db in let r = try db.settingHoldingPrices(q.mapValues(\.price), currencies: learned); n = r.updated; return r.db }
            load()
            market.quotes.merge(q) { _, new in new }   // the session keeps the whole quote, so "Prices as of" has a source
            if n == 0 { note = String(localized: "Could not fetch live prices right now. These symbols may not be covered. Your own prices are unchanged.") }
            else if n < holdings.count { note = String(localized: "Updated \(n) of \(holdings.count) prices.") }
        } catch CloudError.gate {
            note = String(localized: "Live prices are part of Max. Your own prices are unchanged.")
        } catch CloudError.notSignedIn {
            note = String(localized: "Sign in (Settings → Banks) to fetch live prices. Your own prices are unchanged.")
        } catch {
            note = String(localized: "Could not fetch live prices right now. Your own prices are unchanged.")
        }
    }

    /// `saveHolding`: a blank current price takes the latest quote on Max, else the buy price
    /// (0% until a refresh). The quote is a public ticker only; a failure never blocks the save.
    func save(id: String?, _ d: Portfolio.Draft) async {
        var cur = d.currentPrice, quote = market.quotes[d.symbol]
        if cur == nil, MarketCache.enabled, let q = try? await api.quotes([d.symbol])[d.symbol], q.price > 0 { cur = q.price; quote = q }
        let code = Invest.learned(symbol: d.symbol, fund: MarketCache.enabled ? market.fund[d.symbol] : nil, quote: quote)
        _ = write { try $0.savingHolding(id: id, d, currentPrice: cur ?? d.buyPrice, currency: code).db }
        editing = nil
        load()
        await market.ensure([d.symbol], api: api, prices: prices)
    }
}

/// `openHoldingModal` with `holdSinceHtml` above it: an existing holding shows what it has
/// done since it was bought (or added), and offers to set the real date when it has none.
struct HoldingForm: View {
    let holding: Holding?
    let holdings: [Holding]
    let today: CalendarDay
    var bank: BankModel? = nil
    let onSave: (Portfolio.Draft) async -> Void
    let onDelete: (String) -> Void
    let onCancel: () -> Void
    @State private var symbol = ""
    @State private var name = ""
    @State private var qty = ""
    @State private var buy = ""
    @State private var cur = ""
    @State private var date = Date()
    @State private var dateTouched = false
    @State private var error: String?
    @State private var saving = false
    @State private var confirmingDelete = false
    @State private var query = ""
    @State private var search = SymbolSearchModel()

    /// The typed symbol's currency, as far as this session knows it (a held symbol also has its stored listing marker).
    private var typedCur: Invest.Cur {
        let k = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        return MarketCache.shared.cur(k, stored: holding.flatMap { $0.key == k ? $0.listingCurrency : nil })
    }

    var body: some View {
        Form {
            Group {
                if let h = holding { HoldSinceSection(holding: h, today: today, cur: MarketCache.shared.cur(h)) }
                if holding == nil, let bank, MarketCache.enabled {
                    Section {
                        TextField("Search by name, e.g. Apple or All-World", text: $query).autocorrectionDisabled()
                            .task(id: query) { await search.run(query, bank: bank) }
                        SymbolSearchRows(search: search, onPick: { h in symbol = h.symbol; name = h.name; query = "" })
                    } header: { Text("Find it") }
                }
                Section {
                    LabeledContent("Symbol") {
                        TextField("VWCE", text: $symbol).multilineTextAlignment(.trailing).autocorrectionDisabled()
                            .onChange(of: symbol) { _, v in if v != v.uppercased() { symbol = v.uppercased() } }
                            #if os(iOS)
                            .textInputAutocapitalization(.characters)
                            #endif
                    }
                    LabeledContent("Name (optional)") { TextField("Vanguard FTSE All-World", text: $name).multilineTextAlignment(.trailing) }
                    LabeledContent("Quantity") { TextField("10", text: $qty).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    }
                    DatePicker("Purchase date", selection: Binding(get: { date }, set: { date = $0; dateTouched = true }), in: ...Date(), displayedComponents: .date)
                } footer: {
                    if let h = holding, !Portfolio.confirmed(h) {
                        Text("This holding has no purchase date yet, so the date shown is when it was added. Set the real one and the return figure gains a period.")
                    }
                }
                Section {
                    LabeledContent("Avg buy price (\(Invest.label(typedCur)))") { TextField("98.50", text: $buy).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    }
                    LabeledContent("Current price (\(Invest.label(typedCur)))") {
                        TextField(MarketCache.enabled ? "auto" : "112.30", text: $cur).multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                } footer: {
                    Text(MarketCache.enabled ? String(localized: "Leave blank and \(Brand.name) fills in the latest price for you.")
                                             : String(localized: "Leave blank and it starts at your buy price."))
                }
                if let error { Section { Text(error).foregroundStyle(Jade.negative) } }
                if let h = holding {
                    Section { Button("Delete", role: .destructive) { confirmingDelete = true } }
                        .confirmationDialog("Remove this holding?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                            Button("Remove", role: .destructive) { onDelete(h.id) }
                        }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(holding == nil ? String(localized: "Add holding") : String(localized: "Edit holding"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            ToolbarItem(placement: .confirmationAction) {
                Button(saving ? String(localized: "Updating…") : (holding == nil ? String(localized: "Add") : String(localized: "Save"))) {
                    let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
                    let iso = CalendarDay(year: c.year!, month: c.month!, day: c.day!).iso
                    switch Portfolio.draft(symbol: symbol, name: name, qty: qty, buyPrice: buy, currentPrice: cur, buyDate: iso, dateTouched: dateTouched, today: today) {
                    case .failure(let e): error = e.message
                    case .success(let d): error = nil; saving = true; Task { await onSave(d); saving = false }
                    }
                }
                .disabled(saving)
            }
        }
        .onAppear {
            guard let h = holding else { return }
            symbol = h.symbol; name = h.name; qty = JSNumber.string(h.qty)
            buy = JSNumber.string(h.buyPrice); cur = JSNumber.string(h.currentPrice)
            // the web's form starts at the shown date (typed or estimated), else today
            if let d = Portfolio.buyDate(h).flatMap(CalendarDay.init(iso:)) { date = d.localDate }
        }
    }
}

/// `holdSinceHtml`, shared by the holding sheet and the stock sheet.
struct HoldSinceSection: View {
    let holding: Holding
    let today: CalendarDay
    let cur: Invest.Cur

    /// `holdSinceHtml`: the heading agrees with the date under it — "added" is never "bought".
    var body: some View {
        let h = holding, c = Portfolio.calc(holding)
        let conf = Portfolio.confirmed(h), days = Portfolio.daysHeld(h, today: today), up = c.pl >= 0
        let meta = [days.map { "held \(Portfolio.heldLabel($0))" },
                    Portfolio.buyDate(h).flatMap(CalendarDay.init(iso:)).map { (conf ? "bought " : "added ") + label($0) }]
            .compactMap { $0 }.joined(separator: " · ")
        return Section(conf ? String(localized: "Since you bought") : String(localized: "Since you added it")) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(MarketCache.shared.signed(c.pl, cur)) (\(signedPct(c.plp)))")
                        .font(.jade(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(up ? Jade.positive : Jade.negative)
                    Spacer()
                    if !meta.isEmpty { Text(meta).font(.jade(size: 11.5)).foregroundStyle(Jade.ink3) }
                }
                if let r = Portfolio.cagr(h, today: today) {
                    Text("\(signedPct(r)) a year").font(.jade(size: 12)).foregroundStyle(Jade.ink2)
                    Text("Annualised, assuming a single purchase on that date. A position built up over several buys will differ.")
                        .font(.jade(size: 10.5)).foregroundStyle(Jade.ink3)
                }
            }
            .padding(.vertical, 4)
        }
    }

    /// `holdDateLabel`: "29 Mar", with the year when it is not this year.
    func label(_ d: CalendarDay) -> String {
        d.year == today.year ? d.localDate.formatted(.dateTime.day().month(.abbreviated))
                             : d.localDate.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
