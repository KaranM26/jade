import Testing
import Foundation
@testable import JadeCore

// Header-aware CSV/XLSX import. Every file below is synthetic, shaped after the public
// export format of the named app or bank; not a real file. Each case reads the text the way
// the sheet does (decode → csv → detect → preview) and asserts, row by row:
// date | merchant | signed amount | category | what money in is (+kind) | currency if foreign.

struct CSVImportTests {
    static let db = try! JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"custom_categories":[{"key":"hobbys","label":"Hobbys"}]}"#.utf8))

    static func read(_ text: String) -> (cols: StatementImport.Columns, rows: [[String]]) {
        let rows = StatementImport.csv(text); return (StatementImport.detect(rows), rows)
    }
    static func run(_ text: String, db: JadeDB = db) -> (cols: StatementImport.Columns, p: StatementImport.Preview) {
        let (c, rows) = read(text)
        return (c, StatementImport.preview(rows, columns: c, existing: db))
    }
    static func line(_ r: StatementImport.Row) -> String {
        "\(r.date)|\(r.merchant)|\(r.isCredit ? "+" : "-")\(JSNumber.string(r.amount))|\(r.category)|\(r.credit?.rawValue ?? "")|\(r.currency ?? "")"
    }
    static func lines(_ p: StatementImport.Preview) -> [String] { p.rows.map(line) }

    // MARK: one per format

    @Test("YNAB: Outflow / Inflow, Payee, the specific Category over the group, $ symbols")
    func ynab() {
        let t = """
        "Account","Flag","Date","Payee","Category Group/Category","Category Group","Category","Memo","Outflow","Inflow","Cleared"
        "Checking","","15/01/2026","BILLA","Everyday: Groceries","Everyday","Groceries","weekly","$23.90","$0.00","Cleared"
        "Checking","","16/01/2026","Cinema","Fun: Hobbys","Fun","Hobbys","","$12.40","$0.00","Cleared"
        "Checking","","31/01/2026","Employer GmbH","Inflow: Ready to Assign","Inflow","Ready to Assign","Salary","$0.00","$2,600.00","Cleared"
        """
        let (c, p) = Self.run(t)
        #expect(c.detected && c.date == 2 && c.merchant == 3 && c.amount == nil && c.moneyOut == 8 && c.moneyIn == 9 && c.category == 6)
        #expect(Self.lines(p) == ["2026-01-15|BILLA|-23.9|groceries||", "2026-01-16|Cinema|-12.4|hobbys||", "2026-01-31|Employer GmbH|+2600||income|"])
        #expect(p.rows[2].credit == .income && !p.rows[2].creditSure && p.unreadable == 0 && p.skipped == 0)
    }

    @Test("MoneyMoney: Name over Verwendungszweck, Datum over Wertstellung, a foreign Währung kept on the row")
    func moneyMoney() {
        let t = """
        Datum;Wertstellung;Kategorie;Name;Verwendungszweck;Konto;Bank;Betrag;Währung
        05.01.2026;06.01.2026;Haushalt;HOFER DANKT 0815;Einkauf;Giro;Erste;-38,15;EUR
        07.01.2026;07.01.2026;;Wiener Linien;Jahreskarte;Giro;Erste;-2,40;EUR
        09.01.2026;09.01.2026;;Booking.com;Hotel;Kreditkarte;Erste;-1.250,00;USD
        """
        let (c, p) = Self.run(t)
        #expect(c.detected && c.date == 0 && c.merchant == 3 && c.amount == 7 && c.category == 2 && c.currency == 8)
        #expect(Self.lines(p) == ["2026-01-05|HOFER DANKT 0815|-38.15|groceries||", "2026-01-07|Wiener Linien|-2.4|transport||", "2026-01-09|Booking.com|-1250|travel||USD"])
    }

    @Test("Sparkasse CSV-CAMT: Buchungstag over Valutadatum, Beguenstigter/Zahlungspflichtiger over Buchungstext")
    func sparkasse() {
        let t = """
        "Auftragskonto";"Buchungstag";"Valutadatum";"Buchungstext";"Verwendungszweck";"Beguenstigter/Zahlungspflichtiger";"Kontonummer";"BLZ";"Betrag";"Waehrung";"Info"
        "DE00 0000 0000 0000";"05.01.26";"06.01.26";"KARTENZAHLUNG";"REWE SAGT DANKE";"REWE Markt GmbH";"";"";"-23,90";"EUR";"Umsatz gebucht"
        "DE00 0000 0000 0000";"30.01.26";"30.01.26";"GEHALT";"Januar";"Arbeitgeber AG";"";"";"2.600,00";"EUR";"Umsatz gebucht"
        """
        let (c, p) = Self.run(t)
        #expect(c.date == 1 && c.merchant == 5 && c.amount == 8 && c.currency == 9)
        #expect(Self.lines(p) == ["2026-01-05|REWE Markt GmbH|-23.9|groceries||", "2026-01-30|Arbeitgeber AG|+2600||income|"])
    }

    @Test("N26: Amount (EUR) is the amount, the foreign amount and rate are not")
    func n26() {
        let t = """
        "Date","Payee","Account number","Transaction type","Payment reference","Amount (EUR)","Amount (Foreign Currency)","Type Foreign Currency","Exchange Rate"
        "2026-01-05","Spotify","","Presentment","Premium","-9.99","","",""
        "2026-01-06","Booking.com","","Presentment","","-41.9","46.00","USD","1.0978"
        "2026-01-07","Max Mustermann","AT00","Income","Rueckzahlung","50","","",""
        """
        let (c, p) = Self.run(t)
        #expect(c.date == 0 && c.merchant == 1 && c.amount == 5 && c.currency == nil)
        #expect(Self.lines(p) == ["2026-01-05|Spotify|-9.99|subscriptions||", "2026-01-06|Booking.com|-41.9|travel||", "2026-01-07|Max Mustermann|+50||income|"])
    }

    @Test("Revolut: Started Date (a datetime) wins, REVERTED is skipped and counted, a GBP row keeps its code")
    func revolut() {
        let t = """
        Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
        CARD_PAYMENT,Current,2026-01-05 14:22:01,2026-01-06 09:10:00,Lidl,-12.40,0.00,EUR,COMPLETED,987.60
        CARD_PAYMENT,Current,2026-01-07 10:00:00,2026-01-07 10:00:05,Netflix,-13.99,0.00,EUR,REVERTED,987.60
        CARD_PAYMENT,Current,2026-01-08 18:30:00,2026-01-09 08:00:00,Cafe Central,-6.50,0.00,GBP,COMPLETED,981.10
        TOPUP,Current,2026-01-10 09:00:00,2026-01-10 09:00:10,Top-up by *1234,200.00,0.00,EUR,COMPLETED,1181.10
        CARD_PAYMENT,Current,2026-01-11 12:00:00,,Zara,-30.00,0.00,EUR,PENDING,1151.10
        """
        let (c, p) = Self.run(t)
        #expect(c.date == 2 && c.merchant == 4 && c.amount == 5 && c.currency == 7 && c.state == 8)
        #expect(Self.lines(p) == ["2026-01-05|Lidl|-12.4|groceries||", "2026-01-08|Cafe Central|-6.5|eating_out||GBP",
                                  "2026-01-10|Top-up by *1234|+200||transfer|", "2026-01-11|Zara|-30|shopping||"])
        #expect(p.skipped == 1 && p.unreadable == 0)
    }

    @Test("an Austrian export: a four-line preamble is skipped, Soll / Haben are money out / in")
    func austrian() {
        let t = """
        Kontoauszug;;;;
        Kontonummer;AT12 3456 7890 1234 5678;;;
        Zeitraum;01.01.2026 - 31.01.2026;;;
        Kontostand;1.234,56;;;
        Buchungsdatum;Buchungstext;Soll;Haben;Valuta
        05.01.2026;BILLA DANKT 1234;23,90;;05.01.2026
        15.01.2026;Umbuchung Sparkonto;;300,00;15.01.2026
        31.01.2026;GEHALT ARBEITGEBER GMBH;;2.600,00;31.01.2026
        """
        let (c, p) = Self.run(t)
        #expect(c.header == 4 && c.date == 0 && c.merchant == 1 && c.moneyOut == 2 && c.moneyIn == 3 && c.amount == nil)
        #expect(Self.lines(p) == ["2026-01-05|BILLA DANKT 1234|-23.9|groceries||", "2026-01-15|Umbuchung Sparkonto|+300||transfer|", "2026-01-31|GEHALT ARBEITGEBER GMBH|+2600||income|"])
        #expect(p.unreadable == 0)
    }

    @Test("an S/H column says which way an unsigned amount goes")
    func signColumn() {
        let t = """
        Datum;Text;Betrag;S/H
        05.01.2026;BILLA DANKT 1234;23,90;S
        31.01.2026;GEHALT;2600,00;H
        02.02.2026;Mystery;5,00;?
        """
        let (c, p) = Self.run(t)
        #expect(c.amount == 2 && c.sign == 3)
        #expect(Self.lines(p) == ["2026-01-05|BILLA DANKT 1234|-23.9|groceries||", "2026-01-31|GEHALT|+2600||income|"])
        #expect(p.unreadable == 1)
    }

    @Test("Windows-1252 umlauts and a UTF-8 BOM both read; the BOM never glues itself to the header")
    func encodings() throws {
        let csv = "Buchungsdatum;Buchungstext;Betrag\n05.01.2026;Bäckerei Müller;-4,80\n06.01.2026;Cafe Central Östereich;-3,20\n"
        let enc = try #require(csv.data(using: .windowsCP1252))
        let w = try #require(StatementImport.decode(enc))
        #expect(w == csv)
        #expect(Self.lines(Self.run(w).p) == ["2026-01-05|Bäckerei Müller|-4.8|eating_out||", "2026-01-06|Cafe Central Östereich|-3.2|eating_out||"])
        let bom = Data([0xEF, 0xBB, 0xBF]) + Data(csv.utf8)
        let b = try #require(StatementImport.decode(bom))
        #expect(StatementImport.csv(b)[0][0] == "Buchungsdatum" && b == csv)
        let (c, p) = Self.run(b)
        #expect(c.detected && c.date == 0 && p.rows.count == 2)
    }

    @Test("a category column is used when it names one of the user's categories (key, English, German, custom), else ignored")
    func categoryColumn() {
        let t = """
        Datum;Name;Kategorie;Betrag
        05.01.2026;Laden Eins;Groceries;-10,00
        06.01.2026;Laden Zwei;Lebensmittel;-11,00
        07.01.2026;Laden Drei;eating out;-12,00
        08.01.2026;Laden Vier;Hobbys;-13,00
        09.01.2026;Laden Fünf;Reisen;-14,00
        10.01.2026;BILLA DANKT;Unbekannt Neu;-15,00
        """
        let (c, p) = Self.run(t)
        #expect(c.category == 2)
        #expect(Self.lines(p) == ["2026-01-05|Laden Eins|-10|groceries||", "2026-01-06|Laden Zwei|-11|groceries||", "2026-01-07|Laden Drei|-12|eating_out||",
                                  "2026-01-08|Laden Vier|-13|hobbys||", "2026-01-09|Laden Fünf|-14|travel||", "2026-01-10|BILLA DANKT|-15|groceries||"])
        // nothing is created from the file
        #expect(!Self.db.categoryKeys.contains("unbekannt neu") && p.rows.allSatisfy { Self.db.categoryKeys.contains($0.category) })
    }

    @Test("two files: each its own header, one preview, the overlapping row is a repeat, a known row is already in the store")
    func twoFiles() throws {
        let a = "Buchungsdatum;Buchungstext;Betrag\n05.01.2026;BILLA DANKT 1234;-23,90\n06.01.2026;Wiener Linien;-2,40\n"
        let b = "Type,Started Date,Description,Amount,Currency,State\nCARD_PAYMENT,2026-01-06 08:00:00,Wiener Linien,-2.40,EUR,COMPLETED\nCARD_PAYMENT,2026-01-07 08:00:00,Hofer,-8.10,EUR,COMPLETED\nCARD_PAYMENT,2026-01-02 08:00:00,Spar,-5.00,EUR,COMPLETED\n"
        let store = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[{"id":"t","date":"2026-01-02","merchant":"Spar","amount":5,"category":"groceries"}]}"#.utf8))
        let (ra, rb) = (StatementImport.csv(a), StatementImport.csv(b))
        let p = StatementImport.preview([.init(rows: ra, columns: StatementImport.detect(ra)), .init(rows: rb, columns: StatementImport.detect(rb))], existing: store)
        #expect(Self.lines(p) == ["2026-01-05|BILLA DANKT 1234|-23.9|groceries||", "2026-01-06|Wiener Linien|-2.4|transport||", "2026-01-06|Wiener Linien|-2.4|transport||",
                                  "2026-01-07|Hofer|-8.1|groceries||", "2026-01-02|Spar|-5|groceries||"])
        #expect(p.rows.map(\.included) == [true, true, false, true, false])
        #expect(p.rows.map(\.repeatInFile) == [false, false, true, false, false])
        #expect(p.duplicateCount == 2 && p.repeatCount == 1 && p.newCount == 3)
        let (next, n) = try StatementImport.commit(p, into: store)
        #expect(n == 3 && next.transactions.count == 4)
    }

    @Test("a foreign currency column is stored on the row and the converter finds it")
    func foreignCurrency() throws {
        let (_, p) = Self.run("Datum;Name;Betrag;Währung\n09.01.2026;Booking.com;-100,00;USD\n10.01.2026;Zara;-20,00;eur\n11.01.2026;Fee;-1,00;Euro")
        #expect(p.rows.map(\.currency) == ["USD", nil, nil])
        let (db, _) = try StatementImport.commit(p, into: Self.db)
        #expect(db.transactions.map(\.currency) == ["USD", "EUR", "EUR"])
        #expect(FX.hasForeign(db))
        let conv = try db.normalizingCurrencies(live: nil)
        #expect(conv.count == 1 && !FX.hasForeign(conv.db))
    }

    // MARK: amounts and dates

    @Test("amounts: parentheses, trailing and Unicode minus, plus, currency text, odd spaces, apostrophes")
    func amountForms() {
        let neg: [String] = ["(12,40)", "12,40-", "\u{2212}12,40", "-12,40", "(€12,40)", "EUR -12,40", "12,40 €-", "\u{2212}€12.40", "($12.40)"]
        for s in neg { #expect(StatementImport.amount(s) == -12.4, "\(s)") }
        let pos: [String] = ["+12,40", "12,40", "EUR 12,40", "12,40 €", "$12.40", "12,40 EUR"]
        for s in pos { #expect(StatementImport.amount(s) == 12.4, "\(s)") }
        #expect(StatementImport.amount("1'234.50") == 1234.5)
        #expect(StatementImport.amount("1\u{00A0}234,50") == 1234.5)
        #expect(StatementImport.amount("1\u{2009}234,50 EUR") == 1234.5)
        #expect(StatementImport.amount("1.234,50-") == -1234.5)
        #expect(StatementImport.amount("(1.234,50 EUR)") == -1234.5)
        #expect(StatementImport.amount("n/a") == nil && StatementImport.amount("") == nil && StatementImport.amount("()") == nil)
        #expect(StatementImport.amount("12,40 (Dauerauftrag)") == 12.4)
    }

    @Test("dates: a time of day after the date is ignored; still day-first")
    func datetimes() {
        for s in ["2026-01-05 14:22:01", "2026-01-05T14:22:01", "05.01.2026 14:22", "05.01.2026 14:22:01", "5/1/2026 2:22 PM", "05-01-2026 14:22", "05.01.26 14:22", "05.01.2026"] {
            #expect(StatementImport.date(s) == "2026-01-05", "\(s)")
        }
        #expect(StatementImport.date("05.01.2026 garbage") == nil && StatementImport.date("13.13.2026 14:22") == nil)
    }

    // MARK: headers

    @Test("header names normalise: case, quotes, BOM, umlauts, spaces, a trailing EUR")
    func names() {
        #expect(StatementImport.headerName("\u{FEFF}\"Buchungstag\"") == "buchungstag")
        #expect(StatementImport.headerName("  Begünstigter/Zahlungspflichtiger ") == "beguenstigter/zahlungspflichtiger")
        #expect(StatementImport.headerName("Währung") == "waehrung" && StatementImport.headerName("Gebühr") == "gebuehr")
        #expect(StatementImport.headerName("Amount (EUR)") == "amount" && StatementImport.headerName("Betrag in EUR") == "betrag" && StatementImport.headerName("Betrag EUR") == "betrag")
        #expect(StatementImport.headerName("Amount (Foreign Currency)") == "amount (foreign currency)")
        #expect(StatementImport.headerName("Started   Date") == "started date")
    }

    @Test("no header row anywhere: the values decide, row 0 is the header, exactly as before")
    func noHeader() {
        let rows = [["Spalte A", "Spalte B", "Spalte C", "Ref"], ["-23,90", "BILLA DANKT", "14.03.2026", "1"], ["-12,40", "Cafe Central", "15.03.2026", "2"]]
        #expect(StatementImport.headerRow(rows) == nil)
        #expect(StatementImport.detect(rows) == StatementImport.guessColumns(rows))
        #expect(StatementImport.guessColumns(rows) == .init(date: 2, merchant: 1, amount: 0))
        // one vocabulary word is not a header
        #expect(StatementImport.headerRow([["Datum", "x", "y"], ["a", "b", "c"]]) == nil)
    }

    @Test("a header that names only some roles: the values fill in the rest, never a balance column")
    func partialHeader() {
        let t = "Datum;Saldo;Text;Wert\n05.01.2026;1.000,00;BILLA DANKT 1234;-23,90\n06.01.2026;976,10;Wiener Linien;-2,40\n"
        let (c, p) = Self.run(t)
        #expect(c.detected && c.date == 0 && c.amount == 3 && c.merchant == 2)
        #expect(Self.lines(p) == ["2026-01-05|BILLA DANKT 1234|-23.9|groceries||", "2026-01-06|Wiener Linien|-2.4|transport||"])
    }

    // MARK: second round (verifier findings)

    @Test("a preamble line with header words and a date or amount is not the header; the row with the most header words wins")
    func headerHijack() {
        let t = "Datum;01.10.2026;Name;Max Mustermann\nText;Datum\nBuchungsdatum;Buchungstext;Betrag\n05.01.2026;BILLA DANKT 1234;-23,90\n"
        let rows = StatementImport.csv(t)
        #expect(StatementImport.headerRow(rows) == 2)
        let (c, p) = Self.run(t)
        #expect(c.header == 2 && c.amount == 2 && Self.lines(p) == ["2026-01-05|BILLA DANKT 1234|-23.9|groceries||"])
        // the same rule picks the delimiter: a comma-laden preamble does not beat the real header
        #expect(StatementImport.delimiter("Datum,01.10.2026,Name,Max\nBuchungsdatum;Buchungstext;Betrag\n05.01.2026;X;-1,00") == ";")
        // a tie goes to the first
        #expect(StatementImport.headerRow([["Datum", "Text"], ["Datum", "Betrag"]]) == 0)
        #expect(StatementImport.headerRow([["Datum", "01.10.2026"], ["Name", "Max"]]) == nil)
    }

    @Test("a foreign row imported before is a duplicate once converted: expense by its marker, income by amount within 3%")
    func foreignReimport() throws {
        let t = "Datum;Name;Betrag;Währung\n09.01.2026;London Pub;-20,00;GBP\n10.01.2026;Pay Ltd;2000,00;GBP\n11.01.2026;Zara;-5,00;EUR\n"
        let first = Self.run(t).p
        #expect(first.rows.allSatisfy { !$0.duplicate })
        let (stored, _) = try StatementImport.commit(first, into: Self.db)
        let conv = try stored.normalizingCurrencies(live: nil)
        #expect(conv.count == 2 && conv.db.transactions.contains { $0.merchant.hasSuffix("(20.00 GBP)") })
        let again = Self.run(t, db: conv.db).p
        #expect(again.rows.map(\.duplicate) == [true, true, true] && again.repeatCount == 0)
        // unconverted (not yet normalised) is the plain amount match, as before
        #expect(Self.run(t, db: stored).p.rows.map(\.duplicate) == [true, true, true])
        // a different amount or day is new
        let other = "Datum;Name;Betrag;Währung\n09.01.2026;London Pub;-21,00;GBP\n12.01.2026;Pay Ltd;2000,00;GBP\n"
        #expect(Self.run(other, db: conv.db).p.rows.map(\.duplicate) == [false, false])
        // income far from the converted amount is new
        #expect(Self.run("Datum;Name;Betrag;Währung\n10.01.2026;Pay Ltd;1000,00;GBP", db: conv.db).p.rows.map(\.duplicate) == [false])
    }

    @Test("more states are skipped (canceled, rejected, reversed, refused); pending is imported")
    func moreStates() {
        let t = "Datum;Name;Betrag;Status\n05.01.2026;A Shop;-1,00;CANCELED\n05.01.2026;B Shop;-2,00;Rejected\n05.01.2026;C Shop;-3,00;reversed\n05.01.2026;D Shop;-4,00;Refused\n05.01.2026;E Shop;-5,00;Pending\n05.01.2026;F Shop;-6,00;Booked\n"
        let (_, p) = Self.run(t)
        #expect(p.skipped == 4 && p.unreadable == 0 && p.rows.map(\.merchant) == ["E Shop", "F Shop"])
    }

    @Test("DBIT / CRDT sign codes and the ISO indicator column; a sign cell we do not know falls back to the amount's own sign")
    func isoSign() {
        let t = "Buchungstag;Name;Betrag;CdtDbtInd\n05.01.2026;BILLA DANKT;23,90;DBIT\n31.01.2026;GEHALT;2600,00;CRDT\n06.01.2026;Wiener Linien;-2,40;??\n07.01.2026;Rätsel;5,00;??\n"
        let (c, p) = Self.run(t)
        #expect(c.sign == 3)
        #expect(Self.lines(p) == ["2026-01-05|BILLA DANKT|-23.9|groceries||", "2026-01-31|GEHALT|+2600||income|", "2026-01-06|Wiener Linien|-2.4|transport||"])
        #expect(p.unreadable == 1)
        for name in ["Credit/Debit Indicator", "Soll/Haben-Kennzeichen", "Kennzeichen"] {
            #expect(Self.read("Datum;Name;Betrag;\(name)\n05.01.2026;X;1,00;S").cols.sign == 3, "\(name)")
        }
        for (v, sign) in [("D", -1.0), ("DEBIT", -1), ("C", 1), ("CREDIT", 1)] {
            let p = Self.run("Datum;Name;Betrag;S/H\n05.01.2026;Shop;4,00;\(v)\n06.01.2026;Other;1,00;\(sign < 0 ? "C" : "D")").p
            #expect((p.rows.first?.isCredit == true) == (sign > 0), "\(v)")
        }
    }

    @Test("Excel's =\"…\" cells read as the text inside, even with a delimiter in it")
    func formulaCells() {
        let t = "Buchungsdatum;Buchungstext;Betrag\n=\"05.10.2026\";=\"BILLA; DANKT\";=\"-23,90\"\n"
        #expect(StatementImport.csv(t)[1] == ["05.10.2026", "BILLA; DANKT", "-23,90"])
        #expect(Self.lines(Self.run(t).p) == ["2026-10-05|BILLA; DANKT|-23.9|groceries||"])
    }

    @Test("an amount header that names its currency is every row's; a currency column is then ignored")
    func amountHeaderCurrency() {
        let eur = Self.run("Datum;Name;Betrag (EUR);Waehrung\n05.01.2026;Zara;-10,00;GBP")
        #expect(eur.cols.amountCurrency == "EUR" && eur.cols.currency == nil && eur.p.rows.map(\.currency) == [nil])
        let usd = Self.run("Date,Payee,Amount (USD)\n2026-01-05,Zara,-10.00")
        #expect(usd.p.rows.map(\.currency) == ["USD"])
        #expect(Self.run("Date,Payee,Amount (Foreign Currency)\n2026-01-05,Zara,-10.00").cols.amountCurrency == nil)
        #expect(Self.run("Datum;Name;Betrag;Waehrung\n05.01.2026;Zara;-10,00;GBP").p.rows.map(\.currency) == ["GBP"])
    }

    // MARK: files that must import exactly as they did before this change

    static func fixture(_ name: String) throws -> [[String]] {
        let data = try Data(contentsOf: Bundle.module.url(forResource: name, withExtension: nil)!)
        return name.hasSuffix("xlsx") ? try XLSX.rows(data) : StatementImport.csv(try #require(StatementImport.decode(data)))
    }

    @Test("credits.csv, umsatzliste.csv and sample.xlsx preview as they did at HEAD (captured before the change)")
    func unchangedFixtures() throws {
        // syntheses of scratchpad/import_fixtures; the expected values were captured from the code at HEAD f5a95c2
        let cases: [(String, [Int], Int, [String], [Bool])] = [
            ("credits.csv", [0, 1, 2], 0,
             ["2026-10-14|ZARA|+89|shopping|refund|", "2026-10-10|Anna Huber|+13||income|", "2026-10-16|Umbuchung Sparkonto|+300||transfer|", "2026-10-20|BILLA DANKT 1234|-12.3|groceries||"],
             [true, false, true]),
            ("umsatzliste.csv", [0, 1, 2], 1,
             ["2026-10-02|BILLA DANKT 1234|-64.2|groceries||", "2026-10-12|Bäckerei Müller; Wien 7|-4.8|eating_out||", "2026-10-14|HOFER DANKT 0815|-38.15|groceries||",
              "2026-10-15|Wiener Linien|-2.4|transport||", "2026-10-16|GEHALT ARBEITGEBER GMBH|+2600||income|", "2026-10-17|Zara Mariahilfer Str|-59.95|shopping||"],
             [true]),
            ("sample.xlsx", [0, 1, 3], 0,
             ["2026-09-24|BILLA DANKT 1234|-64.2|groceries||", "2026-10-12|Bäckerei Müller & Söhne|-4.8|eating_out||", "2026-10-16|GEHALT|+2600||income|"],
             [true]),
        ]
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"}]}"#.utf8))
        for (name, cols, bad, expected, sure) in cases {
            let rows = try Self.fixture(name)
            let c = StatementImport.detect(rows)
            let g = StatementImport.guessColumns(rows)
            #expect(c.header == 0 && [c.date, c.merchant, c.amount!] == cols && [g.date, g.merchant, g.amount!] == cols, "\(name)")
            let p = StatementImport.preview(rows, columns: c, existing: db)
            #expect(Self.lines(p) == expected, "\(name)")
            #expect(p.unreadable == bad && p.skipped == 0 && p.rows.allSatisfy { $0.included && !$0.duplicate }, "\(name)")
            // credits: which of them the phone is sure of (an unsure one goes in as undecided income)
            #expect(p.rows.filter(\.isCredit).map(\.creditSure) == sure, "\(name)")
        }
    }

    @Test("a header cell with a number in a word is still a header; a dated preamble cell is not")
    func digitHeaders() {
        for h in ["Buchungstag;Valuta;Verwendungszweck 1;Verwendungszweck 2;Soll;Haben", "Datum;Betrag 2026;Text",
                  "Datum;Saldo 01.10.2026;Betrag;Text", "Buchungsdatum;Umsatz 2026;Empfänger", "Datum;Kontostand 1.234,56;Betrag;Name"] {
            #expect(StatementImport.headerRow([["Konto", "AT12"], h.components(separatedBy: ";"), ["05.10.2026", "x", "12,40", "", "", ""]]) == 1, "\(h)")
        }
        let rows = StatementImport.csv("Buchungstag;Valuta;Verwendungszweck 1;Verwendungszweck 2;Soll;Haben\n05.10.2026;05.10.2026;BILLA;;12,40;\n01.10.2026;01.10.2026;Gehalt ACME;;;2600,00\n")
        let c = StatementImport.detect(rows)
        #expect(c.moneyOut == 4 && c.moneyIn == 5 && c.merchant == 2)
    }
}
