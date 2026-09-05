import Foundation

// The derived cycle summary — the only Jade data that will ever leave the encrypted
// store to be readable by another process (a widget, an App Intent, Siri).
//
// Phase 1.2 of docs/plans/PLAN_2026-08-12_native_ios.md. Settled decision, §7 of that
// plan: a derived summary blob, never merchants and never transactions. `JadeSummary`
// below IS that decision, expressed as a type — if a field is not here it cannot be
// written, which is a stronger guarantee than a convention in a doc.
//
// ── Why the App Group is not wired up yet ──
// Signing, not design. Jade builds on a FREE personal team: the provisioning profile
// runs 2026-08-12 → 2026-08-19, a 7-day lifetime, and its entitlements carry only
// application-identifier, team-identifier, get-task-allow and keychain-access-groups —
// no com.apple.security.application-groups. App Groups require the paid Apple Developer
// Program, and enrollment is deliberately gated behind quality + monetisation (Phase 3).
// Adding the entitlement today would break `npm run device` long before it bought
// anything, because automatic signing cannot provision a capability the team lacks.
//
// `appGroupID` is therefore the single switch. After enrollment: set it, add the
// matching entitlement, and every read and write below moves into the shared container
// with no other change. Until then the blob lives in the app's own defaults — real and
// testable, just not yet visible to a widget. Nothing is visible to a widget without an
// App Group, so no fallback here would change that; the fallback exists so the rest of
// the pipeline can be built and verified now.
enum SharedSummaryStore {

    /// Set to "group.com.karan.finly" once the Apple Developer Program membership exists,
    /// and add the matching App Group entitlement to both the app and the widget target.
    static let appGroupID: String? = nil

    private static let storageKey = "jade.summary.v1"

    /// True once the summary is actually shareable with another process.
    static var isSharedWithExtensions: Bool {
        guard let id = appGroupID else { return false }
        return UserDefaults(suiteName: id) != nil
    }

    private static var defaults: UserDefaults {
        if let id = appGroupID, let shared = UserDefaults(suiteName: id) { return shared }
        return .standard
    }

    static func write(_ summary: JadeSummary) throws {
        let data = try JSONEncoder().encode(summary)
        defaults.set(data, forKey: storageKey)
    }

    static func read() throws -> JadeSummary? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try JSONDecoder().decode(JadeSummary.self, from: data)
    }

    static func clear() {
        defaults.removeObject(forKey: storageKey)
    }
}

// A single expense spoken to Siri, waiting for the app to open and show it for
// confirmation. See LogExpenseIntent.
//
// ⚠️ This is the one place transaction-shaped data exists outside the encrypted store,
// so it is deliberately the narrowest thing that works:
//   · it holds ONE pending item, never a list or a history;
//   · `take()` reads and deletes in the same call, so it survives exactly one app open;
//   · it is app-local (`.standard`) and must NOT be moved into the App Group later —
//     a shared container is readable by every extension, and this is the one payload
//     that should not be;
//   · it is cleared on logout with the summary.
// It exists at all because the ledger's key lives in the Keychain behind Face ID: an
// intent running in the background cannot decrypt the store, so a spoken expense has to
// wait somewhere until the user is in front of the app.
enum PendingExpenseStore {
    private static let key = "jade.pendingExpense.v1"

    static func put(amount: Double, note: String?) {
        var item: [String: Any] = ["amount": amount]
        if let note, !note.trimmingCharacters(in: .whitespaces).isEmpty { item["note"] = note }
        UserDefaults.standard.set(item, forKey: key)
    }

    /// Returns the pending expense and removes it in the same breath.
    static func take() -> [String: Any]? {
        guard let item = UserDefaults.standard.dictionary(forKey: key) else { return nil }
        UserDefaults.standard.removeObject(forKey: key)
        return item
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

// Aggregates only. Every field is a number already shown on the Plan screen, or a date.
// Deliberately absent, and must stay absent: merchant names, transaction rows, category
// breakdowns, account identifiers, the user id.
struct JadeSummary: Codable, Equatable {
    /// Currency symbol the app is formatting with, so the widget renders the same string.
    var currency: String
    /// Safe to spend for the rest of the cycle (planCalc().safe).
    var safe: Double
    /// Safe to spend per remaining week (planCalc().perWeek).
    var perWeek: Double
    /// Whole days left in the cycle (planCalc().daysLeft).
    var daysLeft: Int
    /// Cycle budget, spend against it, and what is left before upcoming outgoings.
    var budget: Double
    var spent: Double
    var remaining: Double
    /// Cycle end, ISO yyyy-MM-dd. Stored as the string app.html already holds — dates are
    /// compared lexically there and must never become Date objects in transit.
    var cycleEnd: String
    /// When this blob was written, ISO 8601, so a widget can show staleness honestly.
    var updatedAt: String
}
