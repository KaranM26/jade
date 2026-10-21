import SwiftUI
import UniformTypeIdentifiers
import PDFKit
import Vision
import JadeCore

/// B4 — import a statement. A CSV goes straight to the column mapper. A PDF or photo is
/// read ON THE PHONE (PDFKit, then Vision OCR for scans), redacted ON THE PHONE, and only
/// then sent to `parse-statement`; its purchases come back into the same mapper. Every
/// row is previewed, de-duplicated and tickable before anything is written.
struct StatementImportSheet: View {
    let bank: BankModel
    /// DEBUG: a file to open at once (`-JadeImportFile <path>`), so the flow can be driven on
    /// a simulator without the Files picker.
    var preload: URL? = nil
    let onDone: (Int) -> Void
    let onCancel: () -> Void

    enum Phase: Equatable { case pick, reading(String), signIn, map, failed(String) }
    @State private var phase = Phase.pick
    @State private var picking = false
    @State private var pending: [URL] = []
    @State private var rows: [[String]] = []
    @State private var columns = StatementImport.Columns(date: 0, merchant: 1, amount: 2)
    @State private var preview: StatementImport.Preview?
    @State private var db: JadeDB?

    private var cur: String { AskContext.currencySymbol(db?.profile?.currency) }

    var body: some View {
        Group {
            switch phase {
            case .pick: pick
            case .reading(let msg): status(msg, spinner: true)
            case .signIn:
                SignInForm(footer: "Reading a PDF or photo uses \(Brand.name)’s statement reader. Names, IBANs, card and account numbers are removed on this phone first; only dates, amounts and shop names are sent, and nothing is kept.") { e, p in
                    do { bank.session = try await bank.client.signIn(email: e.trimmingCharacters(in: .whitespaces), password: p); await read(pending) }
                    catch { phase = .failed(BankRail.message(for: error)) }
                }
            case .map: mapper
            case .failed(let msg): status(msg, spinner: false)
            }
        }
        .background(Jade.bg)
        .navigationTitle("Import a statement")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            if phase == .map, let p = preview {
                let n = p.rows.filter(\.included).count
                ToolbarItem(placement: .confirmationAction) { Button("Import \(n)") { commit() }.disabled(n == 0) }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .spreadsheet, UTType("org.openxmlformats.spreadsheetml.sheet") ?? .spreadsheet, .pdf, .image], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await read(urls) } }
        }
        .task {
            db = try? DeviceStore.load()
            if let preload { await read([preload]) }
        }
    }

    // MARK: screens

    private var pick: some View {
        List {
            Group {
                Section {
                    Button { picking = true } label: {
                        Label("Choose a file", systemImage: "doc.badge.plus").font(.jade(size: 16, weight: .semibold))
                    }
                } footer: {
                    Text("A CSV or Excel file from your bank is read on this phone and never leaves it, and it is free, always. A PDF statement or a photo is read on this phone too; names, IBANs, card and account numbers are removed here before the rest is sent to \(Brand.name)’s statement reader.")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
    }

    private func status(_ msg: String, spinner: Bool) -> some View {
        VStack(spacing: 14) {
            if spinner { ProgressView() }
            Text(msg).font(.jade(size: 15)).foregroundStyle(spinner ? Jade.ink2 : Jade.negative).multilineTextAlignment(.center)
            if !spinner { Button("Choose another file") { phase = .pick; picking = true }.font(.jade(size: 15, weight: .semibold)) }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var mapper: some View {
        List {
            Group {
                Section("Columns") {
                    columnPicker("Date", \.date)
                    columnPicker("Merchant", \.merchant)
                    columnPicker("Amount", \.amount)
                }
                if let p = preview {
                    Section {
                        ForEach(p.rows) { r in row(r) }
                    } header: {
                        Text(summary(p))
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
    }

    private func columnPicker(_ label: String, _ key: WritableKeyPath<StatementImport.Columns, Int>) -> some View {
        Picker(label, selection: Binding(get: { columns[keyPath: key] }, set: { columns[keyPath: key] = $0; refresh() })) {
            ForEach(Array((rows.first ?? []).enumerated()), id: \.offset) { i, h in Text(h.isEmpty ? "Column \(i + 1)" : h).tag(i) }
        }
    }

    private func row(_ r: StatementImport.Row) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { preview?.rows[r.id].included.toggle() } label: {
                Image(systemName: r.included ? "checkmark.circle.fill" : "circle").foregroundStyle(r.included ? Jade.accent : Jade.ink3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(r.included ? "Included" : "Not included")
            VStack(alignment: .leading, spacing: 3) {
                Text(r.merchant).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink).lineLimit(1)
                HStack(spacing: 6) {
                    Text(r.date).font(.jade(size: 12).monospacedDigit()).foregroundStyle(Jade.ink3)
                    if r.duplicate { Text("already in \(Brand.name)").font(.jade(size: 12)).foregroundStyle(Jade.warn) }
                    else if r.likelyIncome { Text("money in?").font(.jade(size: 12)).foregroundStyle(Jade.warn) }
                }
                Menu {
                    ForEach(db?.categoryKeys ?? Categories.builtIn, id: \.self) { k in
                        Button(Categories.label(k)) { preview?.rows[r.id].category = k }
                    }
                } label: {
                    Text(Categories.label(r.category)).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.accent)
                }
            }
            Spacer()
            Text("\(cur)\(JSNumber.toFixed(r.amount, 2))").font(.jade(size: 15, weight: .semibold).monospacedDigit()).foregroundStyle(Jade.ink)
        }
    }

    private func summary(_ p: StatementImport.Preview) -> String {
        var s = "\(p.newCount) new"
        if p.duplicateCount > 0 { s += " · \(p.duplicateCount) already in \(Brand.name)" }
        if p.unreadable > 0 { s += " · \(p.unreadable) unreadable skipped" }
        return s
    }

    // MARK: work

    private func refresh() { if let db { preview = StatementImport.preview(rows, columns: columns, existing: db) } }

    /// The web's `routeImportFiles`: any PDFs/images go together to the reader; otherwise
    /// the first CSV goes to the mapper.
    private func read(_ urls: [URL]) async {
        pending = urls
        let isSheet = { (u: URL) in ["csv", "xlsx"].contains(u.pathExtension.lowercased()) }
        let docs = urls.filter { !isSheet($0) }
        do {
            if docs.isEmpty, let sheet = urls.first {
                let data = try withAccess(sheet) { try Data(contentsOf: $0) }
                let parsed: [[String]]
                if sheet.pathExtension.lowercased() == "xlsx" {
                    parsed = (try? XLSX.rows(data)) ?? []
                } else {
                    guard let text = StatementImport.decode(data) else { throw CloudError.server("That file is not text this phone can read.") }
                    parsed = StatementImport.csv(text)
                }
                guard parsed.count >= 2 else { throw CloudError.server("That file has no rows to import.") }
                show(parsed, columns: StatementImport.guessColumns(parsed))
                return
            }
            guard bank.session != nil else { phase = .signIn; return }
            var texts: [String] = [], removed = 0
            let holder = db?.profileValues(["display_name"])["display_name"].flatMap { if case .string(let s) = $0 { s } else { nil } } ?? ""
            for (i, url) in docs.enumerated() {
                phase = .reading(docs.count > 1 ? "Reading file \(i + 1) of \(docs.count)…" : "Reading your statement…")
                let raw = try await withAccess(url) { try await Self.text(from: $0) }
                guard raw.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20 else { continue }
                // identifiers stripped HERE, one file at a time, before anything is packed or sent
                let r = StatementImport.redact(raw, holder: holder)
                removed += r.total; texts.append(r.text)
            }
            guard !texts.isEmpty else { throw CloudError.server("No readable text found in the selected files.") }
            phase = .reading("\(removed) identifier\(removed == 1 ? "" : "s") removed on this phone. Reading the transactions…")
            let parsed = try await StatementImport.parse(texts: texts, country: db?.profile?.country, client: bank.client)
            show(parsed, columns: .init(date: 0, merchant: 1, amount: 2))
        } catch CloudError.gate(let g) {
            phase = .failed(g.reason == "upgrade"
                ? "This month’s free AI statement import is used. A CSV from your bank stays free, always."
                : "The statement reader’s limit for this month is reached. A CSV from your bank stays free, always.")
        } catch CloudError.notSignedIn {
            phase = .signIn
        } catch {
            phase = .failed("Could not read that: \(BankRail.message(for: error))")
        }
    }

    private func show(_ parsed: [[String]], columns c: StatementImport.Columns) {
        rows = parsed; columns = c; refresh(); phase = .map
    }

    private func commit() {
        guard let p = preview, let fresh = try? DeviceStore.load() else { return }
        do {
            let (next, n) = try StatementImport.commit(p, into: fresh)
            try DeviceStore.save(next)
            onDone(n)
        } catch {
            phase = .failed("Nothing was imported: \(error.localizedDescription)")
        }
    }

    private func withAccess<T>(_ url: URL, _ body: (URL) async throws -> T) async rethrows -> T {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        return try await body(url)
    }
    private func withAccess<T>(_ url: URL, _ body: (URL) throws -> T) rethrows -> T {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        return try body(url)
    }

    // MARK: on-device text

    /// `extractFileText`: a PDF's own text, or OCR when it has almost none (a scan);
    /// an image is OCR'd. Nothing here touches the network.
    static func text(from url: URL) async throws -> String {
        if url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url: url) else { throw CloudError.server("That PDF could not be opened.") }
            let text = pdf.string ?? ""
            if text.filter({ !$0.isWhitespace }).count >= 80 { return text }
            var out = ""
            for i in 0..<min(pdf.pageCount, 10) {
                guard let page = pdf.page(at: i), let img = cgImage(page) else { continue }
                out += try ocr(img) + "\n"
            }
            return out
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            throw CloudError.server("That image could not be opened.")
        }
        return try ocr(img)
    }

    static func cgImage(_ page: PDFPage) -> CGImage? {
        let box = page.bounds(for: .mediaBox)
        let size = CGSize(width: box.width * 2, height: box.height * 2)
        #if canImport(UIKit)
        return page.thumbnail(of: size, for: .mediaBox).cgImage
        #else
        return page.thumbnail(of: size, for: .mediaBox).cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }

    /// Vision text recognition, rebuilt into lines top to bottom so a statement row stays one line.
    static func ocr(_ image: CGImage) throws -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = ["de-DE", "en-US"]
        try VNImageRequestHandler(cgImage: image).perform([req])
        let obs = (req.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
        var lines: [[VNRecognizedTextObservation]] = []
        for o in obs {
            if let last = lines.last?.first, abs(last.boundingBox.midY - o.boundingBox.midY) < o.boundingBox.height / 2 {
                lines[lines.count - 1].append(o)
            } else { lines.append([o]) }
        }
        return lines.map { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .compactMap { $0.topCandidates(1).first?.string }.joined(separator: "  ") }.joined(separator: "\n")
    }
}
