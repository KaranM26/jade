import Testing
import Foundation
@testable import JadeCore

// A5: the expense link only pre-fills, and only with values it can stand behind.
struct DeepLinkTests {
    func parse(_ s: String) -> DeepLink? { DeepLink.parse(URL(string: s)!) }

    @Test("amount and note come through; a comma is the decimal point")
    func basic() {
        #expect(parse("com.karan.finly://add-expense?amount=12,50&note=Coffee%20at%20Aida") == .addExpense(amount: 12.5, note: "Coffee at Aida"))
        #expect(parse("com.karan.finly://add-expense?amount=7.2") == .addExpense(amount: 7.2, note: ""))
        #expect(parse("com.karan.finly://add-expense?merchant=Billa") == .addExpense(amount: nil, note: "Billa"))
        #expect(parse("COM.KARAN.FINLY://ADD-EXPENSE?Amount=3") == .addExpense(amount: 3, note: ""))
    }

    @Test("an amount it cannot stand behind is dropped, never guessed")
    func badAmounts() {
        for a in ["0", "-5", "1e3", "abc", "1.234,56", "12.345", "1,2,3", "1000000", "NaN", "", "%20"] {
            #expect(parse("com.karan.finly://add-expense?amount=\(a)") == .addExpense(amount: nil, note: ""), "\(a)")
        }
        #expect(parse("com.karan.finly://add-expense?amount=999999.99") == .addExpense(amount: 999999.99, note: ""))
    }

    @Test("the note is one printable line of at most 80 characters")
    func note() {
        #expect(parse("com.karan.finly://add-expense?note=a%0Ab%09c") == .addExpense(amount: nil, note: "abc"))
        let long = String(repeating: "x", count: 120)
        #expect(parse("com.karan.finly://add-expense?note=\(long)") == .addExpense(amount: nil, note: String(repeating: "x", count: 80)))
    }

    @Test("other schemes, hosts and the bank's return are not expense links")
    func others() {
        #expect(parse("com.karan.finly://bank-callback?code=abc") == nil)
        #expect(parse("https://add-expense?amount=3") == nil)
        #expect(parse("jade://add-expense?amount=3") == nil)
    }
}
