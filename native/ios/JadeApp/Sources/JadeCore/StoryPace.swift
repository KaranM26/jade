/// How long a story waits (Karan, 2026-11-22: 5.2 s a recap card and 3.6 s a beat were far too fast).
/// Android's StoryPace holds the same values.
public enum StoryPace {
    /// An onboarding beat, about thirty words.
    public static let beat = 12.0
    /// The building step's three lines, all together.
    public static let build = 9.0

    /// A recap card: a moment to land, then 0.4 s a word (a slow reader with numbers in the way).
    public static func card(_ texts: [String]) -> Double {
        let words = texts.reduce(0) { $0 + $1.split(whereSeparator: { $0 == " " || $0 == "\n" }).count }
        return min(30, max(10, 3 + Double(words) * 0.4))
    }
}
