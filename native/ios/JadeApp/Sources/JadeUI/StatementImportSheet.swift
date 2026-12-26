import SwiftUI
import UniformTypeIdentifiers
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
    /// The door's own name when opened from "Add a card statement" (Design 12-26)
    var title: String? = nil
    let onDone: (Int) -> Void
    let onCancel: () -> Void

    enum Phase: Equatable { case pick, reading(String), signIn, map, failed(String) }
    @State private var phase = Phase.pick
    @State private var picking = false
    @State private var pending: [URL] = []
    /// One per CSV/XLSX read, each with its own mapping; the preview is all of them together.
    /// The statement reader's rows come as one source whose signs are known; a CSV's are inferred.
    struct Src { var name: String; var s: StatementImport.Source }
    @State private var sources: [Src] = []
    @State private var sel = 0
    /// CSV/XLSX files chosen together with a PDF or photo: not read in the same go, and said so.
    @State private var leftOut = 0
    @State private var preview: StatementImport.Preview?
    @State private var db: JadeDB?
    /// D-legal-5: Allow / Not now before a PDF or photo's text leaves the phone.
    @StateObject private var consent = ConsentAsker()

    private var cur: String { AskContext.currencySymbol(db?.profile?.currency) }

    var body: some View {
        Group {
            switch phase {
            case .pick: pick
            case .reading(let msg): status(msg, spinner: true)
            case .signIn:
                SignInForm(footer: String(localized: "Reading a PDF or photo uses \(Brand.name)’s statement reader. \(Brand.name) removes names, IBANs, card and account numbers on this phone first, wherever it finds them, and asks you before anything is sent.")) { e, p in
                    do { bank.session = try await bank.client.signIn(email: e.trimmingCharacters(in: .whitespaces), password: p); await read(pending) }
                    catch { phase = .failed(BankRail.message(for: error)) }
                }
            case .map: mapper
            case .failed(let msg): status(msg, spinner: false)
            }
        }
        .background(Jade.bg)
        .aiConsent(consent)
        .navigationTitle(title ?? String(localized: "Statement", comment: "importer title; short, it shares the bar with the import button"))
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
                    .tint(Jade.accent)
                } footer: {
                    Text("A CSV or Excel file from your bank is read on this phone and never leaves it, and it is free, always. A PDF statement or a photo is read on this phone too; names, IBANs, card and account numbers are removed here before the rest is sent to \(Brand.name)’s statement reader.")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
    }

    private func status(_ msg: String, spinner: Bool) -> some View {
        // Design 12-26: a long message wraps in full at the largest text, the button still reachable (it scrolls)
        ScrollView {
            VStack(spacing: 14) {
                if spinner { ProgressView() }
                Text(msg).font(.jade(size: 15)).foregroundStyle(spinner ? Jade.ink2 : Jade.negative).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !spinner { Button("Choose another file") { phase = .pick; picking = true }.font(.jade(size: 15, weight: .semibold)).tint(Jade.accent) }
            }
            .padding(24).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
    }

    private var mapper: some View {
        List {
            Group {
                Section {
                    if sources.count > 1 {
                        Picker("File", selection: $sel) { ForEach(sources.indices, id: \.self) { Text(sources[$0].name).tag($0) } }
                    }
                    columnPicker(String(localized: "Date"), \.date)
                    columnPicker(String(localized: "Merchant"), \.merchant)
                    optionalPicker(String(localized: "Amount"), \.amount)
                    optionalPicker(String(localized: "Money out"), \.moneyOut)
                    optionalPicker(String(localized: "Money in"), \.moneyIn)
                    optionalPicker(String(localized: "Category"), \.category)
                } header: { Text("Columns") } footer: {
                    let c = cols
                    if c.amount == nil && c.moneyOut == nil && c.moneyIn == nil { Text("Set Amount, or Money out and Money in.") }
                    else if c.detected { Text("Matched from the file’s column names.") }
                }
                if leftOut > 0 {
                    Section { Text(leftOut == 1 ? String(localized: "Spreadsheets are read separately. Add the spreadsheet file on its own.")
                                                 : String(localized: "Spreadsheets are read separately. Add \(leftOut) spreadsheet files on their own.")).font(.jade(size: 13)).foregroundStyle(Jade.warn) }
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

    private var cols: StatementImport.Columns { sources.indices.contains(sel) ? sources[sel].s.columns : .init(date: 0, merchant: 1, amount: 2) }
    private var names: [String] { sources.indices.contains(sel) ? sources[sel].s.rows[min(max(cols.header, 0), sources[sel].s.rows.count - 1)] : [] }

    private func columnPicker(_ label: String, _ key: WritableKeyPath<StatementImport.Columns, Int>) -> some View {
        Picker(label, selection: Binding(get: { cols[keyPath: key] }, set: { sources[sel].s.columns[keyPath: key] = $0; refresh() })) {
            ForEach(Array(names.enumerated()), id: \.offset) { i, h in Text(h.isEmpty ? String(localized: "Column \(i + 1)") : h).tag(i) }
        }
        .modifier(WidePicker())
    }

    /// The same with a "None" choice, for a column the file may not have.
    private func optionalPicker(_ label: String, _ key: WritableKeyPath<StatementImport.Columns, Int?>) -> some View {
        Picker(label, selection: Binding(get: { cols[keyPath: key] ?? -1 }, set: { v in
            sources[sel].s.columns[keyPath: key] = v < 0 ? nil : v
            // one way to read the sign: Amount, or Money out / Money in
            if v >= 0 {
                if key == \.amount { sources[sel].s.columns.moneyOut = nil; sources[sel].s.columns.moneyIn = nil }
                else if key == \.moneyOut || key == \.moneyIn { sources[sel].s.columns.amount = nil; sources[sel].s.columns.sign = nil }
            }
            refresh() })) {
            Text("None").tag(-1)
            ForEach(Array(names.enumerated()), id: \.offset) { i, h in Text(h.isEmpty ? String(localized: "Column \(i + 1)") : h).tag(i) }
        }
        .modifier(WidePicker())
    }

    private func row(_ r: StatementImport.Row) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { preview?.rows[r.id].included.toggle() } label: {
                Image(systemName: r.included ? "checkmark.circle.fill" : "circle").foregroundStyle(r.included ? Jade.accent : Jade.ink3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(r.included ? String(localized: "Included") : String(localized: "Not included"))
            VStack(alignment: .leading, spacing: 3) {
                Text(r.merchant).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink).lineLimit(1)
                HStack(spacing: 6) {
                    Text(DayText.short(r.date)).font(.jade(size: 12).monospacedDigit()).foregroundStyle(Jade.ink3)
                    if r.duplicate { Text(r.repeatInFile ? String(localized: "Already in this import") : String(localized: "already in \(Brand.name)")).font(.jade(size: 12)).foregroundStyle(Jade.warn) }
                }
                if let k = r.credit {
                    HStack(spacing: 10) {
                        // what this money in IS — a guess the user can overrule, remembered for the sender
                        Menu {
                            ForEach(CreditKind.choices, id: \.self) { kind in
                                Button(kind.label) { setKind(r, kind) }
                            }
                        } label: {
                            Text(k.label + (r.creditSure ? "" : "?")).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.positive)
                        }
                        .accessibilityLabel("Money in: \(k.label)\(r.creditSure ? "" : ", a guess")")
                        if k.isMoneyBack { categoryMenu(r, prefix: "against ") }
                    }
                } else { Menu {
                    ForEach(db?.pickerKeys ?? Categories.builtIn, id: \.self) { k in
                        Button(Categories.label(k)) { preview?.rows[r.id].category = k }
                    }
                } label: {
                    Text(Categories.label(r.category)).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.accent)
                } }
            }
            Spacer()
            Text("\(r.isCredit ? "+" : "")\(cur)\(Money.num(r.amount, 2))").font(.jade(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(r.isCredit ? Jade.positive : Jade.ink)
        }
    }

    private func categoryMenu(_ r: StatementImport.Row, prefix: String) -> some View {
        Menu {
            ForEach(db?.pickerKeys ?? Categories.builtIn, id: \.self) { k in
                Button(Categories.label(k)) { preview?.rows[r.id].category = k }
            }
        } label: {
            Text(prefix + Categories.label(r.category.isEmpty ? "other" : r.category)).font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.accent)
        }
    }

    /// The user's call on a credit: refiled, and remembered for this sender at import.
    private func setKind(_ r: StatementImport.Row, _ kind: CreditKind) {
        guard var row = preview?.rows[r.id] else { return }
        row.credit = kind; row.creditSure = true; row.creditByUser = true
        if kind.isMoneyBack, let db {
            row.category = Credits.category(for: kind, name: r.merchant, amount: r.amount, date: r.date, db: db)
        }
        preview?.rows[r.id] = row
    }

    private func summary(_ p: StatementImport.Preview) -> String {
        var s = String(localized: "\(p.newCount) new")
        if p.creditCount > 0 { s += String(localized: " (\(p.creditCount) money in)") }
        if p.duplicateCount > p.repeatCount { s += String(localized: " · \(p.duplicateCount - p.repeatCount) already in \(Brand.name)") }
        if p.repeatCount > 0 { s += String(localized: " · \(p.repeatCount) repeated") }
        if p.skipped > 0 { s += String(localized: " · \(p.skipped) reverted or declined skipped") }
        if p.unreadable > 0 { s += String(localized: " · \(p.unreadable) unreadable skipped") }
        return s
    }

    // MARK: work

    private func refresh() { if let db { preview = StatementImport.preview(sources.map(\.s), existing: db) } }

    /// The web's `routeImportFiles`: any PDFs/images go together to the reader; otherwise
    /// every CSV/XLSX is read, each with its own mapping, into one preview. A PDF or photo in the
    /// selection keeps today's rule: the documents alone go to the reader and any sheets chosen
    /// with them are left out.
    private func read(_ urls: [URL]) async {
        pending = urls; sources = []; sel = 0; leftOut = 0   // a new selection: nothing carried over, signs included
        let isSheet = { (u: URL) in ["csv", "xlsx"].contains(u.pathExtension.lowercased()) }
        let docs = urls.filter { !isSheet($0) }
        leftOut = docs.isEmpty ? 0 : urls.count - docs.count
        do {
            if docs.isEmpty, !urls.isEmpty {
                var srcs: [Src] = []
                for sheet in urls {
                    let data = try withAccess(sheet) { try Data(contentsOf: $0) }
                    let parsed: [[String]]
                    if sheet.pathExtension.lowercased() == "xlsx" {
                        // D9: a damaged or huge Excel file is refused with a next step, never a crash
                        guard let rows = try? XLSX.rows(data) else {
                            phase = .failed(String(localized: "This Excel file could not be read. It may be damaged or too large. Nothing was saved. Download it again, or export it as CSV and import that."))
                            return
                        }
                        parsed = rows
                    } else {
                        guard let text = StatementImport.decode(data) else { throw CloudError.server(String(localized: "That file is not text this phone can read.")) }
                        parsed = StatementImport.csv(text)
                    }
                    guard parsed.count >= 2 else { throw CloudError.server(String(localized: "That file has no rows to import.")) }
                    // D9 / broker C5: checked before anything is shown, so a broker file can never become payments
                    if StatementImport.isBrokerFile(parsed) {
                        phase = .failed(String(localized: "This looks like a file from your broker. The statement import reads bank and card statements, so nothing was saved."))
                        return
                    }
                    srcs.append(Src(name: sheet.lastPathComponent, s: .init(rows: parsed, columns: StatementImport.detect(parsed))))
                }
                show(srcs)
                return
            }
            guard bank.session != nil else { phase = .signIn; return }
            guard await consent.ensure(.stmt) else { phase = .failed(AiConsent.Path.stmt.notNow); return }   // S3: the CSV way stays
            var texts: [String] = [], removed = 0
            let holder = db?.profileValues(["display_name"])["display_name"].flatMap { if case .string(let s) = $0 { s } else { nil } } ?? ""
            for (i, url) in docs.enumerated() {
                phase = .reading(docs.count > 1 ? String(localized: "Reading file \(i + 1) of \(docs.count)…") : String(localized: "Reading your statement…"))
                let raw = try await withAccess(url) { try await OnDeviceText.text(from: $0) }
                guard raw.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20 else { continue }
                // identifiers stripped HERE, one file at a time, before anything is packed or sent
                let r = StatementImport.redact(raw, holder: holder)
                removed += r.total; texts.append(r.text)
            }
            guard !texts.isEmpty else { throw CloudError.server(String(localized: "No readable text found in the selected files.")) }
            phase = .reading(removed == 1 ? String(localized: "1 identifier removed on this phone. Reading the transactions…")
                                          : String(localized: "\(removed) identifiers removed on this phone. Reading the transactions…"))
            let parsed = try await StatementImport.parse(texts: texts, country: db?.profile?.country, client: bank.client, db: db)
            show([Src(name: "", s: .init(rows: parsed, columns: .init(date: 0, merchant: 1, amount: 2), signsKnown: true))])
        } catch CloudError.gate(let g) {
            phase = .failed(g.reason == "upgrade"
                ? String(localized: "This month’s free AI statement import is used. A CSV from your bank stays free, always.")
                : String(localized: "The statement reader’s limit for this month is reached. A CSV from your bank stays free, always."))
        } catch CloudError.notSignedIn {
            phase = .signIn
        } catch CloudError.consent {
            phase = .failed(AiConsent.Path.stmt.notNow)
        } catch {
            phase = .failed(String(localized: "Could not read that: \(BankRail.message(for: error))"))
        }
    }

    private func show(_ srcs: [Src]) {
        sources = srcs; sel = 0; refresh(); phase = .map
    }

    private func commit() {
        guard let p = preview, let fresh = try? DeviceStore.load() else { return }
        do {
            let (next, n) = try StatementImport.commit(p, into: fresh)
            try DeviceStore.save(next)
            onDone(n)
        } catch {
            phase = .failed(String(localized: "Nothing was imported: \(error.localizedDescription)"))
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
}

/// M8: at the largest text sizes a menu picker cuts the column name mid-word ("Buch…atum"); a list page shows it whole.
private struct WidePicker: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        #if os(iOS)
        if typeSize.isAccessibilitySize { content.pickerStyle(.navigationLink) } else { content }
        #else
        content
        #endif
    }
}
