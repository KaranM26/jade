import SwiftUI
import JadeCore

/// Flow 16, shorter setup (D-research-2 S1–S7, Karan 2026-12-26): 8 screens instead of 15, and still every money
/// question. Welcome · About you (name, country, month start) · Goals · Money in (income, how steady, gap) · Money out
/// (bills, saving) · Your plan (the sum, the tabs, saved here) · Reminders · the doors, last, so a tap opens the
/// door at once. The three story screens, the growing tree, the concierge and the tab picker are gone (S3–S5).
/// Every number comes from `Onboarding` (JadeCore). The plan figures never touch money in, money out or left over.
struct OnboardingFlow: View {
    /// Where the user chose to bring data in. Nil = "I'll add it later".
    enum Rail { case bank, statement, card, manual }

    let onImport: () -> Void
    let onDone: (Rail?) -> Void

    @State private var step = Step.welcome
    @State private var d = Onboarding.Draft()
    /// The amounts as typed, parsed on every keystroke so the sums are live.
    @State private var incomeText = ""
    @State private var fixedText: [String] = []
    @State private var saveText = ""
    @State private var error: String?
    /// Chosen on the reminders step; scheduled once setup has handed over (the root records any deferral first).
    @State private var notify = false
    @State private var editingTabs = false
    @State private var readingPrivacy = false
    /// The on-screen keyboard is up: Continue steps aside for its Done. Tracked from the keyboard itself, not focus,
    /// so a hardware keyboard (no on-screen Done) never hides Continue.
    @State private var keyboardUp = false
    /// Which way the cards slide: forward pushes in from the right, Back from the left.
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focus: Field?
    enum Field: Hashable { case name, income, save, bill(Int), billAmount(Int) }

    enum Step: Int, CaseIterable { case welcome, about, goal, moneyIn, moneyOut, plan, nudges, doors }

