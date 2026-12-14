import SwiftUI
import AuthenticationServices
import JadeCore

/// Flow 02 · connecting a bank, as one sheet: trust (first bank only) →
/// sign in (if needed) → pick the bank → the bank's own consent pages →
/// back here to finalize and import.
struct ConnectBankFlow: View {
    @Bindable var model: BankModel
    /// The trust screen's escape: import a statement instead, nothing connects.
    var onImport: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        Group {
            switch model.step {
            case .trust: TrustStep(onContinue: model.afterTrust, onImport: onImport, onClose: onClose)
            case .signIn: SignInStep(model: model)
            case .pick: if model.renewing != nil { RenewStep(model: model) } else { PickBankStep(model: model) }
            case .working(let what): Working(text: what)
            case .done(let what): Outcome(ok: true, text: what, action: (String(localized: "Done"), onClose))
            case .failed(let why): Outcome(ok: false, text: why, action: (String(localized: "Try again"), { model.begin(renewing: model.renewing) }))
            }
        }
        .background(Jade.bg)
        .navigationTitle("Connect a bank")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Close", action: onClose) }
        }
        .interactiveDismissDisabled(model.step.isWorking)
    }
}

extension BankModel.Step {
    var isWorking: Bool { if case .working = self { return true } else { return false } }
}

// MARK: - Trust (G4)

private struct TrustStep: View {
    let onContinue: () -> Void
    let onImport: (() -> Void)?
    let onClose: () -> Void
    @State private var how = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Your transactions stay on this phone. \(Brand.name) has no copy of them.")
                    .font(.jade(size: 20, weight: .bold)).foregroundStyle(Jade.ink)
                VStack(alignment: .leading, spacing: 12) {
                    Fact(icon: "eye", String(localized: "Read-only. \(Brand.name) cannot move money, and never sees your bank login."))
                    Fact(icon: "checkmark.shield", String(localized: "The connection runs through Enable Banking, licensed under PSD2 in the EU."))
                    Fact(icon: "calendar", String(localized: "Banks grant access 90 days at a time. \(Brand.name) reminds you before it runs out — renewing takes about a minute."))
                    Fact(icon: "xmark.circle", String(localized: "You can disconnect at any time, here or at your bank."))
                }
                PrimaryButton(String(localized: "Continue to your bank"), action: onContinue)
                // The sceptic's door: privacy-motivated people tap it, and they are this product's users
                Button { how = true } label: { Label("How can the data stay on my phone?", systemImage: "info.circle") }
                    .font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                    .frame(maxWidth: .infinity)
                if let onImport {
                    Button("Import a statement instead — free, and nothing connects.", action: onImport)
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                Button("Not now", action: onClose)
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink3)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .sheet(isPresented: $how) { TrustHowSheet { how = false } }
    }

    private struct Fact: View {
        let icon: String; let text: String
        init(icon: String, _ text: String) { self.icon = icon; self.text = text }
        var body: some View {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon).font(.jade(size: 15)).foregroundStyle(Jade.accent).frame(width: 20)
                Text(text).font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            }
        }
    }
}

/// `trustHowSheet`: four plain paragraphs, and Back returns to the trust screen, never a blank one.
private struct TrustHowSheet: View {
    let onBack: () -> Void
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach([
                        String(localized: "Your transactions are encrypted and stored on this device. The key lives in the device keychain — \(Brand.name) cannot read them, and neither could anyone with access to our servers."),
                        String(localized: "The server holds a login and a subscription tier. Nothing financial. There is no copy of your transactions anywhere but this phone."),
                        String(localized: "During a sync a request goes to your bank through Enable Banking, the licensed provider, and the response comes straight back to this device."),
                        String(localized: "The trade-off is real, so here it is plainly: if you lose this phone and have no backup, the data is gone. \(Brand.name) can export an encrypted backup file — keep one somewhere safe."),
                    ], id: \.self) { Text($0).font(.jade(size: 14)).foregroundStyle(Jade.ink2).lineSpacing(3) }
                }
                .padding(20)
            }
            .background(Jade.bg)
            .navigationTitle("How the data stays here")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back", action: onBack) } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Sign in

private struct SignInStep: View {
    let model: BankModel
    var body: some View {
        SignInForm(footer: String(localized: "The bank connection runs through your \(Brand.name) account, so the consent can be renewed. Your transactions still stay on this phone.")) { email, password in
            await model.signIn(email: email, password: password)
        }
    }
}

/// Email + password against Supabase Auth. Shared by the bank rail and Ask:
/// both run through the one Jade account, and only the footer says why.
struct SignInForm: View {
    let footer: String
    let onSubmit: (String, String) async -> Void
    @State private var email = ""
    @State private var password = ""

