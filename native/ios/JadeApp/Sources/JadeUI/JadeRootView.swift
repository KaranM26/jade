import SwiftUI
import JadeCore

/// Numbers on screen take the phone's own format — grouping and decimal mark (see `Money`).
/// The device app calls this once at launch, before anything is drawn or a background task runs.
public enum JadeFormat {
    public static func adopt() { Money.locale = .current }
}

/// The shell, and the one place that knows whether there is data yet.
///
/// Three states, and the difference between them is the whole reason this file is
/// careful: no store (import), a store (real numbers), or a deliberate sample
/// (numbers that are not yours, said so permanently). Phase 2 builds screens in
/// spine order, so exactly one tab has a screen and the rest name their spec.
public struct JadeRootView: View {
    @Environment(\.dynamicTypeSize) private var rootTypeSize
    @State private var state: AppState
    /// `Demo.isOn` as state the gate reads. The flag itself is a plain static SwiftUI cannot see,
    /// so on the login screen (which reads nothing else that `enterDemo` changes) "Try it first"
    /// started the demo and nothing redrew — the screen stayed put until something else did.
    @State private var inDemo = Demo.isOn
    /// Karan's recording, 2026-12-14: reading the open tab in this body redrew EVERY tab on each tap, so the
    /// Liquid Glass bubble froze mid-morph and the page switched ~1 s late. The selection lives in its own
    /// observable; only the tab bar and the Ask-bar modifier read it while drawing.
    @State private var selection = TabSelection()
    private var tab: Tab {
        get { selection.current }
        nonmutating set { selection.current = newValue }
    }
    /// A10: the profile's `enabled_modules`, re-read with the store; they decide the tabs.
    @State private var modules: [String] = Self.storedModules()
    /// A10: which member each group last showed (the web's `finly_group_<id>`).
    @State private var groupPick: [String: String] = GroupPick.load()
    /// An import over data that already exists — from Settings, from the stale
    /// banner, or from a store that will not open. It is a sheet rather than a
    /// state change because there is something behind it to go back to.
    @State private var replacing = false
    /// Flow 02 · the live bank rail. One model for the connect sheet and the
    /// Settings section, so both always show the same connections.
    @State private var bank: BankModel
    @State private var connecting = false
    /// Overview's bank total, tapped while Savings is off: the per-account balances on their own.
    @State private var showingAccounts = false
    /// Flow 05 · the Ask sheet, opened from the bar above the tab bar.
    @State private var ask: AskModel
    @State private var asking = false
    @State private var adding = false
    @State private var prefill: (amount: Double?, note: String)?
    @State private var setupOpen = false
    @State private var importingStatement = false
    /// D-legal-5: the Allow / Not now sheet for the taps on this screen (cycle check, Sort with AI).
    @StateObject private var consent = ConsentAsker()
    @State private var importInstead = false
    @State private var scanningReceipt = false
    // Flow 04
    @State private var picking: PickTarget?
    /// Flow 12: the purchase sheet (a scanned receipt as one purchase), opened where a split row would have opened C5.
    @State private var purchasing: PurchaseTarget?
    @State private var reviewing = false
    /// D-founder-19: the "check what came in" sheet.
    @State private var checkingImport = false
    @State private var findEditing = false
    /// The web's REVIEW_DISMISSED_AT: the card stays away until the next import adds rows.
    @State private var reviewDismissedAt: Int?
    @State private var paydayAnswered = PaydayAskStore.load()
    @State private var banner: Banner?
    @State private var undo: (() -> Void)?
    // Flow 06
    /// One value, so the cover can never be built with a row and no cards.
    @State private var recap: PendingRecap?
    /// C8: senders picked in Find & edit, waiting for a debt to feed.
    @State private var debtKeys: DebtKeys?
    /// DEBUG: `-JadeReceiptFile <path>` opens the receipt scanner on that file at launch.
    @State private var receiptFile: URL? = Self.debugFile("-JadeReceiptFile")
    /// DEBUG: `-JadeImportFile <path>` opens the importer on that file at launch.
    @State private var importFile: URL? = Self.debugFile("-JadeImportFile")
    /// Re-read after a dismissal; the card itself is decided by `SetupState.cardNeeded`.
    @State private var setup = SetupStore.load()
    /// Bumped whenever the store changes underneath, so the Log re-reads it.
    @State private var revision = 0
    /// G8: a price-target sweep on every return to the app; rung B asks for a background one on leaving.
    @Environment(\.scenePhase) private var scenePhase
    /// D6: the treat on show (this launch only, as on the web), and whether one was looked for.
    @State private var treat: Treat.Suggestion?
    @State private var treatAsked = false
    /// D7: the summary card, for this launch (a read that stands is cached in the store).
    @State private var summary: SummaryState = .idle
    /// A2: the one-time "Lock this with Face ID?".
    @State private var offeringLock = false
    /// Design 12-26 (setup check, must fix 1): a door picked in setup opens first; the Face ID offer waits until it is closed.
    @State private var lockAfterDoor = false
    @State private var cardDoor = false
    /// True while an import's follow-up work runs, until the review has been offered: the Face ID offer waits for it.
    @State private var reviewPending = false
    /// E10: the one-time "help other users?" question, holding the fix that prompted it
    @State private var askingToShare: [(String, String)]?

    /// The sample entry point, used by the preview and by a build with no store.
    public init(sample model: OverviewModel) {
        Jade.styleSystemBars()
        _state = State(initialValue: .sample(model))
        let b = BankModel()
        _bank = State(initialValue: b); _ask = State(initialValue: AskModel(bank: b))
    }

    /// The real entry point: ask the device what it has.
    public init() {
        Jade.styleSystemBars()
        #if DEBUG
        DebugSeed.runIfRequested()
        #endif
        Demo.recoverIfInterrupted()   // A4: a demo the app was closed in gives the preferences back
        _state = State(initialValue: AppState.initial())
        let b = BankModel()
        _bank = State(initialValue: b); _ask = State(initialValue: AskModel(bank: b))
    }

    enum AppState {
        case needsImport
        case ready(OverviewModel)
        case sample(OverviewModel)
        /// A store exists but will not open. Distinct from `needsImport` on
        /// purpose — telling someone with data that they have none is the wrong
        /// sentence and invites them to overwrite it.
        case broken(String)

        static func initial() -> AppState {
            do {
                guard let db = try DeviceStore.load() else { return .needsImport }
                guard let model = OverviewModel(db: db) else {
                    return .broken(String(localized: "That store has no profile in it, so there is no budget to show."))
                }
                return .ready(model)
            } catch {
                return .broken(String(localized: "The data on this device could not be opened. Import a portable backup to replace it."))
            }
        }
    }

    enum Tab: Hashable, Identifiable {
        case overview, history, chats, settings
        /// A10: one module on its own, or a group of them (Money, Invest).
        case module(String)
        case group(String)
        var id: String {
            switch self {
            case .overview: return "cycle"
            case .history: return "history"
            case .chats: return "ai"
            case .settings: return "settings"
            case .module(let m): return "mod_" + m
            case .group(let g): return "group_" + g
            }
        }
        /// The web's view id ("cycle", "history", "mod_plan", "ai").
        init(view: String) {
            switch view {
            case "cycle": self = .overview
            case "history": self = .history
            case "ai": self = .chats
            default: self = view.hasPrefix("mod_") ? .module(String(view.dropFirst(4))) : .settings
            }
        }
        var title: String {
            switch self {
            case .overview: return String(localized: "Overview")
            case .history: return String(localized: "History")
            case .chats: return String(localized: "Chats")
            case .settings: return String(localized: "Settings")
            case .module(let m): return Modules.info(m)?.label ?? m
            case .group(let g): return Modules.groups.first { $0.id == g }?.label ?? g
            }
        }
        var icon: String {
            switch self {
            case .overview: return "chart.pie"
            case .history: return "clock.arrow.circlepath"
            case .chats: return "bubble.left.and.bubble.right"
            case .settings: return "gearshape"
            case .module(let m): return Modules.info(m)?.icon ?? "square.grid.2x2"
            case .group(let g): return Modules.groups.first { $0.id == g }?.icon ?? "square.grid.2x2"
            }
        }
        /// Which spec builds it, so a placeholder is a pointer and not an apology.
        var spec: String? {
            switch self {
            // History needs a store first; until then it says so.
            case .history: return "flows/02-connect-data.html"
            default: return nil
            }
        }
    }

    /// `topLevelTabs()` + Settings. At most five: Overview, Money, Invest, Chats, Settings.
    var nav: [(tab: Tab, present: [String])] {
        Modules.topLevel(Modules.visible(modules)).map { n in
            switch n {
            case .view(let v): return (Tab(view: v), [])
            case .group(let g, let present): return (.group(g.id), present)
            }
        } + [(.settings, [])]
    }

