import Foundation
@testable import JadeCore

func registerMore(_ all: inout [(String, () -> Void)]) {
    // C01: refund on a credit-card account (bank rail) never reduces spend
    all.append(("C01", {
        let db = mkdb(prof(income: 2000))
        let conn = BankConnection(bankName: "Card", lastSynced: nil, id: "c1", accountType: "CARD")
        let fetched = [FetchedTransaction(externalID: "e1", date: "2026-11-10", merchant: "Zara", amount: 120, currency: "EUR", side: "DBIT", mcc: nil),
                       FetchedTransaction(externalID: "e2", date: "2026-11-12", merchant: "Zara refund", amount: 30, currency: "EUR", side: "CRDT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: conn, db: db, classifier: BankSync.classifier(for: db))
        for t in plan.transactions { out("C01", "bank rail row: \(t.merchant) amount=\(t.amount) category=\(t.category) excluded=\(String(describing: t.excluded))") }
        let rows = plan.transactions.enumerated().map { Transaction(id: "n\($0.offset)", date: $0.element.date, amount: $0.element.amount, category: $0.element.category, merchant: $0.element.merchant, excluded: $0.element.excluded) }
        let b = CycleBounds.offset(0, rule: CycleRule(day: 1), today: day("2026-11-22"))
        out("C01", "cycle spent via bank rail = \(Cycle.totals(transactions: rows, income: [], bounds: b, budget: Budget(profile: db.profile!)).spent)")
        // the same refund as a negative row, which is what the statement path (Credits) writes
        var rows2 = rows; rows2[1] = Transaction(id: "n1", date: "2026-11-12", amount: -30, category: "shopping", merchant: "Zara refund")
        rows2[0].category = "shopping"
        out("C01", "same refund as the statement path stores it (-30 in the shop's category) = \(Cycle.totals(transactions: rows2, income: [], bounds: b, budget: Budget(profile: db.profile!)).spent)")
    }))
    // C02: transfer OUT is spending, transfer IN is not
    all.append(("C02", {
        let db = mkdb(prof(income: 2000))
        let c = BankSync.classifier(for: db)
        let cat = c.classify("Umbuchung auf Sparkonto")
        out("C02", "classify(\"Umbuchung auf Sparkonto\") = \(cat)  (not excluded: the statement path writes no `excluded` for a debit)")
        let g = Credits.guess(name: "Umbuchung von Girokonto", amount: 500, date: "2026-11-10", db: db)
        out("C02", "Credits.guess(\"Umbuchung von Girokonto\", 500) kind=\(g.kind) sure=\(g.sure) excluded=\(g.kind.isExcluded)")
        let b = CycleBounds.offset(0, rule: CycleRule(day: 1), today: day("2026-11-22"))
        let t = Cycle.totals(transactions: [Transaction(id: "a", date: "2026-11-10", amount: 500, category: cat, merchant: "Umbuchung auf Sparkonto")],
                             income: [IncomeEntry(id: "i", date: "2026-11-10", amount: 500, excluded: g.kind.isExcluded, label: "Umbuchung von Girokonto", kind: g.kind.rawValue)],
                             bounds: b, budget: Budget(profile: db.profile!))
        out("C02", "one EUR500 own transfer moved: spent=\(t.spent) earned=\(t.income)")
    }))
    // C03 / C13: Pace "now" vs hero spent (unknown category, blend), unknown category dropped from spent
    all.append(("C03", {
        let b = CycleBounds.offset(0, rule: CycleRule(day: 1), today: day("2026-11-22"))
        let rows = [Transaction(id: "a", date: "2026-11-10", amount: 100, category: "groceries"), Transaction(id: "b", date: "2026-11-11", amount: 30, category: "gym_old")]
        let bud = Budget(profile: mkdb(prof(income: 2000, fixed: 800, blend: true)).profile!)
        let t = Cycle.totals(transactions: rows, income: [], bounds: b, budget: bud)
        let pace = Pace.daily(rows, bounds: b).reduce(0, +)
        out("C03", "unknown category 'gym_old' 30 + groceries 100, blend on fixed 800: hero spent=\(t.spent) (800 + 100); Pace 'This' total=\(pace)")
        let bud2 = Budget(profile: mkdb(prof(income: 2000, fixed: 800, blend: false)).profile!)
        let t2 = Cycle.totals(transactions: rows, income: [], bounds: b, budget: bud2)
        out("C13", "blend off: spent=\(t2.spent) byCategory[gym_old]=\(String(describing: t2.byCategory["gym_old"])); Pace total=\(pace)  -> the 30 is in Pace/Subscriptions/Corrections, in no spent total")
        // a deleted custom category: CustomCategories moves rows to 'other' (safe path)?
    }))
    // C07: an undecided credit counts as Earned and can pull the cycle start
    all.append(("C07", {
        let p = mkdb(prof(income: 2000)).profile!
        let incomes = [IncomeEntry(id: "i1", date: "2026-01-27", amount: 1200, label: "M. Huber")]   // kind nil == undecided, EUR1200 from a friend
        let r = Payday.rule(profile: p, incomes: incomes)
        let b = CycleBounds.offset(0, rule: r, today: day("2026-02-02"))
        out("C07", "profile income 2000 cycleDay 1; undecided credit 1200 on 27 Jan: current cycle (today 2 Feb) starts \(b.start.iso) instead of 2026-02-01")
        let t = Cycle.totals(transactions: [], income: [IncomeEntry(id: "i2", date: "2026-11-10", amount: 75, label: "M. Huber")], bounds: CycleBounds.offset(0, rule: CycleRule(day: 1), today: day("2026-11-22")), budget: Budget(profile: p))
        out("C07", "friend pays 75 for a dinner (undecided): Earned=\(t.income)")
        let g = Credits.guess(name: "M. Huber", amount: 75, date: "2026-11-10", db: mkdb(prof(income: 2000)))
        out("C07", "Credits.guess -> kind=\(g.kind) sure=\(g.sure)")
    }))
    // C08: "paid back" with no matching payment makes Other negative
    all.append(("C08", {
        let db = mkdb(prof(income: 2000), tx: [tx("2026-10-01", 100, "eating_out", "Restaurant")])
        let cat = Credits.category(for: .repaid, name: "Friend", amount: 75, date: "2026-11-15", db: db)
        out("C08", "dinner 100 eating_out on 1 Oct, friend repays 75 on 15 Nov (45 days later): category chosen = \(cat)")
        let b = CycleBounds.offset(0, rule: CycleRule(day: 1), today: day("2026-11-22"))
        let t = Cycle.totals(transactions: [Transaction(id: "r", date: "2026-11-15", amount: -75, category: cat, merchant: "Friend")], income: [], bounds: b, budget: Budget(profile: db.profile!))
        out("C08", "that row nets: other=\(t.byCategory["other"]!) spent=\(t.spent)")
    }))
    // C09: Unplaced adds absolute values
    all.append(("C09", {
        let b = CycleBounds.offset(0, rule: CycleRule(day: 1), today: day("2026-11-22"))
        let rows = [Transaction(id: "a", date: "2026-11-10", amount: 20, category: "other", merchant: "X"), Transaction(id: "b", date: "2026-11-11", amount: -30, category: "other", merchant: "Y")]
        let t = Cycle.totals(transactions: rows, income: [], bounds: b, budget: Budget(profile: mkdb(prof(income: 2000)).profile!))
        let u = Corrections.unplaced(rows, bounds: b, cycleSpend: t.spent)
        out("C09", "other +20 and -30: category Other nets \(t.byCategory["other"]!), spent \(t.spent); Unplaced amount=\(u.amount) count=\(u.count) share=\(u.share)")
    }))
    // C10: FX face value
    all.append(("C10", {
        let live: [String: Double] = ["EUR": 1, "USD": 0.92, "GBP": 1.17, "CHF": 1.05, "SEK": 0.09, "NOK": 0.088, "DKK": 0.134]
        out("C10", "toBase(100 HRK, base EUR): static table \(FX.toBase(100, "HRK", base: "EUR", live: nil)); live map without HRK \(FX.toBase(100, "HRK", base: "EUR", live: live)); ARS (in neither) \(FX.toBase(100, "ARS", base: "EUR", live: nil)); convert() HRK with live map \(String(describing: FX.convert(100, from: "HRK", to: "EUR", live: live)))")
    }))
    // F1: bank total vs the Overview card
    all.append(("F1", {
        let db = mkdb(prof(income: 2000), banks: [["id": "a", "bank_name": "A", "balance": 1000.0, "balance_at": "2026-11-20T10:00:00Z"], ["id": "b", "bank_name": "B", "balance_adj": 200.0]])
        let t = Savings.totals(db)
        let s = Savings.bankSummary(Savings.accounts(db))
        out("F1", "account A reported 1000; B never reported, adjustment 200: Savings bank=\(t.bank) ; Overview card total=\(s?.total ?? -1)")
    }))
    // F3: a real double charge reads as two months
    all.append(("F3", {
        let db = mkdb(prof(income: 2000), tx: [tx("2026-03-03", 9.99, "subscriptions", "SPOTIFY"), tx("2026-03-05", 9.99, "subscriptions", "SPOTIFY")])
        let s = Subscriptions.detect(db, today: day("2026-03-10"))
        out("F3", "two SPOTIFY 9.99 charges, 2 days apart: monthly=\(s[0].monthly) cadence=\(String(describing: s[0].cadenceDays)) count=\(s[0].count); (the doc comment at Subscriptions.swift:51-53 promises 9.99)")
    }))
    // F6 / F9 / F10: the tree
    all.append(("F6", {
        for h in [0.0996, 0.2996, 0.85, 0.995] {
            let g = SavingsTree.growth(h), p = Int((h * 100 + 0.5).rounded(.down))
            out("F6", "h=\(h): label \(p)% tier \"\(Savings.tier(h).title)\" ; growth clock=\(f2(g.clock)) (star needs >= 2.25 - 1e-9: \(g.clock >= 2.25 - 1e-9))")
        }
        out("F9", "threshold 0.005 of HEALTH with the default target 6000 = \(0.005 * 6000) of cash (the comment says 'a cent of interest')")
    }))
    // F14: shop share denominator
    all.append(("F14", {
        // 3 cycles back: groceries 300, bills 1000, transport 700 per cycle
        let rows = ["2026-08-10", "2026-09-10", "2026-10-10"].flatMap { [tx($0, 300, "groceries"), tx($0, 1000, "bills"), tx($0, 700, "transport")] }
        let db = mkdb(prof(income: 4000), tx: rows)
        let avg = Insights.catAverages(db, budget: Budget(profile: db.profile!), today: day("2026-11-22"))
        let total = avg.values.reduce(0, +)
        out("F14", "groceries avg \(avg["groceries"]!), all categories \(total) -> share \(avg["groceries"]! / total); excluding bills+transport: \(avg["groceries"]! / (avg["groceries"]!))")
    }))
    // F16: "contributions only" line includes the starting balance
    all.append(("F16", {
        let p = Savings.project(start: 10000, monthly: 100, rate: 5, years: 10)
        out("F16", "start 10000, 100/month, 10y: contributions-only end=\(p.flat.last!) (10000 + 12000); with growth end=\(p.grow.last!)")
        let n = Savings.project(start: 10000, monthly: 100, rate: -5, years: 10)
        out("F4", "rate -5: end=\(n.grow.last!) contributed=\(n.flat.last!) growth=\(n.grow.last! - n.flat.last!)  (Android prints the sentence with a negative 'of it growth')")
    }))
    // D3(search): route vs results vocabularies (German label)
    all.append(("A13", {
        out("A13", "Money.num(-24, 0) = \"\(Money.num(-24, 0))\" -> iOS History header builds \"€\" + that = \"€\(Money.num(-24, 0))\"  (HistoryScreen.swift:156 read)")
    }))
    // D7(nudges): "Your cycle just closed" fires on the last evening
    all.append(("D7n", {
        let db = mkdb(prof(income: 2000))
        let t = day("2026-11-22"), rule = db.cycleRule, bounds = CycleBounds.offset(0, rule: rule, today: t)
        let i = Nudges.Input(now: noon("2026-11-22"), calendar: cal, rule: rule, viewBudget: 1000, perWeek: 50, days: CycleDays.of(bounds, isCurrent: true, today: t), spent: 0, transactionCount: 5, setupDeferred: nil, banks: [], upcoming: [], currency: "€")
        let n = Nudges.build("harvest", i)
        out("D7n", "cycle ends \(bounds.end.iso); first 'Your cycle just closed' at \(Date(timeIntervalSince1970: n[0].at/1000)) (UTC); title=\(n[0].title)")
    }))
    // D17(ask context): two budgets in the assistant's context
    all.append(("A17", {
        let db = mkdb(prof(income: 3000, fixed: 800, joined: "2026-11-22"))
        let c = AskContext.build(db: db, today: day("2026-11-22"))!
        for l in c.split(separator: "\n") where l.contains("Discretionary cycle budget") || l.hasPrefix("CURRENT cycle") { out("A17", String(l)) }
    }))
    // A8: History 'usual' with an empty past cycle
    all.append(("A8", {
        // groceries by cycle: Aug empty, Sep 600, Oct 300 (cumulative at cycle end), current Nov 500 by day 22
        let rows = [tx("2026-09-10", 600, "groceries"), tx("2026-10-10", 300, "groceries"), tx("2026-11-10", 500, "groceries")]
        let db = mkdb(prof(income: 3000), tx: rows)
        let u = History.usual(db: db, offset: 0, today: day("2026-11-22"))
        let avg = Insights.catAverages(db, budget: Budget(profile: db.profile!), today: day("2026-11-22"))
        out("A8", "History usual for groceries (by day 22)=\(u?["groceries"] ?? -1); Insights average (skips the empty cycle)=\(avg["groceries"] ?? -1)")
        let w = History.whereItGoes(db: db, offset: 0, today: day("2026-11-22"))!
        out("A8", "where-it-goes note: \(w.note.map { $0.sentence(currency: "€") } ?? "nil")")
        let ins = Insights.generate(db: db, today: day("2026-11-22"), currency: "€")
        out("A8", "Insights cat-high fired: \(ins.contains { $0.title.lowercased().contains("groceries") })")
    }))
    // A10: income-low / salary-not-due when payday learning is off
    all.append(("A10", {
        func run(_ learn: Bool) {
            let p = prof(income: 3000, extra: ["salary_timing": "month_end", "payday_learn": learn])
            let db = mkdb(p, tx: [tx("2026-11-02", 20, "groceries")], inc: [inc("2026-10-30", 3000)])
            let ins = Insights.generate(db: db, today: day("2026-11-03"), currency: "€")
            let b = CycleBounds.offset(0, rule: db.cycleRule, today: day("2026-11-03"))
            out("A10", "learn=\(learn): cycle \(b.start.iso)..\(b.end.iso); income insights: " + (ins.filter { $0.title.lowercased().contains("salary") || $0.title.lowercased().contains("income") }.map { "[\($0.title)] \($0.body)" }.joined(separator: " | ")))
        }
        run(false); run(true)
    }))
    // A9: straight-line insight vs usual-curve pace card on the same screen
    all.append(("A9", {
        // budget 1000; Oct/Sep/Aug each spent 500 by day 10 and 1000 by month end, Nov: 400 by day 10
        var rows: [[String: Any]] = []
        for m in ["2026-08", "2026-09", "2026-10"] { rows += [tx("\(m)-05", 500, "groceries"), tx("\(m)-20", 500, "groceries")] }
        rows.append(tx("2026-11-05", 400, "groceries"))
        let db = mkdb(prof(income: 1000), tx: rows)
        let ins = Insights.generate(db: db, today: day("2026-11-10"), currency: "€")
        out("A9", "insights: " + ins.filter { $0.title.lowercased().contains("pace") || $0.title.lowercased().contains("line") }.map { "[\($0.title)] \($0.body)" }.joined(separator: " | "))
        let o = overview(db, today: "2026-11-10")
        if let c = o.pace { out("A9", "pace card: mood=\(c.mood) now=\(c.now) usual=\(c.usual) band=\(c.band)  -> \(PaceCopy(card: c, days: o.days, currency: "€").title) / \(PaceCopy(card: c, days: o.days, currency: "€").sub)") }
        else { out("A9", "no pace card") }
    }))
}

func registerMore2(_ all: inout [(String, () -> Void)]) {
    // C12: a custom category deleted while a split receipt still names it
    all.append(("C12", {
        var db = mkdb(prof(income: 2000), more: ["custom_categories": [["key": "gym_x", "label": "Gym extras", "keywords": ["gym"]]]])
        let plan = ReceiptLines.plan([ReceiptLines.Line(name: "Protein bar", amount: 10, category: "gym_x"), ReceiptLines.Line(name: "Bread", amount: 5, category: "groceries")], total: 15, main: "groceries")
        db = try! db.savingPurchase(date: "2026-11-10", merchant: "Shop", currency: "EUR", plan: plan, receiptID: "r1")
        db = try! db.deletingCategory(key: "gym_x")
        let b = CycleBounds.offset(0, rule: db.cycleRule, today: day("2026-11-22"))
        func report(_ l: String, _ d: JadeDB) {
            let t = Cycle.totals(transactions: d.transactions, income: [], bounds: b, budget: Budget(profile: d.profile!), categoryKeys: d.categoryKeys)
            out("C12", "\(l): tx categories \(d.transactions.map { "\($0.category)=\($0.amount)" }) ; receipt line categories \(d.receiptLines.map(\.category)) ; Cycle spent=\(t.spent) Pace total=\(Pace.daily(d.transactions, bounds: b).reduce(0, +))")
        }
        report("after delete", db)
        let bread = db.receiptLines.first { $0.name == "Bread" }!
        let moved = try! db.moving(line: bread.id, to: "shopping")
        report("after moving the Bread line to shopping", moved)
    }))
    // D19: slices vs total with a net-negative category
    all.append(("D19", {
        let db = mkdb(prof(income: 2000), tx: [tx("2026-11-05", 300, "groceries"), tx("2026-11-06", -24, "eating_out")])
        let w = History.whereItGoes(db: db, offset: 0, today: day("2026-11-22"))!
        out("D19", "slices \(w.slices.map { "\($0.label)=\($0.total)" }) sum=\(w.slices.reduce(0) { $0 + $1.total }) ; centre total=\(w.total) ; shareBase=\(w.shareBase)")
    }))
    // A16: lapse replaces the hero but not the insight band
    all.append(("A16", {
        let db = mkdb(prof(income: 2000), tx: [tx("2026-09-02", 10, "groceries", extra: ["source": "csv"])])
        let o = overview(db, today: "2026-11-22")
        out("A16", "lapse=\(String(describing: o.lapse.map { "days \($0.days) missed \($0.missed)" })); insights still built: " + o.insights.prefix(2).map { "[\($0.title)] \($0.body)" }.joined(separator: " | "))
    }))
    // D11: onboarding preview per day (/30) vs first look (viewBudget / days left)
    all.append(("D11", {
        var d = Onboarding.Draft(); d.income = 3000; d.fixed = [FixedExpense(label: "Rent", amount: 800)]
        let prev = Onboarding.perDay(d)!
        let invest = d.preset.invest
        let db = mkdb(prof(income: 3000, fixed: 800, invest: invest, joined: "2027-01-01"))
        let o = overview(db, today: "2027-01-01")
        out("D11", "preview per day = \(f2(prev)) (/30); First look on 1 Jan (31 days) = \(f2(o.budget.viewBudget / Double(max(o.days.left, 1)))) ; budget \(o.budget.viewBudget) days left \(o.days.left) preset invest \(invest)")
        let db2 = mkdb(prof(income: 3000, fixed: 800, invest: invest, joined: "2026-11-22"))
        let o2 = overview(db2, today: "2026-11-22")
        out("D11", "joined 22 Nov (30-day cycle): preview \(f2(prev)) vs first look per day \(f2(o2.budget.viewBudget / Double(o2.days.left))) with budget \(f2(o2.budget.viewBudget)) over \(o2.days.left) days (preview budget \(Onboarding.cycleBudget(d)))")
    }))
}

func registerMore3(_ all: inout [(String, () -> Void)]) {
    // Founder item 2: Plan perWeek / 7 vs Overview per day, same store, real code
    all.append(("P7", {
        let up100: [String: Any] = ["upcoming": [["id": "u1", "label": "Bill", "amount": 100.0, "date": "2026-11-25", "kind": "out"]]]
        let stores: [(String, JadeDB, String)] = [
            ("A no planned items, 20 days left", mkdb(prof(income: 1000), tx: [tx("2026-11-03", 400, "shopping")]), "2026-11-11"),
            ("B planned out 100, 20 days left", mkdb(prof(income: 1000), tx: [tx("2026-11-03", 400, "shopping")], more: up100), "2026-11-11"),
            ("C 2 days left, 60 remaining, no planned", mkdb(prof(income: 1060), tx: [tx("2026-11-05", 1000, "shopping")]), "2026-11-29"),
            ("C2 5 days left, 100 remaining", mkdb(prof(income: 1100), tx: [tx("2026-11-05", 1000, "shopping")]), "2026-11-26"),
            ("D joined 22 Nov (share 0.3), fixed blend OFF", mkdb(prof(income: 3000, fixed: 1500, invest: 300, joined: "2026-11-22")), "2026-11-22"),
            ("E joined 22 Nov, fixed blend ON", mkdb(prof(income: 3000, fixed: 1500, invest: 300, blend: true, joined: "2026-11-22")), "2026-11-22"),
            ("F blend ON, whole cycle, day 11", mkdb(prof(income: 3000, fixed: 1500, invest: 300, blend: true), tx: [tx("2026-11-03", 200, "shopping")]), "2026-11-11"),
        ]
        for (n, db, t) in stores {
            let p = Plan.calc(db: db, today: day(t))!, o = overview(db, today: t)
            let perWeek7 = p.perWeek / 7
            out("P7", "\(n): Plan budget=\(f2(p.budget)) spent=\(f2(p.spent)) upOut=\(p.upOut) safe=\(f2(p.safe)) weeks=\(f2(p.weeksLeft)) perWeek=\(f2(p.perWeek)) perWeek/7=\(f2(perWeek7)) | Overview remaining=\(o.remaining) perDay=\(f2(o.perDay)) | equal=\(abs(perWeek7 - o.perDay) < 0.005) diff=\(f2(perWeek7 - o.perDay))")
        }
    }))
}
