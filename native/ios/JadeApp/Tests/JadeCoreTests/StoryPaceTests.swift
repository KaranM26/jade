import Testing
@testable import JadeCore

/// Android's StoryPaceTest asserts the same values.
struct StoryPaceTests {
    @Test func card() {
        func words(_ n: Int) -> String { Array(repeating: "word", count: n).joined(separator: " ") }
        #expect(StoryPace.card([]) == 10)
        #expect(StoryPace.card([words(17)]) == 10)
        #expect(StoryPace.card([words(10), "", words(20)]) == 15)
        #expect(StoryPace.card(["two\nlines", words(28)]) == 15)
        #expect(StoryPace.card([words(200)]) == 30)
    }
}
