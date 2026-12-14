import Foundation
@testable import JadeCore

/// EXTRACTED verbatim from ios/JadeApp/Sources/JadeUI/OnboardingFlow.swift:651-653 (JadeUI cannot be built here).
func onbNumber(_ s: String) -> Double {
    Double(s.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }) ?? 0
}
/// The proposed one-line fix for money fields.
func fixedNumber(_ s: String) -> Double { StatementImport.amount(s) ?? 0 }

func runCrash(_ c: String) {
    switch c {
    case "d20":
        // D20: the snapshot's AskActions.swift:183 `Int(o["freq_days"]?.parseFloat ?? 0)` with a model-sent 1e30
        let r = "Done.\n```json\n{\"action\":\"add_pantry_items\",\"items\":[{\"name\":\"Rice\",\"price\":2,\"freq_days\":1e30}]}\n```"
        let a = AIAction.parse(r, currency: "€")
        print("parsed: \(String(describing: a))")
    case "d5":
        let rows = ["2026-08-10", "2026-09-10", "2026-10-10"].flatMap { [tx($0, -60, "groceries"), tx($0, 60, "eating_out")] }
        let db = mkdb(prof(income: 2600, invest: 300), tx: rows)
        let ins = Insights.generate(db: db, today: day("2026-11-22"), currency: "€")
        print("insights \(ins.count)")
    case "shop_freq":
        // EXTRACTED ShopUI.swift:188  Int(OnboardingFlow.number(freq))  with a 25-digit entry on the number pad
        let v = Int(onbNumber("9999999999999999999999999")); print("got \(v)")
    default: break
    }
}

func registerD1(_ all: inout [(String, () -> Void)]) {
    all.append(("D1.parser", {
        let vs: [(String, String)] = [("2600","2600"),("2.600","2600"),("2,600","2600"),("1.200,50","1200.5"),("1,200.50","1200.5"),
            ("-240","-240"),("\u{2212}240","-240"),("12,50","12.5"),("12.50","12.5"),("2 600","2600"),("€2.600","2600"),("1'200","1200"),
            ("0,5","0.5"),(".5","0.5"),("12,5","12.5"),("(240)","-240"),("","0"),("abc","0"),("1.125","1.125"),("0.125","0.125")]
        out("D1.parser", "input | expected | iOS onbNumber (today) | proposed StatementImport.amount ?? 0 | Android amount (Kotlin, from parser_droid.txt where run)")
        for (s, e) in vs {
            out("D1.parser", "\"\(s)\" | \(e) | \(JSNumber.string(onbNumber(s))) | \(JSNumber.string(fixedNumber(s)))")
        }
    }))
    all.append(("D1.roundtrip", {
        // pre-filled values: the app writes JSNumber.string(stored) into the field, then parses the field again on save
        for v in [2600.5, 2.6, 1234567.89, 0.5, 250.5, 1.125, 12.345, 999.999, 2600.125, -240.0, 1200.0] {
            let s = JSNumber.string(v)
            out("D1.roundtrip", "stored \(s) -> field \"\(s)\" -> today \(JSNumber.string(onbNumber(s))) | proposed \(JSNumber.string(fixedNumber(s)))")
        }
        // two-decimal pre-fills (SetupAndEntry:201, ReceiptScanSheet:386 use toFixed(_,2))
        for v in [2600.5, 1.5, 999.99, 1000.0] { let s = JSNumber.toFixed(v, 2); out("D1.roundtrip2", "toFixed2 \"\(s)\" -> proposed \(JSNumber.string(fixedNumber(s)))") }
    }))
    all.append(("D1.misuse", {
        // where the fix must NOT be applied: rates, days, quantities
        for s in ["7.125", "0.125", "7,5", "14", "1.500", "2.500"] { out("D1.misuse", "\"\(s)\" as a rate/days/qty: plain decimal \(JSNumber.string(onbNumber(s))) | amount() \(JSNumber.string(fixedNumber(s)))") }
    }))
    all.append(("D1.adjust", {
        // SavingsUI:313 prefill and :352 save, adjustment editor on numbersAndPunctuation (has a minus key)
        let stored = -240.0, field = JSNumber.string(stored)
        out("D1.adjust", "stored adjustment \(stored) -> prefill \"\(field)\" -> re-save unedited: today \(onbNumber(field)); proposed \(fixedNumber(field))")
        out("D1.adjust", "user types \"-240\" today \(onbNumber("-240")) | proposed \(fixedNumber("-240"))")
        // can the UI store a negative at all today?
        let db = mkdb(["income": 1000, "invest_goal": 0, "cycle_day": 1], banks: [["id": "b1", "bank_name": "B", "balance": 1000, "balance_at": "2026-11-20T10:00:00Z"]])
        let w = try! db.settingBalanceAdjustment(connectionID: "b1", onbNumber("-240"))
        out("D1.adjust", "UI path (typed -240 -> number() -> settingBalanceAdjustment): stored adjustment \(Savings.accounts(w)[0].adjustment), effective \(Savings.accounts(w)[0].effective)")
        let w2 = try! db.settingBalanceAdjustment(connectionID: "b1", fixedNumber("-240"))
        out("D1.adjust", "with fix: stored adjustment \(Savings.accounts(w2)[0].adjustment), effective \(Savings.accounts(w2)[0].effective)")
    }))
    all.append(("D1.clamps", {
        // what each writer does with a negative or huge value (so a fix that lets '-' through is safe)
        let db = mkdb(["income": 1000, "invest_goal": 0, "cycle_day": 1])
        out("D1.clamps", "settingSavingsExtra(-5) -> \(Savings.totals(try! db.settingSavingsExtra(-5)).extra) (clamped >= 0)")
        let a = Savings.project(start: 1000, monthly: -50, rate: 5, years: 10)
        out("D1.clamps", "Savings.project monthly -50 -> monthly used \(a.monthly)")
    }))
}
