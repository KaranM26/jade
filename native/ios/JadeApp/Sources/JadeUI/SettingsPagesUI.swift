import SwiftUI
import JadeCore

/// H1 — Settings → Profile. Every write goes through `write`, the root's one
/// load → change → save → reload path.
struct ProfileSettingsScreen: View {
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var loaded = false
    @State private var name = ""
    @State private var currentName: String?
    @State private var country = "AT"
    @State private var currency = "EUR"
    @State private var ageBand: String?
    @State private var goals: [String] = []
    @State private var saved = false

    var currencies: [String] { Array(Set(Onboarding.countryDefaults.values.map(\.currency))).sorted() }

    var body: some View {
        Form {
            Group {
                Section { TextField("Display name", text: $name) } header: { Text("Display name") }
                Section {
                    Picker("Country", selection: $country) {
                        ForEach(Onboarding.countries, id: \.code) { Text($0.name).tag($0.code) }
                    }
                    .onChange(of: country) { _, c in if loaded, let d = Onboarding.countryDefaults[c] { currency = d.currency } }
                    Picker("Currency", selection: $currency) {
                        ForEach(currencies, id: \.self) { c in Text("\(c) (\(AskContext.currencySymbol(c).trimmingCharacters(in: .whitespaces)))").tag(c) }
                    }
                }
                Section {
                    Picker("Age band (optional)", selection: $ageBand) {
                        Text("Prefer not to say").tag(String?.none)
                        ForEach(SettingsEdit.ageBands, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                }
                Section {
                    ForEach(SettingsEdit.goals, id: \.key) { g in
                        Toggle(g.label, isOn: Binding(get: { goals.contains(g.key) },
                                                      set: { on in goals = Onboarding.reasons.filter { $0 == g.key ? on : goals.contains($0) } }))
                    }
                } header: { Text("Your reasons") }
            }
            .listRowBackground(Jade.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Jade.bg)
        .tint(Jade.accent)
        .navigationTitle("Profile")
        .toolbar {
            Button(saved ? String(localized: "Saved") : String(localized: "Save")) {
                let f = SettingsEdit.profileFields(name: name, currentName: currentName, country: country, currency: currency, ageBand: ageBand, goals: goals)
                saved = write { try $0.settingProfileFields(f) }
            }
            .disabled(saved)
        }
        .onChange(of: [name, country, currency, ageBand ?? "", goals.joined(separator: ",")]) { if loaded { saved = false } }
        .task {
            guard !loaded, let db = (try? DeviceStore.load()) ?? nil, let p = db.profile else { return }
            let raw = (try? JSONSerialization.jsonObject(with: db.plaintext) as? [String: Any])?["profiles"] as? [[String: Any]]
            currentName = raw?.first?["display_name"] as? String
            name = currentName ?? ""; country = p.country ?? "AT"; currency = p.currency ?? "EUR"
            ageBand = p.ageBand; goals = SettingsEdit.reasons(of: p)
            DispatchQueue.main.async { loaded = true }   // after the onChange(country) above has seen the load
        }
    }
}

/// H1 — Settings → Budget: income, fixed costs, invest goal, with the live cycle budget,
/// the cycle day, when the salary lands, and whether charts include fixed costs.
struct BudgetSettingsScreen: View {
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var d: SettingsEdit.BudgetDraft?
    @State private var incomeText = ""
    @State private var investText = ""
    @State private var amounts: [String] = []
    @State private var currency = "€"
    @State private var saved = false
    @State private var incomes: [IncomeEntry] = []
    @State private var showingBills = false

    var body: some View {
        Form {
            if let draft = d {
                Group {
                    Section("Monthly income (\(currency.trimmingCharacters(in: .whitespaces)))") {
                        TextField("e.g. 1850", text: $incomeText).decimalPad()
                            .onChange(of: incomeText) { _, v in d?.income = OnboardingFlow.number(v); saved = false }
                        // Flow 16 S7: asked in setup, changed here; for planning only
                        Picker("How steady is it?", selection: Binding(get: { draft.stability }, set: { d?.stability = $0; saved = false })) {
                            Text("Not answered").tag(String?.none)
                            Text("Steady").tag(String?.some("steady"))
                            Text("Varies").tag(String?.some("varies"))
                            Text("Very irregular").tag(String?.some("irregular"))
                        }
                        Picker("Monthly gap covered by", selection: Binding(get: { draft.gap }, set: { d?.gap = $0; saved = false })) {
                            Text("Not answered").tag(String?.none)
                            Text("No").tag(String?.some("no"))
                            Text("Family").tag(String?.some("family"))
                            Text("Gap: savings", comment: "the savings option of the monthly-gap question").tag(String?.some("savings"))
                        }
                    }
                    Section {
                        if draft.fixed.isEmpty {
                            Text("No fixed costs yet - add rent, a gym, your phone bill, anything that repeats monthly.").foregroundStyle(Jade.ink3)
                        }
                        ForEach(draft.fixed.indices, id: \.self) { i in
                            HStack {
                                TextField("e.g. Rent", text: Binding(get: { d?.fixed[i].label ?? "" }, set: { d?.fixed[i].label = $0; saved = false }))
                                TextField("0.00", text: Binding(get: { amounts.indices.contains(i) ? amounts[i] : "" },
                                                                set: { amounts[i] = $0; d?.fixed[i].amount = OnboardingFlow.number($0); saved = false }))
                                    .multilineTextAlignment(.trailing).frame(maxWidth: 110).decimalPad()
                            }
                        }
                        .onDelete { idx in d?.fixed.remove(atOffsets: idx); amounts.remove(atOffsets: idx); saved = false }
                        Button { d?.fixed.append(FixedExpense(label: "", amount: 0)); amounts.append("") } label: { Label("Add fixed cost", systemImage: "plus") }
                    } header: { Text("Usual bills (for your plan)") } footer: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Only bills you pay every month.")
                            // Design check 12-30 (§1.4a): replaces "Your plan only…"
                            Text("Held back from Free to spend until their payment is in \(Brand.name). Left over counts real payments only.")
                        }
                    }
                    // Design check 12-30: the way back into the bills sheet, to take back a wrong Yes, even with nothing held
                    Section { Button { showingBills = true } label: { Text("Bills still to come") } }
                    Section {
                        TextField("0", text: $investText).decimalPad()
                            .onChange(of: investText) { _, v in d?.invest = OnboardingFlow.number(v); saved = false }
                    } header: { Text("Savings goal (\(currency.trimmingCharacters(in: .whitespaces))/month)") } footer: {
                        // the plan, live: what a usual month leaves free after bills and saving
                        VStack(alignment: .leading, spacing: 4) {
                            if !draft.hasPlan {
                                Text("No plan yet. Type what usually comes in above to see one.").foregroundStyle(Jade.ink2)
                            } else {
                            Text("Plan: \(money(draft.income)) in − \(money(draft.fixedTotal)) usual bills − \(money(draft.invest)) savings = **about \(money(draft.cycleBudget)) free a month**")
                                .foregroundStyle(draft.cycleBudget > 0 ? Jade.ink2 : Jade.negative)
                            // D-founder-32: allowed, but said
                            if draft.income > 0, draft.invest > draft.income {
                                Text("That's more than comes in each month. You can keep it; the left-over alert then only warns below €0.")
                                    .foregroundStyle(Jade.warn)
                            }
                            }
                        }
                    }
                    Section {
                        Picker("Cycle starts on", selection: Binding(get: { draft.cycleDay }, set: { d?.cycleDay = $0; saved = false })) {
                            ForEach(1...31, id: \.self) { n in Text(OnboardingFlow.payDayLabel(n)).tag(n) }
                        }
                    } footer: {
                        let rule = Payday.rule(day: draft.cycleDay, learn: draft.paydayLearn, income: draft.income, incomes: incomes)
                        let today = CalendarDay.today()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Current cycle: \(AskContext.periodLabel(CycleBounds.offset(0, rule: rule, today: today)))")
                            if let s = Payday.learnedStart(rule, today: today) { Text("This cycle started \(DayText.dm(s)), when your salary landed.") }
                        }
                    }
                    Section {
                        Toggle("Start the cycle when my salary lands", isOn: Binding(get: { draft.paydayLearn }, set: { d?.paydayLearn = $0; saved = false }))
                    } footer: { Text("When your salary arrives up to 5 days early, before a weekend or a holiday, the cycle starts that day.") }
                    Section {
                        Picker("Salary arrives", selection: Binding(get: { draft.salaryMonthEnd }, set: { d?.salaryMonthEnd = $0; saved = false })) {
                            Text("Any time / start of cycle").tag(false)
                            Text("Last working day of the month").tag(true)
                        }
                    } footer: { Text("If your salary lands at month end, the app won't flag low income before it's due.") }
                }
                .listRowBackground(Jade.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Jade.bg)
        .tint(Jade.accent)
        .navigationTitle("Budget")
        .sheet(isPresented: $showingBills) { BillsDueSheet(write: write, onAddPayment: nil) }
        .toolbar {
            Button(saved ? String(localized: "Saved") : String(localized: "Save")) {
                guard let d else { return }
                saved = write { try $0.settingProfileFields(SettingsEdit.budgetFields(d)) }
            }
            .disabled(saved || d == nil)
        }
        .task {
            guard d == nil, let db = (try? DeviceStore.load()) ?? nil, let p = db.profile else { return }
            let draft = SettingsEdit.BudgetDraft(p)
            incomes = db.incomes
            currency = AskContext.currencySymbol(p.currency)
            incomeText = Typed.prefill(draft.income); investText = Typed.prefill(draft.invest)
            amounts = draft.fixed.map { Typed.prefill($0.amount) }
            d = draft
            saved = true   // nothing changed yet
        }
    }

    func money(_ v: Double) -> String { currency.trimmingCharacters(in: .whitespaces) + Money.num(v, 2) }
}

extension View {
    /// The number pad on a phone; nothing on the Mac the tests build for.
    @ViewBuilder func decimalPad() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }
}
