package jade.core

import org.junit.Assert.assertEquals
import org.junit.Test

/** The same values as StoryPaceTests.swift. */
class StoryPaceTest {
    @Test fun card() {
        fun words(n: Int) = List(n) { "word" }.joinToString(" ")
        assertEquals(10.0, StoryPace.card(emptyList()), 0.0)
        assertEquals(10.0, StoryPace.card(listOf(words(17))), 0.0)
        assertEquals(15.0, StoryPace.card(listOf(words(10), "", words(20))), 0.0)
        assertEquals(15.0, StoryPace.card(listOf("two\nlines", words(28))), 0.0)
        assertEquals(30.0, StoryPace.card(listOf(words(200))), 0.0)
    }
}
