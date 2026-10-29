import Testing
import Foundation
@testable import JadeCore

// A3. The portable file must open in THIS app's import and in the web build
// (scratchpad/verify_portable_export.mjs opens the file the first test leaves behind).

struct BackupTests {
    static func db() throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "currency": "EUR", "country": "AT",
                          "fixed_expenses": [["label": "Rent", "amount": 780], ["label": "Gym", "amount": 35.5]]]],
            "transactions": [["id": "a", "date": "2026-10-02", "amount": 64.2, "category": "groceries", "merchant": "BILLA, Wien"],
                             ["id": "b", "date": "2026-10-09", "amount": 26, "category": "eating_out", "merchant": "Pizza \"Mari\"", "source": "bank", "currency": "EUR"],
                             ["id": "c", "date": "2026-10-09", "amount": 500, "category": "other", "merchant": "To savings", "excluded": true]],
            "incomes": [["id": "i", "date": "2026-10-01", "amount": 2600, "label": "Salary"]],
            "holdings": [["id": "h", "ticker": "VWCE"]]]))   // a table JadeDB does not model must travel too
    }

    @Test("the portable file opens in this app's own import, byte for byte, and nothing else does")
    func roundTrip() throws {
        let db = try Self.db()
        let file = try Backup.portable(db, passphrase: "correct horse")
        let env = try JSONSerialization.jsonObject(with: file) as! [String: Any]
        #expect(env["v"] as? Int == 2 && env["it"] as? Int == 600_000)
        let back = try DeviceStore.decode(portableFile: file, passphrase: "correct horse")
        #expect(back.plaintext == db.plaintext)
        #expect(throws: (any Error).self) { try DeviceStore.decode(portableFile: file, passphrase: "wrong horse") }
        // left for scratchpad/verify_portable_export.mjs, which opens it with the web's own code
        try file.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("jade_portable_interop.finlybackup"))
    }

    @Test("a passphrase is at least 8 characters and typed the same twice")
    func passphrase() {
        #expect(Backup.passphraseProblem("short", confirm: "short") == "At least 8 characters. Longer is better than cleverer.")
        #expect(Backup.passphraseProblem("long enough", confirm: "long enougH") == "Those do not match.")
        #expect(Backup.passphraseProblem("long enough", confirm: "long enough") == nil)
    }

    @Test("the review CSV: the web's header lines, columns and quoting (+ a receipt column), newest first")
    func csv() throws {
        #expect(Backup.reviewCSV(try Self.db(), appName: "Jade") == #"""
            # Jade data export for review
            # currency,EUR,country,Austria
            # income/mo,2600,invest goal/mo,300,cycle budget,1484.50
            # fixed costs,Rent=780 | Gym=35.5

            date,merchant,amount,category,status,source,currency,receipt
            2026-10-09,"Pizza ""Mari""",26,eating_out,counted,bank,EUR,
            2026-10-09,To savings,500,other,not-counted,,,
            2026-10-02,"BILLA, Wien",64.2,groceries,counted,,,

            # income entries
            date,label,amount,status
            2026-10-01,Salary,2600,counted
            """#)
        #expect(Backup.fileName(.portable, on: CalendarDay(iso: "2026-10-22")!) == "jade-portable-2026-10-22.finlybackup")
    }
}
