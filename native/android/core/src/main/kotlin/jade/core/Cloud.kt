package jade.core

import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put

/** A dependency-free client for Supabase Auth (GoTrue) and edge functions. Blocking: callers are on a background dispatcher. Port of Cloud.swift. */
data class SupabaseConfig(val url: String, val anonKey: String) {
    val bankCallbackUrl get() = "$url/functions/v1/bank-callback"
    companion object { val production = SupabaseConfig("https://agdzhjmtainufezpgamx.supabase.co", "sb_publishable_7Bel1_phInNB6KsQ2oSW_Q_apXG2B9_") }
}

@Serializable data class CloudSession(val accessToken: String, val refreshToken: String, val expiresAtMs: Long, val userID: String, val email: String? = null)

interface SessionStore { fun load(): CloudSession?; fun save(s: CloudSession); fun clear() }
class InMemorySessionStore(private var s: CloudSession? = null) : SessionStore {
    override fun load() = s; override fun save(s: CloudSession) { this.s = s }; override fun clear() { s = null }
}

data class GateDenial(val reason: String, val tier: String? = null, val remaining: Int? = null, val feature: String? = null, val resets: String? = null)
sealed class CloudError(message: String) : Exception(message) {
    object NotSignedIn : CloudError("not signed in") { private fun readResolve(): Any = NotSignedIn }
    class Http(val status: Int, val body: String) : CloudError("HTTP $status")
    class Auth(message: String) : CloudError(message)
    class Gate(val denial: GateDenial) : CloudError(denial.reason)
    class Server(message: String) : CloudError(message)
    class Decoding(message: String) : CloudError(message)
    class Network(message: String) : CloudError(message)
}

class HttpRequest(val url: String, val headers: Map<String, String>, val body: String?)
class HttpReply(val status: Int, val body: String)
fun interface Transport { fun send(r: HttpRequest): HttpReply }

/** No cookies, no cache. An error status still has a body: GoTrue's message lives there. */
object UrlConnectionTransport : Transport {
    override fun send(r: HttpRequest): HttpReply {
        val c = URL(r.url).openConnection() as HttpURLConnection
        try {
            c.requestMethod = "POST"; c.useCaches = false; c.connectTimeout = 15_000; c.readTimeout = 60_000; c.instanceFollowRedirects = false
            r.headers.forEach { (k, v) -> c.setRequestProperty(k, v) }
            if (r.body != null) { c.doOutput = true; c.outputStream.use { it.write(r.body.toByteArray()) } }
            val status = c.responseCode
            val out = ByteArrayOutputStream()
            (if (status >= 400) c.errorStream else c.inputStream)?.use { it.copyTo(out) }
            return HttpReply(status, out.toString("UTF-8"))
        } finally { c.disconnect() }
    }
}

class CloudClient(private val config: SupabaseConfig, private val store: SessionStore, private val transport: Transport = UrlConnectionTransport, private val now: () -> Long = System::currentTimeMillis) {
    private var cached: CloudSession? = null
    private var loaded = false
    private val lenient = Json { ignoreUnknownKeys = true }

    /** Loads from the store once, then answers from memory. An unreadable stored session is no session. */
    @Synchronized fun currentSession(): CloudSession? {
        if (!loaded) { cached = try { store.load() } catch (_: Exception) { null }; loaded = true }
        return cached
    }
    @Synchronized private fun remember(s: CloudSession?) { cached = s; loaded = true; if (s != null) store.save(s) else try { store.clear() } catch (_: Exception) {} }

    fun signIn(email: String, password: String): CloudSession =
        decodeSession(send(tokenRequest("password", mapOf("email" to email, "password" to password)))).also(::remember)

