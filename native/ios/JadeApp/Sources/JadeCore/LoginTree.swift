import Foundation
import CoreGraphics

// CGPath is immutable once built, so the shared paths below are marked nonisolated(unsafe).
/// The login screen’s tree, ported from the generator in web/index.html ("the tree", itself
/// from design/mockups/06-getstarted-grove.html, 2026-08-08). Same limbs, same seeds, same
/// leaves: the geometry is computed here once, and `TreeArt` (JadeUI) paints and animates it.
/// Coordinates are the web's authored 390-wide space; the drawing's box is y 152–560.
public enum LoginTree {
    public static let viewBox = CGRect(x: 0, y: 152, width: 390, height: 408)
    /// `--sp`: every duration and delay is multiplied by it.
    public static let pace = 1.32

    /// `rng(seed)`, bit for bit: JS multiplies in doubles (losing the low bits past 2^53) and
    /// `& 0x7fffffff` takes ToInt32 of that double — both are reproduced, not "fixed".
    public struct RNG {
        var s: Double
        public init(_ seed: Int) { s = Double(UInt32(truncatingIfNeeded: seed) == 0 ? 1 : UInt32(truncatingIfNeeded: seed)) }
        public mutating func next() -> Double {
            let v = s * 1103515245 + 12345
            let m = v.truncatingRemainder(dividingBy: 4294967296)
            s = Double(UInt64(m < 0 ? m + 4294967296 : m) & 0x7fffffff)
            return s / 0x7fffffff
        }
    }

    // MARK: path data

    public enum Cmd: Equatable { case move(CGPoint), line(CGPoint), cubic(CGPoint, CGPoint, CGPoint), quad(CGPoint, CGPoint), close }

