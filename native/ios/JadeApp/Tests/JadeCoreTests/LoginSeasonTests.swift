import Testing
import Foundation
@testable import JadeCore

struct LoginSeasonTests {
    @Test func northern() {
        #expect(LoginSeason.on(month: 10, day: 29, region: "DE") == .autumn)
        #expect(LoginSeason.on(month: 4, day: 1, region: "DE") == .spring)
        #expect(LoginSeason.on(month: 7, day: 1, region: "GB") == .summer)
        #expect(LoginSeason.on(month: 2, day: 10, region: "DE") == .winter)
        #expect(LoginSeason.on(month: 1, day: 7, region: "DE") == .winter)
        #expect(LoginSeason.on(month: 3, day: 1, region: nil) == .spring)
    }
    @Test func festiveEverywhere() {
        for r in ["DE", "IN", "AU", nil] as [String?] {
            #expect(LoginSeason.on(month: 12, day: 1, region: r) == .festive)
            #expect(LoginSeason.on(month: 1, day: 6, region: r) == .festive)
        }
        #expect(LoginSeason.snows(.festive, region: "de"))
        #expect(!LoginSeason.snows(.festive, region: "AU"))
        #expect(!LoginSeason.snows(.festive, region: "IN"))
        #expect(!LoginSeason.snows(.autumn, region: "DE"))
    }
    @Test func monsoon() {
        #expect(LoginSeason.on(month: 6, day: 1, region: "IN") == .monsoon)
        #expect(LoginSeason.on(month: 9, day: 30, region: "in") == .monsoon)
        #expect(LoginSeason.on(month: 10, day: 1, region: "IN") == .autumn)
        #expect(LoginSeason.on(month: 4, day: 1, region: "IN") == .summer)
        #expect(LoginSeason.on(month: 2, day: 1, region: "IN") == .spring)
        #expect(LoginSeason.on(month: 7, day: 1, region: "DE") == .summer)
    }
    @Test func southern() {
        #expect(LoginSeason.on(month: 7, day: 1, region: "AU") == .winter)
        #expect(LoginSeason.on(month: 10, day: 29, region: "AU") == .spring)
        #expect(LoginSeason.on(month: 2, day: 1, region: "NZ") == .summer)
        #expect(LoginSeason.on(month: 4, day: 1, region: "AR") == .autumn)
    }
}