    /** The display name goes in the user's metadata. Null when the project wants the address confirmed first: there is no session yet. */
    fun signUp(email: String, password: String, name: String): CloudSession? {
        val body = buildJsonObject { put("email", email); put("password", password); put("data", buildJsonObject { put("display_name", name) }) }
        val r = send(HttpRequest("${config.url}/auth/v1/signup", mapOf("apikey" to config.anonKey, "Content-Type" to "application/json"), body.toString()))
        if (r.status == 422) throw CloudError.Auth(authMessage(r.body))   // the server's own reason: weak password, address already registered
        if (r.status in 200..299 && parse(r.body)?.get("access_token") == null) return null
        return decodeSession(r).also(::remember)
    }

    fun oauthUrl(provider: String, challenge: String) = "${config.url}/auth/v1/authorize?provider=$provider&redirect_to=" + URLEncoder.encode(LOGIN_CALLBACK, "UTF-8") + "&code_challenge=$challenge&code_challenge_method=s256"

    /** Either shape the web's handler accepts: a PKCE `?code=`, or an implicit `#access_token=…&refresh_token=…` (the refresh token is traded for a full session). */
    fun finishOAuth(callback: String, verifier: String): CloudSession {
        fun pairs(s: String?) = s.orEmpty().split("&").filter { '=' in it }.associate { it.substringBefore("=") to java.net.URLDecoder.decode(it.substringAfter("="), "UTF-8") }
        val frag = callback.substringAfter("#", ""); val q = pairs(callback.substringBefore("#").substringAfter("?", "")); val f = pairs(frag)
        (q["error_description"] ?: f["error_description"])?.let { throw CloudError.Auth(it) }
        val code = q["code"]; val rt = f["refresh_token"]
        val req = if (!code.isNullOrEmpty()) tokenRequest("pkce", mapOf("auth_code" to code, "code_verifier" to verifier))
            else if (!rt.isNullOrEmpty()) tokenRequest("refresh_token", mapOf("refresh_token" to rt))
            else throw CloudError.Auth(L10n.tr("Sign-in returned no session."))
        return decodeSession(send(req)).also(::remember)
    }

    /** Clears the session first: a failed logout call must never leave the app looking signed in. */
    fun signOut() {
        val token = currentSession()?.accessToken
        remember(null)
        if (token != null) try { send(HttpRequest("${config.url}/auth/v1/logout", mapOf("Authorization" to "Bearer $token", "apikey" to config.anonKey), "")) } catch (_: Exception) {}
    }

    /** Refreshes when the token expires within 60 s. */
    fun validAccessToken(): String {
        val s = currentSession() ?: throw CloudError.NotSignedIn
        return if (s.expiresAtMs - now() > 60_000) s.accessToken else refresh(s).accessToken
    }

    /** A4: while set, every function is answered on the phone. Nothing is sent. */
    @Volatile var demo: ((String, JsonElement) -> String)? = null

    /** POST to a function. One retry after a forced refresh on 401, never more, so a broken function cannot spin in a refresh loop. */
    fun invoke(function: String, body: JsonElement): String {
        demo?.let { return it(function, body) }
        val token = validAccessToken()
        var r = send(functionRequest(function, body, token))
        if (r.status == 401) r = send(functionRequest(function, body, refresh(currentSession() ?: throw CloudError.NotSignedIn).accessToken))
        if (r.status !in 200..299) throw CloudError.Http(r.status, r.body)
        return r.body
    }

    /** `invoke` through the privacy layer: the body leaves masked, the reply comes back unmasked. */
    fun invoke(function: String, body: JsonElement, masking: Mask): String = if (demo != null) invoke(function, body) else masking.unmaskBody(invoke(function, masking.mask(body)))

    private fun refresh(s: CloudSession): CloudSession = try {
        decodeSession(send(tokenRequest("refresh_token", mapOf("refresh_token" to s.refreshToken)))).also(::remember)
    } catch (e: CloudError.Auth) { remember(null); throw e }

