import Foundation

/// Package B (D-engineering-5 + D-research-1, 2026-11-25): native says some things in plainer words
/// than the frozen web, which the JS vectors still record. Each rule maps the web's line to the
/// native one; nothing else about a vector changes (amounts, order, timing). Android's
/// `NativeWording.kt` holds the same rules.
enum NativeWording {
    static func sub(_ re: String, _ s: String, _ f: ([String]) -> String) -> String? {
        guard let r = try? NSRegularExpression(pattern: "^" + re + "$"),
              let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return f((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : String(s[Range(m.range(at: $0), in: s)!]) })
    }
    /// A recap card's label or line.
    static func recap(_ s: String) -> String {
        switch s {
        case "You may have missed": return "Worth a look"
        case "The series": return "Your streak"
        case "One cycle at or under.": return "One cycle within budget."
        default: break
        }
        return sub(#"(.+) appeared (\d+) times — (.+)"#, s) { "\($0[1]) charged you \($0[2]) times — \($0[3])" }
            ?? sub(#"Streak reset\. Best so far: (\d+)\."#, s) { $0[1] == "1" ? "New start. Your best is one cycle." : "New start. Your best is \($0[1]) cycles." }
            ?? sub(#"(\d+) cycles in a row at or under\."#, s) { "\($0[1]) cycles in a row within budget." }
            ?? sub(#"(.+) under budget\. Your tree banked it\."#, s) { "\($0[1]) under budget." }
            ?? s
    }
    /// A reset already names the best, so its "Best run" sub-line goes.
    static func recapSub(_ sub: String, line: String) -> String { line.hasPrefix("Streak reset") ? "" : sub }
    /// A notification body: no amount worked out days before it fires.
    static func nudge(_ s: String) -> String {
        sub(#".+ to work with this cycle\."#, s) { _ in "A new cycle started. See what’s safe to spend." }
            ?? sub(#".+ safe to spend this week\."#, s) { _ in "See what’s safe to spend this week." }
            ?? sub(#"You’re .+ over with \d+ days left — ease off where you can\."#, s) { _ in "You’re over budget this cycle — ease off where you can." }
            ?? sub(#".+ left for \d+ days — you’re close to the edge\."#, s) { _ in "You’re close to the edge this cycle. See what’s left." }
            ?? s
    }
}
