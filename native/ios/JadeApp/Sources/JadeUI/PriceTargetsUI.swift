import SwiftUI
import JadeCore
import UserNotifications
#if os(iOS)
import UIKit
import BackgroundTasks
#endif

/// G8 — price targets: the sweep (`sweepTargets`, `backgroundWake`), the local notification
/// (`notifyCrossings`), the editor (`openTargetEditor` … `ptEditRender`), the delivery ladder
/// (`ptLadder*`), the crossing and stale cards, the row marker, the stock sheet's target block
/// (`ptDetailHtml`) and the Settings roll-up (`ptSettingsHtml`). The logic is `JadeCore/PriceTargets.swift`.
///
/// 🔒 Nothing here sends a target price anywhere: a sweep calls `quotes` with public tickers only.
@MainActor @Observable
final class PriceAlerts {
    static let shared = PriceAlerts()
    private(set) var targets: [PriceTarget] = []
    private(set) var holdings: [Holding] = []
    private(set) var owned: Set<String> = []
    /// Mirrors of the per-device facts, so a change re-draws what shows them.
    private(set) var checked: [String: Double] = [:]
    private(set) var staleSeen: [String] = []
    private(set) var storedRung: String?
    var alertsOn: Bool { didSet { prefs.alertsOn = alertsOn } }
    private(set) var sweeping = false
    let prefs = PriceTargetPrefs()
    private var market: MarketCache { MarketCache.shared }

    init() { alertsOn = prefs.alertsOn; storedRung = prefs.storedRung; staleSeen = prefs.staleSeen }

    var now: Double { (Date().timeIntervalSince1970 * 1000).rounded() }
    var enabled: Bool { MarketCache.enabled }
    /// Rung B's provider: Background App Refresh, which the user can switch off in iOS Settings.
    static var backgroundAvailable: Bool {
        #if os(iOS)
        UIApplication.shared.backgroundRefreshStatus == .available
        #else
        false
        #endif
    }
    var effectiveRung: PriceTargets.Rung { PriceTargets.effective(stored: storedRung, background: Self.backgroundAvailable) }

    func reload() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        targets = db.priceTargets
        MarketCache.shared.base = db.profile?.currency
        holdings = db.holdings
        owned = Set((db.holdings.map(\.key) + db.watchlist.map(\.key)))
        checked = Dictionary(uniqueKeysWithValues: Set(targets.map(\.key)).compactMap { s in prefs.checkedAt(s).map { (s, $0) } })
        staleSeen = prefs.staleSeen
        storedRung = prefs.storedRung
    }

    func checkedAt(_ s: String) -> Double? { checked[s.uppercased()] }
    func priceNow(_ s: String) -> Double? {
        PriceTargets.priceNow(s, quotes: market.quotes, series: market.series, holdings: holdings)
    }
    /// The currency a symbol's target and price are in: the listing's. A held symbol also has its stored marker.
    func cur(_ s: String, quote: Quote? = nil) -> Invest.Cur {
        let k = s.uppercased()
        return Invest.currency(symbol: k, fund: enabled ? market.fund[k] : nil, quote: quote ?? market.quotes[k],
                               stored: holdings.first { $0.key == k }?.listingCurrency)
    }
    func setRung(_ r: PriceTargets.Rung) { prefs.storedRung = r.rawValue; storedRung = r.rawValue }
    func dismissStale(_ id: String) { prefs.dismissStale(id); staleSeen = prefs.staleSeen }

    /// Rung A — `sweepTargets`: on every open, Max only. The quotes it fetched are kept for the
    /// session, so the sheet and the markers can show a distance for symbols not opened yet.
    func sweep(bank: BankModel, write: @escaping ((JadeDB) throws -> JadeDB) -> Bool) async {
        guard enabled, !sweeping else { return }
        sweeping = true
        defer { sweeping = false; reload() }
        reload()
        let live = targets, api = MarketAPI(client: bank.client)
        let quotes: @Sendable ([String]) async -> [String: Double]
        let fresh = FreshQuotes()   // the whole Quote of each fetch, so a stale changePct never outlives its price
        #if DEBUG
        if MarketDemo.on {
            await market.ensure(live.map(\.key), api: api)
            // `-JadeDemoQuotePct 85`: quotes at 85% of the demo close, to make a target cross on the simulator
            let closes = market.series.compactMapValues { $0.last?.c }, pct = UserDefaults.standard.double(forKey: "JadeDemoQuotePct")
            let bump = pct > 0 ? pct / 100 : 1
            quotes = { syms in let m = Dictionary(uniqueKeysWithValues: syms.compactMap { s in closes[s].map { (s, $0 * bump) } }); fresh.set(m.mapValues { Quote(price: $0) }); return m }
        } else { quotes = { let q = (try? await api.quotes($0)) ?? [:]; fresh.set(q); return q.mapValues(\.price) } }
        #else
        quotes = { let q = (try? await api.quotes($0)) ?? [:]; fresh.set(q); return q.mapValues(\.price) }
        #endif
        nonisolated(unsafe) let w = write   // only ever called back on the main actor
        let r = await PriceTargets.sweep(.init(now: now, targets: { live }, quotes: quotes,
            markFired: { h in await MainActor.run { w { try $0.markingFired([h]).db } } },
            notify: { hits in
                let got = fresh.get()
                let c = await MainActor.run { Dictionary(hits.map { ($0.symbol, PriceAlerts.shared.cur($0.symbol, quote: got[$0.symbol])) }, uniquingKeysWith: { a, _ in a }) }
                await PriceNotifier.post(hits, cur: c)
            }))
        guard !r.checked.isEmpty else { return }
        prefs.setChecked(r.checked, at: now)
        let got = fresh.get()
        for (k, p) in r.quotes ?? [:] where market.quotes[k] == nil || market.quotes[k]! != got[k] {
            market.quotes[k] = got[k] ?? Quote(price: p)   // the whole fresh Quote, never a new price on an old entry
        }
    }

    /// Ask iOS for the next background check — only on rung B, only with something to watch.
    func scheduleBackground() {
        reload()
        guard enabled, !Demo.isOn, effectiveRung == .b, !PriceTargets.live(targets, now: now).isEmpty else { return }
        PriceAlertsBackground.schedule()
    }
}

