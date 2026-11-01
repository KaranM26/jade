import SwiftUI
import JadeUI

/// The device app: the thinnest possible wrapper whose only job is to exist so
/// `JadeUI` can be run on a phone.
///
/// It is a SEPARATE Xcode project from the package on purpose. The package stays
/// buildable and testable with no project at all (`swift test` on the Mac, no
/// simulator, no Apple account), and this adds the one thing SPM cannot: an iOS
/// app target that can be signed and installed. Nothing but wiring lives here —
/// if a screen needs a decision made, that decision belongs in JadeCore.
///
/// It reads your REAL data, imported once from a portable backup and kept from
/// then on in an encrypted file on this device with its key in the Keychain. The
/// no-argument `JadeRootView()` asks the device what it has and picks the screen
/// from the answer: import, the Overview, or an honest "this will not open".
@main
struct JadeDeviceApp: App {
    init() { JadeFormat.adopt() }

    var body: some Scene {
        WindowGroup {
            // A2: nothing behind this is built until the owner is confirmed (when they chose the lock)
            JadeLockGate { JadeRootView() }
                // the bank's return when it comes back through the bank's own app (Flow 02)
                .onOpenURL { IncomingURL.shared.receive($0) }
        }
        // G8 rung B: price targets checked while the app is closed (Background App Refresh, no entitlement)
        .backgroundTask(.appRefresh(PriceAlertsBackground.taskID)) { await PriceAlertsBackground.run() }
    }
}
