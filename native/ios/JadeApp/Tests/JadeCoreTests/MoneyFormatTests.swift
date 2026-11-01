import Testing
import Foundation
@testable import JadeCore

// Numbers on screen follow the phone's number format; the rounding stays the web's toFixed.
struct MoneyFormatTests {
    @Test func plainWithoutALocale() {
        #expect(Money.num(2470, 0, locale: nil) == "2470")
        #expect(Money.num(1560.5, 2, locale: nil) == "1560.50")
        #expect(Money.num(12.5, 0, locale: nil) == "13")             // toFixed's tie rounds up
    }
    @Test func groupingAndDecimalMarkByRegion() {
        #expect(Money.num(1560.5, 2, locale: Locale(identifier: "de_DE")) == "1.560,50")
        #expect(Money.num(1560.5, 2, locale: Locale(identifier: "en_US")) == "1,560.50")
        #expect(Money.num(2470, 0, locale: Locale(identifier: "en_AT")) == "2.470")
        #expect(Money.num(1234567, 0, locale: Locale(identifier: "en_IN")) == "12,34,567")
        #expect(Money.num(999, 0, locale: Locale(identifier: "de_DE")) == "999")
    }
    @Test func roundingIsStillTheWebs() {
        // 1.005 is really 1.00499…: toFixed(2) gives 1.00, and the locale must not re-round it
        #expect(Money.num(1.005, 2, locale: Locale(identifier: "de_DE")) == "1,00")
        #expect(Money.num(2.5, 0, locale: Locale(identifier: "de_DE")) == "3")
        #expect(Money.num(-24.4, 0, locale: Locale(identifier: "en_US")) == "-24")
    }
}
