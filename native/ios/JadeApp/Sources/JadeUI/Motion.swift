import SwiftUI

/// I2 — the web's motion layer (MOTION LAYER I + II in web/app.html), with its rules kept:
/// every effect is off under Reduce Motion, nothing plays on a figure's first paint, and no
/// content can be left invisible because an animation did not run (each starts from a state
/// that `onAppear` always finishes).
enum Motion {
    /// `--spring`: cubic-bezier(.22,1,.36,1) — arrivals.
    static let spring = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.5)
    /// `--set-ease`: cubic-bezier(.32,.72,0,1) — wipes and fades.
    static func setEase(_ d: Double) -> Animation { .timingCurve(0.32, 0.72, 0, 1, duration: d) }
    /// MONEY_EASE is expo-out — monotone, so no frame shows a figure the user never had.
    /// `.easeOut` is monotone too; anything with overshoot is banned on money.
    static let money = Animation.easeOut(duration: 0.6)
}

/// `staggerIn`: cards rise 12pt and fade in, 45ms apart, the first eight only — the rest
/// arrive together, as the web's cap does.
private struct RiseIn: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false
    func body(content: Content) -> some View {
        let on = shown || reduce
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : 12)
            .onAppear {
                guard !reduce, !shown else { return }
                withAnimation(Motion.spring.delay(Double(min(index, 8)) * 0.045)) { shown = true }
            }
    }
}

/// `drawOn`: a left-to-right wipe, 0.42s, on arrival — for the hero charts only.
private struct DrawOn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drawn = false
    func body(content: Content) -> some View {
        content
            .mask(alignment: .leading) {
                Rectangle().scaleEffect(x: drawn || reduce ? 1 : 0, y: 1, anchor: .leading)
            }
            .onAppear {
                guard !reduce, !drawn else { return }
                withAnimation(Motion.setEase(0.42)) { drawn = true }
            }
    }
}

/// `markDelta`: a figure that moved pulses once, green up and red down, 1.1s. Silent on
/// first paint and when the value did not change — a pulse on every render is noise.
private struct DeltaFlash: ViewModifier {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var tint: Color = .clear
    func body(content: Content) -> some View {
        content
            .background(tint, in: RoundedRectangle(cornerRadius: 6))
            .onChange(of: value) { old, new in
                guard !reduce, old != new, old.isFinite, new.isFinite else { return }
                tint = (new > old ? Jade.positive : Jade.negative).opacity(0.18)
                withAnimation(Motion.setEase(1.1)) { tint = .clear }
            }
    }
}

extension View {
    func riseIn(_ index: Int) -> some View { modifier(RiseIn(index: index)) }
    func drawOn() -> some View { modifier(DrawOn()) }
    func deltaFlash(_ value: Double) -> some View { modifier(DeltaFlash(value: value)) }
}
