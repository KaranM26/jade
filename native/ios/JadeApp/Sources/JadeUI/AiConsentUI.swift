import SwiftUI
import Network
import JadeCore

/// D-legal-5 / Flow 14 — the screens that collect the yes. The gate itself is in
/// `CloudClient.invoke`; these only ask, at the tap that needs it (S0), never as a wall.

extension AiConsent.Path {
    var title: String {
        switch self {
        case .ask: String(localized: "Let \(Brand.name) answer with AI?")
        case .stmt: String(localized: "Let \(Brand.name) read this statement with AI?")
        case .rcpt: String(localized: "Let \(Brand.name) read this receipt with AI?")
        case .sort: String(localized: "Let \(Brand.name) sort the rest with AI?")
        case .treat: String(localized: "Let \(Brand.name) suggest treats with AI?")
        case .invest: String(localized: "Let \(Brand.name) read stocks with AI?")
        }
    }
    var sent: String {
        switch self {
        case .ask: String(localized: "Your question and the last few messages of this chat, plus a summary of your budget: income, fixed costs, what you spent by category over the last four cycles, and your ten latest grocery purchases with shop, amount and date, plus your country, age range and money goal if you set them, and your savings and investing goal. The cycle check, the cycle recap and the first question in setup use the same summary.")
        case .stmt: String(localized: "The text of the statement, read on this phone, and your country. Not the file itself.")
        case .rcpt: String(localized: "The text this phone read from the receipt, your category names and your currency. Not the photo.")
        case .sort: String(localized: "Shop or sender names and amounts of the transactions \(Brand.name) couldn’t sort itself, your category names, your fixed costs, a few examples of how you filed shops before, and your country.")
        case .treat: String(localized: "How much you could spare this cycle, your currency, and the names and categories of your recent shops.")
        case .invest: String(localized: "For a stock’s read: its name and symbol, price, three-month move, key figures and up to eight recent headlines, and for a stock you hold, the month you bought it, what you paid and how it has moved since. For Discover: the names and symbols on your watchlist.")
        }
    }
    /// "Done first, on your phone": the redaction line where the path has one, then the masking line.
    var first: [String] {
        let mask = String(localized: "Names of people are masked first. Masking can miss a name, so leave out anything you don’t want sent.")
        switch self {
        case .invest: return [String(localized: "How many shares you hold, your amounts and your notes are not sent.")]
        case .stmt: return [String(localized: "\(Brand.name) removes your name, email, phone number, and account and card numbers wherever it finds them."), mask]
        case .rcpt: return [String(localized: "\(Brand.name) removes your name, card numbers and similar details wherever it finds them."), mask]
        default: return [mask]
        }
    }
    var notNow: String {
        switch self {
        case .ask: String(localized: "\(Brand.name) won’t answer questions. Your numbers, charts and the rest of the app work as before.")
        case .stmt: String(localized: "You can still import a CSV or Excel file from your bank.")
        case .rcpt: String(localized: "\(Brand.name) uses what the phone already read, and you add the rest by hand.")
        case .sort: String(localized: "\(Brand.name) sorts with its own shop list and, on iPhone, Apple’s on-device model. The rest you set by hand in Find & edit.")
        case .treat: String(localized: "\(Brand.name) won’t suggest treats from the cloud.")
        case .invest: String(localized: "Your portfolio, prices and charts work as before, without \(Brand.name)’s read or Discover.")
        }
    }
    var settingsName: String {
        switch self {
        case .ask: String(localized: "Ask \(Brand.name)")
        case .stmt: String(localized: "PDF statements")
        case .rcpt: String(localized: "Receipts")
        case .sort: String(localized: "AI sorting")
        case .treat: String(localized: "Treat ideas")
        case .invest: String(localized: "Stock reads and Discover")
        }
    }
}

/// One shared reachability read, for E1 (offline at the tap: no sheet, nothing recorded).
final class Reach: @unchecked Sendable {
    static let shared = Reach()
    private let monitor = NWPathMonitor()
    private(set) var online = true
    private init() {
        monitor.pathUpdateHandler = { [weak self] p in self?.online = p.status == .satisfied }
        monitor.start(queue: DispatchQueue(label: "jade.reach"))
    }
}

/// Each view that has a tap needing consent owns one asker and attaches `.aiConsent(asker)`.
/// `ensure` returns true when the path is allowed (now or already); false on Not now, a swipe
/// away, or offline. Not now records nothing new: the next tap of that feature asks again (S3).
@MainActor
final class ConsentAsker: ObservableObject {
    @Published var asking: AiConsent.Path?
    @Published var offline = false
    private var waiting: CheckedContinuation<Bool, Never>?

    func ensure(_ p: AiConsent.Path) async -> Bool {
        if Demo.isOn || AiConsent.isAllowed(p) { return true }
        guard Reach.shared.online else { offline = true; return false }
        finish(false)   // a stale ask never hangs
        return await withCheckedContinuation { c in waiting = c; asking = p }
    }

