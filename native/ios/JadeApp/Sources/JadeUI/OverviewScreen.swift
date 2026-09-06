import SwiftUI
import JadeCore

/// The first native screen, and the one the whole journey turns on: "can I spend
/// this, right now?"
///
/// Everything shown is computed by JadeCore, which is a checked port of the
/// shipping web logic — this file decides layout and copy and nothing else. If a
/// number here is wrong, the vector test in JadeCoreTests failed first.
public struct OverviewScreen: View {
    /// A plain `let`, deliberately not `@State`. A value copied into `@State` is
    /// captured the first time the view is built and never again — so replacing
    /// the store would leave the OLD numbers on screen under the new data. On a
    /// budget screen that is the worst possible bug and the cheapest to avoid.
    let model: OverviewModel
    /// The stale banner's one action. There is no bank rail in this build, so
    /// the way to make a number current is to import a fresher backup.
    let onImportAgain: () -> Void

    public init(model: OverviewModel, onImportAgain: @escaping () -> Void) {
        self.model = model; self.onImportAgain = onImportAgain
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.cycleLabel)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Jade.ink3)

                // The slot above the hero holds EXACTLY ONE occupant, in the
                // order Flow 07 §8 sets: consent before staleness. A consent
                // that has run out is why the data went stale, so saying both
                // is saying the same thing twice and burying the cause.
                if let consent = model.consent {
                    ConsentBanner(consent: consent)
                } else {
                    StaleBanner(freshness: model.freshness,
                                actionTitle: "Import again", onRefresh: onImportAgain)
                }

                VerdictHero(mood: model.mood, remaining: model.remaining, perDay: model.perDay,
                            budget: model.budget.viewBudget, days: model.days,
                            emphasis: model.emphasis,
                            currency: model.currency, asOf: model.heroAsOf)

                SpentRow(spent: model.totals.spent, budget: model.budget.viewBudget,
                         currency: model.currency)

                if model.cyclesMissed > 0 {
                    // Flow 07. States the gap, offers the way back, and says nothing
                    // at all about where they were.
                    WelcomeBackCard(cyclesMissed: model.cyclesMissed)
                }
            }
            .padding(16)
        }
        .background(Jade.bg)
        .navigationTitle("Overview")
    }
}

struct SpentRow: View {
    let spent: Double
    let budget: Double
    let currency: String

    var fraction: Double { budget > 0 ? min(1.3, spent / budget) : 0 }
    var over: Bool { spent > budget }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Spent").font(.system(size: 12.5)).foregroundStyle(Jade.ink3)
                Spacer()
                Text("\(currency)\(Int(spent.rounded())) of \(currency)\(Int(budget.rounded()))")
                    .font(.system(size: 13.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(Jade.ink)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Jade.hairline)
                    Capsule().fill(over ? Jade.negative : Jade.forest)
                        .frame(width: geo.size.width * min(1, fraction))
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
    }
}

struct WelcomeBackCard: View {
    let cyclesMissed: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Welcome back").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Jade.ink)
            Text(cyclesMissed == 1
                 ? "One cycle closed while you were away."
                 : "\(cyclesMissed) cycles closed while you were away.")
                .font(.system(size: 12.5)).foregroundStyle(Jade.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
    }
}
