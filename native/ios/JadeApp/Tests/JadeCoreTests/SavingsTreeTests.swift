import Testing
@testable import JadeCore

/// Android's SavingsTreeTest asserts the same values.
struct SavingsTreeTests {
    @Test func growthEnds() {
        #expect(SavingsTree.growth(0) == .init(clock: 1.2, scale: 0.62))
        #expect(SavingsTree.growth(1) == .init(clock: 2.25, scale: 1))
        #expect(SavingsTree.growth(-3) == SavingsTree.growth(0))
        #expect(SavingsTree.growth(7) == SavingsTree.growth(1))
        #expect(SavingsTree.growth(.nan) == SavingsTree.growth(0))
    }

    @Test func growthMiddle() {
        let g = SavingsTree.growth(0.5)
        #expect(abs(g.clock - 1.725) < 1e-9)
        #expect(abs(g.scale - 0.81) < 1e-9)
    }

    /// The sapling is never bare: some leaf is fully open at the floor clock.
    @Test func saplingHasLeaves() {
        let open = LoginTree.drawing.leaves.filter { $0.delay + 0.28 <= SavingsTree.clockFloor }.count
        #expect(open >= 2)
    }

    /// At the full clock every leaf is open and every limb grown.
    @Test func fullClockIsFull() {
        #expect(LoginTree.drawing.leaves.allSatisfy { $0.delay + 0.28 <= SavingsTree.clockFull })
        #expect(LoginTree.drawing.limbs.allSatisfy { $0.delay + $0.duration <= SavingsTree.clockFull })
    }

    @Test func changeIsInCash() {
        #expect(SavingsTree.change(lastCash: nil, nowCash: 3000, currency: "EUR") == .first)
        #expect(SavingsTree.change(lastCash: 3000, nowCash: 3009, currency: "EUR") == .same)
        #expect(SavingsTree.change(lastCash: 3000, nowCash: 3011, currency: "EUR") == .grew)
        #expect(SavingsTree.change(lastCash: 3000, nowCash: 2989, currency: "EUR") == .shrank)
        #expect(SavingsTree.change(lastCash: .nan, nowCash: 3000, currency: "EUR") == .first)
        // currency-scaled: €10 is about 110 DKK... threshold follows FX.threshold
        #expect(SavingsTree.change(lastCash: 3000, nowCash: 3000 + FX.threshold(10, currency: "DKK") * 0.9, currency: "DKK") == .same)
    }
}
