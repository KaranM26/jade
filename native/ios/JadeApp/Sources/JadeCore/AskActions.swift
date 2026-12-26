import Foundation

// ══════════════════════════════════════════════════════════════════════
// Flow 05 §4–5 · what Jade is allowed to change, and how it is undone.
//
// The model ends a reply with ONE fenced ```json block; `runAIActions()` in
// web/app.html executes it. This ports the three actions that write the
// profile (update_profile, set_charts_include_fixed, set_salary_timing) with
// the web's guardrails field for field. The six others touch tables the
// native store does not model yet; they are named, not silently dropped, so
// the transcript never claims a change that did not happen.
//
// Every applied change is snapshotted before→after into the store's `ai_log`
// table: that row is both the Undo and the Log tab's "Changes" list.
// ══════════════════════════════════════════════════════════════════════

/// Just enough JSON to hold a profile field's value on both sides of a change.
public enum JSONValue: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), null
    case array([JSONValue]), object([String: JSONValue])

    public init(any: Any?) {
        switch any {
        case nil, is NSNull: self = .null
        case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): self = .bool(n.boolValue)
        case let n as NSNumber: self = .number(n.doubleValue)
        case let s as String: self = .string(s)
        case let a as [Any]: self = .array(a.map { JSONValue(any: $0) })
        case let o as [String: Any]: self = .object(o.mapValues { JSONValue(any: $0) })
        default: self = .null
        }
    }

    /// The `JSONSerialization` shape, for writing back into the raw store.
    public var any: Any {
        switch self {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b
        case .null: return NSNull()
        case .array(let a): return a.map(\.any)
        case .object(let o): return o.mapValues(\.any)
        }
    }

    public init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    public func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    /// `+v` in JS, for the guardrails: a number, or a fully numeric string.
    var jsNumber: Double? {
        switch self {
        case .number(let n): return n.isFinite ? n : nil
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? 0 : Double(t).flatMap { $0.isFinite ? $0 : nil }
        case .bool(let b): return b ? 1 : 0
        case .null: return 0
        default: return nil
        }
    }

    /// `parseFloat(v)`: the leading numeric prefix of a string, or NaN → nil.
    var parseFloat: Double? {
        switch self {
        case .number(let n): return n.isFinite ? n : nil
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            guard let r = t.range(of: #"^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?"#, options: .regularExpression) else { return nil }
            return Double(t[r])
        default: return nil
        }
    }

    var stringValue: String? { if case .string(let s) = self { return s } else { return nil } }
}

/// One Smart Shop item as the model asked for it, after the guardrails.
public struct PantryDraft: Equatable, Sendable {
    public let emoji: String, name: String
    public let price: Double
    public let freqDays: Int
}

/// One holding as the model asked for it, after the guardrails.
public struct HoldingDraft: Equatable, Sendable {
    public let symbol, name: String
    public let qty, buyPrice, currentPrice: Double
}

/// One watchlist entry as the model asked for it, after the guardrails.
public struct WatchDraft: Equatable, Sendable {
    public let symbol, name, note: String
}

/// One field Jade changed, as it was and as it became.
public struct FieldChange: Codable, Equatable, Sendable {
    public let field: String
    public let before: JSONValue
    public let after: JSONValue
}

/// A row of the store's `ai_log` table.
public struct AILogEntry: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let createdAt: String
    public let question: String
    public let changes: [FieldChange]
    public var status: String          // "applied" | "reverted"

    enum CodingKeys: String, CodingKey {
        case id, question, changes, status
        case createdAt = "created_at"
    }
}

public enum AIAction: Equatable, Sendable {
    case updateProfile(fields: [String: JSONValue], noted: [String])
    case chartsIncludeFixed(Bool)
    case salaryTiming(String?)
    /// Action 5: every row from one merchant into one category (validated at apply time).
    case recategorize(merchant: String, category: String)
    /// Action 10 (D-founder-19): what one sender's money in is — income, an own transfer, a refund…
    case creditKind(sender: String, kind: CreditKind)
    /// Action 2: a module switched on (a profile field, so it undoes like one).
    case enableModule(String)
    /// Action 4: merchants taken off the Subscriptions list (the names as the model sent them).
    case cleanSubscriptions([String])
    /// Action 1: groceries onto the Smart Shop list (already clamped).
    case addPantry([PantryDraft])
    /// Action 3: holdings onto the Portfolio tab (already clamped).
    case addHoldings([HoldingDraft])
    /// Action 6: instruments onto the Watchlist tab (already clamped).
    case addWatchlist([WatchDraft])
    /// A real web action this build cannot run yet. Named in the thread.
    case notYetOnPhone(String)

    static let webOnly: Set<String> = []

