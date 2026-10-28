import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

/// Names never reach a model (Flow 05, native 2026-10-29). Every AI call is built from the real
/// text, then passes through one `Mask` made for THAT request: each person becomes `[You]` or
/// `[Person n]` (numbered by first appearance), identifiers become `[IBAN]` `[CARD]` `[EMAIL]`
/// `[PHONE]` `[ADDRESS]`, and the reply is mapped back (`unmask`) before anything is shown,
/// stored or executed. The map lives in this object, in memory, for one request: never stored,
/// logged or sent. Amounts, dates, merchant names and category keys still leave.
///
/// Who is a person: the user's name; every debt counterparty; senders filed as paid back, debt
/// or a transfer from a named person; and names Apple's on-device tagger finds in free text.
/// A known merchant (rule, crowd cache, classifier keyword, category label) is NEVER masked.
public struct Mask: @unchecked Sendable {
    private final class State: @unchecked Sendable {
        struct Entity { var canonical: String; var isYou: Bool; var number = 0 }
        let lock = NSLock()
        var entities: [Entity] = [], byAlias: [String: Int] = [:], regex: NSRegularExpression?
        var next = 0, byNumber: [Int: Int] = [:]
    }
    private let st = State()
    private let known: Set<String>

    static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines) }

    /// `extra`: the request's free text, in the order the model reads it — scanned for personal names
    /// (and numbered by it). The user's fixed-cost labels are scanned too ("Rent to Hans Müller").
    public init(db: JadeDB?, extra: [String] = []) {
        var k = Set<String>()
        for (key, words) in Classifier.keywordMap { k.insert(Self.fold(key)); for w in words { k.insert(Self.fold(w)) } }
        for key in Categories.builtIn + [Categories.fixedCostsKey] { k.insert(Self.fold(key)); k.insert(Self.fold(Categories.label(key))) }
        if let db {
            for c in db.customCategories { k.insert(Self.fold(c.key)); k.insert(Self.fold(c.label)) }
            for key in (db.profile?.merchantRules ?? [:]).keys { k.insert(Self.fold(key)) }
            for key in db.crowdEntries.keys { k.insert(Self.fold(key)) }
        }
        known = k

        var free = extra
        var you: [String] = [], others: [(label: String, tokens: Bool)] = []
        if let db {
            if let n = db.holderName { you.append(n) }
            for d in db.debts {
                others.append((d.label, Self.nameShaped(d.label)))
                for key in d.linkedKeys ?? [] { others.append((key, Self.nameShaped(key))) }
            }
            for e in db.incomes {
                guard let l = e.label else { continue }
                if e.kind == "debt" { others.append((l, Self.nameShaped(l))) }
                else if e.kind == "transfer", Self.nameShaped(l) { others.append((l, true)) }
            }
            for t in db.transactions where t.kind == "repaid" { others.append((t.merchant, Self.nameShaped(t.merchant))) }
            free += (db.profile.map(Budget.init)?.fixedExpenses ?? []).map(\.label)
        }
        var ent = st.entities, alias = st.byAlias
        func add(_ spelling: String, to e: Int) {
            let s = spelling.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let f = Self.fold(s)
            guard f.count >= 2, f.rangeOfCharacter(from: .decimalDigits) == nil, !k.contains(f), alias[s.lowercased()] == nil else { return }
            alias[s.lowercased()] = e
        }
        func entity(_ canonical: String, you: Bool) -> Int? {
            let c = canonical.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard Self.fold(c).count >= 2, !k.contains(Self.fold(c)) else { return nil }
            if let i = alias[c.lowercased()] { return i }
            ent.append(State.Entity(canonical: c, isYou: you)); return ent.count - 1
        }
        if !you.isEmpty { ent.append(State.Entity(canonical: you[0], isYou: true)) }
        for n in you {
            let parts = n.split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
            add(n, to: 0)
            if parts.count > 1 { add(parts.reversed().joined(separator: " "), to: 0) }
            for p in parts where p.count >= 3 { add(p, to: 0) }
        }
        for o in others {
            guard let i = entity(o.label, you: false) else { continue }
            add(o.label, to: i)
            if o.tokens { for p in o.label.split(whereSeparator: \.isWhitespace) where p.count >= 3 { add(String(p), to: i) } }
        }
        #if canImport(NaturalLanguage)
        for s in free {
            for hit in Self.taggedNames(s) {
                let f = Self.fold(hit)
                if let i = alias[hit.lowercased()] { _ = i; continue }
                guard !k.contains(f), f.count >= 2, let i = entity(hit, you: false) else { continue }
                add(hit, to: i)
            }
        }
        #endif
        st.entities = ent; st.byAlias = alias
        let keys = alias.keys.sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
        if !keys.isEmpty {
            let alt = keys.map { NSRegularExpression.escapedPattern(for: $0).replacingOccurrences(of: "\\ ", with: #"\s+"#).replacingOccurrences(of: " ", with: #"\s+"#) }.joined(separator: "|")
            st.regex = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_])(?:"# + alt + #")(?![\p{L}\p{N}_])"#, options: [.caseInsensitive])
        }
        for s in extra { _ = mask(s) }   // numbers follow the order the model reads the text
    }

    /// Two or three alphabetic words: a person's name rather than a shop or a note.
    static func nameShaped(_ s: String) -> Bool {
        let w = s.split(whereSeparator: \.isWhitespace)
        return (2...3).contains(w.count) && w.allSatisfy { $0.count >= 2 && $0.allSatisfy { $0.isLetter || $0 == "-" || $0 == "'" || $0 == "." } }
    }

    /// Personal names Apple's on-device tagger finds in `text`. Empty where the framework is missing.
    public static func taggedNames(_ text: String) -> [String] {
        #if canImport(NaturalLanguage)
        guard !text.isEmpty else { return [] }
        let t = NLTagger(tagSchemes: [.nameType]); t.string = text
        var out: [String] = []
        t.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, r in
            if tag == .personalName { out.append(String(text[r])) }
            return true
        }
        return out
        #else
        return []
        #endif
    }

    // MARK: one-way identifiers (the patterns of `StatementImport.redact` / `ReceiptItems.maskedCard`)

    static func scrub(_ text: String) -> String {
        typealias S = StatementImport
        var s = S.replace(text, #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#) { _ in "[EMAIL]" }
        s = S.replace(s, #"\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{3,4}){2,8}(?:\s?[A-Z0-9]{1,2})?\b"#) { _ in "[IBAN]" }
        s = S.replace(s, #"\b[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}\b"#) { m in m[0].contains(where: \.isNumber) ? "[CARD]" : nil }
        s = ReceiptItems.maskedCard.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "[CARD]")
        s = S.replace(s, #"(^|[^\d])(?:\+|00)\d{1,3}[ \-/().]{0,2}(?:\d[ \-/().]{0,2}){7,13}\d(?!\d)(?![.,]\d)"#) { m in m[1] + "[PHONE]" }
        s = S.replace(s, #"\b[\p{L}][\p{L}.\-]*(?:straße|strasse|str\.|gasse|weg|platz|allee|ufer)\s*\d{1,4}[a-z]?(?:[/-]\d{1,4})?(?![\p{L}\p{N}])"#, [.caseInsensitive]) { _ in "[ADDRESS]" }
        s = S.replace(s, #"\b\d{1,5}[a-z]?\s+(?:\p{L}+\s+){1,3}(?:street|st|road|rd|avenue|ave|lane|ln|drive|dr|boulevard|blvd)\b\.?"#, [.caseInsensitive]) { _ in "[ADDRESS]" }
        return s
    }

    // MARK: text

    /// What may leave the phone: identifiers gone, every known person a placeholder.
    public func mask(_ s: String) -> String {
        let t = Self.scrub(s)
        st.lock.lock(); defer { st.lock.unlock() }
        guard let re = st.regex else { return t }
        let ns = t as NSString
        var out = "", last = 0
        for m in re.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let spelling = ns.substring(with: m.range).split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
            if let e = st.byAlias[spelling] {
                if st.entities[e].isYou { out += "[You]" }
                else {
                    if st.entities[e].number == 0 { st.next += 1; st.entities[e].number = st.next; st.byNumber[st.next] = e }
                    out += "[Person \(st.entities[e].number)]"
                }
            } else { out += ns.substring(with: m.range) }
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    /// Placeholder → the name as the phone stores it. An unknown placeholder is left as written.
    public func unmask(_ s: String) -> String {
        guard s.contains("[") else { return s }
        st.lock.lock(); defer { st.lock.unlock() }
        return StatementImport.replace(s, #"\[(?:(You)|Person (\d+))\]"#, [.caseInsensitive]) { m in
            if !m[1].isEmpty { return st.entities.first(where: \.isYou)?.canonical }
            return Int(m[2]).flatMap { st.byNumber[$0] }.map { st.entities[$0].canonical }
        }
    }

    // MARK: JSON trees (only String values change; keys and numbers never do)

    public func mask(json v: Any) -> Any { walk(v, mask) }
    public func unmask(json v: Any) -> Any { walk(v, unmask) }
    private func walk(_ v: Any, _ f: (String) -> String) -> Any {
        switch v {
        case let s as String: return f(s)
        case let d as [String: Any]: return Dictionary(uniqueKeysWithValues: d.keys.sorted().map { ($0, walk(d[$0]!, f)) })
        case let a as [Any]: return a.map { walk($0, f) }
        default: return v
        }
    }

    /// A reply body with every string mapped back; anything that is not JSON, or has no placeholder, is untouched.
    public func unmask(data: Data) -> Data {
        guard let s = String(data: data, encoding: .utf8), s.lowercased().contains("[you]") || s.lowercased().contains("[person"),
              let o = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let out = try? JSONSerialization.data(withJSONObject: unmask(json: o), options: [.fragmentsAllowed]) else { return data }
        return out
    }
}

extension CloudClient {
    /// `invoke` through the privacy layer: the body leaves masked, the reply comes back unmasked.
    public func invoke(_ function: String, body: [String: Any], masking m: Mask) async throws -> Data {
        let masked = (m.mask(json: body) as? [String: Any]) ?? body
        return m.unmask(data: try await invoke(function, body: masked))
    }
}
