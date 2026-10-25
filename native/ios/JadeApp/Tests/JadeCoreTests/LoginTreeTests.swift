import Testing
import Foundation
import CoreGraphics
@testable import JadeCore

// The login screen's tree against login_tree_vectors.json — the real web/index.html painted
// by headless Chrome (scratchpad/gen_login_tree_vectors.mjs). Positions to 0.15pt and angles
// to 0.2°: the browser's getPointAtLength and ours differ in the last decimal, and the DOM
// carries one decimal. Seeds, shades, shapes and timings are exact.
struct LoginTreeTests {
    struct Vectors: Decodable {
        struct Limb: Decodable { let x0, y0, x1, y1, width, seg, delay, duration: Double }
        struct Leaf: Decodable { let x, y, rot, scale: Double; let variant: Int; let dl, sd, sdl2, sa: Double; let c1, c2: Int }
        let limbs: [Limb]; let leaves: [Leaf]
    }
    static let v: Vectors = {
        let url = Bundle.module.url(forResource: "login_tree_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }()

    @Test("rng matches the JS LCG, double rounding included")
    func rng() {
        var r = LoginTree.RNG(13)
        let want = [0.6802420330607528, 0.42278838177341427, 0.47859263442391187, 0.9855725769817701, 0.24687457096151755]
        for w in want { #expect(r.next() == w) }
        var r2 = LoginTree.RNG(181)
        #expect(r2.next() == 0.009449397218157256)
    }

    @Test("every limb starts, ends and times as the web's")
    func limbs() {
        let got = LoginTree.drawing.limbs
        #expect(got.count == Self.v.limbs.count)
        for (g, w) in zip(got, Self.v.limbs) {
            var pts: [CGPoint] = []
            g.spine.applyWithBlock { e in
                if e.pointee.type == .moveToPoint || e.pointee.type == .addLineToPoint { pts.append(e.pointee.points[0]) }
            }
            #expect(abs(pts.first!.x - w.x0) < 0.15 && abs(pts.first!.y - w.y0) < 0.15)
            #expect(abs(pts.last!.x - w.x1) < 0.15 && abs(pts.last!.y - w.y1) < 0.15)
            #expect(Double(g.maskWidth) == w.width && g.delay == w.delay && g.duration == w.duration)
        }
    }

    @Test("all 73 leaves: place, angle, size, shape, shade and timings")
    func leaves() {
        let got = LoginTree.drawing.leaves
        #expect(got.count == 73 && Self.v.leaves.count == 73)
        for (i, (g, w)) in zip(got, Self.v.leaves).enumerated() {
            #expect(abs(g.at.x - w.x) < 0.15 && abs(g.at.y - w.y) < 0.15, "leaf \(i) at")
            #expect(abs(g.rotation - w.rot) < 0.2, "leaf \(i) rot \(g.rotation) vs \(w.rot)")
            #expect(Double(g.scale) == w.scale && g.variant == w.variant && g.c1 == w.c1 && g.c2 == w.c2, "leaf \(i)")
            #expect(g.delay == w.dl && g.swayPeriod == w.sd && g.swayDelay == w.sdl2 && g.swayAngle == w.sa, "leaf \(i) timing \(g.delay) \(g.swayPeriod) \(g.swayDelay) \(g.swayAngle) vs \(w.dl) \(w.sd) \(w.sdl2) \(w.sa)")
        }
    }
}
