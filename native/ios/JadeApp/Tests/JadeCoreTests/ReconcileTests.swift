import Testing
import Foundation
@testable import JadeCore

// Flow 12: a scanned receipt and the bank/statement row for the same card payment are ONE purchase.
// The must-pass table from product/journeys/stay-in-control-this-cycle/.src/f12-body.html, plus the holiday
// math, idempotency, totals and the stoplist.

struct ReconcileTests {
    static func tx(_ id: String, _ date: String, _ amt: Double, _ m: String, _ src: String, _ extra: String = "") -> String {
        #"{"id":"\#(id)","date":"\#(date)","amount":\#(amt),"category":"groceries","merchant":"\#(m)","source":"\#(src)"\#(extra)}"#
    }
    static func db(_ rows: [String], country: String = "AT", extra: String = "") throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","country":"\#(country)"\#(extra)}],"transactions":[\#(rows.joined(separator: ","))],"incomes":[]}"#.utf8))
    }
    static func day(_ iso: String) -> CalendarDay { CalendarDay(iso: iso)! }
    static func row(_ d: JadeDB, _ id: String) -> Transaction { d.transactions.first { $0.id == id }! }
    static let billa = "BILLA DANKT 1234 WIEN"
    static let today = day("2024-10-16")   // Wed

    static func totals(_ d: JadeDB, _ today: String = "2024-10-16") -> Double {
        let b = CycleBounds.offset(0, cycleDay: 1, today: day(today))
        return Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: b, budget: Budget(profile: d.profile!)).spent
    }

    // MARK: the must-pass table

    @Test("Sat 12 Oct receipt, bank books Mon 14 Oct under the bank's wording: linked, bank row kept but not counted")
    func satReceiptMonBank() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", 48.10, Self.billa, "bank", #","external_id":"E1""#)])
        #expect(Self.totals(d) == 96.20)                              // the live bug: counted twice
        let out = try d.afterInsert(today: Self.today)
        #expect(Self.row(out, "b").settledBy == "r" && Self.row(out, "b").excluded == true)
        #expect(Self.row(out, "r").excluded != true && Self.row(out, "b").externalID == "E1")
        #expect(Self.totals(out) == 48.10)                            // the shop once
    }

    @Test("transaction_date 12 Oct, booked 16 Oct: linked on the transaction date")
    func txDateWins() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"),
                             Self.tx("b", "2024-10-16", 48.10, Self.billa, "bank", #","tx_date":"2024-10-12","booked_date":"2024-10-16""#)])
        #expect(Self.row(try d.afterInsert(today: Self.today), "b").settledBy == "r")
        // a transaction date more than a day off is not the same purchase, however close the booking looks
        let far = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"),
                               Self.tx("b", "2024-10-14", 48.10, Self.billa, "bank", #","tx_date":"2024-10-09""#)])
        #expect(Self.row(try far.afterInsert(today: Self.today), "b").settledBy == nil)
    }

    @Test("bank row first, receipt scanned two days later: linked on save")
    func bankFirst() throws {
        let d = try Self.db([Self.tx("b", "2024-10-14", 48.10, Self.billa, "bank")])
        #expect(try d.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil })
        let saved = try d.inserting(transactions: [NewTransaction(date: "2024-10-12", merchant: "Billa", amount: 48.10, category: "groceries", source: "ocr", currency: "EUR")], incomes: [], userID: nil)
            .afterInsert(today: Self.today)
        #expect(Self.row(saved, "b").settledBy == saved.transactions.first { $0.source == "ocr" }!.id && Self.totals(saved) == 48.10)
    }

    @Test("48.10 at BILLA and 48.10 at SPAR the same day: each to its own merchant")
    func sameAmountTwoShops() throws {
        let d = try Self.db([Self.tx("r1", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("r2", "2024-10-12", 48.10, "Spar", "ocr"),
                             Self.tx("b2", "2024-10-14", 48.10, "SPAR DANKT 99 GRAZ", "bank"), Self.tx("b1", "2024-10-14", 48.10, Self.billa, "bank")])
        let out = try d.afterInsert(today: Self.today)
        #expect(Self.row(out, "b1").settledBy == "r1" && Self.row(out, "b2").settledBy == "r2")
    }

    @Test("two 4.20 coffees, one receipt: the closest-date row links, the other stays counted")
    func twoCoffees() throws {
        let d = try Self.db([Self.tx("r", "2024-10-14", 4.20, "Landtmann", "ocr"),
                             Self.tx("far", "2024-10-16", 4.20, "LANDTMANN 55", "bank"), Self.tx("near", "2024-10-15", 4.20, "LANDTMANN 54", "bank")])
        let out = try d.afterInsert(today: Self.today)
        #expect(Self.row(out, "near").settledBy == "r" && Self.row(out, "far").settledBy == nil && Self.row(out, "far").excluded != true)
        // and a second run is a no-op: the other coffee has no receipt left to find
        #expect(try out.afterInsert(today: Self.today).plaintext == out.plaintext)
        // an exact tie on distance is asked, never guessed
        let tie = try Self.db([Self.tx("r", "2024-10-14", 4.20, "Landtmann", "ocr"), Self.tx("a", "2024-10-15", 4.20, "LANDTMANN 1", "bank"), Self.tx("b", "2024-10-15", 4.20, "LANDTMANN 2", "bank")])
        #expect(try tie.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil })
        #expect(tie.reconcileProposal(today: Self.today)?.bank.id == "a")
    }

    @Test("a bank row nine days later is not the receipt's payment")
    func nineDaysLater() throws {
        let d = try Self.db([Self.tx("r", "2024-10-01", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-10", 48.10, Self.billa, "bank")])
        let out = try d.afterInsert(today: Self.day("2024-10-10"))
        #expect(out.transactions.allSatisfy { $0.settledBy == nil } && out.reconcileProposal(today: Self.day("2024-10-10")) == nil)
    }

    @Test("52.10 incl. tip against SUMUP *CAFE: likely, asked; Yes links, No is never asked again")
    func tipAtProcessor() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 52.10, "Cafe Central", "ocr"), Self.tx("b", "2024-10-14", 52.10, "SUMUP *CAFE", "bank")])
        let out = try d.afterInsert(today: Self.today)
        #expect(out.transactions.allSatisfy { $0.settledBy == nil })                       // never automatic
        let p = try #require(out.reconcileProposal(today: Self.today))
        #expect(p.receipt.id == "r" && p.bank.id == "b")
        let yes = try out.linking([(receipt: "r", bank: "b")])
        #expect(Self.row(yes, "b").settledBy == "r" && Self.totals(yes) == 52.10)
        let no = try out.decliningLink(receipt: "r", bank: "b")
        #expect(no.reconcileProposal(today: Self.today) == nil && no.reconcileDeclined.count == 1)
        #expect(try no.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil })
    }

    @Test("a cash receipt with no bank row is counted once and nothing is proposed")
    func cashReceipt() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 12.30, "Bäckerei", "ocr"), Self.tx("o", "2024-10-13", 80, "MIETE", "bank")])
        let out = try d.afterInsert(today: Self.today)
        #expect(out.plaintext == d.plaintext && out.reconcileProposal(today: Self.today) == nil && Self.totals(out) == 92.30)
    }

    @Test("the same receipt scanned twice is caught by the existing duplicate check")
    func scannedTwice() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr")])
        #expect(Reconcile.isDuplicate(in: d, date: "2024-10-12", amount: 48.10, merchant: "Billa"))
        #expect(!Reconcile.isDuplicate(in: d, date: "2024-10-12", amount: 48.11, merchant: "Billa"))
    }

    @Test("unlink, then sync again: the bank row counts, is not re-linked, and is not re-imported")
    func unlinkThenSync() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", 48.10, Self.billa, "bank", #","external_id":"E1""#)])
        let linked = try d.afterInsert(today: Self.today)
        // while settled, the next sync still sees its external_id: not re-imported
        let fetched = FetchedTransaction(externalID: "E1", date: "2024-10-14", merchant: Self.billa, amount: 48.10, currency: "EUR", side: "DBIT", mcc: nil)
        let conn = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        #expect(BankSync.plan(fetched: [fetched], connection: conn, db: linked, classifier: BankSync.classifier(for: linked)).transactions.isEmpty)
        let un = try linked.unlinking(receiptID: "r")
        #expect(Self.row(un, "b").settledBy == nil && Self.row(un, "b").excluded != true && Self.totals(un) == 96.20)
        let again = try un.afterInsert(today: Self.today)
        #expect(again.plaintext == un.plaintext && Self.row(again, "b").excluded != true)
        #expect(BankSync.plan(fetched: [fetched], connection: conn, db: again, classifier: BankSync.classifier(for: again)).transactions.isEmpty)
    }

    @Test("a refund of the shop a week later is never linked to the receipt")
    func refundNeverLinked() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"),
                             Self.tx("f", "2024-10-14", -48.10, Self.billa, "bank", #","kind":"refund""#),
                             Self.tx("f2", "2024-10-14", 48.10, Self.billa, "bank", #","kind":"refund""#)])
        #expect(try d.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil })
    }

    // MARK: more

    @Test("AT 2026: Monday 26 Oct is a holiday, so a Friday receipt books Tuesday and still links")
    func atHoliday() throws {
        let fri = Self.day("2026-10-23")
        #expect(Reconcile.weekday(fri) == 4 && Reconcile.weekday(Self.day("2026-10-26")) == 0)
        #expect(Reconcile.holidays(year: 2026, country: "AT").contains(Self.day("2026-10-26").serial))
        #expect(!Reconcile.isBankingDay(Self.day("2026-10-26"), country: "AT") && Reconcile.isBankingDay(Self.day("2026-10-26"), country: "FR"))
        #expect(Reconcile.addBankingDays(fri, 3, country: "AT") == Self.day("2026-10-29"))
        let d = try Self.db([Self.tx("r", "2026-10-23", 30, "Billa", "ocr"), Self.tx("b", "2026-10-27", 30, Self.billa, "bank")])
        #expect(Self.row(try d.afterInsert(today: Self.day("2026-10-28")), "b").settledBy == "r")
        // Thursday Oct 29 is the 3rd banking day; Fri 30 is the 4th: out of range
        let late = try Self.db([Self.tx("r", "2026-10-23", 30, "Billa", "ocr"), Self.tx("b", "2026-10-30", 30, Self.billa, "bank")])
        #expect(Self.row(try late.afterInsert(today: Self.day("2026-10-31")), "b").settledBy == nil)
    }

    @Test("Easter-based holidays: AT 2026/2027, DE 2026/2027")
    func easterHolidays() {
        func h(_ y: Int, _ c: String) -> Set<String> { Set(Reconcile.holidays(year: y, country: c).map { CalendarDay(serial: $0).iso }) }
        #expect(Reconcile.easter(2026).iso == "2026-04-05" && Reconcile.easter(2027).iso == "2027-03-28")
        #expect(h(2026, "DE") == ["2026-01-01", "2026-05-01", "2026-10-03", "2026-12-25", "2026-12-26", "2026-04-03", "2026-04-06", "2026-05-14", "2026-05-25"])
        #expect(h(2027, "DE") == ["2027-01-01", "2027-05-01", "2027-10-03", "2027-12-25", "2027-12-26", "2027-03-26", "2027-03-29", "2027-05-06", "2027-05-17"])
        #expect(h(2026, "AT") == ["2026-01-01", "2026-01-06", "2026-05-01", "2026-08-15", "2026-10-26", "2026-11-01", "2026-12-08", "2026-12-25", "2026-12-26",
                                  "2026-04-06", "2026-05-14", "2026-05-25", "2026-06-04"])
        #expect(h(2027, "AT").isSuperset(of: ["2027-03-29", "2027-05-06", "2027-05-17", "2027-05-27"]) && !h(2027, "AT").contains("2027-03-26"))
        #expect(h(2026, "FR").isEmpty)
    }

    @Test("running twice changes nothing")
    func idempotent() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", 48.10, Self.billa, "bank"),
                             Self.tx("r2", "2024-10-12", 52.10, "Cafe Central", "ocr"), Self.tx("b2", "2024-10-14", 52.10, "SUMUP *CAFE", "bank")])
        let once = try d.afterInsert(today: Self.today)
        #expect(try once.afterInsert(today: Self.today).plaintext == once.plaintext)
        #expect(try once.applyingReconciliation(today: Self.today).plaintext == once.plaintext)
    }

    @Test("amounts must match to the cent, same currency")
    func cents() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", 48.11, Self.billa, "bank")])
        #expect(try d.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil } && d.reconcileProposal(today: Self.today) == nil)
    }

    @Test("another currency: within 3% after conversion it is asked, never automatic; further off it is nothing")
    func foreignCurrency() throws {
        let usd = FX.convert(48.10, from: "EUR", to: "USD", live: nil)!
        func case_(_ amt: Double) throws -> JadeDB {
            try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", (amt * 100).rounded() / 100, Self.billa, "bank", #","currency":"USD""#)])
        }
        let near = try case_(usd * 1.02)
        #expect(try near.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil } && near.reconcileProposal(today: Self.today) != nil)
        #expect(try case_(usd * 1.10).reconcileProposal(today: Self.today) == nil)
    }

    @Test("place names and card boilerplate never make a merchant match")
    func stoplist() throws {
        #expect(!Reconcile.merchantFit("BILLA WIEN", "Ströck WIEN", rules: []))
        #expect(Reconcile.merchantFit("Billa", Self.billa, rules: []))
        #expect(Reconcile.merchantFit("Billa Plus", "BILLA DANKT 1234 WIEN", rules: []))
        #expect(Reconcile.merchantFit("DM", "DM 4711", rules: []))                              // same cleaned key
        #expect(Reconcile.merchantFit("Merkur Markt", "Kartenzahlung Merkur", rules: []))
        #expect(!Reconcile.merchantFit("Cafe Central", "SUMUP *CAFE CENTRAL", rules: []))      // a processor is never a match on its own
        #expect(!Reconcile.merchantFit("SQ *ROASTERS", "SQ *ROASTERS", rules: []))
        #expect(Reconcile.merchantFit("Hofer KG", "H O F E R", rules: ["hofer"]) == false)
        #expect(!Reconcile.merchantFit("dm drogerie markt", "DM-FIL 0123 SAGT DANKE", rules: []))
        #expect(Reconcile.merchantFit("dm drogerie markt", "DM-FIL 0123 SAGT DANKE", rules: ["dm"]))   // same user rule
        // different shop, same amount and day: amount + date hold but it is asked, never linked
        let d = try Self.db([Self.tx("r", "2024-10-12", 9.90, "Billa Wien", "ocr"), Self.tx("b", "2024-10-14", 9.90, "Ströck WIEN", "bank")])
        #expect(try d.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil } && d.reconcileProposal(today: Self.today) != nil)
    }

    @Test("a receipt older than ten days with no link is no longer considered")
    func window() throws {
        let d = try Self.db([Self.tx("r", "2024-10-01", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-03", 48.10, Self.billa, "bank")])
        #expect(Self.row(try d.afterInsert(today: Self.day("2024-10-11")), "b").settledBy == "r")      // day 10: still considered
        #expect(Self.row(try d.afterInsert(today: Self.day("2024-10-12")), "b").settledBy == nil)      // day 11: not
    }

    @Test("statement imports are matched like bank rows; DE counts Good Friday, weekend-only elsewhere")
    func importAndCountry() throws {
        let d = try Self.db([Self.tx("r", "2026-04-02", 20, "Rewe", "ocr"), Self.tx("b", "2026-04-07", 20, "REWE SAGT DANKE 12 BERLIN", "import")], country: "DE")
        // Thu 2 Apr; Good Friday 3, weekend, Easter Monday 6 are skipped: Tue 7 Apr is the first banking day
        #expect(Self.row(try d.afterInsert(today: Self.day("2026-04-08")), "b").settledBy == "r")
        let none = try Self.db([Self.tx("r", "2026-04-02", 20, "Rewe", "ocr"), Self.tx("b", "2026-04-07", 20, "REWE SAGT DANKE 12 BERLIN", "import")], country: "FR")
        #expect(Self.row(try none.afterInsert(today: Self.day("2026-04-08")), "b").settledBy == "r")  // 5 calendar days, within 3 banking days
    }

    @Test("Count again on a settled bank row unlinks it first; a link whose receipt is gone is released")
    func countUnlinks() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", 48.10, Self.billa, "bank")])
        let linked = try d.afterInsert(today: Self.today)
        let key = Corrections.key(Self.billa)
        #expect(linked.isMerchantExcluded(key))
        let counted = try linked.togglingMerchantExcluded(key)
        #expect(Self.row(counted, "b").settledBy == nil && Self.row(counted, "b").excluded != true && counted.reconcileDeclined.count == 1)
        #expect(try counted.afterInsert(today: Self.today).plaintext == counted.plaintext)          // not re-linked
        // the receipt row deleted: the bank row counts again instead of staying hidden forever
        let gone = try JadeDB(plaintext: StoreWrite.apply(to: linked.plaintext) { o in o["transactions"] = (o["transactions"] as! [[String: Any]]).filter { $0["id"] as? String != "r" } })
        let freed = try gone.afterInsert(today: Self.today)
        #expect(Self.row(freed, "b").settledBy == nil && Self.row(freed, "b").excluded != true)
    }

    @Test("bank sync stores the transaction/booking dates beside the display date")
    func syncStoresDates() throws {
        let f = FetchedTransaction(externalID: "E9", date: "2024-10-16", merchant: Self.billa, amount: 5, currency: "EUR", side: "DBIT", mcc: nil,
                                   txDate: "2024-10-12", bookingDate: "2024-10-16", valueDate: "2024-10-15")
        let conn = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let d = try Self.db([])
        let t = try #require(BankSync.plan(fetched: [f], connection: conn, db: d, classifier: BankSync.classifier(for: d)).transactions.first)
        #expect(t.date == "2024-10-16" && t.txDate == "2024-10-12" && t.bookedDate == "2024-10-16")
        let dec = try JSONDecoder().decode(FetchedTransaction.self, from: Data(#"{"external_id":null,"date":"2024-10-16","merchant":"x","amount":1,"side":"DBIT"}"#.utf8))
        #expect(dec.txDate == nil && dec.bookingDate == nil && dec.valueDate == nil)
        let full = try JSONDecoder().decode(FetchedTransaction.self, from: Data(#"{"external_id":"a","date":"2024-10-16","merchant":"x","amount":1,"side":"DBIT","tx_date":"2024-10-12","booking_date":"2024-10-16","value_date":null}"#.utf8))
        #expect(full.txDate == "2024-10-12" && full.bookingDate == "2024-10-16" && full.valueDate == nil)
    }

    // MARK: verifier cases (F4, F7, F10-F13b, F17) and the second-round rules

    static func counted(_ d: JadeDB) -> Int { d.transactions.filter { $0.excluded != true }.reduce(0) { $0 + Int(($1.amount * 100).rounded()) } }

    @Test("F10-F13b: different shops that share only a business-type word or a town are counted twice, asked, never merged")
    func genericWords() throws {
        let cases: [(String, String, Double)] = [("Cafe Central", "CAFE SPERL", 4.20), ("Restaurant Mayer", "RESTAURANT GRILLHAUS", 45), ("Apotheke Zum Löwen", "APOTHEKE ZUR SONNE", 12.90),
                                                  ("OMV Tankstelle", "SHELL TANKSTELLE 12", 65), ("Spar Wels", "BIPA WELS", 15.90), ("Spar Supermarkt", "ADEG SUPERMARKT 12", 15.90),
                                                  ("Billa Steyr", "ROSSMANN STEYR", 9), ("Bäckerei Hofer", "BÄCKEREI MAYER", 3.40), ("Spar Dornbirn", "DM DORNBIRN", 7), ("Edeka Hamburg", "ALDI HAMBURG", 20)]
        for (r, b, a) in cases {
            let d = try Self.db([Self.tx("r", "2024-10-12", a, r, "ocr"), Self.tx("b", "2024-10-13", a, b, "bank")])
            let out = try d.afterInsert(today: Self.today)
            #expect(out.transactions.allSatisfy { $0.settledBy == nil } && Self.counted(out) == Int((a * 200).rounded()), "\(r) vs \(b)")
            #expect(out.reconcileProposal(today: Self.today) != nil, "\(r) vs \(b) is asked")
        }
    }

    @Test("a word shared by three distinct merchants in the store is generic: asked, not linked")
    func commonWord() throws {
        let two = try Self.db([Self.tx("r", "2024-10-12", 20, "Haas Optik", "ocr"), Self.tx("b", "2024-10-13", 20, "HAAS BAU 12", "bank")])
        #expect(Self.row(try two.afterInsert(today: Self.today), "b").settledBy == "r")      // 2 merchants: still distinctive
        let three = try Self.db([Self.tx("r", "2024-10-12", 20, "Haas Optik", "ocr"), Self.tx("b", "2024-10-13", 20, "HAAS BAU 12", "bank"), Self.tx("m", "2024-09-01", 5, "Haas Garten", "manual")])
        let out = try three.afterInsert(today: Self.today)
        #expect(out.transactions.allSatisfy { $0.settledBy == nil } && out.reconcileProposal(today: Self.today) != nil)
        // Billa under many wordings stays one merchant
        let billa = try Self.db([Self.tx("r", "2024-10-12", 20, "Billa", "ocr"), Self.tx("b", "2024-10-13", 20, "BILLA DANKT 1 WIEN", "bank"),
                                 Self.tx("m1", "2024-09-01", 5, "BILLA DANKT 2 GRAZ", "bank"), Self.tx("m2", "2024-09-02", 5, "BILLA DANKT 3 LINZ", "bank")])
        #expect(Self.row(try billa.afterInsert(today: Self.today), "b").settledBy == "r")
    }

    @Test("F7a: receipt + bank sync + statement import of one payment is counted once")
    func bankAndImportAndReceipt() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("bank", "2024-10-14", 48.10, Self.billa, "bank", #","external_id":"E1""#),
                             Self.tx("imp", "2024-10-12", 48.10, "BILLA 1234 WIEN FIL", "import")])
        #expect(Self.counted(d) == 14430)
        let out = try d.afterInsert(today: Self.today)
        #expect(Self.counted(out) == 4810 && Self.row(out, "imp").settledBy == "bank" && Self.row(out, "bank").settledBy == "r")
        #expect(try out.afterInsert(today: Self.today).plaintext == out.plaintext)
        #expect(out.settlement(of: "imp") == .copyOfBank && out.settlement(of: "r") == .receipt(bookedDate: "2024-10-14"))
    }

    @Test("F7b: bank and import booked the same day with a receipt: once, and never 3x")
    func sameDayTwins() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("bank", "2024-10-14", 48.10, Self.billa, "bank"), Self.tx("imp", "2024-10-14", 48.10, "BILLA 1234 WIEN FIL", "import")])
        let out = try d.afterInsert(today: Self.today)
        #expect(Self.counted(out) == 4810 && out.reconcileProposal(today: Self.today) == nil)
        // the bank row is the survivor, even without a receipt
        let two = try Self.db([Self.tx("bank", "2024-10-14", 48.10, Self.billa, "bank"), Self.tx("imp", "2024-10-15", 48.10, "BILLA 1234 WIEN FIL", "import")])
        let o2 = try two.afterInsert(today: Self.today)
        #expect(Self.counted(o2) == 4810 && Self.row(o2, "imp").settledBy == "bank" && Self.row(o2, "bank").settledBy == nil)
        // an import 4 days away is another payment
        let far = try Self.db([Self.tx("bank", "2024-10-14", 48.10, Self.billa, "bank"), Self.tx("imp", "2024-10-18", 48.10, "BILLA 1234 WIEN FIL", "import")])
        #expect(Self.counted(try far.afterInsert(today: Self.today)) == 9620)
    }

    @Test("two import copies for one bank row: asked, then one answer settles it")
    func twinTie() throws {
        let d = try Self.db([Self.tx("bank", "2024-10-14", 4.20, "LANDTMANN 54", "bank"), Self.tx("i1", "2024-10-14", 4.20, "LANDTMANN WIEN", "import"), Self.tx("i2", "2024-10-14", 4.20, "LANDTMANN WIEN 2", "import")])
        let out = try d.afterInsert(today: Self.today)
        #expect(out.transactions.allSatisfy { $0.settledBy == nil })
        let p = try #require(out.reconcileProposal(today: Self.today))
        #expect(p.twin && p.receipt.id == "bank")
        let yes = try out.linking([(receipt: p.receipt.id, bank: p.bank.id)])
        #expect(Self.row(yes, p.bank.id).settledBy == "bank")
        // no again for the same pair
        #expect(try out.decliningLink(receipt: p.receipt.id, bank: p.bank.id).reconcileProposal(today: Self.today)?.bank.id != p.bank.id)
    }

    @Test("the statement preview calls a bank-synced payment 'already in'")
    func previewTwin() throws {
        let d = try Self.db([Self.tx("bank", "2024-10-14", 48.10, Self.billa, "bank")])
        let idx = Reconcile.TwinIndex(d)
        #expect(idx.contains(date: "2024-10-12", amount: 48.10, merchant: "BILLA 1234 WIEN FIL", currency: "EUR"))
        #expect(!idx.contains(date: "2024-10-12", amount: 48.11, merchant: "BILLA 1234 WIEN FIL", currency: "EUR"))
        #expect(!idx.contains(date: "2024-10-12", amount: 48.10, merchant: "SPAR", currency: "EUR"))
        #expect(!idx.contains(date: "2024-10-20", amount: 48.10, merchant: "BILLA", currency: "EUR"))
    }

    @Test("F4a/F4b: an OCR date slip with the cent and the shop right is asked, never linked")
    func ocrDateSlips() throws {
        for (rd, bd) in [("2024-09-14", "2024-10-14"), ("2024-10-14", "2024-09-14"), ("2024-10-01", "2024-10-07"), ("2024-10-20", "2024-10-28"), ("2024-10-13", "2024-10-18")] {
            let d = try Self.db([Self.tx("r", rd, 48.10, "Billa", "ocr", #","created_at":"2024-10-15T08:00:00.000Z""#), Self.tx("b", bd, 48.10, Self.billa, "bank")])
            let out = try d.afterInsert(today: Self.day("2024-10-16"))
            #expect(out.transactions.allSatisfy { $0.settledBy == nil } && out.reconcileProposal(today: Self.day("2024-10-16")) != nil, "\(rd) vs \(bd)")
            let p = try #require(out.reconcileProposal(today: Self.day("2024-10-16")))
            let yes = try out.linking([(receipt: p.receipt.id, bank: p.bank.id)])
            #expect(Self.counted(out) == 9620 && Self.counted(yes) == 4810)
        }
        // the digit rule is exact: 14 vs 17 is not a listed confusion, other shop, other cent: nothing
        let d = try Self.db([Self.tx("r", "2024-10-12", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-20", 48.10, "SPAR 1", "bank")])
        #expect(d.reconcileProposal(today: Self.day("2024-10-16")) == nil)
        let c = try Self.db([Self.tx("r", "2024-09-14", 48.10, "Billa", "ocr"), Self.tx("b", "2024-10-14", 48.11, Self.billa, "bank")])
        #expect(c.reconcileProposal(today: Self.day("2024-10-16")) == nil)
    }

    @Test("F17: a receipt scanned late keeps its ten days from the scan")
    func lateScan() throws {
        let extra = #","created_at":"2024-10-14T09:00:00.000Z""#
        let d = try Self.db([Self.tx("r", "2024-10-02", 48.10, "Billa", "ocr", extra), Self.tx("b", "2024-10-04", 48.10, Self.billa, "bank")])
        #expect(Self.row(try d.afterInsert(today: Self.day("2024-10-14")), "b").settledBy == "r")
        #expect(Self.row(try d.afterInsert(today: Self.day("2024-10-25")), "b").settledBy == nil)   // 11 days after the scan
    }

    @Test("Yes re-checks the pair: a row that was excluded, linked elsewhere or changed amount is a no-op")
    func linkingRechecks() throws {
        let d = try Self.db([Self.tx("r", "2024-10-12", 52.10, "Cafe Central", "ocr"), Self.tx("b", "2024-10-14", 52.10, "SUMUP *CAFE", "bank")])
        #expect(Self.row(try d.linking([(receipt: "r", bank: "b")]), "b").settledBy == "r")
        let ex = try Self.db([Self.tx("r", "2024-10-12", 52.10, "Cafe Central", "ocr"), Self.tx("b", "2024-10-14", 52.10, "SUMUP *CAFE", "bank", #","excluded":true"#)])
        #expect(try ex.linking([(receipt: "r", bank: "b")]).plaintext == ex.plaintext)
        let other = try Self.db([Self.tx("r", "2024-10-12", 52.10, "Cafe Central", "ocr"), Self.tx("b", "2024-10-14", 52.10, "SUMUP *CAFE", "bank", #","settled_by":"zzz","excluded":true"#)])
        #expect(try other.linking([(receipt: "r", bank: "b")]).plaintext == other.plaintext)
        let amt = try Self.db([Self.tx("r", "2024-10-12", 52.10, "Cafe Central", "ocr"), Self.tx("b", "2024-10-14", 60, "SUMUP *CAFE", "bank")])
        #expect(try amt.linking([(receipt: "r", bank: "b")]).plaintext == amt.plaintext)
        #expect(try d.linking([(receipt: "gone", bank: "b")]).plaintext == d.plaintext)
        // one receipt can take only one bank row
        let two = try Self.db([Self.tx("r", "2024-10-12", 4.20, "Cafe Central", "ocr"), Self.tx("a", "2024-10-14", 4.20, "SUMUP *A", "bank"), Self.tx("b", "2024-10-14", 4.20, "SUMUP *B", "bank")])
        let out = try two.linking([(receipt: "r", bank: "a"), (receipt: "r", bank: "b")])
        #expect(out.transactions.filter { $0.settledBy != nil }.count == 1)
    }
}
