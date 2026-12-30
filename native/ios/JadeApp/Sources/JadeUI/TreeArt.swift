import SwiftUI
import JadeCore

/// The time of year the login tree stands in (`LoginSeason`), and whether snow falls on it.
struct LoginScenery: Equatable {
    let season: LoginSeason
    let snow: Bool

    /// From the phone's date and region. DEBUG: `-JadeSeason autumn` (any case name) forces one.
    static var now: LoginScenery {
        let region = Locale.current.region?.identifier
        var s = LoginSeason.on(Date(), region: region)
        #if DEBUG
        if let o = UserDefaults.standard.string(forKey: "JadeSeason"), let f = LoginSeason(rawValue: o) { s = f }
        #endif
        return LoginScenery(season: s, snow: LoginSeason.snows(s, region: region))
    }

    /// The page behind the tree, nudged toward the season: cooler under snow, warmer in autumn
    /// and summer, grey-green under monsoon cloud. Always light, as the splash is.
    var paper: [Color] {
        if snow { return [Color(hex: 0xEEF1F2), Color(hex: 0xDFE5E7)] }
        switch season {
        case .spring: return [Color(hex: 0xF4F3EC), Color(hex: 0xE8EADD)]
        case .summer: return [Color(hex: 0xF6F1E5), Color(hex: 0xEDE5D2)]
        case .monsoon: return [Color(hex: 0xE9ECE8), Color(hex: 0xD9DFDB)]
        case .autumn, .festive: return [Color(hex: 0xF5EFE5), Color(hex: 0xEBE1D0)]
        case .winter: return [Color(hex: 0xF4F2ED), Color(hex: 0xEAE8E1)]   // TreeArt.paper…paper2
        }
    }
}

/// The login tree, painted from `LoginTree` and animated the way web/index.html's CSS does it:
/// the trunk pushes up out of the ground, each limb wipes in along its length, each leaf fades
/// in and sways for ever. What the web actually shows is kept, quirks included — its sway
/// animation is listed after the unfurl, so it owns `transform` and the leaves never visibly
/// scale; only the unfurl's fade shows.
///
/// Native only, past the web (2026-10-29): once grown the whole tree bends in a breeze, and
/// the season dresses it — turned leaves and a leaf fall in autumn, lights and a star over
/// Christmas, blossom and flowers in spring, butterflies in summer, a gale and puddles in the
/// monsoon. Under Reduce Motion it is drawn finished and still, scenery included.
struct TreeArt: View {
    /// Seconds since the screen appeared (the CSS animation clock).
    let t: Double
    /// Tapped: the growth jumps to its end; the sway carries on (`.splash.settled`).
    let settled: Bool
    let still: Bool
    var scene = LoginScenery(season: .summer, snow: false)
    /// The Savings tree (`SavingsTreeView`): growth stops at this point of the login animation and
    /// the whole tree is drawn smaller about its foot; `t` then only drives the sway. Its season
    /// dressing is lighter (`drawSavingsDressing`) and never removes a leaf. nil = the login tree.
    var growth: SavingsTree.Growth? = nil
    /// Trunk, limbs, ridge and ground snow. Light everywhere but the Savings tree in dark mode.
    var ink = TreeInk.light

    // the illustration's own palette (index.html `.splash`): warmer than the UI's, and light
    // in both appearances, as on the web
    static let paper = Color(hex: 0xF4F2ED), paper2 = Color(hex: 0xEAE8E1)
    static let leafColors = [Color(hex: 0xB4C795), Color(hex: 0x93AF6E), Color(hex: 0x6E8F55), Color(hex: 0x4B6B44)]
    static let stem = Color(hex: 0x2B2822), bark = Color(hex: 0x3B3428), bark2 = Color(hex: 0x5E5344)
    static let autumnColors = [Color(hex: 0xD8A445), Color(hex: 0xC2703A), Color(hex: 0x9E4E30), Color(hex: 0xB59A4A)]
    static let autumnWash = [Color(hex: 0xB9822F), Color(hex: 0x9E5229), Color(hex: 0x7C3A24), Color(hex: 0x8E7835)]
    /// What the tree is fitted to: the crown (leaves span x 70–317 from y 185, the star tops out
    /// at 168) down to the lowest ground scenery (530), not the web's viewBox with its empty
    /// margins — so the tree takes the height, and its ground sits right on the wordmark.
    /// Leaves sway and the bend travels past this a little; the canvas is full width.
    static let fit = CGRect(x: 55, y: 166, width: 280, height: 365)
    /// Where the trunk meets the ground: the bend's fixed point.
    static let foot: CGFloat = 509

