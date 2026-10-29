import SwiftUI
import JadeCore

/// index.html's splash, as the phone's front door (Karan, 2026-10-25: a hard gate). With no
/// session the app shows this and nothing else — signing out lands here, and a fresh install
/// signs in before onboarding. Signing out never touches the store: the numbers are still on
/// the phone when the same person signs back in. The demo needs no account, so it stays here.
///
/// The tree fills whatever height is left above the copy and stands on its floor, fitted to its
/// crown and ground (`TreeArt.fit`) so it takes the height and its ground leads into the name. The copy rises once
/// the tree has settled; a tap anywhere skips the growth. Light in both appearances, as the
/// web's splash is; the sign-in sheet follows the phone.
///
/// Native past the web (Karan, 2026-10-29): privacy leads the copy, the demo is a real second
/// button, and the tree stands in the season (`LoginScenery`) — the page tint, the weather
/// behind everything (`LoginWeather`), the dressing on the tree and its ground (`TreeArt`).
struct LoginScreen: View {
    let bank: BankModel
    @State private var mode: AccountAuthSheet.Mode?
    @State private var start = Date()
    @State private var settled = false
    @State private var scene = LoginScenery.now
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(paused: still)) { tl in
            let t = tl.date.timeIntervalSince(start)
            ZStack {
                LoginWeather(t: t, scene: scene, fade: TreeArt.sceneryFade(t: t, settled: settled, still: still), still: still)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    TreeArt(t: t, settled: settled, still: still, scene: scene)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) {
                        Text(verbatim: Brand.name).font(.jade(size: 38, weight: .bold)).tracking(-0.8).foregroundStyle(Jade.ink)
                            .modifier(Rise(t: t, delay: 2.15, done: settled || still))
                        VStack(spacing: 0) {
                            Text("See where your money goes.\nKeep it on your phone.")
                                .font(.jade(size: 21)).tracking(-0.2).foregroundStyle(Jade.ink)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                            Label("Encrypted on your device. Only you hold the key.", systemImage: "lock.fill")
                                .font(.jade(size: 12.5, weight: .medium)).foregroundStyle(Jade.accent)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Jade.accent.opacity(0.09), in: Capsule())
                                .padding(.top, 14)
                        }
                        .modifier(Rise(t: t, delay: 2.3, done: settled || still))
                        VStack(spacing: 10) {
                            Button { mode = .signUp } label: {
                                Text("Get started").font(.jade(size: 16.5, weight: .semibold))
                                    .frame(maxWidth: .infinity).frame(height: 56)
                                    .background(Jade.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                    .foregroundStyle(Jade.onAccent)
                                    .shadow(color: Color(red: 30 / 255, green: 44 / 255, blue: 34 / 255).opacity(0.14), radius: 8, y: 4)
                            }
                            DemoEntryButton(outlined: true)
                            Button { mode = .signIn } label: {
                                Text("Already have an account? **Sign in**").font(.jade(size: 13.5, weight: .medium)).foregroundStyle(Jade.ink2)
                                    .frame(minHeight: 32)
                            }
                            .padding(.top, 2)
                        }
                        .padding(.top, 22)
                        .modifier(Rise(t: t, delay: 2.44, done: settled || still))
                    }
                    .padding(.horizontal, 26)
                }
                .padding(.top, 4).padding(.bottom, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EllipticalGradient(colors: scene.paper, center: UnitPoint(x: 0.5, y: 0.34),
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
