import Foundation
import NaturalLanguage
// Apple's tagger on the same lines, with the options Pseudonymise.swift uses.
let j = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
let texts = (j["names"] as! [[String: Any]]).map { $0["text"] as! String } + (j["clean"] as! [String])
var out: [[String: Any]] = []
for s in texts {
    let t = NLTagger(tagSchemes: [.nameType]); t.string = s
    var f: [String] = []
    t.enumerateTags(in: s.startIndex..<s.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation]) { tag, r in if tag == .personalName { f.append(String(s[r])) }; return true }
    out.append(["text": s, "apple": f])
}
print(String(data: try! JSONSerialization.data(withJSONObject: out), encoding: .utf8)!)
