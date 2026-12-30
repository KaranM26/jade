import SwiftUI
import JadeCore

/// The Overview hero since 2026-12-14 (D-founder-24): the cycle as a plain statement.
/// Left over so far = money in − bills − everyday. Nothing from the setup plan is subtracted;
/// the plan only adds the optional "free to spend" line when the user set a savings goal.
/// One card and one type for the hero, so the screen does not jump.
public struct LedgerHero: View {
    public let ledger: Ledger
    public let days: CycleDays
    public let currency: String
    public let asOf: String?
    /// D-founder-36: in your accounts + owed to you − what you owe; nil until balances are known.
    public let standing: OverviewModel.Standing?
    /// Walk finding 2: the plan's pay was due in the days a statement that ends early does not cover.
    public var payMayHaveComeAfter: CalendarDay? = nil
    /// Flow 15 §1.4a: "Still to come" opens the Bills still to come sheet; nil (sample data) leaves it plain text.
    public var onBills: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(ledger: Ledger, days: CycleDays, currency: String, asOf: String? = nil, standing: OverviewModel.Standing? = nil,
                payMayHaveComeAfter: CalendarDay? = nil, onBills: (() -> Void)? = nil) {
        self.ledger = ledger; self.days = days; self.currency = currency; self.asOf = asOf; self.standing = standing
        self.payMayHaveComeAfter = payMayHaveComeAfter; self.onBills = onBills
    }

    /// Walk finding 1 / Flow 15 §2 "No salary yet": the plan's pay is its own line, never money in.
    var expectedLine: String? {
        guard let e = ledger.expectedIn else { return nil }
        // Flow 16 S7: "very irregular" pay has no day to expect it on
        let line = ledger.expectedOnDay ? String(localized: "Expected: about \(whole(e)) around the \(DayText.ordinal(days.start.day)) (your plan)")
            : String(localized: "Expected: about \(whole(e)) (your plan)")
        guard let after = payMayHaveComeAfter else { return line }
        return line + " · " + String(localized: "may have come in after \(DayText.short(after.iso))")
    }
    /// The big number: this cycle's in − out (D-founder-36 took the carry-over back out).
    var total: Double { ledger.leftOver }

    private var ink2: Color { Jade.darkHero ? Jade.heroInk2 : Jade.ink2 }
    private var ink3: Color { Jade.darkHero ? Jade.heroInk2 : Jade.ink3 }
    private var tint: Color {
        let d = Jade.darkHero
        // Flow 15 §2 "No salary yet": a negative month before the pay arrives is in ink, not red
        if total < 0 && ledger.inIsExpected { return d ? Jade.heroInk : Jade.ink }
        return total >= 0 ? (d ? Jade.heroPos : Jade.positive) : (d ? Jade.heroInk : Jade.negative)
    }
    func money(_ v: Double) -> String { Money.text(v, currency) }
    func whole(_ v: Double) -> String { (v < 0 ? "−" : "") + currency + Money.num(abs(v), 0) }

    // Karan 2026-12-15: one name whatever the sign; the minus says it was a short month
    var label: String { String(localized: "Net this month") }

    /// Flow 15 §2 "No salary yet": "−€410: more went out than came in so far".
    var soFarLine: String? {
        guard ledger.inIsExpected, total < 0 else { return nil }
        return String(localized: "More went out than came in so far.")   // the amount is the big number above it (Design recheck)
    }

    /// D-founder-36: a short month is not being broke. Say what covered it.
    var coveredLine: String? {
        guard let s = standing, ledger.leftOver < 0, s.inAccounts > 0 else { return nil }
        return String(localized: "Covered by your current balance of \(whole(s.inAccounts)).")
    }

    /// "Where you stand: −€2.925" and what makes it up; only the parts that are there.
    var standingParts: String? {
        guard let s = standing, s.owedToYou > 0 || s.youOwe > 0 else { return nil }
        var p = [String(localized: "\(whole(s.inAccounts)) current balance")]
        if s.owedToYou > 0 { p.append(String(localized: "+ \(whole(s.owedToYou)) owed to you")) }
        if s.youOwe > 0 { p.append(String(localized: "− \(whole(s.youOwe)) you owe")) }
        return p.joined(separator: " ")
    }

