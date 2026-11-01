package app.finly.mobile

import jade.core.FXConvert
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Fetched once per run of the app and kept; a failure is not kept, so the next conversion asks again. Null means the static table. A bare GET: nothing but the URL. */
object FXRates {
    @Volatile private var live: Map<String, Double>? = null
    suspend fun current(): Map<String, Double>? {
        live?.let { return it }
        return withContext(Dispatchers.IO) { try { FXConvert.liveMap(get())?.also { live = it } } catch (_: Exception) { null } }
    }
    private fun get(): String {
        val c = URL(FXConvert.RATES_URL).openConnection() as HttpURLConnection
        try {
            c.requestMethod = "GET"; c.useCaches = false; c.connectTimeout = 10_000; c.readTimeout = 10_000
            if (c.responseCode !in 200..299) throw java.io.IOException("HTTP ${c.responseCode}")
            return c.inputStream.bufferedReader().readText()
        } finally { c.disconnect() }
    }
}
