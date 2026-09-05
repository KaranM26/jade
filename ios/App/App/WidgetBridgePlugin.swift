import Foundation
import Capacitor

// The Capacitor Swift plugin bridge — Phase 1.1 of docs/plans/PLAN_2026-08-12_native_ios.md.
//
// This is the piece three separate ambitions all sit on: WidgetKit, App Intents (Siri),
// and on-device Foundation Models. Each needs Swift the webview can reach, and each is a
// separate target that cannot render app UI in either architecture. Built once, here.
// `AppIconPlugin.swift` is the pattern this follows.
//
// Its first payload is the cycle summary (Phase 1.2). Storage, and the reason the App
// Group is not switched on yet, live in SharedSummaryStore.swift.
//
// The whitelist matters. `write` names every field it accepts and ignores everything
// else, so a future careless caller cannot push merchant names or transactions into a
// store designed to be read by other processes. Privacy is the product; this is the
// boundary where that stops being a slogan.
@objc(WidgetBridgePlugin)
public class WidgetBridgePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "WidgetBridgePlugin"
    public let jsName = "WidgetBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "write", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "read", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "clear", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "info", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takePendingExpense", returnType: CAPPluginReturnPromise)
    ]

    // Drains the expense spoken to Siri (LogExpenseIntent), if any. Read-and-delete, so
    // it can only ever open one prefilled sheet. JS shows it for confirmation — nothing
    // reaches the ledger without the user tapping Add.
    @objc func takePendingExpense(_ call: CAPPluginCall) {
        guard let item = PendingExpenseStore.take(), let amount = item["amount"] as? Double else {
            call.resolve(["present": false])
            return
        }
        var out: [String: Any] = ["present": true, "amount": amount]
        if let note = item["note"] as? String { out["note"] = note }
        call.resolve(out)
    }

    // Reports what the native side can actually do, so JS never has to guess or
    // hardcode assumptions about entitlements. `sharedWithExtensions:false` today
    // means: stored fine, but no widget can see it yet.
    @objc func info(_ call: CAPPluginCall) {
        call.resolve([
            "available": true,
            "sharedWithExtensions": SharedSummaryStore.isSharedWithExtensions
        ])
    }

    @objc func write(_ call: CAPPluginCall) {
        // Numbers arrive as JS doubles; daysLeft is the only integer. Missing values are
        // an error rather than a silent zero — a widget showing "0 days left" because a
        // field was dropped is worse than one showing nothing.
        guard let currency = call.getString("currency"),
              let safe = call.getDouble("safe"),
              let perWeek = call.getDouble("perWeek"),
              let daysLeft = call.getInt("daysLeft"),
              let budget = call.getDouble("budget"),
              let spent = call.getDouble("spent"),
              let remaining = call.getDouble("remaining"),
              let cycleEnd = call.getString("cycleEnd") else {
            call.reject("summary is missing required fields")
            return
        }

        // Guard against NaN/infinity reaching a widget: JSONEncoder throws on them, and
        // a division by a zero-length cycle upstream would otherwise surface here.
        let numbers = [safe, perWeek, budget, spent, remaining]
        guard numbers.allSatisfy({ $0.isFinite }) else {
            call.reject("summary contains a non-finite number")
            return
        }

        let summary = JadeSummary(
            currency: currency,
            safe: safe,
            perWeek: perWeek,
            daysLeft: daysLeft,
            budget: budget,
            spent: spent,
            remaining: remaining,
            cycleEnd: cycleEnd,
            updatedAt: ISO8601DateFormatter().string(from: Date())
        )

        do {
            try SharedSummaryStore.write(summary)
            call.resolve(["sharedWithExtensions": SharedSummaryStore.isSharedWithExtensions])
        } catch {
            call.reject("could not store summary: \(error.localizedDescription)")
        }
    }

    @objc func read(_ call: CAPPluginCall) {
        do {
            guard let s = try SharedSummaryStore.read() else {
                call.resolve(["present": false])
                return
            }
            call.resolve([
                "present": true,
                "currency": s.currency,
                "safe": s.safe,
                "perWeek": s.perWeek,
                "daysLeft": s.daysLeft,
                "budget": s.budget,
                "spent": s.spent,
                "remaining": s.remaining,
                "cycleEnd": s.cycleEnd,
                "updatedAt": s.updatedAt
            ])
        } catch {
            // A blob written by an older, incompatible version decodes to nothing useful.
            // Clearing beats propagating a decode error the caller cannot act on.
            SharedSummaryStore.clear()
            call.resolve(["present": false])
        }
    }

    // Called on logout — the summary must not outlive the session that produced it.
    @objc func clear(_ call: CAPPluginCall) {
        SharedSummaryStore.clear()
        PendingExpenseStore.clear()
        call.resolve()
    }
}