    var dueLine: String? {
        let due = ledger.stillToCome
        guard !due.isEmpty, days.left > 0 else { return nil }
        let total = due.reduce(0) { $0 + $1.amount }
        let names = due.prefix(2).map(\.name).joined(separator: ", ")
        return due.count > 2
            ? String(localized: "Still to come: \(names) and \(due.count - 2) more, about \(whole(total))")
            : String(localized: "Still to come: \(names), about \(whole(total))")
    }

    /// Design check 12-30: when no typed bill is held but some are marked "Not this cycle", the way back into the sheet
    /// stands in for the Still to come line.
    var skippedLine: String? {
        guard onBills != nil, dueLine == nil, !ledger.stillToCome.contains(where: { $0.billKey != nil }) else { return nil }
        let skipped = ledger.typedBills.filter(\.skipped)
        guard !skipped.isEmpty else { return nil }
        let names = skipped.prefix(2).map(\.name).joined(separator: ", ")
        let all = skipped.count > 2 ? String(localized: "\(names) and \(skipped.count - 2) more") : names
        return String(localized: "Not this cycle: \(all) ›")
    }

    /// A bill Jade is not sure was paid: the way into the sheet's questions.
    var checkLine: String? {
        guard onBills != nil, ledger.stillToCome.contains(where: { $0.question != nil }) else { return nil }
        return String(localized: "Already paid? Check ›")
    }

    /// D-founder-26: moved money is shown, never hidden. Neither in nor out, so it does not change left over.
    var movedLine: String? {
        let o = ledger.movedOut, i = ledger.movedIn
        switch (o > 0, i > 0) {
        case (true, true): return String(localized: "Own transfers: \(whole(o)) out, \(whole(i)) in. Not counted in or out.")
        case (true, false): return String(localized: "Own transfers out: \(whole(o)). Not counted as money out.")
        case (false, true): return String(localized: "Own transfers in: \(whole(i)). Not counted as money in.")
        default: return nil
        }
    }

    /// D-founder-35: loan money that came through and went back is neither in nor out
    var loanLine: String? {
        let i = ledger.loanIn, o = ledger.loanOut
        switch (i > 0, o > 0) {
        case (true, true): return String(localized: "Loans and deposits: \(whole(i)) in, \(whole(o)) out. Not counted in or out.")
        case (true, false): return String(localized: "Loans and deposits: \(whole(i)) in. Not counted as money in.")
        case (false, true): return String(localized: "Loans and deposits: \(whole(o)) out. Not counted as money out.")
        default: return nil
        }
    }

    /// B3: rows still in another currency, left out until converted
    var foreignLine: String? {
        guard ledger.notCounted > 0 else { return nil }
        let codes = ledger.notCountedCodes.joined(separator: ", ")
        return ledger.notCounted == 1 ? String(localized: "1 payment in \(codes) not counted yet. Convert it in Sort them out.")
                                      : String(localized: "\(ledger.notCounted) payments in \(codes) not counted yet. Convert them in Sort them out.")
    }

