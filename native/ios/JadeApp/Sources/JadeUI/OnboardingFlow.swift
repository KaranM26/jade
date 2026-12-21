import SwiftUI
import JadeCore

/// Flow 01 on the phone: one question per screen, in the web's `ONB_STEPS` order — the data
/// doors, the concierge (signed in only), the modules (the profile is written on leaving it),
/// the building beat, the real cycle budget, then nudges. Every number comes from `Onboarding`
/// (JadeCore), which is checked against the web's own journeyPreset.
///
/// Story mode (Karan, 2026-10-29), after the cycle recap (`RecapView`): segmented bars, each step
/// a card that slides in with a small chapter label over a big question, a page tint per
/// chapter, big numbers where the number is the point, filled choice cards, pill buttons. Jade
/// speaks in the first person, and two beats sit between chapters — `.meet` after the name,
/// `.mapped` after the money questions — which play like recap cards (a timed bar, tap to go on).
struct OnboardingFlow: View {
    /// Where the user chose to bring data in. Nil = "I'll add data later".
    enum Rail { case bank, statement, manual }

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
    /// First look's figures; `full` is a whole cycle's budget when this first one is cut short.
    @State private var budget: (amount: Double, perDay: Double, daysLeft: Int, full: Double?)?
    @State private var error: String?
    /// The concierge's reflection (or its fallback), and whether the call is out.
    @State private var aiNote: String?
    /// D-legal-5: the concierge is a tap, so it may ask for the Ask path like any other (Flow 14 §6).
    @StateObject private var consent = ConsentAsker()
    @State private var thinking = false
    /// The building beat has said its three lines.
    @State private var beatDone = false
    /// A timed step's clock, 0…1: the two story beats and the building beat.
    @State private var storyFill = 0.0
    /// Holds for one step only: a question sits between any two timed steps.
    @State private var paused = false
    @State private var pausedAt = Date()
    /// Which way the cards slide: forward pushes in from the right, Back from the left.
    @State private var forward = true
    /// The building step's tree grows from here.
    @State private var treeStart = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.colorScheme) private var scheme
    /// The whole box focuses its field, not just the text: the box is what looks tappable.
    @FocusState private var focus: Field?
    enum Field { case name, income }

    enum Step: Int, CaseIterable { case welcome, namePlace, meet, goal, income, stability, fixed, gap, mapped, connect, concierge, modules, building, firstLook, nudges }

    /// `onbVisible()`: the concierge shows only with an account.
    private var steps: [Step] { Step.allCases.filter { $0 != .concierge || cloud != nil } }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }
    /// The two story beats: no question, they play and move on.
    private var isBeat: Bool { step == .meet || step == .mapped }
    /// The beats wait for a tap under Reduce Motion and VoiceOver; building's lines always play.
    private var timed: Bool { (isBeat && !reduceMotion && !voiceOver) || (step == .building && !beatDone) }
    /// The web's `canBack:false` steps: no way back past the profile write.
    private var canBack: Bool { ![.building, .firstLook, .nudges].contains(step) }

    private var cur: String { AskContext.currencySymbol(Onboarding.countryDefaults[d.country]?.currency) }
    private var firstName: String { d.name.split(separator: " ").first.map(String.init) ?? "" }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome { bars }
            ZStack {
                page.id(step).transition(slide)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .background { ZStack { Jade.bg; tint.opacity(0.13) }.ignoresSafeArea() }
        .aiConsent(consent)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.42), value: step)
        .storyTimer(step, fill: $storyFill, seconds: step == .building ? StoryPace.build : StoryPace.beat, running: timed && !paused) {
            if isBeat { advance() } else { beatDone = true }
        }
        .onChange(of: paused) { _, on in
            // the tree stands still while paused and grows on from there
            if on { pausedAt = Date() } else { treeStart += Date().timeIntervalSince(pausedAt) }
        }
    }

    // MARK: chrome

    /// The chapter's colour, as the recap tints each card by its tone.
    private var tint: Color {
        switch step {
        case .income, .stability, .fixed, .gap, .mapped: return Jade.warn
        case .connect, .concierge, .modules: return Self.stationBlue
        case .building, .firstLook, .nudges: return Jade.positive
        default: return Jade.accent
        }
    }
    static let stationBlue = Color(red: 0x2E / 255, green: 0x6E / 255, blue: 0x8E / 255)
    /// Kicker on the 13% tinted page: warn 4.08 (light) and stationBlue 3.87 (light) / 2.50 (dark) fail 4.5:1 and fall back to ink2 (>= 5.17); positive and accent pass.
    private var kickerInk: Color {
        switch step {
        case .income, .stability, .fixed, .gap, .mapped: return scheme == .dark ? Jade.warn : Jade.ink2
        case .connect, .concierge, .modules: return Jade.ink2
        default: return tint
        }
    }

    /// The small uppercase line over each card, the recap's `card.label`.
    private var kicker: String? {
        switch step {
        case .namePlace, .meet, .goal: return String(localized: "About you")
        case .income, .stability, .fixed, .gap, .mapped: return String(localized: "Your money")
        case .connect: return String(localized: "Your spending")
        case .concierge: return String(localized: "\(Brand.name) AI")
        case .modules: return String(localized: "Your app")
        case .firstLook: return String(localized: "Your cycle")
        default: return nil
        }
    }

    private var slide: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }

    /// The recap's dots: one segment per step after the welcome; a beat's fills as it plays.
    private var bars: some View {
        HStack(spacing: 12) {
            if canBack {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.jade(size: 17, weight: .semibold)).foregroundStyle(Jade.ink)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
            }
            HStack(spacing: 4) {
                ForEach(1..<steps.count, id: \.self) { k in
                    Capsule().fill(Jade.ink.opacity(0.15)).frame(height: 3)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Capsule().fill(Jade.ink).frame(width: g.size.width * (k < index ? 1 : k == index ? (timed ? storyFill : 1) : 0))
                            }
                        }
                }
            }
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Step \(index) of \(steps.count - 1)"))
            if timed { StoryPauseButton(paused: $paused) }
        }
        .padding(.horizontal, 24).padding(.top, 10).frame(height: 54)
    }

    /// The card: centred when it is short, scrolling from the top when it is not.
    private var page: some View {
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let kicker {
                        Text(kicker.uppercased()).font(.jade(size: 13, weight: .semibold)).tracking(1).foregroundStyle(kickerInk)
                    }
                    content
                }
                .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 44)
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .mask(VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28) })
        }
        .contentShape(Rectangle())
        .onTapGesture { if isBeat { advance() } }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let error { Text(error).font(.jade(size: 13)).foregroundStyle(Jade.negative) }
            if isBeat {
                Button("Tap to continue", action: advance)
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2).frame(maxWidth: .infinity).frame(height: 54)
            } else {
                Button(action: next) {
                    Text(nextTitle).font(.jade(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(canContinue ? Jade.accent : Jade.ink.opacity(0.08), in: Capsule())
                        .foregroundStyle(canContinue ? Jade.onAccent : Jade.ink3)
                }
                .disabled(!canContinue)
            }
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
        .padding(.horizontal, 24).padding(.bottom, 12)
    }

    private var nextTitle: String {
        switch step {
        case .welcome: return String(localized: "Let’s go")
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
        case .building: return beatDone || paused    // the beat has to finish, but a pause never traps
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
        forward = true
        restartClock()
        step = steps[i]
    }

    /// Back skips the beats: landing on one would only play it forward again.
    private func back() {
        guard let to = steps[..<index].last(where: { $0 != .meet && $0 != .mapped }) else { return }
        forward = false
        restartClock()
        step = to
    }

    /// Each step starts unpaused at the beginning, set in the same update that changes the step.
    /// With VoiceOver or Reduce Motion the building beat does not hold Continue: it starts done.
    private func restartClock() { storyFill = 0; paused = false; beatDone = reduceMotion || voiceOver }
    /// The building beat's line, 0…2, read off the clock.
    private var beat: Int { timed ? min(2, Int(storyFill * 3)) : 2 }

    /// `onbConnectPick`: a door is remembered and onboarding carries on underneath; the chosen
    /// rail opens once it ends (it needs the profile, which is written after the modules step).
    private func pick(_ chosen: Rail?) { rail = chosen; advance() }

    /// `onbFinalizeWrite`, on leaving the modules step, so First look shows the real budget.
    private func commit() -> Bool {
        do {
            let db = try Onboarding.finish(d, into: DeviceStore.load() ?? DeviceStore.createEmpty())
            try DeviceStore.save(db)
            if let model = OverviewModel(db: db) {
                // D-founder-31: the first cycle is a whole one that began on the last pay day; spending since then is
                // not in yet, so a day's share is of a whole cycle, never the month spread over the days left
                budget = (model.budget.viewBudget, model.budget.viewBudget / Double(max(model.days.total, 1)), model.days.left,
                          model.budget.share < 1 ? model.budget.whole.viewBudget : nil)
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
        guard await consent.ensure(.ask) else { aiNote = Concierge.fallback(d); return }   // Not now: the canned goal message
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

    // MARK: steps

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            JadeCoin(size: 92).padding(.bottom, 10)
            title(String(localized: "Hi, I’m \(Brand.name)."))
            lede(String(localized: "A few quick questions so I fit your money — about two minutes."))

        case .namePlace:
            title(String(localized: "First, what should I call you?"))
            lede(String(localized: "And where you live — I set your currency from it."))
            field(String(localized: "Your name"), focus: .name) { TextField("First name", text: $d.name).accessibilityLabel("Your name").textContentType(.givenName).focused($focus, equals: .name) }
            field(String(localized: "Country")) {
                Picker("Country", selection: $d.country) {
                    ForEach(Onboarding.countries, id: \.code) { Text($0.name).tag($0.code) }
                }
                .pickerStyle(.menu).tint(Jade.ink)
            }

        case .meet:
            storyBig(firstName.isEmpty ? String(localized: "Nice to meet you.") : String(localized: "Nice to meet you, \(firstName)."))
            storyLine(String(localized: "A few questions about you and your money, and I’ll set myself up around them."))
            Label("Your answers are stored on this phone, encrypted.", systemImage: "lock.fill")
                .font(.jade(size: 15)).foregroundStyle(Jade.ink2).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)

        case .goal:
            title(String(localized: "What should I help with most?"))
            lede(String(localized: "Pick all that fit."))
            ForEach(Self.goals, id: \.key) { g in
                choice(selected: d.goals.contains(g.key), action: {
                    if let i = d.goals.firstIndex(of: g.key) { d.goals.remove(at: i) } else { d.goals.append(g.key) }   // Draft keeps canonical order
                }) { on in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(g.situation).font(.jade(size: 16, weight: .semibold)).foregroundStyle(ink(on))
                        Text(g.consequence).font(.jade(size: 13.5)).foregroundStyle(ink2(on))
                    }
                }
            }

        case .income:
            title(String(localized: "What comes in each month?"))
            lede(String(localized: "What lands in your account, and the day your cycle starts — usually payday. That’s how I follow your real month, not the calendar."))
            field(String(localized: "Monthly income (\(cur.trimmingCharacters(in: .whitespaces)))"), focus: .income) {
                TextField("e.g. 1200", text: $incomeText)
                    .accessibilityLabel(String(localized: "Monthly income (\(cur.trimmingCharacters(in: .whitespaces)))"))
                    .focused($focus, equals: .income)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .onChange(of: incomeText) { d.income = Self.number(incomeText) }
            }
            // Flow 01 §5: no number asked cold. Hidden until income > 0; right under the box, so
            // the keyboard never covers it while it moves.
            // Design pilot walk M3 (2026-12-14): Flow 15 §1.4 has no per-day figure; the plan is a month
            if d.income > 0 {
                VStack(alignment: .leading, spacing: 0) {
                    big("≈ \(cur)\(Money.num(max(0, Onboarding.cycleBudget(d)), 0))", size: 44)
                    Text("a month in your plan, once your usual bills come out.").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                }
                .transition(.opacity)
            }
            field(String(localized: "Cycle starts on")) {
                Picker("Cycle starts on", selection: $d.cycleDay) {
                    ForEach(1...31, id: \.self) { Text(Self.payDayLabel($0)).tag($0) }
                }
                .pickerStyle(.menu).tint(Jade.ink)
            }

        case .stability:
            title(String(localized: "How steady is your income?"))
            lede(String(localized: "This shapes how cautious my numbers are."))
            ForEach([("steady", String(localized: "Steady, about the same each month")), ("varies", String(localized: "Varies a bit")), ("irregular", String(localized: "Very irregular"))], id: \.0) { k, label in
                choice(selected: d.stability == k, action: { d.stability = k }) { on in
                    Text(label).font(.jade(size: 16, weight: .medium)).foregroundStyle(ink(on))
                }
            }

        case .fixed:
            title(String(localized: "What’s committed each month?"))
            lede(String(localized: "Rent, phone, gym — the costs that leave before you spend a cent."))
            if d.fixed.isEmpty {
                Text("No fixed costs yet. Add rent, a gym, your phone bill, anything that repeats monthly.")
                    .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            }
            ForEach(d.fixed.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    TextField("e.g. Rent", text: $d.fixed[i].label)
                        .accessibilityLabel("Name")
                        .padding(14).background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    TextField("0", text: Binding(get: { fixedText[i] }, set: { fixedText[i] = $0; d.fixed[i].amount = Self.number($0) }))
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .accessibilityLabel("Amount").multilineTextAlignment(.trailing).frame(width: 96)
                        .padding(14).background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button { d.fixed.remove(at: i); fixedText.remove(at: i) } label: { Image(systemName: "xmark").foregroundStyle(Jade.ink3).target44(h: 12, v: 0) }
                        .accessibilityLabel("Remove")
                }
                .font(.jade(size: 16))
            }
            Button { d.fixed.append(FixedExpense(label: "", amount: 0)); fixedText.append("") } label: {
                Label("Add fixed cost", systemImage: "plus").font(.jade(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .overlay(Capsule().strokeBorder(Jade.accent.opacity(0.45), lineWidth: 1.2))
            }
            .foregroundStyle(Jade.accent)
            preview

        case .gap:
            title(String(localized: "One last money question"))
            lede(String(localized: "Are you covering a monthly gap with borrowed money?"))
            ForEach([("no", String(localized: "No")), ("family", String(localized: "Yes, from family or a friend")), ("savings", String(localized: "Yes, from my savings"))], id: \.0) { k, label in
                choice(selected: d.gap == k, action: { d.gap = k }) { on in
                    Text(label).font(.jade(size: 16, weight: .medium)).foregroundStyle(ink(on))
                }
            }

        case .mapped:
            if d.income > 0 {
                big("≈ \(cur)\(Money.num(max(0, Onboarding.cycleBudget(d)), 0))", size: 64)
                storyLine(String(localized: "a month is free in your plan, after your usual bills."))
            } else {
                storyBig(String(localized: "Got it."))
                storyLine(String(localized: "That’s the money side done."))
            }
            Text("Next: where your spending comes from.").font(.jade(size: 16)).foregroundStyle(Jade.ink2).padding(.top, 4)

        case .connect:
            title(String(localized: "Where should I find your spending?"))
            lede(String(localized: "Pick how I get your transactions — you can always add more later."))
            door(icon: "building.columns", name: String(localized: "Connect a bank"), tag: String(localized: "Plus"),
                 desc: String(localized: "Read-only and secure. Balances and up to a year of history fill in automatically. Part of Plus.")) { pick(.bank) }
            door(icon: "square.and.pencil", name: String(localized: "Add spending by hand"), tag: String(localized: "Free"),
                 desc: String(localized: "About thirty seconds an entry. Good for cash, and for trying \(Brand.name) out.")) { pick(.manual) }
            // Design pilot walk M1 (2026-12-14): the statement door, for a friend holding a CSV from their bank
            door(icon: "doc.text", name: String(localized: "Import a statement"), tag: String(localized: "Free"),
                 desc: String(localized: "A CSV, Excel or PDF file you download from your bank's website or app.")) { pick(.statement) }

        case .concierge:
            HStack(spacing: 12) {
                JadeCoin(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Brand.name) AI").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text("Your money concierge").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
            }
            title(String(localized: "Let’s make it yours"))
            lede(String(localized: "Anything else about where you are? I’ll reflect it back in a sentence or two."))
            TextField("Anything else on your mind? (optional)", text: $d.situationText, axis: .vertical)
                .accessibilityLabel("Anything else on your mind?").lineLimit(2...4).font(.jade(size: 16)).padding(14)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack(alignment: .top, spacing: 8) {
                if thinking { ProgressView().controlSize(.small) }
                Text(thinking ? String(localized: "\(Brand.name)’s thinking…")
                     : aiNote ?? String(localized: "Whatever you share, \(Brand.name) keeps it private on your device and adjusts as it learns your habits."))
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { Task { await askJade() } } label: {
                Label("Get \(Brand.name)’s take", systemImage: "sparkles").font(.jade(size: 14, weight: .semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .overlay(Capsule().strokeBorder(Jade.accent.opacity(0.45), lineWidth: 1.2))
            }
            .foregroundStyle(Jade.accent).disabled(thinking)

        case .modules:
            title(String(localized: "Here’s what I’d switch on"))
            lede(String(localized: "Based on your answers. Tap any to turn it on or off — it’s your app."))
            ForEach(Modules.all) { m in
                let locked = Modules.locked(m.id, tier: d.tier)
                let on = !locked && (d.modules ?? d.preset.mods).contains(m.id)
                choice(selected: on, action: { if !locked { d.modules = Onboarding.toggling(m.id, in: d) } }) { sel in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: m.icon).font(.jade(size: 17)).foregroundStyle(sel ? Jade.onAccent : Jade.accent)
                            .frame(width: 38, height: 38).background(sel ? Jade.onAccent.opacity(0.16) : Jade.bg, in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(m.label).font(.jade(size: 16, weight: .semibold)).foregroundStyle(ink(sel))
                                // Free hides Portfolio rather than teasing it (Flow 08); ModulesUI shows "Plus"
                                if locked { Image(systemName: "lock.fill").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                            }
                            Text(m.description).font(.jade(size: 13.5)).foregroundStyle(ink2(sel))
                        }
                    }
                }
                .disabled(locked).opacity(locked ? 0.6 : 1)
            }

        case .building:
            // the login tree grows while the beat runs: the cycle is planted
            TimelineView(.animation(paused: reduceMotion || paused)) { tl in
                TreeArt(t: (paused ? pausedAt : tl.date).timeIntervalSince(treeStart), settled: false, still: reduceMotion, scene: LoginScenery.now)
            }
            .frame(maxWidth: .infinity).frame(height: 250)
            .onAppear { treeStart = Date() }
            Text([String(localized: "Building your cycle…"), String(localized: "Reading your pay date…"), String(localized: "Setting up your month…")][beat])
                .font(.jade(size: 24, weight: .semibold)).foregroundStyle(Jade.ink)
                .frame(maxWidth: .infinity)
                .id(beat).transition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: beat)
            // Karan 2026-12-14: something moves while it works; a check when it is ready
            let working = !beatDone && !(paused && !reduceMotion)
            Image(systemName: working ? "ellipsis" : "checkmark.circle.fill")
                .font(.system(size: working ? 38 : 30, weight: .bold))
                .foregroundStyle(working ? Jade.accent : Jade.positive)
                .symbolEffect(.variableColor.iterative.dimInactiveLayers.nonReversing, options: .repeating, isActive: working && !reduceMotion)
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity).frame(height: 40)
                .accessibilityLabel(working ? Text("Working") : Text("Ready"))
            Text("All of this happens on your device. Nothing is being sent anywhere.")
                .font(.jade(size: 15)).foregroundStyle(Jade.ink2).multilineTextAlignment(.center).frame(maxWidth: .infinity)

        case .firstLook:
            title(String(localized: "You’re all set\(firstName.isEmpty ? "" : ", \(firstName)")"))
            if let b = budget {
                if d.income > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        big("\(cur)\(Money.num(max(0, b.amount), 0))", size: 72)
                        Text("Free in your plan each month").font(.jade(size: 22, weight: .medium)).foregroundStyle(Jade.ink)
                        Text("Your plan only. What you really have left is counted from your payments, once they're in.")
                            .font(.jade(size: 16)).foregroundStyle(Jade.ink2).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
                        // the first cycle runs from today to payday, so it gets that part of a cycle
                        if let full = b.full {
                            // D-engineering-5 #10: which figure is the short first cycle, which a full one
                            Text("This first cycle is \(b.daysLeft) days, to your next payday, so it gets \(cur)\(Money.num(max(0, b.amount), 0)). A full cycle is \(cur)\(Money.num(full, 0)).")
                                .font(.jade(size: 15)).foregroundStyle(Jade.ink2).padding(.top, 8)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 8)
                } else {
                    // Flow 01 §7: income skipped → say so, never a confident €0.
                    Text("Add your income in Settings to see your cycle budget.").font(.jade(size: 18)).foregroundStyle(Jade.ink2)
                }
                if d.preset.invest > 0 {
                    Text("At \(cur)\(Money.num(d.preset.invest, 0)) a cycle, that is \(cur)\(Money.num(d.preset.invest * 12, 0)) set aside in a year.")
                        .font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.positive)
                }
            }
            lede(String(localized: "This is what you have to work with. I’ll keep it honest as you spend."))

        case .nudges:
            JadeCoin(size: 72).padding(.bottom, 6)
            title(String(localized: "Want me to keep watch?"))
            lede(String(localized: "I’ll nudge you at the moments that matter — nothing spammy."))
            ForEach([String(localized: "When payday lands and a fresh cycle starts"), String(localized: "If you’re getting close to the edge"),
                     String(localized: "When a cycle closes and your tree banks what you saved")], id: \.self) { line in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark").font(.jade(size: 12, weight: .bold)).foregroundStyle(Jade.onAccent)
                        .frame(width: 24, height: 24).background(Jade.positive, in: Circle())
                    Text(line).font(.jade(size: 16)).foregroundStyle(Jade.ink).padding(.top, 2)
                }
            }
        }
    }

    /// The fixed-costs step's live figure (`onbFixedPreview`), as a big number.
    @ViewBuilder private var preview: some View {
        if d.income > 0 {
            let cc = Onboarding.cycleBudget(d)
            VStack(alignment: .leading, spacing: 2) {
                Text("In a full cycle").font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.ink2)
                big("\(cur)\(Money.num(cc, 0))", size: 44, color: cc > 0 ? Jade.positive : Jade.negative)
                Text(d.preset.invest > 0 ? String(localized: "after fixed costs and a \(cur)\(Money.num(d.preset.invest, 0)) save target") : String(localized: "after fixed costs"))
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            }
            .padding(.top, 8)
        }
    }

    // MARK: pieces

    private func title(_ s: String) -> some View {
        Text(s).font(.jade(size: 31, weight: .bold)).tracking(-0.4).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
    }
    private func lede(_ s: String) -> some View {
        Text(s).font(.jade(size: 16)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
    }
    /// The recap's big figure: a number, in the step's colour.
    private func big(_ s: String, size: CGFloat, color: Color = Jade.positive) -> some View {
        Text(verbatim: s).font(.jade(size: size, weight: .bold).monospacedDigit()).foregroundStyle(color)
            .minimumScaleFactor(0.4).lineLimit(1)
    }
    /// A beat's headline and its line under it (`card.big` and `card.line` when the big is words).
    private func storyBig(_ s: String) -> some View {
        Text(s).font(.jade(size: 40, weight: .bold)).tracking(-0.6).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
    }
    private func storyLine(_ s: String) -> some View {
        Text(s).font(.jade(size: 22, weight: .medium)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
    }
    private func ink(_ on: Bool) -> Color { on ? Jade.onAccent : Jade.ink }
    private func ink2(_ on: Bool) -> Color { on ? Jade.onAccent.opacity(0.82) : Jade.ink2 }

    private func field<C: View>(_ label: String, focus f: Field? = nil, @ViewBuilder _ control: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink2)
            control().font(.jade(size: 17)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { if let f { focus = f } }
        }
    }
    /// A choice card: plain until picked, then filled moss with cream type.
    private func choice<C: View>(selected: Bool, action: @escaping () -> Void, @ViewBuilder _ label: (Bool) -> C) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                label(selected).frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.jade(size: 20))
                    .foregroundStyle(selected ? Jade.onAccent : Jade.ink3.opacity(0.5))
            }
            .padding(16)
            .background(selected ? Jade.accent : Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? Color.clear : Jade.hairline))
            .animation(.easeOut(duration: 0.18), value: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func door(icon: String, name: String, tag: String, desc: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon).font(.jade(size: 17)).foregroundStyle(Self.stationBlue)
                    .frame(width: 38, height: 38).background(Self.stationBlue.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(name).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                        Text(tag).font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.ink2)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(Jade.hairline, in: Capsule())
                    }
                    Text(desc).font(.jade(size: 13.5)).foregroundStyle(Jade.ink2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Jade.ink3).padding(.top, 10)
            }
            .padding(16)
            .background(Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.hairline))
        }
        .buttonStyle(.plain)
    }

    // MARK: copy and parsing

    /// A situation per reason, then what Jade does differently — in its own voice.
    static let goals: [(key: String, situation: String, consequence: String)] = [
        ("budgeting", String(localized: "“I’m not sure where my money goes.”"), String(localized: "I lead with what’s left this cycle, not what you spent.")),
        ("bills", String(localized: "“Subscriptions and bills keep creeping up.”"), String(localized: "I find what repeats and flag it when a price goes up.")),
        ("saving", String(localized: "“I want to save, but nothing’s left at the end.”"), String(localized: "I set your savings aside first, then show what’s really spendable.")),
        ("debt", String(localized: "“I’m paying something off: a card, a loan, or a person.”"), String(localized: "I keep the balance in view and count every repayment against it.")),
        ("investing", String(localized: "“There’s money left over and I want it working.”"), String(localized: "I show what’s genuinely spare and track what you invest. Never advice.")),
    ]

    static func suffix(_ d: Int) -> String { d == 1 || d == 21 ? "st" : d == 2 || d == 22 ? "nd" : d == 3 || d == 23 ? "rd" : "th" }
    /// "1st of the month" / "1. des Monats" — German writes the ordinal with a dot, not a suffix.
    /// D-founder-32: 31 reads "Last day of the month" (a shorter month uses its last day).
    static func payDayLabel(_ n: Int) -> String { n == 31 ? String(localized: "Last day of the month") : dayOfMonth(n) }
    static func dayOfMonth(_ d: Int) -> String { L10n.isGerman ? "\(d). des Monats" : "\(d)\(suffix(d)) of the month" }

    /// Accepts "2600", "2600.50" and the German "2600,50".
    /// A typed amount, never below zero; see `Typed` (the adjustment editor uses `Typed.signed`).
    static func number(_ s: String) -> Double { Typed.amount(s) }
}
