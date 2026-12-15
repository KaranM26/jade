package jade.core

import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** As CloudClientTests.swift. No real server: a recording transport, and one real loopback socket for the HTTP path. */
class CloudClientTest {
    private val cfg = SupabaseConfig("https://x.supabase.co", "k")
    private val now = 1_000_000L
    private val token = """{"access_token":"a2","refresh_token":"r2","expires_in":3600,"user":{"id":"u","email":"e@x"}}"""
    private class Rec(val f: (HttpRequest) -> HttpReply) : Transport { val sent = arrayListOf<HttpRequest>(); override fun send(r: HttpRequest): HttpReply { sent.add(r); return f(r) } }
    private fun fresh() = CloudSession("a1", "r1", now + 3_600_000, "u")

    @Test fun signInPostsThePasswordGrantAndStores() {
        val t = Rec { HttpReply(200, token) }; val st = InMemorySessionStore()
        val s = CloudClient(cfg, st, t) { now }.signIn("e@x", "pw")
        assertEquals("https://x.supabase.co/auth/v1/token?grant_type=password", t.sent[0].url); assertEquals("k", t.sent[0].headers["apikey"])
        val b = Json.parseToJsonElement(t.sent[0].body!!).jsonObject
        assertEquals("e@x", b["email"]!!.jsonPrimitive.content); assertEquals("pw", b["password"]!!.jsonPrimitive.content)
        assertEquals("a2", s.accessToken); assertEquals(now + 3_600_000, s.expiresAtMs); assertEquals(s, st.load())
    }

    @Test fun bothGoTrueErrorShapesSurfaceAndStoreNothing() {
        for (body in listOf("""{"error":"invalid_grant","error_description":"Bad login"}""", """{"code":400,"error_code":"x","msg":"Bad login"}""")) {
            val st = InMemorySessionStore()
            try { CloudClient(cfg, st, Rec { HttpReply(400, body) }).signIn("e", "p"); fail() } catch (e: CloudError.Auth) { assertEquals("Bad login", e.message) }
            assertNull(st.load())
        }
    }

    @Test fun signUpRejectionShowsTheServersReason() {
        val st = InMemorySessionStore()
        try { CloudClient(cfg, st, Rec { HttpReply(422, """{"code":422,"error_code":"weak_password","msg":"Password too weak"}""") }).signUp("e", "p", "Sam"); fail() } catch (e: CloudError.Auth) { assertEquals("Password too weak", e.message) }
        assertNull(st.load())
    }

    @Test fun passwordRulesMatchWhatSupabaseRequires() {
        assertEquals(5, PasswordRules.all.size)
        assertTrue(PasswordRules.ok("Secret12!"))
        for (p in listOf("Secret12", "Secret12€", "secret12!", "SECRET12!", "Secretxx!", "Secr1!")) assertFalse(p, PasswordRules.ok(p))
        for (s in "!@#$%^&*()_+-=[]{};\\':\"|<>?,./`~") assertTrue("$s", PasswordRules.ok("Secret12$s"))
    }

    @Test fun signUpNeedingConfirmationReturnsNullAndStoresNothing() {
        val st = InMemorySessionStore(); val t = Rec { HttpReply(200, """{"id":"u"}""") }
        assertNull(CloudClient(cfg, st, t).signUp("e", "p", "Sam")); assertNull(st.load())
        assertTrue(t.sent[0].body!!.contains("\"display_name\":\"Sam\""))
    }

    @Test fun anExpiringTokenRefreshesAtSixtySeconds() {
        val t = Rec { HttpReply(200, token) }
        assertEquals("a1", CloudClient(cfg, InMemorySessionStore(fresh().copy(expiresAtMs = now + 60_001)), t) { now }.validAccessToken()); assertTrue(t.sent.isEmpty())
        assertEquals("a2", CloudClient(cfg, InMemorySessionStore(fresh().copy(expiresAtMs = now + 60_000)), t) { now }.validAccessToken())
        assertTrue(t.sent[0].url.endsWith("grant_type=refresh_token"))
    }

    @Test fun invokeRetriesOnceAfterA401AndNeverAgain() {
        var calls = 0
        val t = Rec { r -> if ("/auth/" in r.url) HttpReply(200, token) else { calls++; HttpReply(if (calls == 1) 401 else 200, "{}") } }
        assertEquals("{}", CloudClient(cfg, InMemorySessionStore(fresh()), t) { now }.invoke("bank", buildJsonObject { put("a", 1) }))
        assertEquals("Bearer a1", t.sent[0].headers["Authorization"]); assertEquals("Bearer a2", t.sent[2].headers["Authorization"]); assertEquals("https://x.supabase.co/functions/v1/bank", t.sent[0].url)
        val always = Rec { r -> if ("/auth/" in r.url) HttpReply(200, token) else HttpReply(401, "no") }
        try { CloudClient(cfg, InMemorySessionStore(fresh()), always) { now }.invoke("bank", JsonPrimitive(1)); fail() } catch (e: CloudError.Http) { assertEquals(401, e.status) }
        assertEquals(3, always.sent.size)
    }

    @Test fun noSessionSendsNothing() {
        val t = Rec { HttpReply(200, "{}") }
        try { CloudClient(cfg, InMemorySessionStore(), t).invoke("bank", JsonPrimitive(1)); fail() } catch (_: CloudError.NotSignedIn) {}
        assertTrue(t.sent.isEmpty())
    }

