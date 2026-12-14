import Testing
import Foundation
@testable import JadeCore

// Flow 05 §3. The contract under test is the button: whatever `route` says
// is what the user sees before submitting, so a wrong `.ask` spends a chat
// and a wrong `.search` swallows a question.

struct AskBarTests {

    static let index = AskBar.SearchIndex(
        merchants: ["BILLA DANKT 1234", "Cafe Central Wien", "Spotify AB", "Betriebskosten Hausverwaltung"],
        categoryNames: ["groceries", "eating_out", "subscriptions", "Residence permit"])

    func route(_ s: String) -> AskBar.Route { AskBar.route(s, index: Self.index) }

    @Test("inside a conversation every reply asks Jade, even one that names a merchant")
    func inThread() {
        let r = { (s: String) in AskBar.route(s, index: Self.index, inThread: true) }
        #expect(route("Thanks") == .noMatch)        // the bug: a fresh bar reads this as a failed lookup
        #expect(r("Thanks") == .ask)
        #expect(r("yes do it") == .ask)
        #expect(r("billa") == .ask)                 // a follow-up about Billa, not a filter
        #expect(r("   ") == .empty)
    }

        @Test("empty and whitespace are .empty")
    func empty() {
        #expect(route("") == .empty)
        #expect(route("   ") == .empty)
    }

    @Test("a known merchant is a free search, whatever its case")
    func merchant() {
        #expect(route("billa") == .search)
        #expect(route("Cafe Central") == .search)
        #expect(route("SPOTIFY") == .search)
    }

    @Test("merchant matching is word-boundary: 'bet' does not find Betriebskosten")
    func wordBoundary() {
        #expect(route("bet") == .noMatch)
    }

    @Test("categories match by key, spaced key, prefix, or custom label")
    func categories() {
        #expect(route("groceries") == .search)
        #expect(route("eating out") == .search)
        #expect(route("subscr") == .search)
        #expect(route("residence permit") == .search)
    }

    @Test("amounts and dates are searches")
    func amountsAndDates() {
        for s in ["12.50", "12,50", "€12", "12 €", "1.234,56", "2026-09-03", "03.09.", "3.9.2026", "September", "sept 2026", "März"] {
            #expect(route(s) == .search, "\(s)")
        }
        #expect(AskBar.amount(in: "1.234,56") == 1234.56)
        #expect(AskBar.amount(in: "12,5") == 12.5)
        #expect(AskBar.amount(in: "1,234") == 1234)
        #expect(AskBar.amount(in: "12 coffees") == nil)
    }

    @Test("questions and instructions go to Jade, in EN and DE")
    func asks() {
        for s in ["Why is groceries so high", "billa?", "how much did I spend", "Set a weekly limit for eating out",
                  "move what's left to savings", "Warum ist Billa so teuer", "wie viel habe ich ausgegeben",
                  "setze ein Limit für Lebensmittel"] {
            #expect(route(s) == .ask, "\(s)")
        }
    }

    @Test("a question word wins even when it contains a merchant")
    func questionBeatsMerchant() {
        #expect(route("why billa") == .ask)
    }

    @Test("an unknown short word is .noMatch — never silently sent to Jade")
    func noMatch() {
        #expect(route("coffee") == .noMatch)
        #expect(route("hofer") == .noMatch)
        #expect(route("show me hofer") == .noMatch)
    }

    @Test("a long sentence with no question word is still a question")
    func longIsAsk() {
        #expect(route("I think I spent too much on takeaway lately") == .ask)
    }

    @Test("the index is built from the store's own merchants and categories")
    func fromDB() throws {
        let db = try JadeDB(plaintext: Data(#"{"transactions":[{"id":"1","date":"2026-09-01","amount":9,"category":"groceries","merchant":"HOFER DANKT"}],"custom_categories":[{"key":"c1","label":"Kids"}]}"#.utf8))
        let idx = AskBar.SearchIndex(db: db)
        #expect(AskBar.route("hofer", index: idx) == .search)
        #expect(AskBar.route("kids", index: idx) == .search)
        #expect(AskBar.route("insurance", index: idx) == .search)
    }
}

struct AskBarResultsTests {
    static let db = try! JadeDB(plaintext: Data(#"{"transactions":[{"id":"1","date":"2026-09-03","amount":12.5,"category":"groceries","merchant":"BILLA DANKT 1234"},{"id":"2","date":"2026-08-03","amount":40,"category":"eating_out","merchant":"Cafe Central"},{"id":"3","date":"2026-09-10","amount":9.99,"category":"subscriptions","merchant":"Spotify AB"},{"id":"4","date":"2025-09-03","amount":12.5,"category":"other","merchant":"Kiosk"}]}"#.utf8))
    func ids(_ q: String) -> [String] { AskBar.results(q, in: Self.db).map(\.id) }

    @Test("every input the router calls a search finds its rows, newest first")
    func finds() {
        #expect(ids("billa") == ["1"])
        #expect(ids("eating out") == ["2"])
        #expect(ids("subscr") == ["3"])
        #expect(ids("12,50") == ["1", "4"])
        #expect(ids("2026-09") == ["3", "1"])
        #expect(ids("03.09.") == ["1", "4"])
        #expect(ids("3.9.2026") == ["1"])
        #expect(ids("august") == ["2"])
        #expect(ids("sept 2025") == ["4"])
        #expect(ids("") == [])
    }
}
