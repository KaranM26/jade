import Testing
import Foundation
@testable import JadeCore

/// Ratchet gates for the keyword categoriser. Tighten each round.
enum CorpusGates {
    static let maxFalsePositives = ["A": 0, "B": 0, "C": 1, "D": 0]
    static let maxMisfiled = ["A": 0, "B": 1, "C": 1, "D": 1]
    static let minRight = ["A": 258, "B": 172, "C": 223, "D": 182]
}

/// Local dev corpora (scratchpad/categorise/corpus_*.json) — not bundled; a missing file skips the test.
struct CategoriseCorpusTests {
    struct Line: Decodable { let merchant: String, expected: String, shape: String }
    struct Corpus: Decodable { let lines: [Line] }

    static func load(_ name: String) -> [Line]? {
        var d = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let f = d.appendingPathComponent("scratchpad/categorise/corpus_\(name).json")
            if let data = try? Data(contentsOf: f) { return (try? JSONDecoder().decode(Corpus.self, from: data))?.lines }
            d = d.deletingLastPathComponent()
        }
        return nil
    }

    static func webOnly(_ m: String) -> String {
        let l = m.lowercased()
        for e in Classifier.keywordMap where e.keywords.contains(where: { Classifier.keywordMatch(l, $0) }) { return e.key }
        return Classifier.isCashWithdrawal(l) ? "cash" : "other"
    }

    @Test("corpus A", arguments: ["A"]) func corpusA(_ n: String) { run(n) }
    @Test("corpus B", arguments: ["B"]) func corpusB(_ n: String) { run(n) }
    /// C: a second held-out set (2026-10-30), written after B had informed a round — the clean check.
    @Test("corpus C", arguments: ["C"]) func corpusC(_ n: String) { run(n) }
    /// D: the final clean held-out set (2026-10-30), written after round 3 and never used to tune anything.
    @Test("corpus D", arguments: ["D"]) func corpusD(_ n: String) { run(n) }

    func run(_ n: String) {
        let p = "CORPUS[\(n)]"
        guard let raw = Self.load(n) else { print("\(p) SKIP corpus_\(n).json not found"); return }
        let c = Classifier(merchantRules: [], customCategories: [])
        var right = 0, unrec = 0
        var mis: [(Line, String)] = [], fp: [(Line, String)] = [], un: [(Line, String)] = []
        var per: [String: (r: Int, t: Int)] = [:]
        // D-founder-24 (2026-12-14): the corpora were labelled before the bills split; an old `bills` label means the
        // standard bill category `refineBills` gives that merchant (as ClassifierAuditTests). Other labels are unchanged.
        let lines = raw.map { Line(merchant: $0.merchant, expected: Categories.refined($0.expected, merchant: $0.merchant), shape: $0.shape) }
        for l in lines {
            let g = c.classify(l.merchant), ok = g == l.expected
            var s = per[l.expected] ?? (0, 0); s.t += 1; if ok { s.r += 1; right += 1 }; per[l.expected] = s
            if ok { continue }
            if g != "other" { if l.expected == "other" { fp.append((l, g)) } else { mis.append((l, g)) } } else { unrec += 1; un.append((l, g)) }
        }
        let t = lines.count, web = lines.filter { Self.webOnly($0.merchant) == $0.expected }.count
        func pct(_ a: Int) -> String { t == 0 ? "0.0%" : String(format: "%.1f%%", Double(a) * 100 / Double(t)) }
        print("\(p) right \(right)/\(t) (\(pct(right))) | in other \(unrec) | misfiled \(mis.count) | false positives \(fp.count)")
        print("\(p) web-only right \(web)/\(t) (\(pct(web)))")
        for k in per.keys.sorted() { print("\(p) \(k): \(per[k]!.r)/\(per[k]!.t)") }
        for (l, g) in fp + mis + un { print("\(p) MISS \(l.shape) | \(l.merchant) | got \(g) | want \(l.expected)") }
        #expect(fp.count <= CorpusGates.maxFalsePositives[n] ?? 0, "false positives")
        #expect(mis.count <= CorpusGates.maxMisfiled[n] ?? 0, "misfiled")
        #expect(right >= CorpusGates.minRight[n] ?? 0, "right")
    }
}