/// The sweep's quotes, kept whole while its closure runs off the main actor.
private final class FreshQuotes: @unchecked Sendable {
    private let lock = NSLock(); private var q: [String: Quote] = [:]
    func set(_ m: [String: Quote]) { lock.lock(); q.merge(m) { _, b in b }; lock.unlock() }
    func get() -> [String: Quote] { lock.lock(); defer { lock.unlock() }; return q }
}

/// Rung B — `backgroundWake`: the same sweep with no UI, run by a Background App Refresh task.
/// It opens the store the way the app does: the device secret is `AfterFirstUnlock`, so no Face ID
/// is needed (the wall that kept this off the web). Nothing but public tickers leaves the phone.
public enum PriceAlertsBackground {
    public static let taskID = "app.finly.mobile.preview.price-sweep"

    public static func schedule() {
        #if os(iOS)
        let r = BGAppRefreshTaskRequest(identifier: taskID)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 3600)   // "a few times a day"; iOS decides
        try? BGTaskScheduler.shared.submit(r)
        #endif
    }

    /// The task's body. Returns how many crossings it recorded.
    @discardableResult
    public static func run() async -> Int {
        let prefs = PriceTargetPrefs()
        guard !Demo.isOn, Modules.phoneTier == "max", PriceTargets.rung(stored: prefs.storedRung) == .b,
              let db = (try? DeviceStore.load()) ?? nil else { return 0 }
        let api = MarketAPI(client: CloudClient(config: .production, store: KeychainSessionStore()))
        let targets = db.priceTargets, now = (Date().timeIntervalSince1970 * 1000).rounded()
        let r = await PriceTargets.sweep(.init(now: now, targets: { targets },
            quotes: { (try? await api.quotes($0))?.mapValues(\.price) ?? [:] },
            markFired: { h in
                guard let fresh = (try? DeviceStore.load()) ?? nil, let w = try? fresh.markingFired([h]), !w.ids.isEmpty else { return false }
                return (try? DeviceStore.save(w.db)) != nil
            },
            notify: { hits in await PriceNotifier.post(hits) }))
        if !r.checked.isEmpty { prefs.setChecked(r.checked, at: now) }
        if !PriceTargets.live(((try? DeviceStore.load()) ?? nil)?.priceTargets ?? [], now: now).isEmpty { schedule() }
        return r.hits.count
    }
}

