import Foundation
import JadeCore

/// H6: what the device app's App Intents call. They run inside the app's own process, so this
/// opens the store the way the background price sweep does (the key is `AfterFirstUnlock`, no
/// Face ID) — and then refuses to say anything when the owner chose the lock (A2): a voice
/// answer must not be a way round it.
public enum VoiceBridge {
    public enum Ask: Sendable { case safeToSpend, daysLeft }

    public static func answer(_ a: Ask) -> String {
        if Demo.isOn { return Voice.closed(.demo) }
        if LockStore.load().enabled { return Voice.closed(.locked) }
        guard let db = (try? DeviceStore.load()) ?? nil, let m = OverviewModel(db: db) else { return Voice.closed(.noData) }
        return a == .safeToSpend ? Voice.safeToSpend(m) : Voice.daysLeft(m)
    }

    /// "Log an expense": hands the A5 link to the root view, which opens the add sheet pre-filled.
    /// It never writes — the owner sees the amount and confirms (and the lock gate still stands in front).
    @MainActor public static func logExpense(amount: Double, note: String?) {
        var c = URLComponents(); c.scheme = DeepLink.scheme; c.host = "add-expense"
        c.queryItems = [URLQueryItem(name: "amount", value: JSNumber.toFixed(amount, 2))] + (note.map { [URLQueryItem(name: "note", value: $0)] } ?? [])
        if let u = c.url { IncomingURL.shared.receive(u) }
    }
}