    var body: some View {
        Canvas { ctx, size in
            let f = Self.fit
            let k = min(size.width / f.width, size.height / f.height)   // xMidYMax meet
            ctx.translateBy(x: size.width / 2 - f.midX * k, y: size.height - f.maxY * k)
            ctx.scaleBy(x: k, y: k)
            let sp = LoginTree.pace, grown = growth == nil && (settled || still), season = scene.season
            let gt = growth.map { $0.clock * sp } ?? t   // the growth clock; the sway keeps `t`
            let fade = growth == nil ? Self.sceneryFade(t: t, settled: settled, still: still) : 1
            let wind = Self.wind(season)

            // the Savings tree: younger is smaller, about the foot (the ground scenery keeps its size)
            var plant = ctx
            if let g = growth {
                let o = LoginTree.trunkOrigin
                plant.translateBy(x: o.x, y: o.y); plant.scaleBy(x: g.scale, y: g.scale); plant.translateBy(x: -o.x, y: -o.y)
            }

            // ground: a soft cast shadow, not a line (under snow, the drift is the ground)
            if !scene.snow {
                plant.fill(Path(ellipseIn: CGRect(x: 195 - 76, y: 506 - 8, width: 152, height: 16)), with: .color(Self.stem.opacity(0.13)))
                plant.fill(Path(ellipseIn: CGRect(x: 195 - 34, y: 505 - 4.5, width: 68, height: 9)), with: .color(Self.stem.opacity(0.14)))
            }

            // the breeze: a shear about the foot, so the crown travels and the roots stay put
            var tree = plant
            if !still {
                let b = Self.bend(t, wind: wind) * clamp((t - 2 * sp) / 2.5)
                tree.concatenate(CGAffineTransform(a: 1, b: 0, c: -b, d: 1, tx: b * Self.foot, ty: 0))
            }

            // trunk: `push` — scaleY .02→1, scaleX .7→1, opacity .4→1 from its foot
            let e = grown ? 1 : Ease.trunk(clamp(gt / (0.68 * sp)))
            var tr = tree
            tr.opacity = 0.4 + 0.6 * e
            let o = LoginTree.trunkOrigin
            tr.translateBy(x: o.x, y: o.y); tr.scaleBy(x: 0.7 + 0.3 * e, y: 0.02 + 0.98 * e); tr.translateBy(x: -o.x, y: -o.y)
            tr.fill(Path(LoginTree.trunk), with: .color(ink.bark))
            tr.stroke(Path(LoginTree.ridge), with: .color(ink.ridge.opacity(0.5)), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))

            // limbs: the ribbon, masked by its centreline stroked to the grown length
            for limb in LoginTree.drawing.limbs {
                let p = grown ? 1 : Ease.limb(clamp((gt - limb.delay * sp) / (limb.duration * sp)))
                guard p > 0 else { continue }   // a zero-length round cap would draw a dot
                if p >= 1 { tree.fill(Path(limb.ribbon), with: .color(ink.bark)); continue }
                tree.drawLayer { l in
                    l.clip(to: Path(limb.spine).trimmedPath(from: 0, to: p)
                        .strokedPath(StrokeStyle(lineWidth: limb.maskWidth, lineCap: .round, lineJoin: .round)))
                    l.fill(Path(limb.ribbon), with: .color(ink.bark))
                }
            }

            // leaves, after every limb: depth here is paint order and nothing else. The crown
            // (back layer first) is the web's 73 plus a darker companion behind each.
            for b in Self.crown {
                var op = 1.0
                if !grown {
                    let u = (gt - b.delay * sp) / (0.78 * sp)
                    guard u > 0 else { continue }
                    if u < 0.36 { op = min(1, max(0, Ease.unfurl(u / 0.36))) }
                }
                var c = tree
                c.translateBy(x: b.at.x, y: b.at.y)
                c.rotate(by: .degrees(b.rotation))
                if !still, t >= b.swayDelay {
                    let pivot = Self.pivots[b.variant]
                    c.translateBy(x: pivot.x * b.scale, y: pivot.y * b.scale)
                    c.rotate(by: .degrees(Self.sway(t - b.swayDelay, period: b.swayPeriod, angle: b.swayAngle * (0.6 + 0.4 * wind))))
                    c.translateBy(x: -pivot.x * b.scale, y: -pivot.y * b.scale)
                }
                c.scaleBy(x: b.scale, y: b.scale)
                let (fill, wash) = Self.leafPaint(b, season)
                if op < 1 { c.opacity = op; c.drawLayer { Self.paintLeaf(b.variant, fill: fill, wash: wash, into: &$0) } }
                else { Self.paintLeaf(b.variant, fill: fill, wash: wash, into: &c) }
            }

            if let g = growth { Self.drawSavingsDressing(&tree, &ctx, scene, t: t, still: still, clock: g.clock, snow: ink.snow); return }
            guard fade > 0 else { return }
            if season == .festive { Self.drawLights(&tree, t: t, still: still, fade: fade) }
            if season == .spring { Self.drawBlossom(&tree, fade: fade) }
            Self.drawGround(&ctx, scene, t: t, still: still, fade: fade, snow: ink.snow)
            if !still {
                Self.drawFallers(&ctx, season, t: t, fade: fade)
                if season == .summer { Self.drawButterflies(&ctx, t: t, fade: fade) }
            }
        }
        .accessibilityHidden(true)
    }

    /// The scenery arrives with the copy, once the tree has grown.
    static func sceneryFade(t: Double, settled: Bool, still: Bool) -> Double {
        settled || still ? 1 : min(1, max(0, (t - 1.5 * LoginTree.pace) / 1.4))
    }

    static func wind(_ s: LoginSeason) -> Double {
        switch s { case .monsoon: 2.4; case .autumn: 1.4; case .winter, .festive: 0.8; default: 1 }
    }

    /// The shear: a slow lean, a quicker flutter, and a gust every eleven seconds or so. At
    /// wind 1 the crown travels about 3pt; the monsoon's gale about 8.
    static func bend(_ t: Double, wind: Double) -> CGFloat {
        let gust = pow(max(0, sin(2 * .pi * t / 11.3)), 6)
        return CGFloat(0.0065 * wind * (0.6 * sin(2 * .pi * t / 7.3) + 0.25 * sin(2 * .pi * t / 3.1 + 1) + 0.9 * gust))
    }

    /// One painted leaf. `LoginTree.Leaf` is the web's and checked against it, so the crown's
    /// extra layer lives here, not there.
    struct Blade {
        let at: CGPoint, rotation: Double, scale: CGFloat, variant: Int, c1: Int, c2: Int
        let delay: Double, swayDelay: Double, swayPeriod: Double, swayAngle: Double
        let index: Int
    }

    /// Native only (2026-10-29): each of the web's leaves gets a companion behind it — turned
    /// 28° the other way, a little smaller, a shade darker, growing a beat later and swaying out
    /// of step — so the crown reads full without changing its outline.
    static let crown: [Blade] = {
        let leaves = LoginTree.drawing.leaves
        let back = leaves.enumerated().map { i, l in
            Blade(at: inLeaf(l, 0.12), rotation: l.rotation + (i % 2 == 0 ? 28 : -28), scale: l.scale * 0.92,
                  variant: (l.variant + 1) % 3, c1: min(3, l.c1 + 1), c2: 3, delay: l.delay + 0.06,
                  swayDelay: l.swayDelay + 0.4, swayPeriod: l.swayPeriod * 1.13, swayAngle: l.swayAngle, index: i + 1)
        }
        let front = leaves.enumerated().map { i, l in
            Blade(at: l.at, rotation: l.rotation, scale: l.scale, variant: l.variant, c1: l.c1, c2: l.c2, delay: l.delay,
                  swayDelay: l.swayDelay, swayPeriod: l.swayPeriod, swayAngle: l.swayAngle, index: i)
        }
        return back + front
    }()

    /// Autumn turns four leaves in ten; the rest stay green.
    static func leafPaint(_ b: Blade, _ s: LoginSeason) -> (Color, Color) {
        let i = b.index
        if s == .autumn, (i * 7) % 10 < 4 { let a = (i * 3) % 4; return (autumnColors[a], autumnWash[a]) }
        return (leafColors[b.c1], leafColors[b.c2])
    }

    /// `leafSVG`: the outline in c1 with a whisper of stem ink, the offset wash in c2, then the
    /// veins clipped to the outline (unclipped, they grow grey hairs past the edge).
    static func paintLeaf(_ variant: Int, fill: Color, wash: Color, into c: inout GraphicsContext) {
        let outline = Path(LoginTree.outlines[variant])
        c.fill(outline, with: .color(fill))
        c.stroke(outline, with: .color(stem.opacity(0.17)), lineWidth: 0.7)
        c.fill(Path(LoginTree.washes[variant]).offsetBy(dx: -3, dy: -2.5), with: .color(wash.opacity(0.6)))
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

    // MARK: the seasons

    /// A point inside a leaf's blade, `along` of the way from its stem to its tip (unswayed).
    static func inLeaf(_ l: LoginTree.Leaf, _ along: CGFloat) -> CGPoint {
        let a = l.rotation * .pi / 180, d = 45 * l.scale * along
        return CGPoint(x: l.at.x + d * CGFloat(sin(a)), y: l.at.y - d * CGFloat(cos(a)))
    }

    static func dot(_ p: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }

    static func flower(_ ctx: inout GraphicsContext, at p: CGPoint, r: CGFloat, petal: Color, heart: Color = Color(hex: 0xE3B651)) {
        for k in 0..<5 {
            let a = Double(k) * 2 * .pi / 5 - .pi / 2
            ctx.fill(dot(CGPoint(x: p.x + r * 1.05 * CGFloat(cos(a)), y: p.y + r * 1.05 * CGFloat(sin(a))), r), with: .color(petal))
        }
        ctx.fill(dot(p, r * 0.72), with: .color(heart))
    }

    // festive: a bulb in every third leaf, twinkling out of step, and a star on top
    static let bulbs: [(at: CGPoint, c: Color)] = {
        let hues = [Color(hex: 0xF4C75B), Color(hex: 0xE7884F), Color(hex: 0xD6564B), Color(hex: 0xF7E3A3)]
        return LoginTree.drawing.leaves.enumerated().compactMap { i, l in i % 3 == 0 ? (inLeaf(l, 0.55), hues[(i / 3) % 4]) : nil }
    }()
    static let starAt = CGPoint(x: 196, y: (LoginTree.drawing.leaves.map { inLeaf($0, 1).y }.min() ?? 180) - 6)
    static let star: Path = {
        var p = Path()
        for k in 0..<10 {
            let a = Double(k) * .pi / 5 - .pi / 2, r: CGFloat = k % 2 == 0 ? 9 : 3.8
            let q = CGPoint(x: starAt.x + r * CGFloat(cos(a)), y: starAt.y + r * CGFloat(sin(a)))
            if k == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath()
        return p
    }()

    static func drawLights(_ ctx: inout GraphicsContext, t: Double, still: Bool, fade: Double, open: (Int) -> Bool = { _ in true }, withStar: Bool = true) {
        for (i, b) in bulbs.enumerated() where open(3 * i) {   // bulb i hangs in leaf 3i
            let tw = still ? 1 : 0.62 + 0.38 * sin(t * 2.3 + Double(i) * 1.9)
            ctx.fill(dot(b.at, 9), with: .color(b.c.opacity(0.38 * tw * fade)))
            ctx.fill(dot(b.at, 3.2), with: .color(b.c.opacity((0.6 + 0.4 * tw) * fade)))
        }
        guard withStar else { return }
        let gold = Color(hex: 0xE2B54E)
        ctx.fill(dot(starAt, 13), with: .color(gold.opacity(0.14 * fade)))
        ctx.fill(star, with: .color(gold.opacity(fade)))
        ctx.stroke(star, with: .color(Color(hex: 0xB0862E).opacity(0.6 * fade)), lineWidth: 0.6)
    }

    // spring: blossom out among the leaves
    static let blossomAt: [(at: CGPoint, white: Bool)] = LoginTree.drawing.leaves.enumerated().compactMap { i, l in
        i % 4 == 1 ? (inLeaf(l, 0.8), i % 8 == 1) : nil
    }

    static func drawBlossom(_ ctx: inout GraphicsContext, fade: Double, open: (Int) -> Bool = { _ in true }) {
        var c = ctx
        c.opacity = fade
        for (k, b) in blossomAt.enumerated() where open(4 * k + 1) {   // blossom k sits in leaf 4k+1
            flower(&c, at: b.at, r: 2.2, petal: b.white ? Color(hex: 0xFBF6EE) : Color(hex: 0xEFB1BF)) }
    }

    /// Scattered about the foot, denser near the trunk (two draws averaged).
    static func scatter(_ seed: Int, _ n: Int, spread: Double) -> [(x: CGFloat, y: CGFloat, r: [Double])] {
        var g = LoginTree.RNG(seed)
        return (0..<n).map { _ in
            var x = 195 + (g.next() + g.next() - 1) * spread
            if abs(x - 195) < 16 { x += x < 195 ? -16 : 16 }
            let y = 503 + g.next() * 16
            return (CGFloat(x), CGFloat(y), [g.next(), g.next(), g.next(), g.next()])
        }.sorted { $0.y < $1.y }
    }
    static let fallen = scatter(907, 26, spread: 125)
    static let blooms = scatter(911, 16, spread: 135)
    static let tufts = scatter(919, 12, spread: 140)
    static let puddles: [CGRect] = [CGRect(x: 105, y: 513, width: 48, height: 8), CGRect(x: 240, y: 516, width: 56, height: 9),
                                    CGRect(x: 182, y: 524, width: 40, height: 6)]
    static let drift: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 52, y: 519))
        p.addCurve(to: CGPoint(x: 195, y: 499), control1: CGPoint(x: 92, y: 507), control2: CGPoint(x: 140, y: 500))
        p.addCurve(to: CGPoint(x: 338, y: 519), control1: CGPoint(x: 250, y: 500), control2: CGPoint(x: 300, y: 507))
        p.addCurve(to: CGPoint(x: 52, y: 519), control1: CGPoint(x: 300, y: 525), control2: CGPoint(x: 90, y: 525))
        return p
    }()

    /// `savings`: the Savings tree's lighter ground: no grass, flowers or presents, fewer fallen leaves.
    static func drawGround(_ base: inout GraphicsContext, _ scene: LoginScenery, t: Double, still: Bool, fade: Double, savings: Bool = false, snow: Color = TreeInk.light.snow) {
        var ctx = base
        ctx.opacity = fade
        let s = scene.season
        if !savings, s == .spring || s == .summer || s == .monsoon {
            let blade = Color(hex: s == .summer ? 0x9AA35F : 0x7E9A5A)
            for g in tufts {
                var p = Path()
                for k in 0..<3 {
                    let dx = CGFloat(k - 1) * 2.4, h = CGFloat(6 + g.r[k] * 6), lean = CGFloat(k - 1) * 2.5 + CGFloat(g.r[3] - 0.5) * 3
                    p.move(to: CGPoint(x: g.x + dx, y: g.y))
                    p.addQuadCurve(to: CGPoint(x: g.x + dx + lean, y: g.y - h), control: CGPoint(x: g.x + dx, y: g.y - h * 0.6))
                }
                ctx.stroke(p, with: .color(blade.opacity(0.85)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            }
        }
        if scene.snow {
            ctx.fill(Path(ellipseIn: CGRect(x: 70, y: 516, width: 250, height: 10)), with: .color(Color(hex: 0xBFC9CE).opacity(0.3)))
            ctx.fill(drift, with: .color(snow))
            ctx.stroke(drift, with: .color(Color(hex: 0xC4CDD2).opacity(0.7)), lineWidth: 0.8)
        }
        switch s {
        case .autumn:
            for f in fallen.prefix(savings ? 10 : fallen.count) {
                var c = ctx
                c.translateBy(x: f.x, y: f.y)
                c.scaleBy(x: 1, y: 0.5)                       // lying flat: seen edge-on
                c.rotate(by: .degrees(f.r[0] * 360))
                c.scaleBy(x: 0.2 + f.r[1] * 0.12, y: 0.2 + f.r[1] * 0.12)
                let a = Int(f.r[2] * 4)
                paintLeaf(Int(f.r[3] * 3), fill: autumnColors[a], wash: autumnWash[a], into: &c)
            }
        case .spring where !savings:
            let hues = [Color(hex: 0xEFB1BF), Color(hex: 0xFBF6EE), Color(hex: 0xC4AEDB)]
            for b in blooms {
                let h = CGFloat(5 + b.r[0] * 6), head = CGPoint(x: b.x, y: b.y - h)
                ctx.stroke(Path { $0.move(to: CGPoint(x: b.x, y: b.y)); $0.addLine(to: head) }, with: .color(Color(hex: 0x7E9A5A)), lineWidth: 1)
                flower(&ctx, at: head, r: CGFloat(1.9 + b.r[1] * 0.7), petal: hues[Int(b.r[2] * 3)])
            }
        case .monsoon:
            for (j, r) in puddles.enumerated() {
                ctx.fill(Path(ellipseIn: r), with: .color(Color(hex: 0x95A7AC).opacity(0.38)))
                ctx.fill(Path(ellipseIn: r.insetBy(dx: r.width * 0.3, dy: r.height * 0.35).offsetBy(dx: -r.width * 0.12, dy: -1)),
                         with: .color(.white.opacity(0.22)))
                guard !still else { continue }
                for q in 0..<2 {   // rain landing: rings that open and fade, each at a fresh spot
                    let clock = t * 0.8 + Double(j) * 0.37 + Double(q) * 0.5, n = clock.rounded(.down), p = clock - n
                    let ox = CGFloat(sin(n * 12.9898 + Double(j * 7 + q)) * 0.3) * r.width
                    let w = 2 + 16 * CGFloat(p)
                    ctx.stroke(Path(ellipseIn: CGRect(x: r.midX + ox - w / 2, y: r.midY - w * 0.14, width: w, height: w * 0.28)),
                               with: .color(Color(hex: 0x6F8287).opacity(0.55 * (1 - p))), lineWidth: 0.8)
                }
            }
        case .festive where !savings:
            for g in gifts {
                let r = CGRect(x: g.x, y: g.bottom - g.h, width: g.w, height: g.h)
                let box = Color(hex: g.box), ribbon = Color(hex: g.ribbon), band = max(2.4, g.w * 0.12)
                if g.onGround {
                    ctx.fill(Path(ellipseIn: CGRect(x: r.minX - 3, y: r.maxY - 2.5, width: r.width + 6, height: 5)), with: .color(stem.opacity(0.1)))
                }
                ctx.fill(Path(roundedRect: r, cornerRadius: 1.6), with: .color(box))
                ctx.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: max(3, g.h * 0.18))), with: .color(.black.opacity(0.08)))   // the lid
                ctx.fill(Path(CGRect(x: r.midX - band / 2, y: r.minY, width: band, height: g.h)), with: .color(ribbon))
                ctx.fill(Path(CGRect(x: r.minX, y: r.minY + g.h * 0.42 - band / 2, width: r.width, height: band)), with: .color(ribbon))
                let loop = g.w * 0.26
                for side in [-1.0, 1.0] {
                    ctx.stroke(Path(ellipseIn: CGRect(x: r.midX + CGFloat(side) * loop * 0.55 - loop / 2, y: r.minY - loop * 0.62,
                                                      width: loop, height: loop * 0.7)), with: .color(ribbon), lineWidth: 1.6)
                }
            }
        default: break
        }
    }

    /// Christmas: a pile of presents in the snow, back to front; the cream one sits on the gold.
    static let gifts: [(x: CGFloat, bottom: CGFloat, w: CGFloat, h: CGFloat, box: UInt32, ribbon: UInt32, onGround: Bool)] = [
        (143, 508, 22, 28, 0x4B6B44, 0xE2BE5E, true),
        (214, 507, 30, 19, 0xC9A24A, 0xB5523F, true),
        (220, 488, 17, 13, 0xF2EBDD, 0xB5523F, false),
        (247, 510, 23, 23, 0x6E86A3, 0xF2EBDD, true),
        (115, 513, 28, 21, 0xB5523F, 0xEED9A0, true),
        (271, 515, 17, 14, 0xB5523F, 0xF2EBDD, true),
    ]

    /// The Savings tree's season: one accent, and only on the tree that has grown — a sapling
    /// carries the lights and blossom of its own few leaves, and the star tops a full crown only.
    /// The autumn colours come from `leafPaint`; nothing here removes a leaf.
    static func drawSavingsDressing(_ tree: inout GraphicsContext, _ ground: inout GraphicsContext, _ scene: LoginScenery,
                                    t: Double, still: Bool, clock: Double, snow: Color = TreeInk.light.snow) {
        let leaves = LoginTree.drawing.leaves
        let open: (Int) -> Bool = { i in i < leaves.count && leaves[i].delay + 0.28 <= clock }
        switch scene.season {
        case .spring: drawBlossom(&tree, fade: 1, open: open)
        case .festive: drawLights(&tree, t: t, still: still, fade: 1, open: open, withStar: clock >= SavingsTree.clockFull - 1e-9)
        case .summer: drawButterflies(&ground, t: still ? 3.83 : t, fade: 1, count: 1)   // still: wings open, beside the crown
        default: break
        }
        drawGround(&ground, scene, t: t, still: still, fade: 1, savings: true, snow: snow)
    }

    /// Leaves (or petals) that let go of the canopy, drift down, lie a moment and fade.
    static let fallers: [(leaf: Int, period: Double, phase: Double, spin: Double, drift: Double, c: Int, v: Int)] = {
        var g = LoginTree.RNG(929)
        let n = LoginTree.drawing.leaves.count
        return (0..<6).map { _ in
            (Int(g.next() * Double(n)) % n, 7.5 + g.next() * 4, g.next(), (g.next() - 0.5) * 2.4, 20 + g.next() * 40, Int(g.next() * 4), Int(g.next() * 3))
        }
    }()

    static func drawFallers(_ ctx: inout GraphicsContext, _ s: LoginSeason, t: Double, fade: Double) {
        let count: Int
        switch s { case .autumn: count = 5; case .spring: count = 6; case .monsoon: count = 4; default: return }
        for f in fallers.prefix(count) {
            let clock = t / f.period + f.phase, u = clock - clock.rounded(.down), down = min(1, u / 0.8)
            let start = inLeaf(LoginTree.drawing.leaves[f.leaf], 0.6)
            let drift = s == .monsoon ? f.drift * 2.6 : f.drift * (f.spin > 0 ? 1 : -1)
            let x = start.x + CGFloat(drift * down + 9 * sin(down * .pi * 3 + f.phase * 6))
            let y = start.y + (Self.foot + 3 - start.y) * CGFloat(down)
            var c = ctx
            c.opacity = min(1, u / 0.06, (1 - u) / 0.15) * fade
            c.translateBy(x: x, y: y)
            c.drawLayer { l in
                if s == .spring {
                    l.rotate(by: .degrees(u * 360 * f.spin))
                    l.fill(Path(ellipseIn: CGRect(x: -2.1, y: -1.3, width: 4.2, height: 2.6)), with: .color(Color(hex: 0xEFB1BF)))
                } else {
                    l.rotate(by: .degrees(u * 300 * f.spin + 40 * sin(u * 9)))
                    l.scaleBy(x: 0.24, y: 0.24)
                    let (fill, wash) = s == .autumn ? (autumnColors[f.c], autumnWash[f.c]) : (leafColors[1 + f.c % 2], leafColors[3])
                    paintLeaf(f.v, fill: fill, wash: wash, into: &l)
                }
            }
        }
    }

    /// Summer: two butterflies wandering the canopy.
    static func drawButterflies(_ ctx: inout GraphicsContext, t: Double, fade: Double, count: Int = 2) {
        for (j, hex) in [0xE0A64F, 0xA9B9D6].prefix(count).enumerated() {
            let ph = Double(j) * 2.4
            let x = 195 + 125 * sin(t * 0.21 + ph), y = 330 + 85 * sin(t * 0.34 + ph * 1.7) + 6 * sin(t * 2.1 + ph)
            let flap = CGFloat(0.25 + 0.75 * abs(sin(t * 11 + ph)))
            var c = ctx
            c.opacity = fade
            c.translateBy(x: x, y: y)
            c.rotate(by: .degrees(10 * sin(t * 0.8 + ph)))
            c.scaleBy(x: 1.7, y: 1.7)
            let col = Color(hex: UInt32(hex))
            for side in [-1.0, 1.0] {
                let sd = CGFloat(side)
                c.fill(Path(ellipseIn: CGRect(x: sd * 4.2 * flap - 4.2 * flap, y: -5.5, width: 8.4 * flap, height: 7)), with: .color(col))
                c.fill(Path(ellipseIn: CGRect(x: sd * 3.2 * flap - 3 * flap, y: 0.5, width: 6 * flap, height: 5)), with: .color(col.opacity(0.8)))
            }
            c.fill(Path(roundedRect: CGRect(x: -0.7, y: -4, width: 1.4, height: 8), cornerRadius: 0.7), with: .color(stem))
        }
    }
}

