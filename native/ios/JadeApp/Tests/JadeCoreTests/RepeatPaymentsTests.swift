import Testing
import Foundation
@testable import JadeCore

/// B14 (Karan, 2026-12-14): two identical rows in one statement are two real payments, two
/// coffees, never a duplicate. Only copies Jade already holds are skipped, one for one.
/// B12: a long name is matched on the same 80 characters `commit` stores.
@Suite struct RepeatPaymentsTests {
    static let empty = try! JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2000,"invest_goal":0,"cycle_day":1,"currency":"EUR"}]}"#.utf8))
    static let twoCoffees = "Buchungsdatum;Buchungstext;Betrag\n03.09.2026;Cafe Central;-3,50\n03.09.2026;Cafe Central;-3,50\n04.09.2026;BILLA DANKT 1234;-20,00\n"

    static func preview(_ text: String, _ db: JadeDB) -> StatementImport.Preview {
        let rows = StatementImport.csv(text)
        return StatementImport.preview(rows, columns: StatementImport.detect(rows), existing: db)
    }

    @Test("two identical rows in one file both import")
    func repeatInsideOneFile() throws {
        let p = Self.preview(Self.twoCoffees, Self.empty)
        #expect(p.rows.map(\.included) == [true, true, true])
        #expect(p.duplicateCount == 0 && p.repeatCount == 0)
        let (db, n) = try StatementImport.commit(p, into: Self.empty)
        #expect(n == 3 && db.transactions.filter { $0.merchant == "Cafe Central" }.count == 2)
    }

    @Test("importing the same file again adds nothing")
    func reimportAddsNothing() throws {
        let (db, _) = try StatementImport.commit(Self.preview(Self.twoCoffees, Self.empty), into: Self.empty)
        let again = Self.preview(Self.twoCoffees, db)
        #expect(again.rows.map(\.included) == [false, false, false])
        #expect(again.newCount == 0)
    }

    @Test("one copy stored, two in the file: exactly one is new")
    func storedOneFileTwo() throws {
        let one = "Buchungsdatum;Buchungstext;Betrag\n03.09.2026;Cafe Central;-3,50\n"
        let (db, _) = try StatementImport.commit(Self.preview(one, Self.empty), into: Self.empty)
        let p = Self.preview(Self.twoCoffees, db)
        #expect(p.rows.map(\.included) == [false, true, true])
        let (next, _) = try StatementImport.commit(p, into: db)
        #expect(next.transactions.filter { $0.merchant == "Cafe Central" }.count == 2)
    }

    @Test("two overlapping files in one import: the shared payments come in once, each file's own repeats stay")
    func overlappingFiles() throws {
        let a = StatementImport.csv(Self.twoCoffees)
        let b = StatementImport.csv("Buchungsdatum;Buchungstext;Betrag\n03.09.2026;Cafe Central;-3,50\n03.09.2026;Cafe Central;-3,50\n05.09.2026;Hofer;-8,10\n")
        let p = StatementImport.preview([.init(rows: a, columns: StatementImport.detect(a)), .init(rows: b, columns: StatementImport.detect(b))], existing: Self.empty)
        #expect(p.rows.map(\.included) == [true, true, true, false, false, true])
        #expect(p.rows.map(\.repeatInFile) == [false, false, false, true, true, false])
        let (db, n) = try StatementImport.commit(p, into: Self.empty)
        #expect(n == 4 && db.transactions.filter { $0.merchant == "Cafe Central" }.count == 2)
    }

    @Test("two identical salary credits in one file both count; a re-import adds none")
    func repeatCredits() throws {
        let text = "Buchungsdatum;Buchungstext;Betrag\n28.09.2026;Lohn/Gehalt ALPENTECH GMBH;1.000,00\n28.09.2026;Lohn/Gehalt ALPENTECH GMBH;1.000,00\n29.09.2026;BILLA;-5,00\n"
        let p = Self.preview(text, Self.empty)
        #expect(p.rows.prefix(2).allSatisfy { $0.included })
        let (db, _) = try StatementImport.commit(p, into: Self.empty)
        #expect(Self.preview(text, db).newCount == 0)
    }

    @Test("B12: a name over 80 characters is not doubled on re-import")
    func longNameReimport() throws {
        let long = "AMAZON EU S.A R.L., NIEDERLASSUNG DEUTSCHLAND MARCEL-BREUER-STR. 12 80807 MUENCHEN REF 3829110"
        #expect(long.count > 80)
        let text = "Buchungsdatum;Buchungstext;Betrag\n03.12.2026;\(long);-9,99\n"
        let (db, _) = try StatementImport.commit(Self.preview(text, Self.empty), into: Self.empty)
        #expect(Self.preview(text, db).newCount == 0)
    }

    @Test("the matcher: covers one for one, and a new batch frees used copies")
    func matcher() {
        var m = RepeatMatcher(["a", "a", "b"])
        #expect(m.known("a") && m.known("a") && !m.known("a"))
        #expect(m.known("b") && !m.known("b") && !m.known("c"))
        m.nextBatch(adding: ["c"])
        #expect(m.known("a") && m.known("c") && !m.known("c"))
    }
}
