import Testing
import Foundation
@testable import JadeCore

// History's sections use the Overview's card layout (order + hidden), saved the same tolerant way.
struct HistoryCardsTests {
    @Test func standardIsTodaysLayout() {
        #expect(HistoryCards.standard.visible == [.overTime, .incomeVsSpending, .compare, .cycle, .whereItGoes, .byMerchant, .transactions])
    }
    @Test func hideMoveAndRoundTrip() throws {
        var c = HistoryCards.standard
        c.toggle(.compare); c.move(6, by: -1)
        #expect(c.visible == [.overTime, .incomeVsSpending, .cycle, .whereItGoes, .transactions, .byMerchant])
        #expect(HistoryCards(json: try JSONEncoder().encode(c)) == c)
        // an unknown key from another build is skipped; missing ones come back visible at the end
        let odd = HistoryCards(json: Data(#"{"order":["transactions","weather"],"off":["cycle"]}"#.utf8))
        #expect(odd.order.first == .transactions && odd.order.count == 7 && !odd.isOn(.cycle))
    }
}