    @Test fun aRejectedRefreshSignsOut() {
        val st = InMemorySessionStore(fresh().copy(expiresAtMs = now)); val c = CloudClient(cfg, st, Rec { HttpReply(400, """{"msg":"gone"}""") }) { now }
        try { c.validAccessToken(); fail() } catch (_: CloudError.Auth) {}
        assertNull(st.load()); assertNull(c.currentSession())
    }

    @Test fun signOutClearsEvenWhenTheCallFails() {
        val st = InMemorySessionStore(fresh()); CloudClient(cfg, st, { throw java.io.IOException("down") }).signOut(); assertNull(st.load())
    }

    @Test fun pkceMatchesOpenssl() {
        // printf v | openssl dgst -sha256 -binary | base64 | tr '+/' '-_' | tr -d '='
        assertEquals("TJRIXgwhrmxBzh3-e2v6zupato5AokdvUCCOUm9QYIA", PKCE.challenge("v"))
        assertFalse(PKCE.verifier() == PKCE.verifier())
    }

    @Test fun oauthReturnsBothShapes() {
        val t = Rec { HttpReply(200, token) }; val c = CloudClient(cfg, InMemorySessionStore(), t)
        c.finishOAuth("com.karan.finly://login-callback?code=abc", "ver"); assertTrue(t.sent[0].url.endsWith("grant_type=pkce")); assertTrue(t.sent[0].body!!.contains("\"code_verifier\":\"ver\""))
        c.finishOAuth("com.karan.finly://login-callback#access_token=x&refresh_token=rr", "ver"); assertTrue(t.sent[1].body!!.contains("\"refresh_token\":\"rr\""))
        val n = t.sent.size
        try { c.finishOAuth("com.karan.finly://login-callback?error_description=Nope", "v"); fail() } catch (e: CloudError.Auth) { assertEquals("Nope", e.message) }
        try { c.finishOAuth("com.karan.finly://login-callback", "v"); fail() } catch (_: CloudError.Auth) {}
        assertEquals(n, t.sent.size)
    }

    @Test fun theRealHttpPathKeepsAnErrorBody() {
        val srv = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        var got = ""
        srv.createContext("/auth/v1/token") { x -> got = x.requestHeaders.getFirst("apikey") + x.requestBody.readBytes().toString(Charsets.UTF_8); val b = """{"msg":"Bad login"}""".toByteArray(); x.sendResponseHeaders(400, b.size.toLong()); x.responseBody.use { it.write(b) } }
        srv.start()
        try { CloudClient(SupabaseConfig("http://127.0.0.1:${srv.address.port}", "k"), InMemorySessionStore()).signIn("e", "p"); fail() } catch (e: CloudError.Auth) { assertEquals("Bad login", e.message) } finally { srv.stop(0) }
        assertTrue(got, got.startsWith("k{"))
    }

    @Test fun suggestTreatLeavesMaskedAndComesBackUnmasked() {
        val db = JadeDB.of("""{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1,"display_name":"Joren Ostrow"}],"transactions":[],"incomes":[],"debts":[{"id":"d","label":"Anna Huber","principal":1,"balance":1}]}""".toByteArray())
        val ask = Treat.Ask(120, 10.0, listOf(Treat.Ask.Merchant("Anna Huber", "eating_out")))
        val t = Rec { HttpReply(200, """{"treat":{"treat":"Coffee with [Person 1]","emoji":"☕","est_price":3,"reason":"you like it","category":"eating_out"}}""") }
        val c = CloudClient(cfg, InMemorySessionStore(fresh()), t) { now }
        val s = Treat.parse(c.invoke("suggest-treat", ask.body, Mask(db)), ask)!!
        assertFalse(t.sent[0].body, t.sent[0].body!!.contains("Anna")); assertTrue(t.sent[0].body!!.contains("[Person 1]"))
        assertEquals(setOf("surplus", "cap", "currency", "lang", "recent_merchants"), Json.parseToJsonElement(t.sent[0].body!!).jsonObject.keys)
        assertEquals("Coffee with Anna Huber", s.treat)
    }

    @Test fun onlyTheSignInThisPhoneStartedIsAccepted() {
        val t = 1_800_000_000_000L; val ok = "com.karan.finly://login-callback?code=abc"
        assertTrue(LoginRail.accepts(ok, t, t)); assertTrue(LoginRail.accepts(ok, t, t + LoginRail.WINDOW_MS))
        assertFalse(LoginRail.accepts(ok, null, t)); assertFalse(LoginRail.accepts(ok, t, t + LoginRail.WINDOW_MS + 1)); assertFalse(LoginRail.accepts(ok, t, t - 1))
        for (u in listOf("https://evil.example/login-callback?code=a", "com.karan.finly://bank-callback?code=a", "not a url %%")) assertFalse(u, LoginRail.accepts(u, t, t))
    }

    @Test fun googleSignInExchangesTheCodeWithThisPhonesVerifier() {
        val r = Rec { HttpReply(200, token) }; val c = CloudClient(cfg, InMemorySessionStore(), r) { now }
        val url = c.oauthUrl("google", PKCE.challenge("v")); assertTrue(url, "provider=google" in url && "code_challenge_method=s256" in url && "login-callback" in url)
        assertEquals("a2", c.finishOAuth("com.karan.finly://login-callback?code=abc", "v").accessToken)
        assertTrue(r.sent[0].url.endsWith("grant_type=pkce")); assertTrue(r.sent[0].body!!, "abc" in r.sent[0].body!! && "\"code_verifier\":\"v\"" in r.sent[0].body!!)
        try { c.finishOAuth("com.karan.finly://login-callback?error_description=Denied", "v"); fail() } catch (e: CloudError.Auth) { assertEquals("Denied", e.message) }
    }
}