    /// `runAIActions()`'s front half: the first ```json block, parsed and
    /// clamped. nil means "nothing to do" — no block, bad JSON, an unknown
    /// action, or an update with no valid field. The web ignores those
    /// silently and so does this (Flow 05 §9).
    public static func parse(_ raw: String, currency cur: String, code: String? = nil) -> AIAction? {
        guard let r = raw.range(of: #"```json\s*([\s\S]*?)```"#, options: .regularExpression) else { return nil }
        let block = String(raw[r]).replacingOccurrences(of: #"^```json\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "```", with: "")
        guard let obj = try? JSONSerialization.jsonObject(with: Data(block.utf8)) as? [String: Any] else { return nil }
        let a = obj.mapValues { JSONValue(any: $0) }
        guard case .string(let name)? = a["action"] else { return nil }

        switch name {
        case "set_salary_timing":
            return .salaryTiming(a["timing"]?.stringValue == "month_end" ? "month_end" : nil)
        case "recategorize_merchant":
            // the web's `a.merchant&&a.category`: both present and non-empty
            let m = jsString(a["merchant"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let c = jsString(a["category"]).trimmingCharacters(in: .whitespacesAndNewlines)
            return m.isEmpty || c.isEmpty ? nil : .recategorize(merchant: String(m.prefix(80)), category: String(c.prefix(40)))
        case "set_credit_kind":
            let m = jsString(a["sender"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let raw = jsString(a["kind"]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let k: CreditKind? = ["income": .income, "transfer": .transfer, "refund": .refund, "reimbursement": .repaid,
                                  "repaid": .repaid, "paid_back": .repaid, "debt": .debt, "loan": .debt][raw]
            guard !m.isEmpty, let k else { return nil }
            return .creditKind(sender: String(m.prefix(80)), kind: k)
        case "add_pantry_items":
            // the web's guardrails: 15 items, a name, an emoji or 🛒, price 0…500, every 1…120 days
            guard case .array(let list)? = a["items"] else { return nil }
            let items = list.prefix(15).compactMap { e -> PantryDraft? in
                guard case .object(let o) = e else { return nil }
                let name = String(decoding: Array(jsString(o["name"]).utf16.prefix(60)), as: UTF16.self)
                guard !name.isEmpty else { return nil }
                let em = o["emoji"]?.stringValue?.trimmingCharacters(in: .whitespaces) ?? ""
                let f = o["freq_days"]?.parseFloat ?? 0
                let freqRaw = f.isFinite ? Int(max(-1e9, min(1e9, f))) : 0   // Int(1e30) or Int(NaN) traps
                return PantryDraft(emoji: em.isEmpty ? "🛒" : String(em.prefix(1)), name: name,
                                   price: max(0, min(FX.threshold(500, currency: code), o["price"]?.parseFloat ?? 0)),
                                   freqDays: max(1, min(120, freqRaw == 0 ? 14 : freqRaw)))
            }
            return items.isEmpty ? nil : .addPantry(items)
        case "add_holdings":
            // the web's guardrails: 15 items, symbol upper-cased to 8, name to 60, prices ≥ 0, the
            // current price falling back to the buy price. The web clamps qty UP to 0.000001, so an
            // item with no quantity lands as a sliver of a share; here it is dropped instead.
            guard case .array(let list)? = a["items"] else { return nil }
            func cut(_ s: String, _ n: Int) -> String { String(decoding: Array(s.utf16.prefix(n)), as: UTF16.self) }
            let items = list.prefix(15).compactMap { e -> HoldingDraft? in
                guard case .object(let o) = e else { return nil }
                let sym = cut(jsString(o["symbol"]).uppercased(), 8), qty = o["qty"]?.parseFloat ?? 0
                // D-security-11: a model-written quantity or price is bounded (a hallucinated 1e30 must not land in the portfolio)
                guard !sym.isEmpty, qty > 0, qty <= Self.maxHoldingQty else { return nil }
                let buy = min(Self.maxHoldingPrice, o["buy_price"]?.parseFloat ?? 0), cur = min(Self.maxHoldingPrice, o["current_price"]?.parseFloat ?? 0)
                return HoldingDraft(symbol: sym, name: cut(jsString(o["name"]), 60), qty: qty, buyPrice: max(0, buy),
                                    currentPrice: max(0, cur != 0 ? cur : buy))
            }
            return items.isEmpty ? nil : .addHoldings(items)
        case "add_watchlist":
            // the web's guardrails: 10 items, symbol upper-cased (to 12 natively; the web cut to 8), name to 80, note to 300
            guard case .array(let list)? = a["items"] else { return nil }
            let items = list.prefix(10).compactMap { e -> WatchDraft? in
                guard case .object(let o) = e else { return nil }
                let sym = jsString(o["symbol"]).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                return sym.isEmpty ? nil : WatchDraft(symbol: sym, name: jsString(o["name"]), note: jsString(o["note"]))
            }
            return items.isEmpty ? nil : .addWatchlist(items)
        case "clean_subscriptions":
            // the web's `Array.isArray(a.exclude)`, first 20
            guard case .array(let list)? = a["exclude"] else { return nil }
            let names = list.prefix(20).map { jsString($0) }.filter { !Subscriptions.key($0).isEmpty }
            return names.isEmpty ? nil : .cleanSubscriptions(Array(names))
        case "enable_module":
            // the web's `if(!MODULES[a.module])return null`
            guard let m = a["module"]?.stringValue, Modules.info(m) != nil else { return nil }
            return .enableModule(m)
        case "set_charts_include_fixed":
            let on = a["enabled"] == .bool(true) || a["enabled"] == .string("true")
            return .chartsIncludeFixed(on)
        case "update_profile":
            var fields: [String: JSONValue] = [:]
            var noted: [String] = []
            func money(_ key: String, _ label: String) {
                guard let v = a[key], v != .null, let n = v.jsNumber, n >= 0, n < FX.threshold(100000, currency: code) else { return }
                let cents = (n * 100).rounded() / 100        // Math.round(+v*100)/100
                fields[key] = .number(cents)
                noted.append("\(label) \(cur)\(JSNumber.string(cents))")
            }
            money("income", "income")
            money("invest_goal", String(localized: "invest goal"))
            if case .array(let list)? = a["fixed_expenses"] {
                let fx: [(String, Double)] = list.prefix(20).compactMap { e in
                    guard case .object(let o) = e else { return nil }
                    let label = String(jsString(o["label"]).prefix(40)).trimmingCharacters(in: .whitespaces)
                    let amount = max(0, min(FX.threshold(50000, currency: code), o["amount"]?.parseFloat ?? 0))
                    return label.isEmpty ? nil : (label, amount)
                }
                // D-security-11: fixed_expenses REPLACES the whole list, so an empty or unusable list is never applied
                // (a prompt-injected or hallucinated one would wipe every fixed cost). Revisit once a confirm sheet exists.
                if !fx.isEmpty {
                    fields["fixed_expenses"] = .array(fx.map { .object(["label": .string($0.0), "amount": .number($0.1)]) })
                    let shown = fx.map { "\($0.0) \(cur)\(JSNumber.string($0.1))" }.joined(separator: ", ")
                    noted.append(String(localized: "fixed costs: \(shown)"))
                }
            }
            return fields.isEmpty ? nil : .updateProfile(fields: fields, noted: noted)
        default:
            return webOnly.contains(name) ? .notYetOnPhone(name) : nil
        }
    }

    /// Upper bounds for a model-written holding (D-security-11). Real positions sit far below both.
    static let maxHoldingQty = 1_000_000_000.0
    static let maxHoldingPrice = 10_000_000.0

    /// `String(e.label||'')` for the values a label can arrive as.
    static func jsString(_ v: JSONValue?) -> String {
        switch v {
        case .string(let s)?: return s
        case .number(let n)?: return n == 0 ? "" : JSNumber.string(n)
        case .bool(let b)?: return b ? "true" : ""
        default: return ""
        }
    }
}

/// Prose the user reads: `deDash`, then the action block removed.
public enum AskReply {
    public static func prose(_ text: String) -> String {
        deDash(text.trimmingCharacters(in: .whitespacesAndNewlines))
            .replacingOccurrences(of: #"```json[\s\S]*?```"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// `deDash(s)`: an em dash with its surrounding space becomes ", ".
    public static func deDash(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s*—\s*"#, with: ", ", options: .regularExpression)
    }
}

public enum AskActions {
    public struct Outcome: Sendable {
        public let db: JadeDB
        /// The log row written, when anything actually moved — the Undo handle.
        public let entry: AILogEntry?
        public let note: String
    }

    /// `runAIActions()`'s back half: one write to the store holding the change
    /// AND its `ai_log` row, so a change can never exist without its undo.
    public static func apply(_ action: AIAction, question: String, to db: JadeDB,
                             now: Date = Date(), today: CalendarDay = .today(), tier: String = Modules.phoneTier) throws -> Outcome {
        let fields: [String: JSONValue]
        switch action {
        case .notYetOnPhone:
            return Outcome(db: db, entry: nil, note: String(localized: "That change can only be made in the web app for now. Nothing was changed here."))
        case .salaryTiming(let t): fields = ["salary_timing": t.map(JSONValue.string) ?? .null]
        case .chartsIncludeFixed:
            // D-founder-24 (2026-12-14): every payment always counts, bills included; there is no switch any more
            return Outcome(db: db, entry: nil, note: String(localized: "Nothing to change: \(Brand.name) now always counts every payment, rent and bills included, and never subtracts your plan from what happened."))
        case .updateProfile(let f, _): fields = f
        case .recategorize(let merchant, let category):
            return try recategorize(merchant: merchant, category: category, question: question, db: db, now: now)
        case .creditKind(let sender, let kind):
            return try creditKind(sender: sender, kind: kind, question: question, db: db, now: now)
        case .cleanSubscriptions(let names):
            return try cleanSubscriptions(names, question: question, db: db, now: now, today: today)
        case .addPantry(let items):
            return try addPantry(items, question: question, db: db, now: now, today: today)
        case .addHoldings(let items):
            return try addHoldings(items, question: question, db: db, now: now, tier: tier)
        case .addWatchlist(let items):
            return try addWatchlist(items, question: question, db: db, now: now)
        case .enableModule(let m):
            let label = Modules.info(m)?.label ?? m
            if db.profile != nil, db.enabledModules.contains(m) { return Outcome(db: db, entry: nil, note: String(localized: "The \(label) tab is already on.")) }
            // the web enables Portfolio on Free too, where the tab is then hidden; say so instead
            if Modules.locked(m, tier: tier) { return Outcome(db: db, entry: nil, note: String(localized: "\(label) is part of Plus, which this phone does not have yet. Nothing was changed.")) }
            fields = Modules.field(Modules.toggled(db.enabledModules, m, on: true))
        }
        guard db.profile != nil else {
            return Outcome(db: db, entry: nil, note: String(localized: "There is no budget on this phone yet, so nothing was changed."))
        }
        // runAIActions() keeps the order the fields were set in (income,
        // invest goal, fixed costs); the revert note names the first one.
        let order = ["income", "invest_goal", "fixed_expenses"]
        let keys = order.filter { fields[$0] != nil } + fields.keys.filter { !order.contains($0) }.sorted()
        let before = db.profileValues(keys)
        let written = try db.settingProfileFields(fields)
        let after = written.profileValues(keys)
        // only fields that actually moved — a no-op write must not offer an undo
        let moved = keys.filter { before[$0] != after[$0] }
            .map { FieldChange(field: $0, before: before[$0] ?? .null, after: after[$0] ?? .null) }
        var entry: AILogEntry?
        var next = written
        if !moved.isEmpty {
            let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now),
                                 question: String(question.prefix(300)), changes: moved, status: "applied")
            next = try written.appendingAILog(row)
            entry = row
        }
        return Outcome(db: next, entry: entry, note: note(for: action, db: next, today: today))
    }

    /// The prefix that marks a merchant move in `ai_log` (its `before` is the snapshot).
    static let merchantField = "merchant_category:"

    /// Action 5. The category must be one of the user's keys. Grouped by `mKey`, the key
    /// every native correction uses (the web groups by `normalizeMerchant`, the Subscriptions
    /// key) — and, like a correction by hand, it also writes the rule, so the next import of
    /// that merchant lands right. The log row holds the merchant's previous rule and every
    /// row's previous category: Undo restores exactly those, in one write.
    static func recategorize(merchant: String, category: String, question: String, db: JadeDB, now: Date) throws -> Outcome {
        guard db.categoryKeys.contains(category) else {
            return Outcome(db: db, entry: nil, note: String(localized: "I tried to recategorize but \"\(category)\" is not a category."))
        }
        let key = Corrections.key(merchant)
        let snap = db.merchantSnapshot(key: key, label: merchant)
        let moving = snap.categories.filter { $0.value != category }
        guard !snap.categories.isEmpty else { return Outcome(db: db, entry: nil, note: String(localized: "No transactions found for \(merchant).")) }
        let written = try db.settingMerchantCategory(key: key, to: category)
        guard !moving.isEmpty || snap.prevRule != category else {
            return Outcome(db: written, entry: nil, note: String(localized: "\(merchant) is already in \(Categories.label(category))."))
        }
        let before: JSONValue = .object(["rule": snap.prevRule.map(JSONValue.string) ?? .null, "label": .string(merchant),
                                         "categories": .object(snap.categories.mapValues(JSONValue.string))])
        let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now), question: String(question.prefix(300)),
                             changes: [FieldChange(field: merchantField + key, before: before, after: .string(category))], status: "applied")
        let n = moving.count
        return Outcome(db: try written.appendingAILog(row), entry: row,
                       note: n == 1 ? String(localized: "✓ 1 payment from \(merchant) is now in \(Categories.label(category)). Future imports from it land there too.")
                                   : String(localized: "✓ \(n) payments from \(merchant) are now in \(Categories.label(category)). Future imports from it land there too."))
    }

    static let creditField = "credit_kind:"

    /// Action 10. Every row from the sender is re-filed and the sender's rule written, exactly as
    /// the user's own menu does; the log keeps each row's old kind and the old rule for Undo.
    /// Only money that already came in can be re-filed: a name the context never showed finds nothing.
    static func creditKind(sender: String, kind: CreditKind, question: String, db: JadeDB, now: Date) throws -> Outcome {
        let key = Corrections.key(sender)
        var kinds: [String: JSONValue] = [:]
        for e in db.incomes where e.debtLinked == nil && Corrections.key(e.label) == key { kinds[e.id] = e.kind.map(JSONValue.string) ?? .null }
        for t in db.transactions where t.amount < 0 && t.debtLinked == nil && t.receiptID == nil && Corrections.key(t.merchant) == key {
            kinds[t.id] = t.kind.map(JSONValue.string) ?? .null
        }
        guard !kinds.isEmpty else { return Outcome(db: db, entry: nil, note: String(localized: "No money in found from \(sender).")) }
        if kinds.values.allSatisfy({ $0.stringValue == kind.rawValue }) && db.creditRules[key] == kind.rawValue {
            return Outcome(db: db, entry: nil, note: String(localized: "\(sender) is already filed as \(kind.label)."))
        }
        let written = try db.settingCreditKind(ids: Set(kinds.keys), kind, remember: true).markingReviewed(["in|" + key])
        let before: JSONValue = .object(["label": .string(sender), "rule": db.creditRules[key].map(JSONValue.string) ?? .null, "kinds": .object(kinds)])
        let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now), question: String(question.prefix(300)),
                             changes: [FieldChange(field: creditField + key, before: before, after: .string(kind.rawValue))], status: "applied")
        let n = kinds.count
        let what = kind.isExcluded ? String(localized: "\(kind.label), not counted") : kind.label
        return Outcome(db: try written.appendingAILog(row), entry: row,
                       note: n == 1 ? String(localized: "✓ Filed 1 payment from \(sender) as \(what). Future ones land the same way.")
                                   : String(localized: "✓ Filed \(n) payments from \(sender) as \(what). Future ones land the same way."))
    }

    /// The field that marks Smart Shop items added by Jade (its `after` is their ids).
    static let pantryField = "pantry_items:added"

    /// Action 1. Each item starts as due today (last bought one cadence ago), as on the web,
    /// and the Smart Shop tab is switched on if it was off. One log row holds the new ids and
    /// the old module list, so Undo removes exactly those items and puts the tab back.
    static func addPantry(_ items: [PantryDraft], question: String, db: JadeDB, now: Date, today: CalendarDay) throws -> Outcome {
        guard db.profile != nil else { return Outcome(db: db, entry: nil, note: String(localized: "There is no budget on this phone yet, so nothing was changed.")) }
        var next = db, ids: [String] = []
        for i in items {
            let made = try next.addingPantryItem(emoji: i.emoji, name: i.name, price: i.price, freqDays: i.freqDays,
                                                 lastBought: CalendarDay(serial: today.serial - i.freqDays).iso)
            next = made.db; ids.append(made.id)
        }
        var changes = [FieldChange(field: pantryField, before: .null, after: .array(ids.map(JSONValue.string)))]
        var switched = ""
        if !db.enabledModules.contains("shop") {
            let before = db.profileValues(["enabled_modules"])["enabled_modules"] ?? .null
            next = try next.settingModule("shop", on: true)
            changes.append(FieldChange(field: "enabled_modules", before: before, after: next.profileValues(["enabled_modules"])["enabled_modules"] ?? .null))
            switched = String(localized: " I also switched on the Smart Shop tab for you.")
        }
        let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now), question: String(question.prefix(300)),
                             changes: changes, status: "applied")
        let group = Modules.topLevel(Modules.visible(next.enabledModules)).contains { if case .group(_, let p) = $0 { return p.contains("mod_shop") }; return false }
        let n = items.count
        return Outcome(db: try next.appendingAILog(row), entry: row,
                       note: (n == 1 ? String(localized: "✓ Added 1 item to your Smart Shop list: \(items.map(\.name).joined(separator: ", ")).")
                                   : String(localized: "✓ Added \(n) items to your Smart Shop list: \(items.map(\.name).joined(separator: ", ")).")) + switched + " " + (group ? String(localized: "Find it under Money.") : String(localized: "Find it in the tab bar.")))
    }

    /// The field that marks holdings added by Jade (its `after` is their ids).
    static let holdingsField = "holdings:added"

    /// Action 3. Portfolio is Plus: on Free nothing is written (the web adds rows to a tab it
    /// then hides). Rows carry no purchase date, so the tab shows when they were added. The tab
    /// is switched on if it was off; one log row holds the ids and the old module list for Undo.
    static func addHoldings(_ items: [HoldingDraft], question: String, db: JadeDB, now: Date, tier: String = Modules.phoneTier) throws -> Outcome {
        guard db.profile != nil else { return Outcome(db: db, entry: nil, note: String(localized: "There is no budget on this phone yet, so nothing was changed.")) }
        if Modules.locked("portfolio", tier: tier) {
            return Outcome(db: db, entry: nil, note: String(localized: "Portfolio is part of Plus, which this phone does not have yet. Nothing was changed."))
        }
        let made = try db.addingHoldings(items, now: now)
        var next = made.db
        var changes = [FieldChange(field: holdingsField, before: .null, after: .array(made.ids.map(JSONValue.string)))]
        var switched = ""
        if !db.enabledModules.contains("portfolio") {
            let before = db.profileValues(["enabled_modules"])["enabled_modules"] ?? .null
            next = try next.settingModule("portfolio", on: true)
            changes.append(FieldChange(field: "enabled_modules", before: before, after: next.profileValues(["enabled_modules"])["enabled_modules"] ?? .null))
            switched = String(localized: " I also switched on the Portfolio tab for you.")
        }
        let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now), question: String(question.prefix(300)),
                             changes: changes, status: "applied")
        let group = Modules.topLevel(Modules.visible(next.enabledModules, tier: tier)).contains { if case .group(_, let p) = $0 { return p.contains("mod_portfolio") }; return false }
        let n = items.count
        return Outcome(db: try next.appendingAILog(row), entry: row,
                       note: (n == 1 ? String(localized: "✓ Added 1 holding to your Portfolio tab: \(items.map(\.symbol).joined(separator: ", ")).")
                                   : String(localized: "✓ Added \(n) holdings to your Portfolio tab: \(items.map(\.symbol).joined(separator: ", ")).")) + switched + " " + (group ? String(localized: "Find it under Invest.") : String(localized: "Find it in the tab bar.")))
    }

    /// The field that marks a Watchlist add (its `before` maps each symbol that was already on
    /// the list to its old name and note; its `after` is the ids touched).
    static let watchField = "watchlist:added"

    /// Action 6. Each item is an upsert by symbol, as on the web; the tab is switched on if off.
    /// Undo removes what was new and gives an existing entry its old name and note back.
    static func addWatchlist(_ items: [WatchDraft], question: String, db: JadeDB, now: Date) throws -> Outcome {
        guard db.profile != nil else { return Outcome(db: db, entry: nil, note: String(localized: "There is no budget on this phone yet, so nothing was changed.")) }
        var next = db, ids: [String] = [], added: [String] = []
        var before: [String: JSONValue] = [:]
        for i in items {
            if let old = next.watchlist.first(where: { $0.key == String(i.symbol.uppercased().prefix(12)) }), before[old.id] == nil {
                before[old.id] = .object(["name": .string(old.name), "note": .string(old.note)])
            }
            guard let made = try next.savingWatch(symbol: i.symbol, name: i.name, note: i.note, now: now) else { continue }
            next = made.db
            if !ids.contains(made.id) { ids.append(made.id); added.append(String(i.symbol.prefix(12))) }
        }
        guard !ids.isEmpty else { return Outcome(db: db, entry: nil, note: String(localized: "Nothing was added.")) }
        var changes = [FieldChange(field: watchField, before: .object(before), after: .array(ids.map(JSONValue.string)))]
        if !db.enabledModules.contains("watchlist") {
            let b = db.profileValues(["enabled_modules"])["enabled_modules"] ?? .null
            next = try next.settingModule("watchlist", on: true)
            changes.append(FieldChange(field: "enabled_modules", before: b, after: next.profileValues(["enabled_modules"])["enabled_modules"] ?? .null))
        }
        let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now), question: String(question.prefix(300)),
                             changes: changes, status: "applied")
        return Outcome(db: try next.appendingAILog(row), entry: row, note: String(localized: "✓ Added to your Watchlist tab: \(added.joined(separator: ", "))."))
    }

    /// The field that marks a Subscriptions clean-up in `ai_log` (its `before` is each key's old status).
    static let subsField = "subscriptions:excluded"

    /// Action 4. Only merchants actually on the list are taken off, once each: the web also
    /// writes keys that match nothing and names them as removed. The log row keeps each key's
    /// previous override, so Undo puts the list back exactly (the web says "undo by asking me",
    /// and there is no action that can).
    static func cleanSubscriptions(_ names: [String], question: String, db: JadeDB, now: Date, today: CalendarDay) throws -> Outcome {
        let listed = Dictionary(Subscriptions.detect(db, today: today).map { ($0.key, $0.label) }, uniquingKeysWith: { a, _ in a })
        var keys: [String] = []
        for n in names { let k = Subscriptions.key(n); if listed[k] != nil, !keys.contains(k) { keys.append(k) } }
        guard !keys.isEmpty else {
            return Outcome(db: db, entry: nil, note: String(localized: "None of those are on your Subscriptions list, so nothing was changed."))
        }
        let prior = db.subscriptionOverrides
        var next = db
        for k in keys { next = try next.settingSubOverride(k, "excluded") }
        let before: JSONValue = .object(Dictionary(uniqueKeysWithValues: keys.map { k in
            (k, JSONValue.object(["status": prior[k].map(JSONValue.string) ?? .null, "label": .string(listed[k]!)])) }))
        let row = AILogEntry(id: UUID().uuidString.lowercased(), createdAt: JadeDB.isoNow(now), question: String(question.prefix(300)),
                             changes: [FieldChange(field: subsField, before: before, after: .array(keys.map(JSONValue.string)))], status: "applied")
        return Outcome(db: try next.appendingAILog(row), entry: row,
                       note: String(localized: "✓ Removed from subscriptions: \(keys.map { listed[$0]! }.joined(separator: ", ")). Undo puts them back."))
    }

    /// Restores every `before` of an applied entry and marks it reverted —
    /// one write, so the store never holds a reverted value with an
    /// "applied" log row or the reverse.
    public static func revert(entryID: String, in db: JadeDB) throws -> (db: JadeDB, note: String) {
        guard let entry = db.aiLog.first(where: { $0.id == entryID }), entry.status == "applied" else {
            throw StoreWriteError.rowNotFound(entryID)
        }
        if let c = entry.changes.first, c.field == pantryField, case .array(let ids) = c.after {
            var next = db
            for case .string(let id) in ids { next = (try? next.deletingPantryItem(id: id)) ?? next }   // already removed by hand: fine
            var fields: [String: JSONValue] = [:]
            for f in entry.changes.dropFirst() { fields[f.field] = f.before }
            if !fields.isEmpty { next = try next.settingProfileFields(fields) }
            return (try next.settingAILogStatus(id: entryID, to: "reverted"), String(localized: "Reverted. Those items are off your Smart Shop list."))
        }
        if let c = entry.changes.first, c.field == watchField, case .array(let ids) = c.after, case .object(let before) = c.before {
            let fresh = ids.compactMap(\.stringValue).filter { before[$0] == nil }
            var next = try db.removingWatch(ids: fresh).db
            for (id, v) in before {
                guard case .object(let o) = v else { continue }
                next = try JadeDB(plaintext: StoreWrite.apply(to: next.plaintext) { root in
                    var t = JadeDB.table(root, "watchlist")
                    if let i = t.firstIndex(where: { $0["id"] as? String == id }) {
                        t[i]["name"] = o["name"]?.stringValue ?? ""; t[i]["note"] = o["note"]?.stringValue ?? ""
                    }
                    root["watchlist"] = t
                })
            }
            var fields: [String: JSONValue] = [:]
            for f in entry.changes.dropFirst() { fields[f.field] = f.before }
            if !fields.isEmpty { next = try next.settingProfileFields(fields) }
            return (try next.settingAILogStatus(id: entryID, to: "reverted"), String(localized: "Reverted. Your Watchlist is as it was."))
        }
        if let c = entry.changes.first, c.field == holdingsField, case .array(let ids) = c.after {
            // already deleted by hand: those ids simply match nothing
            var next = try db.deletingHoldings(ids: ids.compactMap(\.stringValue)).db
            var fields: [String: JSONValue] = [:]
            for f in entry.changes.dropFirst() { fields[f.field] = f.before }
            if !fields.isEmpty { next = try next.settingProfileFields(fields) }
            return (try next.settingAILogStatus(id: entryID, to: "reverted"), String(localized: "Reverted. Those holdings are off your Portfolio tab."))
        }
        if let c = entry.changes.first, c.field == subsField, case .object(let b) = c.before {
            var next = db
            for (k, v) in b.sorted(by: { $0.key < $1.key }) {
                guard case .object(let o) = v else { continue }
                next = try next.settingSubOverride(k, o["status"]?.stringValue)
            }
            return (try next.settingAILogStatus(id: entryID, to: "reverted"), String(localized: "Reverted. They are back on your Subscriptions list."))
        }
        // money in re-filed: each row back to its old kind (undecided where it had none), and the old rule
        if let c = entry.changes.first, c.field.hasPrefix(creditField), case .object(let b) = c.before {
            let key = String(c.field.dropFirst(creditField.count))
            var next = db, undecided = Set<String>()
            if case .object(let o)? = b["kinds"] {
                var byKind: [String: Set<String>] = [:]
                for (id, v) in o { if let k = v.stringValue { byKind[k, default: []].insert(id) } else { undecided.insert(id) } }
                for (k, ids) in byKind.sorted(by: { $0.key < $1.key }) { if let ck = CreditKind(rawValue: k) { next = try next.settingCreditKind(ids: ids, ck) } }
                if !undecided.isEmpty { next = try next.settingCreditKind(ids: undecided, .income).undecidingCredits(undecided) }
            }
            next = try next.settingCreditRule(key, b["rule"]?.stringValue)
            let label = b["label"]?.stringValue ?? key
            return (try next.settingAILogStatus(id: entryID, to: "reverted"), String(localized: "Reverted. \(label) is back where it was."))
        }
        // a merchant move restores its rows and rule; anything else is profile fields
        if let c = entry.changes.first, c.field.hasPrefix(merchantField), case .object(let b) = c.before {
            let key = String(c.field.dropFirst(merchantField.count))
            var cats: [String: String] = [:]
            if case .object(let o)? = b["categories"] { for (id, v) in o { if case .string(let s) = v { cats[id] = s } } }
            let label = b["label"]?.stringValue ?? key
            let snap = Corrections.Snapshot(key: key, label: label, prevRule: b["rule"]?.stringValue, categories: cats)
            let restored = try db.restoring(snap).settingAILogStatus(id: entryID, to: "reverted")
            return (restored, String(localized: "Reverted. \(label) is back where it was."))
        }
        var fields: [String: JSONValue] = [:]
        for c in entry.changes { fields[c.field] = c.before }
        let restored = try db.settingProfileFields(fields).settingAILogStatus(id: entryID, to: "reverted")
        let cur = AskContext.currencySymbol(db.profile?.currency)
        let first = entry.changes[0]
        return (restored, String(localized: "Reverted. \(fieldLabel(first.field, cur: cur)) is back to \(format(first.before, field: first.field, cur: cur))."))
    }

    // MARK: - The confirmation copy, ported from runAIActions()

    static func note(for action: AIAction, db: JadeDB, today: CalendarDay) -> String {
        let p = db.profile!
        let b = Budget(profile: p)
        let cur = AskContext.currencySymbol(p.currency)
        switch action {
        case .salaryTiming(let t):
            guard t != nil else { return String(localized: "✓ Salary timing reset: income is expected any time in the cycle.") }
            let due = AskContext.lastWorkingDay(year: today.year, month: today.month)
            return String(localized: "✓ Noted: your salary lands on the last working day of the month. The overview won’t flag low income before it’s due (this month: \(DayText.dm(due))).")
        case .chartsIncludeFixed(let on):
            return on
                ? String(localized: "✓ Charts now include your fixed costs (\(cur)\(Money.num(b.fixed, 0))/mo) in cycle totals. The budget bar compares against income minus invest goal (\(cur)\(Money.num(b.viewBudget, 0))). You can flip this back by asking me.")
                : String(localized: "✓ Charts are back to discretionary spending only; fixed costs are tracked separately again.")
        case .updateProfile(_, let noted):
            return String(localized: "✓ Updated your profile: \(noted.joined(separator: "; ")). New discretionary budget: \(cur)\(Money.num(b.ccBudget, 2))/cycle.")
        case .enableModule(let m):
            let label = Modules.info(m)?.label ?? m
            // the web says "in the top bar"; here it is the tab bar, or a group in it
            let group = Modules.topLevel(Modules.visible(db.enabledModules)).compactMap { n -> String? in
                if case .group(let g, let present) = n, present.contains("mod_" + m) { return g.label }; return nil
            }.first
            return (group.map { String(localized: "✓ \(label) tab enabled. Find it under \($0).") } ?? String(localized: "✓ \(label) tab enabled. Find it in the tab bar."))
        case .notYetOnPhone, .recategorize, .creditKind, .cleanSubscriptions, .addPantry, .addHoldings, .addWatchlist:
            return ""
        }
    }

    /// `chat.action.diff`: "{field}: {before} → {after}", one line per field.
    public static func diffLine(_ c: FieldChange, cur: String) -> String {
        if c.field == pantryField, case .array(let ids) = c.after {
            return ids.count == 1 ? String(localized: "Smart Shop: 1 item added") : String(localized: "Smart Shop: \(ids.count) items added")
        }
        if c.field == watchField, case .array(let ids) = c.after {
            return String(localized: "Watchlist: \(ids.count) added or updated")
        }
        if c.field == holdingsField, case .array(let ids) = c.after {
            return "Portfolio: \(ids.count) holding\(ids.count == 1 ? "" : "s") added"
        }
        if c.field == subsField, case .object(let b) = c.before {
            let labels = b.values.compactMap { v -> String? in if case .object(let o) = v { return o["label"]?.stringValue }; return nil }.sorted()
            return "Subscriptions: removed \(labels.joined(separator: ", "))"
        }
        if c.field.hasPrefix(creditField), case .object(let b) = c.before {
            let label = b["label"]?.stringValue ?? String(c.field.dropFirst(creditField.count))
            return "\(label): → \(CreditKind(rawValue: c.after.stringValue ?? "")?.label ?? "")"
        }
        if c.field.hasPrefix(merchantField), case .object(let b) = c.before {
            let label = b["label"]?.stringValue ?? String(c.field.dropFirst(merchantField.count))
            var from = Set<String>()
            if case .object(let o)? = b["categories"] { for v in o.values { if let s = v.stringValue { from.insert(s) } } }
            return "\(label): \(from.sorted().map(Categories.label).joined(separator: ", ")) → \(Categories.label(c.after.stringValue ?? ""))"
        }
        return "\(fieldLabel(c.field, cur: cur)): \(format(c.before, field: c.field, cur: cur)) → \(format(c.after, field: c.field, cur: cur))"
    }

    public static func fieldLabel(_ key: String, cur: String) -> String {
        let c = cur.trimmingCharacters(in: .whitespaces)
        switch key {
        case "income": return String(localized: "Monthly income (\(c))")
        case "invest_goal": return String(localized: "Investment goal (\(c)/month)")
        case "cycle_day": return String(localized: "Cycle starts on")
        case "fixed_expenses": return String(localized: "Fixed costs")
        case "charts_include_fixed": return String(localized: "Fixed costs in totals")
        case "salary_timing": return String(localized: "Salary timing")
        case "enabled_modules": return String(localized: "Modules")
        default: return key.replacingOccurrences(of: "_", with: " ")
        }
    }

    /// `aiFmt(v)`, except for lists: the web prints a fixed-cost list as
    /// "[object Object]"; this names each one.
    public static func format(_ v: JSONValue, field: String, cur: String) -> String {
        switch v {
        // Unset has a meaning for these two, so say it: "back to —" read as a glitch.
        case .null where field == "charts_include_fixed": return "off"
        case .null where field == "salary_timing": return String(localized: "any time in the cycle")
        case .null: return "—"
        case .string(let s) where s.isEmpty: return "—"
        case .string("month_end") where field == "salary_timing": return String(localized: "end of month")
        case .string(let s): return s
        case .bool(let b): return b ? "on" : "off"
        case .number(let n): return cur + Money.num(n, 0)
        case .array(let items) where field == "enabled_modules":
            let names = items.compactMap { $0.stringValue.map { Modules.info($0)?.label ?? $0 } }
            return names.isEmpty ? "none" : names.joined(separator: ", ")
        case .array(let items):
            let parts = items.compactMap { item -> String? in
                guard case .object(let o) = item, case .string(let l)? = o["label"] else { return nil }
                return "\(l) \(cur)\(JSNumber.string(o["amount"]?.jsNumber ?? 0))"
            }
            return parts.isEmpty ? "none" : parts.joined(separator: ", ")
        case .object: return "—"
        }
    }
}

