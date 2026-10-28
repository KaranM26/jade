import SwiftUI
import JadeCore

/// Flow 03's hero, in its three forms. One render path, and the app decides which
/// form leads — not a control the user has to operate.
///
/// The copy lives here rather than in JadeCore on purpose: JadeCore decides WHICH
/// sentence is true, this decides how it reads. The strings are English-only for
/// now and are the one thing in this file that is knowingly unfinished — the web
/// build carries every one of them in EN and DE, and porting the dictionary is
/// its own step rather than a handful of literals smuggled in here.
public struct VerdictHero: View {
    public let mood: HeroMood
    public let remaining: Double
    public let perDay: Double
    public let budget: Double
    public let days: CycleDays
    /// Flow 03 · G3, decided in JadeCore: after 17:00, and on the last day of a
    /// cycle, the question stops being "what can I spend a day" and becomes
    /// "what is left for today".
    public let emphasis: HeroEmphasis
    public let currency: String
    public let asOf: String?
    /// The stat strip under the sentence (D4): label, value, and a colour only when the value needs one.
    var strip: [StatCell] = []
    /// `heroPerDayFloor` in the profile's currency (the model's `perDayFloor`).
    var perDayFloor: Double = heroPerDayFloor
    /// the shape tint's "comfortable" line (€60), scaled to the currency like `perDayFloor`
    var shapeFloor: Double = 60
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(mood: HeroMood, remaining: Double, perDay: Double, budget: Double,
                days: CycleDays, emphasis: HeroEmphasis = .perDay,
                currency: String, asOf: String? = nil) {
        self.mood = mood; self.remaining = remaining; self.perDay = perDay
        self.budget = budget; self.days = days; self.emphasis = emphasis
        self.currency = currency; self.asOf = asOf
    }

    var lastDay: Bool { days.isLastDay }

    var label: String {
        switch mood {
        case .over: return String(localized: "Over budget")
        case .verdict: return emphasis == .today ? String(localized: "Yours today") : String(localized: "Yours per day")
        case .shape: return String(localized: "Left this cycle")
        }
    }

    var amount: Double {
        switch mood {
        case .over: return abs(remaining)
        case .verdict: return max(0, perDay)
        case .shape: return max(0, remaining)
        }
    }

    var line: String {
        switch mood {
        case .over:
            return lastDay ? String(localized: "on the last day of this cycle") : String(localized: "with \(days.left) days still to go")
        case .verdict:
            return lastDay ? String(localized: "the last day of this cycle") : String(localized: "for each of the \(days.left) days left")
        case .shape:
            return String(localized: "across the \(days.left) days left")
        }
    }

    var sub: String? {
        switch mood {
        case .over: return String(localized: "of a \(money(budget)) budget")
        case .verdict: return String(localized: "\(money(remaining)) left in total")
        case .shape: return days.left > 0 ? String(localized: "about \(money(max(0, perDay))) a day") : nil
        }
    }

    /// The colour is a fact about the number, not a mood: over is negative, a
    /// thin per-day figure warns, everything else is fine. No adjective anywhere
    /// in the copy does this job — the number says it.
    var tint: Color {
        let d = Jade.darkHero
        // On the moss card (2026-10-28, Karan): pale green when fine, plain cream otherwise — the pink and
        // yellow read as noise there; the line under the number still says "over" / how thin.
        let pos = d ? Jade.heroPos : Jade.positive, warn = d ? Jade.heroInk : Jade.warn, neg = d ? Jade.heroInk : Jade.negative
        switch mood {
        case .over: return neg
        case .verdict: return perDay < perDayFloor * 3 ? warn : pos
        case .shape: return remaining > shapeFloor ? pos : remaining > 0 ? warn : neg
        }
    }
    private var ink2: Color { Jade.darkHero ? Jade.heroInk2 : Jade.ink2 }
    private var ink3: Color { Jade.darkHero ? Jade.heroInk2 : Jade.ink3 }

    func money(_ v: Double) -> String { "\(currency)\(Int(v.rounded()))" }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label.uppercased())
                    .font(.jade(size: 12, weight: .semibold)).kerning(0.8)
                    .foregroundStyle(ink3)
                Spacer()
                Text("Day \(days.passed)/\(days.total)")
                    .font(.jade(size: 12, weight: .medium))
                    .foregroundStyle(Jade.darkHero ? Jade.heroInk : Jade.ink3)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Jade.darkHero ? Jade.heroChip : Jade.hairline, in: Capsule())
            }
            Text(money(amount))
                .font(.jade(size: 44, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                // countUp: rolls old → new (direction is the honesty signal), never on first paint
                .contentTransition(.numericText(value: amount))
                .animation(reduceMotion ? nil : Motion.money, value: amount)
                .deltaFlash(amount)
            HStack(spacing: 6) {
                Text(line).font(.jade(size: 13)).foregroundStyle(ink2)
                if let asOf {
                    // Flow 03: a stale number is dated in the hero itself, not only
                    // in a banner above it. The banner can be scrolled past.
                    Text("· as of \(DayText.short(asOf))")
                        .font(.jade(size: 13, weight: .semibold))
                        .foregroundStyle(Jade.darkHero ? Jade.heroWarn : Jade.warn)
                }
            }
            if let sub {
                Text(sub).font(.jade(size: 12.5)).foregroundStyle(ink3)
            }
            if !strip.isEmpty { StatStrip(cells: strip, onHero: Jade.darkHero).padding(.top, 8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Jade.darkHero ? Jade.hero : Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.darkHero ? .clear : Jade.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(money(amount)), \(line)" + strip.map { ", \($0.label) \($0.value)" }.joined())
    }
}
