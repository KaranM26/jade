import SwiftUI
import JadeCore

/// The login tree, painted from `LoginTree` and animated the way web/index.html's CSS does it:
/// the trunk pushes up out of the ground, each limb wipes in along its length, each leaf fades
/// in and sways for ever. What the web actually shows is kept, quirks included — its sway
/// animation is listed after the unfurl, so it owns `transform` and the leaves never visibly
/// scale; only the unfurl's fade shows. Under Reduce Motion it is drawn finished and still.
struct TreeArt: View {
    /// Seconds since the screen appeared (the CSS animation clock).
    let t: Double
    /// Tapped: the growth jumps to its end; the sway carries on (`.splash.settled`).
    let settled: Bool
    let still: Bool

    // the illustration's own palette (index.html `.splash`): warmer than the UI's, and light
    // in both appearances, as on the web
    static let paper = Color(hex: 0xF4F2ED), paper2 = Color(hex: 0xEAE8E1)
    static let leafColors = [Color(hex: 0xB4C795), Color(hex: 0x93AF6E), Color(hex: 0x6E8F55), Color(hex: 0x4B6B44)]
    static let stem = Color(hex: 0x2B2822), bark = Color(hex: 0x3B3428), bark2 = Color(hex: 0x5E5344)

    var body: some View {
        Canvas { ctx, size in
            let box = LoginTree.viewBox
            let k = min(size.width / box.width, size.height / box.height)   // xMidYMax meet
            ctx.translateBy(x: (size.width - box.width * k) / 2, y: size.height - box.height * k)
            ctx.scaleBy(x: k, y: k)
            ctx.translateBy(x: -box.minX, y: -box.minY)
            let sp = LoginTree.pace, grown = settled || still

            // ground: a soft cast shadow, not a line
            ctx.fill(Path(ellipseIn: CGRect(x: 195 - 76, y: 506 - 8, width: 152, height: 16)), with: .color(Self.stem.opacity(0.13)))
            ctx.fill(Path(ellipseIn: CGRect(x: 195 - 34, y: 505 - 4.5, width: 68, height: 9)), with: .color(Self.stem.opacity(0.14)))

            // trunk: `push` — scaleY .02→1, scaleX .7→1, opacity .4→1 from its foot
            let e = grown ? 1 : Ease.trunk(clamp(t / (0.68 * sp)))
            var tr = ctx
            tr.opacity = 0.4 + 0.6 * e
            let o = LoginTree.trunkOrigin
            tr.translateBy(x: o.x, y: o.y); tr.scaleBy(x: 0.7 + 0.3 * e, y: 0.02 + 0.98 * e); tr.translateBy(x: -o.x, y: -o.y)
            tr.fill(Path(LoginTree.trunk), with: .color(Self.bark))
            tr.stroke(Path(LoginTree.ridge), with: .color(Self.bark2.opacity(0.5)), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))

            // limbs: the ribbon, masked by its centreline stroked to the grown length
            for limb in LoginTree.drawing.limbs {
                let p = grown ? 1 : Ease.limb(clamp((t - limb.delay * sp) / (limb.duration * sp)))
                guard p > 0 else { continue }   // a zero-length round cap would draw a dot
                if p >= 1 { ctx.fill(Path(limb.ribbon), with: .color(Self.bark)); continue }
                ctx.drawLayer { l in
                    l.clip(to: Path(limb.spine).trimmedPath(from: 0, to: p)
                        .strokedPath(StrokeStyle(lineWidth: limb.maskWidth, lineCap: .round, lineJoin: .round)))
                    l.fill(Path(limb.ribbon), with: .color(Self.bark))
                }
            }

            // leaves, after every limb: depth here is paint order and nothing else
            for leaf in LoginTree.drawing.leaves {
                var op = 1.0
                if !grown {
                    let u = (t - leaf.delay * sp) / (0.78 * sp)
                    guard u > 0 else { continue }
                    if u < 0.36 { op = min(1, max(0, Ease.unfurl(u / 0.36))) }
                }
                var c = ctx
                c.translateBy(x: leaf.at.x, y: leaf.at.y)
                c.rotate(by: .degrees(leaf.rotation))
                if !still, t >= leaf.swayDelay {
                    let pivot = Self.pivots[leaf.variant]
                    let s = leaf.scale
                    c.translateBy(x: pivot.x * s, y: pivot.y * s)
                    c.rotate(by: .degrees(Self.sway(t - leaf.swayDelay, period: leaf.swayPeriod, angle: leaf.swayAngle)))
                    c.translateBy(x: -pivot.x * s, y: -pivot.y * s)
                }
                c.scaleBy(x: leaf.scale, y: leaf.scale)
                if op < 1 { c.opacity = op; c.drawLayer { Self.paintLeaf(leaf, into: &$0) } }
                else { Self.paintLeaf(leaf, into: &c) }
            }
        }
        .accessibilityHidden(true)
    }

    /// `leafSVG`: the outline in c1 with a whisper of stem ink, the offset wash in c2, then the
    /// veins clipped to the outline (unclipped, they grow grey hairs past the edge).
    static func paintLeaf(_ leaf: LoginTree.Leaf, into c: inout GraphicsContext) {
        let outline = Path(LoginTree.outlines[leaf.variant])
        c.fill(outline, with: .color(leafColors[leaf.c1]))
        c.stroke(outline, with: .color(stem.opacity(0.17)), lineWidth: 0.7)
        c.fill(Path(LoginTree.washes[leaf.variant]).offsetBy(dx: -3, dy: -2.5), with: .color(leafColors[leaf.c2].opacity(0.6)))
        var v = c
        v.clip(to: outline)
        v.stroke(Path(LoginTree.midrib), with: .color(stem.opacity(0.34)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        v.stroke(Path(LoginTree.veinPairs), with: .color(stem.opacity(0.24)), lineWidth: 0.9)
    }

    /// `transform-origin: 50% 100%` of each leaf shape's fill box (outline ∪ shifted wash).
    static let pivots: [CGPoint] = (0..<3).map { i in
        let b = LoginTree.outlines[i].boundingBoxOfPath.union(LoginTree.washes[i].boundingBoxOfPath.offsetBy(dx: -3, dy: -2.5))
        return CGPoint(x: b.midX, y: b.maxY)
    }

    /// `sway`: −sa → +sa → −sa over the period, ease-in-out on each half.
    static func sway(_ t: Double, period: Double, angle: Double) -> Double {
        let ph = t.truncatingRemainder(dividingBy: period) / period
        return ph < 0.5 ? -angle + 2 * angle * Ease.inOut(ph / 0.5) : angle - 2 * angle * Ease.inOut((ph - 0.5) / 0.5)
    }

    private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
}

/// CSS `cubic-bezier()` timing functions, solved for y at a given x.
enum Ease {
    static let trunk = curve(0.3, 0.9, 0.35, 1)
    static let limb = curve(0.3, 0.75, 0.35, 1)
    static let unfurl = curve(0.28, 1.3, 0.45, 1)
    static let rise = curve(0.22, 1, 0.36, 1)
    static let inOut = curve(0.42, 0, 0.58, 1)

    static func curve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> @Sendable (Double) -> Double {
        { x in
            guard x > 0 else { return 0 }
            guard x < 1 else { return 1 }
            func b(_ t: Double, _ a: Double, _ c: Double) -> Double { 3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * c + t * t * t }
            var lo = 0.0, hi = 1.0, t = x
            for _ in 0..<40 { t = (lo + hi) / 2; if b(t, x1, x2) < x { lo = t } else { hi = t } }
            return b(t, y1, y2)
        }
    }
}

private extension Color {
    init(hex: UInt32) { self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}
