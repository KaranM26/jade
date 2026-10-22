import Foundation

/// A2 — the lock. Ported in spirit from `localGate` / `askBiometricOptIn` in web/app.html,
/// with one deliberate difference in WHERE the gate sits.
///
/// The web puts the device secret itself behind Face ID (a Keychain item with a
/// biometric ACL). Natively the secret is `AfterFirstUnlockThisDeviceOnly` on purpose
/// (DeviceStore), so a background wake can open the store without a prompt — the wall
/// that stopped rung B on the web (decided 2026-09-05). A biometric ACL would rebuild
/// that wall. So the native gate is the APP: nothing is shown, and the store is not
/// opened for display, until the owner has confirmed it is them.
///
/// The policy is plain values so `swift test` can pin it; LocalAuthentication lives in JadeUI.
public struct LockSettings: Codable, Equatable, Sendable {
    /// The owner chose the lock.
    public var enabled = false
    /// The one-time "Lock this with Face ID?" question has been answered, either way.
    public var asked = false
    public init(enabled: Bool = false, asked: Bool = false) { self.enabled = enabled; self.asked = asked }
}

public enum LockPolicy {
    /// Away this long and the app locks again on return. A glance at a message and
    /// back is not "away"; five minutes is long enough for the phone to change hands.
    public static let relockAfter: TimeInterval = 5 * 60

    /// Locked at a cold launch, when the lock is on and the device can check anyone at all.
    /// No passcode and no biometrics means there is nothing to check against: open, as the
    /// web does when there is no gate (a lock nobody can open is worse than none).
    public static func lockedAtLaunch(_ s: LockSettings, canAuthenticate: Bool) -> Bool {
        s.enabled && canAuthenticate
    }

    /// Back in the foreground: lock again only after a real absence.
    public static func relock(_ s: LockSettings, canAuthenticate: Bool, backgroundedAt: Date?, now: Date,
                              after: TimeInterval = relockAfter) -> Bool {
        guard s.enabled, canAuthenticate, let t = backgroundedAt else { return false }
        return now.timeIntervalSince(t) >= after
    }

    /// The opt-in is offered once, on a device with real biometrics (a passcode-only phone
    /// can still turn it on in Settings), once there is data worth guarding.
    public static func offerDue(_ s: LockSettings, hasBiometrics: Bool, hasData: Bool) -> Bool {
        !s.asked && !s.enabled && hasBiometrics && hasData
    }
}
