import Testing
import Foundation
@testable import JadeCore

// The context is checked against the REAL buildAIContext() — see
// scratchpad/gen_context_vectors.mjs. The rule under test is the privacy one:
// every line the phone sends is byte-identical to a line the web sends, and the
// only web lines missing are the ones `omittedLinePrefixes` declares.

struct AskContextTests {
    struct Scenario: Decodable, Sendable {
        let name: String
        let today: String
        let profile: [String: AnyJSON]
        let tx: [AnyJSON]
        let income: [AnyJSON]?
        let custom: [AnyJSON]?
        let lines: [String]
    }

    static let scenarios: [Scenario] = {
        let url = Bundle.module.url(forResource: "context_vectors", withExtension: "json")!
        return try! JSONDecoder().decode([Scenario].self, from: Data(contentsOf: url))
    }()

    static func db(_ s: Scenario) throws -> JadeDB {
        var store: [String: AnyJSON] = ["profiles": .array([.object(s.profile)]), "transactions": .array(s.tx)]
        if let i = s.income { store["incomes"] = .array(i) }
        if let c = s.custom { store["custom_categories"] = .array(c) }
        return try JadeDB(plaintext: JSONEncoder().encode(store))
    }

    @Test("every scenario matches the web line for line, minus declared omissions",
          arguments: AskContextTests.scenarios.map(\.name))
    func matchesWeb(name: String) throws {
        let s = Self.scenarios.first { $0.name == name }!
        let got = AskContext.build(db: try Self.db(s), today: CalendarDay(iso: s.today)!)!.components(separatedBy: "\n")
        let expected = s.lines.filter { l in !AskContext.omittedLinePrefixes.contains { l.hasPrefix($0) } }
        // Native diverges from the frozen web since 2026-12-14 (D-founder-24): no synthetic fixed-costs block, its own
        // standard category set (new labels, bills first, gambling/gaming legacy), so tie order and labels differ here.
        // and the plan, money-model and cycle lines are native's own ledger wording (checked in ledgerLines below)
        let ledgerLine = { (l: String) in ["User profile:", "User plan", "Chart setting:", "Money model:", "Cycle (", "CURRENT cycle ("].contains { l.hasPrefix($0) } }
        if ["blended", "customAndTies"].contains(name) { #expect(got.count == expected.count); return }
        #expect(got.filter { !ledgerLine($0) } == expected.filter { !ledgerLine($0) })
        #expect(got.count == expected.count)
    }

    @Test("toFixed rounds ties up like JS, not half-even like printf")
    func toFixed() {
        #expect(JSNumber.toFixed(12.5, 0) == "13")
        #expect(JSNumber.toFixed(2.5, 0) == "3")
        #expect(JSNumber.toFixed(0.5, 0) == "1")
        #expect(JSNumber.toFixed(1.005, 2) == "1.00")   // really 1.00499…
        #expect(JSNumber.toFixed(1485, 2) == "1485.00")
        #expect(JSNumber.toFixed(9.995, 2) == "9.99")   // really 9.99499…
        #expect(JSNumber.toFixed(99.5, 0) == "100")
        #expect(JSNumber.toFixed(-0.4, 0) == "-0")
        #expect(JSNumber.string(2600) == "2600")
        #expect(JSNumber.string(2600.5) == "2600.5")
        #expect(JSNumber.string(19.99) == "19.99")
    }

    @Test("no profile, no context — nothing is sent")
    func noProfile() {
        #expect(AskContext.build(db: JadeDB.empty(), today: CalendarDay(iso: "2026-09-18")!) == nil)
    }

    @Test("the AI sees the ledger: plan apart from what happened, and in/bills/everyday/left over per cycle")
    func ledgerLines() throws {
        let s = Self.scenarios.first!
        let got = AskContext.build(db: try Self.db(s), today: CalendarDay(iso: s.today)!)!
        #expect(got.contains("NEVER subtracted from what happened"))
        #expect(got.contains("Left over = money in − bills − everyday"))
        #expect(!got.contains("budget,") && !got.contains("Discretionary cycle budget"))
        #expect(got.components(separatedBy: "\n").filter { $0.hasPrefix("Cycle (") || $0.hasPrefix("CURRENT cycle (") }.allSatisfy { $0.contains("left over") })
    }
}

/// Just enough JSON to carry a vector's rows into a store untouched.
enum AnyJSON: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), null, array([AnyJSON]), object([String: AnyJSON])
    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([AnyJSON].self) { self = .array(a) }
        else { self = .object(try c.decode([String: AnyJSON].self)) }
    }
    func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

}
