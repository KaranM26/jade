package jade.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** B4's AI path (`handleStatementFiles` to `parse-statement`). The text was read and redacted on the phone; it leaves through a Mask that REQUIRES the name tagger. Port of StatementImport.swift's last part. */
object StatementReader {
    /** Redacted statements packed into as few requests as possible (~40k characters each, at most 4), as the web does; null when there is too much for one import. */
    fun batches(texts: List<String>): List<String>? {
        val out = arrayListOf<String>(); var cur = ""
        for (t in texts) {
            if (cur.isNotEmpty() && cur.length + t.length > 40_000) { out.add(cur); cur = "" }
            cur += (if (cur.isEmpty()) "" else "\n\n----- NEXT STATEMENT -----\n\n") + t
        }
        if (cur.isNotEmpty()) out.add(cur)
        return if (out.size > 4) null else out.map { it.take(45_000) }
    }

    /** The parsed statement as mapper rows, signed: minus out, plus in. Preview with `signsKnown`. Money in is kept; it is the income. */
    fun rows(data: String, today: CalendarDay): List<List<String>> {
        val o = try { JadeDB.json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null } ?: throw CloudError.Decoding("The statement reader sent back something unreadable")
        fun str(j: JsonObject, k: String) = (j[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
        val error = str(o, "error")
        if (error == "gate") (o["gate"] as? JsonObject)?.let { g -> str(g, "reason")?.let { r -> throw CloudError.Gate(GateDenial(r, str(g, "tier"), (g["remaining"] as? JsonPrimitive)?.doubleOrNull?.toInt(), str(g, "feature"), str(g, "resets"))) } }
        if (error != null) throw CloudError.Server(error)
        val list = (o["transactions"] as? JsonArray).orEmpty().map { it as? JsonObject ?: throw CloudError.Decoding("The statement reader sent back something unreadable") }
            .filter { ((it["amount"] as? JsonPrimitive)?.takeIf { p -> !p.isString }?.doubleOrNull ?: 0.0) != 0.0 }
        if (list.isEmpty()) throw CloudError.Server(L10n.tr("No transactions found in the selected statements"))
        return listOf(listOf("Date", "Merchant", "Amount")) + list.map { t ->
            val a = (t["amount"] as JsonPrimitive).doubleOrNull!!
            listOf(str(t, "date") ?: today.iso, str(t, "merchant").orEmpty().take(80), JSNumber.string(Math.abs(a) * if (str(t, "direction") == "in") 1 else -1))
        }
    }

    fun parse(texts: List<String>, country: String?, client: CloudClient, db: JadeDB?, tagger: (String) -> List<IntRange>, today: CalendarDay = CalendarDay.today()): List<List<String>> {
        val b = batches(texts) ?: throw CloudError.Server(L10n.tr("Too many pages for one import. Try fewer files at a time."))
        val body = buildJsonObject {
            putJsonArray("texts") { b.forEach { add(JsonPrimitive(it)) } }
            country?.let { c -> put("country", Onboarding.countries.firstOrNull { it.first == c }?.second ?: c) }
        }
        return rows(client.invoke("parse-statement", body, Mask(db, b, tagger = tagger)), today)
    }
}
