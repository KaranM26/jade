package jade.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.abs

/** Ports LoginTreeTests and LoginSeasonTests. The vectors are the real web/index.html painted by headless Chrome. */
class LoginTreeTest {
    private val v = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), "login_tree_vectors.json").readText()).jsonObject
    private fun JsonObject.d(k: String) = getValue(k).jsonPrimitive.doubleOrNull!!
    private fun JsonObject.i(k: String) = getValue(k).jsonPrimitive.intOrNull!!

    @Test fun rng() {
        val r = LoginTree.RNG(13)
        for (w in listOf(0.6802420330607528, 0.42278838177341427, 0.47859263442391187, 0.9855725769817701, 0.24687457096151755)) assertEquals(w, r.next(), 0.0)
        assertEquals(0.009449397218157256, LoginTree.RNG(181).next(), 0.0)
    }
    @Test fun limbs() {
        val got = LoginTree.drawing.first; val want = v.getValue("limbs").jsonArray.map { it.jsonObject }
        assertEquals(want.size, got.size)
        got.zip(want).forEach { (g, w) ->
            assertTrue(abs(g.spine.first().x - w.d("x0")) < 0.15 && abs(g.spine.first().y - w.d("y0")) < 0.15 && abs(g.spine.last().x - w.d("x1")) < 0.15 && abs(g.spine.last().y - w.d("y1")) < 0.15)
            assertEquals(w.d("width"), g.maskWidth, 0.0); assertEquals(w.d("delay"), g.delay, 0.0); assertEquals(w.d("duration"), g.duration, 0.0)
        }
    }
    @Test fun leaves() {
        val got = LoginTree.drawing.second; val want = v.getValue("leaves").jsonArray.map { it.jsonObject }
        assertEquals(73, got.size); assertEquals(73, want.size)
        got.zip(want).forEachIndexed { i, (g, w) ->
            assertTrue("leaf $i at", abs(g.at.x - w.d("x")) < 0.15 && abs(g.at.y - w.d("y")) < 0.15); assertTrue("leaf $i rot", abs(g.rotation - w.d("rot")) < 0.2)
            assertEquals(w.d("scale"), g.scale, 0.0); assertEquals(w.i("variant"), g.variant); assertEquals(w.i("c1"), g.c1); assertEquals(w.i("c2"), g.c2)
            assertEquals(w.d("dl"), g.delay, 0.0); assertEquals(w.d("sd"), g.swayPeriod, 0.0); assertEquals(w.d("sdl2"), g.swayDelay, 0.0); assertEquals(w.d("sa"), g.swayAngle, 0.0)
        }
    }
    private fun s(m: Int, d: Int, r: String?) = LoginSeason.on(m, d, r)
    @Test fun seasons() {
        assertEquals(LoginSeason.autumn, s(10, 29, "DE")); assertEquals(LoginSeason.spring, s(4, 1, "DE")); assertEquals(LoginSeason.summer, s(7, 1, "GB")); assertEquals(LoginSeason.winter, s(2, 10, "DE")); assertEquals(LoginSeason.winter, s(1, 7, "DE")); assertEquals(LoginSeason.spring, s(3, 1, null))
        for (r in listOf("DE", "IN", "AU", null)) { assertEquals(LoginSeason.festive, s(12, 1, r)); assertEquals(LoginSeason.festive, s(1, 6, r)) }
        assertTrue(LoginSeason.snows(LoginSeason.festive, "de")); assertFalse(LoginSeason.snows(LoginSeason.festive, "AU")); assertFalse(LoginSeason.snows(LoginSeason.festive, "IN")); assertFalse(LoginSeason.snows(LoginSeason.autumn, "DE"))
        assertEquals(LoginSeason.monsoon, s(6, 1, "IN")); assertEquals(LoginSeason.monsoon, s(9, 30, "in")); assertEquals(LoginSeason.autumn, s(10, 1, "IN")); assertEquals(LoginSeason.summer, s(4, 1, "IN")); assertEquals(LoginSeason.spring, s(2, 1, "IN"))
        assertEquals(LoginSeason.winter, s(7, 1, "AU")); assertEquals(LoginSeason.spring, s(10, 29, "AU")); assertEquals(LoginSeason.summer, s(2, 1, "NZ")); assertEquals(LoginSeason.autumn, s(4, 1, "AR"))
    }
}