    /// Lands on a view wherever it lives now: its own tab, or inside its group.
    func go(_ view: String) {
        if let g = nav.first(where: { $0.present.contains(view) }), case .group(let id) = g.tab {
            groupPick[id] = view; GroupPick.save(groupPick); tab = g.tab
        } else { tab = Tab(view: view) }
    }

    static func storedModules() -> [String] { ((try? DeviceStore.load()) ?? nil)?.enabledModules ?? [] }

    /// "Delete everything on this phone", and Flow 13's erase: store + key, setup, nudges,
    /// consent answers, App Lock. Afterwards the app is in first-install state.
    #if DEBUG
    @State private var debugDelete = false
    #endif

    func eraseEverything() {
        try? DeviceStore.clear(); SetupStore.clear(); NudgePrefs().clear(); Task { await NudgeScheduler.removePending() }; RecapSeen.clear(); PaydayAskStore.clear(); paydayAnswered = []; OverviewCardsStore.clear(); TreatStore.clear(); GroupPick.clear(); TreeCashStore.clear(); AiConsent.clear(); groupPick = [:]; modules = []; treat = nil; AppLock.shared.reset(); WidgetPublisher.clear(); ImportReviewDeferral.clear(); setup = SetupState(); state = .needsImport; Task { await bank.refresh() }
    }

    var sampleModel: OverviewModel? {
        if case .sample(let m) = state { return m }
        return nil
    }