    /// Absolute M/L/C/Q/Z only — all the tree's own paths use. Numbers run together the SVG
    /// way ("C-12-5 -26-8").
    public static func parse(_ d: String) -> [Cmd] {
        let re = try! NSRegularExpression(pattern: #"[MLCQZ]|-?(?:\d+\.?\d*|\.\d+)"#)
        let toks = re.matches(in: d, range: NSRange(d.startIndex..., in: d)).map { String(d[Range($0.range, in: d)!]) }
        var out: [Cmd] = [], i = 0, cmd = "M"
        func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(toks[i])!) }
        func pt() -> CGPoint { let x = num(); return CGPoint(x: x, y: num()) }
        while i < toks.count {
            if Double(toks[i]) == nil { cmd = toks[i]; i += 1 }
            switch cmd {
            case "M": out.append(.move(pt())); cmd = "L"
            case "L": out.append(.line(pt()))
            case "C": out.append(.cubic(pt(), pt(), pt()))
            case "Q": out.append(.quad(pt(), pt()))
            default: out.append(.close)
            }
        }
        return out
    }

    public static func cgPath(_ cmds: [Cmd]) -> CGPath {
        let p = CGMutablePath()
        for c in cmds {
            switch c {
            case .move(let a): p.move(to: a)
            case .line(let a): p.addLine(to: a)
            case .cubic(let a, let b, let e): p.addCurve(to: e, control1: a, control2: b)
            case .quad(let a, let e): p.addQuadCurve(to: e, control: a)
            case .close: p.closeSubpath()
            }
        }
        return p
    }

    /// `samplePath`: n+1 points at equal arc length along a single cubic (`getPointAtLength`).
    static func sample(_ d: String, n: Int, dx: CGFloat, dy: CGFloat) -> (pts: [CGPoint], length: CGFloat) {
        guard case .move(let p0)? = parse(d).first, case .cubic(let c1, let c2, let p3)? = parse(d).dropFirst().first else { return ([], 0) }
        func at(_ t: CGFloat) -> CGPoint {
            let u = 1 - t
            return CGPoint(x: u*u*u*p0.x + 3*u*u*t*c1.x + 3*u*t*t*c2.x + t*t*t*p3.x,
                           y: u*u*u*p0.y + 3*u*u*t*c1.y + 3*u*t*t*c2.y + t*t*t*p3.y)
        }
        let fine = 2000
        var dense = [p0], cum: [CGFloat] = [0]
        for k in 1...fine {
            let q = at(CGFloat(k) / CGFloat(fine))
            cum.append(cum.last! + hypot(q.x - dense.last!.x, q.y - dense.last!.y)); dense.append(q)
        }
        let L = cum.last!
        var out: [CGPoint] = [], j = 0
        for i in 0...n {
            let target = L * CGFloat(i) / CGFloat(n)
            while j < fine && cum[j + 1] < target { j += 1 }
            let seg = j < fine ? cum[j + 1] - cum[j] : 0
            let f = seg > 0 ? (target - cum[j]) / seg : 0
            let a = dense[j], b = dense[min(fine, j + 1)]
            out.append(CGPoint(x: a.x + (b.x - a.x) * f + dx, y: a.y + (b.y - a.y) * f + dy))
        }
        return (out, L)
    }

    /// `ribbon`: up one side at the half-width there (concave taper, ^1.4), round the tip, back.
    static func ribbon(_ pts: [CGPoint], w0: CGFloat, w1: CGFloat) -> CGPath {
        let n = pts.count - 1
        var L: [CGPoint] = [], R: [CGPoint] = []
        for i in 0...n {
            let a = pts[max(0, i - 1)], b = pts[min(n, i + 1)]
            var ux = b.x - a.x, uy = b.y - a.y
            let m = hypot(ux, uy) == 0 ? 1 : hypot(ux, uy); ux /= m; uy /= m
            let hw = (w1 + (w0 - w1) * pow(1 - CGFloat(i) / CGFloat(n), 1.4)) / 2
            L.append(CGPoint(x: pts[i].x - uy * hw, y: pts[i].y + ux * hw))
            R.append(CGPoint(x: pts[i].x + uy * hw, y: pts[i].y - ux * hw))
        }
        let p = CGMutablePath()
        p.move(to: L[0]); for i in 1...n { p.addLine(to: L[i]) }
        // the round tip: the half circle that bulges forward, past the last sample
        let c = pts[n], a0 = atan2(L[n].y - c.y, L[n].x - c.x)
        let a = pts[max(0, n - 1)], fwd = atan2(c.y - a.y, c.x - a.x)
        var mid = a0 + .pi / 2
        if cos(mid - fwd) < 0 { mid = a0 - .pi / 2 }
        for k in 1...10 {
            let ang = a0 + 2 * (mid - a0) * CGFloat(k) / 10
            p.addLine(to: CGPoint(x: c.x + w1 / 2 * cos(ang), y: c.y + w1 / 2 * sin(ang)))
        }
        for i in stride(from: n - 1, through: 0, by: -1) { p.addLine(to: R[i]) }
        p.closeSubpath()
        return p
    }

    // MARK: the drawing

    public struct Limb {
        public let ribbon: CGPath
        /// The growth mask's centreline (`polyline(pts)`) and its stroke width.
        public let spine: CGPath
        public let maskWidth: CGFloat
        /// Seconds, before `pace`.
        public let delay: Double, duration: Double
    }

    public struct Leaf {
        public let at: CGPoint
        public let rotation: Double        // degrees
        public let scale: CGFloat          // len / 52
        public let variant: Int            // OUTLINE / WASH index
        public let c1: Int, c2: Int        // lf-1…4 as 0…3
        public let delay: Double           // `--dl`, before pace
        public let swayPeriod: Double      // `--sd`
        public let swayDelay: Double       // `--sdl2` — NOT paced, as on the web
        public let swayAngle: Double       // `--sa`, degrees
    }

    struct Spec { var on: Int? = nil; var at: CGFloat = 0; let d: String; let n: Int; let len, lean, w0, w1, t0, t1, dl, spread: Double; let seed: Int }

    /// `TREE`, in paint order.
    static let specs: [Spec] = [
        Spec(d: "M192 436 C 160 420, 132 404, 104 372", n: 3, len: 26, lean: 58, w0: 11, w1: 2.6, t0: 0.62, t1: 1, dl: 0.34, spread: 0.30, seed: 13),
        Spec(d: "M200 424 C 230 410, 258 396, 286 366", n: 3, len: 26, lean: 58, w0: 11, w1: 2.6, t0: 0.62, t1: 1, dl: 0.40, spread: 0.30, seed: 29),
        Spec(d: "M193 392 C 172 366, 152 344, 130 314", n: 3, len: 26, lean: 58, w0: 8, w1: 2.3, t0: 0.62, t1: 1, dl: 0.46, spread: 0.30, seed: 43),
        Spec(d: "M198 382 C 218 356, 238 336, 262 306", n: 3, len: 26, lean: 58, w0: 8, w1: 2.3, t0: 0.62, t1: 1, dl: 0.52, spread: 0.30, seed: 59),
        Spec(d: "M195 386 C 193 340, 194 300, 196 268", n: 2, len: 24, lean: 58, w0: 8.5, w1: 2.2, t0: 0.74, t1: 1, dl: 0.44, spread: 0.24, seed: 73),
        Spec(on: 0, at: 0.80, d: "M110 380 C 96 352, 88 330, 86 300", n: 6, len: 30, lean: 64, w0: 4.5, w1: 1.2, t0: 0.14, t1: 1, dl: 0.72, spread: 0.46, seed: 101),
        Spec(on: 0, at: 0.50, d: "M132 400 C 120 378, 112 358, 110 334", n: 5, len: 28, lean: 64, w0: 4.5, w1: 1.2, t0: 0.16, t1: 1, dl: 0.78, spread: 0.42, seed: 107),
        Spec(on: 1, at: 0.80, d: "M280 374 C 294 348, 302 326, 304 296", n: 6, len: 30, lean: 64, w0: 4.5, w1: 1.2, t0: 0.14, t1: 1, dl: 0.75, spread: 0.46, seed: 113),
        Spec(on: 1, at: 0.50, d: "M258 398 C 270 376, 278 356, 280 332", n: 5, len: 28, lean: 64, w0: 4.5, w1: 1.2, t0: 0.16, t1: 1, dl: 0.81, spread: 0.42, seed: 127),
        Spec(on: 2, at: 0.78, d: "M136 322 C 124 298, 118 276, 120 250", n: 6, len: 30, lean: 64, w0: 4, w1: 1.2, t0: 0.14, t1: 1, dl: 0.84, spread: 0.46, seed: 131),
        Spec(on: 2, at: 0.48, d: "M152 344 C 148 320, 150 302, 158 282", n: 5, len: 28, lean: 64, w0: 4, w1: 1.2, t0: 0.16, t1: 1, dl: 0.90, spread: 0.42, seed: 139),
        Spec(on: 3, at: 0.78, d: "M256 314 C 268 290, 274 268, 272 242", n: 6, len: 30, lean: 64, w0: 4, w1: 1.2, t0: 0.14, t1: 1, dl: 0.87, spread: 0.46, seed: 149),
        Spec(on: 3, at: 0.48, d: "M238 336 C 244 312, 246 294, 240 274", n: 5, len: 28, lean: 64, w0: 4, w1: 1.2, t0: 0.16, t1: 1, dl: 0.93, spread: 0.42, seed: 151),
        Spec(on: 4, at: 0.60, d: "M195 300 C 184 276, 176 254, 178 224", n: 5, len: 28, lean: 66, w0: 3.5, w1: 1.1, t0: 0.16, t1: 1, dl: 0.96, spread: 0.42, seed: 163),
        Spec(on: 4, at: 0.66, d: "M195 296 C 206 272, 214 250, 212 220", n: 5, len: 28, lean: 66, w0: 3.5, w1: 1.1, t0: 0.16, t1: 1, dl: 1.00, spread: 0.42, seed: 173),
        Spec(on: 4, at: 1, d: "M196 268 C 194 246, 194 224, 196 200", n: 5, len: 26, lean: 70, w0: 3.2, w1: 1.1, t0: 0.16, t1: 1, dl: 1.04, spread: 0.40, seed: 181),
    ]

    nonisolated(unsafe) public static let outlines = [
        "M0 0 C-12-5 -26-8 -33-19 C-40-30 -37-42 -26-47 C-19-50 -13-45 -11-50 C-7-58 7-58 11-50 C13-45 19-50 26-47 C37-42 40-30 33-19 C26-8 12-5 0 0 Z",
        "M0 0 C-14-4 -30-11 -33-24 C-36-38 -25-49 -12-48 C-5-48 -6-54 1-52 C14-49 29-42 31-27 C33-13 14-5 0 0 Z",
        "M0 0 C-10-8 -25-13 -27-27 C-29-41 -18-51 -3-51 C13-51 28-41 26-26 C24-12 11-8 0 0 Z",
    ].map { cgPath(parse($0)) }
    nonisolated(unsafe) public static let washes = [
        "M-2-4 C-11-9 -21-13 -26-21 C-32-30 -29-39 -20-43 C-14-46 -10-41 -8-45 C-5-51 5-51 8-45 C10-41 15-46 21-43 C29-39 32-30 26-21 C21-13 8-9 -2-4 Z",
        "M-2-5 C-13-8 -25-14 -27-25 C-30-36 -21-44 -10-43 C-4-43 -5-48 1-46 C12-43 24-37 26-25 C27-14 11-9 -2-5 Z",
        "M-1-5 C-9-12 -21-16 -23-27 C-25-38 -16-45 -3-45 C10-45 23-37 21-25 C19-13 9-12 -1-5 Z",
    ].map { cgPath(parse($0)) }
    /// `leafSVG`'s veins: the midrib (width 1.6, 34%) and four pairs (0.9, 24%), in leaf space.
    nonisolated(unsafe) public static let midrib = cgPath(parse("M0 -2 Q1 -26 0 -45"))
    nonisolated(unsafe) public static let veinPairs: CGPath = {
        let p = CGMutablePath()
        for k in 0..<4 {
            let y = -11 - Double(k) * 9.5, sp = 10 + Double(k) * 3.4, dy = y - 8 - Double(k) * 1.6
            for s in [-1.0, 1.0] {
                p.move(to: CGPoint(x: 0, y: y))
                p.addQuadCurve(to: CGPoint(x: s * sp, y: dy), control: CGPoint(x: s * sp * 0.55, y: y - 3))
            }
        }
        return p
    }()

    nonisolated(unsafe) public static let trunk = cgPath(parse("M174 509 C 179 497, 181 492, 183 480 C 186 452, 188 424, 190 396 C 191.4 382, 192.6 374, 193.4 366 L 197.6 366 C 198.6 374, 200 382, 202 396 C 204 424, 206 452, 209 480 C 211 492, 213 497, 217 509 Z"))
    /// The lit ridge: stroked bark-2, width 3.6, round caps, 50%.
    nonisolated(unsafe) public static let ridge = cgPath(parse("M186 496 C 189 458, 191 420, 193 380 C 194 362, 195 352, 196 346"))
    /// `.trunk-in`'s transform origin: the bottom centre of the trunk's fill box.
    public static let trunkOrigin = CGPoint(x: 195.5, y: 509)

    /// `frond` + `paint`, run once.
    nonisolated(unsafe) public static let drawing: (limbs: [Limb], leaves: [Leaf]) = {
        var geo: [[CGPoint]] = [], limbs: [Limb] = [], leaves: [Leaf] = []
        for s in specs {
            var dx: CGFloat = 0, dy: CGFloat = 0
            if let on = s.on, on < geo.count, case .move(let st)? = parse(s.d).first {
                let pp = geo[on], at = pp[min(pp.count - 1, Int(jsRound(Double(s.at) * Double(pp.count - 1))))]
                dx = at.x - st.x; dy = at.y - st.y
            }
            let (pts, L) = sample(s.d, n: 44, dx: dx, dy: dy)
            geo.append(pts)
            let spine = CGMutablePath(); spine.addLines(between: pts)
            limbs.append(Limb(ribbon: ribbon(pts, w0: s.w0, w1: s.w1), spine: spine, maskWidth: s.w0 + 4,
                              delay: s.dl, duration: fixed(0.7 + Double(L) / 950, 2)))
            var r = RNG(s.seed)
            let n = pts.count - 1
            for k in 0..<s.n {
                let q = s.n == 1 ? 1 : Double(k) / Double(s.n - 1)
                let t = s.t0 + (s.t1 - s.t0) * q
                let i = min(n, Int(jsRound(t * Double(n))))
                let pa = pts[max(0, i - 1)], p2 = pts[min(n, i + 1)]
                let th = atan2(Double(p2.y - pa.y), Double(p2.x - pa.x)) * 180 / .pi
                let side: Double = k % 2 == 1 ? 1 : -1
                let len = s.len * (1 - q * 0.34) * (0.86 + r.next() * 0.3)
                let rot = th + side * s.lean + 90 + (r.next() - 0.5) * 18
                let shade = Int(r.next() * 6)
                let dl = fixed(s.dl + 0.5 + q * s.spread, 2)
                let sd = fixed(5.4 + r.next() * 3.4, 1)
                let sdl2 = fixed(dl - r.next() * 2, 2)
                let sa = fixed(1.6 + r.next() * 2.2, 1)
                let variant = Int(r.next() * 3)
                leaves.append(Leaf(at: pts[i], rotation: rot, scale: CGFloat(fixed(len / 52, 3)), variant: variant,
                                   c1: [0, 1, 2, 1, 3, 2][shade], c2: [2, 3, 3, 2, 3, 1][shade],
                                   delay: dl, swayPeriod: sd, swayDelay: sdl2, swayAngle: sa))
            }
        }
        return (limbs, leaves)
    }()

    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
    /// `x.toFixed(d)` read back as a number, the way the CSS custom properties carry it. JS rounds
    /// the double's EXACT value with ties away from zero (1.625 → "1.63"); `%.2f` would round a
    /// tie to even, so the exact expansion is printed and rounded by hand.
    static func fixed(_ x: Double, _ d: Int) -> Double {
        let digits = Array(String(format: "%.\(d + 25)f", abs(x)))
        let cut = digits.firstIndex(of: ".")! + d + 1
        var v = Double(String(digits[..<cut]))!
        if digits[cut] >= "5" { v += pow(10, -Double(d)) }
        return (x < 0 ? -1 : 1) * Double(String(format: "%.\(d)f", v))!
    }
}
