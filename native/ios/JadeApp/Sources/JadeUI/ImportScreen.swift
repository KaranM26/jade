import SwiftUI
import JadeCore
import JadeStore
import UniformTypeIdentifiers

/// First launch, the way back in after "remove my data", and the way to make a
/// stale number current again.
///
/// It has one job and states one awkward fact: the ordinary backup from the web
/// build **cannot** be opened here. That file is sealed with a secret that never
/// leaves the machine that made it, which is a deliberate property and not a bug
/// — so the screen names the export that does work rather than letting someone
/// try the wrong file three times and conclude the app is broken.
public struct ImportScreen: View {
    public enum Phase: Equatable { case idle, needsPassphrase, opening, failed(String) }

    /// Why this screen is open. It changes what is true on it: on a first run
    /// there is nothing to lose, and when data is already here the import
    /// REPLACES it. Saying so is not a nicety — `adopt` overwrites the store.
    public enum Origin { case firstRun, replacing }

    @Binding var phase: Phase
    let origin: Origin
    let onPick: (URL) -> Void

    public init(phase: Binding<Phase>, origin: Origin = .firstRun, onPick: @escaping (URL) -> Void) {
        _phase = phase; self.origin = origin; self.onPick = onPick
    }

    @State private var picking = false

    var heading: String { origin == .firstRun ? String(localized: "Bring your data over") : String(localized: "Import a newer backup") }

    var blurb: String {
        origin == .firstRun
        ? String(localized: "\(Brand.name) keeps everything on the device that holds it, so nothing syncs across on its own. Export a portable backup from the app you use now, then open it here.")
        : String(localized: "Nothing syncs on its own, so a fresher number has to be carried over. Export a portable backup from the app you use now, then open it here.")
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(heading)
                        .font(.jade(size: 22, weight: .bold))
                        .foregroundStyle(Jade.ink)
                    Text(blurb)
                        .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
                }

                Steps()

                Button { picking = true } label: {
                    Text("Choose a backup file")
                        .font(.jade(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Jade.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Jade.onAccent)
                }
                .buttonStyle(.plain)
                .disabled(phase == .opening)

                if case .failed(let why) = phase {
                    Text(why)
                        .font(.jade(size: 13)).foregroundStyle(Jade.negative)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if phase == .opening {
                    HStack(spacing: 8) {
                        ProgressView()
                        // Measured at ~80ms for 600,000 rounds, so this is
                        // usually a flash. No claim about it being slow: it is not.
                        Text("Opening…")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                    }
                }

                if origin == .replacing {
                    Text("The data already on this device is replaced by whatever this file holds — the two are not merged. If this phone has the only copy of something, export it before you continue.")
                        .font(.jade(size: 12.5)).foregroundStyle(Jade.warn)
                }

                Text("Your passphrase is never stored and never leaves this device. Once the file is open, \(Brand.name) re-seals the data under a key held in this phone's Keychain, and you will not be asked for the passphrase again.")
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            .padding(20)
        }
        .background(Jade.bg)
        // On a first run the screen's own headline is the title; a navigation
        // bar saying "Import" above it is the same word twice and a bar with
        // nothing in it. When this is a sheet the bar carries Cancel, so it stays.
        .navigationTitle(origin == .replacing ? String(localized: "Import") : "")
        .inlineTitle()
        .hideNavigationBar(origin == .firstRun)
        .fileImporter(isPresented: $picking,
                      allowedContentTypes: [.json, .data],
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { onPick(url) }
        }
    }
}

private struct Steps: View {
    let steps = [
        // Research §6 item 9: start from the old phone. The buttons differ ("Save a backup…" on
        // iOS, "Export a backup" on Android), so the step names neither.
        String(localized: "On your old phone, open \(Brand.name) → Settings and save a backup with a passphrase."),
        String(localized: "Save the file somewhere this phone can reach it — Files, iCloud Drive, AirDrop."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)")
                        .font(.jade(size: 12, weight: .bold)).monospacedDigit()
                        .foregroundStyle(Jade.onAccent)
                        .frame(width: 20, height: 20)
                        .background(Jade.accent, in: Circle())
                    Text(s).font(.jade(size: 13.5)).foregroundStyle(Jade.ink2)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle").font(.jade(size: 12)).foregroundStyle(Jade.warn)
                Text("Only a backup saved with a passphrase opens here. A plain \"Encrypted backup\" from the web stays tied to the device that made it.")
                    .font(.jade(size: 12.5)).foregroundStyle(Jade.ink2)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// Asked once, for one file, and then forgotten.
public struct PassphraseSheet: View {
    @Binding var passphrase: String
    let error: String?
    let onOpen: () -> Void
    let onCancel: () -> Void

    public init(passphrase: Binding<String>, error: String?,
                onOpen: @escaping () -> Void, onCancel: @escaping () -> Void) {
        _passphrase = passphrase; self.error = error; self.onOpen = onOpen; self.onCancel = onCancel
    }

    public var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("The passphrase you sealed this backup with.")
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
                SecureField("Passphrase", text: $passphrase)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.go)
                    .onSubmit(onOpen)
                if let error {
                    Text(error).font(.jade(size: 13)).foregroundStyle(Jade.negative)
                }
                Spacer()
            }
            .padding(20)
            .background(Jade.bg)
            .navigationTitle("Passphrase")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Open", action: onOpen).disabled(passphrase.isEmpty)
                }
            }
        }
    }
}