    public var body: some View {
        Group {
            if !bank.sessionKnown && !LoginScreen.bypassed {
                Jade.bg.ignoresSafeArea()
            } else if bank.session == nil && !inDemo && !LoginScreen.bypassed {
                // The hard gate (Karan, 2026-10-25): no account, no app — the demo excepted.
                LoginScreen(bank: bank).environment(\.startDemo, enterDemo)
            } else if case .needsImport = state {
                // Flow 01: a fresh install onboards, full screen, no tabs behind it.
                OnboardingFlow(onImport: { replacing = true }) { rail in
                    if (try? DeviceStore.load())??.transactions.isEmpty ?? true { SetupStore.deferIfFirst() }
                    setup = SetupStore.load()
                    reloadFromStore()
                    lockAfterDoor = rail != nil
                    switch rail {
                    case .bank?: bank.begin(); connecting = true
                    case .manual?: adding = true
                    case .statement?, .card?: cardDoor = rail == .card; importingStatement = true   // the importer tells a card statement by itself
                    case nil: if AppLock.shared.offerDue { offeringLock = true }
                    }
                }
                .environment(\.startDemo, enterDemo)
            } else {
                tabs
            }
        }
        .task {
            await bank.refresh()   // the gate's own read, ahead of the launch work below
            await AccountDeletion.finish(bank: bank, erase: eraseEverything)   // Flow 13: a deletion the app died during
        }
        #if DEBUG
        // D-legal-5: shows S1 for one path on the simulator, which is signed out (`-JadeConsent ask|stmt|rcpt|sort|treat`)
        .task {
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-JadeConsent"), i + 1 < args.count, let p = AiConsent.Path(rawValue: args[i + 1]) {
                try? await Task.sleep(for: .seconds(1.5)); _ = await consent.ensure(p)
            }
            if args.contains("-JadeDeleteAccount") { debugDelete = true }   // Flow 13 S1 on the signed-out simulator
        }
        .sheet(isPresented: $debugDelete) { NavigationStack { DeleteAccountScreen(bank: bank, onErase: {}) } }
        #endif
        .sheet(isPresented: $adding) {
            NavigationStack {
                AddEntrySheet(prefill: prefill, onSaved: { adding = false; prefill = nil; reloadFromStore() }, onCancel: { adding = false; prefill = nil })
            }
        }
        .sheet(isPresented: $setupOpen) {
            NavigationStack {
                SetupChecklist(bankState: bankState,
                               onBank: { setupOpen = false; bank.begin(); connecting = true },
                               onManual: { setupOpen = false; adding = true },
                               onStatement: { setupOpen = false; importingStatement = true },
                               onReceipt: { setupOpen = false; scanningReceipt = true },
                               onClose: { setupOpen = false })
            }
        }
        .aiConsent(consent, enabled: !(findEditing || checkingImport || reviewing || picking != nil))
        .sheet(isPresented: $importingStatement, onDismiss: { cardDoor = false }) {   // a swipe-down too
            NavigationStack {
                StatementImportSheet(bank: bank, preload: importFile, title: cardDoor ? String(localized: "Card statement", comment: "importer title from the card door; short, it shares the bar") : nil,
                                     onDone: { _ in reviewPending = true; importingStatement = false; importFile = nil; cardDoor = false; reloadFromStore(); Task { await convertForeign(); await autoCategorize(); offerImportReview(); reviewPending = false } },   // a file with a Currency column may hold foreign rows
                                     onCancel: { importingStatement = false; importFile = nil; cardDoor = false })
            }
        }
        .sheet(item: $purchasing) { t in
            NavigationStack {
                PurchaseSheet(receiptID: t.id, revision: revision,
                              onMove: { line, k in movePurchaseLine(t.id, line, to: k) },
                              onDelete: { deletePurchase(t.id) },
                              onPantry: { line in addPurchaseLineToPantry(line) },
                              onLink: { bank in if write({ try $0.linkingByHand(receipt: t.id, bank: bank) }) { show(String(localized: "Counted once.")) } },
                              onUnlink: { if write({ try $0.unlinking(receiptID: t.id) }) { show(String(localized: "Unlinked. Both are counted until you link them again.")) } },
                              onClose: { purchasing = nil })
            }
            .overlay(alignment: .bottom) { bannerLayer(bottom: 24) }
            .animation(.snappy, value: banner)
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $picking) { t in
            NavigationStack {
                CategoryPicker(target: t, categories: (try? DeviceStore.load())??.pickerKeys ?? Categories.builtIn,
                               excluded: (try? DeviceStore.load())??.isMerchantExcluded(t.key) ?? false,
                               onPick: { k in picking = nil; pick(t, k) },
                               onToggleExcluded: { picking = nil; toggleExcluded(t) },
                               settlement: settlement(for: t),
                               payment: t.tx.map { tx in
                                   PaymentActions(currency: AskContext.currencySymbol((try? DeviceStore.load())??.profile?.currency),
                                                  // Karan 2026-12-14: a one-payment change keeps the sheet open
                                                  onPickOne: { k in pickOne(tx, k) },
                                                  onMoveOne: { on in moveOne(tx, on) },
                                                  onDelete: JadeDB.canDelete(tx) ? { picking = nil; deleteOne(tx) } : nil)
                               })
            }
            .modifier(ShareAsk(items: $askingToShare, onAnswer: answerShare))
            .aiConsent(consent)
            .overlay(alignment: .bottom) { bannerLayer(bottom: 24) }
            .animation(.snappy, value: banner)
            .presentationDetents([.medium, .large])
        }
        // Karan 2026-12-14: only when no sheet hosts the question, or presenting it here pushes that sheet closed
        .modifier(ShareAsk(items: $askingToShare, onAnswer: answerShare, enabled: !(findEditing || checkingImport || reviewing || picking != nil || purchasing != nil || asking || adding || importingStatement || scanningReceipt)))
        .sheet(isPresented: $checkingImport) {
            NavigationStack {
                ImportReviewSheet(revision: revision, ask: ask,
                                  onPickOut: { o, k in
                                      pick(PickTarget(key: o.key, label: o.label, current: o.category), k)
                                      write { try $0.markingReviewed([o.id]) }
                                  },
                                  onToggleOut: { o in
                                      toggleExcluded(PickTarget(key: o.key, label: o.label, current: o.category))
                                      write { try $0.markingReviewed([o.id]) }
                                  },
                                  onKind: { i, k in
                                      if write({ try $0.settingCreditKind(ids: Set(i.ids), k, remember: true).markingReviewed([i.id]) }) {
                                          show(k.isExcluded ? String(localized: "\(i.label): \(k.label), not counted. Remembered.")
                                                            : String(localized: "\(i.label): \(k.label). Remembered."))
                                      }
                                  },
                                  onConfirm: { m in
                                      if write({ try $0.confirmingReview(m.keys, model: m) }) {
                                          checkingImport = false
                                          show(String(localized: "Saved. \(Brand.name) will file these the same way from now on."))
                                      }
                                  },
                                  onLater: { m in
                                      ImportReviewDeferral.add(m.keys)
                                      checkingImport = false
                                  },
                                  onPickMany: { outs, k in pickMany(outs, k) },
                                  onMoveMany: { outs in moveMany(outs) },
                                  onKindMany: { ins, k in kindMany(ins, k) })
            }
            .modifier(ShareAsk(items: $askingToShare, onAnswer: answerShare))
            .aiConsent(consent)
            .overlay(alignment: .bottom) { bannerLayer(bottom: 140) }
            .animation(.snappy, value: banner)
        }
        .sheet(isPresented: $reviewing) {
            NavigationStack {
                ReviewSheet(revision: revision, onPick: { t, k in pick(t, k) }, onExclude: { toggleExcluded($0) },
                            onFixCurrencies: { let n = await convertForeign(); show(FX.toast(n, base: ((try? DeviceStore.load()) ?? nil)?.profile?.currency)) },
                            onClose: { reviewing = false })
            }
            .modifier(ShareAsk(items: $askingToShare, onAnswer: answerShare))
            .aiConsent(consent)
            // a sheet covers the root's banner, and this one is where "from now on" matters most
            .overlay(alignment: .bottom) { bannerLayer(bottom: 24) }
            .animation(.snappy, value: banner)
        }
        .sheet(isPresented: $findEditing) {
            NavigationStack {
                FindEditScreen(revision: revision,
                               onSetCategory: { ids, k in
                                   let keys = ((try? DeviceStore.load()) ?? nil)?.transactions.filter { ids.contains($0.id) && $0.amount > 0 && $0.receiptID == nil }.map { Corrections.key($0.merchant) } ?? []
                                   if write({ try $0.settingCategory(rows: ids, to: k) }) {
                                       contribute(Set(keys).map { ($0, k) })
                                       show("Set \(ids.count) expense\(ids.count == 1 ? "" : "s") to \(Categories.label(k)) (remembered).")
                                   }
                               },
                               onExclude: { ids, on in
                                   var skipped = 0
                                   if write({ let r = try $0.settingExcluded(rows: ids, on); skipped = r.skipped; return r.db }) {
                                       show({ let n = ids.count - skipped
                                              let head = on ? (n == 1 ? String(localized: "Own transfer: 1 payment.") : String(localized: "Own transfer: \(n) payments."))
                                                            : (n == 1 ? String(localized: "Counted again: 1 payment.") : String(localized: "Counted again: \(n) payments."))
                                              return head + (skipped > 0 ? String(localized: " \(skipped) on a loan left as they were.") : "") }())
                                   }
                               },
                               onSendToDebt: { keys, rows, deposit in debtKeys = DebtKeys(keys: keys, rows: rows, deposit: deposit) },
                               onUnlinkDebt: { ids, moved in
                                   var n = 0
                                   if write({ let r = try $0.unlinkingRows(ids, moved: moved); n = r.unlinked; return r.db }) {
                                       show(n == 1 ? (moved ? String(localized: "Removed from its loan: 1 payment, now an own transfer.") : String(localized: "Removed from its loan: 1 payment, now counted."))
                                                   : (moved ? String(localized: "Removed from their loans: \(n) payments, now own transfers.") : String(localized: "Removed from their loans: \(n) payments, now counted.")))
                                   }
                               },
                               onSetKind: { ids, k in
                                   if write({ try $0.settingCreditKind(ids: ids, k, remember: true) }) {
                                       show(k.isExcluded ? String(localized: "Filed \(ids.count) as \(k.label), not counted. \(Brand.name) will do the same for these senders from now on.")
                                                          : String(localized: "Filed \(ids.count) as \(k.label). \(Brand.name) will do the same for these senders from now on."))
                                   }
                               },
                               onPickMerchant: { t, k in pick(t, k) },
                               onToggleMerchant: { toggleExcluded($0) },
                               onSortRest: { await autoCategorize(byHand: true) },
                               onCheckNew: { findEditing = false; Task { try? await Task.sleep(for: .milliseconds(450)); checkingImport = true } },
                               onClose: { findEditing = false })
            }
            .modifier(ShareAsk(items: $askingToShare, onAnswer: answerShare))
            .aiConsent(consent)
            .overlay(alignment: .bottom) { bannerLayer(bottom: 72) }
            .sheet(item: $debtKeys) { dk in
                NavigationStack {
                    SendToDebtSheet(keys: dk.keys, rows: dk.rows, deposit: dk.deposit, onLink: { id, newLabel, start, owed, onlyRows in
                        debtKeys = nil
                        var consumed = 0, name = newLabel ?? ""
                        if write({ db in
                            var target = id
                            var next = db
                            if target == nil, let l = newLabel { let made = try db.addingDebt(label: l, amount: start, owed: owed); next = made.db; target = made.id }
                            guard let t = target else { return db }
                            name = next.debts.first { $0.id == t }?.label ?? name
                            if onlyRows { let r = try next.linkingRows(dk.rows, to: t); consumed = r.linked; return r.db }
                            let r = try next.linkingSenders(dk.keys, to: t); consumed = r.consumed; return r.db
                        }) {
                            if onlyRows {
                                show(consumed == 1 ? String(localized: "Put on \(name): 1 payment.")
                                                  : String(localized: "Put on \(name): \(consumed) payments."))
                            } else {
                                show(consumed == 1 ? String(localized: "Added to \(name): 1 payment, and future ones from them too.")
                                                  : String(localized: "Added to \(name): \(consumed) payments, and future ones from them too."))
                            }
                        }
                    }, onCancel: { debtKeys = nil })
                }
            }
            .animation(.snappy, value: banner)
        }
        .overlay(alignment: .bottom) { bannerLayer(bottom: 96) }
        .animation(.snappy, value: banner)
        .sheet(isPresented: $scanningReceipt) {
            NavigationStack {
                ReceiptScanSheet(bank: bank, preload: receiptFile,
                                 onSaved: { scanningReceipt = false; receiptFile = nil; reloadFromStore() },
                                 onCancel: { scanningReceipt = false; receiptFile = nil })
            }
        }
        .onAppear {
            guard case .ready = state else { return }
            if importFile != nil { importingStatement = true } else if receiptFile != nil { scanningReceipt = true }
        }
    }

    /// The checklist's bank row: not started · connected · expired.
    var bankState: String {
        if bank.connections.isEmpty { return String(localized: "not started") }
        return model?.consent?.state == .expired ? "expired" : "connected"
    }

    var model: OverviewModel? { if case .ready(let m) = state { return m } else { return nil } }

    // MARK: Flow 04 — every correction is one store write, then one reload

    /// A7 · `normalizeCurrencies`: rows stored in another currency, in the base one (then the
    /// exclude rules and debt links, as the web runs them after). Rates are asked for only when
    /// such a row exists. Returns how many rows changed.
    @discardableResult
    func convertForeign() async -> Int {
        guard let db = (try? DeviceStore.load()) ?? nil, FX.hasForeign(db) else { return 0 }
        let live = await FXRates.shared.current()
        var n = 0
        write { fresh in
            let r = try fresh.normalizingCurrencies(live: live); n = r.count
            return n > 0 ? try r.db.afterInsert() : fresh
        }
        return n
    }

    /// Load the store fresh, apply `change`, save, reload Overview. False if it failed.
    @discardableResult
    func write(_ change: (JadeDB) throws -> JadeDB) -> Bool {
        do {
            guard let fresh = try DeviceStore.load() else { return false }
            try DeviceStore.save(try change(fresh))
            reloadFromStore()
            return true
        } catch {
            show(String(localized: "Nothing was changed: \(error.localizedDescription)"))
            return false
        }
    }

    /// The confirmation, wherever it is drawn: on the root, and again inside any sheet that
    /// would otherwise hide it.
    @ViewBuilder func bannerLayer(bottom: CGFloat) -> some View {
        if let banner {
            BannerView(banner: banner) { let u = undo; self.banner = nil; undo = nil; u?() }
                .padding(.bottom, bottom)
                .accessibilityAction(named: Text("Dismiss")) { self.banner = nil; undo = nil }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: banner.id) {
                    guard !A11y.voiceOver else { return }   // no time limit under VoiceOver (WCAG 2.2.1)
                    try? await Task.sleep(for: .seconds(banner.undoLabel == nil ? 4 : 6.5))
                    if self.banner?.id == banner.id { withAnimation { self.banner = nil; undo = nil } }
                }
        }
    }

    func show(_ message: String, label: String? = nil, undo action: (() -> Void)? = nil) {
        undo = action
        banner = Banner(message: message, undoLabel: action == nil ? nil : label ?? String(localized: "Undo"))
        A11y.announce(action == nil ? message : message + String(localized: ", Undo available"))
    }

    /// `pickMerchantCategory`: snapshot, write, then ONE banner saying both things —
    /// the rule just written (Flow 04's promise) and the way back out of it.
    func pick(_ t: PickTarget, _ category: String) {
        guard category != t.current, let fresh = try? DeviceStore.load() else { return }
        let snap = fresh.merchantSnapshot(key: t.key, label: t.label)
        if write({ try $0.settingMerchantCategory(key: t.key, to: category) }) {
            contribute([(t.key, category)])
            show(String(localized: "Saved. \(Brand.name) will put \(t.label) in \(Categories.label(category)) from now on.")) {
                if write({ try $0.restoring(snap) }) { show("Put \(t.label) back.") }
            }
        }
    }

    /// A row was tapped (Overview Recent, History, search): a split purchase opens its sheet, anything else the C5 control.
    func correct(_ tx: JadeCore.Transaction) {
        if let r = tx.receiptID { purchasing = PurchaseTarget(id: r); return }
        picking = PickTarget(key: Corrections.key(tx.merchant), label: tx.merchant.isEmpty ? String(localized: "Unknown") : tx.merchant, current: tx.category, txID: tx.id, tx: tx)
    }

    /// Check what came in, select mode: one category for every ticked merchant, one banner, one Undo.
    func pickMany(_ outs: [ImportReview.Out], _ category: String) {
        guard !outs.isEmpty else { return }
        var undo: (snaps: [Corrections.Snapshot], moved: [String])?
        if write({ db in let r = try db.settingCategory(merchants: outs, to: category); undo = (r.snaps, r.wereMoved); return r.db }), let undo {
            contribute(outs.map { ($0.key, category) })
            let ids = Set(outs.map(\.id))
            show(outs.count == 1 ? String(localized: "1 merchant in \(Categories.label(category)). Remembered.")
                                 : String(localized: "\(outs.count) merchants in \(Categories.label(category)). Remembered.")) {
                if write({ try $0.undoingBulk(undo.snaps, wereMoved: undo.moved, ids: ids) }) { show(String(localized: "Put them back.")) }
            }
        }
    }

    /// Money in, select mode: one kind for every ticked sender. Undo restores the store as it was a moment ago.
    func kindMany(_ ins: [ImportReview.In], _ kind: CreditKind) {
        guard !ins.isEmpty, let before = (try? DeviceStore.load()) ?? nil else { return }
        if write({ try $0.settingCreditKind(senders: ins, kind) }) {
            let msg = kind.isExcluded
                ? (ins.count == 1 ? String(localized: "1 sender: \(kind.label), not counted. Remembered.") : String(localized: "\(ins.count) senders: \(kind.label), not counted. Remembered."))
                : (ins.count == 1 ? String(localized: "1 sender: \(kind.label). Remembered.") : String(localized: "\(ins.count) senders: \(kind.label). Remembered."))
            show(msg) {
                if write({ _ in before }) { show(String(localized: "Put them back.")) }
            }
        }
    }

    func moveMany(_ outs: [ImportReview.Out]) {
        guard !outs.isEmpty else { return }
        let was = Set(((try? DeviceStore.load()) ?? nil).map { db in outs.filter { db.isMerchantExcluded($0.key) }.map(\.key) } ?? [])
        if write({ try $0.settingMoved(merchants: outs, true) }) {
            show(outs.count == 1 ? String(localized: "1 merchant: own transfer, not counted.") : String(localized: "\(outs.count) merchants: own transfers, not counted.")) {
                write { db in try db.settingMoved(merchants: outs.filter { !was.contains($0.key) }, false) }
            }
        }
    }

    /// B5/B6: one payment's category, no merchant rule. Undo puts its old category back.
    func pickOne(_ tx: JadeCore.Transaction, _ category: String) {
        let was = ((try? DeviceStore.load()) ?? nil)?.transactions.first { $0.id == tx.id }?.category ?? tx.category
        guard category != was else { return }
        if write({ try $0.settingCategory(transactionIDs: [tx.id], to: category) }) {
            refreshPicking(tx.id)
            show(String(localized: "Changed this payment to \(Categories.label(category)).")) {
                if write({ try $0.settingCategory(transactionIDs: [tx.id], to: was) }) { refreshPicking(tx.id); show(String(localized: "Put it back.")) }
            }
        }
    }

    /// The open payment sheet shows the payment as it is now (same id, so the sheet stays up).
    private func refreshPicking(_ txID: String) {
        guard let t = picking, t.tx?.id == txID,
              let fresh = ((try? DeviceStore.load()) ?? nil)?.transactions.first(where: { $0.id == txID }) else { return }
        picking = PickTarget(key: t.key, label: t.label, current: t.current, txID: t.txID, tx: fresh)
    }

    /// B5/B6: one payment moved or counted again, no merchant rule.
    func moveOne(_ tx: JadeCore.Transaction, _ on: Bool) {
        let was = (((try? DeviceStore.load()) ?? nil)?.transactions.first { $0.id == tx.id }?.excluded ?? tx.excluded) == true
        if write({ try $0.settingPaymentExcluded(id: tx.id, on) }) {
            refreshPicking(tx.id)
            show(on ? String(localized: "This payment is an own transfer, not counted.") : String(localized: "This payment counts as money out again.")) {
                if write({ try $0.settingPaymentExcluded(id: tx.id, was) }) { refreshPicking(tx.id) }
            }
        }
    }

    /// B5/B6: one payment deleted, with Undo. A deleted payment is not brought back by a re-sync or re-import.
    func deleteOne(_ tx: JadeCore.Transaction) {
        var removed: RemovedPayment?
        if write({ db in let r = try db.deletingPayment(id: tx.id); removed = r.removed; return r.db }), let removed {
            show(String(localized: "Payment deleted.")) {
                if write({ try $0.restoringPayment(removed) }) { show(String(localized: "Payment restored.")) }
            }
        }
    }

    /// Flow 12: one line to another category. The purchase's category rows are rewritten in the same write; Undo puts the
    /// receipt's rows and lines back exactly as they were.
    func movePurchaseLine(_ receipt: String, _ line: String, to category: String) {
        guard let fresh = try? DeviceStore.load() else { return }
        let snap = fresh.snapshot(ofPurchase: receipt)
        if write({ try $0.moving(line: line, to: category) }) {
            show(String(localized: "Now in \(Categories.label(category))."), undo: {
                if write({ try $0.restoring(purchase: snap) }) { show(String(localized: "Put the line back.")) }
            })
        }
    }

    /// Flow 12: one receipt line into the Smart Shop pantry, with Undo. Smart Shop off: still written, and the banner says where to see it.
    func addPurchaseLineToPantry(_ line: String) {
        guard let fresh = (try? DeviceStore.load()) ?? nil else { return }
        let snap = fresh.pantrySnapshot
        var isNew = true
        guard write({ db in guard let r = try db.addingToPantry(line: line) else { return db }; isNew = r.isNew; return r.db }) else { return }
        let shopOn = fresh.enabledModules.contains("shop")
        let msg = isNew ? String(localized: "Added to your pantry.") : String(localized: "Logged in your pantry.")
        show(shopOn ? msg : msg + " " + String(localized: "Turn on Smart Shop in Settings → Modules to see it."), undo: {
            if write({ try $0.restoring(pantry: snap) }) { show(String(localized: "Taken out of your pantry again.")) }
        })
    }

    func deletePurchase(_ receipt: String) {
        guard let fresh = try? DeviceStore.load() else { return }
        let snap = fresh.snapshot(ofPurchase: receipt)
        if write({ try $0.deleting(purchase: receipt) }) {
            purchasing = nil
            show(String(localized: "Purchase deleted."), undo: {
                if write({ try $0.restoring(purchase: snap).applyingReconciliation() }) { show(String(localized: "Purchase restored.")) }
            })
        }
    }

    /// Flow 12: the purchase sheet's "counted once" line and its Unlink, for a receipt or the bank row it absorbed.
    func settlement(for t: PickTarget) -> (line: String, onUnlink: () -> Void)? {
        guard let id = t.txID, let db = (try? DeviceStore.load()) ?? nil, let s = db.settlement(of: id) else { return nil }
        let line: String
        switch s {
        case .receipt(let booked): line = String(localized: "Paid by card, booked \(DayText.short(booked)) · counted once")
        case .bank(let m): line = String(localized: "Counted in your \(m) receipt")
        case .copyOfBank: line = String(localized: "Also in your bank sync · counted once")
        case .alsoImported: line = String(localized: "Also in a statement you imported · counted once")
        }
        return (line, { picking = nil; write { try $0.unlinking(receiptID: id).unlinking(bankIDs: [id]) }; show(String(localized: "Unlinked. Both are counted until you link them again.")) })
    }

    func toggleExcluded(_ t: PickTarget) {
        guard let fresh = try? DeviceStore.load() else { return }
        let was = fresh.isMerchantExcluded(t.key)
        if write({ try $0.settingMerchantExcluded(t.key, !was) }) {
            show(was ? String(localized: "Counting \(t.label) again.") : String(localized: "Not counting \(t.label), now or in future imports.")) {
                write { try $0.settingMerchantExcluded(t.key, was) }
            }
        }
    }

    static func debugFile(_ flag: String) -> URL? {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: flag), i + 1 < a.count { return URL(fileURLWithPath: a[i + 1]) }
        #endif
        return nil
    }

    var tabs: some View {
        TabView(selection: Binding(get: { selection.current }, set: { selection.current = $0 })) {
            ForEach(nav, id: \.tab) { item in
                let t = item.tab, present = item.present
                NavigationStack {
                    VStack(spacing: 0) {
                        if sampleModel != nil { SampleDataBanner() }
                        if inDemo { DemoBanner(onStory: playDemoStory, onLeave: leaveDemo) }
                        if case .group(let g) = t {
                            let pick = groupPick[g].flatMap { present.contains($0) ? $0 : nil } ?? present[0]
                            // The chips are the page's first row (GroupHeaderRow), so they scroll with it. As a
                            // sibling above the List they froze while the List rubber-banded beneath them, and the
                            // large title never collapsed (Karan's recording, 2026-10-23: History, Watchlist).
                            content(for: Tab(view: pick))
                                .environment(\.groupHeader, GroupHeader(present: present, selection: pick) { v in groupPick[g] = v; GroupPick.save(groupPick) })
                        } else {
                            content(for: t)
                        }
                    }
                }
                .tabItem { Label(t.title, systemImage: t.icon) }
                .tag(t)
            }
        }
        .tint(Jade.accent)
        .font(.jade(size: 17))
        // Flow 05 §3: the bar sits on the screens where people ask, not on
        // History (it gets its own field), Settings or the Log. Never on
        // sample data, whose numbers are nobody's to ask about.
        .modifier(AskOnOverview(selection: selection, hasRealData: hasRealData) { asking = true })
        .sheet(isPresented: $asking) {
            NavigationStack {
                AskSheet(model: ask) { asking = false }
            }
        }
        .sheet(isPresented: $connecting, onDismiss: {
            // Flow 02's escape: the statement sheet opens once the bank sheet has gone
            if importInstead { importInstead = false; importingStatement = true }
        }) {
            NavigationStack {
                ConnectBankFlow(model: bank, onImport: { importInstead = true; connecting = false }) { connecting = false }
            }
        }
        .sheet(isPresented: $showingAccounts, onDismiss: reloadFromStore) {
            NavigationStack { AccountsSheet(bank: bank, revision: revision, write: { write($0) }) { showingAccounts = false } }
        }
        .task {
            // Web `autoSyncIfStale`: a silent sync when the newest bank data is
            // 6h+ old. Never on sample data — those numbers are not anyone's.
            guard sampleModel == nil else { return }
            bank.onStoreChanged = { reviewPending = true; reloadFromStore(); Task { await autoCategorize(); offerImportReview(); reviewPending = false } }
            ask.onStoreChanged = { reloadFromStore() }
            closeCycles()
            dedupeCategoryColors()
            repairGuessedTransfers(); repairHiddenMoney()
            publishWidget()
            if recap == nil, !lockAfterDoor, AppLock.shared.offerDue { offeringLock = true }
            await convertForeign()   // A7: the web converts foreign rows on every open
            await bank.refresh()
            Task { await recapCheckin() }
            if BankRail.isStale(bank.connections, now: Date()) { await bank.sync(silently: true) }
            // Overview's bank total: balances older than six hours refresh quietly, as Savings does
            if let db = (try? DeviceStore.load()) ?? nil, Savings.balancesStale(Savings.accounts(db), now: Date()),
               await bank.refreshBalances() { reloadFromStore() }
        }
        .onChange(of: [connecting, importingStatement, adding, checkingImport, reviewPending]) { _, open in
            // the setup's door is done or closed: now the Face ID offer (a bank sheet may hand over to the importer, so wait a beat)
            guard lockAfterDoor, !open.contains(true), !importInstead else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                guard lockAfterDoor, !connecting, !importingStatement, !adding, !importInstead, !checkingImport, !reviewPending else { return }   // after the import review too
                lockAfterDoor = false
                if AppLock.shared.offerDue { offeringLock = true }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, p in
            if p == .active { Appearance.apply() }   // H2: the app's own light/dark choice
            // G8 rung A: targets are checked when the app opens (Max; public tickers only)
            guard sampleModel == nil else { return }
            if p == .active { Task { await PriceAlerts.shared.sweep(bank: bank, write: { write($0) }); await NudgeScheduler.reschedule() } }
            // H4: rebuilt on leaving too, so the edge nudge and the amounts carry this visit's spending
            if p == .background { PriceAlerts.shared.scheduleBackground(); publishWidget(); Task { await NudgeScheduler.reschedule() } }
        }
        .task(id: IncomingURL.shared.url) {
            // Flow 02: the bank's return, when it came back outside the web-auth sheet.
            guard sampleModel == nil, let url = IncomingURL.shared.take() else { return }
            // A5: an expense link opens the add sheet pre-filled; it never writes by itself
            // the loaded model already holds the currency; only read the store when there is none
            let stored = model == nil ? ((try? DeviceStore.load()) ?? nil)?.profile : nil
            if case .addExpense(let amount, let note)? = DeepLink.parse(url, currency: model?.currencyCode ?? stored?.currency) {
                guard hasRealData || stored != nil else { return }
                prefill = (amount, note); adding = true
                return
            }
            guard bank.accepts(url) else { return }
            connecting = true
            await bank.receive(url)
        }
        .task(id: revision) { await treatCheck() }
        // walk finding 9: at the largest text the half-height sheet showed no button; open it full height there
        .sheet(isPresented: $offeringLock) { LockOptInSheet { offeringLock = false }.presentationDetents(rootTypeSize.isAccessibilitySize ? [.large] : [.medium, .large]) }
        .recapCover(item: $recap) { r in
            RecapView(cards: r.cards, mood: r.mood, prose: r.prose, harvest: r.harvest, treeH: r.treeH,
                      onMood: { v in if write({ try $0.savingMood(v, cycle: r.id) }) { recap?.mood = v } },
                      onDone: { RecapSeen.mark(r.id); recap = nil })   // dismissing mid-way counts as seen
        }
        .sheet(isPresented: $replacing) {
            NavigationStack {
                ImportFlow(origin: .replacing, onCancel: { replacing = false }) { model in
                    state = .ready(model)
                    replacing = false
                }
            }
        }
    }

    /// C3: after an import or a sync, files what the import could not — merchants still in
    /// "other" and money in nobody has decided: the crowd's cached answers, then Apple's
    /// on-device model (works signed out, sends nothing), then the edge function for what
    /// is left when signed in. A gate or network failure says nothing (the review card and
    /// Find & edit still do it by hand).
    /// `byHand`: from Find & edit's button, which says so when nothing could be done.
    func autoCategorize(byHand: Bool = false) async {
        guard sampleModel == nil, let db = (try? DeviceStore.load()) ?? nil, !Categorize.pending(db).isEmpty else { return }
        // D-legal-5: a tap asks first (S1); after an import the cloud step is skipped unless allowed
        if byHand, bank.session != nil, !(await consent.ensure(.sort)) { return }
        guard let out = try? await Categorize.run(db: db, client: bank.session != nil ? bank.client : nil, local: OnDeviceCategorizer()),
              let fresh = (try? DeviceStore.load()) ?? nil, fresh.plaintext == db.plaintext   // nothing changed meanwhile
        else {
            if byHand { show(String(localized: "Couldn’t sort them just now. Try again in a moment, or set them by hand.")) }
            return
        }
        do { try DeviceStore.save(out.db) } catch { return }
        reloadFromStore()
        let left = Categorize.pending(out.db).count
        if !byHand, left > 0, bank.session != nil, !Demo.isOn, !AiConsent.isAllowed(.sort) {
            // S6: one quiet line per import; the button is the tap that may ask
            show(String(localized: "\(out.summary.sentence()) \(left) still unsorted."), label: String(localized: "Sort with AI")) {
                Task { await autoCategorize(byHand: true) }
            }
            return
        }
        show(String(localized: "\(out.summary.sentence()) Change anything in Find & edit."))
    }

    /// D6, on every reload: first the guilt-free tag (one row, once per treat), then — once a
    /// launch — whether a treat is earned. Apple's model picks it on the phone; the edge
    /// function only when that cannot and the user is signed in (names + categories only).
    /// Showing one arms the 7-day cooldown, as on the web.
    func treatCheck() async {
        guard sampleModel == nil, hasRealData, var db = (try? DeviceStore.load()) ?? nil else { return }
        var rec = TreatStore.load()
        if let id = Treat.absolution(record: rec, transactions: db.transactions), let next = try? db.settingTreatOK(transactionID: id) {
            rec?.tagged = id; TreatStore.save(rec!)   // mark first: never tag twice
            if (try? DeviceStore.save(next)) != nil { db = next; reloadFromStore() }
        }
        guard !treatAsked else { return }
        treatAsked = true
        let today = CalendarDay.today(), now = Date()
        guard let ask = Treat.ask(db: db, record: rec, today: today, now: now) else { return }
        var found: Treat.Suggestion?
        let local = OnDeviceTreat()
        if !Demo.isOn, local.isAvailable, let raw = await local.suggest(ask) { found = Treat.clean(raw, ask: ask) }
        #if DEBUG
        // the simulator's model service fails: a canned answer, through the same gate and sanitiser
        if ProcessInfo.processInfo.arguments.contains("-JadeDemoTreat") {
            found = Treat.clean(.init(treat: String(localized: "A slice at Pizza Mari"), emoji: "🍕", estPrice: 4.5, reason: String(localized: "you keep going back to Pizza Mari"), category: "eating_out"), ask: ask)
        }
        #endif
        if found == nil, bank.session != nil, let data = try? await bank.client.invoke("suggest-treat", body: ask.body, masking: Mask(db: db)) {
            found = Treat.parse(data, ask: ask)
        }
        guard let found, let p = db.profile else { return }
        TreatStore.save(Treat.Record(ts: now.timeIntervalSince1970 * 1000,
                                     cycleStart: CycleBounds.offset(0, rule: db.cycleRule, today: today).start.iso,
                                     category: found.category, cap: ask.cap))
        treat = found
    }

    /// D7: one `ask-finly` call with `kind: "cycle_check"` (its own gate). Signed out, the
    /// Ask sheet's sign-in comes up first, as for a question.
    func runSummary(force: Bool) async {
        if case .loading = summary { return }
        guard let db = (try? DeviceStore.load()) ?? nil, let p = db.profile else { return }
        let today = CalendarDay.today()
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let spent = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: Budget(profile: p), categoryKeys: db.categoryKeys).spent
        if !force, let c = CycleSummary.valid(db.cycleSummary, today: today, cycleStart: bounds.start.iso, spent: spent, extra: db.extraBudget(for: bounds)) {
            summary = .done(c.text); return
        }
        guard bank.session != nil else { ask.needsSignIn = true; asking = true; return }
        guard let context = AskContext.build(db: db, today: today) else { return }
        guard await consent.ensure(.ask) else { return }   // D-legal-5: Not now leaves the card as it is
        summary = .loading
        do {
            let raw = try await AskAPI(client: bank.client).ask(question: CycleSummary.question, history: [], context: context, kind: "cycle_check", db: db)
            let text = CycleSummary.clean(raw)
            guard !text.isEmpty else { summary = .error(String(localized: "No answer came back.")); return }
            let c = CycleSummary.Cached(date: today.iso, cycleStart: bounds.start.iso, spent: (spent * 100).rounded() / 100, text: text, extra: db.extraBudget(for: bounds))
            if let fresh = (try? DeviceStore.load()) ?? nil, let next = try? fresh.settingCycleSummary(c) { try? DeviceStore.save(next) }
            summary = .done(text)
        } catch CloudError.gate(let g) {
            summary = .gate(g)
        } catch CloudError.notSignedIn {
            summary = .idle; ask.needsSignIn = true; asking = true
        } catch {
            summary = .error(String(localized: "Could not reach \(Brand.name): \(BankRail.message(for: error))"))
        }
    }

    /// "Continue in chat": a new saved conversation that starts with the question and the read,
    /// so a follow-up keeps the whole context.
    func summaryToChat(_ text: String) {
        guard let fresh = (try? DeviceStore.load()) ?? nil,
              let out = try? fresh.savingChat(id: nil, created: nil, messages: [ChatMessage(role: "user", text: CycleSummary.question),
                                                                              ChatMessage(role: "ai", text: text)]),
              (try? DeviceStore.save(out.db)) != nil else { return }
        ask.reload(); ask.open(out.thread)
        asking = true
    }

    /// D-founder-26: once per device, un-hide what the old rules hid without a reason the user can see.
    func repairHiddenMoney() {
        let flag = "jade.nohidden.v1"
        guard sampleModel == nil, !UserDefaults.standard.bool(forKey: flag), let db = (try? DeviceStore.load()) ?? nil else { return }
        if let fixed = try? db.unhidingLoansAndRepayments(), fixed.plaintext != db.plaintext, (try? DeviceStore.save(fixed)) != nil { reloadFromStore() }
        UserDefaults.standard.set(true, forKey: flag)
    }

    /// C7: the web's one-off repair — two categories stuck on one colour read as one wedge.
    /// Once per device (the web's `finly_catcolors_v1`); a duplicate chosen later is left alone.
    func dedupeCategoryColors() {
        let flag = "jade.catcolors.v1"
        guard sampleModel == nil, !UserDefaults.standard.bool(forKey: flag), let db = (try? DeviceStore.load()) ?? nil else { return }
        if let fixed = try? db.dedupingCategoryColors(), fixed.plaintext != db.plaintext, (try? DeviceStore.save(fixed)) != nil { reloadFromStore() }
        UserDefaults.standard.set(true, forKey: flag)
    }

    /// C2: a category the USER set, offered to the crowd — filtered here (people, the user's
    /// own name, only built-in categories, only while sharing is on) and again on the server.
    /// E10: the answer to the one-time question; yes shares the fix that prompted it
    func answerShare(_ yes: Bool, _ items: [(String, String)]) {
        if write({ try $0.settingSharesMerchants(yes) }), yes { contribute(items) }
    }

    func contribute(_ items: [(String, String)]) {
        guard bank.session != nil, let db = (try? DeviceStore.load()) ?? nil else { return }
        // D-founder-33 / E10: off by default; the first fix asks once
        if !db.sharesMerchantsAsked { askingToShare = items; return }
        let client = bank.client
        Task { await Crowd.contribute(items.map { (key: $0.0, category: $0.1) }, db: db, client: client) }
    }

    /// Flow 06: close every cycle that ended since the last open (each written once, never
    /// recomputed), then show exactly ONE recap — the most recent. Local and free, and it
    /// runs before any network call, so nothing can stop it appearing.
    func closeCycles() {
        guard var db = (try? DeviceStore.load()) ?? nil else { return }
        // money moved to your own accounts, and card bills a card statement covers, stop counting before a cycle closes on them
        if let c = try? db.applyingMoved().applyingCardBills(), c.plaintext != db.plaintext, (try? DeviceStore.save(c)) != nil { db = c; reloadFromStore() }
        var now = db
        if let c = try? db.closingPastCycles(), c.plaintext != db.plaintext, (try? DeviceStore.save(c)) != nil { now = c }
        guard let r = Recap.pending(now.cycleHistory, seen: RecapSeen.value) else { return }
        recap = PendingRecap(id: r.start,
                             cards: Recap.cards(for: r, history: now.cycleHistory, transactions: now.transactions,
                                                currency: AskContext.currencySymbol(now.profile?.currency)),
                             mood: now.moodLog.first { $0.cycle == r.start }?.mood,
                             prose: now.recapCheckin(cycle: r.start),
                             harvest: Recap.harvest(for: r, currency: AskContext.currencySymbol(now.profile?.currency), code: now.profile?.currency),
                             treeH: Savings.health(now).h)
    }

    /// D8: card 1's prose, fetched while the recap already plays. Signed in only (no sign-in
    /// prompt over a recap), D7's `cycle_check` gate; a gate, an error or offline shows nothing.
    func recapCheckin() async {
        guard let r = recap, r.prose == nil, let db = (try? DeviceStore.load()) ?? nil,
              let row = db.cycleHistory.first(where: { $0.start == r.id }) else { return }
        var text: String?
        #if DEBUG
        // the simulator is signed out: a canned answer, through the same cleaner and cache
        if ProcessInfo.processInfo.arguments.contains("-JadeDemoCheckin") {
            text = String(localized: "A calm cycle. Groceries were your biggest movable cost, so a set list before the weekly shop is the easiest place to find room. Try one no-spend weekend this cycle.")
        }
        #endif
        if text == nil, bank.session != nil, let context = AskContext.build(db: db, today: .today()),
           let raw = try? await AskAPI(client: bank.client).ask(question: Recap.checkinQuestion(for: row), history: [], context: context, kind: "cycle_check", db: db) {
            text = CycleSummary.clean(raw)
        }
        guard let text, !text.isEmpty else { return }
        if let fresh = (try? DeviceStore.load()) ?? nil, let next = try? fresh.settingRecapCheckin(text, cycle: r.id) { try? DeviceStore.save(next) }
        if recap?.id == r.id { recap?.prose = text }
    }

    // MARK: A4 — the demo

    /// The sample budget in memory (never on disk), then the app opens on it as on a store.
    func enterDemo() {
        do { try Demo.start() } catch { return }
        inDemo = true
        #if DEBUG
        // Flow 12: the demo receipt's card payment, €2 more (a tip) two days later — never auto-linked, so the purchase
        // sheet offers "Link to a bank payment"
        if ProcessInfo.processInfo.arguments.contains("-JadeDemoBankTip"), let db = (try? DeviceStore.load()) ?? nil,
           let p = Purchases.collapse(db.transactions).first(where: { $0.parts > 1 })?.tx, let d = CalendarDay(iso: p.date) {
            _ = try? DeviceStore.save(db.inserting(transactions: [NewTransaction(date: CalendarDay(serial: d.serial + 2).iso, merchant: "BILLA DANKT 1234 WIEN",
                                                                               amount: p.amount + 2, category: "groceries", source: "bank", currency: "EUR")], incomes: [], userID: nil))
        }
        #endif
        tab = .overview
        reloadFromStore()
        ask.reload()
    }

    /// Back to the welcome, with nothing of the demo left: its store, the session-only caches
    /// (prices, reads, the treat, the summary, the open chat) and the preferences it changed.
    func leaveDemo() {
        recap = nil; asking = false; treat = nil; treatAsked = false; summary = .idle; banner = nil; undo = nil; reviewDismissedAt = nil
        Demo.end()
        inDemo = false
        Appearance.apply()
        MarketCache.shared.forgetDemo()
        PriceAlerts.shared.reload()
        ask.newChat()
        ask.reload()
        setup = SetupStore.load()
        groupPick = GroupPick.load()
        tab = .overview
        reloadFromStore()
        Task { await bank.refresh() }
    }

    /// `demoPlayRecap`: the most recent closed cycle's recap, again.
    func playDemoStory() {
        guard let db = (try? DeviceStore.load()) ?? nil, let r = db.cycleHistory.max(by: { $0.start < $1.start }) else { return }
        let cur = AskContext.currencySymbol(db.profile?.currency)
        recap = PendingRecap(id: r.start, cards: Recap.cards(for: r, history: db.cycleHistory, transactions: db.transactions, currency: cur),
                             mood: db.moodLog.first { $0.cycle == r.start }?.mood, prose: db.recapCheckin(cycle: r.start),
                             harvest: Recap.harvest(for: r, currency: cur, code: db.profile?.currency), treeH: Savings.health(db).h)
    }

    /// Rebuilds the Overview from disk after the bank rail wrote to the store.
    func reloadFromStore() {
        guard sampleModel == nil else { return }
        state = AppState.initial()
        modules = Self.storedModules()
        revision += 1
        // a module switched on or off can move the open tab into a group, or take it away
        if !nav.contains(where: { $0.tab == tab }) {
            if case .module(let m) = tab { go("mod_" + m) } else if tab == .history { go("history") } else { tab = .overview }
        }
        publishWidget()
    }

    /// D-founder-19: after an import or a sync, open the review when something is unconfirmed that
    /// the person has not already put off with "Later". Never over sample data or the demo.
    func offerImportReview() {
        guard sampleModel == nil, hasRealData, !Demo.isOn, !checkingImport,
              let db = (try? DeviceStore.load()) ?? nil else { return }
        let keys = ImportReview.build(db).keys
        if !keys.subtracting(ImportReviewDeferral.keys).isEmpty { checkingImport = true }
    }

    /// D-founder-19, once per phone: money in that the phone itself filed as an own transfer (the
    /// old name rule) is undecided again, so the import review shows it and salary counts.
    func repairGuessedTransfers() {
        let flag = "jade.repair.guessedTransfers.v1"
        guard sampleModel == nil, !UserDefaults.standard.bool(forKey: flag) else { return }
        var n = 0
        if write({ let r = try $0.undecidingGuessedTransfers(); n = r.count; return r.db }) {
            UserDefaults.standard.set(true, forKey: flag)
            if n > 0 { Task { await autoCategorize(); offerImportReview() } }
        }
    }

    /// H6: the widget follows the hero. Real data only; sample and demo numbers never leave.
    func publishWidget() {
        guard sampleModel == nil, case .ready(let m) = state else { return }
        WidgetPublisher.publish(m)
    }

    var hasRealData: Bool { if case .ready = state { return true } else { return false } }

    @ViewBuilder func content(for t: Tab) -> some View {
        switch t {
        case .overview:
            switch state {
            case .sample(let m):
                OverviewScreen(model: m) { replacing = true }
            case .ready(let m):
                // B7: a statement user gets the statement importer, a bank user a sync; never Restore backup
                OverviewScreen(model: m, onImportAgain: { if m.freshness.source == .bank { Task { await bank.sync() } } else { importingStatement = true } },
                               setup: setup.cardNeeded(hasProfile: true, transactionCount: m.transactionCount, cycleStart: m.days.start.iso)
                                   ? (open: { setupOpen = true }, dismiss: { SetupStore.dismiss(cycleStart: m.days.start.iso); setup = SetupStore.load() })
                                   : nil,
                               review: (m.unplaced.reviewDue && (reviewDismissedAt.map { m.transactionCount > $0 } ?? true))
                                   ? (open: { reviewing = true }, dismiss: { reviewDismissedAt = m.transactionCount })
                                   : nil,
                               paydayAsk: m.paydaySuggestion.flatMap { d -> (day: Int, current: Int, yes: () -> Void, keep: () -> Void)? in
                                   guard !PaydayAskStore.answered(d, in: paydayAnswered) else { return nil }
                                   return (day: d, current: m.cycleDay,
                                           yes: { paydayAnswered = PaydayAskStore.answer(d); write { try $0.settingProfileFields(["cycle_day": .number(Double(d))]) } },
                                           keep: { paydayAnswered = PaydayAskStore.answer(d) })
                               },
                               onReconcile: m.reconcile.map { p in
                                   (yes: { write { try $0.linking([(receipt: p.receipt.id, bank: p.bank.id)]) }; show(String(localized: "Counted once.")) },
                                    no: { write { try $0.decliningLink(receipt: p.receipt.id, bank: p.bank.id) } })
                               },
                               onAdd: { kind in
                                   switch kind {
                                   case .manual: adding = true
                                   case .receipt: scanningReceipt = true
                                   case .statement: importingStatement = true
                                   }
                               },
                               onCorrect: { tx in
                                   correct(tx)
                               },
                               onSeeAll: { go("history") },
                               treat: treat, onDismissTreat: { treat = nil },
                               onWelcomeBack: (update: {
                                   if m.lapse?.source == .bank { bank.begin(renewing: m.consent?.offersReconnect == true ? m.consent : nil); connecting = true } else { importingStatement = true }
                               }, fresh: { setupOpen = true }),
                               onBankTotal: { if nav.contains(where: { $0.present.contains("mod_savings") }) { go("mod_savings") } else { showingAccounts = true } },
                               onReconnect: { c in bank.begin(renewing: c); connecting = true },
                               onConnectBank: { bank.begin(); connecting = true },
                               summary: summary,
                               onSummary: (run: { force in Task { await runSummary(force: force) } }, toChat: summaryToChat),
                               write: { write($0) }, onAddPayment: { name, amount in prefill = (amount, name); adding = true })
            case .needsImport:
                // Inline, with no way to dismiss it: there is no screen behind
                // this one until a file has been opened.
                ImportFlow { model in state = .ready(model) }
            case .broken(let why):
                BrokenStore(why: why) { replacing = true }
            }
        case .settings:
            SettingsScreen(hasStore: DeviceStore.hasStore, bank: bank, revision: revision, write: { write($0) },
                           onConnect: { bank.begin(); connecting = true },
                           onImport: { importingStatement = true },
                           onReplace: { replacing = true },
                           onClear: eraseEverything)
        case .chats:
            ChatsScreen(model: ask, revision: revision) { asking = true }
        case .history:
            switch state {
            case .ready:
                // A question typed here opens the same Ask sheet the bar does.
                HistoryScreen(revision: revision, onAsk: { q in
                    asking = true
                    Task { await ask.ask(q) }
                }, onCorrect: { tx in
                    correct(tx)
                }, onFindEdit: { findEditing = true }, onDoor: { d in
                    switch d {   // the same four doors as Overview's setup list
                    case .bank: bank.begin(); connecting = true
                    case .statement: importingStatement = true
                    case .receipt: scanningReceipt = true
                    case .manual: adding = true
                    }
                })
            default:
                NotBuiltYet(tab: t)
            }
        case .module("debt"):
            // the one module with a native screen so far (G11's, also under Settings → Debts)
            DebtsScreen(revision: revision, write: { write($0) })
        case .module("plan"):
            PlanScreen(revision: revision, write: { write($0) }, onAsk: { q in
                asking = true
                Task { await ask.ask(q) }
            }, onAddPayment: { name, amount in prefill = (amount, name); adding = true })
        case .module("shop"):
            ShopScreen(revision: revision, write: { write($0) })
        case .module("savings"):
            SavingsScreen(revision: revision, bank: bank, write: { write($0) })
        case .module("portfolio"):
            PortfolioScreen(revision: revision, bank: bank, write: { write($0) })
        case .module("watchlist"):
            WatchlistScreen(revision: revision, bank: bank, write: { write($0) })
        case .module("subscriptions"):
            SubscriptionsScreen(revision: revision, write: { write($0) })
        case .module(let m):
            ModuleComingScreen(id: m)
        default:
            NotBuiltYet(tab: t)
        }
    }
}

