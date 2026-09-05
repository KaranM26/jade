import UIKit
import Capacitor

// UIScene lifecycle, adopted 2026-08-15. WWDC26 session 278: an app built against
// the iOS 27 SDK does not launch without a scene manifest, and that SDK is
// unavoidable for Foundation Models, App Intents 2.0 and iOS 27 widgets. Nothing
// forces this today (Xcode 26.6 / iOS 26.5 SDK) — it is done early because it is
// cheap now and a hard gate later.
//
// The load-bearing part is URL handling. The moment a scene delegate exists UIKit
// stops calling application(_:open:options:) altogether and delivers to
// scene(_:openURLContexts:) instead. Capacitor has no scene support of its own —
// ApplicationDelegateProxy is a plain UIApplicationDelegate, there is not one
// scene symbol in the shipped xcframework — so the forwarding below is the only
// thing keeping the com.karan.finly:// bank-consent redirect alive. The chain is:
//   proxy -> Notification.Name.capacitorOpenURL -> AppPlugin -> the 'appUrlOpen'
//   listener at web/app.html:2552 -> handleDeepLink().
// Break the forwarding and the bank callback fails silently, which is the worst
// way for it to fail.
//
// The window and the root CAPBridgeViewController still come from Main.storyboard,
// declared as UISceneStoryboardFile in the scene configuration. UIKit builds both
// and assigns self.window before willConnectTo returns, so there is no
// programmatic window setup here on purpose — less to keep in sync with Capacitor.
class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // A cold launch from a link arrives here and *only* here — the callbacks
        // below fire only while the scene is already connected. Missing this is
        // exactly how a bank redirect does nothing when the app was not running.
        connectionOptions.urlContexts.forEach(handle)
        for activity in connectionOptions.userActivities where activity.activityType == NSUserActivityTypeBrowsingWeb {
            handle(activity)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        URLContexts.forEach(handle)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        handle(userActivity)
    }

    // MARK: - forwarding into Capacitor

    // Rebuilds the options dictionary the proxy expects. AppPlugin reads
    // sourceApplication and openInPlace out of it by raw key, so the two that
    // exist are mapped rather than dropped.
    //
    // This deliberately emits three "deprecated in iOS 26.0" warnings for
    // OpenURLOptionsKey / openInPlace / sourceApplication. They are not fixable
    // here: the deprecation tells you to use UISceneOpenURLOptions, which is
    // exactly what this method receives — the deprecated shape is what
    // ApplicationDelegateProxy demands on the other side. They go away when
    // Capacitor grows real scene support, or when the native rewrite drops the
    // proxy entirely. Do not silence them; they are an accurate record of the
    // one place Jade is still bridging an app-delegate-era API.
    private func handle(_ ctx: UIOpenURLContext) {
        var options: [UIApplication.OpenURLOptionsKey: Any] = [
            .openInPlace: ctx.options.openInPlace
        ]
        if let source = ctx.options.sourceApplication {
            options[.sourceApplication] = source
        }
        _ = ApplicationDelegateProxy.shared.application(UIApplication.shared, open: ctx.url, options: options)
    }

    private func handle(_ userActivity: NSUserActivity) {
        _ = ApplicationDelegateProxy.shared.application(
            UIApplication.shared,
            continue: userActivity,
            restorationHandler: { _ in }
        )
    }
}
