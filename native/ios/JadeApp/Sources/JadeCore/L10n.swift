import Foundation

/// A8 — which language the app speaks. The phone decides (Settings → Jade → Language, or the
/// phone's own language), through the localizations the device app ships: `Localizable.xcstrings`
/// in JadeDevice/Jade. Every user-facing sentence is either a SwiftUI literal or
/// `String(localized:)`, both of which read that catalog from the main bundle; under `swift test`
/// the main bundle has no catalog, so everything stays English and the vectors stay exact.
public enum L10n {
    /// Tests bind this (`L10n.$override.withValue("de") { … }`) to check the German path; task-local,
    /// so a test in German cannot leak into suites running beside it. The app never sets it.
    @TaskLocal public static var override: String?

    /// "de" or "en" — also what the edge functions receive as `lang`.
    public static var language: String {
        if let o = override { return o }
        return Bundle.main.preferredLocalizations.first?.hasPrefix("de") == true ? "de" : "en"
    }
    public static var isGerman: Bool { language == "de" }

    /// One of the template tables ported verbatim from the web: the web's own German when the
    /// app speaks German (`WebDE`, generated from web/app.html), the native English otherwise.
    static func web(_ webKey: String, english: String) -> String {
        isGerman ? (WebDE.strings[webKey] ?? english) : english
    }

    /// `catLabel`'s month names and the spoken ones, in the app's language.
    static let monthsShort = ["en": ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"],
                              "de": ["Jän.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sep.", "Okt.", "Nov.", "Dez."]]
    static let monthsLong = ["en": ["January", "February", "March", "April", "May", "June", "July", "August",
                                    "September", "October", "November", "December"],
                             "de": ["Jänner", "Februar", "März", "April", "Mai", "Juni", "Juli", "August",
                                    "September", "Oktober", "November", "Dezember"]]
}