struct BrokenStore: View {
    let why: String
    let onImport: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.trianglebadge.exclamationmark")
                .font(.jade(size: 32)).foregroundStyle(Jade.warn)
            Text("Can't open the data on this device")
                .font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
            Text(why).multilineTextAlignment(.center)
                .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            Button("Import a backup", action: onImport)
                .font(.jade(size: 14, weight: .semibold))
                .foregroundStyle(Jade.accent)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Jade.bg)
        .navigationTitle("Overview")
    }
}

struct SettingsScreen: View {
    let hasStore: Bool
    let bank: BankModel
    var revision = 0
    var write: ((JadeDB) throws -> JadeDB) -> Bool = { _ in false }
    let onConnect: () -> Void
    let onImport: () -> Void
    let onReplace: () -> Void
    let onClear: () -> Void
    @State private var confirming = false
    /// A3: the portable backup, and the plain CSV for a person to read.
    @State private var exporting = false
    /// H5: the web's "data only — keep my setup" reset.
    @State private var confirmingDataReset = false
    /// "Start fresh, keep my banks": the same, but the connections stay and fetch their history again.
    @State private var confirmingFreshStart = false
    @State private var csvFile: ShareFile?

    var body: some View {
        List {
            Group {
                // A bank needs a budget to land in: until Flow 01 is native, the
                // profile comes from an imported backup, so the rail waits for one.
                if hasStore { BankConnectionsSection(model: bank, onAdd: onConnect) }
                if hasStore {
                    // H1: the budget the hero is built on, and who it is for
                    Section {
                        NavigationLink(String(localized: "Budget")) { BudgetSettingsScreen(write: write) }
                        NavigationLink(String(localized: "Profile")) { ProfileSettingsScreen(write: write) }
                    }
                    Section {
                        NavigationLink(String(localized: "Modules")) { ModulesSettingsScreen(revision: revision, write: write) }
                        NavigationLink(String(localized: "Loans")) { DebtsScreen(revision: revision, write: write) }
                        NavigationLink(String(localized: "Categories")) { CategoriesScreen(revision: revision, write: write) }
                        NavigationLink(String(localized: "Notifications")) { NotificationsSettingsScreen(bank: bank, write: write) }
                    }
                    AccountSection(bank: bank, onErase: onClear)
                    LockSection()
                    if !Demo.isOn {
                        // D-legal-5 / Flow 14 S5
                        Section {
                            NavigationLink(String(localized: "AI and your data")) { AiConsentSettingsScreen() }
                        }
                    }
                    Section {
                        Toggle("Help other \(Brand.name) users", isOn: Binding(
                            get: { ((try? DeviceStore.load()) ?? nil)?.sharesMerchants ?? false },
                            set: { on in _ = write { try $0.settingSharesMerchants(on) } }))
                    } footer: {
                        Text("When you put a shop in a category yourself, its name and that category are shared, so other people's imports land right. Never amounts, dates, people, or your name; a name is only published once several devices agree.")
                    }
                }
                AppearanceSection()
                LanguageSection()
                Section {
                    if hasStore {
                        Button("Save a backup…") { exporting = true }
                        // Karan 2026-12-15: every payment with its category and how the totals counted it, to check by hand
                        Button("Download every payment (CSV)…") { csvFile = ((try? DeviceStore.load()) ?? nil).flatMap { ShareFile.write(Data(LedgerExport.csv($0).utf8), name: LedgerExport.fileName()) }.map(ShareFile.init) }
                        Button("Import a bank statement", action: onImport)
                        Button("Restore from a backup", action: onReplace)
                    } else {
                        Text("No data on this phone yet.").foregroundStyle(Jade.ink3)
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Everything is kept only on this phone, locked with a key that never leaves it — not on our servers, not in iCloud. A backup is a locked copy you can open on another phone with a password you choose. The spreadsheet is not locked: anyone you send it to can read it.")
                }
                if hasStore {
                    Section {
                        if !(((try? DeviceStore.load()) ?? nil)?.bankConnections.isEmpty ?? true) {
                            Button("Start fresh, keep my banks", role: .destructive) { confirmingFreshStart = true }
                        }
                        Button("Start fresh, keep my budget", role: .destructive) { confirmingDataReset = true }
                        Button("Delete everything on this phone", role: .destructive) { confirming = true }
                    } header: {
                        Text("Start over")
                    }
                }
                // H1 `pageAbout`: the name, the line, and the two legal texts
                Section {
                    NavigationLink(String(localized: "Privacy policy")) { LegalScreen(kind: .privacy) }
                    NavigationLink(String(localized: "Terms of use")) { LegalScreen(kind: .terms) }
                } footer: {
                    Text("\(Brand.name) \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · Private, local-first budgeting.")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Settings")
        .confirmationDialog("Delete everything on this phone?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive, action: onClear)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All your data and its key are deleted. If this phone has your only copy, it is gone for good. Save a backup first if you are not sure.")
        }
        .confirmationDialog("Start fresh and keep your budget?", isPresented: $confirmingDataReset, titleVisibility: .visible) {
            Button("Start fresh", role: .destructive) { _ = write { try $0.resettingData() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes every transaction and income, your own categories, connected banks and saved chats. Your budget, fixed costs and country stay. This cannot be undone — save a backup first if you are not sure.")
        }
        .confirmationDialog("Start fresh and keep your banks?", isPresented: $confirmingFreshStart, titleVisibility: .visible) {
            Button("Start fresh", role: .destructive) {
                if write({ try $0.resettingDataKeepingBanks() }) { Task { await bank.sync() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes every transaction and income, past cycles, your shop rules, your own categories and saved chats. Your banks stay connected and fetch your history again, as far back as each bank allows. Your budget stays. This cannot be undone.")
        }
        .sheet(isPresented: $exporting) { NavigationStack { BackupExportSheet { exporting = false } } }
        .sheet(item: $csvFile) { f in ShareSheet(url: f.url) }
    }
}

/// Says, permanently and at the top, that these are not your numbers.
struct SampleDataBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.jade(size: 12))
            Text("Sample data — not your account")
                .font(.jade(size: 12, weight: .semibold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Jade.warn)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Jade.warn.opacity(0.12))
    }
}

struct NotBuiltYet: View {
    let tab: JadeRootView.Tab

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: tab.icon).font(.jade(size: 32)).foregroundStyle(Jade.ink3)
            Text("Not built yet").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            if let spec = tab.spec {
                Text("Phase 2 builds screens in spine order.\nThis one is specified in\n\(spec)")
                    .multilineTextAlignment(.center)
                    .font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Jade.bg)
        .navigationTitle(tab.title)
    }
}

#Preview("Overview · mid-cycle") {
    JadeRootView(sample: OverviewModel(
        profile: Profile(income: 2600, investGoal: 300, cycleDay: 1,
                         fixedExpenses: [FixedExpense(label: String(localized: "Rent"), amount: 780),
                                         FixedExpense(label: String(localized: "Gym"), amount: 35)]),
        transactions: [
            JadeCore.Transaction(id: "1", date: "2026-09-03", amount: 220, category: "groceries", merchant: "Billa"),
            JadeCore.Transaction(id: "2", date: "2026-09-10", amount: 180, category: "eating_out", merchant: "Cafe Central"),
        ],
        income: [], banks: [],
        today: CalendarDay(iso: "2026-09-18")!,
        now: Date(timeIntervalSince1970: 1_789_000_000)))
}

/// The open tab, kept out of `JadeRootView`'s own state (see `selection`).
@Observable final class TabSelection { var current: JadeRootView.Tab = .overview }

/// Reads the open tab in its own body, so a tab change redraws this modifier and not every tab's content.
private struct AskOnOverview: ViewModifier {
    let selection: TabSelection, hasRealData: Bool, action: () -> Void
    func body(content: Content) -> some View {
        content.askAccessory(enabled: selection.current == .overview && hasRealData, action: action)
    }
}

private extension View {
    /// The Ask bar, where the platform has a tab-bar accessory (iOS 26.1+).
    /// The package also builds for macOS so `swift test` runs there; it has none.
    @ViewBuilder func askAccessory(enabled: Bool, action: @escaping () -> Void) -> some View {
        #if os(iOS)
        self.tabViewBottomAccessory(isEnabled: enabled) { AskBarButton(action: action) }
        #else
        self
        #endif
    }
}

/// Senders on their way to a debt (an `Identifiable` for the sheet).
struct DebtKeys: Identifiable {
    let keys: Set<String>; var rows: Set<String> = []; var deposit = false
    var id: String { keys.sorted().joined(separator: "|") + "#" + rows.sorted().joined(separator: "|") }
}

/// D-founder-33 / E10: "help other users?", asked once after the first category fix. Attached to the root and to
/// each sheet a fix can come from, so it shows on whichever is on top.
struct ShareAsk: ViewModifier {
    @Binding var items: [(String, String)]?
    let onAnswer: (Bool, [(String, String)]) -> Void
    var enabled = true
    func body(content: Content) -> some View {
        content.alert(String(localized: "Help other \(Brand.name) users?"), isPresented: Binding(get: { enabled && items != nil }, set: { if !$0 && enabled { items = nil } })) {
            Button(String(localized: "Share shop names")) { let i = items ?? []; items = nil; onAnswer(true, i) }
            Button(String(localized: "Not now"), role: .cancel) { items = nil; onAnswer(false, []) }
        } message: {
            Text("When you put a shop in a category, its name and that category can be shared so other people's imports land right. Never amounts, dates, people or your name. You can change this in Settings.")
        }
    }
}
