import Testing
import Foundation
@testable import JadeCore

// Pilot fixes group 2 (decisions.md 2026-12-26 "Pilot fixes"; broker-import D9 / pass 0; Engineering review C5;
// detection rule and wording agreed with Design 2026-12-26). Every file here is made up.
struct PilotFixesGroup2Tests {
    static func csv(_ s: String) -> [[String]] { StatementImport.csv(s) }

    // MARK: broker files are refused before the preview

    @Test func aGermanBrokerFileIsRefused() {
        let rows = Self.csv("""
        Datum;Typ;ISIN;Wertpapier;Stück;Kurs;Betrag
        02.12.2026;Einzahlung;;;;;1000,00
        03.12.2026;Kauf;DE000A0F5UF5;Muster Welt ETF;4;83,30;-333,20
        10.12.2026;Verkauf;DE000A0F5UF5;Muster Welt ETF;1;97,00;97,00
        15.12.2026;Dividende;DE000A0F5UF5;Muster Welt ETF;;;1,23
        15.12.2026;Gebühr;;;;;-1,00
        """)
        #expect(StatementImport.isBrokerFile(rows))
    }

    @Test func anEnglishBuySellFileIsRefused() {
        let rows = Self.csv("""
        Date,Type,Symbol,Shares,Price per share,Amount,Currency
        2026-12-01,DEPOSIT,,,,1000.00,USD
        2026-12-02,BUY,MSTR,2,190.10,-380.20,USD
        2026-12-09,SELL,MSTR,1,195.00,195.00,USD
        """)
        #expect(StatementImport.isBrokerFile(rows))
    }

    @Test func aRevolutTradingExportIsRefused() {
        let rows = Self.csv("""
        Date,Ticker,Type,Quantity,Price per share,Total Amount,Currency,FX Rate
        2026-12-01T09:00:00Z,,CASH TOP-UP,,,EUR 500,EUR,1.00
        2026-12-02T15:31:00Z,MSTR,BUY - MARKET,2,EUR 95.05,EUR 190.10,EUR,1.00
        2026-12-09T15:40:00Z,MSTR,SELL - MARKET,1,EUR 97.50,EUR 97.50,EUR,1.00
        """)
        #expect(StatementImport.isBrokerFile(rows))
    }

    @Test func anIsinValueWithoutAColumnNameStillCounts() {
        let rows = Self.csv("""
        Date,Description,Wert,Action
        2026-12-03,IE00B4L5Y983,-120.00,Buy
        2026-12-04,IE00B4L5Y983,60.00,Sell
        """)
        #expect(StatementImport.isBrokerFile(rows))
    }

    @Test func aRevolutStyleAccountFileStillImports() {
        let rows = Self.csv("""
        Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
        CARD_PAYMENT,Current,2026-12-02 10:11:00,2026-12-03 09:00:00,Lindenmarkt,-23.40,0.00,EUR,COMPLETED,976.60
        TOPUP,Current,2026-12-04 08:00:00,2026-12-04 08:00:01,Top-up by *1234,200.00,0.00,EUR,COMPLETED,1176.60
        EXCHANGE,Current,2026-12-05 12:00:00,2026-12-05 12:00:00,Exchanged to USD,-50.00,0.00,EUR,COMPLETED,1126.60
        """)
        #expect(!StatementImport.isBrokerFile(rows))
        let p = StatementImport.preview(rows, columns: StatementImport.detect(rows), existing: JadeDB.empty())
        #expect(p.rows.count == 3)
    }

    @Test func aPayPalStyleFileWithTypeAndQuantityStillImports() {
        let rows = Self.csv("""
        "Date","Time","TimeZone","Name","Type","Status","Currency","Gross","Fee","Net","Item Title","Quantity"
        "02/12/2026","10:00:00","CET","Muster Buchladen","Express Checkout Payment","Completed","EUR","-18.90","0.00","-18.90","Ein Buch","1"
        "05/12/2026","14:30:00","CET","Anna Beispiel","Buy","Completed","EUR","-25.00","0.00","-25.00","Konzertkarte","2"
        """)
        #expect(!StatementImport.isBrokerFile(rows))   // "Buy" and "Quantity" without a securities sign
        let p = StatementImport.preview(rows, columns: StatementImport.detect(rows), existing: JadeDB.empty())
        #expect(p.rows.count == 2)
    }

    @Test func anOrdinaryBankFileStillImports() {
        let rows = Self.csv("""
        Buchungstag;Empfänger;Verwendungszweck;Betrag
        01.12.2026;Muster GmbH;Gehalt Dezember;2050,00
        03.12.2026;Lindenmarkt;Kartenzahlung;-23,40
        """)
        #expect(!StatementImport.isBrokerFile(rows))
    }

    // MARK: a damaged or huge Excel file is refused, never a crash

