import SwiftUI
import UserNotifications
import JadeCore

/// H4 — the platform half of the nudges: gather the facts, ask JadeCore what to schedule,
/// replace our pending requests with that. Only ids starting `jade-nudge-` are ever removed,
/// so a price alert held to the end of quiet hours is never swallowed by a reschedule.
enum NudgeScheduler {
    static let prefix = "jade-nudge-"

    /// `rescheduleNotifications()`: never prompts; does nothing without the master switch and
    /// permission. Called on every return to the app and on leaving it, and after a toggle.
    static func reschedule(_ db: JadeDB? = (try? DeviceStore.load()) ?? nil) async {
        let prefs = NudgePrefs()
        guard !Demo.isOn, let db, let profile = db.profile, prefs.master, await PriceNotifier.permission() == .granted else { return }
        let c = UNUserNotificationCenter.current()
        await removePending()
        let now = Date(), today = CalendarDay.today(now)
        let rule = db.cycleRule, bounds = CycleBounds.offset(0, rule: rule, today: today)
        let b = Budget(profile: profile).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: b, categoryKeys: db.categoryKeys)
        let input = Nudges.Input(now: now, calendar: .current, rule: rule, viewBudget: b.viewBudget,
                                 days: CycleDays.of(bounds, isCurrent: true, today: today), spent: t.spent,
                                 transactionCount: db.transactions.count, setupDeferred: SetupStore.load().deferred,
                                 banks: db.bankConnections, upcoming: db.upcoming,
                                 currency: AskContext.currencySymbol(profile.currency))
        var withLedger = input
        // walk finding 2: after a statement that ends early the left-over alert stays quiet (no ledger = no alert)
        let ended = DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: rule, today: today) != nil
        if !ended { withLedger.ledger = Ledger.of(profile: profile, transactions: db.transactions, income: db.incomes, bounds: bounds,
                                      previous: CycleBounds.offset(1, rule: rule, today: today), categoryKeys: db.categoryKeys, share: b.share) }
        for n in Nudges.schedule(withLedger, ruleOn: prefs.ruleOn, quiet: prefs.quiet) {
            let content = UNMutableNotificationContent()
            content.title = n.title; content.body = n.body; content.sound = .default; content.threadIdentifier = "jade-nudges"
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: n.at / 1000))
            try? await c.add(UNNotificationRequest(identifier: prefix + n.id, content: content,
                                                   trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    static func removePending() async {
        let c = UNUserNotificationCenter.current()
        let ids = await c.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        c.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// `notifSendTest`: one banner in a second, outside the nudge ids.
    static func sendTest() async -> Bool {
        var ok = await PriceNotifier.permission() == .granted
        if !ok { ok = await PriceNotifier.request() }
        guard ok else { return false }
        let content = UNMutableNotificationContent()
        content.title = Brand.name; content.body = String(localized: "Nudges are on — you’ll hear from \(Brand.name) at the right moments.")
        content.sound = .default
        return (try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "jade-test",
            content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1.2, repeats: false)))) != nil
    }
}

/// Settings → Notifications: the master switch, one switch per rule (from the registry),
/// price alerts, quiet hours and a test. Everything under the master is dimmed while it is off.
struct NotificationsSettingsScreen: View {
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var master = NudgePrefs().master
    @State private var rules = Dictionary(uniqueKeysWithValues: Nudges.rules.map { ($0.id, NudgePrefs().ruleOn($0.id)) })
    @State private var quiet = NudgePrefs().quiet
    @State private var permission: PriceNotifier.Permission?
    @State private var test: Bool?

    var body: some View {
        List {
            Group {
                Section {
                    Toggle(isOn: Binding(get: { master }, set: { on in
                        master = on; NudgePrefs().master = on
                        Task {
                            if on { _ = await PriceNotifier.request(); await NudgeScheduler.reschedule() } else { await NudgeScheduler.removePending() }
                            permission = await PriceNotifier.permission()
                        }
                    })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Notifications")
                            Text("Let \(Brand.name) nudge you at the moments that matter — all scheduled privately on your device.")
                                .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                        }
                    }
                } footer: {
                    if master, permission == .denied {
                        Text("Notifications are off in your device settings. Turn them on there to get nudges.").foregroundStyle(Jade.warn)
                    }
                }
                Section {
                    ForEach(Nudges.rules, id: \.id) { r in
                        Toggle(isOn: Binding(get: { rules[r.id] ?? true }, set: { on in
                            rules[r.id] = on; NudgePrefs().setRule(r.id, on); Task { await NudgeScheduler.reschedule() }
                        })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.label)
                                Text(r.desc).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                            }
                        }
                    }
                }
                .disabled(!master)
                Section {
                    NavigationLink(String(localized: "Price alerts")) { PriceAlertsSettingsScreen(bank: bank, write: write) }
                } footer: {
                    Text("When a stock or ETF you follow hits a price you set. Their own switch: turning them off leaves the nudges above on.")
                }
                .disabled(!master)
                Section {
                    Toggle(isOn: Binding(get: { quiet.on }, set: { quiet.on = $0; saveQuiet() })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Quiet hours")
                            Text("Hold nudges overnight — they wait until the window ends.").font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                        }
                    }
                    if quiet.on {
                        Picker("From", selection: Binding(get: { quiet.start }, set: { quiet.start = $0; saveQuiet() })) { hours }
                        Picker("Until", selection: Binding(get: { quiet.end }, set: { quiet.end = $0; saveQuiet() })) { hours }
                    }
                }
                .disabled(!master)
                Section {
                    Button("Send a test notification") { Task { test = await NudgeScheduler.sendTest() } }
                } footer: {
                    if let test {
                        Text(test ? String(localized: "Sent — check your notifications.") : String(localized: "Couldn’t send. Check notification permissions in your device settings."))
                            .foregroundStyle(test ? Jade.positive : Jade.negative)
                    }
                }
                .disabled(!master)
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Notifications")
        .task { permission = await PriceNotifier.permission() }
    }

    private var hours: some View {
        ForEach(0..<24, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(h) }
    }
    private func saveQuiet() { NudgePrefs().quiet = quiet; Task { await NudgeScheduler.reschedule() } }
}
