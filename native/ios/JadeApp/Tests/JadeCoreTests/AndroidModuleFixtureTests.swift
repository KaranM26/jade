import Testing
import Foundation
@testable import JadeCore

// The real Swift money and invest modules on adversarial stores, for the Kotlin port to match. scratchpad/verify_android_classifier.sh; skipped otherwise.
struct AndroidModuleFixtureTests {
    static func f(_ x: Double) -> String { JSNumber.toFixed(x, 6) }
    static func obj(_ d: JadeDB) -> Any { try! JSONSerialization.jsonObject(with: d.plaintext) }

    @Test("dump the modules' answers", .enabled(if: ProcessInfo.processInfo.environment["JADE_MODULES_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_MODULES_IN"]!))) as! [[String: Any]]
        let f = Self.f
        var out: [[String: Any]] = []
        for c in cases {
            let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: c["store"]!))
            let today = CalendarDay(iso: c["today"] as! String)!, amount = (c["amount"] as! NSNumber).doubleValue
            var r: [String: Any] = [:]
            if let p = Plan.calc(db: db, today: today) {
                r["plan"] = [f(p.budget), f(p.spent), f(p.baseRemaining), f(p.upIn), f(p.upOut), f(p.safe), "\(p.daysLeft)", f(p.weeksLeft), f(p.perWeek), p.end, "\(p.tone)"] + p.inWindow + ["|"] + p.settled
                let pz = Plan.pause(amount: amount, plan: p)
                r["pause"] = [f(Plan.pauseThreshold(p)), Plan.needsPause(kind: "out", amount: amount, plan: p) ? "1" : "0", pz.days.map(String.init) ?? "-", f(pz.after)]
            }
            r["subs"] = Subscriptions.detect(db, today: today).map { [$0.key, $0.label, f($0.monthly), $0.cadenceDays.map(f) ?? "-", $0.active ? "1" : "0", f($0.perCharge), "\($0.count)", "\($0.months)", $0.lastDate, f($0.lastAmount), $0.crept ? "1" : "0", $0.isSubCat ? "1" : "0"] }
            if let s = Shop.page(db: db, today: today) {
                r["shop"] = [f(s.week.budget), f(s.week.actual), f(s.week.left), "\(s.week.pctUsed)", f(s.cycleBudget), f(s.listTotal)] + s.pantry.map { "\($0.item.id):\($0.days):\($0.status.rawValue)" } + ["|"] + s.list.map(\.item.id)
            }
            r["pantry"] = db.pantry.map { [$0.id, $0.emoji, $0.name, f($0.price), "\($0.freqDays)", $0.lastBought, "\($0.log.count)"] }
            if let i = db.pantry.first {
                r["bought"] = Self.obj(try db.loggingPantryBought(id: i.id, on: today.iso, price: 2.5))
            }
            r["receipt"] = Shop.receiptMatches(c["receipt"] as! String, pantry: db.pantry).map { "\($0.id)=\(f($0.price))" }
            let t = Savings.totals(db), h = Savings.health(db)
            r["savings"] = [f(t.bank), f(t.portfolio), f(t.extra), f(t.total), f(h.net), f(h.target), f(h.h), "\(h.percent)", Savings.tier(h.h).key, f(Savings.defaultMonthly(db))]
            r["accounts"] = Savings.accounts(db).map { [$0.id, $0.bankName, $0.isCard ? "1" : "0", $0.balance.map(f) ?? "-", f($0.adjustment), f($0.effective), "\($0.reported.count)"] }
            if let b = Savings.bankSummary(Savings.accounts(db)) { r["bank"] = [f(b.total), b.asOf, "\(b.accounts)"] + b.banks }
            let pj = c["proj"] as! [NSNumber], pr = Savings.project(start: pj[0].doubleValue, monthly: pj[1].doubleValue, rate: pj[2].doubleValue, years: pj[3].intValue)
            r["proj"] = [f(pr.monthly), f(pr.rate), "\(pr.years)", f(pr.end), f(pr.contributed)] + pr.grow.map(f)
            let hs = db.holdings, x = Invest.Ctx(base: db.profile?.currency), it = Invest.totals(hs, x)
            r["invest"] = [f(it.val), f(it.cost), f(it.pl), f(it.plp), "\(it.excluded)", it.mixed ? "1" : "0"] + it.excludedCodes
            r["holdings"] = hs.map { h -> [String] in
                let k = Portfolio.calc(h), cu = Invest.currency(for: h, fund: nil, quote: nil)
                return [h.id, h.key, f(h.qty), f(k.val), f(k.cost), f(k.pl), f(k.plp), Portfolio.buyDate(h) ?? "-", Portfolio.confirmed(h) ? "1" : "0", Portfolio.daysHeld(h, today: today).map(String.init) ?? "-", Portfolio.heldLabel(Portfolio.daysHeld(h, today: today)), Portfolio.cagr(h, today: today).map(f) ?? "-", cu.code, cu.guessed ? "1" : "0", Invest.money(k.val, cu)]
            }
            r["delHold"] = Self.obj(try db.deletingHoldings(ids: hs.prefix(1).map(\.id)).db)
            r["rmWatch"] = Self.obj(try db.removingWatch(ids: db.watchlist.map(\.id)).db)
            r["saveWatch"] = (try db.savingWatch(symbol: " nvda ", name: "New", note: "n", now: Date(timeIntervalSince1970: 0))).map { Self.obj($0.db) } ?? "nil"
            r["subOv"] = Self.obj(try db.settingSubOverride("billa", nil))
            r["extra"] = Self.obj(try db.settingSavingsExtra(1234.567))
            r["delUp"] = Self.obj(try db.deletingUpcoming(id: "u0"))
            for rg in HistoryCharts.Range.allCases {
                let sp = HistoryCharts.spending(rg, transactions: db.transactions, today: today)
                r["spend_\(rg.rawValue)"] = sp.buckets.map { [$0.short, $0.label, $0.start, $0.end, "\($0.total)"] }
            }
            if let cy = HistoryCharts.cycles(db: db, today: today) {
                r["cols"] = cy.columns.map { ["\($0.offset)", $0.label, f($0.spent), "\($0.income)", "\($0.outflow)", f($0.saved), $0.hasData ? "1" : "0"] }
                r["cmp"] = cy.comparison.keys.map { k in k + "=" + (cy.comparison.series[k] ?? []).map(String.init).joined(separator: ",") }
                r["verdict"] = cy.comparison.verdict.map { $0.sentence(currency: "€") } ?? "-"
                r["kept"] = [cy.kept ? "1" : "0", cy.verdict(currency: "€") ?? "-"]
            }
            let ms = MerchantSpend.months(transactions: db.transactions, incomes: db.incomes, today: today)
            r["months"] = ms.map(\.start)
            let pd = HistoryCharts.period(ms[min(1, ms.count - 1)], transactions: db.transactions, incomes: db.incomes)
            let gs = MerchantSpend.groups(pd)
            let link = Set(db.transactions.prefix(2).map { Corrections.key($0.merchant) } + db.incomes.prefix(1).map { Corrections.key($0.label) })
            let lp = db.debtLinkPreview(keys: link); r["linkPreview"] = ["\(lp.count)", f(lp.total)]
            if let d = db.debts.first {
                let r0 = try db.linkingSenders(link, to: d.id)
                r["linked"] = [["\(r0.consumed)"]]; r["linkedStore"] = Self.obj(r0.db); r["unlinked"] = Self.obj(try r0.db.unlinkingSender(link.min() ?? "", from: d.id))
            }
            r["tree"] = [0.0, 0.5, 1.0, 2.0, -1.0, 0.0625, h.h].map { "\(Savings.leavesShown($0))" }
            r["catNext"] = [CustomCategories.nextColor(db)] + CustomCategories.dedupe(db).map { $0.key + "=" + $0.color }
            r["groups"] = gs.map { [$0.key, $0.label, f($0.spent), f($0.received), "\($0.count)"] }
            r["gorder"] = MerchantSpend.spending(gs).map(\.key) + ["|"] + MerchantSpend.income(gs).map(\.key)
            r["ident"] = db.transactions.map { let i = MerchantSpend.identity($0.merchant); return i.key + "/" + i.label }
            out.append(r)
        }
        try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]).write(to: URL(fileURLWithPath: env["JADE_MODULES_OUT"]!))
    }
}