    private fun tokenRequest(grant: String, body: Map<String, String>) = HttpRequest("${config.url}/auth/v1/token?grant_type=$grant",
        mapOf("apikey" to config.anonKey, "Content-Type" to "application/json"), JsonObject(body.mapValues { JsonPrimitive(it.value) }).toString())
    private fun functionRequest(fn: String, body: JsonElement, token: String) = HttpRequest("${config.url}/functions/v1/$fn",
        mapOf("Authorization" to "Bearer $token", "apikey" to config.anonKey, "Content-Type" to "application/json"), body.toString())
    private fun send(r: HttpRequest): HttpReply = try { transport.send(r) } catch (e: CloudError) { throw e } catch (e: Exception) { throw CloudError.Network(e.message ?: "network") }
    private fun parse(s: String) = try { Json.parseToJsonElement(s) as? JsonObject } catch (_: Exception) { null }

    @Serializable private class GoTrueUser(val id: String, val email: String? = null)
    @Serializable private class GoTrueToken(val access_token: String, val refresh_token: String, val expires_in: Double? = null, val expires_at: Double? = null, val user: GoTrueUser? = null)
    @Serializable private class GoTrueError(val error: String? = null, val error_description: String? = null, val msg: String? = null)

    private fun authMessage(body: String): String {
        val e = try { lenient.decodeFromString(GoTrueError.serializer(), body) } catch (_: Exception) { null }
        return e?.error_description ?: e?.msg ?: e?.error ?: L10n.tr("Sign-in failed")
    }

    private fun decodeSession(r: HttpReply): CloudSession {
        if (r.status !in 200..299) {
            if (r.status == 400 || r.status == 401) throw CloudError.Auth(authMessage(r.body))
            throw CloudError.Http(r.status, r.body)
        }
        val b = try { lenient.decodeFromString(GoTrueToken.serializer(), r.body) } catch (e: Exception) { throw CloudError.Decoding("token response") }
        val u = b.user ?: throw CloudError.Decoding("token response missing user")
        val at = b.expires_at?.let { (it * 1000).toLong() } ?: b.expires_in?.let { now() + (it * 1000).toLong() } ?: (now() + 3_600_000)
        return CloudSession(b.access_token, b.refresh_token, at, u.id, u.email)
    }

    companion object { const val LOGIN_CALLBACK = "com.karan.finly://login-callback" }
}

/** A6: whether a URL opened into the app is the sign-in this phone started. Anything else is ignored, so a stray link can never sign anyone in; PKCE then makes a planted code useless without this phone's verifier. */
object LoginRail {
    const val WINDOW_MS = 15 * 60 * 1000L
    fun accepts(url: String, startedAtMs: Long?, nowMs: Long): Boolean {
        val u = try { java.net.URI(url) } catch (_: Exception) { return false }
        return startedAtMs != null && u.scheme?.lowercase() == "com.karan.finly" && u.host?.lowercase() == "login-callback" && nowMs - startedAtMs in 0..WINDOW_MS
    }
}

/** index.html's `PW_RULES`, plus the symbol Supabase Auth also requires (its error names exactly this set; index.html lacks it). */
object PasswordRules {
    private const val SYMBOLS = "!@#$%^&*()_+-=[]{};\\':\"|<>?,./`~"
    val all: List<Pair<String, (String) -> Boolean>> = listOf(
        "At least 8 characters" to { p: String -> p.length >= 8 }, "One capital letter" to { p: String -> p.any { it in 'A'..'Z' } },
        "One lowercase letter" to { p: String -> p.any { it in 'a'..'z' } }, "One number" to { p: String -> p.any { it in '0'..'9' } },
        "One symbol" to { p: String -> p.any { it in SYMBOLS } })
    fun ok(p: String) = all.all { it.second(p) }
}

/** RFC 7636 with S256, as supabase-js does it. */
object PKCE {
    private val enc = Base64.getUrlEncoder().withoutPadding()
    fun verifier(): String = ByteArray(32).also { SecureRandom().nextBytes(it) }.let(enc::encodeToString)
    fun challenge(v: String): String = enc.encodeToString(MessageDigest.getInstance("SHA-256").digest(v.toByteArray()))
}
