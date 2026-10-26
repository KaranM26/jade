import SwiftUI
import JadeCore

/// index.html's splash, as the phone's front door (Karan, 2026-10-25: a hard gate). With no
/// session the app shows this and nothing else — signing out lands here, and a fresh install
/// signs in before onboarding. Signing out never touches the store: the numbers are still on
/// the phone when the same person signs back in. The demo needs no account, so it stays here.
///
/// The web's layout: the tree fills whatever height is left above the copy and stands on its
/// floor, so the gap between the ground and the wordmark is the same on every phone. The copy
/// rises once the tree has settled; a tap anywhere skips the growth. Light in both
/// appearances, as the web's splash is; the sign-in sheet follows the phone.
struct LoginScreen: View {
    let bank: BankModel
    @State private var mode: AccountAuthSheet.Mode?
    @State private var start = Date()
    @State private var settled = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(paused: still)) { tl in
            let t = tl.date.timeIntervalSince(start)
            VStack(spacing: 0) {
                TreeArt(t: t, settled: settled, still: still)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(verbatim: Brand.name).font(.jade(size: 50, weight: .bold)).tracking(-1).foregroundStyle(Jade.ink)
                    .modifier(Rise(t: t, delay: 2.15, done: settled || still))
                Text("Know exactly where your money goes.")
                    .font(.jade(size: 23)).tracking(-0.2).foregroundStyle(Jade.ink)
                    .multilineTextAlignment(.center).frame(maxWidth: 280).padding(.top, 10)
                    .modifier(Rise(t: t, delay: 2.3, done: settled || still))
                VStack(spacing: 0) {
                    Button { mode = .signUp } label: {
                        Text("Get started").font(.jade(size: 16.5, weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 56)
                            .background(Jade.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .foregroundStyle(Jade.onAccent)
                            .shadow(color: Color(red: 30 / 255, green: 44 / 255, blue: 34 / 255).opacity(0.35), radius: 13, y: 10)
                    }
                    Button { mode = .signIn } label: {
                        Text("Already have an account? **Sign in**").font(.jade(size: 13.5, weight: .medium)).foregroundStyle(Jade.ink2)
                    }
                    .padding(.top, 14)
                    DemoEntryButton().padding(.top, 10)
                    Label("Encrypted on your device. Only you hold the key.", systemImage: "lock")
                        .font(.jade(size: 11.5)).foregroundStyle(Jade.ink3).padding(.top, 12)
                }
                .padding(.top, 24)
                .modifier(Rise(t: t, delay: 2.44, done: settled || still))
            }
            .padding(.horizontal, 26).padding(.top, 18).padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EllipticalGradient(colors: [TreeArt.paper, TreeArt.paper2], center: UnitPoint(x: 0.5, y: 0.34),
                                       startRadiusFraction: 0, endRadiusFraction: 0.75).ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { settled = true }
        .environment(\.colorScheme, .light)
        .sheet(item: $mode) { m in AccountAuthSheet(bank: bank, mode: m) { mode = nil } }
    }

    /// DEBUG only: `-JadeNoLogin YES` lets the simulator scripts (and other sessions' on-screen
    /// checks) past the gate without an account.
    static var bypassed: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "JadeNoLogin")
        #else
        return false
        #endif
    }
}

/// `.rise`: 14pt up and in, 0.86s on the arrival curve, after the tree (`--dl` × `--sp`).
/// Not tappable until it has arrived, as on the web.
private struct Rise: ViewModifier {
    let t: Double, delay: Double, done: Bool
    func body(content: Content) -> some View {
        let sp = LoginTree.pace
        let e = done ? 1 : Ease.rise(min(1, max(0, (t - delay * sp) / (0.86 * sp))))
        content.opacity(e).offset(y: 14 * (1 - e)).allowsHitTesting(e > 0)
    }
}
