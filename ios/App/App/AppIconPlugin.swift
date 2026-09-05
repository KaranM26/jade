import Foundation
import Capacitor
import UIKit

// Alternate app icons, one per palette (GO Club ships ~30 and treats it as a
// headline feature; Jade has five palettes, so five icons is the same idea at a
// fraction of the cost).
//
// The icons themselves live in Assets.xcassets as AppIcon-<Palette>.appiconset
// and are declared to the compiler by ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES
// in the target's build settings — that is what makes them addressable by name
// here, and what makes Xcode write the CFBundleAlternateIcons plist entries.
//
// iOS shows its own "You have changed the icon for Jade" alert on every
// successful change and there is no way to suppress it. That is precisely why
// the app never changes the icon as a side effect of picking a palette: it is a
// separate, deliberate choice in Settings.
@objc(AppIconPlugin)
public class AppIconPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "AppIconPlugin"
    public let jsName = "AppIcon"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "supported", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "current", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "set", returnType: CAPPluginReturnPromise)
    ]

    @objc func supported(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            call.resolve(["supported": UIApplication.shared.supportsAlternateIcons])
        }
    }

    // "" means the primary icon is in use — UIKit reports nil for it
    @objc func current(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            call.resolve(["name": UIApplication.shared.alternateIconName ?? ""])
        }
    }

    // pass "" (or omit) to go back to the primary icon
    @objc func set(_ call: CAPPluginCall) {
        let raw = call.getString("name") ?? ""
        DispatchQueue.main.async {
            guard UIApplication.shared.supportsAlternateIcons else {
                call.reject("Alternate icons are not supported on this device")
                return
            }
            let name: String? = raw.isEmpty ? nil : raw
            // setting the icon that is already active is a no-op that still
            // triggers the system alert, so skip it
            if name == UIApplication.shared.alternateIconName {
                call.resolve()
                return
            }
            UIApplication.shared.setAlternateIconName(name) { error in
                if let error = error {
                    call.reject(error.localizedDescription)
                } else {
                    call.resolve()
                }
            }
        }
    }
}
