import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import Vision
#if canImport(VisionKit) && os(iOS)
import VisionKit
#endif
import JadeCore

/// B5 — scan a receipt into an expense, entirely on the phone: the camera's document
/// scanner, a photo, or a file → Vision OCR → `Receipt.read` → a form to check → saved as
/// the web's `saveReceiptExpense` saves it (`source: "ocr"`). Nothing is sent to save it.
///
/// Flow 12: the lines are read ON THE PHONE too (`ReceiptLines.parse`, then Apple's on-device model files each into the
/// user's categories), shown as "Review the split", and saved as ONE purchase (a row per category sharing a
/// `receipt_id`, plus the lines). With Smart Shop on, food and household lines join the pantry at the save.
///
/// Only when the phone read NO lines, and signed in, a button offers the `parse-receipt` server read (the redacted
/// text only, on a tap); and the old post-save "find the items" offer stays for that case alone.
struct ReceiptScanSheet: View {
    /// Signed in or not, and the client for `parse-receipt`.
    var bank: BankModel? = nil
    /// DEBUG: a file to read at once (`-JadeReceiptFile <path>`), for the simulator.
    var preload: URL? = nil
    let onSaved: () -> Void
    let onCancel: () -> Void

    enum Phase: Equatable { case pick, reading, form, failed(String), shop(ShopStep) }
    /// After the save: the offer, the call, the ticks, the outcome.
    enum ShopStep: Equatable { case offer, finding, pick, note(String) }
    @State private var phase = Phase.pick
    @State private var scanning = false
    @State private var picking = false
    @State private var photo: PhotosPickerItem?
    @State private var raw = ""
    @State private var date = Date()
    @State private var merchant = ""
    @State private var amountText = ""
    @State private var category = "other"
    @State private var creatingCategory = false
    @State private var confirmDup = false
    @State private var db: JadeDB?
    @State private var savedISO = ""
    @State private var items: [ReceiptItems.Item] = []
    @State private var ticked = Set<Int>()
    /// D-legal-5: Allow / Not now before the receipt's text leaves the phone.
    @StateObject private var consent = ConsentAsker()
    @State private var tracked = Set<String>()
    // Flow 12
    @State private var lines: [ReceiptLines.Line] = []
    @State private var serverReading = false
    @State private var serverNote: String?

    private var cur: String { AskContext.currencySymbol(db?.profile?.currency).trimmingCharacters(in: .whitespaces) }
    private var amount: Double { OnboardingFlow.number(amountText) }
    /// The split as it would be saved: nil lines follow the main category, a remainder is a "Not matched" line.
    private var plan: ReceiptLines.Plan? { lines.isEmpty || amount <= 0 ? nil : ReceiptLines.plan(lines, total: amount, main: category) }
    private func money(_ v: Double) -> String { (v < 0 ? "−" : "") + cur + Money.num(abs(v), 2) }

