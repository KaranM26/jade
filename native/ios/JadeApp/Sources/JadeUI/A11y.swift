import SwiftUI

/// Small VoiceOver helpers (WCAG 2.2.1 / 4.1.3): status changes that appear without focus are spoken, and nothing is time-boxed while VoiceOver runs.
enum A11y {
    static var voiceOver: Bool {
        #if canImport(UIKit)
        UIAccessibility.isVoiceOverRunning
        #else
        false
        #endif
    }
    static func announce(_ s: String) { AccessibilityNotification.Announcement(s).post() }
}

extension View {
    /// WCAG 2.5.8: a 44 pt hit area that keeps the drawn size and layout (the extra is negative padding, so neighbours do not move).
    func target44(h: CGFloat = 0, v: CGFloat = 13) -> some View {
        frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()).padding(.horizontal, -h).padding(.vertical, -v)
    }
}