// MARK: - The empty state (G7), all local, never a call

public struct AskEmptyState: Sendable, Equatable {
    public let opener: String
    public let questions: [String]
    /// Things that CHANGE the app. Each one leads to an action this build can
    /// run — unlike the web's two, which have no handler (see HANDOFF).
    public let tasks: [String]
    public let hasData: Bool

    public static func make(db: JadeDB, today: CalendarDay) -> AskEmptyState {
        guard let p = db.profile else {
            return AskEmptyState(opener: String(localized: "Nothing has landed yet this cycle, so there’s nothing to read into."),
                                 questions: [], tasks: [], hasData: false)
        }
        let cur = AskContext.currencySymbol(p.currency)
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let b = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds,
                             budget: b, categoryKeys: db.categoryKeys)
        let hasData = !db.transactions.isEmpty
        var opener = String(localized: "Nothing has landed yet this cycle, so there’s nothing to read into.")
        if hasData {
            // D-founder-28: everyday spending against the usual by now; without history, the hero's left over
            let d = CycleDays.of(bounds, isCurrent: true, today: today)
            let everyday = Categories.everydayRows(db.transactions, overrides: p.categoryGroups)
            // walk finding 2: after a statement that ends early, no pace claim here either
            let ended = DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: today)
            if let e = ended {
                opener = String(localized: "Your payments go up to \(DayText.short(e.iso)). Add newer ones to see your pace.")
            } else if let pc = Pace.card(everyday, days: d, curve: Pace.typicalCurve(everyday, rule: db.cycleRule, today: today), currency: p.currency) {
                let amt = cur + Money.num(abs((pc.diff + 0.5).rounded(.down)), 0)
                opener = pc.mood == .same ? String(localized: "Everyday spending is about as usual by now, with \(d.left) days left.")
                    : pc.mood == .fast ? String(localized: "Everyday spending is \(amt) above your usual by now, with \(d.left) days left.")
                    : String(localized: "Everyday spending is \(amt) below your usual by now, with \(d.left) days left.")
            } else {
                let l = Ledger.of(profile: p, transactions: db.transactions, income: db.incomes, bounds: bounds,
                                  previous: CycleBounds.offset(1, rule: db.cycleRule, today: today), categoryKeys: db.categoryKeys, share: b.share)
                let amt = cur + Money.num(abs(l.leftOver), 0)
                // walk finding 1: before the pay arrives, nothing is "more than came in"
                opener = l.inIsExpected ? BeforePay.sentence(moneyIn: l.moneyIn, out: l.out, daysLeft: d.left, currency: cur, asOf: nil)
                    : l.leftOver >= 0 ? String(localized: "\(amt) net this month, with \(d.left) days left.")
                                         : String(localized: "\(amt) more has gone out than came in, with \(d.left) days left.")
            }
        }
        let cats = AskContext.chartCategories(db: db, budget: b)
        let top = cats.enumerated()
            .compactMap { i, c -> (Int, String, Double)? in
                let v = t.byCategory[c.key] ?? 0
                return v > 0 ? (i, c.label, v) : nil
            }
            .sorted { $0.2 != $1.2 ? $0.2 > $1.2 : $0.0 < $1.0 }
            .first
        var qs: [String] = []
        if let top { qs.append(String(localized: "Why is \(top.1) so high this cycle?")) }
        qs.append(String(localized: "What’s still to leave my account this cycle?"))
        qs.append(String(localized: "Am I on track for the rest of this cycle?"))

        var tasks: [String] = []
        if p.salaryTiming != "month_end" { tasks.append(String(localized: "My salary arrives at the end of the month")) }
        tasks.append(String(localized: "Update my income or fixed costs"))
        return AskEmptyState(opener: opener, questions: Array(qs.prefix(3)), tasks: Array(tasks.prefix(2)), hasData: hasData)
    }
}