/// Pick a file, ask for the passphrase, open it, adopt it — the whole import as
/// one view that owns its own state.
///
/// It is a view rather than logic in the root for one reason: this flow is
/// reached from three places (first run, Settings → Replace, and the stale
/// banner's "Import again"), and when the state lived in the root only the
/// first of them could actually present the passphrase sheet.
public struct ImportFlow: View {
    let origin: ImportScreen.Origin
    let onImported: (OverviewModel) -> Void
    /// Nil on a first run: there is no screen behind this one to go back to.
    let onCancel: (() -> Void)?

    public init(origin: ImportScreen.Origin = .firstRun,
                onCancel: (() -> Void)? = nil,
                onImported: @escaping (OverviewModel) -> Void) {
        self.origin = origin; self.onCancel = onCancel; self.onImported = onImported
    }

    @State private var phase: ImportScreen.Phase = .idle
    @State private var pendingFile: Data?
    @State private var passphrase = ""
    @State private var passError: String?

    public var body: some View {
        ImportScreen(phase: $phase, origin: origin, onPick: pick)
            .toolbar {
                if let onCancel {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                }
            }
            .sheet(isPresented: Binding(get: { phase == .needsPassphrase },
                                        set: { if !$0 { discardPending() } })) {
                PassphraseSheet(passphrase: $passphrase, error: passError,
                                onOpen: openPending, onCancel: discardPending)
            }
    }

    func pick(_ url: URL) {
        // A file handed over by the document picker lives outside the sandbox;
        // without this the read fails with a permission error that looks like a
        // corrupt file.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            phase = .failed(String(localized: "That file could not be read.")); return
        }
        pendingFile = data
        passphrase = ""; passError = nil
        phase = .needsPassphrase
    }

    func openPending() {
        guard let data = pendingFile else { return }
        let pass = passphrase
        phase = .opening
        // 600,000 PBKDF2 rounds is slow by design; doing it on the main actor
        // would freeze the sheet mid-typing.
        Task.detached {
            do {
                let db = try DeviceStore.adopt(portableFile: data, passphrase: pass)
                guard let model = OverviewModel(db: db) else {
                    await finish(.failure(String(localized: "That backup has no profile in it.")))
                    return
                }
                await finish(.success(model))
            } catch {
                await finish(.failure(Self.explain(error)))
            }
        }
    }

    enum ImportResult { case success(OverviewModel), failure(String) }

    @MainActor func finish(_ r: ImportResult) {
        switch r {
        case .success(let model):
            pendingFile = nil; passphrase = ""; passError = nil
            phase = .idle
            onImported(model)
        case .failure(let why):
            // Stay on the sheet: the overwhelmingly likely cause is a typo, and
            // dropping the user back to the file picker to choose the same file
            // again is a punishment for it.
            passError = why
            phase = .needsPassphrase
        }
    }

    /// Backing out of the passphrase sheet drops the file bytes with it. Holding
    /// someone's decrypted-in-a-moment backup in memory after they cancelled is
    /// not something to do casually.
    func discardPending() {
        pendingFile = nil; passphrase = ""; passError = nil
        phase = .idle
    }

    /// Turns a decrypt failure into the sentence that is actually true.
    ///
    /// Switched on the real error type rather than matched on its description —
    /// a string match here would keep compiling and quietly stop working the day
    /// a case is renamed.
    static func explain(_ error: Error) -> String {
        switch error as? JadeStore.StoreError {
        case .decryptionFailed:
            // AES-GCM fails closed, so a wrong passphrase and a damaged file are
            // indistinguishable from here. Say that, rather than picking one and
            // sending someone to look for a problem they do not have.
            return String(localized: "That did not open the file. Either the passphrase is wrong, or the file is damaged — they look the same from here.")
        case .malformedEnvelope:
            return String(localized: "That is not a \(Brand.name) backup file. The one you want is Settings → Backup → Portable backup.")
        case .unsupportedVersion(let v):
            return String(localized: "That backup is version \(v), which this app does not understand yet.")
        case .keyDerivationFailed:
            return String(localized: "The key could not be derived on this device.")
        case .none:
            if error is DecodingError {
                return String(localized: "The file opened, but the data inside it is not a \(Brand.name) store.")
            }
            return String(localized: "The file could not be opened.")
        }
    }
}

extension View {
    /// `navigationBarTitleDisplayMode` does not exist on macOS, and JadeUI has to
    /// keep COMPILING there — not to run, but so `swift test` builds the package
    /// on the Mac without a simulator. One helper beats a guard at each call site.
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Same reason as `inlineTitle`: `ToolbarPlacement.navigationBar` is iOS-only.
    @ViewBuilder func hideNavigationBar(_ hidden: Bool) -> some View {
        #if os(iOS)
        self.toolbar(hidden ? .hidden : .visible, for: .navigationBar)
        #else
        self
        #endif
    }
}
