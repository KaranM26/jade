import SwiftUI
import AuthenticationServices
import JadeCore

/// A6 — Settings → Account (`pageAccount`, plus index.html's sign-up). An account is only the
/// key to the bank connection and Ask: signing out leaves every number on this phone.
struct AccountSection: View {
    @Bindable var bank: BankModel
    @State private var mode: AccountAuthSheet.Mode?

    var body: some View {
        Section {
            if let email = bank.session?.email {
                LabeledContent("Signed in", value: email)
                Button("Sign out", role: .destructive) { Task { await bank.signOut() } }
            } else {
                Button("Sign in") { mode = .signIn }
                Button("Create an account") { mode = .signUp }
            }
        } header: {
            Text("Account")
        } footer: {
            Text(bank.session == nil
                 ? String(localized: "An account is only needed to connect a bank and to ask \(Brand.name). Your money data stays on this phone either way.")
                 : String(localized: "Signing out keeps everything on this phone. Bank sync and Ask wait until you sign in again."))
        }
        .sheet(item: $mode) { m in AccountAuthSheet(bank: bank, mode: m) { mode = nil } }
    }
}

struct AccountAuthSheet: View {
    enum Mode: String, Identifiable { case signIn, signUp; var id: String { rawValue } }
    let bank: BankModel
    @State var mode: Mode
    let onDone: () -> Void
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var note: String?
    @Environment(\.webAuthenticationSession) private var auth

    init(bank: BankModel, mode: Mode, onDone: @escaping () -> Void) {
        self.bank = bank; self._mode = State(initialValue: mode); self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    // index.html's Google button; one tap signs in or creates the account, either way.
                    // Its Apple button is NOT offered: the Apple provider is off in Supabase Auth
                    // ("provider is not enabled", checked 2026-10-25) and needs an Apple Services ID,
                    // i.e. paid enrolment. `.apple` is wired; add the button when the provider is on.
                    Section {
                        Button { Task { await oauth(.google) } } label: { Label("Continue with Google", systemImage: "globe") }
                    } footer: { Text("Or use your email:") }
                    .disabled(busy)
                    Section {
                        if mode == .signUp { TextField("Display name", text: $name).textContentType(.name) }
                        TextField("Email", text: $email)
                            .textContentType(.username)
                            #if os(iOS)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                        SecureField("Password", text: $password).textContentType(mode == .signUp ? .newPassword : .password)
                    } footer: {
                        if mode == .signUp {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(PasswordRules.all, id: \.label) { r in
                                    Label(r.label, systemImage: r.test(password) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(r.test(password) ? Jade.positive : Jade.ink3)
                                }
                            }
                        }
                    }
                    Section {
                        Button(busy ? String(localized: "One moment…") : (mode == .signUp ? String(localized: "Create account") : String(localized: "Sign in"))) { Task { await submit() } }
                            .disabled(busy || email.isEmpty || password.isEmpty || (mode == .signUp && !PasswordRules.ok(password)))
                    } footer: {
                        if let note { Text(note).foregroundStyle(Jade.warn) }
                    }
                    Section {
                        Button(mode == .signUp ? String(localized: "Already have an account? Sign in") : String(localized: "New to \(Brand.name)? Create an account")) {
                            mode = mode == .signUp ? .signIn : .signUp; note = nil
                        }
                        .font(.jade(size: 14))
                    }
                }
                .listRowBackground(Jade.surface)
            }
            .jadeList()
            .navigationTitle(mode == .signUp ? String(localized: "Create your free account") : String(localized: "Sign in"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDone) } }
        }
    }

    private func oauth(_ p: CloudClient.OAuthProvider) async {
        busy = true; defer { busy = false }
        note = await bank.signIn(with: p, auth: auth)
        if bank.session != nil { onDone() }
    }

    private func submit() async {
        busy = true; defer { busy = false }
        if mode == .signUp {
            note = await bank.signUp(email: email, password: password, name: name)
            if note == nil { onDone() }
            else if note == BankModel.confirmEmail { mode = .signIn; password = "" }
        } else {
            await bank.signIn(email: email, password: password)
            if bank.session != nil { onDone() } else if case .failed(let why) = bank.step { note = why }
        }
    }
}
