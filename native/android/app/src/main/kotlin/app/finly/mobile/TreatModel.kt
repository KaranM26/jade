package app.finly.mobile

import android.content.Context
import androidx.core.content.edit
import jade.core.CloudClient
import jade.core.JadeDB
import jade.core.Mask
import jade.core.Treat

/** The cooldown record, beside the store. A category and a timestamp, nothing personal; cleared with the store. */
class TreatStore(ctx: Context) {
    private val p = ctx.getSharedPreferences("jade.treat", 0)
    fun load(): Treat.Record? {
        val ts = p.getString("ts", null)?.toDoubleOrNull() ?: return null
        return Treat.Record(ts, p.getString("cycle_start", "")!!, p.getString("category", "")!!, p.getString("cap", null)?.toDoubleOrNull() ?: 0.0, p.getString("tagged", null))
    }
    fun save(r: Treat.Record) = p.edit { putString("ts", r.ts.toString()); putString("cycle_start", r.cycleStart); putString("category", r.category); putString("cap", r.cap.toString()); putString("tagged", r.tagged) }
    fun clear() = p.edit { clear() }
}

/** Who picks the treat: `suggest-treat` only (Karan, 2026-11-01), no on-device model. iOS asks Apple's model first. An unanswered ask arms no cooldown. */
object TreatModel {
    /** Signed out, nothing is asked. Names and categories only, through the mask. A failure is simply no treat. */
    fun suggest(client: CloudClient, db: JadeDB, ask: Treat.Ask): Treat.Suggestion? {
        if (client.currentSession() == null) return null
        return try { Treat.parse(client.invoke("suggest-treat", ask.body, Mask(db)), ask) } catch (_: Exception) { null }
    }
}
