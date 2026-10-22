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
    /// Flow 01's setup card, when the root decides it is due; nil hides it.
    let setup: (open: () -> Void, dismiss: () -> Void)?
    /// Flow 04's review card, when the root decides it is due.
    var review: (open: () -> Void, dismiss: () -> Void)? = nil
    /// The "+" menu: by hand (B6), a receipt (B5), a statement (B4). Nil on sample data.
    let onAdd: ((AddKind) -> Void)?
    enum AddKind { case manual, receipt, statement }

    public init(model: OverviewModel, onImportAgain: @escaping () -> Void) {
        self.init(model: model, onImportAgain: onImportAgain, setup: nil, onAdd: nil)
    }

    init(model: OverviewModel, onImportAgain: @escaping () -> Void,
         setup: (open: () -> Void, dismiss: () -> Void)?,
         review: (open: () -> Void, dismiss: () -> Void)? = nil, onAdd: ((AddKind) -> Void)?) {
        self.model = model; self.onImportAgain = onImportAgain; self.setup = setup; self.onAdd = onAdd; self.review = review
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.cycleLabel)
                    .font(.jade(size: 12.5, weight: .medium))
                    .foregroundStyle(Jade.ink3)

                if let setup { SetupCard(onOpen: setup.open, onDismiss: setup.dismiss) }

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
                // Flow 04: shares the slot, below consent and staleness, which explain the number first.
                if let review, model.consent == nil, model.freshness.state != .stale {
                    ReviewCard(unplaced: model.unplaced, currency: model.currency, onOpen: review.open, onDismiss: review.dismiss)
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
        .toolbar {
            if let onAdd {
                Menu {
                    Button { onAdd(.manual) } label: { Label("Add by hand", systemImage: "square.and.pencil") }
                    Button { onAdd(.receipt) } label: { Label("Scan a receipt", systemImage: "doc.viewfinder") }
                    Button { onAdd(.statement) } label: { Label("Import a statement", systemImage: "doc.text") }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Add spending")
            }
        }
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
                Text("Spent").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                Spacer()
                Text("\(currency)\(Int(spent.rounded())) of \(currency)\(Int(budget.rounded()))")
                    .font(.jade(size: 13.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(Jade.ink)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Jade.hairline)
                    Capsule().fill(over ? Jade.negative : Jade.accent)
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
            Text("Welcome back").font(.jade(size: 13.5, weight: .semibold)).foregroundStyle(Jade.ink)
            Text(cyclesMissed == 1
                 ? "One cycle closed while you were away."
                 : "\(cyclesMissed) cycles closed while you were away.")
                .font(.jade(size: 12.5)).foregroundStyle(Jade.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// Flow 04 §4: a count and an amount, because the amount is what makes it worth tapping.
struct ReviewCard: View {
    let unplaced: Corrections.Unplaced
    let currency: String
    let onOpen: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "questionmark.circle").foregroundStyle(Jade.warn)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(unplaced.count) transaction\(unplaced.count == 1 ? " needs" : "s need") a category").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text("That’s \(currency)\(JSNumber.toFixed(unplaced.amount, 0)) of this cycle \(Brand.name) can’t place. Fixing it makes the number right.")
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
            }
            HStack {
                Button(action: onOpen) {
                    Text("Sort them out").font(.jade(size: 14, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
                }
                Button("Later", action: onDismiss).font(.jade(size: 14)).foregroundStyle(Jade.ink3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
    }
}