    var body: some View {
        Form {
            Group {
                Section {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        #if os(iOS)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                } footer: {
                    Text(footer)
                }
                Section {
                    Button("Sign in") { Task { await onSubmit(email, password) } }
                        .disabled(email.isEmpty || password.isEmpty)
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
    }
}

// MARK: - Reconnect: straight to the bank being renewed

private struct RenewStep: View {
    @Bindable var model: BankModel
    @Environment(\.webAuthenticationSession) private var auth

    var body: some View {
        Working(text: String(localized: "Opening \(model.renewing?.bank ?? "")…"))
            .task { await model.renew(auth: auth) }
    }
}

// MARK: - Pick the bank

private struct PickBankStep: View {
    @Bindable var model: BankModel
    @Environment(\.webAuthenticationSession) private var auth

    var body: some View {
        List {
            Group {
                Section {
                    Picker("Country", selection: $model.country) {
                        ForEach(BankRail.countries, id: \.code) { Text($0.name).tag($0.code) }
                    }
                    Picker("Import history", selection: $model.historyDays) {
                        ForEach(BankSync.historyOptions, id: \.days) { Text($0.label).tag($0.days) }
                    }
                } footer: {
                    Text("Banks only let apps reach back this far in the first hour after you approve, so choose before connecting. If your bank offers less, \(Brand.name) imports what it allows.")
                }
                Section {
                    if model.loadingBanks {
                        HStack { ProgressView(); Text("Loading banks…").foregroundStyle(Jade.ink3) }
                    } else if let err = model.listError {
                        Text(err).foregroundStyle(Jade.negative)
                        Button("Try again") { Task { await model.loadBanks() } }
                    } else if model.filtered.isEmpty {
                        Text("No banks match.").foregroundStyle(Jade.ink3)
                    } else {
                        ForEach(model.filtered, id: \.name) { bank in
                            Button { Task { await model.connect(bank, auth: auth) } } label: {
                                HStack(spacing: 10) {
                                    BankLogo(url: bank.logo)
                                    Text(bank.name).foregroundStyle(Jade.ink)
                                }
                            }
                        }
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .searchable(text: $model.query, prompt: String(localized: "Your bank"))
        .task(id: model.country) { await model.loadBanks() }
    }
}

private struct BankLogo: View {
    let url: String?
    var body: some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            Image(systemName: "building.columns").foregroundStyle(Jade.ink3)
        }
        .frame(width: 22, height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Shared pieces

private struct Working: View {
    let text: String
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(text).multilineTextAlignment(.center)
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Outcome: View {
    let ok: Bool
    let text: String
    let action: (String, () -> Void)
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle")
                .font(.jade(size: 34)).foregroundStyle(ok ? Jade.positive : Jade.warn)
            Text(text).multilineTextAlignment(.center)
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            PrimaryButton(action.0, action: action.1)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PrimaryButton: View {
    let title: String; let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.jade(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Jade.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Jade.onAccent)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Settings section

/// The connected banks, in Settings: what is linked, when it last synced,
/// how long the consent has left, and the three things you can do about it.
struct BankConnectionsSection: View {
    let model: BankModel
    let onAdd: () -> Void
    @State private var removing: BankConnection?

    var body: some View {
        Section {
            ForEach(model.connections, id: \.id) { c in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(c.bankName ?? String(localized: "Bank")).font(.jade(size: 15, weight: .semibold))
                        if let iban = c.ibanMasked { Text(iban).font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
                    }
                    Text(Self.status(c)).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                }
                .swipeActions {
                    Button("Disconnect", role: .destructive) { removing = c }
                }
            }
            if !model.connections.isEmpty {
                Button {
                    Task { await model.sync() }
                } label: {
                    HStack { Text(model.syncing ? String(localized: "Syncing…") : String(localized: "Sync now")); if model.syncing { Spacer(); ProgressView() } }
                }
                .disabled(model.syncing || model.session == nil)
            }
            Button(model.connections.isEmpty ? String(localized: "Connect a bank") : String(localized: "Add another bank"), action: onAdd)
        } header: {
            Text("Banks")
        } footer: {
            if let note = model.note { Text(note) }
            else if !model.connections.isEmpty, model.session == nil {
                Text("Sign in again to sync. The connections and everything imported are still here.")
            }
        }
        .confirmationDialog("Disconnect \(removing?.bankName ?? "this bank")?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) {
                if let id = removing?.id { Task { await model.disconnect(id) } }
                removing = nil
            }
        } message: {
            Text("Already-imported transactions stay.")
        }
    }

    static func status(_ c: BankConnection) -> String {
        var parts: [String] = []
        if let s = c.lastSynced { parts.append("synced \(s.prefix(10))") } else { parts.append(String(localized: "never synced")) }
        if let v = c.validUntil, let until = CalendarDay(iso: String(v.prefix(10))) {
            let days = until.serial - CalendarDay.today().serial
            parts.append(days > 0 ? String(localized: "consent \(days)d left") : String(localized: "consent expired"))
        }
        return parts.joined(separator: " · ")
    }

}