    /// A zip with stored (uncompressed) parts: enough of a .xlsx for the reader. CRCs are not checked by it.
    static func zip(_ parts: [(String, Data)], claimSize: [String: UInt32] = [:]) -> Data {
        func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xff), UInt8(v >> 8 & 0xff)] }
        func le32(_ v: UInt32) -> [UInt8] { [UInt8(v & 0xff), UInt8(v >> 8 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 24 & 0xff)] }
        var out = [UInt8](), central = [UInt8]()
        for (name, body) in parts {
            let n = Array(name.utf8), off = UInt32(out.count), size = claimSize[name] ?? UInt32(body.count)
            out += le32(0x04034b50) + le16(20) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0)
                + le32(UInt32(body.count)) + le32(size) + le16(n.count) + le16(0) + n + Array(body)
            central += le32(0x02014b50) + le16(20) + le16(20) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0)
                + le32(UInt32(body.count)) + le32(size) + le16(n.count) + le16(0) + le16(0) + le16(0) + le16(0)
                + le32(0) + le32(off) + n
        }
        let cdOff = UInt32(out.count)
        out += central + le32(0x06054b50) + le16(0) + le16(0) + le16(parts.count) + le16(parts.count)
            + le32(UInt32(central.count)) + le32(cdOff) + le16(0)
        return Data(out)
    }
    static func sheet(_ cells: String) -> Data {
        Data(#"<?xml version="1.0"?><worksheet><sheetData>\#(cells)</sheetData></worksheet>"#.utf8)
    }
    static func book(_ cells: String, strings: [String] = ["Datum", "Betrag"]) -> Data {
        let sst = "<sst>" + strings.map { "<si><t>\($0)</t></si>" }.joined() + "</sst>"
        return zip([("xl/worksheets/sheet1.xml", sheet(cells)), ("xl/sharedStrings.xml", Data(sst.utf8))])
    }

    @Test func aGoodHandMadeSheetReads() throws {
        let rows = try XLSX.rows(Self.book(#"<row><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row><row><c r="A2"><v>12</v></c><c r="B2"><v>-4.5</v></c></row>"#))
        #expect(rows == [["Datum", "Betrag"], ["12", "-4.5"]])
    }

    @Test func everyTruncationOfARealFileIsRefusedNotACrash() throws {
        let good = try Data(contentsOf: try #require(Bundle.module.url(forResource: "sample", withExtension: "xlsx")))
        #expect(try !XLSX.rows(good).isEmpty)
        for n in stride(from: 0, to: good.count, by: max(1, good.count / 400)) {
            _ = try? XLSX.rows(good.prefix(n))   // must return or throw, never trap
        }
    }

    @Test func flippedBytesNeverCrash() throws {
        let good = try Data(contentsOf: try #require(Bundle.module.url(forResource: "sample", withExtension: "xlsx")))
        var seed: UInt64 = 42
        for _ in 0..<600 {
            var bad = good
            for _ in 0..<4 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let i = Int(seed >> 33) % bad.count
                bad[bad.startIndex + i] = UInt8(truncatingIfNeeded: seed >> 17)
            }
            _ = try? XLSX.rows(bad)
        }
    }

    @Test func aPartClaimingGigabytesIsRefused() {
        let d = Self.zip([("xl/worksheets/sheet1.xml", Self.sheet(""))], claimSize: ["xl/worksheets/sheet1.xml": 3_000_000_000])
        #expect(throws: XLSX.Failure.self) { try XLSX.rows(d) }
    }

    @Test func aFileOverTheSizeCapIsRefused() throws {
        // a well-formed workbook that is only too big: the old reader would have read it
        let pad = Data(count: XLSX.maxFile)
        let d = Self.zip([("xl/worksheets/sheet1.xml", Self.sheet(#"<row><c r="A1"><v>1</v></c></row>"#)), ("xl/media/pad.bin", pad)])
        #expect(throws: XLSX.Failure.self) { try XLSX.rows(d) }
        #expect(try XLSX.rows(Self.zip([("xl/worksheets/sheet1.xml", Self.sheet(#"<row><c r="A1"><v>1</v></c></row>"#))])) == [["1"]])
    }

    @Test func tooManyCellsIsRefused() {
        let row = "<row>" + (0..<26).map { #"<c r="\#(Character(UnicodeScalar(65 + $0)!))1"><v>1</v></c>"# }.joined() + "</row>"
        #expect(throws: XLSX.Failure.self) { try XLSX.rows(Self.book(String(repeating: row, count: XLSX.maxCells / 26 + 2))) }
    }

    @Test func hostileCellsNeverCrash() throws {
        // a column reference past any real sheet, a non-Latin one, a negative string index, a date number no
        // calendar has, and a column far to the right
        _ = try? XLSX.rows(Self.book(#"<row><c r="AAAAAAAAAAAAAAAAAAAAAAAAAAAA1"><v>1</v></c></row>"#))
        _ = try? XLSX.rows(Self.book(#"<row><c r="ÄÖ1"><v>1</v></c><c r="B1" t="s"><v>-3</v></c></row>"#))
        let styles = Data(#"<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs></styleSheet>"#.utf8)
        let d = Self.zip([("xl/worksheets/sheet1.xml", Self.sheet(#"<row><c r="A1" s="1"><v>1e300</v></c><c r="B1" s="1"><v>-5</v></c></row>"#)), ("xl/styles.xml", styles)])
        let r = try XLSX.rows(d)
        #expect(r.count == 1 && !r[0][0].contains("-"))   // not turned into a date
        #expect(throws: XLSX.Failure.self) { try XLSX.rows(Self.book(#"<row><c r="ZZZ1"><v>1</v></c></row>"#)) }
    }

    @Test func tooManyRowsIsRefused() {
        let many = String(repeating: #"<row><c r="A1"><v>1</v></c></row>"#, count: XLSX.maxRows + 1)
        #expect(throws: XLSX.Failure.self) { try XLSX.rows(Self.book(many)) }
    }
}
