import SwiftUI

/// URLs opened into the app (today: the bank's return, `com.karan.finly://bank-callback`).
/// The device app's `onOpenURL` drops them here because the root view may not
/// exist yet — a cold launch sits behind the lock gate — and the root takes
/// them once it does.
@MainActor @Observable
public final class IncomingURL {
    public static let shared = IncomingURL()
    public private(set) var url: URL?
    public func receive(_ url: URL) { self.url = url }
    func take() -> URL? { defer { url = nil }; return url }
}
