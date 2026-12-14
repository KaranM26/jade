import Testing
import Foundation
@testable import JadeCore

// B4. Under test: redaction byte-identical to the web on every fixture (the privacy
// boundary), the date/amount/dup-key ports, the two deliberate departures (CSV is read as
// CSV; "2.600" is thousands), column guessing, the preview's de-dup and income rule, and
// that a commit writes only ticked rows as the web's confirmImport does.

struct StatementImportTests {
    struct V: Decodable {
        struct R: Decodable { let name: String; let text: String; let holder: String; let out: String; let counts: [String: Int]; let total: Int }
        struct D: Decodable { let `in`: String; let out: String? }
        struct A: Decodable { let `in`: String; let out: Double? }
        struct K: Decodable { let date: String; let amount: Double; let merchant: String; let out: String }
        let redact: [R]; let dates: [D]; let amounts: [A]; let dupKeys: [K]
    }
    static let v: V = {
        let url = Bundle.module.url(forResource: "import_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(V.self, from: Data(contentsOf: url))
    }()

    @Test("redaction matches the web on every fixture, whole and line by line")
    func redaction() {
        #expect(Self.v.redact.count >= 40)
        for r in Self.v.redact {
            let got = StatementImport.redact(r.text, holder: r.holder)
            #expect(got.text == r.out, "\(r.name)")
            #expect(got.counts == r.counts, "\(r.name)")
        }
    }

    @Test("a phone number never eats the date of the row it was joined to (PDF text)")
    func phoneStopsAtDate() {
        let joined = "Rueckfragen unter +43 664 1234567 18.03.2026 GEHALT ARBEITGEBER GMBH +2.600,00"
        let r = StatementImport.redact(joined, holder: "")
        #expect(r.text == "Rueckfragen unter [PHONE] 18.03.2026 GEHALT ARBEITGEBER GMBH +2.600,00")
        #expect(StatementImport.redact("Tel +43 664 1234567, 12,40", holder: "").text.contains("12,40"))
    }

    @Test("dates match the web, day-first, nil when unsure")
    func dates() { for d in Self.v.dates { #expect(StatementImport.date(d.in) == d.out, "\(d.in)") } }

    /// "x.ddd" with no comma is thousands natively; the web reads it as a decimal (a web bug).
    static let thousandsOnly = try! NSRegularExpression(pattern: #"^[+-]?\d{1,3}(\.\d{3})+$"#)
    @Test("amounts match the web, except that '2.600' is 2,600")
    func amounts() {
        for a in Self.v.amounts {
            let s = a.in.trimmingCharacters(in: .whitespaces)
            if Self.thousandsOnly.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil {
                #expect(StatementImport.amount(a.in) == Double(s.replacingOccurrences(of: ".", with: "")), "\(a.in)")
            } else {
                #expect(StatementImport.amount(a.in) == a.out, "\(a.in)")
            }
        }
        #expect(StatementImport.amount("2.600") == 2600)
    }

    @Test("dup keys match the web")
    func dupKeys() { for k in Self.v.dupKeys { #expect(Classifier.dupKey(date: k.date, amount: k.amount, merchant: k.merchant) == k.out) } }

    @Test("CSV: the file's own delimiter, quotes, decimal commas kept whole")
    func csv() {
        let at = "Buchungsdatum;Empfänger;Betrag\n14.03.2026;\"BILLA; Wien\";-23,90\n\n15.03.2026;\"Cafe \"\"Central\"\"\";-12,40\r\n16.03.2026;O\"Neill;-1,00"
        #expect(StatementImport.csv(at) == [["Buchungsdatum", "Empfänger", "Betrag"], ["14.03.2026", "BILLA; Wien", "-23,90"], ["15.03.2026", "Cafe \"Central\"", "-12,40"], ["16.03.2026", "O\"Neill", "-1,00"]])
        #expect(StatementImport.csv("Date,Payee,Amount\n2026-03-14,\"Tesco, Leeds\",-4.20") == [["Date", "Payee", "Amount"], ["2026-03-14", "Tesco, Leeds", "-4.20"]])
        #expect(StatementImport.decode(Data([0x4D, 0xFC, 0x6C, 0x6C, 0x65, 0x72])) == "Müller")   // Windows-1252
    }

    @Test("columns are guessed from the rows, in any order")
    func columns() {
        let rows = [["Betrag", "Text", "Datum", "Ref"], ["-23,90", "BILLA DANKT", "14.03.2026", "1"], ["-12,40", "Cafe Central", "15.03.2026", "2"]]
        #expect(StatementImport.guessColumns(rows) == .init(date: 2, merchant: 1, amount: 0))
    }

    @Test("preview: duplicates start unticked, credits are income and ticked, unreadable rows are counted, commit writes both sides")
    func previewAndCommit() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[{"id":"t","date":"2026-03-14","merchant":"billa dankt","amount":23.9,"category":"groceries"}]}"#.utf8))
        let rows = [["Datum", "Text", "Betrag"], ["14.03.2026", "BILLA DANKT", "-23,90"], ["15.03.2026", "Cafe Central", "-12,40"],
                    ["15.03.2026", "Cafe Central", "-12,40"], ["18.03.2026", "GEHALT", "+2.600,00"], ["bad", "x", "1"]]
        let p = StatementImport.preview(rows, columns: .init(date: 0, merchant: 1, amount: 2), existing: db)
        #expect(p.unreadable == 1)
        #expect(p.rows.map(\.included) == [false, true, true, true])            // known · new · a second real payment (B14) · income
        #expect(p.rows.map(\.duplicate) == [true, false, false, false])
        #expect(p.rows[3].credit == .income && p.rows[3].creditSure && p.rows[3].amount == 2600 && p.creditCount == 1)
        #expect(p.rows[1].category == "eating_out")
        let (out, n) = try StatementImport.commit(p, into: db)
        #expect(n == 3 && out.transactions.count == 3)
        // the salary is income, not a €2,600 expense
        #expect(out.incomes.map(\.label) == ["GEHALT"] && out.incomes.first?.amount == 2600)
        #expect(!out.transactions.contains { $0.merchant == "GEHALT" })
        // and the same statement again: the salary is recognised as already in
        let again = StatementImport.preview(rows, columns: .init(date: 0, merchant: 1, amount: 2), existing: out)
        #expect(again.rows[3].duplicate && !again.rows[3].included)
        let added = out.transactions.first { $0.merchant == "Cafe Central" }
        #expect(added?.amount == 12.4 && added?.source == "import")
    }

    @Test("parse-statement: money in kept as income, a gate is a gate, nothing found is an error; batching caps at 4")
    func parsed() throws {
        let ok = try StatementImport.rows(fromParsed: Data(#"{"transactions":[{"date":"2026-03-14","merchant":"BILLA","amount":23.9,"direction":"out"},{"date":"2026-03-18","merchant":"GEHALT","amount":2600,"direction":"in"}]}"#.utf8))
        #expect(ok == [["Date", "Merchant", "Amount"], ["2026-03-14", "BILLA", "-23.9"], ["2026-03-18", "GEHALT", "2600.0"]])
        let db = JadeDB.empty()
        let p = StatementImport.preview(ok, columns: .init(date: 0, merchant: 1, amount: 2), signsKnown: true, existing: db)
        #expect(p.rows.map(\.isCredit) == [false, true] && p.rows.map(\.amount) == [23.9, 2600])
        // a statement with ONLY money in is still income when the reader says so…
        let onlyIn = try StatementImport.rows(fromParsed: Data(#"{"transactions":[{"date":"2026-03-18","merchant":"GEHALT","amount":2600,"direction":"in"}]}"#.utf8))
        #expect(StatementImport.preview(onlyIn, columns: .init(date: 0, merchant: 1, amount: 2), signsKnown: true, existing: db).rows.first?.isCredit == true)
        // …while an all-positive CSV is a card export of purchases
        #expect(StatementImport.preview(onlyIn, columns: .init(date: 0, merchant: 1, amount: 2), existing: db).rows.first?.isCredit == false)
        #expect(throws: CloudError.self) { try StatementImport.rows(fromParsed: Data(#"{"error":"gate","gate":{"reason":"upgrade","feature":"parse"}}"#.utf8)) }
        #expect(throws: CloudError.self) { try StatementImport.rows(fromParsed: Data(#"{"transactions":[]}"#.utf8)) }
        #expect(StatementImport.batches(Array(repeating: String(repeating: "x", count: 30_000), count: 3))?.count == 3)
        #expect(StatementImport.batches(Array(repeating: String(repeating: "x", count: 30_000), count: 5)) == nil)
    }
}

// An .xlsx read with no dependency. The fixture is built to catch what real files do:
// the first sheet in workbook order is NOT sheet1.xml (and its target is absolute), a
// shared string split into rich-text runs, an &amp; entity, a built-in AND a custom date
// format on serial numbers, an empty column, a skipped row, inline and formula strings,
// and both stored and deflated zip entries.
struct XLSXTests {
    @Test("the first sheet comes out as rows of strings, dates as dates, gaps kept")
    func reads() throws {
        let data = try Data(contentsOf: Bundle.module.url(forResource: "sample", withExtension: "xlsx")!)
        let rows = try XLSX.rows(data)
        #expect(rows == [
            ["Datum", "Empfänger", "", "Betrag"],
            ["2026-09-24", "BILLA DANKT 1234", "", "-64.2"],
            ["2026-10-12", "Bäckerei Müller & Söhne", "", "-4.8"],
            ["16.10.2026", "GEHALT", "", "2600"],
        ])
        // and it feeds the same preview a CSV does
        #expect(StatementImport.guessColumns(rows) == .init(date: 0, merchant: 1, amount: 3))
    }

    @Test("not an xlsx is an error, not a crash")
    func rejects() {
        #expect(throws: XLSX.Failure.self) { try XLSX.rows(Data("Datum;Betrag\n".utf8)) }
    }
}
