package jade.core

/** How long a story waits, as StoryPace.swift (Karan, 2026-11-22: 5.2 s a recap card and 3.6 s a beat were far too fast). */
object StoryPace {
    /** An onboarding beat, about thirty words. */
    const val BEAT = 12.0
    /** The building step's three lines, all together. */
    const val BUILD = 9.0

    /** A recap card: a moment to land, then 0.4 s a word (a slow reader with numbers in the way). */
    fun card(texts: List<String>): Double {
        val words = texts.sumOf { t -> t.split(' ', '\n').count { it.isNotEmpty() } }
        return (3 + words * 0.4).coerceIn(10.0, 30.0)
    }
}
