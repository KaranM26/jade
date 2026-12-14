import SwiftUI
import JadeCore

/// Flow 07 · G1. A bank grants access 90 days at a time, and before this the
/// ninetieth day arrived with nothing said anywhere the user looks — the
/// transactions simply stopped, and the hero went on being confident about a
/// number that had stopped moving.
///
/// It states the date and never blocks. In the last week, and once it has run
/// out, it offers Reconnect: a fresh consent for the same bank, the same button
/// the Flow 07 lapse card has (D-engineering-4, 2026-11-24; Security's cap rule
/// lives in BankModel.renew). On sample data there is no rail, so no button.
public struct ConsentBanner: View {
    public let consent: Consent
    var onReconnect: (() -> Void)? = nil

    public init(consent: Consent) { self.consent = consent }
    init(consent: Consent, onReconnect: (() -> Void)?) { self.consent = consent; self.onReconnect = onReconnect }

    var title: String {
        let bank = consent.bank ?? String(localized: "Your bank")
        return consent.state == .expired
            ? String(localized: "\(bank) access has run out")
            : String(localized: "\(bank) access runs out on \(consent.date)")
    }

    var detail: String {
        consent.state == .expired
            ? String(localized: "\(Brand.name) stopped receiving transactions on \(consent.date), so anything since then is missing from the numbers below. Reconnect to bring it up to date.")
            // The days are said out loud as well as the date: "the 1st" is a
            // date, "13 days" is how urgent it is.
            : consent.days == 1 ? String(localized: "1 day left. Reconnecting takes about a minute.") : String(localized: "\(consent.days) days left. Reconnecting takes about a minute.")
    }

    var tint: Color { consent.state == .expired ? Jade.negative : Jade.warn }

    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: consent.state == .expired
                  ? "exclamationmark.triangle.fill" : "calendar.badge.exclamationmark")
                .font(.jade(size: 16, weight: .medium))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.jade(size: 13.5, weight: .semibold)).foregroundStyle(Jade.ink)
                Text(detail).font(.jade(size: 12.5)).foregroundStyle(Jade.ink2)
                if let onReconnect, consent.offersReconnect {
                    Button(action: onReconnect) {
                        Text("Reconnect").font(.jade(size: 13.5, weight: .semibold)).foregroundStyle(tint)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.35)))
        .accessibilityElement(children: .contain)
    }
}
