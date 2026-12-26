import Testing
import Foundation
@testable import JadeCore

/// D-engineering-11: `Ledger.of` against ledger-v1.json, made by scratchpad/ledger_ref.py, an independent
/// Python reference written from the money-model spec (all-flows §1.5–1.7, D-founder-24/26/28/32/35/36)
/// without reading the Swift. Android ports against the same file. Regenerate with
/// `python3 -I scratchpad/gen_ledger_vectors.py`; never hand-edit the expected blocks.
struct LedgerVectorTests {
    struct Case: @unchecked Sendable, CustomTestStringConvertible {
        let name: String
        let raw: [String: Any]
        var testDescription: String { name }
    }

    nonisolated(unsafe) static let file: [String: Any] = {
        let url = Bundle.module.url(forResource: "ledger-v1", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()
    static let cases: [Case] = (file["cases"] as! [[String: Any]]).map { Case(name: $0["name"] as! String, raw: $0) }

    static func rows<T: Decodable>(_ any: Any?) throws -> [T] {
        try (any as? [[String: Any]] ?? []).map { try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: $0)) }
    }
    static func day(_ s: Any?) -> CalendarDay { CalendarDay(iso: s as! String)! }
    static func money(_ a: Double, _ b: Any?) -> Bool { abs(a - ((b as? NSNumber)?.doubleValue ?? .nan)) < 0.005 }

    @Test func theFileSaysWhereItCameFrom() {
        #expect((Self.file["source"] as? String)?.hasPrefix("ledger_ref.py@") == true)
        #expect(Self.cases.count >= 20)
    }

    @Test(arguments: cases)
    func ledgerMatchesTheReference(_ c: Case) throws {
        let input = c.raw["input"] as! [String: Any], e = c.raw["expected"] as! [String: Any]
        let p = input["profile"] as! [String: Any]
        var profile = Profile(income: (p["income"] as! NSNumber).doubleValue, investGoal: (p["invest_goal"] as? NSNumber)?.doubleValue ?? 0,
                              cycleDay: 1, fixedExpenses: [])
        profile.currency = p["currency"] as? String
        let groups = p["category_groups"] as? [String: String] ?? [:]
        profile.categoryGroups = groups.isEmpty ? nil : groups
        let tx: [Transaction] = try Self.rows(input["tx"]), income: [IncomeEntry] = try Self.rows(input["income"])
        let bounds = CycleBounds(start: Self.day(input["start"]), end: Self.day(input["end"]))
        let prev = input["prev_start"] == nil ? nil : CycleBounds(start: Self.day(input["prev_start"]), end: Self.day(input["prev_end"]))
        let l = Ledger.of(profile: profile, transactions: tx, income: income, bounds: bounds, previous: prev,
                          categoryKeys: input["category_keys"] as! [String])

        #expect(Self.money(l.moneyIn, e["money_in"]), "money in \(l.moneyIn)")
        #expect(l.inIsExpected == (e["in_is_expected"] as! Bool), "in is expected")
        #expect(e["expected_in"] is NSNull ? l.expectedIn == nil : Self.money(l.expectedIn ?? -1, e["expected_in"]), "expected in \(String(describing: l.expectedIn))")
        #expect(Self.money(l.bills, e["bills"]), "bills \(l.bills)")
        #expect(Self.money(l.everyday, e["everyday"]), "everyday \(l.everyday)")
        #expect(Self.money(l.out, e["out"]), "out \(l.out)")
        #expect(Self.money(l.leftOver, e["left_over"]), "left over \(l.leftOver)")
        let due = (e["still_to_come"] as! [[Any]]).map { (($0[0] as! String), ($0[1] as! NSNumber).doubleValue) }
        let norm = { (s: String) in s.trimmingCharacters(in: .whitespaces).lowercased() }
        #expect(l.stillToCome.count == due.count && zip(l.stillToCome, due).allSatisfy { norm($0.name) == $1.0 && abs($0.amount - $1.1) < 0.005 },
                "still to come \(l.stillToCome)")
        if e["free_to_spend"] is NSNull { #expect(l.freeToSpend == nil) } else { #expect(Self.money(l.freeToSpend ?? .nan, e["free_to_spend"]), "free \(String(describing: l.freeToSpend))") }
        #expect(l.isShort == (e["is_short"] as! Bool), "is short")
        #expect(Self.money(l.movedOut, e["moved_out"]), "moved out \(l.movedOut)")
        #expect(Self.money(l.movedIn, e["moved_in"]), "moved in \(l.movedIn)")
        #expect(Self.money(l.loanOut, e["loan_out"]), "loan out \(l.loanOut)")
        #expect(Self.money(l.loanIn, e["loan_in"]), "loan in \(l.loanIn)")
        #expect(l.notCounted == (e["not_counted"] as! Int), "not counted \(l.notCounted)")
        #expect(l.notCountedCodes == (e["not_counted_codes"] as! [String]), "codes \(l.notCountedCodes)")
    }
}
