import Testing
@testable import JadeCore

/// Android's TypedTest asserts the same values (D1 vectors, company/reports/founder/2026-11-24-package-a).
struct TypedTests {
    @Test func amounts() {
        let v: [(String, Double)] = [("2600", 2600), ("2.600", 2600), ("2,600", 2600), ("1.200,50", 1200.5), ("1,200.50", 1200.5),
                                     ("12,50", 12.5), ("12.50", 12.5), ("2 600", 2600), ("€2.600", 2600), ("1'200", 1200),
                                     ("0,5", 0.5), (".5", 0.5), ("", 0), ("abc", 0), ("-240", 0), ("(240)", 0)]
        for (s, x) in v { #expect(Typed.amount(s) == x, "\(s)") }
    }
    @Test func signed() {
        #expect(Typed.signed("-240") == -240)
        #expect(Typed.signed("\u{2212}240") == -240)
        #expect(Typed.signed("(240)") == -240)
        #expect(Typed.signed("1.200,50") == 1200.5)
        #expect(Typed.signed("") == 0)
    }
    @Test func days() {
        #expect(Typed.days("14") == 14)
        #expect(Typed.days("9999999999999999999999999") == nil)
        #expect(Typed.days("") == nil)
        #expect(Typed.days("7 days") == 7)
    }
    @Test func prefillReadsBack() {
        for x in [1.125, 12.345, 999.999, 0.125, 2600, 1200.5, -240, 0] {
            #expect(Typed.signed(Typed.prefill(x)) == (x * 100).rounded() / 100, "\(x)")
        }
        #expect(Typed.prefill(1.125) == "1.13")
        #expect(Typed.prefill(2600) == "2600")
    }
}
