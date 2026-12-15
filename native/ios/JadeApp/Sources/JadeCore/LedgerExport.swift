import Foundation

/// Karan 2026-12-15: "I want to manually check my debits and credits, the categories assigned to them and
/// figure out how my numbers are so f***ed." One row per payment, every field the totals depend on, and
/// for each row the verdict the totals actually gave it, under the SAME rules as `Cycle.totals` and the
/// ledger (so a sum of `counted_amount` per cycle is the hero's left over). A cycle summary follows.
public enum LedgerExport {
    public static func fileName(on day: CalendarDay = .today()) -> String { "jade-every-payment-\(day.iso).csv" }

    public static func csv(_ db: JadeDB, today: CalendarDay = .today()) -> String {
        func q(_ s: String?) -> String {
            let s = s ?? ""
            return s.contains(where: { $0 == "\"" || $0 == "," || $0 == "\n" || $0 == ";" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        func n(_ v: Double) -> String { let r = (v * 100).rounded() / 100; return String(format: "%.2f", r == 0 ? 0 : r) }   // never "-0.00"
        let p = db.profile
        let base = FX.base(p?.currency)
        let counted = Set(db.categoryKeys)
        let custom = Dictionary(db.customCategories.map { ($0.key, $0.label) }, uniquingKeysWith: { a, _ in a })
        func label(_ k: String) -> String { k.isEmpty ? "(none)" : custom[k] ?? Categories.label(k) }
        let debtNames = Dictionary(db.debts.map { ($0.id, $0.label) }, uniquingKeysWith: { a, _ in a })

        // every cycle from today's back to the oldest row, so each row can name its cycle
        let rule = db.cycleRule
        let oldest = (db.transactions.map(\.date) + db.incomes.map(\.date)).min().map { String($0.prefix(10)) } ?? today.iso
        var cycles: [CycleBounds] = []
        for o in 0...600 {
            let b = CycleBounds.offset(o, rule: rule, today: today)
            cycles.append(b)
            if b.start.iso <= oldest { break }
        }
        func cycle(_ d: String) -> CycleBounds? { cycles.first { $0.contains(iso: d) } }
        func cname(_ b: CycleBounds?) -> String { b.map { "\($0.start.iso) to \($0.end.iso)" } ?? "(future)" }

        struct Row { var date: String; var cyc: CycleBounds?; var cols: [String]; var counted: Double; var bucket: String }
        var rows: [Row] = []
        for t in db.transactions {
            let cur = FX.code(t.currency) ?? base
            let dir = t.amount < 0 ? "money back" : "money out"
            var verdict = "", why = "", amt = 0.0, bucket = ""
            if t.settledBy != nil { verdict = "not counted"; why = "same payment as a scanned receipt" }
            else if t.excluded == true {
                verdict = t.debtLinked == nil ? "own transfer" : "loan"
                why = t.debtLinked.map { debtNames[$0] ?? "a loan" } ?? (t.category == "credit_card" ? "card bill" : "between own accounts")
            }
            else if cur != base { verdict = "not counted"; why = "in \(cur), not converted to \(base)" }
            else if !counted.contains(t.category) { verdict = "NOT COUNTED"; why = "category '\(t.category)' is not one the totals add up" }
            else {
                amt = -t.amount   // out = negative, money back = positive
                let bills = Categories.group(t.category, overrides: p?.categoryGroups) == .bills
                bucket = bills ? "bills" : "everyday"
                verdict = t.amount < 0 ? "nets \(bucket)" : bucket
            }
            rows.append(Row(date: t.date, cyc: cycle(t.date), cols: [
                String(t.date.prefix(10)), cname(cycle(t.date)), dir, q(t.merchant), n(abs(t.amount)), cur,
                q(label(t.category)), q(t.category), t.kind ?? "", verdict, q(why), n(amt), t.source ?? "",
                t.txDate ?? "", t.bookedDate ?? "", t.id], counted: amt, bucket: bucket))
        }
        for e in db.incomes {
            let cur = FX.code(e.currency) ?? base
            var verdict = "", why = "", amt = 0.0, bucket = ""
            if e.excluded == true {
                verdict = e.debtLinked == nil ? "own transfer" : "loan"
                why = e.debtLinked.map { debtNames[$0] ?? "a loan" } ?? "between own accounts"
            }
            else if cur != base { verdict = "not counted"; why = "in \(cur), not converted to \(base)" }
            else { verdict = "money in"; amt = e.amount; bucket = "in" }
            rows.append(Row(date: e.date, cyc: cycle(e.date), cols: [
                String(e.date.prefix(10)), cname(cycle(e.date)), "money in", q(e.label), n(abs(e.amount)), cur,
                "", "", e.kind ?? "", verdict, q(why), n(amt), "", "", "", e.id], counted: amt, bucket: bucket))
        }
        rows.sort { $0.date != $1.date ? $0.date > $1.date : $0.cols[15] < $1.cols[15] }

        var l: [String] = []
        l.append("date,cycle,direction,name,amount,currency,category,category_key,kind,counted_as,why,counted_amount,source,bank_date,booked_date,id")
        l += rows.map { $0.cols.joined(separator: ",") }
        l.append("")
        l.append("# Per cycle, from the rows above (counted_amount: money in +, money out −, money back +). left_over = in − bills − everyday.")
        l.append("cycle,money_in,bills,everyday,left_over,own_transfer_and_loan_rows,not_counted_rows")
        for c in cycles {
            let r = rows.filter { $0.cyc == c }
            guard !r.isEmpty else { continue }
            let inn = r.filter { $0.bucket == "in" }.reduce(0) { $0 + $1.counted }
            let bills = -r.filter { $0.bucket == "bills" }.reduce(0) { $0 + $1.counted }
            let every = -r.filter { $0.bucket == "everyday" }.reduce(0) { $0 + $1.counted }
            let moved = r.filter { ["own transfer", "loan"].contains($0.cols[9]) }.count
            let notc = r.filter { $0.cols[9].lowercased() == "not counted" }.count
            l.append([cname(c), n(inn), n(bills), n(every), n(inn - bills - every), "\(moved)", "\(notc)"].joined(separator: ","))
        }
        return l.joined(separator: "\n") + "\n"
    }
}
