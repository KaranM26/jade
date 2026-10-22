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
/// the web's `saveReceiptExpense` saves it (`source: "ocr"`). Nothing is sent anywhere.
struct ReceiptScanSheet: View {
    /// DEBUG: a file to read at once (`-JadeReceiptFile <path>`), for the simulator.
    var preload: URL? = nil
    let onSaved: () -> Void
    let onCancel: () -> Void

    enum Phase: Equatable { case pick, reading, form, failed(String) }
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

    private var cur: String { AskContext.currencySymbol(db?.profile?.currency).trimmingCharacters(in: .whitespaces) }
    private var amount: Double { OnboardingFlow.number(amountText) }

    var body: some View {
        Group {
            switch phase {
            case .pick: pick
            case .reading: VStack(spacing: 14) { ProgressView(); Text("Reading the receipt on this phone…").font(.jade(size: 15)).foregroundStyle(Jade.ink2) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .form: form
            case .failed(let msg):
                VStack(spacing: 14) {
                    Text(msg).font(.jade(size: 15)).foregroundStyle(Jade.negative).multilineTextAlignment(.center)
                    Button("Try another") { phase = .pick }.font(.jade(size: 15, weight: .semibold))
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Jade.bg)
        .navigationTitle("Scan a receipt")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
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
                      let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw CloudError.server("That photo could not be opened.") }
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
                    Text("The receipt is read on this phone and never leaves it. You check the date, the total and the shop before anything is saved.")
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
                    DisclosureGroup("Show the scanned text") {
                        Text(raw).font(.jade(size: 12).monospaced()).foregroundStyle(Jade.ink2).textSelection(.enabled)
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
    }

    // MARK: work

    /// OCR off the main thread's way, then fill the form from `Receipt.read`.
    private func run(_ ocr: @escaping () async throws -> String) {
        phase = .reading
        Task {
            do {
                let text = try await ocr()
                guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 5 else {
                    phase = .failed("No text could be read. Try a clearer photo, or add the expense by hand."); return
                }
                let r = Receipt.read(text)
                raw = text
                merchant = r.merchant == "Receipt" ? "" : r.merchant
                amountText = r.amount.map { JSNumber.toFixed($0, 2) } ?? ""
                if let d = CalendarDay(iso: r.date), let dt = Calendar.current.date(from: DateComponents(year: d.year, month: d.month, day: d.day)) { date = dt }
                category = db.map { BankSync.classifier(for: $0).classify(r.merchant) } ?? "other"
                phase = .form
            } catch {
                phase = .failed("Could not read this (\(error.localizedDescription)). Try a clearer photo, or add the expense by hand.")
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
            onSaved()
        } catch {
            phase = .failed("Not saved: \(error.localizedDescription)")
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