// MARK: - Store edits: raw profile fields and the ai_log table

extension JadeDB {
    /// The current values of named profile fields, straight from the raw row,
    /// so a field the app does not model still snapshots exactly.
    public func profileValues(_ keys: [String]) -> [String: JSONValue] {
        guard let object = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any],
              let row = Self.table(object, "profiles").first else { return [:] }
        var out: [String: JSONValue] = [:]
        for k in keys { out[k] = JSONValue(any: row[k]) }
        return out
    }

    /// Writes fields into the first profile row. `.null` writes JSON null —
    /// unlike `settingProfile`, which cannot clear a field.
    public func settingProfileFields(_ fields: [String: JSONValue]) throws -> JadeDB {
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "profiles")
            guard !table.isEmpty else { throw StoreWriteError.rowNotFound("profiles[0]") }
            for (k, v) in fields { table[0][k] = v.any }
            object["profiles"] = table
        }
        return try JadeDB(plaintext: edited)
    }

    public func appendingAILog(_ entry: AILogEntry) throws -> JadeDB {
        let row = try Self.asDict(entry)
        let edited = try StoreWrite.apply(to: plaintext) { object in
            object["ai_log"] = Self.table(object, "ai_log") + [row]
        }
        return try JadeDB(plaintext: edited)
    }

    public func settingAILogStatus(id: String, to status: String) throws -> JadeDB {
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "ai_log")
            guard let i = table.firstIndex(where: { ($0["id"] as? String) == id }) else { throw StoreWriteError.rowNotFound(id) }
            table[i]["status"] = status
            object["ai_log"] = table
        }
        return try JadeDB(plaintext: edited)
    }

    /// The Log tab's "Changes", newest first. Decoded on demand rather than in
    /// `init` so a malformed log can never stop the store from opening.
    public var aiLog: [AILogEntry] {
        struct Raw: Decodable { let ai_log: [Failable<AILogEntry>]? }
        let rows = (try? JSONDecoder().decode(Raw.self, from: plaintext))?.ai_log?.compactMap(\.value) ?? []
        return rows.reversed()
    }
}
