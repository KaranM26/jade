import SwiftUI
import JadeCore
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif
#if canImport(UIKit)
import UIKit
#endif

/// A2: the owner's choice, on the device beside the store. Two flags, nothing personal,
/// so UserDefaults; cleared with the store (a fresh start asks again).
enum LockStore {
    static let key = "jade.lock.v1"
    static func load() -> LockSettings {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(LockSettings.self, from: $0) } ?? LockSettings()
    }
    static func save(_ s: LockSettings) { UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// What this device can check. `.deviceOwnerAuthentication`, not the biometrics-only
/// policy: a face that is not recognised falls back to the passcode, so the owner is
/// never locked out of their own data by a pair of sunglasses.
enum Biometrics {
    enum Kind { case faceID, touchID, opticID, passcode, none }

    static var kind: Kind {
        #if canImport(LocalAuthentication)
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .none }
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)   // fills biometryType
        switch c.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .passcode
        }
        #else
        return .none
        #endif
    }
    static var canAuthenticate: Bool { kind != .none }
    static var hasBiometrics: Bool { [.faceID, .touchID, .opticID].contains(kind) }
    static var name: String {
        switch kind {
        case .faceID: return String(localized: "Face ID")
        case .touchID: return String(localized: "Touch ID")
        case .opticID: return String(localized: "Optic ID")
        default: return String(localized: "your passcode")
        }
    }

    /// True when the owner was confirmed. A cancel or a failure is false, never a throw:
    /// the caller offers a retry, nothing destructive.
    static func authenticate(_ reason: String) async -> Bool {
        #if canImport(LocalAuthentication)
        let c = LAContext()
        c.localizedCancelTitle = String(localized: "Not now")
        return (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
        #else
        return true
        #endif
    }
}

/// The lock's state for the whole app. One instance: the gate drives it, Settings and the
/// opt-in change it.
@MainActor @Observable
final class AppLock {
    static let shared = AppLock()

    private(set) var settings = LockStore.load()
    /// Nothing behind the gate is built until this is true — at launch the store is not
    /// even opened for display before the owner is confirmed.
    private(set) var everUnlocked: Bool
    /// Locked again after an absence, over a UI that is kept (open sheets survive).
    private(set) var relocked = false
    var error: String?
    private var backgroundedAt: Date?
    private var authenticating = false

    private init() {
        everUnlocked = !LockPolicy.lockedAtLaunch(LockStore.load(), canAuthenticate: Biometrics.canAuthenticate)
    }

    var isLocked: Bool { !everUnlocked || relocked }

    func unlock() async {
        guard isLocked, !authenticating else { return }
        authenticating = true; error = nil
        let ok = await Biometrics.authenticate(String(localized: "Unlock \(Brand.name)"))
        authenticating = false
        if ok { everUnlocked = true; relocked = false }
        else { error = String(localized: "\(Biometrics.name) could not confirm it was you. Try again.") }
    }

    func phase(_ p: ScenePhase) {
        switch p {
        case .background:
            if backgroundedAt == nil { backgroundedAt = Date() }
        case .active:
            // the Face ID sheet itself makes the app inactive, never background, so it cannot re-lock us
            if LockPolicy.relock(settings, canAuthenticate: Biometrics.canAuthenticate, backgroundedAt: backgroundedAt, now: Date(),
                                 after: Self.relockAfter) {
                relocked = true
            }
            backgroundedAt = nil
        default: break
        }
    }

    /// DEBUG: `-JadeRelockAfter <seconds>`, so the re-lock can be watched without a five-minute wait.
    static var relockAfter: TimeInterval {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-JadeRelockAfter"), i + 1 < a.count, let s = TimeInterval(a[i + 1]) { return s }
        #endif
        return LockPolicy.relockAfter
    }

    var offerDue: Bool { !Demo.isOn && LockPolicy.offerDue(settings, hasBiometrics: Biometrics.hasBiometrics, hasData: DeviceStore.hasStore) }

    /// Turning it on or off both need the owner: someone holding an unlocked phone must
    /// not be able to switch the lock off, and turning it on proves the check works.
    @discardableResult
    func set(enabled: Bool) async -> Bool {
        guard await Biometrics.authenticate(enabled ? String(localized: "Lock \(Brand.name) with \(Biometrics.name)") : String(localized: "Turn off the lock")) else { return false }
        settings.enabled = enabled; settings.asked = true; LockStore.save(settings)
        WidgetPublisher.lockChanged(enabled)
        return true
    }

    func declineOffer() { settings.asked = true; LockStore.save(settings) }

    func reset() { LockStore.clear(); settings = LockSettings(); relocked = false; everUnlocked = true; WidgetPublisher.lockChanged(false) }
}

