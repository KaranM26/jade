import Foundation
import Testing
@testable import JadeCore

/// Flow 15 §1.4a (D-design-q2, decisions 2026-12-30): bills typed in setup are held back from Free to spend until their
/// payment is in. Design's worked example and its six follow-up cases, then the remembered answers, "Not this cycle"
/// and its Undo, the next cycle, last cycle's payment of the same bill, and the stored memory. Made-up figures.
struct TypedBillsTests {
    static let today = CalendarDay(iso: "2026-12-05")!
    static func tx(_ id: String, _ date: String, _ m: String, _ a: Double, _ c: String) -> Transaction { LedgerTests.tx(id, date, m, a, c) }
    static let bakery = tx("b", "2026-12-02", "Bäckerei Ofenfrisch", 4.80, "eating_out")
    static func profile(_ bills: [FixedExpense] = [FixedExpense(label: "Rent", amount: 620)], memory m: TypedBills.Memory = .init()) -> Profile {
        var p = Profile(income: 1850, investGoal: 150, cycleDay: 1, fixedExpenses: bills, currency: "EUR")
        p.billAnswers = m.answers.isEmpty ? nil : m.answers
        p.billSkips = m.skips.isEmpty ? nil : m.skips
        p.billPicks = m.picks.isEmpty ? nil : m.picks
        return p
    }
    static func ledger(_ extra: [Transaction] = [], _ p: Profile = profile(), today: CalendarDay = today) -> Ledger {
        OverviewModel(profile: p, transactions: [bakery] + extra, income: [LedgerTests.inc("2026-12-01", 1850)], banks: [], today: today, now: Date()).ledger
    }
    static let dec = "2026-12-01"
    static let muster = Corrections.key("M. Muster")

    // MARK: the worked example: pay 1.850 in, bakery 4,80 out, Rent 620 typed, goal 150

    @Test func theWorkedExample() {
        let l = Self.ledger()
        #expect(l.leftOver == 1845.2)
        #expect(l.stillToCome.map(\.name) == ["Rent"] && l.dueTotal == 620 && l.stillToCome.first?.billKey == "rent")
        #expect(l.freeToSpend == 1075.2)   // shown as €1.075 (before: €1.695)
        #expect(l.bills == 0 && l.everyday == 4.8)   // the typed bill never touches what happened
    }

    @Test("1c: €620 to the house manager, in Rent & housing, settles it")
    func rentToHousing() {
        let l = Self.ledger([Self.tx("r", "2026-12-03", "Hausverwaltung Muster", 620, "housing")])
        #expect(l.leftOver == 1225.2 && l.dueTotal == 0 && l.freeToSpend == 1075.2)
        #expect(l.typedBills.first?.settledBy == "r")
    }

    @Test("4: €650 instead of €620, within 10%: settled, the real amount counts")
    func rentWithin10() {
        let l = Self.ledger([Self.tx("r", "2026-12-03", "Hausverwaltung Muster", 650, "housing")])
        #expect(l.leftOver == 1195.2 && l.dueTotal == 0 && l.freeToSpend == 1045.2)
    }

