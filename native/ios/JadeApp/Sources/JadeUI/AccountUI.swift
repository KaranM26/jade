import SwiftUI
import AuthenticationServices
import JadeCore

/// A6 — Settings → Account (`pageAccount`, plus index.html's sign-up). An account is only the
/// key to the bank connection and Ask: signing out leaves every number on this phone.
struct AccountSection: View {
    @Bindable var bank: BankModel
    /// Flow 13: the full phone erase, handed in by Settings. Only Settings passes it, so
    /// "Delete account" appears nowhere else.
    var onErase: (() -> Void)? = nil
    @State private var mode: AccountAuthSheet.Mode?
    @State private var confirmingSignOut = false

    var body: some View {
        Section {
            if let email = bank.session?.email {
                LabeledContent("Signed in", value: email)
                Button("Sign out", role: .destructive) { confirmingSignOut = true }
                    .confirmationDialog("Sign out of \(Brand.name)?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                        Button("Sign out", role: .destructive) { Task { await bank.signOut() } }
                    } message: {
                        Text("Your numbers stay on this phone. You’ll need to sign in again to open \(Brand.name).")
                    }
                if let onErase, !Demo.isOn {
                    NavigationLink { DeleteAccountScreen(bank: bank, onErase: onErase) } label: {
                        Text("Delete account").foregroundStyle(Jade.negative)
                    }
                }
            } else {
                Button("Sign in") { mode = .signIn }
                Button("Create an account") { mode = .signUp }
            }
        } header: {
            Text("Account")
        } footer: {
            Text(bank.session == nil
                 ? String(localized: "During the pilot an account opens the app. It is also what connects a bank, asks \(Brand.name) and reads PDF statements. Your money data stays on this phone either way.")
                 : String(localized: "Signing out keeps everything on this phone, and takes you to the sign-in screen."))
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
    @Environment(\.colorScheme) private var scheme
    @State private var appleNonce = ""

    init(bank: BankModel, mode: Mode, onDone: @escaping () -> Void) {
        self.bank = bank; self._mode = State(initialValue: mode); self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    // index.html's Apple and Google buttons; one tap signs in or creates the account.
                    // App Review 4.8: Apple wherever Google is, so one switch shows both. Apple is
                    // Apple's own button and sheet (HIG); Google is the web-auth sheet via Supabase.
                    if CloudClient.appleEnabled {
                        Section {
                            SignInWithAppleButton(mode == .signUp ? .signUp : .signIn) { req in
                                let n = AppleNonce.make(); appleNonce = n
                                req.requestedScopes = [.email]
                                req.nonce = AppleNonce.hashed(n)
                            } onCompletion: { r in
                                Task { await apple(r) }
                            }
                            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                            .frame(height: 48)
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                            Button { Task { await oauth(.google) } } label: {
                                Label("Continue with Google", systemImage: "g.circle.fill")
                                    .font(.jade(size: 16, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 44)
                            }
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                        } footer: { Text("Or use your email:") }
                        .disabled(busy)
                    }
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

    private func apple(_ r: Result<ASAuthorization, Error>) async {
        busy = true; defer { busy = false }
        note = await bank.signInWithApple(r, nonce: appleNonce)
        if bank.session != nil { onDone() }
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