/// Wraps the whole app. Builds nothing behind it until the owner is confirmed; after that,
/// a re-lock and the app-switcher cover sit in a window ABOVE everything — sheets included —
/// so a lock never throws away what was open.
public struct JadeLockGate<Content: View>: View {
    @Environment(\.scenePhase) private var phase
    @State private var lock = AppLock.shared
    @State private var cover = CoverWindow()
    let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    public var body: some View {
        Group {
            if lock.everUnlocked { content() } else { LockScreen(lock: lock) }
        }
        #if canImport(UIKit)
        .background(WindowAppearanceHook())   // H2: the app's light/dark from the first frame, not after it becomes active
        #endif
        .onChange(of: phase) { _, p in
            lock.phase(p)
            update()
        }
        .onChange(of: lock.relocked) { _, _ in update() }
    }

    /// The cover window: the lock screen after an absence; a blank cover whenever the app is
    /// not in front (the app switcher's snapshot must not show a balance).
    private func update() {
        if lock.everUnlocked && lock.relocked {
            cover.show("lock", LockScreen(lock: lock))
        } else if lock.settings.enabled && lock.everUnlocked && phase != .active {
            cover.show("privacy", PrivacyCover())
        } else {
            cover.hide()
        }
    }
}

/// "Unlock Jade". Fires the prompt as it appears; a failure leaves a retry, never a dead end.
struct LockScreen: View {
    let lock: AppLock

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "lock.shield")
                .font(.system(size: 30, weight: .medium)).foregroundStyle(Jade.accent)
                .frame(width: 64, height: 64)
                .background(Jade.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text("Unlock \(Brand.name)").font(.jade(size: 22, weight: .bold)).foregroundStyle(Jade.ink)
            Text("Your data is encrypted on this device. Confirm it's you to open \(Brand.name).")
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2).multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Text(lock.error ?? " ").font(.jade(size: 13)).foregroundStyle(Jade.negative).multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
            Button { Task { await lock.unlock() } } label: {
                Label("Unlock with \(Biometrics.name)", systemImage: Biometrics.kind == .touchID ? "touchid" : Biometrics.kind == .passcode ? "lock" : "faceid")
                    .font(.jade(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Jade.bg)
        .task { await lock.unlock() }
    }
}

/// What the app switcher sees while the lock is on: the name, no numbers.
struct PrivacyCover: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.shield").font(.system(size: 30, weight: .medium)).foregroundStyle(Jade.accent)
            Text(Brand.name).font(.jade(size: 20, weight: .bold)).foregroundStyle(Jade.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Jade.bg)
    }
}

/// Flow 01's one-time question, after the data first lands. Declining is a real choice
/// (a shared family iPad is a good reason), so "Not now" is a full button, not a link.
struct LockOptInSheet: View {
    let onDone: () -> Void
    @State private var busy = false

    var body: some View {
        // M8: scrolls, and every line wraps, so the largest text sizes never cut the question
        ScrollView {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 26, weight: .medium)).foregroundStyle(Jade.accent)
                .frame(width: 52, height: 52)
                .background(Jade.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text("Lock this with \(Biometrics.name)?").font(.jade(size: 19, weight: .bold)).foregroundStyle(Jade.ink)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text("The key to your data is stored on this device. \(Biometrics.name) can guard it, so only you can open \(Brand.name) — even if someone else picks up your phone.")
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button {
                busy = true
                Task { if await AppLock.shared.set(enabled: true) { onDone() }; busy = false }
            } label: {
                Text("Use \(Biometrics.name)").font(.jade(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
            }
            .disabled(busy)
            Button { AppLock.shared.declineOffer(); onDone() } label: {
                Text("Not now").font(.jade(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Jade.hairline, in: Capsule()).foregroundStyle(Jade.ink)
            }
        }
        .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Jade.bg)
        .interactiveDismissDisabled()
    }
}

/// A window above the app's own (and above any sheet it presents). UIKit, because SwiftUI
/// has no way to draw over a presented sheet from the root.
@MainActor
final class CoverWindow {
    #if canImport(UIKit)
    private var window: UIWindow?
    #endif
    private var kind: String?

    /// Same kind already up: leave it. Rebuilding the lock screen would fire its prompt again.
    func show<V: View>(_ kind: String, _ view: V) {
        #if canImport(UIKit)
        guard kind != self.kind || window == nil else { return }
        self.kind = kind
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = window ?? UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.overrideUserInterfaceStyle = Appearance.current.style
        w.rootViewController = UIHostingController(rootView: view)
        w.isHidden = false
        window = w
        #endif
    }

    func hide() {
        #if canImport(UIKit)
        window?.isHidden = true
        window = nil; kind = nil
        #endif
    }
}

/// Settings → the lock. Hidden on a device that can check nobody (no passcode set).
struct LockSection: View {
    @State private var lock = AppLock.shared
    var body: some View {
        if Biometrics.canAuthenticate {
            Section {
                Toggle("Lock with \(Biometrics.name)", isOn: Binding(
                    get: { lock.settings.enabled },
                    set: { on in Task { await lock.set(enabled: on) } }))
            } footer: {
                Text("Asks for \(Biometrics.name) when \(Brand.name) opens, and again after five minutes away. Changing this asks too.")
            }
        }
    }
}