    var planLine: String? {
        // before the pay arrives, left over is naturally below the goal: no "short of your savings goal" yet
        guard !ledger.inIsExpected, let free = ledger.freeToSpend else { return nil }
        if ledger.dueTotal > 0 {   // Flow 15 §1.4a: the held-back bills are named in the line
            return free >= 0
                ? String(localized: "Free to spend: \(whole(free)) after bills still to come and your \(whole(ledger.savingsGoal)) savings goal")
                : String(localized: "\(whole(-free)) short of your \(whole(ledger.savingsGoal)) savings goal, bills still to come included")
        }
        return free >= 0
            ? String(localized: "Free to spend: \(whole(free)) after your \(whole(ledger.savingsGoal)) savings goal")
            : String(localized: "\(whole(-free)) short of your \(whole(ledger.savingsGoal)) savings goal")
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label.uppercased())
                    .font(.jade(size: 12, weight: .semibold)).kerning(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(ink3)
                Spacer()
                Text("Day \(days.passed)/\(days.total)")
                    .font(.jade(size: 12, weight: .medium))
                    .lineLimit(1).fixedSize()
                    .foregroundStyle(Jade.darkHero ? Jade.heroInk : Jade.ink3)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Jade.darkHero ? Jade.heroChip : Jade.hairline, in: Capsule())
            }
            Text(whole(total))
                .font(.jade(size: 44, weight: .bold))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.4)
                .foregroundStyle(tint)
                .contentTransition(.numericText(value: total))
                .animation(reduceMotion ? nil : Motion.money, value: total)
                .deltaFlash(total)
            if let soFarLine {
                Text(soFarLine).font(.jade(size: 13.5, weight: .semibold))
                    .foregroundStyle(ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let coveredLine {
                Text(coveredLine).font(.jade(size: 13.5, weight: .semibold))
                    .foregroundStyle(ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let asOf {
                Text("as of \(DayText.short(asOf))")
                    .font(.jade(size: 13, weight: .semibold))
                    .foregroundStyle(Jade.darkHero ? Jade.heroWarn : Jade.warn)
            }
            StatStrip(cells: [
                StatCell(label: String(localized: "Money in"), value: "+" + money(ledger.moneyIn)),
                StatCell(label: String(localized: "Bills"), value: "−" + money(ledger.bills)),
                StatCell(label: String(localized: "Everyday"), value: "−" + money(ledger.everyday)),
            ], onHero: Jade.darkHero).padding(.top, 8)
            if let expectedLine {
                Text(expectedLine).font(.jade(size: 12.5)).foregroundStyle(ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let foreignLine {
                Label(foreignLine, systemImage: "coloncurrencysign.circle")
                    .font(.jade(size: 12.5)).foregroundStyle(ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let dueLine {
                Button { onBills?() } label: {
                    Text(dueLine).font(.jade(size: 13)).foregroundStyle(ink2).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())   // Design recheck 12-30: a tap beside the words counts too
                }
                .buttonStyle(.plain).disabled(onBills == nil).padding(.top, 4)
            }
            if let skippedLine {
                Button { onBills?() } label: {
                    Text(skippedLine).font(.jade(size: 13)).foregroundStyle(ink2).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())   // Design recheck 12-30: a tap beside the words counts too
                }
                .buttonStyle(.plain).padding(.top, 4)
            }
            if let checkLine {
                Button { onBills?() } label: {
                    Text(checkLine).font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.darkHero ? Jade.heroInk : Jade.accent)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())   // Design recheck 12-30: a tap beside the words counts too
                }
                .buttonStyle(.plain)
            }
            if let movedLine {
                Label(movedLine, systemImage: "arrow.left.arrow.right")
                    .font(.jade(size: 12.5)).foregroundStyle(ink3).fixedSize(horizontal: false, vertical: true)
            }
            if let loanLine {
                Label(loanLine, systemImage: "person.2")
                    .font(.jade(size: 12.5)).foregroundStyle(ink3).fixedSize(horizontal: false, vertical: true)
            }
            if let planLine {
                Text(planLine).font(.jade(size: 13, weight: .semibold)).foregroundStyle(ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let standingParts, let s = standing {
                Divider().overlay(Jade.darkHero ? Jade.heroChip : Jade.hairline).padding(.top, 4)
                HStack(alignment: .firstTextBaseline) {
                    Text("Where you stand").font(.jade(size: 13, weight: .semibold)).foregroundStyle(ink2)
                    Spacer()
                    Text(whole(s.net)).font(.jade(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(Jade.darkHero ? Jade.heroInk : Jade.ink)
                }
                Text(standingParts).font(.jade(size: 12.5)).monospacedDigit().foregroundStyle(ink3).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Jade.darkHero ? Jade.hero : Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.darkHero ? .clear : Jade.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Bills still to come")) { onBills?() }
        .accessibilityLabel([label + ", " + whole(total), asOf.map { String(localized: "as of \(DayText.short($0))") }, soFarLine, coveredLine, standingParts.map { String(localized: "Where you stand") + " " + whole(standing?.net ?? 0) + ", " + $0 },
                             String(localized: "Money in") + " " + money(ledger.moneyIn), expectedLine,
                             String(localized: "Bills") + " " + money(ledger.bills),
                             String(localized: "Everyday") + " " + money(ledger.everyday),
                             dueLine, skippedLine, checkLine, movedLine, loanLine, foreignLine, planLine].compactMap { $0 }.joined(separator: ", "))
    }
}
