import SwiftUI
import JadeCore

/// Flow 01 on the phone: one question per screen, in the web's `ONB_STEPS` order — the data
/// doors, the concierge (signed in only), the modules (the profile is written on leaving it),
/// the building beat, the real cycle budget, then nudges. Every number comes from `Onboarding`
/// (JadeCore), which is checked against the web's own journeyPreset.
struct OnboardingFlow: View {
    /// Where the user chose to bring data in. Nil = "I'll add data later".
    enum Rail { case bank, manual }

    /// Set only while signed in: the concierge's reflection needs `ask-finly`, so a phone
    /// without an account skips that step rather than asking for one mid-onboarding.
    let cloud: CloudClient?
    let onImport: () -> Void
    let onDone: (Rail?) -> Void

    @State private var step = Step.welcome
    @State private var d = Onboarding.Draft()
    @State private var incomeText = ""
    /// The amounts as typed, parsed on every keystroke so the preview is live. A
    /// `TextField(value:format:)` only commits on submit, which would freeze it.
    @State private var fixedText: [String] = []
    @State private var rail: Rail?
    @State private var budget: (amount: Double, perDay: Double, daysLeft: Int)?
    @State private var error: String?
    /// The concierge's reflection (or its fallback), and whether the call is out.
    @State private var aiNote: String?
    @State private var thinking = false
    /// The building beat's line, 0…2; the beat is done when `beatDone`.
    @State private var beat = 0
    @State private var beatDone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The whole box focuses its field, not just the text: the box is what looks tappable.
    @FocusState private var focus: Field?
    enum Field { case name, income }

    enum Step: Int, CaseIterable { case welcome, namePlace, goal, income, stability, fixed, gap, connect, concierge, modules, building, firstLook, nudges }

