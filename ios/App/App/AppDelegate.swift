import UIKit
import Capacitor

// Scene lifecycle adopted 2026-08-15 — see SceneDelegate.swift for why, and for
// the URL forwarding that used to live in this file.
//
// Deliberately gone from here:
//   var window: UIWindow?        — the scene owns the window now; leaving this
//                                  behind is the classic way to end up with two
//                                  windows, one of them blank.
//   application(_:open:options:) — UIKit no longer calls it once a scene delegate
//   application(_:continue:…)      exists. Both moved to SceneDelegate; keeping
//                                  dead copies here would be a trap for the next
//                                  person debugging a deep link.
//
// The per-app lifecycle stubs also went: their scene-era equivalents belong on
// UISceneDelegate, and empty template methods that no longer even get called are
// worse than nothing. @capacitor/app already observes the UIApplication
// foreground/background notifications directly (AppPlugin.swift:22-38), so the
// JS-visible lifecycle events are unaffected by their removal.
@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        return true
    }

    // Spelled `configurationForConnecting:` — the SDK renamed it from
    // `configurationForConnectingSceneSession:`, and the old name is a hard error
    // now, not a warning. Most scene-migration snippets online still show the old one.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Name and delegate class come from UIApplicationSceneManifest in Info.plist.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

}