    func answer(_ p: AiConsent.Path, allowed: Bool) {
        if allowed { AiConsent.set(p, allowed: true) }
        asking = nil
        finish(allowed)
    }

    /// The sheet went away without a button (swipe down): the same as Not now.
    func dismissed() { finish(false) }

    private func finish(_ v: Bool) { let c = waiting; waiting = nil; c?.resume(returning: v) }
}

extension View {
    /// `enabled`: false while another sheet is up, which then hosts the question itself (Karan 2026-12-15:
    /// the root's sheet cannot show over Find & edit, so "Sort the rest" waited forever for an unseen answer).
    func aiConsent(_ asker: ConsentAsker, enabled: Bool = true) -> some View {
        modifier(AiConsentModifier(asker: asker, enabled: enabled))
    }
}

private struct AiConsentModifier: ViewModifier {
    @ObservedObject var asker: ConsentAsker
    var enabled = true
    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { enabled ? asker.asking : nil }, set: { if $0 == nil && enabled { asker.asking = nil } }),
                   onDismiss: { if enabled { asker.dismissed() } }) { p in
                NavigationStack {
                    AiConsentSheet(path: p,
                                   onAllow: { asker.answer(p, allowed: true) },
                                   onNotNow: { asker.answer(p, allowed: false) })
                }
                .presentationDetents([.large])
            }
            .alert(String(localized: "You’re offline. Nothing was sent. Try again when you’re connected."),
                   isPresented: Binding(get: { enabled && asker.offline }, set: { if !$0 && enabled { asker.offline = false } })) { Button("OK", role: .cancel) {} }
    }
}

/// S1: who, what is sent, what is done first, what happens on Not now; two equal buttons,
/// pinned so they are on screen without scrolling at any text size.
struct AiConsentSheet: View {
    let path: AiConsent.Path
    var allowLabel = String(localized: "Allow")
    /// nil in Settings' detail, which has one button only.
    var declineLabel: String? = String(localized: "ai.notnow", defaultValue: "Not now")   // its own key: the shared "Not now" is "Später" in German, the sheet says „Nicht jetzt“
    let onAllow: () -> Void
    var onNotNow: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(path.title)
                    .font(.jade(size: 22, weight: .bold)).foregroundStyle(Jade.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("To do this, \(Brand.name) sends the data below, through \(Brand.name)’s server, to Anthropic, an AI provider in the US.")
                    .font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                block(String(localized: "What is sent"), path == .ask
                      ? [path.sent, String(localized: "On Plus and Max, a question about stocks or markets may also start a web search and a lookup at Alpha Vantage, a market-data service in the US.")]
                      : [path.sent])
                block(String(localized: "Done first, on your phone"), path.first)
                block(String(localized: "If you say not now"), [path.notNow])
                NavigationLink(String(localized: "How this is handled")) { LegalScreen(kind: .privacy) }
                    .font(.jade(size: 15, weight: .semibold)).tint(Jade.accent)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Jade.bg.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                if let declineLabel { button(declineLabel, action: onNotNow) }
                button(allowLabel, action: onAllow)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(Jade.bg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Permission to share data"))
    }

    private func block(_ h: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(h).font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.ink3).accessibilityAddTraits(.isHeader)
            ForEach(lines, id: \.self) { Text($0).font(.jade(size: 15)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true) }
        }
    }

    /// Same style, size and weight for both: neither is the "easy" one.
    private func button(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.jade(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered).tint(Jade.accent)
    }
}

/// S5: Settings → AI and your data. One row per path with its value; never a bare switch.
struct AiConsentSettingsScreen: View {
    @State private var tick = 0
    var body: some View {
        List {
            Section {
                ForEach(AiConsent.Path.allCases) { p in
                    NavigationLink { AiConsentDetail(path: p, onChange: { tick += 1 }) } label: {
                        LabeledContent(p.settingsName, value: value(p))
                            .accessibilityLabel(String(localized: "\(p.settingsName), \(value(p))"))
                    }
                }
            } footer: {
                Text("Each feature asks the first time you use it. Turning one off stops anything new from being sent. It can’t take back what was already sent.")
            }
            .listRowBackground(Jade.surface)
        }
        .id(tick)
        .jadeList()
        .navigationTitle(String(localized: "AI and your data"))
        .onAppear { tick += 1 }
    }
    private func value(_ p: AiConsent.Path) -> String {
        AiConsent.isAllowed(p) ? String(localized: "Allowed") : String(localized: "Off")
    }
}

/// A row's detail: S1's wording, and one button — Allow when off, Stop sharing when allowed.
private struct AiConsentDetail: View {
    let path: AiConsent.Path
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let on = AiConsent.isAllowed(path)
        AiConsentSheet(path: path,
                       allowLabel: on ? String(localized: "Stop sharing") : String(localized: "Allow"),
                       declineLabel: nil,
                       onAllow: { AiConsent.set(path, allowed: !on); onChange(); dismiss() })
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}
