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
/// Once saved, when signed in with Smart Shop on, the sheet OFFERS to read the line items
/// (`parse-receipt`, the redacted text only, on a tap) so new things can join the pantry.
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
    @State private var tracked = Set<String>()

    private var cur: String { AskContext.currencySymbol(db?.profile?.currency).trimmingCharacters(in: .whitespaces) }
    private var amount: Double { OnboardingFlow.number(amountText) }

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
                    Picker("Category", selection: Binding(get: { category }, set: { v in
                        if v == NewCategorySheet.tag { creatingCategory = true } else { category = v }
                    })) {
                        ForEach(db?.categoryKeys ?? Categories.builtIn, id: \.self) { Text(Categories.label($0)).tag($0) }
                        Text("＋ New category…").tag(NewCategorySheet.tag)
                    }
                    .sheet(isPresented: $creatingCategory) {
                        NewCategorySheet { key in
                            creatingCategory = false
                            if let key { db = (try? DeviceStore.load()) ?? db; category = key }
                        }
                    }
                } header: {
                    Text("Here’s what was read. Check and adjust.")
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
                                if it.price > 0 { Text(cur + JSNumber.toFixed(it.price, 2)).foregroundStyle(Jade.ink2).monospacedDigit() }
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
        phase = .shop(.finding)
        let fresh = (try? DeviceStore.load()) ?? db
        let holder = fresh?.profileValues(["display_name"])["display_name"].flatMap { if case .string(let s) = $0 { s } else { nil } } ?? ""
        do {
            let found = try await ReceiptItems.fetch(raw: raw, holder: holder, currency: fresh?.profile?.currency,
                                                     categories: fresh?.categoryKeys ?? Categories.builtIn, client: bank.client)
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
                phase = .form
            } catch {
                phase = .failed(String(localized: "Could not read this (\(error.localizedDescription)). Try a clearer photo, or add the expense by hand."))
            }
        }
    }

    private func save(force: Bool) {
        guard let fresh = try? DeviceStore.load() else { return }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let iso = CalendarDay(year: c.year!, month: c.month!, day: c.day!).iso
        let name = merchant.trimmingCharacters(in: .whitespaces)
        let key = Classifier.dupKey(date: iso, amount: amount, merchant: name)
        if !force, fresh.transactions.contains(where: { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) == key }) {
            confirmDup = true; return
        }
        do {
            let next = try fresh.inserting(transactions: [NewTransaction(date: iso, merchant: name, amount: amount, category: category,
                                                                         source: "ocr", currency: fresh.profile?.currency)], incomes: [], userID: nil)
                .afterInsert()
            // G2: pantry items this receipt names get the purchase (date + line price) — the
            // phone's own OCR text, matched on the phone; nothing is sent anywhere
            let learned = (try? next.learningPantry(fromReceipt: raw, date: iso).db) ?? next
            try DeviceStore.save(learned)
            // the offer, never the call: only signed in, only with Smart Shop on
            if bank?.session != nil, learned.enabledModules.contains("shop") {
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
