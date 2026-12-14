import Foundation

// ══════════════════════════════════════════════════════════════════════
// Flow 02 · the live bank rail — every decision the connect screens make,
// kept here so they are testable without a view, a network, or a bank.
//
// The round trip: `bank` op `connect` returns the bank's consent URL →
// the phone opens it in a web-auth session → the bank redirects to the
// https `bank-callback` edge function → which 302s to
// `com.karan.finly://bank-callback?code=…` → the session hands that URL
// back → `finalize` turns the code into accounts.
//
// Many banks (Revolut, Bank Austria) hand the approval to their own app. The
// return then goes bank app → Safari → the bridge → the scheme, OUTSIDE the
// session, and reaches Jade only through the scheme registered in the device
// app's Info.plist and its `onOpenURL`. The old Capacitor app claims the same
// scheme — two apps on one scheme is undefined on iOS, so it must not be
// installed beside this one (decided 2026-10-23: it is retired).
// ══════════════════════════════════════════════════════════════════════

public enum BankRail {
    /// The scheme `supabase/functions/bank-callback` bounces into. Carries
    /// live bank-consent redirects, so it keeps the old name (see CLAUDE.md).
    public static let callbackScheme = "com.karan.finly"

    /// What the bank's redirect carried back, once it reaches the app.
    public enum Callback: Equatable, Sendable {
        case code(String)
        /// The user declined at the bank, or the bank refused. Carries the
        /// bank's own description when it sent one.
        case denied(String?)
        /// Not a bank callback at all — never finalize on this.
        case invalid
    }

