import SwiftUI
import JadeCore

/// Which purchase a sheet is open on (a receipt, by its `receipt_id`).
struct PurchaseTarget: Identifiable { let id: String }

/// Flow 12 — one scanned receipt as the purchase it is: the total, where it went (a chip per category), and every line
/// with a menu to move it. The root owns the writes (so it can raise the Undo banner and reload the screens behind);
/// this only reads the store and asks.
struct PurchaseSheet: View {
    let receiptID: String
    let revision: Int
    let onMove: (_ lineID: String, _ category: String) -> Void
    let onDelete: () -> Void
    let onPantry: (_ lineID: String) -> Void
    let onLink: (_ bankID: String) -> Void
    let onUnlink: () -> Void
    let onClose: () -> Void

    @State private var db: JadeDB?
    @State private var confirmDelete = false

    private var purchase: Purchase? { db?.purchase(receiptID) }
    private var currency: String { AskContext.currencySymbol(db?.profile?.currency) }
    private func money(_ v: Double) -> String { (v < 0 ? "−" : "") + currency + JSNumber.toFixed(abs(v), 2) }

    /// The card payment this purchase was paid with: counted once (with Unlink), or "Link to a bank payment" by hand.
    @ViewBuilder private var bankSection: some View {
        if let db, case .receipt(let booked)? = db.settlement(of: receiptID) {
            Section {
                HStack {
                    Text("Paid by card, booked \(DayText.short(booked)) · counted once").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                    Spacer()
                    Button("Unlink", action: onUnlink).font(.jade(size: 15, weight: .medium))
                }
            }
        } else if let db, case let c = db.bankCandidates(forReceipt: receiptID), !c.isEmpty {
            Section {
                Menu {
                    ForEach(c, id: \.id) { b in
                        Button("\(money(b.amount)) · \(b.merchant) · \(DayText.short(b.txDate ?? b.date))") { onLink(b.id) }
                    }
                } label: {
                    Text("Link to a bank payment").font(.jade(size: 16, weight: .medium))
                }
            } footer: {
                Text("If your bank shows this purchase, link it so it counts once. If the bank took more (a tip, cash back), the difference counts as cash.")
            }
        }
    }

    var body: some View {
        List {
            Group {
                if let p = purchase {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(money(p.total)).font(.jade(size: 30, weight: .semibold).monospacedDigit()).foregroundStyle(Jade.ink)
                            Text("\(p.merchant) · \(DayText.short(p.date))").font(.jade(size: 14)).foregroundStyle(Jade.ink2)
                        }
                        .padding(.vertical, 4)
                        ForEach(Array(p.shares.enumerated()), id: \.offset) { _, s in
                            HStack(spacing: 8) {
                                Circle().fill(Jade.category(s.category)).frame(width: 10, height: 10)
                                Text(Categories.label(s.category)).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                                Spacer()
                                Text(money(s.amount)).font(.jade(size: 15).monospacedDigit()).foregroundStyle(Jade.ink2)
                            }
                        }
                    } footer: {
                        Text("Each category counts its share of this one purchase in your budget.")
                    }
                    Section {
                        if p.lines.isEmpty { Text("No lines were kept for this purchase.").foregroundStyle(Jade.ink3) }
                        ForEach(p.lines, id: \.id) { l in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.name).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(2)
                                    if let q = l.qty, q != 1 { Text("× \(JSNumber.string(q))").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                                }
                                Spacer()
                                Menu {
                                    ForEach(db?.categoryKeys ?? Categories.builtIn, id: \.self) { k in
                                        Button { onMove(l.id, k) } label: {
                                            if k == l.category { Label(Categories.label(k), systemImage: "checkmark") } else { Text(Categories.label(k)) }
                                        }
                                    }
                                    if l.amount > 0 {
                                        Divider()
                                        Button { onPantry(l.id) } label: {
                                            if db?.pantryHas(l.name) == true { Label("Bought again: log it in the pantry", systemImage: "cart") }
                                            else { Label("Add to pantry", systemImage: "cart.badge.plus") }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Circle().fill(Jade.category(l.category)).frame(width: 8, height: 8)
                                        Text(Categories.label(l.category)).font(.jade(size: 13))
                                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9))
                                    }
                                    .foregroundStyle(Jade.ink2)
                                }
                                Text(money(l.amount)).font(.jade(size: 15).monospacedDigit()).foregroundStyle(l.amount < 0 ? Jade.positive : Jade.ink)
                                    .frame(minWidth: 62, alignment: .trailing)
                            }
                        }
                    } header: {
                        Text("Lines")
                    } footer: {
                        Text("Tap a category to move a line or add it to your pantry. The purchase keeps its total.")
                    }
                    bankSection
                    Section {
                        Button("Delete purchase", role: .destructive) { confirmDelete = true }.font(.jade(size: 16, weight: .medium))
                    }
                } else {
                    Text("This purchase is no longer here.").foregroundStyle(Jade.ink3)
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Purchase")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose) } }
        .confirmationDialog("Delete this whole purchase and its lines?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete purchase", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        }
        .task(id: revision) { db = try? DeviceStore.load() }
    }
}