/// What the tree's wood and ground snow are drawn in. The login tree is light in both modes (`.light`, the
/// constants above); the Savings tree and the story's streak card use `.savingsDark` on `bg`. Design 12-30, dark 3.
struct TreeInk: Sendable {
    let bark: Color, ridge: Color, snow: Color
    static let light = TreeInk(bark: Color(hex: 0x3B3428), ridge: Color(hex: 0x5E5344), snow: Color(hex: 0xFCFCFA))   // = TreeArt.bark, bark2
    /// `ink3` trunk and limbs, `ink2` ridge (at 50% where drawn) and snow.
    static let savingsDark = TreeInk(bark: Color(hex: 0xA59D8E), ridge: Color(hex: 0xC4BAA8), snow: Color(hex: 0xC4BAA8))
}

/// The season's sky, full screen behind the tree and the copy: snow, monsoon rain under a low
/// cloud, a summer sun. Nothing for autumn or spring — their weather lives in `TreeArt`.
struct LoginWeather: View {
    let t: Double
    let scene: LoginScenery
    let fade: Double
    let still: Bool

    static let flakes: [[Double]] = { var g = LoginTree.RNG(941); return (0..<110).map { _ in (0..<7).map { _ in g.next() } } }()
    static let drops: [[Double]] = { var g = LoginTree.RNG(953); return (0..<110).map { _ in (0..<5).map { _ in g.next() } } }()