    /// Parses `com.karan.finly://bank-callback?code=…` (or `?error=…`).
    /// The bridge forwards only `code`, `state`, `error`, `error_description`.
    public static func parse(callback url: URL) -> Callback {
        guard url.scheme?.lowercased() == callbackScheme,
              url.host?.lowercased() == "bank-callback",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return .invalid }
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        if let error = value("error") { return .denied(value("error_description") ?? error) }
        if let code = value("code") { return .code(code) }
        return .invalid
    }

    /// A connect that left for the bank and has not come back yet. Saved, so
    /// a return that relaunches the app (iOS may kill it while the bank's
    /// app is in front) can still finalize — and so a URL nobody asked for
    /// never reaches `finalize`.
    public struct PendingConnect: Codable, Equatable, Sendable {
        public var bankName: String
        public var startedAt: Date
        /// The consent session a Reconnect replaces; nil for a new bank. Optional, so an older saved value still decodes.
        public var renewing: String?
        public init(bankName: String, startedAt: Date, renewing: String? = nil) { self.bankName = bankName; self.startedAt = startedAt; self.renewing = renewing }
    }

    /// How long a consent may take. Enable Banking's own auth link expires
    /// well inside this; past it, a callback is stale or not ours.
    public static let pendingWindow: TimeInterval = 30 * 60

    /// Whether an incoming URL should be acted on: it parses as a bank
    /// callback AND a connect is pending and fresh.
    public static func accepts(_ url: URL, pending: PendingConnect?, now: Date) -> Bool {
        guard let pending, parse(callback: url) != .invalid else { return false }
        let age = now.timeIntervalSince(pending.startedAt)
        return age >= 0 && age <= pendingWindow
    }

    /// `COUNTRIES` in web/app.html minus `OTHER` — the list `list_banks` takes.
    public static let countries: [(code: String, name: String)] = [
        ("AT", String(localized: "Austria")), ("BE", String(localized: "Belgium")), ("BG", String(localized: "Bulgaria")), ("HR", String(localized: "Croatia")), ("CY", String(localized: "Cyprus")),
        ("CZ", String(localized: "Czechia")), ("DK", String(localized: "Denmark")), ("EE", String(localized: "Estonia")), ("FI", String(localized: "Finland")), ("FR", String(localized: "France")),
        ("DE", String(localized: "Germany")), ("GR", String(localized: "Greece")), ("HU", String(localized: "Hungary")), ("IS", String(localized: "Iceland")), ("IE", String(localized: "Ireland")),
        ("IT", String(localized: "Italy")), ("LV", String(localized: "Latvia")), ("LI", String(localized: "Liechtenstein")), ("LT", String(localized: "Lithuania")), ("LU", String(localized: "Luxembourg")),
        ("MT", String(localized: "Malta")), ("NL", String(localized: "Netherlands")), ("NO", String(localized: "Norway")), ("PL", String(localized: "Poland")), ("PT", String(localized: "Portugal")),
        ("RO", String(localized: "Romania")), ("SK", String(localized: "Slovakia")), ("SI", String(localized: "Slovenia")), ("ES", String(localized: "Spain")), ("SE", String(localized: "Sweden")),
        ("GB", String(localized: "United Kingdom")), ("CH", String(localized: "Switzerland")), ("US", String(localized: "United States")), ("CA", String(localized: "Canada")),
        ("AU", String(localized: "Australia")), ("IN", String(localized: "India")),
    ]

    /// Flow 02: the trust screen gates the FIRST connect only. Someone adding a
    /// second bank has already decided — re-asking reads as forgetting.
    public static func needsTrustScreen(existing: [BankConnection]) -> Bool { existing.isEmpty }

    /// `filterBanks()`: case-insensitive substring on the name, first 30.
    public static func filter(_ banks: [BankListing], query: String) -> [BankListing] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let hits = q.isEmpty ? banks : banks.filter { $0.name.lowercased().contains(q) }
        return Array(hits.prefix(30))
    }

    /// Web: `autoSyncIfStale()` — sync silently when the NEWEST connection's
    /// data is older than 6h. Never-synced connections count as infinitely old.
    public static func isStale(_ connections: [BankConnection], now: Date, after seconds: TimeInterval = 6 * 3600) -> Bool {
        guard !connections.isEmpty else { return false }
        let newest = connections.compactMap { $0.lastSynced.flatMap(BankSync.parseISO) }.max()
        guard let newest else { return true }
        return now.timeIntervalSince(newest) >= seconds
    }

    /// Web `removeBankConn`: free the server-side cap slot only when the LAST
    /// account of a consent session is removed. Returns the session to forget.
    public static func sessionToForget(removing id: String, from connections: [BankConnection]) -> String? {
        guard let session = connections.first(where: { $0.id == id })?.sessionID else { return nil }
        let stillUsed = connections.contains { $0.id != id && $0.sessionID == session }
        return stillUsed ? nil : session
    }

    /// One sentence for a failure, in the voice of the screen. A gate is never
    /// an error: `upgrade` is the paid feature (no price — the paywall is not
    /// built natively, G11), `limit` is the bank cap.
    /// The server refused `connect` because the plan's bank cap is full.
    public static func isCapDenial(_ error: Error) -> Bool {
        if case .gate(let d)? = error as? CloudError { return d.reason == "limit" || d.feature == "bank_cap" }
        return false
    }

    public static func message(for error: Error) -> String {
        guard let cloud = error as? CloudError else { return error.localizedDescription }
        switch cloud {
        case .gate(let denial):
            if denial.reason == "limit" || denial.feature == "bank_cap" {
                return String(localized: "You're at your plan's bank limit. Disconnect one to make room for another.")
            }
            return String(localized: "Bank auto-sync is part of a paid plan. Statement import stays free, and nothing you have is touched.")
        case .notSignedIn: return String(localized: "Sign in first — the bank connection runs through your \(Brand.name) account.")
        case .auth(let message): return message
        case .network: return String(localized: "No connection. Nothing was changed — try again when you're online.")
        case .server(let message): return message
        case .http(let code, _): return String(localized: "The bank service answered with an error (\(code)). Nothing was changed.")
        case .decoding: return String(localized: "The bank service sent something unexpected. Nothing was changed.")
        case .consent: return String(localized: "Nothing was sent. You can allow this in Settings → AI and your data.")
        }
    }
}

extension SupabaseConfig {
    /// The same project `web/config.js` points at. The key is the PUBLISHABLE
    /// one — safe to ship, row-level security does the guarding — so it lives
    /// in code exactly as it does in the web build.
    public static let production = SupabaseConfig(
        url: URL(string: "https://agdzhjmtainufezpgamx.supabase.co")!,
        anonKey: "sb_publishable_7Bel1_phInNB6KsQ2oSW_Q_apXG2B9_")
}
