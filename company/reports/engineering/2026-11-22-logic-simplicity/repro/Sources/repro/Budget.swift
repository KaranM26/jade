import Foundation
@testable import JadeCore

func prof(income: Double, fixed: Double = 0, invest: Double = 0, day: Int = 1, blend: Bool = false, joined: String? = nil, extra: [String: Any] = [:]) -> [String: Any] {
    var p: [String: Any] = ["income": income, "invest_goal": invest, "cycle_day": day, "charts_include_fixed": blend]
    if fixed > 0 { p["fixed_expenses"] = [["label": "Rent", "amount": fixed]] }
    if let j = joined { p["first_cycle_from"] = j }
    for (k, v) in extra { p[k] = v }; return p
}

func registerBudget(_ all: inout [(String, () -> Void)]) {
    // D3 / C04: short first cycle + "include fixed costs" switch
    all.append(("D3", {
        for blend in [false, true] {
            let db = mkdb(prof(income: 3000, fixed: 1500, invest: 300, blend: blend, joined: "2026-11-22"))
            let o = overview(db, today: "2026-11-22")
            out("D3", "blend=\(blend): share=\(f2(o.budget.share)) viewBudget=\(f2(o.budget.viewBudget)) spent=\(f2(o.totals.spent)) remaining=\(f2(o.remaining)) mood=\(o.mood) daysLeft=\(o.days.left)")
        }
        let db = mkdb(prof(income: 2000, fixed: 800, blend: true, joined: "2026-01-29"))
        let o = overview(db, today: "2026-01-29")
        out("D3", "C04 input: income 2000 fixed 800 blend on joined Jan 29: share=\(f2(o.budget.share)) viewBudget=\(f2(o.budget.viewBudget)) spent=\(f2(o.totals.spent)) remaining=\(f2(o.remaining)) mood=\(o.mood)")
        // the whole month (no join) for the same profile: the baseline the share is meant to keep
        let w = overview(mkdb(prof(income: 2000, fixed: 800, blend: true)), today: "2026-01-29")
        out("D3", "same profile, not a joining month: viewBudget=\(f2(w.budget.viewBudget)) spent=\(f2(w.totals.spent)) remaining=\(f2(w.remaining))")
    }))
    // D4: a bank that never synced beside one that did
    all.append(("D4", {
        let t = [tx("2026-11-20", 10, "groceries")]
        let now = noon("2026-11-22")
        func run(_ label: String, _ banks: [[String: Any]]) {
            let db = mkdb(prof(income: 2000), tx: t, banks: banks)
            let f = Freshness.evaluate(transactions: db.transactions, banks: db.bankConnections, now: now)
            out("D4", "\(label): state=\(f.state) since=\(f.since ?? "nil") source=\(String(describing: f.source)) bank=\(f.bank ?? "nil")")
        }
        run("A synced 1 day ago only", [["bank_name": "A", "last_synced": "2026-11-21T08:00:00Z"]])
        run("B never synced only", [["bank_name": "B"]])
        run("A synced 1 day ago + B never synced", [["bank_name": "A", "last_synced": "2026-11-21T08:00:00Z"], ["bank_name": "B"]])
        run("A synced 1 day ago + B synced 30 days ago", [["bank_name": "A", "last_synced": "2026-11-21T08:00:00Z"], ["bank_name": "B", "last_synced": "2026-10-23T08:00:00Z"]])
    }))
    // D17: a manual entry today vs an old file import
    all.append(("D17", {
        let now = noon("2026-11-22")
        let old = [tx("2026-10-10", 10, "groceries", extra: ["source": "csv"])]
        let f1 = Freshness.evaluate(transactions: mkdb(prof(income: 2000), tx: old).transactions, banks: [], now: now)
        let f2_ = Freshness.evaluate(transactions: mkdb(prof(income: 2000), tx: old + [tx("2026-11-22", 3, "eating_out", extra: ["source": "manual"])]).transactions, banks: [], now: now)
        out("D17", "file import newest 2026-10-10: state=\(f1.state) since=\(f1.since ?? "nil")")
        out("D17", "same + one manual coffee today: state=\(f2_.state) since=\(f2_.since ?? "nil")")
    }))
    // D13 / A3 / A11: the cent edge between hero, insight and recap
    all.append(("D13", {
        // joined Jan 29 (3 of 31 days): cc budget = 1200*3/31 = 116.129..., spent exactly 116.13 in 4 rows
        let rows = [tx("2026-01-29", 29.03, "groceries"), tx("2026-01-29", 29.03, "groceries"), tx("2026-01-30", 29.03, "groceries"), tx("2026-01-31", 29.04, "groceries")]
        let db = mkdb(prof(income: 2000, fixed: 800, joined: "2026-01-29"), tx: rows)
        let o = overview(db, today: "2026-01-31")
        out("D13", "viewBudget=\(f2(o.budget.viewBudget)) spent=\(f2(o.totals.spent)) remaining(hero)=\(o.remaining) mood=\(o.mood)")
        let ins = Insights.generate(db: db, today: day("2026-01-31"))
        out("D13", "first Overview insight: [\(ins.first!.title)] \(ins.first!.body)")
        let b = CycleBounds.offset(0, rule: db.cycleRule, today: day("2026-01-31"))
        let bud = Budget(profile: db.profile!).with(extra: 0).sharing(b)
        let rec = Recap.close(b, transactions: db.transactions, income: db.incomes, budget: bud, categoryKeys: db.categoryKeys, now: noon("2026-02-01"))
        out("D13", "Recap record: verdict=\(rec!.verdict) budget=\(rec!.budget) actual=\(rec!.actual)")
    }))
    // D12 / A4 / A12: "kept or short" (History) vs "under or over" (Recap) for ONE closed cycle
    all.append(("D12", {
        // income 3000 (only 2000 landed), fixed 800, spent 2000; the cycle is Oct 2026, today is Nov 22
        let rows = [tx("2026-10-03", 500, "groceries"), tx("2026-10-08", 500, "shopping"), tx("2026-10-15", 500, "eating_out"), tx("2026-10-22", 500, "travel")]
        let db = mkdb(prof(income: 3000, fixed: 800), tx: rows, inc: [inc("2026-10-01", 2000)])
        let h = HistoryCharts.cycles(db: db, today: day("2026-11-22"))!
        let col = h.columns.first { $0.label.hasPrefix("1 Oct") || $0.offset == 1 }!
        out("D12", "History column (offset \(col.offset)): income=\(col.income) spent=\(col.spent) saved=\(col.saved) -> \(h.verdict(currency: "€") ?? "nil")")
        let b = CycleBounds.offset(1, rule: db.cycleRule, today: day("2026-11-22"))
        let rec = Recap.close(b, transactions: db.transactions, income: db.incomes, budget: Budget(profile: db.profile!).sharing(b), categoryKeys: db.categoryKeys, now: noon("2026-11-22"))
        out("D12", "Recap record: verdict=\(rec!.verdict) budget=\(rec!.budget) actual=\(rec!.actual) (under by \(rec!.budget - rec!.actual))")
    }))
    // D14 / C06 / C-F13: three "budget" numbers when fixed costs are blended in
    all.append(("D14", {
        for blend in [false, true] {
            let db = mkdb(prof(income: 2000, fixed: 800, blend: blend))
            let o = overview(db, today: "2026-11-10")
            let p = db.profile!, b = Budget(profile: p)
            out("D14", "blend=\(blend): Overview Budget(viewBudget)=\(f2(o.budget.viewBudget)) Subscriptions/Ask 'discretionary' (ccBudget)=\(f2(b.ccBudget)); 100/month subs reads \(Subscriptions.pctOfBudget(100, budget: b))% there, \(Int((100 / o.budget.viewBudget * 100 + 0.5).rounded(.down)))% of the Overview number")
        }
    }))
    // D6: the cycle-start reminder quotes THIS cycle's budget
    all.append(("D6", {
        // EXTRACTED from NotificationsUI.swift:19-22: viewBudget of the CURRENT cycle incl. counted extra and share.
        func input(_ db: JadeDB, _ today: String, extra: Double) -> Nudges.Input {
            let t = day(today), rule = db.cycleRule, bounds = CycleBounds.offset(0, rule: rule, today: t)
            let b = Budget(profile: db.profile!).with(extra: extra).sharing(bounds)
            return Nudges.Input(now: noon(today), calendar: cal, rule: rule, viewBudget: b.viewBudget, perWeek: 50,
                                days: CycleDays.of(bounds, isCurrent: true, today: t), spent: 0, transactionCount: 5, setupDeferred: nil,
                                banks: [], upcoming: [], currency: "€")
        }
        let db = mkdb(prof(income: 2000, fixed: 800))
        let i1 = input(db, "2026-11-10", extra: 300)
        let n1 = Nudges.build("cycle_start", i1)
        out("D6", "extra 300 counted this cycle: next-cycle reminder at \(Date(timeIntervalSince1970: n1[0].at/1000)) says: \(n1[0].body) ; next cycle's own budget = \(Budget(profile: db.profile!).viewBudget)")
        let db2 = mkdb(prof(income: 2000, fixed: 800, joined: "2026-11-22"))
        let i2 = input(db2, "2026-11-22", extra: 0)
        let n2 = Nudges.build("cycle_start", i2)
        out("D6", "joined 22 Nov (share \(f2(i2.viewBudget / 1200))): reminder says: \(n2[0].body) ; the next cycle's budget = \(Budget(profile: db2.profile!).viewBudget)")
    }))
    // D7: the tree says "shrank" / "grew" when no money moved
    all.append(("D7", {
        func h(_ income: Double) -> Double {
            Savings.health(mkdb(prof(income: income, invest: 300), banks: [["id": "b1", "bank_name": "B", "balance": 3000.0, "balance_at": "2026-11-20T10:00:00Z"]])).h
        }
        let a = h(2300), b = h(3300), c = h(1800)
        out("D7", "cash 3000 unchanged, goal 300. income 2300 -> h=\(f2(a)); income 3300 -> h=\(f2(b)); income 1800 -> h=\(f2(c))")
        out("D7", "change(last: h@2300, now: h@3300) = \(SavingsTree.change(last: a, now: b)); change(last: h@2300, now: h@1800) = \(SavingsTree.change(last: a, now: c))")
    }))
    // D8 / F24: safety-net target
    all.append(("D8", {
        let db = mkdb(prof(income: 2600, fixed: 780, invest: 300), banks: [["id": "b1", "bank_name": "B", "balance": 3450.0, "balance_at": "2026-11-20T10:00:00Z"]])
        let h = Savings.health(db)
        out("D8", "income 2600, invest goal 300, fixed 780, cash 3450: target=\(h.target) h=\(f2(h.h)) percent=\(h.percent); spending a cycle at the budget (2600-780-300=1520 discretionary + 780 fixed = 2300) x3 = 6900; ")
        let db0 = mkdb(prof(income: 300, invest: 300))
        out("D8", "spare<=0 (income = goal): target=\(Savings.health(db0).target)")
    }))
    // D9: NET POSITION includes the portfolio, the tree bar is cash only
    all.append(("D9", {
        let db = mkdb(prof(income: 2600, invest: 300), banks: [["id": "b1", "bank_name": "B", "balance": 1000.0, "balance_at": "2026-11-20T10:00:00Z"]],
                      more: ["holdings": [["id": "h1", "symbol": "VWCE", "name": "ETF", "qty": 40.0, "buy_price": 100.0, "current_price": 100.0, "currency": "EUR"]]])
        let t = Savings.totals(db), h = Savings.health(db)
        out("D9", "bank=\(t.bank) portfolio=\(t.portfolio) extra=\(t.extra) total(net position)=\(t.total); tree net=\(h.net) target=\(h.target) h=\(f2(h.h))")
    }))
    // D10 / A2 / F8: "per week" with few days left
    all.append(("D10", {
        // cycle Nov 1-30, today Nov 29: 2 days left. income 1060, nothing else; spend 1000 -> 60 left.
        let db = mkdb(prof(income: 1060), tx: [tx("2026-11-05", 1000, "shopping")])
        let p = Plan.calc(db: db, today: day("2026-11-29"))!
        let ins = Insights.generate(db: db, today: day("2026-11-29"), currency: "€")
        let o = overview(db, today: "2026-11-29")
        out("D10", "left=60 daysLeft=\(p.daysLeft): Plan weeksLeft=\(f2(p.weeksLeft)) perWeek=\(f2(p.perWeek)); Overview per day=\(f2(o.perDay)) (x7 = \(f2(o.perDay*7)))")
        for i in ins where i.title.contains("weekly") { out("D10", "Insight: [\(i.title)] \(i.body)") }
        // 20 days left, base 600, upcoming 100
        let db2 = mkdb(prof(income: 600), more: ["upcoming": [["id": "u1", "label": "Bill", "amount": 100.0, "date": "2026-11-25", "kind": "out"]]])
        let p2 = Plan.calc(db: db2, today: day("2026-11-11"))!
        let o2 = overview(db2, today: "2026-11-11")
        out("D10", "Overview hero on the same day: remaining=\(o2.remaining) per day=\(f2(o2.perDay)) (ignores the planned 100 bill)")
        out("D10", "20 days left, base 600, upcoming 100: safe=\(p2.safe) weeksLeft=\(f2(p2.weeksLeft)) perWeek=\(f2(p2.perWeek)); per day of safe = \(f2(p2.safe/Double(p2.daysLeft)))  x7 = \(f2(p2.safe/Double(p2.daysLeft)*7))")
    }))
    // A5: the three "thin per day" thresholds
    all.append(("A5", {
        for left in [2.5, 3.0, 5.0, 8.0, 8.9, 9.0] {
            // budget 30 days, passed 20, left 11 days? use remaining/left directly through the real functions
            let daysCur = CycleDays(total: 30, passed: 15, left: 10, isCurrent: true, start: day("2026-11-01"), end: day("2026-11-30"))
            let rem = left * 10
            out("A5", "per day \(left): HeroMood=\(HeroMood.of(days: daysCur, remaining: rem)) (shape below 3); Insights tight (<8)=\(left < 8); hero tint warn (<9, VerdictHero.swift:87 read)=\(left < 9)")
        }
    }))
    // D5: Insights gShare
    all.append(("D5", {
        func db(_ g: Double, _ e: Double) -> JadeDB {
            mkdb(prof(income: 2600, invest: 300), tx: ["2026-08-10", "2026-09-10", "2026-10-10"].flatMap { [tx($0, g, "groceries"), tx($0, e, "eating_out")] })
        }
        for (g, e) in [(-59.99, 60.0), (-50.0, 60.0)] {
            let ins = Insights.generate(db: db(g, e), today: day("2026-11-22"), currency: "€")
            out("D5.near", "groceries net \(g)/cycle, eating out \(e): " + ins.filter { $0.title.contains("weekly") }.map { $0.body }.joined(separator: " "))
        }
    }))
}
