import Foundation
import JadeCore

#if DEBUG
/// Simulator-only: launched with `-JadeSeedDemo` on a device with no store,
/// write a small demo budget so the Overview, the Ask bar and Chats can be
/// looked at without importing a backup. Never compiled into a release build,
/// and never touches a store that already exists.
enum DebugSeed {
    /// Three earlier cycles with a steady pattern, so History has a "usual"
    /// to read the current cycle against.
    static func earlierCycles(_ today: CalendarDay) -> [NewTransaction] {
        (1...3).flatMap { back -> [NewTransaction] in
            var y = today.year, m = today.month - back
            while m < 1 { m += 12; y -= 1 }
            func d(_ day: Int) -> String { CalendarDay(year: y, month: m, day: day).iso }
            return [
                NewTransaction(date: d(2), merchant: "BILLA DANKT 1234", amount: 38, category: "groceries"),
                NewTransaction(date: d(4), merchant: "Cafe Central", amount: 52, category: "eating_out"),
                NewTransaction(date: d(5), merchant: "Spotify AB", amount: 10.99, category: "subscriptions"),
                NewTransaction(date: d(9), merchant: "Zara", amount: 30, category: "shopping"),
                NewTransaction(date: d(18), merchant: "HOFER DANKT", amount: 55, category: "groceries"),
            ]
        }
    }

    /// A salary on the 1st of this month and the three before: statements come in whole,
    /// credits included, so a demo without income would read every cycle as short.
    static func salaries(_ today: CalendarDay) -> [NewIncome] {
        (0...3).map { back in
            var y = today.year, m = today.month - back
            while m < 1 { m += 12; y -= 1 }
            return NewIncome(date: CalendarDay(year: y, month: m, day: 1).iso, label: "GEHALT ARBEITGEBER GMBH", amount: 2600)
        }
    }

    static func runIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-JadeSeedDemo"), !DeviceStore.hasStore else { return }
        do {
            let today = CalendarDay.today()
            func day(_ d: Int) -> String {
                CalendarDay(year: today.year, month: today.month, day: min(d, max(1, today.day))).iso
            }
            var db = try DeviceStore.createEmpty()
            db = try db.settingProfile(Profile(income: 2600, investGoal: 300, cycleDay: 1,
                fixedExpenses: [FixedExpense(label: "Rent", amount: 780), FixedExpense(label: "Gym", amount: 35)],
                country: "AT", currency: "EUR"))
            db = try db.inserting(transactions: [
                NewTransaction(date: day(2), merchant: "BILLA DANKT 1234", amount: 64.2, category: "groceries"),
                NewTransaction(date: day(3), merchant: "Cafe Central", amount: 38.5, category: "eating_out"),
                NewTransaction(date: day(5), merchant: "Spotify AB", amount: 10.99, category: "subscriptions"),
                NewTransaction(date: day(6), merchant: "HOFER DANKT", amount: 41.8, category: "groceries"),
                NewTransaction(date: day(8), merchant: "Zara", amount: 89.0, category: "shopping"),
                NewTransaction(date: day(9), merchant: "Pizza Mari", amount: 26.0, category: "eating_out"),
            ] + earlierCycles(today), incomes: salaries(today), userID: nil)
            if ProcessInfo.processInfo.arguments.contains("-JadeFXDemo") {
                // A7: rows as a bank in another currency sends them. Launch converts the USD and
                // INR ones; no rate covers XAF, so it stays and Review offers the button.
                db = try db.inserting(transactions: [
                    NewTransaction(date: day(7), merchant: "UBER *TRIP NEW YORK", amount: 12.5, category: "travel", source: "bank", currency: "USD"),
                    NewTransaction(date: day(7), merchant: "Taj Hotel Mumbai", amount: 32906, category: "other", source: "bank", currency: "INR"),
                    NewTransaction(date: day(8), merchant: "Marche Sandaga Dakar", amount: 3000, category: "other", source: "bank", currency: "XAF"),
                ], incomes: [], userID: nil)
            }
            // Two saved chats for the Chats tab: a question, and one that made a real
            // change through AskActions, so its ai_log row and undo are genuine.
            let q1 = "Why is eating out higher this cycle?"
            db = try db.savingChat(id: nil, created: nil, messages: [
                ChatMessage(role: "user", text: q1),
                ChatMessage(role: "ai", text: "Two visits so far, Cafe Central and Pizza Mari, €64.50 together. Your usual by this day is about €52, so you are €13 ahead of it."),
            ], now: Date().addingTimeInterval(-86_400))?.db ?? db
            let q2 = "Include my fixed costs in the charts"
            // ...then undone, so the demo's numbers stay the ones History was checked against.
            let out = try AskActions.apply(.chartsIncludeFixed(true), question: q2, to: db)
            var messages = [ChatMessage(role: "user", text: q2), ChatMessage(role: "ai", text: out.note, entryID: out.entry?.id)]
            db = out.db
            if let id = out.entry?.id {
                let (restored, note) = try AskActions.revert(entryID: id, in: db)
                db = restored
                messages.append(ChatMessage(role: "ai", text: note))
            }
            db = try db.savingChat(id: nil, created: nil, messages: messages)?.db ?? db
            try DeviceStore.save(db)
        } catch {
            print("DebugSeed failed: \(error)")
        }
    }
}
#endif