/// The local notification rail for alerts, apart from anything else: its own switch, its own ids.
enum PriceNotifier {
    enum Permission { case granted, prompt, denied }
    static func permission() async -> Permission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .granted
        case .notDetermined: .prompt
        default: .denied
        }
    }
    static func request() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
    /// `notifyCrossings`: several crossings, one notification. With the app open iOS shows none
    /// (no foreground presentation), so the card is the whole of it — as the build plan wants.
    /// `cur`: each symbol's listing currency; the background wake has no market data, so it reads the
    /// stored listing marker and the ticker's exchange.
    static func post(_ hits: [PriceTargets.Hit], cur: [String: Invest.Cur]? = nil) async {
        guard !Demo.isOn, NudgePrefs().master, PriceTargetPrefs().alertsOn, await permission() == .granted, let h = hits.first else { return }
        // Quiet hours defer the BANNER, not the crossing: a held alert names the clock time it
        // happened, because "AAPL reached 214.30" at 08:00 reads as "just now".
        let soon = (Date().timeIntervalSince1970 * 1000).rounded() + 1200
        let at = NudgePrefs().quiet.apply(soon, calendar: .current), held = at > soon + 60_000
        let time = Date(timeIntervalSince1970: (h.at > 0 ? h.at : soon) / 1000).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        let stored = Dictionary(((try? DeviceStore.load()) ?? nil)?.holdings.compactMap { h in h.listingCurrency.map { (h.key, $0) } } ?? [], uniquingKeysWith: { a, _ in a })
        let of: (String) -> Invest.Cur = { s in cur?[s] ?? Invest.currency(symbol: s, fund: nil, quote: nil, stored: stored[s.uppercased()]) }
        guard let m = PriceTargets.notification(hits, heldAt: held ? time : nil, cur: of) else { return }
        let c = UNMutableNotificationContent()
        c.title = m.title; c.body = m.body; c.sound = .default; c.threadIdentifier = "jade-price-alerts"
        let id = "jade-pt-" + hits.map(\.id).joined(separator: "-")
        let trigger = held ? UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute],
                                                                    from: Date(timeIntervalSince1970: at / 1000)), repeats: false) : nil
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }
}

// MARK: - The row marker

/// `ptMarker`: "$95.00 -11%" on a row; "hit" when a crossing is waiting; greyed when paused.
struct PriceTargetMarker: View {
    let symbol: String
    private var alerts: PriceAlerts { .shared }
    var body: some View {
        if let m = PriceTargets.marker(symbol, all: alerts.targets, market: alerts.enabled, priceNow: alerts.priceNow(symbol),
                                       checkedAt: alerts.checkedAt(symbol), now: alerts.now, cur: alerts.cur(symbol)) {
            Label(m.text, systemImage: m.kind == .hit ? "checkmark.circle.fill" : "scope")
                .labelStyle(.titleAndIcon)
                .font(.jade(size: 11, weight: .semibold)).monospacedDigit()
                .foregroundStyle(m.kind == .hit ? Jade.positive : m.kind == .live ? Jade.ink2 : Jade.ink3)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(m.kind == .hit ? Jade.positive.opacity(0.14) : Jade.hairline, in: Capsule())
                .opacity(m.kind == .paused ? 0.7 : 1)
                .accessibilityLabel(m.kind == .hit ? String(localized: "Price alert hit") : (m.kind == .muted ? String(localized: "Price alert at \(m.text), not checked yet") : String(localized: "Price alert at \(m.text)")))
                .symbolEffect(.pulse, options: .nonRepeating, value: alerts.targets.count)
        }
    }
}

// MARK: - The cards

/// `ptCrossingHtml` + `ptStaleHtml` for one module. `scope` is the module's symbols; a crossing on a
/// symbol in neither list shows on both.
struct PriceTargetCards: View {
    let scope: [String]
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    let onOpenRead: (String) -> Void
    @State private var note: String?
    private var alerts: PriceAlerts { .shared }

    var body: some View {
        let cross = PriceTargets.crossingCards(alerts.targets, scope: scope, owned: alerts.owned, priceNow: alerts.priceNow, now: alerts.now, cur: { alerts.cur($0) })
        let stale = PriceTargets.staleCards(alerts.targets, seen: alerts.staleSeen, scope: scope, owned: alerts.owned,
                                            market: alerts.enabled, priceNow: alerts.priceNow, now: alerts.now, cur: { alerts.cur($0) })
        if !cross.isEmpty || !stale.isEmpty || note != nil {
            Section {
                ForEach(cross) { c in crossing(c) }
                ForEach(stale) { c in staleCard(c) }
                if let note { Text(note).font(.jade(size: 12)).foregroundStyle(Jade.ink2) }
            }
        }
    }

