import SwiftUI
import JadeCore

/// Flow 15 §1.4a: "Bills still to come". Every bill held back from Free to spend, with the way out of each:
/// answer "Is this your Rent?", choose the payment, add it, or say "Not this cycle". Reads and writes the store itself
/// (the root's `write`), so the Overview hero and the Plan screen open the same sheet and it always shows the stored truth.
struct BillsDueSheet: View {
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    /// "Add the payment…": the root's add sheet, prefilled with the bill's name and amount. nil hides the item.
    let onAddPayment: ((String, Double) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    struct Snapshot {
        var ledger: Ledger
        var cycleStart: String
        var payments: [JadeCore.Transaction]
        var currency: String
    }
    struct Row: Identifiable {
        let id: String
        let name: String
        let amount: Double
        /// the typed bill's key; nil for a bill seen last cycle
        let key: String?
        let lastDate: String?
        let question: TypedBills.Question?
        let skipped: Bool
        /// Design check 12-30: settled by a remembered answer or a pick; listed with an Undo that takes the Yes back
        var paid: TypedBills.Settlement? = nil
    }
    @State private var snap: Snapshot?
    @State private var choosing: Row?

    private func whole(_ v: Double) -> String { (v < 0 ? "−" : "") + (snap?.currency ?? "€") + Money.num(abs(v), 0) }
    /// Real payments show cents (Design check 12-30): €39,50, not €40.
    private func cents(_ v: Double) -> String { Money.text(v, snap?.currency ?? "€", digits: 2) }

    private var rows: [Row] {
        guard let s = snap else { return [] }
        var r = s.ledger.stillToCome.map {
            Row(id: $0.billKey ?? "last:" + $0.name, name: $0.name, amount: $0.amount, key: $0.billKey, lastDate: $0.lastDate, question: $0.question, skipped: false)
        }
        r += s.ledger.typedBills.filter(\.skipped).map {
            Row(id: $0.key, name: $0.name, amount: $0.amount, key: $0.key, lastDate: $0.lastDate, question: nil, skipped: true)
        }
        r += s.ledger.typedBills.compactMap { l in
            l.answeredBy.map { Row(id: "paid:" + l.key, name: l.name, amount: l.amount, key: l.key, lastDate: l.lastDate, question: nil, skipped: false, paid: $0) }
        }
        return r
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if snap != nil && rows.isEmpty {
                        Text("Nothing is still to come.").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                    }
                    if !rows.isEmpty {
                        Section {
                            ForEach(rows) { row($0) }
                        } footer: {
                            // only while something is held (Design check 12-30)
                            if !(snap?.ledger.stillToCome.isEmpty ?? true) {
                                Text("These bills are held back from Free to spend until their payment is in \(Brand.name).")
                                    .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                            }
                        }
                    }
                }
                .listRowBackground(Jade.surface)
            }
            .jadeList()
            .tint(Jade.accent)
            .navigationTitle("Bills still to come")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { load() }
            .sheet(item: $choosing) { r in paymentPicker(r) }
        }
    }

    // MARK: rows

    private func subtitle(_ r: Row) -> String? {
        if let p = r.paid { return String(localized: "Paid: \(p.payee), \(DayText.short(p.date))") }
        if r.skipped { return String(localized: "Not this cycle") }
        if r.key != nil { return String(localized: "From your plan") }
        return r.lastDate.map { String(localized: "Last paid \(DayText.short($0))") }
    }

    private func amountText(_ r: Row) -> String { r.paid.map { cents($0.amount) } ?? String(localized: "about \(whole(r.amount))") }

    private func label(_ r: Row) -> String {
        [r.name, amountText(r), subtitle(r)].compactMap { $0 }.joined(separator: ", ")
    }

    private func row(_ r: Row) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            head(r)
            if let q = r.question, let key = r.key { questionBlock(q, bill: key, name: r.name) }
        }
        .padding(.vertical, 4)
    }

    private func head(_ r: Row) -> some View {
        let name = VStack(alignment: .leading, spacing: 2) {
            Text(r.name).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let s = subtitle(r) {
                Text(s).font(.jade(size: 13)).foregroundStyle(Jade.ink3).fixedSize(horizontal: false, vertical: true)
            }
        }
        let amount = Text(amountText(r))
            .font(.jade(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(r.skipped ? Jade.ink3 : Jade.ink)
        let info = Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { name; amount }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) { name; Spacer(minLength: 8); amount }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(r))
        let trailing = Group {
            if let p = r.paid, let key = r.key {
                Button("Undo") { edit { $0.unsettle(key, payeeKey: p.payeeKey, cycleStart: $1) } }
                    .font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()).buttonStyle(.borderless)
            } else if r.skipped, let key = r.key {
                Button("Undo") { edit { $0.undoSkip(key, cycleStart: $1) } }
                    .font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()).buttonStyle(.borderless)
            } else if let key = r.key {
                menu(r, key: key)
            }
        }
        // Design check 12-30: at the largest text sizes Undo is on its own line, so „Rückgängig" never breaks mid-word
        if typeSize.isAccessibilitySize && (r.skipped || r.paid != nil) {
            return AnyView(VStack(alignment: .leading, spacing: 6) { info; trailing })
        }
        // Design recheck 12-30: Undo sits on the amount's baseline with room beside it and a 44 pt tap area
        if r.skipped || r.paid != nil { return AnyView(HStack(alignment: .firstTextBaseline, spacing: 12) { info; trailing }) }
        return AnyView(HStack(alignment: .top, spacing: 4) { info; trailing })
    }

    private func menu(_ r: Row, key: String) -> some View {
        Menu {
            Button { choosing = r } label: { Text("Choose the payment…") }
            if let onAddPayment {
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { onAddPayment(r.name, r.amount) }
                } label: { Text("Add the payment…") }
            }
            Button { edit { $0.skip(key, cycleStart: $1) } } label: { Text("Not this cycle") }
        } label: {
            Image(systemName: "ellipsis.circle").font(.jade(size: 20)).foregroundStyle(Jade.accent)
                .frame(minWidth: 44, minHeight: 32)
        }
        .accessibilityLabel(String(localized: "More for \(r.name)"))
    }

    private func questionBlock(_ q: TypedBills.Question, bill: String, name: String) -> some View {
        let detail = [q.payee, q.date.isEmpty ? nil : DayText.short(q.date), cents(q.amount)].compactMap { $0 }.joined(separator: " · ")
        let yes = Button { edit { m, _ in m.answer(payeeKey: q.payeeKey, bill: bill, yes: true) } } label: { Text("Yes").frame(maxWidth: .infinity) }
        let no = Button { edit { m, _ in m.answer(payeeKey: q.payeeKey, bill: bill, yes: false) } } label: { Text("No").frame(maxWidth: .infinity) }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Is this your \(name)?").font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail).font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 8) { yes; no }
                } else {
                    HStack(spacing: 8) { yes; no }
                }
            }
            .buttonStyle(.bordered).controlSize(.regular)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Jade.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    // MARK: choose the payment

    private func paymentPicker(_ r: Row) -> some View {
        let line = snap?.ledger.typedBills.first { $0.key == r.key }
        let list = snap.map { s in line.map { TypedBills.choices(for: $0, payments: s.payments) } ?? s.payments } ?? []
        return NavigationStack {
            List {
                Group {
                    if list.isEmpty {
                        Text("No payments this cycle yet.").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                    }
                    ForEach(list, id: \.id) { t in
                        Button {
                            choosing = nil
                            if let key = r.key { edit { $0.choose(t, bill: key, cycleStart: $1) } }
                        } label: {
                            let who = VStack(alignment: .leading, spacing: 2) {
                                Text(t.merchant).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                                Text(DayText.short(t.date)).font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                            }
                            let amt = Text(cents(t.amount)).font(.jade(size: 15)).monospacedDigit().foregroundStyle(Jade.ink)
                            Group {
                                if typeSize.isAccessibilitySize {
                                    VStack(alignment: .leading, spacing: 4) { who; amt }.frame(maxWidth: .infinity, alignment: .leading)
                                } else {
                                    HStack(alignment: .firstTextBaseline) { who; Spacer(minLength: 8); amt }
                                }
                            }
                            .contentShape(Rectangle())   // Design check 12-30: the whole row taps
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
                .listRowBackground(Jade.surface)
            }
            .jadeList()
            .navigationTitle("Choose the payment")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosing = nil } } }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: store

    /// One memory change, written fresh against the stored profile, then the sheet reloads (and the root reloads Overview).
    private func edit(_ change: @escaping (inout TypedBills.Memory, String) -> Void) {
        guard let start = snap?.cycleStart else { return }
        _ = write { db in
            var m = db.profile?.typedBillMemory ?? TypedBills.Memory()
            change(&m, start)
            return try db.settingTypedBillMemory(m, cycleStart: start)
        }
        load()
    }

    private func load() {
        guard let db = (try? DeviceStore.load()) ?? nil, let p = db.profile else { return }
        let today = CalendarDay.today()
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let b = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let ledger = Ledger.of(profile: p, transactions: db.transactions, income: db.incomes, bounds: bounds,
                               previous: CycleBounds.offset(1, rule: db.cycleRule, today: today), categoryKeys: db.categoryKeys, share: b.share)
        snap = Snapshot(ledger: ledger, cycleStart: bounds.start.iso,
                        payments: TypedBills.payments(db.transactions, bounds: bounds, currency: p.currency),
                        currency: AskContext.currencySymbol(p.currency))
    }
}
