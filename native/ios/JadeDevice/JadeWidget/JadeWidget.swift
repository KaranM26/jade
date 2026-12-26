import WidgetKit
import SwiftUI
import JadeCore

// H6 — the home-screen and Lock Screen widgets. They read only `WidgetSummary` from the App
// Group (the Overview hero's numbers and the cycle's last day): no merchants, no transactions.
// With App Lock on they show no numbers at all. Amounts are `.privacySensitive()`, so the
// Lock Screen hides them while the phone is locked.

@main
struct JadeWidgetBundle: WidgetBundle {
    var body: some Widget { LeftThisCycleWidget() }
}

struct LeftThisCycleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.jade.mobile.left", provider: Provider()) { entry in
            EntryView(entry: entry)
        }
        .configurationDisplayName(Text("Left this cycle"))
        .description(Text("What is left to spend this cycle, and about how much a day."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let summary: WidgetSummary?
}

struct Provider: TimelineProvider {
    static let sample = WidgetSummary(currency: "€", remaining: 412, budget: 1200, spent: 788,
                                      cycleEnd: CalendarDay(serial: CalendarDay.today().serial + 13).iso,
                                      updatedAt: Date(), locked: false)

    func placeholder(in context: Context) -> Entry { Entry(date: Date(), summary: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        // The widget gallery shows sample numbers, never the person's own.
        completion(Entry(date: Date(), summary: context.isPreview ? Self.sample : WidgetShare.read()))
    }

    /// The numbers only change when the app writes them (and asks for a redraw). What moves on
    /// its own is the day: one entry per midnight for a week, so days left and per day stay right.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let s = WidgetShare.read()
        let cal = Calendar.current
        var dates = [Date()]
        var d = cal.startOfDay(for: Date())
        for _ in 0..<7 { d = cal.date(byAdding: .day, value: 1, to: d)!; dates.append(d) }
        completion(Timeline(entries: dates.map { Entry(date: $0, summary: s) }, policy: .atEnd))
    }
}

// MARK: - Look

/// The hero card's colours (`Jade.hero`, `heroInk`…), copied: the widget does not link JadeUI.
enum WJade {
    static let hero = dyn(0x45522F, 0xE7DCC8)
    static let heroInk = dyn(0xF2ECDD, 0x242321)
    static let heroInk2 = dyn(0xD5D8C2, 0x4E4B45)
    static let heroChip = dyn(0x56653D, 0xD8CCB5)
    static let heroPos = dyn(0xD8EAB0, 0x3E5226)
    static let heroNeg = dyn(0xFFC7BC, 0x9E2F1E)

    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    /// Hanken Grotesk, listed in this extension's Info.plist (`UIAppFonts`).
    static func jade(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Hanken Grotesk", size: size).weight(weight)
    }
}

// MARK: - Views

struct EntryView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.containerBackground(for: .widget) { WJade.hero }
    }

    private var today: CalendarDay { CalendarDay.today(entry.date) }

    private func money(_ v: Double) -> String {
        Money.locale = .current
        return Money.text(v, entry.summary?.currency ?? "€")
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .empty: note("leaf.fill", String(localized: "Open \(Brand.name) to see what is left."))
        case .locked: note("lock.fill", String(localized: "Locked. Open \(Brand.name) to see your numbers."))
        case .ended: note("calendar", String(localized: "This cycle has ended. Open \(Brand.name) to start the next."))
        case .noPayments: note("leaf.fill", String(localized: "Add your payments in \(Brand.name)."))
        case .payExpected:
            // Design 12-26: dated when the figures are, so "not in yet" is never claimed past what the app knows
            if let d = entry.summary?.asOfDay(today: today, in: .current) {
                note("clock", String(localized: "No pay in yet as of \(DayText.short(d))."))
            } else {
                note("clock", String(localized: "Your pay isn’t in yet."))
            }
        case .numbers(let s): numbers(s)
        }
    }

    private enum State { case empty, locked, ended, noPayments, payExpected, numbers(WidgetSummary) }
    private var state: State {
        guard let s = entry.summary else { return .empty }
        if s.locked { return .locked }
        if s.daysLeft(today: today) == 0 { return .ended }
        if s.noPayments == true { return .noPayments }
        if s.payExpected == true { return .payExpected }
        return .numbers(s)
    }

    // Design recheck 12-26: a note's text stops growing at xxxLarge, so it fits the smallest widget
    private func note(_ icon: String, _ text: String) -> some View {
        noteBody(icon, text).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
    @ViewBuilder private func noteBody(_ icon: String, _ text: String) -> some View {
        switch family {
        case .accessoryInline: Label(text, systemImage: icon)
        case .accessoryCircular: Image(systemName: icon).font(.title2).widgetAccentable()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label { Text(verbatim: Brand.name) } icon: { Image(systemName: icon) }.font(.headline).widgetAccentable()
                Text(text).font(.caption).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.title3).foregroundStyle(WJade.heroPos)
                Spacer(minLength: 0)
                Text(text).font(.jade(15, .medium)).foregroundStyle(WJade.heroInk)
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func numbers(_ s: WidgetSummary) -> some View {
        let days = s.daysLeft(today: today)
        let over = s.remaining < 0
        let perDay = money(s.perDay(today: today))
        // D-engineering-6: no "a day" once the bills still to come take all of what is left
        let daily = !over && s.perDay(today: today) > 0
        // Design 12-26: the lock-screen widgets date an old number too, and the last day is "1 day"
        let asOf = s.asOfDay(today: today).map { DayText.short($0) }
        let left = money(s.remaining)
        let daysText = days == 1 ? String(localized: "Last day of the cycle") : String(localized: "\(days) days left")
        switch family {
        case .accessoryInline:
            // one name whatever the sign (Karan 2026-12-15): the minus says it was a short month
            Text(asOf.map { String(localized: "\(left) left · as of \($0)") }
                 ?? (days == 1 ? String(localized: "\(left) left · 1 day") : String(localized: "\(left) left · \(days) days"))).privacySensitive()
        case .accessoryCircular:
            Gauge(value: min(max(s.budget > 0 ? s.remaining / s.budget : 0, 0), 1)) {
                Text(verbatim: Brand.name)
            } currentValueLabel: {
                Text(verbatim: "\(days)").font(.title3.weight(.semibold))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Left this cycle").font(.caption).widgetAccentable()
                Text(left).font(.jade(22, .bold)).minimumScaleFactor(0.6).lineLimit(1).privacySensitive()
                Text(asOf.map { String(localized: "As of \($0)") }
                     ?? (!daily ? daysText : days == 1 ? String(localized: "\(perDay) a day · 1 day") : String(localized: "\(perDay) a day · \(days) days")))
                    .font(.caption).lineLimit(1).privacySensitive()
            }.frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                hero(s, left: left, perDay: perDay, over: over, daily: daily && s.asOfDay(today: today) == nil)
                VStack(alignment: .leading, spacing: 8) {
                    Spacer(minLength: 0)
                    // nothing in yet: no "of €0" and no empty bar (Design 12-26)
                    if s.budget > 0 {
                        bar(s)
                        Text("Spent \(money(s.spent)) of \(money(s.budget))").font(.jade(12.5)).foregroundStyle(WJade.heroInk2)
                            .lineLimit(2).privacySensitive()
                    }
                    footer(s, daysText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                hero(s, left: left, perDay: perDay, over: over, daily: daily && s.asOfDay(today: today) == nil)
                Spacer(minLength: 4)
                footer(s, daysText)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func hero(_ s: WidgetSummary, left: String, perDay: String, over: Bool, daily: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Left this cycle")
                .font(.jade(12.5, .semibold)).foregroundStyle(WJade.heroInk2)
            Text(left).font(.jade(32, .bold)).tracking(-0.6)
                .foregroundStyle(over ? WJade.heroNeg : WJade.heroInk)
                .minimumScaleFactor(0.5).lineLimit(1).privacySensitive()
            if daily {
                Text("\(perDay) a day").font(.jade(14, .medium)).foregroundStyle(WJade.heroPos)
                    .lineLimit(1).minimumScaleFactor(0.7).privacySensitive()
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private func footer(_ s: WidgetSummary, _ daysText: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(daysText).font(.jade(12.5, .medium)).foregroundStyle(WJade.heroInk)
            if let d = s.asOfDay(today: today) {
                Text("As of \(DayText.short(d))")
                    .font(.jade(11)).foregroundStyle(WJade.heroInk2)
            }
        }
    }

    private func bar(_ s: WidgetSummary) -> some View {
        let used = s.budget > 0 ? min(max(s.spent / s.budget, 0), 1) : 0
        return GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(WJade.heroChip)
                Capsule().fill(s.remaining < 0 ? WJade.heroNeg : WJade.heroPos).frame(width: g.size.width * used)
            }
        }
        .frame(height: 8)
        .privacySensitive()
        .accessibilityHidden(true)
    }
}

#Preview(as: .systemSmall) { LeftThisCycleWidget() } timeline: { Entry(date: .now, summary: Provider.sample) }
#Preview(as: .systemMedium) { LeftThisCycleWidget() } timeline: { Entry(date: .now, summary: Provider.sample) }
#Preview(as: .accessoryRectangular) { LeftThisCycleWidget() } timeline: { Entry(date: .now, summary: Provider.sample) }