    @Test("2: €620 to M. Muster in Other: not settled, Jade asks")
    func otherPayeeAsks() throws {
        let l = Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 620, "other")])
        #expect(l.leftOver == 1225.2 && l.dueTotal == 620 && l.freeToSpend == 455.2)
        let q = try #require(l.stillToCome.first?.question)
        #expect(q.payee == "M. Muster" && q.transactionID == "m" && q.amount == 620)
    }

    @Test("2: … the user says Yes: settled, and remembered for that payee")
    func yesSettlesAndIsRemembered() {
        let m = TypedBills.Memory(answers: [Self.muster: ["rent": true]])
        let l = Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 620, "other")], Self.profile(memory: m))
        #expect(l.dueTotal == 0 && l.freeToSpend == 1075.2)
        // next cycle the same payee settles it without asking
        let jan = Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 620, "other"), Self.tx("m2", "2027-01-03", "M. Muster", 620, "other")],
                              Self.profile(memory: m), today: CalendarDay(iso: "2027-01-05")!)
        #expect(jan.typedBills.first?.settledBy == "m2" && jan.stillToCome.allSatisfy { $0.question == nil })
    }

    @Test("4: €310 to a payee known as Rent: half, a part payment, the rest stays held back")
    func partPayment() {
        let m = TypedBills.Memory(answers: [Self.muster: ["rent": true]])
        let l = Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 310, "other")], Self.profile(memory: m))
        #expect(l.leftOver == 1535.2 && l.dueTotal == 310 && l.freeToSpend == 1075.2)
    }

    @Test("4, known limit: more than half counts as paid in full")
    func moreThanHalfIsPaid() {
        let m = TypedBills.Memory(answers: [Self.muster: ["rent": true]])
        #expect(Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 320, "other")], Self.profile(memory: m)).dueTotal == 0)
    }

    @Test("5: no payment; \"Not this cycle\"")
    func notThisCycle() {
        let l = Self.ledger([], Self.profile(memory: .init(skips: [Self.dec: ["rent"]])))
        #expect(l.leftOver == 1845.2 && l.dueTotal == 0 && l.freeToSpend == 1695.2)
        #expect(l.typedBills.first?.skipped == true)   // still listed in the sheet, for Undo
    }

    // MARK: remembered answers

    @Test("a remembered No: never asked again, and the bill stays held back")
    func rememberedNo() {
        let m = TypedBills.Memory(answers: [Self.muster: ["rent": false]])
        let l = Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 620, "other")], Self.profile(memory: m))
        #expect(l.dueTotal == 620 && l.stillToCome.first?.question == nil)
    }

    @Test("a No for one bill does not answer another bill")
    func noIsPerBill() {
        let m = TypedBills.Memory(answers: [Self.muster: ["power": false]])
        let l = Self.ledger([Self.tx("m", "2026-12-03", "M. Muster", 620, "other")], Self.profile(memory: m))
        #expect(l.stillToCome.first?.question?.payee == "M. Muster")
    }

    @Test("2: a similar amount alone never settles: €62 insurance does not release a €60 power bill")
    func amountAloneNeverSettles() {
        let l = Self.ledger([Self.tx("u", "2026-12-03", "Uniqa", 62, "insurance")], Self.profile([FixedExpense(label: "Power", amount: 60)]))
        #expect(l.dueTotal == 60 && l.stillToCome.first?.question?.payee == "Uniqa")
    }

    @Test("1: a chosen payment settles the bill this cycle")
    func choosePayment() {
        let m = TypedBills.Memory(picks: [Self.dec: ["rent": "k"]])
        let l = Self.ledger([Self.tx("k", "2026-12-03", "Kartenabrechnung", 700, "credit_card")], Self.profile(memory: m))
        #expect(l.typedBills.first?.settledBy == "k" && l.dueTotal == 0)
    }

    // MARK: "Not this cycle", Undo, the next cycle

    @Test("Undo of \"Not this cycle\" holds it back again")
    func undoSkip() throws {
        let db0 = try Self.db(Self.profile())
        let db1 = try db0.settingTypedBillMemory(.init(skips: [Self.dec: ["rent"]]), cycleStart: Self.dec)
        #expect(db1.profile?.typedBillMemory.skips[Self.dec] == ["rent"])
        let db2 = try db1.settingTypedBillMemory(.init(skips: [Self.dec: []]), cycleStart: Self.dec)
        #expect(db2.profile?.typedBillMemory.skips.isEmpty == true)
        #expect(Self.ledger([], db2.profile!).dueTotal == 620)
    }

    @Test("6: the next cycle holds every typed bill back again; skips and picks end, answers stay")
    func nextCycleStartsFresh() throws {
        let m = TypedBills.Memory(answers: [Self.muster: ["rent": true]], skips: [Self.dec: ["rent"]], picks: [Self.dec: ["rent": "x"]])
        let jan = Self.ledger([], Self.profile(memory: m), today: CalendarDay(iso: "2027-01-05")!)
        #expect(jan.dueTotal == 620 && jan.typedBills.first?.skipped == false)
        // writing in January drops December's skips and picks, keeps the answers
        let db = try Self.db(Self.profile(memory: m)).settingTypedBillMemory(m, cycleStart: "2027-01-01")
        let kept = try #require(db.profile?.typedBillMemory)
        #expect(kept.skips.isEmpty && kept.picks.isEmpty && kept.answers == m.answers)
    }

    // MARK: rule 3, last cycle

    @Test("3: rent paid last cycle and not yet this one is one line, the larger amount")
    func lastCycleSameBillIsOneLine() {
        let nov = Self.tx("n", "2026-11-03", "Hausverwaltung Muster", 640, "housing")
        let l = Self.ledger([nov])
        #expect(l.stillToCome.count == 1 && l.stillToCome.first?.name == "Rent" && l.dueTotal == 640)
        #expect(l.stillToCome.first?.lastDate == "2026-11-03")
        // either side settles it: the house manager's payment this cycle
        let paid = Self.ledger([nov, Self.tx("d", "2026-12-03", "Hausverwaltung Muster", 640, "housing")])
        #expect(paid.dueTotal == 0 && paid.stillToCome.isEmpty)
    }

    @Test("3: only a similar amount last cycle: both stay held back and Jade asks about that payee")
    func lastCycleLookAlike() throws {
        let nov = Self.tx("n", "2026-11-04", "Stadtwerke", 615, "utilities")
        let l = Self.ledger([nov])
        #expect(Set(l.stillToCome.map(\.name)) == ["Rent", "Stadtwerke"] && l.dueTotal == 1235)
        let q = try #require(l.stillToCome.first { $0.billKey == "rent" }?.question)
        #expect(q.payee == "Stadtwerke" && q.transactionID == nil)
    }

    // MARK: rules 7 and 9, and where it counts

    @Test("9: a bill with no name or €0 is ignored; with no payments at all nothing is held")
    func ignoredBills() {
        let p = Self.profile([FixedExpense(label: " ", amount: 50), FixedExpense(label: "Phone", amount: 0)])
        #expect(Self.ledger([], p).stillToCome.isEmpty)
        let none = OverviewModel(profile: Self.profile(), transactions: [], income: [], banks: [], today: Self.today, now: Date()).ledger
        #expect(none.stillToCome.isEmpty)
    }

    @Test("the running-short alert still reads Left over only")
    func shortAlertIgnoresTypedBills() {
        // left over 195.20 with a 620 typed bill held back: not short (left over is above the 150 goal)
        let l = Self.ledger([Self.tx("x", "2026-12-03", "Möbelhaus", 1650, "shopping")])
        #expect(l.leftOver == 195.2 && l.dueTotal == 620 && !l.isShort)
    }

    @Test("everything that reads bills still to come agrees: a day, widget, Siri")
    func everyReaderAgrees() {
        let m = OverviewModel(profile: Self.profile(), transactions: [Self.bakery], income: [LedgerTests.inc("2026-12-01", 1850)], banks: [], today: Self.today, now: Date())
        #expect(m.ledger.afterBills == 1225.2)
        #expect(WidgetSummary.of(m, locked: false).stillToCome == 620)
        #expect(Voice.safeToSpend(m).contains("€620"))
    }

    @Test("8: a planned expense named like a bill still to come is counted once, the larger amount")
    func planCountsTheLargerOnce() throws {
        let profile = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.profile()))
        let tx = try JSONSerialization.jsonObject(with: JSONEncoder().encode([Self.bakery]))
        func plan(_ planned: Double) throws -> Plan.Result {
            let store: [String: Any] = ["profiles": [profile], "transactions": tx,
                                        "incomes": [["id": "p", "date": "2026-12-01", "amount": 1850]],
                                        "upcoming": [["id": "u", "kind": "out", "label": "Rent", "amount": planned, "date": "2026-12-20", "note": ""]]]
            return try #require(Plan.calc(db: JadeDB(plaintext: JSONSerialization.data(withJSONObject: store)), today: Self.today))
        }
        #expect(try plan(700).safe == 1845.2 - 700 - 150)   // planned 700 > typed 620: 700 once
        #expect(try plan(500).safe == 1845.2 - 620 - 150)   // planned 500 < typed 620: 620 once
    }

    @Test("the sheet's actions: Yes, No, choose (a card bill is not remembered), Not this cycle and Undo")
    func sheetActions() {
        var m = TypedBills.Memory()
        m.answer(payeeKey: Self.muster, bill: "rent", yes: false)
        m.answer(payeeKey: Self.muster, bill: "rent", yes: true)
        #expect(m.answers[Self.muster] == ["rent": true])
        m.choose(Self.tx("k", "2026-12-03", "Kartenabrechnung", 700, "credit_card"), bill: "rent", cycleStart: Self.dec)
        #expect(m.picks[Self.dec] == ["rent": "k"] && m.answers[Corrections.key("Kartenabrechnung")] == nil)
        m.choose(Self.tx("h", "2026-12-03", "Hausverwaltung Muster", 620, "other"), bill: "rent", cycleStart: Self.dec)
        #expect(m.picks[Self.dec] == ["rent": "h"] && m.answers[Corrections.key("Hausverwaltung Muster")] == ["rent": true])
        m.skip("rent", cycleStart: Self.dec); m.skip("rent", cycleStart: Self.dec)
        #expect(m.skips[Self.dec] == ["rent"])
        m.undoSkip("rent", cycleStart: Self.dec)
        #expect(m.skips[Self.dec] == [])
    }

    @Test("Choose the payment lists the closest amount first")
    func choicesClosestFirst() throws {
        let pays = [Self.tx("a", "2026-12-02", "A", 100, "other"), Self.tx("b", "2026-12-03", "B", 600, "other"), Self.tx("c", "2026-12-01", "C", 645, "other")]
        let line = try #require(Self.ledger().typedBills.first)
        #expect(TypedBills.choices(for: line, payments: pays).map(\.id) == ["b", "c", "a"])
    }

    // MARK: Design check 12-30

    @Test("a payment in an Everyday category is never asked about; \"other\" still is")
    func everydayIsNeverAsked() throws {
        let gym = [FixedExpense(label: "Gym", amount: 35)]
        let cafe = Self.ledger([Self.tx("c", "2026-12-03", "Cafe Mondschein", 38.5, "eating_out")], Self.profile(gym))
        #expect(cafe.stillToCome.first?.question == nil && cafe.dueTotal == 35)
        let other = Self.ledger([Self.tx("c", "2026-12-03", "Cafe Mondschein", 38.5, "other")], Self.profile(gym))
        #expect(other.stillToCome.first?.question?.transactionID == "c")
    }

    @Test("taking back a wrong Yes: the bill is held again and Jade asks again")
    func unsettleForgetsTheAnswer() throws {
        let pay = Self.tx("m", "2026-12-03", "M. Muster", 620, "other")
        var m = TypedBills.Memory()
        m.answer(payeeKey: Self.muster, bill: "rent", yes: true)
        let paid = Self.ledger([pay], Self.profile(memory: m))
        let a = try #require(paid.typedBills.first?.answeredBy)
        #expect(paid.dueTotal == 0 && a.payee == "M. Muster" && a.date == "2026-12-03" && a.payeeKey == Self.muster)
        m.unsettle("rent", payeeKey: a.payeeKey, cycleStart: Self.dec)
        let again = Self.ledger([pay], Self.profile(memory: m))
        #expect(again.dueTotal == 620 && again.stillToCome.first?.question?.transactionID == "m")
        // a pick is taken back too, and rent settled by its name is not an answer
        m.choose(pay, bill: "rent", cycleStart: Self.dec)
        m.unsettle("rent", payeeKey: Self.muster, cycleStart: Self.dec)
        #expect(m.picks[Self.dec] == nil && m.answers[Self.muster] == nil)
        let byName = Self.ledger([Self.tx("r", "2026-12-03", "Rent December", 620, "housing")])
        #expect(byName.dueTotal == 0 && byName.typedBills.first?.answeredBy == nil)
    }

    @Test("the pause shows the Free to spend Plan would show after adding the item, same-name rule included")
    func freeAfterMatchesPlan() throws {
        let profile = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.profile()))
        let tx = try JSONSerialization.jsonObject(with: JSONEncoder().encode([Self.bakery]))
        let store: [String: Any] = ["profiles": [profile], "transactions": tx, "incomes": [["id": "p", "date": "2026-12-01", "amount": 1850]]]
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
        let base = try #require(Plan.calc(db: db, today: Self.today)).safe
        #expect(base == 1845.2 - 620 - 150)
        let trip = try #require(Plan.freeAfter(adding: "Trip", amount: 300, date: "2026-12-20", db: db, today: Self.today))
        #expect(trip == base - 300)
        // planned Rent 700 vs held Rent 620: only the 80 extra counts
        let rent = try #require(Plan.freeAfter(adding: "Rent", amount: 700, date: "2026-12-20", db: db, today: Self.today))
        #expect(abs(rent - (base - 80)) < 0.005)
        let withItem = try db.addingUpcoming(kind: "out", label: "Rent", amount: 700, date: "2026-12-20")
        #expect(rent == Plan.calc(db: withItem, today: Self.today)?.safe)
        #expect(db.upcoming.isEmpty)   // the store's copy is untouched
    }

    // MARK: stored memory

    static func db(_ p: Profile) throws -> JadeDB {
        let profile = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p))
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [profile]]))
    }

    @Test("an older store without the memory still opens, with nothing remembered")
    func olderStoreOpens() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [["income": 1850, "invest_goal": 0, "cycle_day": 1]]]))
        #expect(db.profile?.typedBillMemory == TypedBills.Memory())
    }

    @Test("the memory is written to the store, so it is in a backup and leaves with Delete everything")
    func memoryIsInTheStore() throws {
        let m = TypedBills.Memory(answers: [Self.muster: ["rent": true, "power": false]], skips: [Self.dec: ["rent"]], picks: [Self.dec: ["rent": "k"]])
        let db = try Self.db(Self.profile()).settingTypedBillMemory(m, cycleStart: Self.dec)
        #expect(db.profile?.typedBillMemory == m)
        let reopened = try JadeDB(plaintext: db.plaintext)   // what a backup restore opens
        #expect(reopened.profile?.typedBillMemory == m)
        let text = String(decoding: db.plaintext, as: UTF8.self)
        #expect(text.contains("bill_answers") && text.contains("bill_skips") && text.contains("bill_picks"))
    }
}
