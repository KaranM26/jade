import Testing
import Foundation
@testable import JadeCore

// Flow 12: a till receipt read line by line on the phone, split by category, saved as ONE purchase.
// Synthetic Austrian receipts (no real shop's data), the grouping arithmetic in cents, the store writes, and every
// consumer that must treat the rows of one receipt_id as one purchase.

struct ReceiptLinesTests {
    static let billa = """
        BILLA AG
        Filiale 1234 Wien
        Tel 01 234 5678
        12.10.2026  14:32
        Milch 3,5% 1L      1,29 B
        Joghurt Natur
        2 x 0,99           1,98 B
        Eier 10 Stk        3,49 B
        Klopapier 8 Rollen 4,99 A
        Spülmittel         1,89 A
        Rotwein            6,99 A
        Pfand              0,25
        Pfand Rückgabe    -0,25
        Rabatt            -0,50
        SUMME EUR         20,13
        A 20% MwSt         2,17
        B 10% MwSt         0,41
        Netto             17,55
        Bankomat          20,13
        Rückgeld           0,00
        """
    static let spar = """
        SPAR Österreichische Warenhandels-AG
        Filiale 8123 Graz
        Datum: 05.10.2026
        Bio Vollmilch 1L   1,39
        Bananen 0,534 kg x 1,99 EUR/kg  1,06
        Toastbrot          1,79
        Waschmittel Flüssig 7,99
        Kaisersemmel
        2 St x 1,50        3,00
        Cola 1,5L          1,69
        Pfand              0,50
        ZU ZAHLEN         17,42 EUR
        Visa **** **** **** 4821
        """
    static let hofer = """
        HOFER KG
        Filiale 123
        Datum 09.10.2026 18:05
        BIO Eier 6er       2,49
        Butter 250g        2,19
        Nutella 450g       3,49
        Aktionsrabatt      0,60-
        Zahnpasta          1,29
        Summe              8,86
        MwSt 10%           0,45
        Maestro            8,86
        """
    static let dm = """
        dm drogerie markt
        Filiale 0456
        06.10.2026  16:20
        Duschgel Balea     1,45
        Shampoo Pro        2,95
        Zahnbürste 2er     1,95
        Mikrofasertuch     2,25
        SUMME              8,60
        USt A 20%          1,43
        Karte              8,60
        """

    static func names(_ l: [ReceiptLines.Line]) -> [String] { l.map(\.name) }

    // MARK: the parser

    @Test("BILLA: items, a multi-buy under its name, Pfand both ways, a discount; the VAT block and the card are not items")
    func parseBilla() {
        let (lines, sum) = ReceiptLines.parse(Self.billa)
        #expect(Self.names(lines) == ["Milch 3,5% 1L", "Joghurt Natur", "Eier 10 Stk", "Klopapier 8 Rollen", "Spülmittel", "Rotwein", "Pfand", "Pfand Rückgabe", "Rabatt"])
        #expect(lines.map(\.amount) == [1.29, 1.98, 3.49, 4.99, 1.89, 6.99, 0.25, -0.25, -0.50])
        #expect(lines[1].qty == 2)
        #expect(sum == 20.13)
        #expect(lines[6].category == "groceries" && lines[7].category == "groceries" && lines[0].category == nil)   // Pfand is groceries
    }

    @Test("SPAR: a weighed line keeps its quantity, a multi-buy prices the line above it, the total line stops the parse")
    func parseSpar() {
        let (lines, sum) = ReceiptLines.parse(Self.spar)
        #expect(Self.names(lines) == ["Bio Vollmilch 1L", "Bananen", "Toastbrot", "Waschmittel Flüssig", "Kaisersemmel", "Cola 1,5L", "Pfand"])
        #expect(lines[1].qty == 0.534 && lines[1].amount == 1.06)
        #expect(lines[4].qty == 2 && lines[4].amount == 3.00)
        #expect(sum == 17.42)
    }

