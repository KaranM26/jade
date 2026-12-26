import Foundation
import JadeCore
#if canImport(WidgetKit)
import WidgetKit
#endif

/// H6 — hands the Overview hero's numbers to the widgets (`WidgetSummary`), and takes them back
/// when the phone stops being this person's: sign-out, account deletion, erase. Never in the
/// demo or on sample data: those numbers are not anyone's.
@MainActor
enum WidgetPublisher {
    static func publish(_ m: OverviewModel) {
        guard !Demo.isOn else { return }
        let s = WidgetSummary(currency: m.currency, remaining: m.remaining, budget: m.ledger.moneyIn,   // D-founder-28: in − out
                              spent: m.ledger.out, cycleEnd: m.days.end.iso, updatedAt: Date(),
                              locked: AppLock.shared.settings.enabled)
        var dated = s; dated.dataAsOf = m.heroAsOf   // the hero's own "as of" (walk finding 2)
        dated.noPayments = m.noPayments; dated.payExpected = m.ledger.inIsExpected   // walk finding 1
        if WidgetShare.write(dated) { reload() }
    }

    /// App Lock switched on or off: the widget hides or shows its numbers at once.
    static func lockChanged(_ enabled: Bool) {
        guard var s = WidgetShare.read(), s.locked != enabled else { return }
        s.locked = enabled
        if WidgetShare.write(s) { reload() }
    }

    static func clear() { if WidgetShare.clear() { reload() } }

    private static func reload() {
        #if canImport(WidgetKit) && os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