    func crossing(_ c: PriceTargets.CrossingCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Label(c.title, systemImage: "scope").font(.jade(size: 14.5, weight: .bold)).foregroundStyle(Jade.ink)
                Spacer()
                Button { _ = write { try $0.ackingTarget(c.id) }; alerts.reload() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                }
                .buttonStyle(.plain).accessibilityLabel("Dismiss")
            }
            Text(c.parts.joined(separator: " · ")).font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            if !c.note.isEmpty { Text(c.note).font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
            Button { onOpenRead(c.symbol) } label: { Label("What moved it?", systemImage: "sparkles").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).font(.jade(size: 14, weight: .semibold))
        }
        .padding(.vertical, 4)
        .overlay(alignment: .leading) { Rectangle().fill(Jade.warn).frame(width: 3).padding(.leading, -12) }
    }

    func staleCard(_ c: PriceTargets.StaleCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Label(c.title, systemImage: "calendar").font(.jade(size: 14.5, weight: .bold)).foregroundStyle(Jade.ink)
                Spacer()
                Button { alerts.dismissStale(c.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                }
                .buttonStyle(.plain).accessibilityLabel("Ask me later")
            }
            Text(c.body).font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            if !c.note.isEmpty { Text(c.note).font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
            HStack(spacing: 8) {
                Button { _ = write { try $0.removingTarget(c.id) }; alerts.reload(); note = String(localized: "Alert removed.") } label: { Text("Let it go").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                Button {
                    var days = c.days, refused: String?
                    _ = write { db in guard let r = try db.renewingTarget(c.id) else { return db }; days = r.days; refused = r.refused; return r.db }
                    if let refused { note = refused; return }   // a third live alert is not allowed; the card stays
                    alerts.dismissStale(c.id); alerts.reload()
                    note = PriceTargets.renewedText(c.symbol, days: days)
                } label: { Text(c.keepLabel).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
            }
            .font(.jade(size: 13.5, weight: .semibold))
        }
        .padding(.vertical, 4)
        .overlay(alignment: .leading) { Rectangle().fill(Jade.ink3).frame(width: 3).padding(.leading, -12) }
    }
}

// MARK: - The stock sheet's block

/// `ptDetailHtml`: under the price — the live targets with their distance and last check, the
/// set / add-another button, or (below Max) the kept targets read-only with the paused line.
struct PriceTargetSection: View {
    let symbol: String
    let onEdit: (String?) -> Void
    private var alerts: PriceAlerts { .shared }

    var body: some View {
        switch PriceTargets.detail(symbol, all: alerts.targets, market: alerts.enabled, priceNow: alerts.priceNow(symbol),
                                   checkedAt: alerts.checkedAt(symbol), now: alerts.now, cur: alerts.cur(symbol)) {
        case .none: EmptyView()
        case .paused(let rows):
            Section {
                ForEach(rows) { r in Label(r.title, systemImage: "scope").foregroundStyle(Jade.ink3) }
            } header: { Text("Watching for") } footer: { Text(PriceAlertCopy.paused).foregroundStyle(Jade.warn) }
        case .empty(let hint):
            Section {
                Button { onEdit(nil) } label: { Label("Alert me at a price", systemImage: "scope").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).font(.jade(size: 14, weight: .semibold))
            } footer: {
                if hint { Text("No alert on this one. Set a price and \(Brand.name) tells you when it gets there, so you do not have to keep looking.") }
            }
        case .live(let rows, let canAdd):
            Section("Watching for") {
                ForEach(rows) { r in
                    Button { onEdit(r.id) } label: {
                        HStack {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.title).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                                    if !r.sub.isEmpty { Text(r.sub).font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                                }
                            } icon: { Image(systemName: "scope").foregroundStyle(Jade.accent) }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if canAdd { Button { onEdit(nil) } label: { Label("Add a second alert", systemImage: "plus") } }
            }
        }
    }
}

// MARK: - The editor

struct TargetEdit: Identifiable { let draft: PriceTargets.Draft; var id: String { draft.id ?? "new:" + draft.symbol } }

/// `openTargetEditor` / `ptEditRender`: a sheet over the stock sheet. Which side, the number with
/// its live distance, a note, how long to watch, how it is checked — and the wrong-side refusal.
struct TargetEditorSheet: View {
    @State var draft: PriceTargets.Draft
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    let onDone: (_ saved: Bool) -> Void
    @State private var flip = false
    @State private var err: String?
    private var alerts: PriceAlerts { .shared }
    private var market: MarketCache { MarketCache.shared }

    var body: some View {
        let now = alerts.priceNow(draft.symbol), cur = alerts.cur(draft.symbol)
        let dist = PriceTargets.distance(symbol: draft.symbol, price: PriceTargets.parsePrice(draft.price), now: now, cur: cur)
        Form {
            Group {
                Section {
                    Picker("Which way are you watching?", selection: Binding(get: { draft.direction }, set: { draft.direction = $0; flip = false; err = nil })) {
                        Text("Falls to").tag("below"); Text("Rises to").tag("above")
                    }
                    .pickerStyle(.segmented)
                    if flip, let p = PriceTargets.parsePrice(draft.price) {
                        let w = PriceTargets.wrongSide(symbol: draft.symbol, direction: draft.direction, price: p, now: now, cur: cur)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(w.warning).font(.jade(size: 12.5)).foregroundStyle(Jade.warn)
                            Button(w.flip) { draft.direction = draft.direction == "above" ? "below" : "above"; flip = false; err = nil }
                                .buttonStyle(.bordered).frame(maxWidth: .infinity)
                        }
                    }
                } header: { Text("Which way are you watching?") }
                Section {
                    TextField("0.00", text: $draft.price)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .font(.jade(size: 20, weight: .semibold)).monospacedDigit()
                    if !dist.lines.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(dist.lines.indices, id: \.self) { i in
                                Text(dist.lines[i]).foregroundStyle(dist.far ? Jade.warn : dist.kind == .noPrice ? Jade.ink3 : Jade.ink2)
                            }
                        }
                        .font(.jade(size: 12.5))
                    }
                } header: { Text("Target price (\(Invest.label(cur)))") }
                Section("Note") {
                    TextField("Why this number? (optional)", text: Binding(get: { draft.note }, set: { draft.note = String($0.prefix(200)) }))
                }
                Section {
                    Picker("How long to watch", selection: $draft.days) {
                        ForEach(PriceTargets.horizons, id: \.self) { Text(PriceTargets.horizonLabel($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: { Text("How long to watch") } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(alerts.effectiveRung == .b ? PriceAlertCopy.howB : PriceAlertCopy.howA)
                        if PriceTargets.isUS(market.fund[draft.symbol]) == false {
                            Text("\(draft.symbol) is not a US listing. Its price can only be checked a few times a day, so an alert on it may arrive late.").foregroundStyle(Jade.warn)
                        }
                        Text("Watches for \(PriceTargets.horizonLabel(draft.days)) unless you set it again.")
                        if let err { Text(err).foregroundStyle(Jade.negative) }
                    }
                }
                if let id = draft.id {
                    Section { Button("Remove alert", role: .destructive) { _ = write { try $0.removingTarget(id) }; alerts.reload(); onDone(false) } }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Price alert · \(draft.symbol)")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { onDone(false) } }
            ToolbarItem(placement: .confirmationAction) { Button(dist.far ? String(localized: "Save it anyway") : String(localized: "Save target"), action: save).fontWeight(.semibold) }
        }
        .task { await market.ensure([draft.symbol], api: MarketAPI(client: bank.client)) }   // the cadence line needs the listing's currency
    }

    /// `ptSave`.
    func save() {
        err = nil
        switch PriceTargets.check(draft, all: alerts.targets, now: alerts.priceNow(draft.symbol)) {
        case .error(let m): err = m
        case .flip: flip = true
        case .ok(let price, let days):
            let d = draft
            if write({ try $0.savingTarget(d, price: price, days: days).db }) { alerts.reload(); onDone(true) }
            else { err = String(localized: "Could not save the alert.") }
        }
    }
}

// MARK: - The ladder

/// The ladder's copy: each rung says what it costs in privacy before it can be chosen.
enum PriceAlertCopy {
    static var howA: String { String(localized: "\(Brand.name) checks your targets when you open the app, so an alert arrives then — not the second the price moves.") }
    static var howB: String { String(localized: "\(Brand.name) checks your targets when you open the app and a few times a day in the background, so an alert can arrive while the app is closed.") }
    static var paused: String { String(localized: "Watching is paused. Price alerts need live prices, which are part of Max — your targets are kept exactly as you left them and start being checked again the moment it is back.") }
    static func name(_ r: PriceTargets.Rung) -> String {
        switch r { case .a: String(localized: "When you open \(Brand.name)"); case .b: String(localized: "While \(Brand.name) is closed"); case .c: String(localized: "\(Brand.name) pings your device"); case .d: String(localized: "\(Brand.name) watches on the server") }
    }
    static func body(_ r: PriceTargets.Rung) -> String {
        switch r {
        case .a: String(localized: "Your targets are checked each time you open the app. Slowest, and the only one that needs nothing from anyone.")
        case .b: String(localized: "Your phone checks in the background a few times a day, so a crossing can reach you without opening the app.")
        case .c: String(localized: "The server sends a silent ping when the market moves; your device does the checking and decides.")
        case .d: String(localized: "The server holds your targets and watches them for you. The fastest, and the only one that leaves your device.")
        }
    }
    static func learns(_ r: PriceTargets.Rung) -> String {
        switch r {
        case .a: String(localized: "nothing new. A list of public ticker symbols, with no target price and nothing tying it to you.")
        case .b: String(localized: "nothing new — exactly the same request as above. The checking still happens on your phone.")
        case .c: String(localized: "that this device wants market wake-ups. Not which symbols, and never a target price.")
        case .d: String(localized: "the symbols you are watching AND the prices you are waiting for — what you intend to do with your money.")
        }
    }
    static func why(_ b: PriceTargets.RungBlock) -> String {
        switch b {
        case .noBackground: String(localized: "Background App Refresh is off for \(Brand.name). Turn it on in iOS Settings → General → Background App Refresh to use this.")
        case .needsEnrollment: String(localized: "Not available yet. Silent pushes need an Apple developer account \(Brand.name) does not have.")
        case .notBuilt: String(localized: "Not built, and never switched on for you. If it ever ships it will be its own separate question.")
        }
    }
}

/// `ptLadderRender`: shown once at the first target, then from Settings. The safe rung is
/// pre-selected; the permission ask happens only on "Turn on alerts", and a refusal falls back to A.
struct LadderSheet: View {
    let onClose: () -> Void
    @State private var perm: PriceNotifier.Permission?
    @State private var asking = false
    @State private var note: String?
    private var alerts: PriceAlerts { .shared }

    var body: some View {
        let cur = alerts.effectiveRung, chosen = PriceTargets.rung(stored: alerts.storedRung)
        List {
            Group {
                Section {
                    ForEach(PriceTargets.Rung.allCases, id: \.self) { r in row(r, cur: cur) }
                } header: {
                    Text("Faster costs you privacy. Pick the rung you are comfortable with — the first one gives nothing away.").textCase(nil)
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if chosen != cur { Text("You chose \(PriceAlertCopy.name(chosen)), but that is not running right now, so \(Brand.name) is doing \(PriceAlertCopy.name(cur)).").foregroundStyle(Jade.warn) }
                        Text("Whichever you pick, a crossing is also waiting for you as a card the next time you open \(Brand.name). You can change this any time in Settings.")
                        if let note { Text(note).foregroundStyle(Jade.warn) }
                        else if let perm, perm != .granted, !asking {
                            Text(perm == .denied ? String(localized: "Notifications are blocked for \(Brand.name) in your device settings. Alerts still work — a crossing waits as a card the next time you open the app.")
                                 : String(localized: "Notifications are off, so a crossing will wait as a card until you next open \(Brand.name). Turning them on lets it reach you sooner."))
                                .foregroundStyle(Jade.ink2)
                        }
                    }
                }
                Section {
                    if let perm, perm == .prompt {
                        Button { Task { await enable() } } label: { Text(asking ? String(localized: "Asking…") : String(localized: "Turn on alerts")).frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent).disabled(asking)
                        Button("Not now", action: onClose).frame(maxWidth: .infinity)
                    } else {
                        Button(action: onClose) { Text("Done").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                    }
                }
                .font(.jade(size: 15, weight: .semibold))
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("How \(Brand.name) watches")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { alerts.prefs.ladderSeen = true; perm = await PriceNotifier.permission() }
    }

    /// A blocked rung is a plain row with its reason, not a button.
    @ViewBuilder func row(_ r: PriceTargets.Rung, cur: PriceTargets.Rung) -> some View {
        let block = PriceTargets.rungState(r, background: PriceAlerts.backgroundAvailable), sel = cur == r && block == nil
        let inner = HStack(alignment: .top, spacing: 12) {
            Image(systemName: sel ? "checkmark.circle.fill" : block == nil ? "bell" : "lock.shield")
                .font(.system(size: 18)).foregroundStyle(sel ? Jade.accent : Jade.ink3).frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(PriceAlertCopy.name(r) + (sel ? " · on" : "")).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                Text(PriceAlertCopy.body(r)).font(.jade(size: 12.5)).foregroundStyle(Jade.ink2)
                Text("\(Text("The server learns:").bold()) \(PriceAlertCopy.learns(r))").font(.jade(size: 12.5)).foregroundStyle(Jade.ink2)
                if let block { Text(PriceAlertCopy.why(block)).font(.jade(size: 12)).foregroundStyle(Jade.warn) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        if block == nil {
            Button { alerts.setRung(r); note = nil } label: { inner.contentShape(Rectangle()) }.buttonStyle(.plain)
        } else {
            inner.opacity(0.6)
        }
    }

    /// `ptLadderEnable`: the one place this journey asks for notification permission.
    func enable() async {
        asking = true
        let ok = await PriceNotifier.request()
        perm = await PriceNotifier.permission()
        asking = false
        if ok { NudgePrefs().master = true; alerts.alertsOn = true; note = nil }   // the web turns the master on here too
        else { alerts.setRung(.a); note = String(localized: "No problem. You are on “when you open \(Brand.name)”, which needs no permission at all, and a crossing will be waiting as a card.") }
    }
}

// MARK: - Settings

/// `ptSettingsHtml`: the alerts switch (apart from every other notification), the ladder, and
/// every target with its state — live, hit or expired — so "did that alert happen?" stays answerable.
struct PriceAlertsSettingsScreen: View {
    @State private var ladder = false
    @State private var detail: StockSymbol?
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    private var alerts: PriceAlerts { .shared }

    var body: some View {
        @Bindable var a = alerts
        List {
            Group {
                Section {
                    Toggle("Price alerts", isOn: $a.alertsOn)
                } footer: {
                    Text("When a stock or ETF you follow hits a price you set. Separate from any other notification — turning this off leaves those on.")
                }
                Section {
                    if alerts.enabled {
                        Button { ladder = true } label: {
                            LabeledContent("How \(Brand.name) watches", value: PriceAlertCopy.name(alerts.effectiveRung))
                        }
                        .foregroundStyle(Jade.ink)
                    } else {
                        Text(PriceAlertCopy.paused).font(.jade(size: 12.5)).foregroundStyle(Jade.warn)
                    }
                }
                Section("Targets") {
                    if alerts.targets.isEmpty {
                        Text("No price targets yet. Set one from a stock’s detail sheet.").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                    }
                    ForEach(alerts.targets.enumerated().sorted { ($0.element.createdAt ?? "") != ($1.element.createdAt ?? "") ? ($0.element.createdAt ?? "") > ($1.element.createdAt ?? "") : $0.offset < $1.offset }.map(\.element)) { x in
                        Button { detail = StockSymbol(symbol: x.key) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(x.key) · \(PriceTargets.dirLabel(x.direction)) \(PriceTargets.money(x.targetPrice ?? .nan, alerts.cur(x.key)))").font(.jade(size: 15)).foregroundStyle(Jade.ink)
                                Text(PriceTargets.stateLine(x, now: alerts.now)).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                            }
                        }
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Price alerts")
        .task { alerts.reload() }
        .sheet(isPresented: $ladder) { NavigationStack { LadderSheet { ladder = false } }.presentationDetents([.large]) }
        .sheet(item: $detail, onDismiss: { alerts.reload() }) { d in
            NavigationStack { StockDetailSheet(symbol: d.symbol, bank: bank, write: write, onClose: { detail = nil }) }
        }
    }
}