    @Test("Hofer: a trailing-minus discount is negative; header, date and payment rows are not items")
    func parseHofer() {
        let (lines, sum) = ReceiptLines.parse(Self.hofer)
        #expect(Self.names(lines) == ["BIO Eier 6er", "Butter 250g", "Nutella 450g", "Aktionsrabatt", "Zahnpasta"])
        #expect(lines[3].amount == -0.60)
        #expect(sum == 8.86)
    }

    @Test("dm: a drugstore receipt, USt row and card row ignored")
    func parseDm() {
        let (lines, sum) = ReceiptLines.parse(Self.dm)
        #expect(Self.names(lines) == ["Duschgel Balea", "Shampoo Pro", "Zahnbürste 2er", "Mikrofasertuch"])
        #expect(sum == 8.60)
    }

    @Test("a product that starts with a total word is a product; a bare total line is not")
    func totalWordProduct() {
        let (lines, _) = ReceiptLines.parse("Total Greek Yoghurt 1,29\nBrot 2,10\nTOTAL: 3,39\nKarte 3,39")
        #expect(Self.names(lines) == ["Total Greek Yoghurt", "Brot"])
    }

    @Test("a receipt with no price rows reads no lines")
    func nothing() { #expect(ReceiptLines.parse("Hello\nWorld\n12.10.2026").lines.isEmpty) }

    // MARK: reconcile + split

    @Test("lines that miss the total by more than 5 cents add a Not matched line in the main category; within 5 cents they do not")
    func reconcile() {
        let l = [ReceiptLines.Line(name: "A", amount: 8.60, category: "household")]
        let r = ReceiptLines.reconcile(l, total: 10.00, main: "groceries", name: "Not matched")
        #expect(r.count == 2 && r[1].name == "Not matched" && r[1].amount == 1.40 && r[1].category == "groceries")
        #expect(ReceiptLines.reconcile(l, total: 8.64, main: "groceries").count == 1)
        #expect(ReceiptLines.reconcile(l, total: 8.66, main: "groceries").count == 2)
        #expect(ReceiptLines.reconcile(l, total: 6.00, main: "groceries")[1].amount == -2.60)   // lines OVER the total
    }

    @Test("split groups by category, biggest first; nil goes to the main category; one group means no split")
    func split() {
        let l = [ReceiptLines.Line(name: "a", amount: 1.29, category: "groceries"), .init(name: "b", amount: 4.99, category: "household"),
                 .init(name: "c", amount: 6.99, category: nil), .init(name: "d", amount: 2.00, category: "groceries")]
        let g = ReceiptLines.split(l, main: "groceries")
        #expect(g.map(\.category) == ["groceries", "household"] && g.map(\.amount) == [10.28, 4.99] && g.map(\.lineCount) == [3, 1])
        #expect(ReceiptLines.plan(l, total: 15.27, main: "groceries").isSplit)
        #expect(!ReceiptLines.plan([.init(name: "a", amount: 3, category: nil)], total: 3, main: "groceries").isSplit)
    }

    @Test("plan: the groups sum to the total EXACTLY, a few cents of rounding go to the main category, a net-negative group folds in")
    func planSums() {
        let l = [ReceiptLines.Line(name: "a", amount: 1.29, category: "groceries"), .init(name: "b", amount: 4.99, category: "household"),
                 .init(name: "c", amount: 6.99, category: "other")]
        let p = ReceiptLines.plan(l, total: 13.30, main: "groceries")   // lines add to 13.27: 3 cents off, under the tolerance
        #expect(p.lines.count == 3 && p.groups.map { Int(($0.amount * 100).rounded()) }.reduce(0, +) == 1330)
        #expect(p.groups.first { $0.category == "groceries" }!.amount == 1.32)
        // a lone Pfand return nets negative: it folds into the main category, never a negative row
        let q = ReceiptLines.plan([.init(name: "x", amount: 5, category: "household"), .init(name: "Pfand", amount: -0.25, category: "groceries")], total: 4.75, main: "household")
        #expect(q.groups.map(\.category) == ["household"] && q.groups[0].amount == 4.75 && q.lines.allSatisfy { $0.category == "household" })
    }

    struct Fake: ReceiptLineCategoriser {
        let answers: [String: String?]
        func categorise(_ names: [String], keys: [String]) async -> [String?] { names.map { answers[$0] ?? nil } }
    }

    @Test("the categoriser fills only unfiled lines, rejects a key the user does not have, and a discount follows its item")
    func filing() async {
        let l = [ReceiptLines.Line(name: "Klopapier", amount: 4.99), .init(name: "Rabatt", amount: -0.50), .init(name: "Milch", amount: 1.29, category: "groceries"), .init(name: "Wein", amount: 6.99)]
        let out = await ReceiptLines.filing(l, keys: ["groceries", "household", "other"], with: Fake(answers: ["Klopapier": "household", "Rabatt": "groceries", "Wein": "alcohol"]))
        #expect(out.map(\.category) == ["household", "household", "groceries", nil])
        // no model: all nil, nothing split
        let none = await ReceiptLines.filing(l, keys: ["groceries"], with: Fake(answers: [:]))
        #expect(!ReceiptLines.plan(none, total: 12.77, main: "groceries").isSplit)
    }

    // MARK: storage

    static func db(rows: [[String: Any]] = [], modules: [String]? = nil, extra: [String: Any] = [:]) throws -> JadeDB {
        var p: [String: Any] = ["id": "p", "income": 2600, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]
        if let modules { p["enabled_modules"] = modules }
        var o: [String: Any] = ["profiles": [p], "transactions": rows, "incomes": [], "receipt_lines": []]
        for (k, v) in extra { o[k] = v }
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o))
    }
    static let today = CalendarDay(iso: "2026-10-20")!
    static func cents(_ x: Double) -> Int { Int((x * 100).rounded()) }

    /// BILLA, filed: food → groceries, paper and soap → household, wine → other.
    static func filedBilla() -> [ReceiptLines.Line] {
        var l = ReceiptLines.parse(billa).lines
        let cat = ["Klopapier 8 Rollen": "household", "Spülmittel": "household", "Rotwein": "other"]
        for i in l.indices { l[i].category = cat[l[i].name] ?? "groceries" }
        return l
    }
    static func saved(_ base: JadeDB? = nil, id: String = "rcpt-1") throws -> JadeDB {
        let plan = ReceiptLines.plan(filedBilla(), total: 20.13, main: "groceries")
        return try (base ?? db()).savingPurchase(date: "2026-10-12", merchant: "BILLA", currency: "EUR", plan: plan, receiptID: id)
    }

    @Test("a split receipt saves as one row per category sharing a receipt_id, summing EXACTLY to the total, with its lines — one write")
    func saveSplit() throws {
        let d = try Self.saved()
        let rows = d.transactions.filter { $0.receiptID == "rcpt-1" }
        #expect(rows.count == 3 && Set(rows.map(\.category)) == ["groceries", "household", "other"])
        #expect(rows.reduce(0) { $0 + Self.cents($1.amount) } == 2013)
        #expect(rows.allSatisfy { $0.date == "2026-10-12" && $0.merchant == "BILLA" && $0.source == "ocr" && $0.currency == "EUR" })
        #expect(rows.first { $0.category == "groceries" }!.amount == 6.26)   // 1.29+1.98+3.49+0.25-0.25-0.50
        #expect(d.receiptLines.count == 9 && d.receiptLines.allSatisfy { $0.receiptID == "rcpt-1" })
        #expect(d.purchase("rcpt-1")!.total == 20.13)
    }

    @Test("Cycle.totals counts each line's category: groceries only the food, household the paper and soap")
    func cycleTotals() throws {
        let d = try Self.saved()
        let t = Cycle.totals(transactions: d.transactions, income: [], bounds: CycleBounds.offset(0, cycleDay: 1, today: Self.today),
                             budget: Budget(profile: d.profile!), categoryKeys: d.categoryKeys)
        #expect(t.byCategory["groceries"] == 6.26 && t.byCategory["household"] == 6.88 && t.byCategory["other"] == 6.99)
        #expect(t.spent == 20.13)
        // History's "where it goes" reads the same rows
        let w = History.whereItGoes(db: d, offset: 0, today: Self.today)!
        #expect(w.slices.first { $0.key == "household" }?.total == 6.88 && w.slices.first { $0.key == "groceries" }?.total == 6.26)
    }

    @Test("a receipt whose lines are all one category still keeps its lines: one row WITH a receipt_id")
    func oneCategory() throws {
        let lines = ReceiptLines.parse(Self.dm).lines.map { var l = $0; l.category = "household"; return l }
        let plan = ReceiptLines.plan(lines, total: 8.60, main: "household")
        #expect(!plan.isSplit)
        let d = try Self.db().savingPurchase(date: "2026-10-06", merchant: "dm", currency: "EUR", plan: plan, receiptID: "dm-1")
        #expect(d.transactions.count == 1 && d.transactions[0].receiptID == "dm-1" && d.transactions[0].amount == 8.60 && d.transactions[0].category == "household")
        #expect(d.receiptLines.count == 4)
    }

    @Test("a receipt with no lines saves the old way: one row, no receipt_id, no lines")
    func plainRow() throws {
        let d = try Self.db().inserting(transactions: [NewTransaction(date: "2026-10-12", merchant: "Billa", amount: 20.13, category: "groceries", source: "ocr")], incomes: [], userID: nil)
        #expect(d.transactions[0].receiptID == nil && d.receiptLines.isEmpty)
    }

    @Test("the duplicate check compares the receipt TOTAL: a saved split is caught on the second scan, a different total is not")
    func duplicate() throws {
        let d = try Self.saved()
        #expect(d.isDuplicateReceipt(date: "2026-10-12", total: 20.13, merchant: "billa"))
        #expect(!d.isDuplicateReceipt(date: "2026-10-12", total: 20.14, merchant: "BILLA"))
        #expect(!d.isDuplicateReceipt(date: "2026-10-13", total: 20.13, merchant: "BILLA"))
    }

    // MARK: consumers

    @Test("'file every BILLA under Shopping' leaves the split rows alone; plain BILLA rows move; the rule is still written")
    func merchantRetag() throws {
        let plain: [String: Any] = ["id": "plain", "date": "2026-10-02", "amount": 10.0, "merchant": "Billa", "category": "groceries", "source": "bank"]
        let d = try Self.saved(Self.db(rows: [plain]))
        let out = try d.settingMerchantCategory(key: Corrections.key("BILLA"), to: "shopping")
        #expect(out.transactions.first { $0.id == "plain" }!.category == "shopping")
        #expect(Set(out.transactions.filter { $0.receiptID != nil }.map(\.category)) == ["groceries", "household", "other"])
        #expect(d.merchantSnapshot(key: Corrections.key("BILLA"), label: "BILLA").categories.keys.sorted() == ["plain"])
        // by-hand bulk retag skips them and learns no rule from one
        let ids = Set(d.transactions.map(\.id))
        let bulk = try d.settingCategory(rows: ids, to: "shopping")
        #expect(bulk.transactions.filter { $0.receiptID != nil }.allSatisfy { $0.category != "shopping" })
        // the Ask action's snapshot/undo path
        let r = try AskActions.recategorize(merchant: "BILLA", category: "shopping", question: "q", db: d, now: Date())
        #expect(r.db.transactions.filter { $0.receiptID != nil }.allSatisfy { $0.category != "shopping" })
    }

    @Test("the AI re-sort never asks about, retags or excludes a split row; the crowd never retags one")
    func categorizeSkips() throws {
        let rows = [["id": "u", "date": "2026-10-02", "amount": 5.0, "merchant": "Zorro", "category": "other"] as [String: Any]]
        let d = try Self.saved(Self.db(rows: rows))
        // BILLA's "other" share (the wine) is a split row: not pending
        #expect(Categorize.pending(d).map(\.key) == ["zorro"])
        let item = Categorize.pending(d)[0]
        let (out, _) = try Categorize.apply([Categorize.Result(i: item.i, category: "shopping", type: "expense")], items: [item], to: d)
        #expect(out.transactions.first { $0.id == "u" }!.category == "shopping")
        #expect(Corrections.unplaced(d, bounds: CycleBounds.offset(0, cycleDay: 1, today: Self.today), cycleSpend: 25).count == 1)
    }

    @Test("'don't count' and 'count' on any one row act on every row of the purchase")
    func excludeWholePurchase() throws {
        let d = try Self.saved()
        let one = d.transactions.first { $0.receiptID != nil }!.id
        let off = try d.settingExcluded(rows: [one], true).db
        #expect(off.transactions.allSatisfy { $0.excluded == true })
        let on = try off.settingExcluded(rows: [one], false).db
        #expect(on.transactions.allSatisfy { $0.excluded != true })
    }

    @Test("lists show one row per receipt_id: the total, the biggest share's category, how many categories")
    func collapse() throws {
        let plain: [String: Any] = ["id": "plain", "date": "2026-10-13", "amount": 3.0, "merchant": "Cafe", "category": "eating_out"]
        let d = try Self.saved(Self.db(rows: [plain]))
        let rows = Purchases.collapse(AskContext.loadOrder(d.transactions))
        #expect(rows.count == 2)
        let p = rows.first { $0.parts > 1 }!
        #expect(p.parts == 3 && p.tx.amount == 20.13 && p.tx.receiptID == "rcpt-1")
        #expect(rows.first { $0.parts == 1 }!.tx.id == "plain")
        // the Overview's Recent card
        let m = OverviewModel(db: d, today: CalendarDay(iso: "2026-10-14")!)!
        #expect(m.recent.count == 2 && m.recentParts[p.tx.id] == 3)
    }

    @Test("a split receipt is never a subscription")
    func notASubscription() throws {
        func rows(_ n: Int, split: Bool) -> [[String: Any]] {
            (0..<n).flatMap { i -> [[String: Any]] in
                let d = String(format: "2026-%02d-05", i + 1)
                return split ? [["id": "a\(i)", "date": d, "amount": 9.99, "merchant": "STREAMCO", "category": "subscriptions", "receipt_id": "r\(i)"],
                                ["id": "b\(i)", "date": d, "amount": 1.0, "merchant": "STREAMCO", "category": "other", "receipt_id": "r\(i)"]]
                             : [["id": "a\(i)", "date": d, "amount": 9.99, "merchant": "STREAMCO", "category": "subscriptions"]]
            }
        }
        #expect(Subscriptions.detect(try Self.db(rows: rows(4, split: false)), today: Self.today).count == 1)
        #expect(Subscriptions.detect(try Self.db(rows: rows(4, split: true)), today: Self.today).isEmpty)
    }

    @Test("Recap's repeat-merchant counts one visit per receipt_id: six two-part receipts read 6×, four read nothing")
    func recapVisits() throws {
        func rows(_ visits: Int) -> [Transaction] {
            (0..<visits).flatMap { i -> [Transaction] in
                var a = Transaction(id: "a\(i)", date: "2026-10-\(String(format: "%02d", i + 1))", amount: 5, category: "groceries", merchant: "BILLA")
                var b = a; b.id = "b\(i)"; b.category = "household"; a.receiptID = "r\(i)"; b.receiptID = "r\(i)"
                return [a, b]
            }
        }
        let rec = try JSONDecoder().decode(CycleRecord.self, from: Data(#"{"start":"2026-10-01","end":"2026-10-31","budget":1000,"actual":500,"verdict":"under","top":[]}"#.utf8))
        func surprise(_ n: Int) -> RecapCard? { Recap.cards(for: rec, history: [rec], transactions: rows(n), currency: "€").first { $0.kind == .surprise } }
        #expect(surprise(4) == nil)   // eight rows, four visits
        #expect(surprise(6)?.big == "6×")
    }

    @Test("Crowd never contributes a household name (the server has no such category yet)")
    func crowdHousehold() throws {
        #expect(try Self.db().settingSharesMerchants(true).contributable([(key: "rossmann", category: "household"), (key: "billa", category: "groceries")]).map(\.key) == ["billa"])
    }

    // MARK: editing a purchase

    @Test("moving a line rewrites that receipt's rows and lines in one write; the purchase still totals the receipt")
    func moveLine() throws {
        let d = try Self.saved()
        let wine = d.receiptLines.first { $0.name == "Rotwein" }!
        let m = try d.moving(line: wine.id, to: "groceries")
        let rows = m.transactions.filter { $0.receiptID == "rcpt-1" }
        #expect(Set(rows.map(\.category)) == ["groceries", "household"] && rows.count == 2)   // "other" had only the wine: its row is gone
        #expect(rows.first { $0.category == "groceries" }!.amount == 13.25 && rows.first { $0.category == "household" }!.amount == 6.88)
        #expect(rows.reduce(0) { $0 + Self.cents($1.amount) } == 2013)
        #expect(m.receiptLines.first { $0.id == wine.id }!.category == "groceries")
        // and to a category the receipt did not have: a new row appears
        let n = try d.moving(line: d.receiptLines.first { $0.name == "Spülmittel" }!.id, to: "shopping")
        let sh = n.transactions.filter { $0.receiptID == "rcpt-1" }
        #expect(sh.first { $0.category == "shopping" }!.amount == 1.89 && sh.first { $0.category == "household" }!.amount == 4.99)
        #expect(sh.reduce(0) { $0 + Self.cents($1.amount) } == 2013 && sh.allSatisfy { $0.merchant == "BILLA" && $0.date == "2026-10-12" && $0.source == "ocr" })
    }

    @Test("Undo puts the rows and lines back exactly")
    func undoMove() throws {
        let d = try Self.saved()
        let snap = d.snapshot(ofPurchase: "rcpt-1")
        let m = try d.moving(line: d.receiptLines[0].id, to: "shopping")
        #expect(m.transactions != d.transactions)
        let back = try m.restoring(purchase: snap)
        #expect(Set(back.transactions.map { "\($0.category):\($0.amount)" }) == Set(d.transactions.map { "\($0.category):\($0.amount)" }))
        #expect(back.receiptLines.sorted { $0.id < $1.id } == d.receiptLines.sorted { $0.id < $1.id })
    }

    @Test("Delete purchase removes every row and every line of the receipt and nothing else")
    func deletePurchase() throws {
        let plain: [String: Any] = ["id": "plain", "date": "2026-10-13", "amount": 3.0, "merchant": "Cafe", "category": "eating_out"]
        let two = try Self.saved(Self.saved(Self.db(rows: [plain]), id: "rcpt-1"), id: "rcpt-2")
        let out = try two.deleting(purchase: "rcpt-1")
        #expect(out.transactions.filter { $0.receiptID == "rcpt-1" }.isEmpty && out.receiptLines.filter { $0.receiptID == "rcpt-1" }.isEmpty)
        #expect(out.transactions.filter { $0.receiptID == "rcpt-2" }.count == 3 && out.receiptLines.filter { $0.receiptID == "rcpt-2" }.count == 9)
        #expect(out.transactions.contains { $0.id == "plain" })
    }

    // MARK: pantry

    @Test("Smart Shop on: food and household lines join the pantry, dated the receipt day, 14 days; the wine, the Pfand and the discount do not")
    func pantryOn() throws {
        let d = try Self.db(modules: ["shop"])
        let r = try d.addingPantry(from: Self.filedBilla(), receiptText: Self.billa, date: "2026-10-12")
        #expect(r.added == ["Milch 3,5% 1L", "Joghurt Natur", "Eier 10 Stk", "Klopapier 8 Rollen", "Spülmittel"])
        // an empty emoji is stored as "" and reads back as the store's default 🛒 (as for every pantry item)
        #expect(r.db.pantry.count == 5 && r.db.pantry.allSatisfy { $0.freqDays == 14 && $0.lastBought == "2026-10-12" })
        // a second scan: the known items are not added twice
        #expect(try r.db.addingPantry(from: Self.filedBilla(), receiptText: Self.billa, date: "2026-10-19").added.isEmpty)
    }

    @Test("Smart Shop off: nothing is written to the pantry")
    func pantryOff() throws {
        let r = try Self.db(modules: ["plan"]).addingPantry(from: Self.filedBilla(), receiptText: Self.billa, date: "2026-10-12")
        #expect(r.added.isEmpty && r.db.pantry.isEmpty)
    }

    // MARK: household

    @Test("the drugstore chains classify as household; the supermarkets stay groceries; cleaning words too")
    func household() {
        let c = Classifier()
        for m in ["dm drogerie markt", "DM DANKT 1234 WIEN", "Bipa Filiale 12", "Müller Drogerie", "Rossmann", "Waschmittel Discount", "Reinigung Express", "Haushaltswaren Maier"] {
            #expect(c.classify(m) == "household", "\(m)")
        }
        for m in ["Billa Plus", "Spar", "Hofer", "Interspar"] { #expect(c.classify(m) == "groceries", "\(m)") }
        #expect(Categories.builtIn.firstIndex(of: "household")! == Categories.builtIn.firstIndex(of: "cash")! - 1)
        #expect(Categories.label("household") == "Household & personal care")
    }

    @Test("the demo carries one BILLA receipt split groceries / household / other, in the current cycle, on or before today")
    func demoReceipt() throws {
        let d = try Demo.database(now: Date())
        let id = try #require(d.transactions.first { $0.receiptID != nil }?.receiptID)
        let p = try #require(d.purchase(id))
        #expect(p.merchant == "BILLA" && Set(p.rows.map(\.category)) == ["groceries", "household", "other"] && p.total == 20.60)
        #expect(p.lines.count == 7 && p.lines.reduce(0) { $0 + Self.cents($1.amount) } == 2060)
        let b = CycleBounds.offset(0, rule: d.cycleRule, today: .today())
        #expect(b.contains(iso: p.date) && p.date <= CalendarDay.today().iso)
    }
}

// Flow 12: "Add to pantry" by hand from the purchase sheet, any line of any category.
struct PantryByHandTests {
    typealias R = ReceiptLinesTests

    @Test("a new line becomes a pantry item bought on the receipt day; the same name again logs a purchase; Undo restores")
    func add() throws {
        let d = try R.saved(R.db(modules: []))                              // Smart Shop off: still written
        let wine = d.receiptLines.first { $0.name == "Rotwein" }!
        let (a, new1) = try #require(try d.addingToPantry(line: wine.id))
        #expect(new1 && a.pantry.count == 1 && a.pantry[0].name == "Rotwein" && a.pantry[0].lastBought == "2026-10-12" && a.pantry[0].price == wine.amount)
        #expect(a.pantryHas("rotwein"))
        let (b, new2) = try #require(try a.addingToPantry(line: wine.id))
        #expect(!new2 && b.pantry.count == 1)
        #expect(try b.restoring(pantry: d.pantrySnapshot).pantry.isEmpty)
    }

    @Test("money back (a discount, a Pfand return) and an unknown line add nothing")
    func refuses() throws {
        let d = try R.saved()
        let neg = try #require(d.receiptLines.first { $0.amount < 0 })
        #expect(try d.addingToPantry(line: neg.id) == nil)
        #expect(try d.addingToPantry(line: "nope") == nil)
    }
}
