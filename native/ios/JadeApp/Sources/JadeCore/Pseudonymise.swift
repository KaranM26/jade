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
/// or a transfer from a named person; money-in senders handed in as `senders` (unless a known
/// merchant, a company or a payment brand); names Apple's on-device tagger finds; and any
/// capitalised first name on a built-in list of ~400 common German/Austrian/Swiss (and a few
/// other) names. Protected, never masked: merchant-rule keys, crowd keys, classifier keywords,
/// category labels and the merchants of the user's own transactions not filed as a person —
/// checked on the whole phrase at each occurrence ("Hans im Glück" survives a debt called "Hans").
/// KNOWN LIMIT: a name that is in none of the user's data, is not on the list and that the
/// tagger misses can still pass; a lower-case lone first name is only caught if it is a known
/// person already.
public struct Mask: @unchecked Sendable {
    private final class State: @unchecked Sendable {
        struct Entity { var canonical: String; var isYou: Bool; var number = 0 }
        let lock = NSLock()
        var entities: [Entity] = [], byAlias: [String: Int] = [:], explicit = Set<String>()
        var regex: NSRegularExpression?, protect: NSRegularExpression?
        var next = 0, byNumber: [Int: Int] = [:]
    }
    private let st = State()

    static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines) }
    static func norm(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// Words that are never a person's name in a statement, a receipt or a bank line (folded).
    static let generic: Set<String> = Set("""
        miete zahlung uberweisung gehalt lohn rechnung konto karte kassier kassa bon summe iban bic lastschrift gutschrift dauerauftrag
        einzahlung behebung filiale bank sparkasse versicherung finanzamt rent payment transfer salary invoice account card total cash
        refund fee gebuhr entgelt kunde kundin bonus danke vielen herr frau mr mrs ms dr firma verwendungszweck ref nr datum uhrzeit
        mwst ust steuer tax euro eur sepa debit credit atm pos visa mastercard maestro zinsen erstattung pension beihilfe familienbeihilfe
        an von bei fur und der die das the and for from to pay paid owe owed did what how much with kontoinhaber ruckzahlung rate kredit
        darlehen strom gas internet handy telefon versand bestellung abo spende
        """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))
    static let brands: Set<String> = ["paypal", "klarna", "revolut", "n26", "wise", "stripe", "amazon", "apple", "google", "visa", "mastercard",
                                       "maestro", "bunq", "satispay", "twint", "sumup", "zettle", "shopify", "ebay", "airbnb", "booking", "uber", "bolt",
                                       "netflix", "spotify", "samsung", "microsoft", "lieferando", "wolt", "tesla"]
    static let companyMarkers: Set<String> = ["gmbh", "ag", "kg", "og", "eu", "se", "ltd", "inc", "llc", "gbr", "ev", "mbh", "bank", "versicherung",
                                              "finanzamt", "magistrat", "republik", "stadt", "gemeinde", "co", "sparkasse", "gesmbh", "plc", "sa", "bv", "nv"]
    static func words(_ s: String) -> [String] { s.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "&") }).map { fold(String($0)) } }
    static func isCompanyOrBrand(_ s: String) -> Bool {
        let w = words(s)
        return w.contains(where: { companyMarkers.contains($0) || brands.contains($0) }) || (!w.isEmpty && w.allSatisfy { generic.contains($0) })
    }

    static let firstNames: Set<String> = Set("""
        Aditya Adrian Agnes Ahmed Aisha Alexander Alexej Alfred Ali Alois Amanda Amit Ana Ananya Anastasia Andre
        Andrea Andreas Andrew Angela Angelika Anil Anita Anja Anna Anne Annemarie Annika Anthony Anton Antonia Antonio
        Arjun Armin Arno Arthur Astrid August Axel Ayse Barbara Beate Benedikt Benjamin Bernd Bernhard Bettina Birgit
        Brigitte Bruno Camille Carina Carla Carlos Carmen Caroline Charles Charlotte Chiara Chloe Christa Christian
        Christiane Christina Christine Christoph Christopher Claire Claudia Claus Clemens Cornelia Daniel Daniela
        David Deepak Denise Dennis Diana Dieter Dmitri Dominik Doris Dorothea Dragan Edith Eduard Elena Elias
        Elisabeth Elizabeth Elke Ella Emil Emilia Emily Emma Emre Erich Erik Erika Eszter Eva Evelyn Fabian Fatima
        Felix Ferdinand Florian Francesca Francesco Francois Franz Franziska Friedrich Fritz Gabor Gabriel Gabriele
        Georg Gerald Gerd Gerda Gerhard Gernot Gertrud Giovanni Gisela Giulia Giuseppe Goran Gottfried Gregor Gunther
        Gustav Hanna Hannah Hannes Hans Harald Hasan Heidi Heike Heinrich Heinz Helene Helga Helmut Henning Henrike
        Herbert Hermann Hildegard Horst Hubert Hugo Hussein Ibrahim Ilse Ines Ingo Ingrid Irene Iris Isabel Isabella
        Istvan Ivan Ivana Jakob Jakub James Jan Jana Jannik Jasmin Jasmina Javier Jean Jennifer Jens Jessica Joachim
        Jochen Johann Johanna Johannes John Jonas Jose Josef Joseph Joshua Juan Judith Julia Julian Juliane Jurgen
        Jutta Jürgen Karin Karina Karl Katarina Katharina Katherine Kathrin Katja Katrin Kerstin Kevin Klara Klaus
        Konrad Kornelia Kristina Kurt Larissa Lars Laszlo Laura Lauren Lea Lena Leo Leon Leonie Leopold Lisa Lorenz
        Lothar Lotte Louisa Luca Lucas Lucia Ludwig Luisa Luka Lukas Lydia Magdalena Manfred Manuel Manuela Marc
        Marcel Marco Marcus Margarete Margit Margot Maria Marianne Marie Marina Marko Markus Marlene Marlies Martin
        Martina Mathias Mathilde Matthew Matthias Max Maximilian Megan Mehmet Melanie Michael Michaela Michel Miguel
        Mike Milan Miriam Mirko Mohammed Monika Moritz Muhammad Mustafa Nadine Natalie Natasha Nathalie Neha Nico
        Nicolas Nicole Niklas Nikola Nikolaus Nina Noah Nora Norbert Olaf Oleksandr Olena Olga Oliver Olivia Omar
        Oskar Otto Pablo Pamela Pascal Patricia Patrick Paul Paula Petar Peter Petra Philipp Pia Pierre Pooja Priya
        Rachel Rahul Rainer Raj Ralf Ramesh Ramona Raphael Ravi Rebecca Regina Reinhard Reinhold Renate Richard Rita
        Robert Rohit Roland Rolf Roman Romy Rudi Rudolf Ruth Sabine Sabrina Samantha Sandra Sanjay Sara Sarah
        Sebastian Sergej Siegfried Silke Silvia Simon Simone Sofia Sonja Sophia Sophie Stefan Stefanie Stephan
        Stephanie Sunita Suresh Susanne Sven Sylvia Tamara Tanja Tatjana Teresa Theodor Theresa Thomas Tim Tina Tobias
        Tom Tomas Udo Uli Ulrich Ulrike Ursula Ute Uwe Valentin Valentina Vanessa Vera Veronika Vikram Viktor Viktoria
        Vincent Walter Waltraud Werner Wilhelm Willi William Wolfgang Xaver Yusuf Yvonne Zoe Zoltan Zoran Zuzana
        """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map { fold(String($0)) })

    /// `extra`: the request's free text, in the order the model reads it — scanned for personal names
    /// (and numbered by it). The user's fixed-cost labels are scanned too ("Rent to Hans Müller").
    /// `senders`: money-in names (categorize); each is a person unless a known merchant, a company or a brand.
    public init(db: JadeDB?, extra: [String] = [], senders: [String] = []) {
        var k = Set<String>(), multi = Set<String>()
        func protect(_ key: String) {
            let f = Self.fold(key); guard !f.isEmpty else { return }
            k.insert(f)
            let w = key.lowercased().split(whereSeparator: \.isWhitespace)
            if w.count >= 2 { multi.insert(w.joined(separator: " ")) }
        }
        for (key, words) in Classifier.keywordMap { protect(key); for w in words { protect(w) } }
        for key in Categories.builtIn + [Categories.fixedCostsKey] { protect(key); protect(Categories.label(key)) }
        var txKeys = Set<String>()
        let transferLead = ["uberweisung", "überweisung", "zahlung", "sepa", "dauerauftrag", "transfer", "payment", "rent", "miete", "gutschrift", "lastschrift"]
        if let db {
            for c in db.customCategories { protect(c.key); protect(c.label) }
            for key in (db.profile?.merchantRules ?? [:]).keys { protect(key) }
            for key in db.crowdEntries.keys { protect(key) }
            for t in db.transactions where t.debtLinked == nil && !["repaid", "debt", "transfer"].contains(t.kind ?? "") {
                let key = Corrections.key(t.merchant)
                if transferLead.contains(where: { key.hasPrefix($0 + " ") || key == $0 }) { continue }   // a payment TO someone
                txKeys.insert(key); protect(key)
            }
        }
        let known = k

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
        for s in senders where !Self.isCompanyOrBrand(s) { others.append((s, Self.nameShaped(s))) }
        free += senders

        var ent: [State.Entity] = [], alias: [String: Int] = [:], explicit = Set<String>(), fromStore = Set<String>()
        func add(_ spelling: String, to e: Int, full: Bool = false) {
            let s = Self.norm(spelling), f = Self.fold(s)
            guard f.count >= 2, f.rangeOfCharacter(from: .decimalDigits) == nil, !known.contains(f), alias[s.lowercased()] == nil else { return }
            alias[s.lowercased()] = e
            if full { explicit.insert(s.lowercased()) }
        }
        func entity(_ canonical: String, you: Bool) -> Int? {
            let c = Self.norm(canonical)
            guard Self.fold(c).count >= 2, !known.contains(Self.fold(c)) else { return nil }
            if let i = alias[c.lowercased()] { return i }
            ent.append(State.Entity(canonical: c, isYou: you)); return ent.count - 1
        }
        if !you.isEmpty { ent.append(State.Entity(canonical: you[0], isYou: true)) }
        for n in you {
            let parts = n.split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
            add(n, to: 0, full: true)
            if parts.count > 1 { add(parts.reversed().joined(separator: " "), to: 0, full: true) }
            for p in parts where p.count >= 3 { add(p, to: 0) }
        }
        for o in others {
            guard let i = entity(o.label, you: false) else { continue }
            add(o.label, to: i, full: true)
            if o.tokens { for p in o.label.split(whereSeparator: \.isWhitespace) where p.count >= 3 { add(String(p), to: i) } }
        }
        fromStore = explicit   // names the user's own data gave us (detected spans are added after this)
        // detected names: longest spans first, so "Hans Müller" claims "Hans" before a lone "Hans" does
        var spans: [String] = []
        for s in [free.joined(separator: "\n")] { spans += Self.detect(s, known: known, have: { alias[$0.lowercased()] != nil }) }
        var seen = Set<String>()
        spans = spans.filter { seen.insert($0.lowercased()).inserted }.sorted { $0.split(separator: " ").count > $1.split(separator: " ").count }
        for hit in spans {
            if alias[hit.lowercased()] != nil { continue }
            guard let i = entity(hit, you: false) else { continue }
            add(hit, to: i, full: true)
            if Self.nameShaped(hit.replacingOccurrences(of: "-", with: " ")) { for p in hit.split(whereSeparator: { $0.isWhitespace || $0 == "-" }) where p.count >= 3 { add(String(p), to: i) } }
        }
        st.entities = ent; st.byAlias = alias; st.explicit = explicit
        let keys = alias.keys.sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
        if !keys.isEmpty {
            let alt = keys.map { $0.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"\s+"#) }.joined(separator: "|")
            st.regex = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_])(?:"# + alt + #")(?![\p{L}\p{N}_])"#, options: [.caseInsensitive])
            // protected phrases that share a word with a person: "hans im glück", "eva maria kiosk"
            let aliasWords = Set(keys.flatMap { $0.split(separator: " ").map(String.init) })
            let fulls = fromStore.filter { $0.contains(" ") }
            let prot = multi.filter { key in
                let w = key.split(separator: " ").map(String.init)
                guard w.contains(where: aliasWords.contains) else { return false }
                if txKeys.contains(key), fulls.contains(where: { key == $0 || key.contains(" " + $0 + " ") || key.hasPrefix($0 + " ") || key.hasSuffix(" " + $0) }) { return false }   // a row that names a person
                return true
            }.sorted { $0.count > $1.count }
            if !prot.isEmpty {
                let p = prot.map { $0.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"\s+"#) }.joined(separator: "|")
                st.protect = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_])(?:"# + p + #")(?![\p{L}\p{N}_])"#, options: [.caseInsensitive])
            }
        }
        for s in extra { _ = mask(s) }   // numbers follow the order the model reads the text
    }

    /// Two or three alphabetic words: a person's name rather than a shop or a note.
    static func nameShaped(_ s: String) -> Bool {
        let w = s.split(whereSeparator: \.isWhitespace)
        return (2...3).contains(w.count) && w.allSatisfy { $0.count >= 2 && $0.allSatisfy { $0.isLetter || $0 == "-" || $0 == "'" || $0 == "." } }
    }

    // MARK: detection

    static let wordRe = try! NSRegularExpression(pattern: #"\p{L}[\p{L}'’]*"#)

    /// Personal names in `text`: Apple's tagger (each word on its own) plus the first-name list. Adjacent name
    /// words join only across one space or hyphen; a lone name absorbs one following capitalised word that is
    /// not a known merchant or a banking word. Known merchants, banking words and short ALL-CAPS tagger hits are dropped.
    static func detect(_ text: String, known: Set<String>, have: (String) -> Bool) -> [String] {
        let ns = text as NSString
        let toks = wordRe.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { (r: $0.range, s: ns.substring(with: $0.range)) }
        guard !toks.isEmpty else { return [] }
        var tagged: [NSRange] = []
        #if canImport(NaturalLanguage)
        let t = NLTagger(tagSchemes: [.nameType]); t.string = text
        t.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation]) { tag, r in
            if tag == .personalName { tagged.append(NSRange(r, in: text)) }
            return true
        }
        #endif
        func cap(_ s: String) -> Bool { s.first?.isUppercase == true }
        let isName: [Bool] = toks.map { tk in
            let f = fold(tk.s)
            guard tk.s.count >= 2, !generic.contains(f) else { return false }
            let viaTagger = tagged.contains { NSIntersectionRange($0, tk.r).length > 0 }
            let allCaps = tk.s == tk.s.uppercased() && tk.s.count <= 5
            return (viaTagger && !allCaps && !known.contains(f)) || (cap(tk.s) && firstNames.contains(f))
        }
        func gap(_ a: Int, _ b: Int) -> String { ns.substring(with: NSRange(location: toks[a].r.location + toks[a].r.length, length: toks[b].r.location - toks[a].r.location - toks[a].r.length)) }
        var out: [String] = [], i = 0
        while i < toks.count {
            guard isName[i], !have(toks[i].s) else { i += 1; continue }
            var j = i
            while j + 1 < toks.count, isName[j + 1], !have(toks[j + 1].s), [" ", "-"].contains(gap(j, j + 1)) { j += 1 }
            if j == i, i + 1 < toks.count, gap(i, i + 1) == " ", cap(toks[i + 1].s), toks[i + 1].s.count >= 3, !toks[i + 1].s.contains("'"),
               toks[i + 1].s != toks[i + 1].s.uppercased(), !known.contains(fold(toks[i + 1].s)), !generic.contains(fold(toks[i + 1].s)),
               !isCompanyOrBrand(toks[i + 1].s), !have(toks[i + 1].s) { j = i + 1 }
            let span = ns.substring(with: NSRange(location: toks[i].r.location, length: toks[j].r.location + toks[j].r.length - toks[i].r.location))
            if !known.contains(fold(span)) { out.append(span) }
            i = j + 1
        }
        return out
    }

    /// Personal names Apple's tagger and the first-name list find in `text`.
    public static func taggedNames(_ text: String) -> [String] { detect(text, known: [], have: { _ in false }) }

    // MARK: one-way identifiers (the patterns of `StatementImport.redact` / `ReceiptItems.maskedCard`)

    static func scrub(_ text: String) -> String {
        typealias S = StatementImport
        var s = S.replace(text, #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#) { _ in "[EMAIL]" }
        s = S.replace(s, #"\b[A-Z]{2}\d{2}(?:[ \t]?[A-Z0-9]{3,4}){2,8}(?:[ \t]?[A-Z0-9]{1,2})?\b"#) { _ in "[IBAN]" }
        s = S.replace(s, #"\b[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}\b"#) { m in m[0].contains(where: \.isNumber) ? "[CARD]" : nil }
        s = ReceiptItems.maskedCard.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "[CARD]")
        s = S.replace(s, #"(^|[^\d])(?:\+|00)\d{1,3}[ \-/().]{0,2}(?:\d[ \-/().]{0,2}){7,13}\d(?!\d)(?![.,]\d)"#) { m in m[1] + "[PHONE]" }
        s = S.replace(s, #"\b[\p{L}][\p{L}.\-]*(?:straße|strasse|str\.|gasse|weg|platz|allee|ufer)\s*\d{1,4}[a-z]?(?:[/-]\d{1,4})?(?![\p{L}\p{N}])"#, [.caseInsensitive]) { _ in "[ADDRESS]" }
        s = S.replace(s, #"\b\d{1,5}[a-z]?\s+(?:\p{L}+\s+){1,3}(?:street|st|road|rd|avenue|ave|lane|ln|drive|dr|boulevard|blvd)\b\.?"#, [.caseInsensitive]) { _ in "[ADDRESS]" }
        return s
    }

    // MARK: text

    static let bracketRe = try! NSRegularExpression(pattern: #"\[[^\]\n]{1,40}\]"#)

    /// What may leave the phone: identifiers gone, every known person a placeholder.
    public func mask(_ s: String) -> String {
        let t = Self.scrub(s)
        st.lock.lock(); defer { st.lock.unlock() }
        guard let re = st.regex else { return t }
        let ns = t as NSString, all = NSRange(location: 0, length: ns.length)
        let brackets = t.contains("[") ? Self.bracketRe.matches(in: t, range: all).map(\.range) : []
        let prot = st.protect?.matches(in: t, range: all).map(\.range) ?? []
        var out = "", last = 0
        for m in re.matches(in: t, range: all) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            last = m.range.location + m.range.length
            let raw = ns.substring(with: m.range), spelling = Self.norm(raw).lowercased()
            guard let e = st.byAlias[spelling],
                  !brackets.contains(where: { NSIntersectionRange($0, m.range).length > 0 }),
                  !(st.explicit.contains(spelling)
                    ? prot.contains { $0.location == m.range.location && $0.length > m.range.length }   // a phrase that STARTS here and goes on
                    : prot.contains { NSIntersectionRange($0, m.range).length > 0 })                   // a word inside a known phrase
            else { out += raw; continue }
            if st.entities[e].isYou { out += "[You]" }
            else {
                if st.entities[e].number == 0 { st.next += 1; st.entities[e].number = st.next; st.byNumber[st.next] = e }
                out += "[Person \(st.entities[e].number)]"
            }
        }
        return out + ns.substring(from: last)
    }

    static let fenceRe = try! NSRegularExpression(pattern: #"```json[\s\S]*?```"#)
    static let placeholderRe = try! NSRegularExpression(pattern: #"\[(?:(You)|Person (\d+))\]"#, options: [.caseInsensitive])

    /// Placeholder → the name as the phone stores it (JSON-escaped inside a fenced json block, so an
    /// action naming `Anna "Annie" Huber` still parses). An unknown placeholder is left as written.
    public func unmask(_ s: String) -> String {
        guard s.contains("[") else { return s }
        st.lock.lock(); defer { st.lock.unlock() }
        let ns = s as NSString, all = NSRange(location: 0, length: ns.length)
        let fences = s.contains("```") ? Self.fenceRe.matches(in: s, range: all).map(\.range) : []
        var out = "", last = 0
        for m in Self.placeholderRe.matches(in: s, range: all) {
            let g1 = m.range(at: 1), g2 = m.range(at: 2)
            let name: String? = g1.location != NSNotFound ? st.entities.first(where: \.isYou)?.canonical
                : Int(ns.substring(with: g2)).flatMap { st.byNumber[$0] }.map { st.entities[$0].canonical }
            guard var n = name else { continue }
            if fences.contains(where: { NSLocationInRange(m.range.location, $0) }),
               let d = try? JSONSerialization.data(withJSONObject: n, options: [.fragmentsAllowed]), let j = String(data: d, encoding: .utf8) { n = String(j.dropFirst().dropLast()) }
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last)) + n
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    // MARK: JSON trees (only String values change; keys and numbers never)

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
