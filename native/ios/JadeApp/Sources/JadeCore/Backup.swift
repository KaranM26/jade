import Foundation
import JadeStore

/// A3 — getting your data OFF the phone. There is no server copy (local-first), so
/// without this a lost phone is lost data. Ported from `exportPortableBackup`,
/// `askPassphrase` and `exportDataForReview` in web/app.html.
///
/// Deliberately not ported: the web's `exportBackup`, which writes the at-rest
/// envelope sealed with the DEVICE secret — it only ever reopens on the phone that
/// made it, which is the one place the data already is.
public enum Backup {
    /// The portable file: the whole store sealed with a passphrase the user chose (v2,
    /// 600,000 PBKDF2 rounds, the count written into the envelope). Opens anywhere that
    /// knows the passphrase: another phone, the web build, this app's import.
    public static func portable(_ db: JadeDB, passphrase: String) throws -> Data {
        try JSONEncoder().encode(JadeStore.seal(plaintext: db.plaintext, secret: passphrase, version: 2))
    }

    /// `askPassphrase('export')`'s two checks, in its order. Nil = good to seal.
    /// Confirmed twice because a typo here is unrecoverable: nothing stores the passphrase.
    public static func passphraseProblem(_ a: String, confirm b: String) -> String? {
        if a.count < 8 { return "At least 8 characters. Longer is better than cleverer." }
        if a != b { return "Those do not match." }
        return nil
    }

    public static func fileName(_ kind: Kind, on day: CalendarDay = .today()) -> String {
        switch kind {
        case .portable: return "jade-portable-\(day.iso).finlybackup"
        case .review: return "jade-data-\(day.iso).csv"
        }
    }
    public enum Kind { case portable, review }

    /// A plain CSV for a PERSON to read (an accountant, a partner, Claude): not encrypted,
    /// and the screen says so. The web's columns, header lines and quoting.
    public static func reviewCSV(_ db: JadeDB, appName: String = Brand.name) -> String {
        func q(_ s: String?) -> String {
            let s = s ?? ""
            return s.contains(where: { $0 == "\"" || $0 == "," || $0 == "\n" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        let p = db.profile, b = p.map(Budget.init)
        let country = p?.country.map { c in Onboarding.countries.first { $0.code == c }?.name ?? c } ?? ""
        var l: [String] = []
        l.append("# \(appName) data export for review")
        l.append("# currency,\(p?.currency ?? ""),country,\(country)")
        if let b {
            l.append("# income/mo,\(JSNumber.string(b.income)),invest goal/mo,\(JSNumber.string(b.investGoal)),cycle budget,\(JSNumber.toFixed(b.ccBudget, 2))")
            l.append("# fixed costs,\(b.fixedExpenses.map { "\($0.label)=\(JSNumber.string($0.amount))" }.joined(separator: " | "))")
        }
        l.append("")
        // Flow 12: a split purchase stays one row per category; `receipt` ties them (the web had no such column)
        l.append("date,merchant,amount,category,status,source,currency,receipt")
        // newest first: what the web asks its loader for (its local layer ignores the order)
        for t in AskContext.loadOrder(db.transactions) {
            l.append([t.date, q(t.merchant), JSNumber.string(t.amount), t.category, t.excluded == true ? "not-counted" : "counted",
                      t.source ?? "", t.currency ?? "", t.receiptID ?? ""].joined(separator: ","))
        }
        l.append("")
        l.append("# income entries")
        l.append("date,label,amount,status")
        for e in db.incomes.enumerated().sorted(by: { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }).map(\.element) {
            l.append([e.date, q(e.label), JSNumber.string(e.amount), e.excluded == true ? "not-counted" : "counted"].joined(separator: ","))
        }
        return l.joined(separator: "\n")
    }
}
