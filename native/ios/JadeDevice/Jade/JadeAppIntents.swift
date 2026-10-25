import AppIntents
import JadeUI

// H6 — Siri and the Shortcuts app, ported from the Capacitor app's ios/App/App/JadeAppIntents.swift.
//
// These live in the APP TARGET on purpose: the system runs them inside the app's own process,
// so they open the store directly — no App Group, which a free team cannot provision. Moved
// into an extension they would need one. Everything they say is decided in JadeCore's `Voice`.
//
// ⚠️ Voice invocation ("Hey Siri, …") needs `com.apple.developer.siri`, which a free personal
// team's profile does not carry (measured 2026-08-22): Siri answers "Jade does not have access
// to Siri commands". Do NOT add the entitlement before enrolling — automatic signing fails and
// install-on-phone.sh breaks. Until then these run from the Shortcuts app, and a shortcut that
// wraps one is voice-runnable as "Hey Siri, <shortcut name>" (Siri runs Shortcuts, not Jade).

struct SafeToSpendIntent: AppIntent {
    static let title: LocalizedStringResource = "Check safe to spend"
    static let description = IntentDescription("Says how much is left to spend in this cycle, and about how much a day.")
    // Answered without opening the app — the point of asking out loud.
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: VoiceBridge.answer(.safeToSpend)))
    }
}

struct CycleDaysLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Check days left in cycle"
    static let description = IntentDescription("Says how many days remain in the current budgeting cycle.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: VoiceBridge.answer(.daysLeft)))
    }
}

// Opens the app rather than writing: a spoken amount that lands unseen is the wrong default
// for money. The add sheet opens pre-filled (A5's link) and the owner confirms.
struct LogExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Log an expense"
    static let description = IntentDescription("Opens Jade with an expense ready to confirm.")
    static let openAppWhenRun = true

    @Parameter(title: "Amount")
    var amount: Double

    @Parameter(title: "What for")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) for \(\.$note)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard amount.isFinite, amount > 0, amount < 1_000_000 else {
            throw $amount.needsValueError("How much was it?")
        }
        VoiceBridge.logExpense(amount: amount, note: note)
        return .result()
    }
}

// Every phrase must contain \(.applicationName): App Intents requires it, and it keeps the
// product name out of hard-coded strings (it resolves from CFBundleDisplayName).
struct JadeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SafeToSpendIntent(),
                    phrases: ["How much can I spend in \(.applicationName)",
                              "What's safe to spend in \(.applicationName)",
                              "\(.applicationName) safe to spend"],
                    shortTitle: "Safe to spend", systemImageName: "eurosign.circle")
        AppShortcut(intent: CycleDaysLeftIntent(),
                    phrases: ["How long is left in my \(.applicationName) cycle",
                              "Days left in \(.applicationName)"],
                    shortTitle: "Days left", systemImageName: "calendar")
        AppShortcut(intent: LogExpenseIntent(),
                    phrases: ["Log an expense in \(.applicationName)",
                              "Add a spend to \(.applicationName)"],
                    shortTitle: "Log expense", systemImageName: "plus.circle")
    }
}