    var body: some View {
        Canvas { ctx, size in
            guard fade > 0 else { return }
            ctx.opacity = fade
            let w = size.width, h = size.height
            switch scene.season {
            case .summer:
                let pulse = still ? 1 : 0.92 + 0.08 * sin(t * 0.5)
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xF7DFA0).opacity(0.5 * pulse), Color(hex: 0xF7DFA0).opacity(0)]),
                    center: CGPoint(x: w * 0.82, y: h * 0.1), startRadius: 0, endRadius: w * 0.7))
            case .monsoon:
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x8E9A9C).opacity(0.28), Color(hex: 0x8E9A9C).opacity(0)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.45)))
                guard !still else { break }
                for d in Self.drops {   // slanted by the gale, the same way the tree bends
                    let len = 12 + d[3] * 10, span = h + 40
                    let y = (d[1] * span + t * (600 + d[2] * 250)).truncatingRemainder(dividingBy: span) - 20
                    let x = d[0] * (w + 120) - 60 + 0.2 * y
                    ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x - 0.2 * len, y: y - len)) },
                               with: .color(Color(hex: 0x6F7E84).opacity(0.18 + d[4] * 0.16)), lineWidth: 1)
                }
            default: break
            }
            guard scene.snow else { return }
            for f in Self.flakes {
                let span = h + 10, r = 1.8 + f[3] * 2.4
                let y = (f[1] * span + t * (18 + f[2] * 24)).truncatingRemainder(dividingBy: span) - 5
                let x = f[0] * w + (6 + f[4] * 12) * sin(t * (0.4 + f[5] * 0.7) + f[6] * 6)
                let p = TreeArt.dot(CGPoint(x: x, y: y), r)
                ctx.fill(p, with: .color(.white.opacity(0.95)))
                ctx.stroke(p, with: .color(Color(hex: 0xA9B4B9).opacity(0.4)), lineWidth: 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The app icon as a coin (coin-forest, decided 2026-10-28): the landing tree's leaf on a stem,
/// on forest green — drawn from `LoginTree`'s own leaf so it stays sharp at any size. Geometry is
/// design/icon-concepts/coin-forest.svg's (1024 square), clipped to a circle.
struct JadeCoin: View {
    var size: CGFloat = 72

    var body: some View {
        Canvas { ctx, sz in
            ctx.clip(to: Path(ellipseIn: CGRect(origin: .zero, size: sz)))
            ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x5A7264), Color(hex: 0x3F5147)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: sz.height)))
            ctx.scaleBy(x: sz.width / 1024, y: sz.height / 1024)
            var stem = Path()
            stem.move(to: CGPoint(x: 512, y: 812))
            stem.addCurve(to: CGPoint(x: 506, y: 742), control1: CGPoint(x: 512, y: 780), control2: CGPoint(x: 510, y: 760))
            ctx.stroke(stem, with: .color(Color(hex: 0xE9E4D6)), style: StrokeStyle(lineWidth: 30, lineCap: .round))
            var leaf = ctx
            leaf.translateBy(x: 506, y: 742)
            leaf.scaleBy(x: 8, y: 8)
            TreeArt.paintLeaf(0, fill: TreeArt.leafColors[0], wash: TreeArt.leafColors[1], into: &leaf)
        }
        .frame(width: size, height: size)
        .shadow(color: Color(hex: 0x1E2C22).opacity(0.18), radius: size * 0.08, y: size * 0.04)
        .accessibilityHidden(true)
    }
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
