import Foundation
import Testing

// Design 12-30, A and B: the keypad's Done in setup. Focus is UI wiring no model test can see, so these read the
// source and fail when the wiring that fixed it is undone. Seen working on a simulator 2026-12-30.
struct OnboardingKeyboardTests {
    static let source: String = {
        let f = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/JadeUI/OnboardingFlow.swift").standardizedFileURL
        return (try? String(contentsOf: f, encoding: .utf8)) ?? ""
    }()

    @Test("A: every setup text box is tied to focus, so Done (focus = nil) can close its keyboard")
    func everyBoxHasFocus() {
        let s = Self.source
        #expect(!s.isEmpty)
        // each TextField( must be followed by its own .focused( before the next TextField( starts
        let parts = s.components(separatedBy: "TextField(").dropFirst()
        #expect(parts.count >= 4, "name, income, save, bill name, bill amount")
        for (k, p) in parts.enumerated() {
            // only its own modifiers: a .focused further down the file must not count for it
            #expect(p.prefix(600).contains(".focused($focus"), "text box \(k + 1) in OnboardingFlow.swift has no .focused($focus, …)")
        }
    }

    @Test("B: the keyboard's Done is built per page, not once for the whole flow")
    func keyboardBarOnThePage() throws {
        let s = Self.source
        let bars = s.components(separatedBy: "placement: .keyboard").count - 1
        #expect(bars == 1)
        // it must sit inside `page`, which `.id(step)` rebuilds per step; held above it, it came back blank
        let page = try #require(s.range(of: "private var page: some View"))
        let footer = try #require(s.range(of: "private var footer: some View"))
        let bar = try #require(s.range(of: "placement: .keyboard"))
        #expect(bar.lowerBound > page.lowerBound && bar.lowerBound < footer.lowerBound)
    }
}

/// Verifier 12-30: a trailing comment once swallowed StatStrip's `else { content() }`, so every untapped cell drew nothing.
@Suite struct StatStripSourceTests {
    @Test("every StatStrip cell is drawn: the tap wrapper keeps its else branch")
    func tappableKeepsElse() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/JadeUI/OverviewScreen.swift")
        let src = try String(contentsOf: url, encoding: .utf8)
        let start = try #require(src.range(of: "private func tappable"))
        let line = src[start.upperBound...].split(separator: "\n").prefix(3).joined(separator: "\n")
        let code = line.split(separator: "\n").map { l in l.range(of: "//").map { String(l[..<$0.lowerBound]) } ?? String(l) }.joined()
        #expect(code.contains("else { content() }"))
    }
}