    var body: some View {
        Group {
            switch phase {
            case .pick: pick
            case .reading: VStack(spacing: 14) { ProgressView(); Text("Reading the receipt on this phone…").font(.jade(size: 15)).foregroundStyle(Jade.ink2) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .form: form
            case .shop(let step): shopStep(step)
            case .failed(let msg):
                VStack(spacing: 14) {
                    Text(msg).font(.jade(size: 15)).foregroundStyle(Jade.negative).multilineTextAlignment(.center)
                    Button("Try another") { phase = .pick }.font(.jade(size: 15, weight: .semibold))
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Jade.bg)
        .aiConsent(consent)
        // the expense is saved by then: leave through Done, which reloads the screens behind
        .interactiveDismissDisabled({ if case .shop = phase { true } else { false } }())
        .navigationTitle("Scan a receipt")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if case .shop = phase {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onSaved) }
            } else {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            }
            if phase == .form {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(force: false) }.disabled(merchant.trimmingCharacters(in: .whitespaces).isEmpty || amount <= 0)
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .image]) { result in
            if case .success(let url) = result { run { try await Self.access(url) { try await OnDeviceText.text(from: $0) } } }
        }
        .onChange(of: photo) {
            guard let photo else { return }
            run {
                guard let data = try await photo.loadTransferable(type: Data.self),
                      let src = CGImageSourceCreateWithData(data as CFData, nil),
                      let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw CloudError.server(String(localized: "That photo could not be opened.")) }
                return try OnDeviceText.ocr(img)
            }
        }
        #if canImport(VisionKit) && os(iOS)
        .fullScreenCover(isPresented: $scanning) {
            DocumentScanner { images in
                scanning = false
                run { try images.map(OnDeviceText.ocr).joined(separator: "\n") }
            } onCancel: { scanning = false }
            .ignoresSafeArea()
        }
        #endif
        .confirmationDialog("This receipt looks identical to an expense you already have (same merchant, date, and amount). Save it anyway?",
                            isPresented: $confirmDup, titleVisibility: .visible) {
            Button("Save anyway") { save(force: true) }
            Button("Cancel", role: .cancel) {}
        }
        .task {
            db = try? DeviceStore.load()
            if let preload { run { try await OnDeviceText.text(from: preload) } }
        }
    }

    // MARK: screens

    private var pick: some View {
        List {
            Group {
                Section {
                    #if canImport(VisionKit) && os(iOS)
                    if VNDocumentCameraViewController.isSupported {
                        Button { scanning = true } label: { Label("Scan with the camera", systemImage: "doc.viewfinder") }
                    }
                    #endif
                    PhotosPicker(selection: $photo, matching: .images) { Label("Choose a photo", systemImage: "photo") }
                    Button { picking = true } label: { Label("Choose a file", systemImage: "folder") }
                } footer: {
                    Text("The receipt is read on this phone; the photo never leaves it. You check the date, the total and the shop before anything is saved.")
                }
            }
            .listRowBackground(Jade.surface)
            .font(.jade(size: 16, weight: .medium))
        }
        .jadeList()
    }

    private var form: some View {
        Form {
            Group {
                Section {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    // labelled rows: a form's placeholder vanishes once the field is filled
                    LabeledContent("Amount (\(cur))") {
                        TextField("0.00", text: $amountText).multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                    LabeledContent("Merchant") { TextField("Shop", text: $merchant).multilineTextAlignment(.trailing) }
                    Picker(selection: Binding(get: { category }, set: { v in
                        if v == NewCategorySheet.tag { creatingCategory = true } else { category = v }
                    })) {
                        ForEach(db?.pickerKeys ?? Categories.builtIn, id: \.self) { Text(Categories.label($0)).tag($0) }
                        Text("＋ New category…").tag(NewCategorySheet.tag)
                    } label: { lines.isEmpty ? Text("Category") : Text("Main category") }
                    .sheet(isPresented: $creatingCategory) {
                        NewCategorySheet { key in
                            creatingCategory = false
                            if let key { db = (try? DeviceStore.load()) ?? db; category = key }
                        }
                    }
                } header: {
                    Text("Here’s what was read. Check and adjust.")
                } footer: {
                    if !lines.isEmpty { Text("Lines the phone could not place go in the main category.") }
                }
                if let plan { splitSection(plan) }
                else if lines.isEmpty, bank?.session != nil {
                    Section {
                        Button { Task { await readWithServer() } } label: {
                            if serverReading { HStack { ProgressView(); Text("Reading the lines…").padding(.leading, 6) } }
                            else { Label("Read the lines with \(Brand.name)’s server", systemImage: "list.bullet.rectangle") }
                        }
                        .disabled(serverReading)
                    } footer: {
                        Text(serverNote ?? String(localized: "This phone could not pick out the lines. To split the receipt by category, the scanned text can be sent to \(Brand.name)’s receipt reader — after card numbers, IBANs, phone, customer and tax numbers, email addresses and your name are removed on this phone. The photo never leaves it."))
                    }
                }
                Section {
                    DisclosureGroup(String(localized: "Show the scanned text")) {
                        Text(raw).font(.jade(size: 12).monospaced()).foregroundStyle(Jade.ink2).textSelection(.enabled)
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
    }

    // MARK: Flow 12 — review the split

    /// The total, one row per category (amount, lines), and under each the lines with a menu to move one.
    @ViewBuilder private func splitSection(_ plan: ReceiptLines.Plan) -> some View {
        Section {
            LabeledContent("Total") { Text(money(amount)).font(.jade(size: 15, weight: .semibold).monospacedDigit()) }
            ForEach(plan.groups, id: \.category) { g in
                DisclosureGroup {
                    ForEach(Array(plan.lines.enumerated()).filter { $0.element.category == g.category }, id: \.offset) { i, l in
                        HStack(spacing: 8) {
                            Text(l.name).font(.jade(size: 14)).foregroundStyle(Jade.ink).lineLimit(2)
                            Spacer(minLength: 4)
                            Menu {
                                ForEach(db?.pickerKeys ?? Categories.builtIn, id: \.self) { k in
                                    Button { move(i, in: plan, to: k) } label: {
                                        if k == g.category { Label(Categories.label(k), systemImage: "checkmark") } else { Text(Categories.label(k)) }
                                    }
                                }
                            } label: { Image(systemName: "arrow.left.arrow.right.circle").foregroundStyle(Jade.accent) }
                            Text(money(l.amount)).font(.jade(size: 14).monospacedDigit()).foregroundStyle(l.amount < 0 ? Jade.positive : Jade.ink2)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle().fill(Jade.category(g.category)).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Categories.label(g.category)).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                            Text(g.lineCount == 1 ? String(localized: "1 line") : String(localized: "\(g.lineCount) lines")).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                        }
                        Spacer()
                        Text(money(g.amount)).font(.jade(size: 15).monospacedDigit()).foregroundStyle(Jade.ink)
                    }
                }
            }
        } header: {
            Text("Review the split")
        } footer: {
            plan.isSplit ? Text("This is saved as one purchase. Each category counts its share in your budget; open a category to move a line.")
                         : Text("Every line is in one category. The lines are kept with the purchase.")
        }
    }

    /// Re-files one line; a line only in the plan (the "Not matched" remainder) becomes a real line when moved.
    private func move(_ i: Int, in plan: ReceiptLines.Plan, to k: String) {
        var l = plan.lines[i]; l.category = k
        if i < lines.count { lines[i].category = k } else { lines.append(l) }
    }

    /// The one call, on the user's tap, only when the phone read no lines. A failure leaves the form as it was.
    private func readWithServer() async {
        guard let bank else { return }
        guard await consent.ensure(.rcpt) else { serverNote = AiConsent.Path.rcpt.notNow; return }   // S3
        serverReading = true; defer { serverReading = false }
        let fresh = (try? DeviceStore.load()) ?? db
        let holder = fresh?.profileValues(["display_name"])["display_name"].flatMap { if case .string(let s) = $0 { s } else { nil } } ?? ""
        do {
            let found = try await ReceiptItems.fetch(raw: raw, holder: holder, currency: fresh?.profile?.currency,
                                                     categories: fresh?.pickerKeys ?? Categories.builtIn, client: bank.client, db: fresh)
            let got = found.filter { $0.price > 0 }.map { ReceiptLines.Line(name: $0.name, amount: $0.price, category: $0.category) }
            if got.isEmpty { serverNote = String(localized: "No lines could be picked out of this receipt. You can still save it as one purchase."); return }
            lines = got; serverNote = nil
        } catch CloudError.gate {
            serverNote = String(localized: "This month’s receipt reading is used. You can still save it as one purchase.")
        } catch CloudError.notSignedIn {
            serverNote = String(localized: "Sign in to read the lines. You can still save it as one purchase.")
        } catch {
            serverNote = String(localized: "The lines could not be read (\(BankRail.message(for: error))). You can still save it as one purchase.")
        }
    }

    // MARK: Smart Shop, after the save

    @ViewBuilder private func shopStep(_ step: ShopStep) -> some View {
        switch step {
        case .offer:
            List {
                Section {
                    Button { Task { await findItems() } } label: { Label("Find the items for Smart Shop", systemImage: "cart") }
                    Button("Not now", action: onSaved).foregroundStyle(Jade.ink2)
                } header: {
                    Text("Expense saved.")
                } footer: {
                    Text("To list what you bought, the scanned text is sent to \(Brand.name)’s receipt reader — after card numbers, IBANs, phone, customer and tax numbers, email addresses and your name are removed on this phone. The photo never leaves it. You pick which items to add.")
                }
                .listRowBackground(Jade.surface)
                .font(.jade(size: 16, weight: .medium))
            }
            .jadeList()
        case .finding:
            VStack(spacing: 14) { ProgressView(); Text("Finding the items…").font(.jade(size: 15)).foregroundStyle(Jade.ink2) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .pick:
            List {
                Section {
                    ForEach(items.indices, id: \.self) { i in
                        let it = items[i], known = tracked.contains(it.name.lowercased())
                        Button {
                            if ticked.contains(i) { ticked.remove(i) } else { ticked.insert(i) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: ticked.contains(i) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(ticked.contains(i) ? Jade.accent : Jade.ink3)
                                Text(it.emoji)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(it.name).foregroundStyle(Jade.ink)
                                    if known { Text("already tracked").font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                                }
                                Spacer()
                                if it.price > 0 { Text(cur + Money.num(it.price, 2)).foregroundStyle(Jade.ink2).monospacedDigit() }
                            }
                        }
                        .disabled(known)
                    }
                } header: {
                    Text("Items on this receipt")
                } footer: {
                    Text("Tick the ones to add to your Smart Shop list — it learns how often you rebuy them.")
                }
                .listRowBackground(Jade.surface)
                .font(.jade(size: 15))
                Section {
                    Button(ticked.isEmpty ? String(localized: "Add nothing") : String(localized: "Add \(ticked.count) to Smart Shop")) { addItems() }
                        .font(.jade(size: 16, weight: .semibold))
                }
                .listRowBackground(Jade.surface)
            }
            .jadeList()
        case .note(let msg):
            VStack(spacing: 14) {
                Text(msg).font(.jade(size: 15)).foregroundStyle(Jade.ink2).multilineTextAlignment(.center)
                Button("Done", action: onSaved).font(.jade(size: 15, weight: .semibold))
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The one call, on the user's tap. A failure never touches the saved expense.
    private func findItems() async {
        guard let bank else { onSaved(); return }
        guard await consent.ensure(.rcpt) else { phase = .shop(.note(AiConsent.Path.rcpt.notNow)); return }   // S3
        phase = .shop(.finding)
        let fresh = (try? DeviceStore.load()) ?? db
        let holder = fresh?.profileValues(["display_name"])["display_name"].flatMap { if case .string(let s) = $0 { s } else { nil } } ?? ""
        do {
            let found = try await ReceiptItems.fetch(raw: raw, holder: holder, currency: fresh?.profile?.currency,
                                                     categories: fresh?.pickerKeys ?? Categories.builtIn, client: bank.client, db: fresh)
            guard !found.isEmpty else { phase = .shop(.note(String(localized: "No items could be picked out of this receipt. The expense is saved."))); return }
            tracked = Set((fresh?.pantry ?? []).map { $0.name.lowercased().trimmingCharacters(in: .whitespaces) })
            items = found
            ticked = Set(found.indices.filter { !tracked.contains(found[$0].name.lowercased()) })
            phase = .shop(.pick)
        } catch CloudError.gate {
            phase = .shop(.note(String(localized: "This month’s receipt reading is used. The expense is saved; Smart Shop still learns the items it already tracks.")))
        } catch CloudError.notSignedIn {
            phase = .shop(.note(String(localized: "Sign in to read the items. The expense is saved.")))
        } catch {
            phase = .shop(.note(String(localized: "The items could not be read (\(BankRail.message(for: error))). The expense is saved.")))
        }
    }

    private func addItems() {
        let picked = ticked.sorted().map { items[$0] }
        guard !picked.isEmpty, let fresh = try? DeviceStore.load() else { onSaved(); return }
        do {
            let out = try fresh.addingReceiptItems(picked, receiptText: raw, date: savedISO)
            if !out.added.isEmpty { try DeviceStore.save(out.db) }
            phase = .shop(.note(out.added.isEmpty ? String(localized: "Those are already on your Smart Shop list.")
                                : String(localized: "Added to Smart Shop: \(out.added.joined(separator: ", ")).")))
        } catch {
            phase = .shop(.note(String(localized: "Not added: \(error.localizedDescription). The expense is saved.")))
        }
    }

    // MARK: work

    /// OCR off the main thread's way, then fill the form from `Receipt.read`.
    private func run(_ ocr: @escaping () async throws -> String) {
        phase = .reading
        Task {
            do {
                let text = try await ocr()
                guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 5 else {
                    phase = .failed(String(localized: "No text could be read. Try a clearer photo, or add the expense by hand.")); return
                }
                let r = Receipt.read(text, currency: db?.profile?.currency)
                raw = text
                merchant = r.merchant == "Receipt" ? "" : r.merchant
                amountText = r.amount.map { JSNumber.toFixed($0, 2) } ?? ""
                if let d = CalendarDay(iso: r.date), let dt = Calendar.current.date(from: DateComponents(year: d.year, month: d.month, day: d.day)) { date = dt }
                category = db.map { BankSync.classifier(for: $0).classify(r.merchant) } ?? "other"
                // Flow 12: the lines, read on the phone; the on-device model files the ones the till does not name
                serverNote = nil
                let parsed = ReceiptLines.parse(text).lines
                lines = parsed.isEmpty ? [] : await ReceiptLines.filing(parsed, keys: Self.modelKeys(db?.pickerKeys ?? Categories.builtIn), with: OnDeviceReceiptCategoriser())
                phase = .form
            } catch {
                phase = .failed(String(localized: "Could not read this (\(error.localizedDescription)). Try a clearer photo, or add the expense by hand."))
            }
        }
    }

    /// The model leans on the first option: food and household first, "other" last (a weak guess is not a category).
    static func modelKeys(_ all: [String]) -> [String] {
        let first = ["groceries", "household"].filter(all.contains)
        return first + all.filter { !first.contains($0) && $0 != "other" } + (all.contains("other") ? ["other"] : [])
    }

    private func save(force: Bool) {
        guard let fresh = try? DeviceStore.load() else { return }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let iso = CalendarDay(year: c.year!, month: c.month!, day: c.day!).iso
        let name = merchant.trimmingCharacters(in: .whitespaces)
        // the duplicate check compares the receipt's TOTAL, whether it is saved as one row or several
        if !force, fresh.isDuplicateReceipt(date: iso, total: amount, merchant: name) {
            confirmDup = true; return
        }
        do {
            // Flow 12: lines read → ONE write of a row per category + the lines; no lines → today's single row
            let split = plan
            let inserted = try split.map { try fresh.savingPurchase(date: iso, merchant: name, currency: fresh.profile?.currency, plan: $0) }
                ?? fresh.inserting(transactions: [NewTransaction(date: iso, merchant: name, amount: amount, category: category,
                                                                 source: "ocr", currency: fresh.profile?.currency)], incomes: [], userID: nil)
            let next = try inserted.afterInsert()
            // G2: pantry items this receipt names get the purchase (date + line price) — the
            // phone's own OCR text, matched on the phone; nothing is sent anywhere
            var learned = (try? next.learningPantry(fromReceipt: raw, date: iso).db) ?? next
            // Smart Shop on: the food and household lines join the pantry (off: nothing is written)
            if let split, let added = try? learned.addingPantry(from: split.lines, receiptText: raw, date: iso) { learned = added.db }
            try DeviceStore.save(learned)
            // the old offer stays only for a receipt whose lines the phone could not read: only signed in, only with Smart Shop on
            if split == nil, bank?.session != nil, learned.enabledModules.contains("shop") {
                savedISO = iso; db = learned; phase = .shop(.offer)
            } else { onSaved() }
        } catch {
            phase = .failed(String(localized: "Not saved: \(error.localizedDescription)"))
        }
    }

    static func access<T>(_ url: URL, _ body: (URL) async throws -> T) async rethrows -> T {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        return try await body(url)
    }
}

#if canImport(VisionKit) && os(iOS)
/// Apple's document camera: finds the receipt's edges and flattens it, which OCR reads far
/// better than a hand-held photo. Real phones only; the simulator has no camera.
struct DocumentScanner: UIViewControllerRepresentable {
    let onScan: ([CGImage]) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController(); vc.delegate = context.coordinator; return vc
    }
    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(_ p: DocumentScanner) { parent = p }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            parent.onScan((0..<scan.pageCount).compactMap { scan.imageOfPage(at: $0).cgImage })
        }
        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) { parent.onCancel() }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError e: Error) { parent.onCancel() }
    }
}
#endif
