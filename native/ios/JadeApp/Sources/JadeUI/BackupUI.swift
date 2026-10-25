import SwiftUI
import JadeCore
#if canImport(UIKit)
import UIKit
#endif

/// A3 — Settings → Data → "Export a backup". The data lives only on this phone; this is
/// how it survives a lost one. The passphrase is asked twice, never stored, never sent.
struct BackupExportSheet: View {
    let onDone: () -> Void
    @State private var pass = ""
    @State private var again = ""
    @State private var error: String?
    @State private var sealing = false
    @State private var file: URL?

    var body: some View {
        Form {
            Section {
                SecureField("Passphrase", text: $pass).textContentType(.newPassword)
                SecureField("Passphrase again", text: $again).textContentType(.newPassword)
                if let error { Text(error).foregroundStyle(Jade.negative) }
            } footer: {
                Text("This passphrase is the only thing that can open the file. It is never stored, never sent anywhere, and cannot be recovered — if you lose it the backup is gone. Use something long.")
            }
            Section {
                Button {
                    if let p = Backup.passphraseProblem(pass, confirm: again) { error = p; return }
                    error = nil; sealing = true
                    let passphrase = pass
                    Task {
                        // 600,000 PBKDF2 rounds: off the main thread, or the sheet freezes for a second
                        let url = await Task.detached { () -> URL? in
                            guard let db = (try? DeviceStore.load()) ?? nil, let data = try? Backup.portable(db, passphrase: passphrase) else { return nil }
                            return ShareFile.write(data, name: Backup.fileName(.portable))
                        }.value
                        sealing = false
                        if let url { file = url } else { error = String(localized: "Could not seal the backup. Nothing was saved.") }
                    }
                } label: {
                    HStack { Text("Export"); if sealing { Spacer(); ProgressView() } }
                }
                .disabled(sealing)
            } footer: {
                Text("It opens on a new phone, or in any build of \(Brand.name), with this passphrase.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Jade.bg)
        .navigationTitle("Portable backup")
        .inlineTitle()
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDone) } }
        .sheet(item: Binding(get: { file.map(ShareFile.init) }, set: { if $0 == nil { file = nil; onDone() } })) { f in
            ShareSheet(url: f.url)
        }
    }
}

/// A file handed to the share sheet (Save to Files, AirDrop, Mail…). Written to the
/// temporary directory and gone with it; the app keeps no copy.
struct ShareFile: Identifiable {
    let url: URL
    var id: String { url.path }

    static func write(_ data: Data, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        return (try? data.write(to: url, options: [.atomic, .completeFileProtection])) != nil ? url : nil
    }
}

struct ShareSheet: View {
    let url: URL
    var body: some View {
        #if canImport(UIKit)
        ActivityView(items: [url]).ignoresSafeArea()
        #else
        Text(url.path)
        #endif
    }
}

#if canImport(UIKit)
private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
#endif
