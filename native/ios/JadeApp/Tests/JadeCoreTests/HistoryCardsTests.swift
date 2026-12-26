import Testing
import Foundation
@testable import JadeCore

// History's sections use the Overview's card layout (order + hidden), saved the same tolerant way.
struct HistoryCardsTests {
    @Test func standardIsTodaysLayout() {
        // Flow 16 H1: the month, where it went, the payments, then the four charts
        #expect(HistoryCards.standard.visible == [.cycle, .whereItGoes, .transactions, .incomeVsSpending, .overTime, .compare, .byMerchant])
    }
    @Test func hideMoveAndRoundTrip() throws {
        var c = HistoryCards.standard
        c.toggle(.compare); c.move(6, by: -1)
        #expect(c.visible == [.cycle, .whereItGoes, .transactions, .incomeVsSpending, .overTime, .byMerchant])
        #expect(HistoryCards(json: try JSONEncoder().encode(c)) == c)
        // an unknown key from another build is skipped; missing ones come back visible at the end
        let odd = HistoryCards(json: Data(#"{"order":["transactions","weather"],"off":["cycle"]}"#.utf8))
        #expect(odd.order.first == .transactions && odd.order.count == 7 && !odd.isOn(.cycle))
    }
}