    private var steps: [Step] { Step.allCases }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }
    /// Back works up to the plan; after "Looks right" setup is saved and changes are made in Settings.
    private var canBack: Bool { [.about, .goal, .moneyIn, .moneyOut, .plan].contains(step) }
    private var big: Bool { typeSize.isAccessibilitySize }

    private var cur: String { AskContext.currencySymbol(Onboarding.countryDefaults[d.country]?.currency) }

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
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.42), value: step)
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        #endif
        .sheet(isPresented: $editingTabs) { tabsSheet }
        .sheet(isPresented: $readingPrivacy) {
            NavigationStack {
                LegalScreen(kind: .privacy)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { readingPrivacy = false } } }
            }
        }
    }

    // MARK: chrome

    private var tint: Color {
        switch step {
        case .moneyIn, .moneyOut, .plan: return Jade.warn
        case .doors: return Self.stationBlue
        case .nudges: return Jade.positive
        default: return Jade.accent
        }
    }
    static let stationBlue = Color(red: 0x2E / 255, green: 0x6E / 255, blue: 0x8E / 255)

    private var slide: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity))
    }

    /// One segment per step after the welcome.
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
                    Capsule().fill(k <= index ? Jade.ink : Jade.ink.opacity(0.15)).frame(height: 3)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Step \(index) of \(steps.count - 1)"))
        }
        .padding(.horizontal, 24).padding(.top, 10).frame(height: 54)
    }

    /// The card: scrolling from the top when it is long. Continue sits below it, always on screen.
    private var page: some View {
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { content }
                    .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 44)
                    .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: step == .welcome ? .center : .topLeading)
            }
            .scrollDismissesKeyboard(.interactively)
            #if os(iOS)
            // The number pad has no return key and covers the answers below it (Design 12-26).
            // On the page, not the whole flow: each step is a new view (`.id(step)`), and a toolbar held
            // above it kept the first page's keyboard bar, which came back blank and dead (Design 12-30, B).
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focus = nil }.font(.jade(size: 16, weight: .semibold)) } }
            #endif
            .mask(VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28) })
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let error { Text(error).font(.jade(size: 13)).foregroundStyle(Jade.negative).fixedSize(horizontal: false, vertical: true) }
            if step != .doors, !keyboardUp {   // the keyboard's Done would sit on top of it (Design 12-26)
                Button(action: next) {
                    Text(nextTitle).font(.jade(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(canContinue ? Jade.accent : Jade.ink.opacity(0.08), in: Capsule())
                        .foregroundStyle(canContinue ? Jade.onAccent : Jade.ink3)
                }
                .disabled(!canContinue)
            }
            switch step {
            case .welcome:
                Button("Already use \(Brand.name)? Import a backup", action: onImport)
                    .font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.accent).frame(minHeight: 44)
                DemoEntryButton()   // A4: shown only where the root supplies `startDemo`
            case .nudges:
                Button("Maybe later") { notify = false; advance() }
                    .font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.accent).frame(minHeight: 44)
            case .doors:
                Button("I’ll add it later") { finish(nil) }
                    .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.accent).frame(minHeight: 44)
            default: EmptyView()
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
    }

    private var nextTitle: String {
        switch step {
        case .welcome: return String(localized: "Let’s go")
        case .plan: return String(localized: "Looks right")
        case .nudges: return String(localized: "Turn on reminders")
        default: return String(localized: "Continue")
        }
    }

    /// Goals need a pick; every money question may be skipped (Flow 16 step 4).
    private var canContinue: Bool { step == .goal ? !d.goals.isEmpty : true }

    private func next() {
        switch step {
        case .plan: if commit() { advance() }
        case .nudges:
            Task {
                // the permission is asked inside the tap that turned reminders on
                notify = await PriceNotifier.request()
                advance()   // the switch is set with the door, so a closed app never leaves it on unasked
            }
        default: advance()
        }
    }

    private func advance() {
        let i = index + 1
        guard i < steps.count else { return }
        forward = true
        error = nil
        step = steps[i]
    }

    private func back() {
        guard canBack, index > 0 else { return }
        forward = false
        error = nil
        step = steps[index - 1]
    }

    /// `onbFinalizeWrite`, on "Looks right": the setup is saved here (Flow 16 step 6).
    private func commit() -> Bool {
        do {
            let db = try Onboarding.finish(d, into: DeviceStore.load() ?? DeviceStore.createEmpty())
            try DeviceStore.save(db)
            error = nil
            return true
        } catch {
            // a failed write keeps the step and the answers, and says why
            self.error = String(localized: "Could not save your budget: \(error.localizedDescription)")
            return false
        }
    }

    /// A door, or "I'll add it later": setup hands over at once; reminders are scheduled after the root has
    /// recorded any deferral, and the chosen door opens with no screen in between.
    private func finish(_ rail: Rail?) {
        NudgePrefs().master = notify
        onDone(rail)
        if notify { Task { await NudgeScheduler.reschedule() } }
    }

    // MARK: steps

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            JadeCoin(size: 92).padding(.bottom, 10)
            title(String(localized: "Hi, I’m \(Brand.name)."))
            lede(String(localized: "A few quick questions, about a minute."))

        case .about:
            title(String(localized: "About you"))
            field(String(localized: "Your name"), focus: .name) {
                TextField("First name", text: $d.name, prompt: Self.hint("First name")).accessibilityLabel("Your name").textContentType(.givenName).focused($focus, equals: .name)
                    .submitLabel(.done).onSubmit { focus = nil }
            }
            // the whole box opens the menu, not only its words (Design 12-26)
            menuField(String(localized: "Country"), value: Onboarding.countries.first { $0.code == d.country }?.name ?? d.country) {
                Picker("Country", selection: $d.country) {
                    ForEach(Onboarding.countries, id: \.code) { Text($0.name).tag($0.code) }
                }
            }
            menuField(String(localized: "My month starts"), value: Self.payDayLabel(d.cycleDay)) {
                Picker("My month starts", selection: $d.cycleDay) {
                    ForEach(1...31, id: \.self) { Text(Self.payDayLabel($0)).tag($0) }
                }
            }
            note(String(localized: "Usually payday. Your first month starts on your last payday."))
            Label("Your answers are stored on this phone, encrypted.", systemImage: "lock.fill")
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)

        case .goal:
            title(String(localized: "What should I help with most?"))
            lede(String(localized: "Pick all that fit."))
            ForEach(Self.goals, id: \.key) { g in
                choice(selected: d.goals.contains(g.key), action: {
                    if let i = d.goals.firstIndex(of: g.key) { d.goals.remove(at: i) } else { d.goals.append(g.key) }   // Draft keeps canonical order
                }) { on in
                    Text(g.situation).font(.jade(size: 16, weight: .semibold)).foregroundStyle(ink(on))
                }
            }

        case .moneyIn:
            title(String(localized: "Your plan: money in"))
            lede(String(localized: "A rough figure is fine."))
            field(String(localized: "About how much comes in a month"), focus: .income) {
                HStack(spacing: 6) {
                    Text(verbatim: cur.trimmingCharacters(in: .whitespaces)).foregroundStyle(Jade.ink3)
                    TextField("e.g. 1200", text: $incomeText, prompt: Self.hint("e.g. 1200"))
                        .accessibilityLabel(String(localized: "About how much comes in a month"))
                        .focused($focus, equals: .income)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .onChange(of: incomeText) { d.income = Self.number(incomeText) }
                }
            }
            question(String(localized: "How steady is it?"))
            picker([("steady", String(localized: "Steady")), ("varies", String(localized: "Varies")), ("irregular", String(localized: "Very irregular"))],
                   selection: $d.stability)
            question(String(localized: "Do you cover a monthly gap with other money?"))
            picker([("no", String(localized: "No")), ("family", String(localized: "Family")), ("savings", String(localized: "Gap: savings", defaultValue: "Savings"))],
                   selection: $d.gap)
            note(String(localized: "For planning only. Your payments decide the real numbers."))

        case .moneyOut:
            title(String(localized: "Your plan: money out"))
            question(String(localized: "Usual bills"))
            ForEach(d.fixed.indices, id: \.self) { i in billRow(i) }
            note(String(localized: "Only bills you pay every month."))
            Button { d.fixed.append(FixedExpense(label: "", amount: 0)); fixedText.append(""); focus = .bill(d.fixed.count - 1) } label: {
                Label("Add a bill", systemImage: "plus").font(.jade(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .overlay(Capsule().strokeBorder(Jade.accent.opacity(0.45), lineWidth: 1.2))
            }
            .foregroundStyle(Jade.accent)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            field(String(localized: "I’d like to save (optional)"), focus: .save) {
                HStack(spacing: 6) {
                    Text(verbatim: cur.trimmingCharacters(in: .whitespaces)).foregroundStyle(Jade.ink3)
                    TextField("0", text: $saveText, prompt: Self.hint("0"))
                        .accessibilityLabel(String(localized: "I’d like to save (optional)"))
                        .focused($focus, equals: .save)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .onChange(of: saveText) { d.save = Self.number(saveText) }
                    if !big { Text("a month").foregroundStyle(Jade.ink3) }
                }
            }
            .padding(.top, 8)
            if big { note(String(localized: "a month")) }   // largest text: the field keeps its width
            note(String(localized: "For planning only. Your payments decide the real numbers."))

        case .plan:
            title(d.hasPlan ? String(localized: "Here’s your plan") : String(localized: "Your plan"))
            if d.hasPlan {
                VStack(spacing: 0) {
                    sumRow(String(localized: "In, about"), Money.text(d.income, cur), color: Jade.ink)
                    sumRow(String(localized: "Usual bills"), Money.text(-d.fixedTotal, cur), color: Jade.ink)
                    if d.save > 0 { sumRow(String(localized: "To save"), Money.text(-d.save, cur), color: Jade.ink) }
                    Divider().padding(.vertical, 6)
                    sumRow(String(localized: "For everything else"), Money.text(d.everythingElse, cur),
                           color: d.everythingElse < 0 ? Jade.negative : Jade.positive, bold: true)
                }
                .padding(16).background(Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.cardEdge, lineWidth: 1))
                // Flow 15: allowed, but said
                if d.save > d.income {
                    Text("That’s more than comes in each month.").font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                // money questions skipped: no sum, never a €0
                lede(String(localized: "No plan yet. You can add one in Settings."))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Switched on for you").font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink2)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) { tabNames; Spacer(minLength: 8); changeTabs }
                    VStack(alignment: .leading, spacing: 4) { tabNames; changeTabs }
                }
            }
            .padding(.top, 8)
            note(String(localized: "For planning only. Your payments decide the real numbers."))

        case .nudges:
            JadeCoin(size: 72).padding(.bottom, 6)
            title(String(localized: "Want me to keep watch?"))
            lede(String(localized: "I’ll nudge you at the moments that matter."))
            ForEach([String(localized: "When payday lands"), String(localized: "If money is getting tight"), String(localized: "When a month closes")], id: \.self) { line in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark").font(.jade(size: 12, weight: .bold)).foregroundStyle(Jade.onAccent)
                        .frame(width: 24, height: 24).background(Jade.positive, in: Circle())
                        .accessibilityHidden(true)   // a tick, not a choice: VoiceOver read it as "selected"
                    Text(line).font(.jade(size: 16)).foregroundStyle(Jade.ink).padding(.top, 2).fixedSize(horizontal: false, vertical: true)
                }
            }

        case .doors:
            title(String(localized: "Where’s your money?"))
            lede(String(localized: "You can add more later."))
            door(icon: "building.columns", name: String(localized: "Connect my bank"), tag: String(localized: "Plus")) { finish(.bank) }
            door(icon: "doc.text", name: String(localized: "Import a statement"), tag: String(localized: "Free")) { finish(.statement) }
            door(icon: "creditcard", name: String(localized: "Add a card statement"), tag: String(localized: "Free"), maxType: .accessibility1) { finish(.card) }   // iOS ignores the soft hyphen in Kreditkartenabrechnung at AX5; accessibility1 fits a 375 pt phone (Design 12-26)
            door(icon: "square.and.pencil", name: String(localized: "I’ll add it by hand"), tag: String(localized: "Free")) { finish(.manual) }
            // Legal's line (2026-12-14 draft, walk finding 16): every claim in it is true of this build
            VStack(alignment: .leading, spacing: 6) {
                Text("What you import or type is kept on this phone. A bank connection goes through Enable Banking (Finland) and \(Brand.name)’s server. AI reads nothing unless you allow it.")
                    .font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
                Button { readingPrivacy = true } label: {
                    Text("How this is handled ›").font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.accent).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
    }

    // MARK: pieces

    private var tabNames: some View {
        Text(Onboarding.writtenModules(d).compactMap { Modules.info($0)?.label }.joined(separator: ", "))
            .font(.jade(size: 16, weight: .medium)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
    }
    private var changeTabs: some View {
        Button("Change") { editingTabs = true }.font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.accent).frame(minHeight: 44)
    }

    /// S4: the tab picker, one tap away instead of a step.
    private var tabsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Modules.all) { m in
                        let locked = Modules.locked(m.id, tier: d.tier)
                        let on = !locked && Onboarding.writtenModules(d).contains(m.id)
                        choice(selected: on, action: { if !locked { d.modules = Onboarding.toggling(m.id, in: d) } }) { sel in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(m.label).font(.jade(size: 16, weight: .semibold)).foregroundStyle(ink(sel))
                                    if locked { Image(systemName: "lock.fill").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                                }
                                Text(m.description).font(.jade(size: 13.5)).foregroundStyle(ink2(sel)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .disabled(locked).opacity(locked ? 0.6 : 1)
                    }
                }
                .padding(20)
            }
            .background(Jade.bg)
            .navigationTitle(String(localized: "Switched on for you"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { editingTabs = false } } }
        }
    }

    private func billRow(_ i: Int) -> some View {
        let name = TextField("e.g. Rent", text: $d.fixed[i].label, prompt: Self.hint("e.g. Rent")).accessibilityLabel("Name").focused($focus, equals: .bill(i))
            .submitLabel(.next).onSubmit { focus = .billAmount(i) }
            .padding(14).background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.boxEdge, lineWidth: 1))
        let amount = HStack(spacing: 4) {
            Text(verbatim: cur.trimmingCharacters(in: .whitespaces)).foregroundStyle(Jade.ink3)
            TextField("0", text: Binding(get: { fixedText[i] }, set: { fixedText[i] = $0; d.fixed[i].amount = Self.number($0) }), prompt: Self.hint("0"))
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel("Amount").multilineTextAlignment(.trailing)
                // without this the keyboard's Done (focus = nil) found focus already nil and did nothing (Design 12-30, A)
                .focused($focus, equals: .billAmount(i))
        }
            .padding(14).background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.boxEdge, lineWidth: 1))
        let remove = Button { focus = nil; d.fixed.remove(at: i); fixedText.remove(at: i) } label: { Image(systemName: "xmark").foregroundStyle(Jade.ink3).target44(h: 12, v: 0) }
            .accessibilityLabel("Remove")
        // largest text: one field per row
        return Group {
            if big {
                VStack(alignment: .leading, spacing: 6) { name; HStack { amount; remove } }
            } else {
                HStack(spacing: 8) { name; amount.frame(width: 116); remove }
            }
        }
        .font(.jade(size: 16))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)   // "Kreditkart/enabrech/nung": words must not break
    }

    private func sumRow(_ label: String, _ value: String, color: Color, bold: Bool = false) -> some View {
        let l = Text(label).font(.jade(size: 16, weight: bold ? .semibold : .regular)).foregroundStyle(Jade.ink)
        let v = Text(verbatim: value).font(.jade(size: bold ? 20 : 16, weight: bold ? .bold : .medium).monospacedDigit()).foregroundStyle(color)
        return Group {
            if big { VStack(alignment: .leading, spacing: 2) { l; v } .frame(maxWidth: .infinity, alignment: .leading) }
            else { HStack { l; Spacer(); v } }
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    /// A three-way choice: a row of three, stacked rows at the largest text sizes. Tapping the picked one clears it.
    private func picker(_ options: [(String, String)], selection: Binding<String?>) -> some View {
        let buttons = ForEach(options, id: \.0) { k, label in
            let on = selection.wrappedValue == k
            Button { selection.wrappedValue = on ? nil : k } label: {
                HStack(spacing: 8) {
                    Text(label).font(.jade(size: 15, weight: .semibold)).foregroundStyle(ink(on)).multilineTextAlignment(big ? .leading : .center)
                        .fixedSize(horizontal: false, vertical: true)
                    if big { Spacer(minLength: 0); Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Jade.onAccent : Jade.ink3) }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: big ? .leading : .center)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(on ? Jade.accent : Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Color.clear : Jade.hairline))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        return Group {
            if big { VStack(spacing: 8) { buttons } } else { HStack(spacing: 8) { buttons } }
        }
    }

    private func title(_ s: String) -> some View {
        Text(s).font(.jade(size: 31, weight: .bold)).tracking(-0.4).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // at the largest sizes a title filled the screen (Design 12-26)
            .accessibilityAddTraits(.isHeader)
    }
    private func lede(_ s: String) -> some View {
        Text(s).font(.jade(size: 16)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
    }
    private func question(_ s: String) -> some View {
        Text(s).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
    }
    private func note(_ s: String) -> some View {
        Text(s).font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
    }
    /// A box's hint: `ink3` in dark (Design 12-30, 4.63:1; the system grey was faint), the system grey in light.
    static func hint(_ key: LocalizedStringKey) -> Text { Text(key).foregroundStyle(Jade.hintInk) }
    private func ink(_ on: Bool) -> Color { on ? Jade.onAccent : Jade.ink }
    private func ink2(_ on: Bool) -> Color { on ? Jade.onAccent.opacity(0.82) : Jade.ink2 }

    private func field<C: View>(_ label: String, focus f: Field? = nil, @ViewBuilder _ control: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            control().font(.jade(size: 17)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.boxEdge, lineWidth: 1))
                .contentShape(Rectangle())
                .onTapGesture { if let f { focus = f } }
        }
    }
    private func menuField<P: View>(_ label: String, value: String, @ViewBuilder _ picker: () -> P) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            Menu { picker() } label: {
                HStack {
                    Text(value).font(.jade(size: 17)).foregroundStyle(Jade.ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                }
                .padding(14).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.boxEdge, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .accessibilityLabel(label).accessibilityValue(value)
        }
    }
    /// A choice card: plain until picked, then filled moss with cream type.
    private func choice<C: View>(selected: Bool, action: @escaping () -> Void, @ViewBuilder _ label: (Bool) -> C) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                label(selected).frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.jade(size: 20))
                    .foregroundStyle(selected ? Jade.onAccent : Jade.ink3)
            }
            .padding(16)
            .background(selected ? Jade.accent : Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? Color.clear : Jade.hairline))
            .animation(.easeOut(duration: 0.18), value: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func door(icon: String, name: String, tag: String, maxType: DynamicTypeSize = .accessibility5, action: @escaping () -> Void) -> some View {
        let mark = Image(systemName: icon).font(.jade(size: 17)).foregroundStyle(Jade.doorBlue)   // the page tint keeps stationBlue
            .frame(width: 38, height: 38).background(Jade.doorBlue.opacity(0.12), in: Circle())
            .accessibilityHidden(true)
        return Button(action: action) {
            Group {
                if big {
                    // largest text: the icon above the words and no chevron, so the name has the whole width
                    VStack(alignment: .leading, spacing: 8) { mark; doorName(name).dynamicTypeSize(...maxType); doorTag(tag) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(alignment: .center, spacing: 12) {
                        mark
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) { doorName(name); doorTag(tag) }
                            VStack(alignment: .leading, spacing: 4) { doorName(name); doorTag(tag) }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(Jade.ink3).accessibilityHidden(true)
                    }
                }
            }
            .padding(16)
            .background(Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
    private func doorName(_ s: String) -> some View {
        Text(s).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
    private func doorTag(_ s: String) -> some View {
        Text(s).font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.ink2)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Jade.hairline, in: Capsule())
    }

    // MARK: copy and parsing

    /// The five reasons, one line each (Flow 16 step 3: one line is enough to choose).
    static let goals: [(key: String, situation: String)] = [
        ("budgeting", String(localized: "I’m not sure where my money goes.")),
        ("bills", String(localized: "Subscriptions and bills keep creeping up.")),
        ("saving", String(localized: "I want to save, but nothing’s left.")),
        ("debt", String(localized: "I’m paying something off.")),
        ("investing", String(localized: "There’s money left over.")),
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
