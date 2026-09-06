import SwiftUI
import JadeCore

/// Flow 03 / G2. It sits ABOVE the hero, "where the lie would otherwise be told".
/// It states the age and offers the one action that fixes it — and it never
/// scolds, because a lapse that feels judged becomes permanent (Flow 07).
public struct StaleBanner: View {
    public let freshness: Freshness
    /// What the one action is CALLED, decided by the caller rather than here.
    ///
    /// Flow 03 says "Reconnect" for a bank rail, and it will again — but this
    /// build has no bank rail at all: every number in it arrived through an
    /// imported backup, so a Reconnect button would be a promise the app cannot
    /// keep. The label is a parameter so the flow's wording comes back for free
    /// the day bank connections land natively.
    public let actionTitle: String
    public let onRefresh: () -> Void

    public init(freshness: Freshness, actionTitle: String? = nil, onRefresh: @escaping () -> Void) {
        self.freshness = freshness
        self.actionTitle = actionTitle
            ?? (freshness.source == .bank ? "Reconnect" : "Import again")
        self.onRefresh = onRefresh
    }

    var title: String {
        switch freshness.source {
        case .bank: return freshness.bank.map { "\($0) hasn't synced" } ?? "Your bank hasn't synced"
        case .file, .none: return "This is from your last import"
        }
    }

    var detail: String {
        let since = freshness.since.flatMap { CalendarDay(iso: $0) }
        let dated = since.map { "since \($0.iso)" } ?? "recently"
        return "The number below has not changed \(dated), so it may not be about today."
    }

    public var body: some View {
        if freshness.state == .stale {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Jade.gold)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text(detail).font(.system(size: 12.5)).foregroundStyle(Jade.ink2)
                    Button(action: onRefresh) {
                        Text(actionTitle).font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Jade.forest)
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Jade.gold.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.gold.opacity(0.35)))
        }
    }
}
