package app.finly.mobile

import android.content.Context
import androidx.core.content.edit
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

/**
 * Who picks the treat. shortcut: nobody yet. iOS asks Apple's on-device model, then `suggest-treat` when signed in. Android uses `suggest-treat` only (Karan, 2026-11-01),
 * wired in the cloud step; no on-device model. Until then the gate runs and no card can appear: an unanswered ask arms no cooldown.
 */
object TreatModel { suspend fun suggest(ask: Treat.Ask): Treat.Raw? = null }
