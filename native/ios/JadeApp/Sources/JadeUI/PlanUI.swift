import SwiftUI
import JadeCore

/// G1 — the Plan tab (`renderPlan`), its add form (`openAddUpcomingModal`), and D9's pause
/// moment (`openPauseMoment`). The figures come from `JadeCore/Plan.swift`.
struct PlanScreen: View {
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    /// `planWithAI()`: the question goes to the Ask sheet.
    let onAsk: (String) -> Void
    /// Flow 15 §1.4a: "Add the payment…" in the bills sheet opens the root's add sheet, prefilled.
    var onAddPayment: ((String, Double) -> Void)? = nil
    @State private var showingBills = false
    @State private var plan: Plan.Result?
    @State private var items: [Upcoming] = []
    @State private var currency = "€"
    @State private var adding: AddKind?

    struct AddKind: Identifiable { let kind: String; var id: String { kind } }
    private var today: CalendarDay { .today() }
    private func m(_ v: Double) -> String { Money.text(v, currency) }

    var body: some View {
        List {
            GroupHeaderRow()
            Group {
                if let p = plan {
                    Section { hero(p) }
                    if p.upIn > 0 {
                        Section {
                            Text("\(m(p.upIn)) of income is due to land this cycle. It is deliberately left out of your weekly number - earmark it for your debt or a buffer rather than spending it.")
                                .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                        }
                    }
                    Section {
                        Button { onAsk(Plan.askQuestion) } label: { Label("Ask \(Brand.name) to plan my month", systemImage: "sparkles") }
                    }
                }
                Section("Coming up") {
                    if items.isEmpty {
                        Text("Nothing planned yet. Add money you expect in (a bonus, a refund, your 13th salary) or a planned cost (a trip) so the plan can look ahead.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                    ForEach(items) { u in
                        row(u).swipeActions {
                            Button("Remove", role: .destructive) { _ = write { try $0.deletingUpcoming(id: u.id) }; load() }
                        }
                    }
                }
                Section {
                    Button { adding = AddKind(kind: "in") } label: { Label("Income coming", systemImage: "plus") }
                    Button { adding = AddKind(kind: "out") } label: { Label("Planned expense", systemImage: "plus") }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Plan")
        .task(id: revision) { load() }
        .sheet(isPresented: $showingBills) { BillsDueSheet(write: write, onAddPayment: onAddPayment) }
        .sheet(item: $adding) { a in
            NavigationStack {
                UpcomingForm(kind: a.kind, currency: currency, plan: plan, freeAfter: { label, amount, date in
                    // Design check 12-30: the pause shows what Plan itself would show after adding the item
                    guard let db = (try? DeviceStore.load()) ?? nil else { return nil }
                    return Plan.freeAfter(adding: label, amount: amount, date: date, db: db, today: today)
                }) { label, amount, date in
                    adding = nil
                    _ = write { try $0.addingUpcoming(kind: a.kind, label: label, amount: amount, date: date) }
                    load()
                } onCancel: { adding = nil }
            }
            .presentationDetents([.medium, .large])
        }
    }

    func hero(_ p: Plan.Result) -> some View {
        let tone: Color = switch p.tone { case .good: Jade.positive; case .warn: Jade.warn; case .bad: Jade.negative }
        let cells = stripCells(p)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(p.showsTotal && !p.payExpected
                     ? String(localized: "YOUR PLAN: FREE TO SPEND UNTIL \(DayText.short(p.end).uppercased())")
                     : String(localized: "YOUR PLAN: FREE TO SPEND / WEEK"))
                    .font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if !p.payExpected {   // walk finding 1: no "nothing free" before the pay is in
                    Text(p.perWeek > 0 ? (p.daysLeft == 1 ? String(localized: "1 day left") : String(localized: "\(p.daysLeft) days left")) : String(localized: "nothing free"))
                        .font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.onAccent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(tone, in: Capsule())
                }
            }
            if p.payExpected {
                Text("after your pay arrives").font(.jade(size: 20, weight: .semibold)).foregroundStyle(Jade.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(m(max(0, p.showsTotal ? p.safe : p.perWeek))).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(tone)
                if !p.showsTotal {
                    Text("spread across ~\(Money.num(p.weeksLeft, 1)) weeks left in this cycle")
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
            }
            if let a = p.asOf {   // walk finding 2: the figures stop where the payments do
                Text("as of \(DayText.short(a))").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
            }
            StatStrip(cells: cells, tapLabel: String(localized: "Still to come"), onTap: { showingBills = true }).padding(.top, 8)
        }
        .padding(.vertical, 6)
        // Design check 12-30: a button inside a combined element is dropped by VoiceOver, so the label carries Still to come
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(heroLabel(p, cells: cells))
        .accessibilityAction(named: Text("Bills still to come")) { showingBills = true }
    }

    private func stripCells(_ p: Plan.Result) -> [StatCell] {
        [
            // D-founder-28: starts from the Overview's left over; the plan takes off what is planned and saved
            StatCell(label: String(localized: "Left over"), value: m(p.baseRemaining)),
            // only what takes something off, so the strip never needs five cells
            p.upOut > 0 ? StatCell(label: String(localized: "Planned"), value: "−" + currency + Money.num(p.upOut, 0), tint: Jade.negative) : nil,
            // Design check 12-30: stays at €0 while a bill is marked "Not this cycle", so the sheet (and its Undo) is still one tap away
            p.due > 0 ? StatCell(label: String(localized: "Still to come"), value: "−" + currency + Money.num(p.due, 0))
                : p.skippedBills > 0 ? StatCell(label: String(localized: "Still to come"), value: currency + "0") : nil,
            p.savingsGoal > 0 ? StatCell(label: String(localized: "Savings"), value: "−" + currency + Money.num(p.savingsGoal, 0)) : nil,
            p.payExpected || p.showsTotal ? nil : StatCell(label: String(localized: "Free to spend"), value: m(max(0, p.safe))),
        ].compactMap { $0 }
    }

    private func heroLabel(_ p: Plan.Result, cells: [StatCell]) -> String {
        let title = p.showsTotal && !p.payExpected ? String(localized: "YOUR PLAN: FREE TO SPEND UNTIL \(DayText.short(p.end).uppercased())")
                                                   : String(localized: "YOUR PLAN: FREE TO SPEND / WEEK")
        let badge: String? = p.payExpected ? nil : p.perWeek > 0 ? (p.daysLeft == 1 ? String(localized: "1 day left") : String(localized: "\(p.daysLeft) days left")) : String(localized: "nothing free")
        let big = p.payExpected ? String(localized: "after your pay arrives") : m(max(0, p.showsTotal ? p.safe : p.perWeek))
        let weeks: String? = p.payExpected || p.showsTotal ? nil : String(localized: "spread across ~\(Money.num(p.weeksLeft, 1)) weeks left in this cycle")
        let strip = cells.map { c in c.label == String(localized: "Still to come") ? c.label + ", " + currency + Money.num(p.due, 0) : c.label + " " + c.value }
        return ([title, big, badge, weeks, p.asOf.map { String(localized: "as of \(DayText.short($0))") }] + strip).compactMap { $0 }.joined(separator: ", ")
    }

    func row(_ u: Upcoming) -> some View {
        let passed = u.date < today.iso
        let day = CalendarDay(iso: u.date).map(shortDay) ?? u.date
        return HStack(spacing: 12) {
            Image(systemName: u.isIn ? "arrow.down.circle.fill" : "cart.fill")
                .font(.jade(size: 18)).foregroundStyle(u.isIn ? Jade.positive : Jade.negative).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(u.label.isEmpty ? (u.isIn ? String(localized: "Money in (item)", defaultValue: "Income") : String(localized: "Expense")) : u.label).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                Text(day + (passed ? String(localized: " · already passed") : "") + (u.note.isEmpty ? "" : " · \(u.note)"))
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            Spacer()
            let paid = plan?.settled.contains(u.id) == true
            VStack(alignment: .trailing, spacing: 2) {
                Text((u.isIn ? "+" : "−") + currency + Money.num(u.amount, 2))
                    .font(.jade(size: 15, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(paid ? Jade.ink3 : u.isIn ? Jade.positive : Jade.negative)
                if paid { Text("Paid").font(.jade(size: 11)).foregroundStyle(Jade.ink3) }
            }
        }
    }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        currency = AskContext.currencySymbol(db.profile?.currency)
        plan = Plan.calc(db: db, today: today)
        items = db.upcoming.sorted { $0.date < $1.date }
    }
}

/// `openAddUpcomingModal` + `saveUpcoming`: a big planned outflow goes through the pause first.
struct UpcomingForm: View {
    let kind: String
    let currency: String
    let plan: Plan.Result?
    /// Design check 12-30: the Free to spend Plan would show after adding the item (label, amount, ISO date); nil falls back to the web's figure.
    var freeAfter: ((String, Double, String) -> Double?)? = nil
    let onSave: (String, Double, String) -> Void
    let onCancel: () -> Void
    @State private var label = ""
    @State private var amountText = ""
    @State private var date = Date()
    /// D9: the pause replaces the form in the same sheet; "Not now" brings the form back as typed.
    @State private var pausing = false

    private var amount: Double { max(0, OnboardingFlow.number(amountText)) }
    private var name: String { label.trimmingCharacters(in: .whitespaces) }
    private var iso: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return CalendarDay(year: c.year!, month: c.month!, day: c.day!).iso
    }

    var body: some View {
        if pausing, let plan {
            let pause = Plan.pause(amount: amount, plan: plan)
            PauseMoment(label: name, amount: amount, currency: currency, pause: pause, after: freeAfter?(name, amount, iso) ?? pause.after,
                        onGo: { onSave(name, amount, iso) }, onNotNow: { pausing = false })
        } else {
            Form {
                Group {
                    LabeledContent("What is it") {
                        TextField(kind == "in" ? String(localized: "e.g. 13th salary, tax refund") : String(localized: "e.g. Weekend trip"), text: $label).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Amount (\(currency.trimmingCharacters(in: .whitespaces)))") {
                        TextField("0.00", text: $amountText).multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                }
                .listRowBackground(Jade.surface)
            }
            .jadeList()
            .navigationTitle(kind == "in" ? String(localized: "Income coming") : String(localized: "Planned expense"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if let plan, Plan.needsPause(kind: kind, amount: amount, plan: plan) { pausing = true }
                        else { onSave(name, amount, iso) }
                    }
                    .disabled(name.isEmpty || amount <= 0)
                }
            }
        }
    }
}

/// D9 — not a warning and not a block: a few seconds alone with the number. "Not now" works
/// from the first frame; it is the confirm button that waits, because the waiting is the point.
struct PauseMoment: View {
    let label: String
    let amount: Double
    let currency: String
    let pause: Plan.Pause
    /// What would be left (Free to spend after adding it); negative is over.
    let after: Double
    let onGo: () -> Void
    let onNotNow: () -> Void
    @State private var left = Plan.pauseSeconds
    @State private var fill = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().stroke(Jade.hairline, lineWidth: 6)
                Circle().trim(from: 0, to: reduced ? 1 : fill)
                    .stroke(Jade.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(Money.text(amount, currency)).font(.jade(size: 24, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
            }
            .frame(width: 120, height: 120)
            .padding(.top, 12)
            Text("Sit with it for a moment").font(.jade(size: 18, weight: .semibold)).foregroundStyle(Jade.ink)
            if let n = pause.days {
                Text("\(label) is about \(n) \(n == 1 ? "day" : "days") of your everyday spending.")
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2).multilineTextAlignment(.center)
            }
            Text(after >= 0 ? String(localized: "\(Money.text(after, currency)) would be left for the rest of this cycle.")
                            : String(localized: "That would put you \(Money.text(-after, currency)) over for this cycle."))
                .font(.jade(size: 13)).foregroundStyle(Jade.ink3).multilineTextAlignment(.center)
            Spacer(minLength: 8)
            Button(action: onGo) {
                Text(left > 0 ? String(localized: "Add it · \(left)s") : String(localized: "Add it")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .disabled(left > 0)
            Button("Not now", action: onNotNow).controlSize(.large).frame(maxWidth: .infinity)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Jade.bg)
        .tint(Jade.accent)
        .task {
            withAnimation(.linear(duration: Double(Plan.pauseSeconds))) { fill = 1 }
            while left > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                left -= 1
            }
        }
    }
}