    /// `onbVisible()`: the concierge shows only with an account.
    private var steps: [Step] { Step.allCases.filter { $0 != .concierge || cloud != nil } }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }
    /// The web's `canBack:false` steps, plus the welcome: no back, no progress bar.
    private var bare: Bool { [.welcome, .building, .firstLook, .nudges].contains(step) }

    private var cur: String { AskContext.currencySymbol(Onboarding.countryDefaults[d.country]?.currency) }

    var body: some View {
        VStack(spacing: 0) {
            if !bare { progress }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { content }
                    .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(Jade.bg)
        .animation(.snappy, value: step)
    }

    // MARK: chrome

    private var progress: some View {
        HStack(spacing: 12) {
            Button { step = steps[max(0, index - 1)] } label: {
                Image(systemName: "chevron.left").font(.jade(size: 17, weight: .semibold))
            }
            .accessibilityLabel("Back")
            ProgressView(value: Double(index), total: Double(steps.count - 1))
                .tint(Jade.accent)
            Text("\(index)/\(steps.count - 1)")
                .font(.jade(size: 12).monospacedDigit()).foregroundStyle(Jade.ink3)
        }
        .foregroundStyle(Jade.accent)
        .padding(.horizontal, 22).padding(.top, 8)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let error { Text(error).font(.jade(size: 13)).foregroundStyle(Jade.negative) }
            Button(action: next) {
                Text(nextTitle).font(.jade(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(canContinue ? Jade.accent : Jade.hairline, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(canContinue ? Jade.onAccent : Jade.ink3)
            }
            .disabled(!canContinue)
            if step == .welcome {
                Button("Already use \(Brand.name)? Import a backup", action: onImport)
                    .font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.accent)
                DemoEntryButton()   // A4: shown only where the root supplies `startDemo`
            }
            if step == .nudges {
                Button("Maybe later") { finish(notify: false) }
                    .font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.accent)
            }
        }
        .padding(.horizontal, 22).padding(.bottom, 12)
    }

    private var nextTitle: String {
        switch step {
        case .welcome: return String(localized: "Get started")
        case .connect: return String(localized: "I’ll add data later")
        case .building: return String(localized: "See it")
        // The web's last step reads "Finish" (its last-step label wins over nextKey), which hides
        // that the tap turns nudges on. The step's own label says what it does.
        case .nudges: return String(localized: "Enable nudges")
        default: return String(localized: "Continue")
        }
    }

    /// Goal and stability need a pick (the web's `validate`); the rest may be skipped.
    private var canContinue: Bool {
        switch step {
        case .goal: return !d.goals.isEmpty
        case .stability: return d.stability != nil
        case .building: return beatDone              // the beat has to finish
        default: return true
        }
    }

    private func next() {
        switch step {
        case .connect: pick(nil)
        case .modules: if commit() { advance() }
        case .nudges: finish(notify: true)
        default: advance()
        }
    }

    private func advance() {
        let i = index + 1
        guard i < steps.count else { return }
        step = steps[i]
    }

    /// `onbConnectPick`: a door is remembered and onboarding carries on underneath; the chosen
    /// rail opens once it ends (it needs the profile, which is written after the modules step).
    private func pick(_ chosen: Rail?) { rail = chosen; advance() }

    /// `onbFinalizeWrite`, on leaving the modules step, so First look shows the real budget.
    private func commit() -> Bool {
        do {
            let db = try Onboarding.finish(d, into: DeviceStore.load() ?? DeviceStore.createEmpty())
            try DeviceStore.save(db)
            if let model = OverviewModel(db: db) {
                budget = (model.budget.viewBudget, model.budget.viewBudget / Double(max(model.days.left, 1)), model.days.left)
            }
            error = nil
            return true
        } catch {
            // Flow 01 §7: a failed write blocks the advance and keeps the draft.
            self.error = String(localized: "Could not save your budget: \(error.localizedDescription)")
            return false
        }
    }

    /// `onbFinish(notify)`: the master switch follows the choice either way, and the permission
    /// is asked inside the tap that turned it on. The rail opens after the system prompt so the
    /// two never stack; nudges are scheduled after the root has recorded any deferral.
    private func finish(notify: Bool) {
        NudgePrefs().master = notify
        Task {
            if notify { _ = await PriceNotifier.request() }
            onDone(rail)
            if notify { await NudgeScheduler.reschedule() }
        }
    }

    /// `onbAskJade`: the web's question and context line, nothing else; nine seconds, then the
    /// goal's canned message. A gate, an error or an empty reply all fall back the same way.
    private func askJade() async {
        guard let cloud, !thinking else { return }
        thinking = true
        defer { thinking = false }
        let ctx = Concierge.context(d, cur: cur), fallback = Concierge.fallback(d), said = Concierge.said(d)
        let reply: String? = await withTaskGroup(of: String?.self) { g in
            g.addTask { try? await AskAPI(client: cloud).ask(question: Concierge.question, history: [], context: ctx, extra: [said]) }
            g.addTask { try? await Task.sleep(for: .seconds(Concierge.timeout)); return nil }
            let first = await g.next() ?? nil
            g.cancelAll()
            return first
        }
        let prose = reply.map(AskReply.prose) ?? ""
        aiNote = prose.isEmpty ? fallback : prose
    }

    /// The building beat: three true lines, 1.5s apart (0.45s with Reduce Motion), then the CTA.
    private func runBeat() async {
        beat = 0; beatDone = false
        let gap = reduceMotion ? 0.45 : 1.5
        for i in 1...3 {
            try? await Task.sleep(for: .seconds(gap))
            if Task.isCancelled { return }
            if i < 3 { withAnimation(.easeInOut(duration: 0.3)) { beat = i } } else { beatDone = true }
        }
    }

    // MARK: steps

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            Image(systemName: "leaf.fill").font(.jade(size: 34)).foregroundStyle(Jade.accent)
                .frame(width: 72, height: 72).background(Jade.surface, in: Circle())
            title(String(localized: "Let’s set up \(Brand.name)"))
            lede(String(localized: "A few quick questions so \(Brand.name) fits your money — about two minutes."))

        case .namePlace:
            title(String(localized: "First, the basics"))
            lede(String(localized: "Your name and country — \(Brand.name) sets your currency from this."))
            field(String(localized: "Your name"), focus: .name) { TextField("First name", text: $d.name).textContentType(.givenName).focused($focus, equals: .name) }
            field(String(localized: "Country")) {
                Picker("Country", selection: $d.country) {
                    ForEach(Onboarding.countries, id: \.code) { Text($0.name).tag($0.code) }
                }
                .pickerStyle(.menu).tint(Jade.ink)
            }

        case .goal:
            title(String(localized: "What should \(Brand.name) help with most?"))
            lede(String(localized: "Pick all that fit."))
            ForEach(Self.goals, id: \.key) { g in
                choice(selected: d.goals.contains(g.key), action: {
                    if let i = d.goals.firstIndex(of: g.key) { d.goals.remove(at: i) } else { d.goals.append(g.key) }   // Draft keeps canonical order
                }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(g.situation).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        Text(g.consequence).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                }
            }

        case .income:
            title(String(localized: "Your income"))
            lede(String(localized: "What lands in your account, and the day your cycle starts — usually payday. This is what makes \(Brand.name) follow your real month, not the calendar."))
            field(String(localized: "Monthly income (\(cur.trimmingCharacters(in: .whitespaces)))"), focus: .income) {
                TextField("e.g. 1200", text: $incomeText)
                    .focused($focus, equals: .income)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .onChange(of: incomeText) { d.income = Self.number(incomeText) }
            }
            // Flow 01 §5: no number asked cold. Hidden until income > 0.
            if let perDay = Onboarding.perDay(d) {
                Text("≈ \(cur)\(Int(perDay.rounded())) a day to spend, once your fixed costs come out.")
                    .font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.accent)
                    .transition(.opacity)
            }
            field(String(localized: "Cycle starts on")) {
                Picker("Cycle starts on", selection: $d.cycleDay) {
                    ForEach(1...28, id: \.self) { Text(Self.dayOfMonth($0)).tag($0) }
                }
                .pickerStyle(.menu).tint(Jade.ink)
            }

        case .stability:
            title(String(localized: "How steady is your income?"))
            lede(String(localized: "This shapes how cautious \(Brand.name)’s numbers are."))
            ForEach([("steady", String(localized: "Steady, about the same each month")), ("varies", String(localized: "Varies a bit")), ("irregular", String(localized: "Very irregular"))], id: \.0) { k, label in
                choice(selected: d.stability == k, action: { d.stability = k }) {
                    Text(label).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink)
                }
            }

        case .fixed:
            title(String(localized: "What’s committed each month?"))
            lede(String(localized: "Rent, phone, gym — the costs that leave before you spend a cent."))
            if d.fixed.isEmpty {
                Text("No fixed costs yet. Add rent, a gym, your phone bill, anything that repeats monthly.")
                    .font(.jade(size: 13)).foregroundStyle(Jade.ink3)
            }
            ForEach(d.fixed.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    TextField("e.g. Rent", text: $d.fixed[i].label)
                        .padding(12).background(Jade.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    TextField("0", text: Binding(get: { fixedText[i] }, set: { fixedText[i] = $0; d.fixed[i].amount = Self.number($0) }))
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .multilineTextAlignment(.trailing).frame(width: 96)
                        .padding(12).background(Jade.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button { d.fixed.remove(at: i); fixedText.remove(at: i) } label: { Image(systemName: "xmark").foregroundStyle(Jade.ink3) }
                        .accessibilityLabel("Remove")
                }
                .font(.jade(size: 15))
            }
            Button { d.fixed.append(FixedExpense(label: "", amount: 0)); fixedText.append("") } label: {
                Label("Add fixed cost", systemImage: "plus").font(.jade(size: 15, weight: .medium))
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Jade.hairline))
            }
            .foregroundStyle(Jade.accent)
            preview

        case .gap:
            title(String(localized: "One last thing"))
            lede(String(localized: "Are you covering a monthly gap with borrowed money?"))
            ForEach([("no", "No"), ("family", String(localized: "Yes, from family or a friend")), ("savings", String(localized: "Yes, from my savings"))], id: \.0) { k, label in
                choice(selected: d.gap == k, action: { d.gap = k }) {
                    Text(label).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink)
                }
            }

        case .connect:
            title(String(localized: "Bring in your spending"))
            lede(String(localized: "Pick how \(Brand.name) gets your transactions — you can always add more later."))
            door(icon: "building.columns", name: String(localized: "Connect a bank"), tag: String(localized: "Autopilot"),
                 desc: String(localized: "Read-only and secure. Balances and up to a year of history fill in automatically. Part of Autopilot, the paid plan.")) { pick(.bank) }
            door(icon: "square.and.pencil", name: String(localized: "Add spending by hand"), tag: String(localized: "Free"),
                 desc: String(localized: "About thirty seconds an entry. Good for cash, and for trying \(Brand.name) out.")) { pick(.manual) }

        case .concierge:
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.jade(size: 20, weight: .semibold)).foregroundStyle(Jade.accent)
                    .frame(width: 48, height: 48).background(Jade.surface, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Brand.name) AI").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text("Your money concierge").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                }
            }
            title(String(localized: "Let’s make it yours"))
            lede(String(localized: "Anything else about where you are? \(Brand.name) will reflect it back in a sentence or two."))
            TextField("Anything else on your mind? (optional)", text: $d.situationText, axis: .vertical)
                .lineLimit(2...4).font(.jade(size: 15)).padding(12)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack(alignment: .top, spacing: 8) {
                if thinking { ProgressView().controlSize(.small) }
                Text(thinking ? String(localized: "\(Brand.name)’s thinking…")
                     : aiNote ?? String(localized: "Whatever you share, \(Brand.name) keeps it private on your device and adjusts as it learns your habits."))
                    .font(.jade(size: 14)).foregroundStyle(aiNote == nil || thinking ? Jade.ink3 : Jade.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { Task { await askJade() } } label: {
                Label("Get \(Brand.name)’s take", systemImage: "sparkles").font(.jade(size: 14, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .overlay(Capsule().strokeBorder(Jade.hairline))
            }
            .foregroundStyle(Jade.accent).disabled(thinking)

        case .modules:
            title(String(localized: "Here’s what I’d switch on"))
            lede(String(localized: "Based on your answers. Tap any to turn it on or off — it’s your app."))
            ForEach(Modules.all) { m in
                let locked = Modules.locked(m.id, tier: d.tier)
                let on = !locked && (d.modules ?? d.preset.mods).contains(m.id)
                choice(selected: on, action: { if !locked { d.modules = Onboarding.toggling(m.id, in: d) } }) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: m.icon).font(.jade(size: 17)).foregroundStyle(Jade.accent)
                            .frame(width: 36, height: 36).background(Jade.bg, in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(m.label).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                                // Free hides Portfolio rather than teasing it (Flow 08); ModulesUI shows "Plus"
                                if locked { Image(systemName: "lock.fill").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                            }
                            Text(m.description).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                        }
                    }
                }
                .disabled(locked).opacity(locked ? 0.6 : 1)
            }

        case .building:
            VStack(spacing: 22) {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().strokeBorder(Jade.accent.opacity(0.35 - Double(i) * 0.1), lineWidth: 1.5)
                            .frame(width: 96 + CGFloat(i) * 36, height: 96 + CGFloat(i) * 36)
                            .scaleEffect(beatDone || reduceMotion ? 1 : 0.92 + CGFloat(beat) * 0.04)
                    }
                    Image(systemName: "leaf.fill").font(.jade(size: 28)).foregroundStyle(Jade.accent)
                        .frame(width: 72, height: 72).background(Jade.surface, in: Circle())
                }
                .frame(height: 180)
                Text([String(localized: "Building your cycle…"), String(localized: "Reading your pay date…"), String(localized: "Setting your daily figure…")][beat])
                    .font(.jade(size: 20, weight: .semibold)).foregroundStyle(Jade.ink)
                    .id(beat).transition(.opacity)
                Text("All of this happens on your device. Nothing is being sent anywhere.")
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink3).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.top, 40)
            .task { await runBeat() }

        case .firstLook:
            Image(systemName: "checkmark").font(.jade(size: 30, weight: .bold)).foregroundStyle(Jade.positive)
                .frame(width: 72, height: 72).background(Jade.surface, in: Circle())
            let first = d.name.split(separator: " ").first.map { ", \($0)" } ?? ""
            title(String(localized: "You’re all set\(first)"))
            lede(String(localized: "Here’s your cycle — this is what you have to work with. \(Brand.name) keeps it honest as you spend."))
            if let b = budget {
                VStack(alignment: .leading, spacing: 6) {
                    if d.income > 0 {
                        Text("\(cur)\(Int(max(0, b.amount).rounded()))").font(.jade(size: 44, weight: .bold)).monospacedDigit()
                            .foregroundStyle(Jade.ink)
                        Text("Your cycle budget").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                        Text("≈ \(cur)\(Int(max(0, b.perDay).rounded()))/day for the next \(b.daysLeft) days")
                            .font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink2)
                    } else {
                        // Flow 01 §7: income skipped → say so, never a confident €0.
                        Text("Add your income in Settings to see your cycle budget.").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                    }
                    if d.preset.invest > 0 {
                        Text("At \(cur)\(Int(d.preset.invest)) a cycle, that is \(cur)\(Int(d.preset.invest * 12)) set aside in a year.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.positive).padding(.top, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.hairline))
            }

        case .nudges:
            Image(systemName: "sparkles").font(.jade(size: 30, weight: .semibold)).foregroundStyle(Jade.accent)
                .frame(width: 72, height: 72).background(Jade.surface, in: Circle())
            title(String(localized: "Want me to keep watch?"))
            lede(String(localized: "\(Brand.name) can nudge you at the moments that matter — nothing spammy."))
            ForEach([String(localized: "When payday lands and a fresh cycle starts"), String(localized: "If you’re getting close to the edge"),
                     String(localized: "When a cycle closes and your tree banks what you saved")], id: \.self) { line in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark").font(.jade(size: 13, weight: .bold)).foregroundStyle(Jade.positive).padding(.top, 3)
                    Text(line).font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                }
            }
        }
    }

    /// The fixed-costs step's live line (`onbFixedPreview`), without the web's module list.
    @ViewBuilder private var preview: some View {
        if d.income > 0 {
            let cc = Onboarding.cycleBudget(d)
            let save = d.preset.invest > 0 ? String(localized: " and a \(cur)\(Int(d.preset.invest)) save target") : ""
            Text("Your cycle budget will be **\(cur)\(Int(cc.rounded()))** after fixed costs\(save).")
                .font(.jade(size: 14)).foregroundStyle(cc > 0 ? Jade.ink2 : Jade.negative)
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: pieces

    private func title(_ s: String) -> some View {
        Text(s).font(.jade(size: 28, weight: .bold)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
    }
    private func lede(_ s: String) -> some View {
        Text(s).font(.jade(size: 15)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
    }
    private func field<C: View>(_ label: String, focus f: Field? = nil, @ViewBuilder _ control: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
            control().font(.jade(size: 16)).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { if let f { focus = f } }
        }
    }
    private func choice<C: View>(selected: Bool, action: @escaping () -> Void, @ViewBuilder _ label: () -> C) -> some View {
        Button(action: action) {
            HStack(alignment: .top) {
                label().frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Jade.accent : Jade.hairline)
            }
            .padding(14)
            .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Jade.accent : Jade.hairline, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func door(icon: String, name: String, tag: String, desc: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon).font(.jade(size: 17)).foregroundStyle(Jade.accent)
                    .frame(width: 36, height: 36).background(Jade.bg, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(name).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        Text(tag).font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.ink2)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Jade.hairline, in: Capsule())
                    }
                    Text(desc).font(.jade(size: 13)).foregroundStyle(Jade.ink2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Jade.ink3)
            }
            .padding(14)
            .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
        }
        .buttonStyle(.plain)
    }

    // MARK: copy and parsing

    /// A situation per reason, then what Jade does differently.
    static let goals: [(key: String, situation: String, consequence: String)] = [
        ("budgeting", String(localized: "“I’m not sure where my money goes.”"), String(localized: "\(Brand.name) leads with what’s left this cycle, not what you spent.")),
        ("bills", String(localized: "“Subscriptions and bills keep creeping up.”"), String(localized: "\(Brand.name) finds what repeats and flags it when a price goes up.")),
        ("saving", String(localized: "“I want to save, but nothing’s left at the end.”"), String(localized: "\(Brand.name) sets your savings aside first, then shows what’s really spendable.")),
        ("debt", String(localized: "“I’m paying something off: a card, a loan, or a person.”"), String(localized: "\(Brand.name) keeps the balance in view and counts every repayment against it.")),
        ("investing", String(localized: "“There’s money left over and I want it working.”"), String(localized: "\(Brand.name) shows what’s genuinely spare and tracks what you invest. Never advice.")),
    ]

    static func suffix(_ d: Int) -> String { d == 1 || d == 21 ? "st" : d == 2 || d == 22 ? "nd" : d == 3 || d == 23 ? "rd" : "th" }
    /// "1st of the month" / "1. des Monats" — German writes the ordinal with a dot, not a suffix.
    static func dayOfMonth(_ d: Int) -> String { L10n.isGerman ? "\(d). des Monats" : "\(d)\(suffix(d)) of the month" }

    /// Accepts "2600", "2600.50" and the German "2600,50".
    static func number(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }) ?? 0
    }
}
