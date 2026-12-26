import SwiftUI
import JadeCore

/// Flow 13 (D-founder-16): Settings → Account → Delete account. S1 review, S2 confirm, S3 working,
/// S4 done, E2 failed. Reached ONLY from the Settings row: no deep link, Shortcut or intent opens it.
/// In Jade the account is only the key to bank sync and Ask; the money lives on the phone, so
/// deleting the account and erasing the phone are two questions, and S1 asks both.
struct DeleteAccountScreen: View {
    let bank: BankModel
    /// The same full erase as "Delete everything on this phone".
    let onErase: () -> Void
    @State private var choice: AccountDeletion.PhoneChoice = .erase
    @State private var confirming = false
    @State private var working = false
    @State private var failed = false
    @State private var result: AccountDeletion.Result?
    @State private var online = Reach.shared.online
    /// D-security-16: this account signed in with Apple, so deletion asked for a fresh Apple sheet.
    @State private var apple = false

    private var bankNames: [String] {
        Array(Set(bank.connections.compactMap { $0.bankName?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        Group {
            if let result { done(result) } else { review }
        }
        .navigationTitle(result == nil ? String(localized: "Delete your account") : "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationBarBackButtonHidden(working || result != nil)
        .interactiveDismissDisabled(working || result != nil)
        .task {
            // D-security-16: known before anything starts, so the Apple notice is read above the button
            let session = await bank.client.currentSession()
            apple = session.map { AccountDeletion.signedInWithApple(accessToken: $0.accessToken) } ?? false
            while !Task.isCancelled { online = Reach.shared.online; try? await Task.sleep(for: .seconds(1)) }
        }
    }

    // MARK: S1 review

    private var review: some View {
        List {
            Section {
                Text("Your money data lives on this phone, not with us. Deleting your account removes what \(Brand.name) keeps on its server, and you choose what happens to this phone.")
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            }
            Section {
                line("Your sign-in and email address")
                line("Your plan record and how often you used the AI features")
                line("Your bank connections on our server")
                line("Your contributions to the shared merchant list")
            } header: { Text("What we delete").accessibilityAddTraits(.isHeader) }
            Section {
                line("Merchant names already in the shared list, with a count and no link to you")
                ForEach(bankNames, id: \.self) { b in
                    line("\(b) may still list \(Brand.name)’s access until it runs out. To end it now, remove it in your bank’s app or online banking.")
                }
                line("Other phones signed in to this account are signed out. Their numbers stay on them.")
            } header: { Text("What this doesn’t touch").accessibilityAddTraits(.isHeader) }
            Section {
                choiceRow(.erase, String(localized: "Erase everything on this phone"),
                          String(localized: "Transactions, budget, chats and settings. Save a backup first if you might come back."))
                choiceRow(.keep, String(localized: "Keep my numbers on this phone"),
                          String(localized: "They stay on this phone. \(Brand.name) needs an account to open, so you’ll see them again if you sign up."))
            } header: { Text("This phone").accessibilityAddTraits(.isHeader) }
            Section {
                if failed {
                    Text("We couldn’t confirm that your account was deleted. Nothing on this phone was changed. Try again.")
                        .font(.jade(size: 13)).foregroundStyle(Jade.negative)
                }
                if apple {
                    Text("After you confirm, Apple asks you to sign in once more. This ends \(Brand.name)’s link to your Apple Account. If you cancel Apple’s step, your \(Brand.name) account is still deleted.")
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
                }
                Button(role: .destructive) { Task { await askToConfirm() } } label: {
                    Text(failed ? String(localized: "Try again") : String(localized: "Delete account"))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(!online || working)
                if !online {
                    Text("Deleting needs an internet connection.").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                }
            }
        }
        .listRowBackground(Jade.surface)
        .jadeList()
        .disabled(working)
        .overlay { if working { workingView } }
        .confirmationDialog(String(localized: "Delete your \(Brand.name) account?"), isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await run() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(choice == .erase
                 ? String(localized: "Your account and everything on this phone will be deleted. This can’t be undone.")
                 : String(localized: "Your account will be deleted. Your numbers stay on this phone. This can’t be undone."))
        }
    }

    private func line(_ s: LocalizedStringKey) -> some View { Text(s).font(.jade(size: 14)).fixedSize(horizontal: false, vertical: true) }

    private func choiceRow(_ c: AccountDeletion.PhoneChoice, _ title: String, _ sub: String) -> some View {
        Button { choice = c } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: choice == c ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(choice == c ? Jade.accent : Jade.ink3).font(.system(size: 20))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text(sub).font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(choice == c ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: S2 / S3

    /// App Lock on → the device owner is confirmed before the dialog (Security's APPROVE IF).
    private func askToConfirm() async {
        if AppLock.shared.settings.enabled {
            guard await Biometrics.authenticate(String(localized: "Confirm it’s you to delete your account.")) else { return }
        }
        confirming = true
    }

    private var workingView: some View {
        ZStack {
            Jade.bg.opacity(0.92).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView()
                Text("Deleting your account…").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            }
            .accessibilityElement(children: .combine)
        }
        #if os(iOS)
        .onAppear { UIAccessibility.post(notification: .announcement, argument: String(localized: "Deleting your account…")) }
        #endif
    }

    /// Order (Flow 13 §3 S3): flag → call → flag "done" → S4. The session is dropped and the
    /// phone erased on S4's Done (or on the next launch, if the app dies first).
    private func run() async {
        failed = false
        // D-security-16: an Apple sign-in gets one fresh Apple sheet, for a single-use code the server uses to revoke
        // Apple's token. Cancelled or failed: nil, and the account is deleted all the same.
        var code: String?
        #if canImport(AuthenticationServices) && os(iOS)
        if apple { code = await AppleReauth.authorizationCode() }
        #endif
        working = true
        AccountDeletion.stage = .pending(choice)
        do {
            let r = try await bank.client.deleteAccount(appleCode: code)
            AccountDeletion.stage = .done(choice)
            result = r
            #if os(iOS)
            UIAccessibility.post(notification: .screenChanged, argument: String(localized: "Your account is deleted."))
            #endif
        } catch {
            AccountDeletion.stage = nil
            failed = true
        }
        working = false
    }

    // MARK: S4

    private func done(_ r: AccountDeletion.Result) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle").font(.system(size: 44)).foregroundStyle(Jade.accent).accessibilityHidden(true)
            Text("Your account is deleted.").font(.jade(size: 24, weight: .bold)).foregroundStyle(Jade.ink)
                .accessibilityAddTraits(.isHeader)
            Text(choice == .erase ? String(localized: "Your numbers are gone from this phone too.")
                                  : String(localized: "Your numbers are still on this phone."))
                .font(.jade(size: 15)).foregroundStyle(Jade.ink2)
            if !r.bankRevoked {
                ForEach(bankNames, id: \.self) { b in
                    Text("\(b) may still list \(Brand.name)’s access until it runs out. To end it now, remove it in your bank’s app or online banking.")
                        .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
                }
            }
            if apple && r.appleRevoked != true {
                // Design (Flow 13 §4): also when nil (sheet cancelled or the old function): no revoke happened then either
                Text("Your Apple Account may still list \(Brand.name). To remove it, open the iPhone’s Settings, tap your name, then Sign in with Apple.")
                    .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            }
            Spacer()
            Button { Task { await AccountDeletion.finish(bank: bank, erase: onErase) } } label: {
                Text("Done").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(Jade.accent)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Jade.bg.ignoresSafeArea())
    }
}

extension AccountDeletion {
    /// The local half, shared by S4's Done and the next launch: drop the session (the gate then
    /// shows sign-in), erase if that was the choice, clear the flag last. A `pending` flag means no
    /// server "ok" was ever seen: never erase on it (Security, 2026-12-14), just forget it.
    @MainActor static func finish(bank: BankModel, erase: () -> Void) async {
        guard let s = stage else { return }
        if case .pending = s { stage = nil; return }
        await bank.signOut()
        if s.choice == .erase { erase() }
        stage = nil
    }
}
