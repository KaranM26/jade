import AppIntents
import Foundation

// Phase 1.4 of docs/plans/PLAN_2026-08-12_native_ios.md — Siri.
//
// WWDC26 deprecated SiriKit, so App Intents is the ONLY way Siri reaches a third-party
// app. No App Intents means Jade is invisible to Siri.
//
// ── Why these live in the app target ──
// These intents live in the APP TARGET, not an extension, and that is load-bearing.
// Intents in the app target are run by the system inside the app's own process, so they
// read `UserDefaults.standard` directly — no App Group. If they are ever moved into an
// extension they become a separate process and will need the App Group, which a free
// team cannot provision. Keep them here.
//
// ⚠️ SIRI IS BLOCKED ON PAID ENROLLMENT (measured 2026-08-22). The above is about the App
// Group only; it does NOT mean Siri works on a free team. Voice invocation needs the
// `com.apple.developer.siri` entitlement, which a personal team's profile does not carry
// (it holds only application-identifier, keychain-access-groups, get-task-allow and the
// team id), so Siri answers "Jade does not have access to Siri commands". Do NOT add the
// entitlement before enrolling — automatic signing will fail to provision it and that
// breaks `npm run device`, exactly as with App Groups.
//
// Everything below is verified correct: the build emits a complete Metadata.appintents/
// with all three phrase sets. Until enrollment these are reachable from the SHORTCUTS
// APP, and a user-made shortcut wrapping one is voice-runnable as "Hey Siri, <name>"
// because Siri is then invoking Shortcuts rather than Jade.
//
// The read intents answer from the summary blob `pushSummary()` writes on every
// re-render (see SharedSummaryStore.swift). If the app has never been opened and
// unlocked, there is no blob — answered honestly rather than with a zero.

// MARK: - shared formatting

private func money(_ amount: Double, _ currency: String) -> String {
    // Matches the app's own money strings: symbol + 2dp, no locale grouping games.
    // CUR already carries its own trailing space where the symbol needs one ("CHF ").
    let s = String(format: "%.2f", amount)
    return currency.hasSuffix(" ") ? "\(currency)\(s)" : "\(currency)\(s)"
}

private func loadSummary() -> JadeSummary? {
    (try? SharedSummaryStore.read()) ?? nil
}

private let noDataDialog = IntentDialog(
    "I don't have your cycle yet — open Jade once to unlock it, then ask me again."
)

// MARK: - "How much can I spend?"

struct SafeToSpendIntent: AppIntent {
    static var title: LocalizedStringResource = "Check safe to spend"
    static var description = IntentDescription(
        "Says how much is safe to spend for the rest of the current cycle."
    )
    // Answered by Siri without opening the app — the whole point of asking out loud.
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = loadSummary() else { return .result(dialog: noDataDialog) }
        let safe = money(s.safe, s.currency)
        let week = money(s.perWeek, s.currency)
        if s.safe <= 0 {
            return .result(dialog: IntentDialog(
                "You're over budget by \(money(-s.safe, s.currency)) with \(s.daysLeft) days left."
            ))
        }
        return .result(dialog: IntentDialog(
            "\(safe) is safe to spend, about \(week) a week for the \(s.daysLeft) days left."
        ))
    }
}

// MARK: - "How long is left in this cycle?"

struct CycleDaysLeftIntent: AppIntent {
    static var title: LocalizedStringResource = "Check days left in cycle"
    static var description = IntentDescription(
        "Says how many days remain in the current budgeting cycle."
    )
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = loadSummary() else { return .result(dialog: noDataDialog) }
        let day = s.daysLeft == 1 ? "day" : "days"
        return .result(dialog: IntentDialog(
            "\(s.daysLeft) \(day) left in this cycle, ending \(s.cycleEnd)."
        ))
    }
}

// MARK: - "Log 12 euros for lunch"

// Deliberately opens the app rather than writing silently. Two reasons, and the second
// is the one that matters: the ledger lives inside the encrypted store, whose key sits
// in the Keychain behind Face ID — a background intent cannot decrypt it. And for
// financial data, a spoken amount that lands unseen is the wrong default even if it
// were possible. The user sees the prefilled sheet and confirms.
struct LogExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Log an expense"
    static var description = IntentDescription(
        "Opens Jade with an expense ready to confirm."
    )
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Amount")
    var amount: Double

    @Parameter(title: "What for")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) for \(\.$note)")
    }

    func perform() async throws -> some IntentResult {
        guard amount.isFinite, amount > 0 else {
            throw $amount.needsValueError("How much was it?")
        }
        PendingExpenseStore.put(amount: amount, note: note)
        return .result()
    }
}

// MARK: - Siri phrases

// Every phrase must contain \(.applicationName) — App Intents requires it, and it also
// keeps the product name out of hardcoded strings (CLAUDE.md), since it resolves from
// CFBundleDisplayName.
struct JadeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SafeToSpendIntent(),
            phrases: [
                "How much can I spend in \(.applicationName)",
                "What's safe to spend in \(.applicationName)",
                "\(.applicationName) safe to spend"
            ],
            shortTitle: "Safe to spend",
            systemImageName: "eurosign.circle"
        )
        AppShortcut(
            intent: CycleDaysLeftIntent(),
            phrases: [
                "How long is left in my \(.applicationName) cycle",
                "Days left in \(.applicationName)"
            ],
            shortTitle: "Days left",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: LogExpenseIntent(),
            phrases: [
                "Log an expense in \(.applicationName)",
                "Add a spend to \(.applicationName)"
            ],
            shortTitle: "Log expense",
            systemImageName: "plus.circle"
        )
    }
}
