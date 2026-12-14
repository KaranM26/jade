package jade.core

import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.StructureKind
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject

/**
 * The decrypted store. Only the Overview spine's tables are decoded; the rest stay in `plaintext`, which
 * future writes edit directly so a table this type has no model for round-trips unchanged.
 */
class JadeDB private constructor(
    val profiles: List<Profile>, val transactions: List<Transaction>, val incomes: List<IncomeEntry>,
    val bankConnections: List<BankConnection>, val customCategories: List<CustomCategory>,
    val plaintext: ByteArray,
    /** Unreadable rows per table: skipped rather than fatal, but counted, so the UI can say so. */
    val skipped: Map<String, Int>,
) {
    val profile: Profile? get() = profiles.firstOrNull()
    // the legacy keys (gambling, gaming) always count, so old rows and receipt lines never vanish from a total
    val categoryKeys: List<String> get() = (Categories.counted + customCategories.map { it.key }).distinct()
    /** What a category picker offers: everything counted except the legacy keys, which left the standard set. */
    val pickerKeys: List<String> get() = categoryKeys.filter { it !in Categories.legacy }
    val cycleRule: CycleRule get() = Payday.rule(profile, incomes)

    companion object {
        internal val json = Json { ignoreUnknownKeys = true; explicitNulls = false; encodeDefaults = true }

        /** `emptyDB()`'s shape: every table present and empty, and no profile. */
        fun empty(): JadeDB = of(
            ("""{"profiles":[],"transactions":[],"incomes":[],"pantry_items":[],"custom_categories":[],""" +
                """"holdings":[],"bank_connections":[],"subscription_overrides":[],"watchlist":[],"debts":[],""" +
                """"upcoming":[],"pf_reviews":[],"cycle_history":[],"price_targets":[],"reconcile_declined":[],"receipt_lines":[]}""")
                .toByteArray(Charsets.UTF_8),
        )

        /**
         * kotlinx reads a quoted "12" as a number and "true" as a boolean; Swift's JSONDecoder refuses both. Without
         * this the same row counts towards a total here and is skipped on iOS, so one backup gives two totals.
         */
        @OptIn(ExperimentalSerializationApi::class)
        private fun requireTyped(d: SerialDescriptor, e: JsonElement) {
            when (d.kind) {
                PrimitiveKind.DOUBLE, PrimitiveKind.FLOAT, PrimitiveKind.INT, PrimitiveKind.LONG, PrimitiveKind.BOOLEAN ->
                    require(e === JsonNull || (e is JsonPrimitive && !e.isString)) { "${d.serialName} is quoted" }
                StructureKind.CLASS -> (e as? JsonObject)?.let { o ->
                    for (i in 0 until d.elementsCount) o[d.getElementName(i)]?.let { requireTyped(d.getElementDescriptor(i), it) }
                }
                StructureKind.LIST -> (e as? JsonArray)?.forEach { requireTyped(d.getElementDescriptor(0), it) }
                else -> {}
            }
        }

        /** A table only one module reads, decoded on demand with the same strictness: a bad row is skipped, as Failable does on iOS. */
        internal fun <T> rows(plaintext: ByteArray, name: String, s: DeserializationStrategy<T>): List<T> =
            ((json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get(name) as? JsonArray).orEmpty()
                .mapNotNull { r -> try { requireTyped(s.descriptor, r); json.decodeFromJsonElement(s, r) } catch (_: Exception) { null } }

        fun of(plaintext: ByteArray): JadeDB {
            val o = json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)).jsonObject
            val skipped = mutableMapOf<String, Int>()
            fun <T> table(name: String, s: DeserializationStrategy<T>): List<T> {
                // Absent or null is an empty table. Anything else is not a Jade store, and reading it as
                // empty would let the next write erase it.
                val e = o[name]
                if (e == null || e is JsonNull) return emptyList()
                val rows = e as? JsonArray ?: throw IllegalArgumentException("table $name is not an array")
                val good = rows.mapNotNull { r -> try { requireTyped(s.descriptor, r); json.decodeFromJsonElement(s, r) } catch (_: Exception) { null } }
                if (good.size < rows.size) skipped[name] = rows.size - good.size
                return good
            }
            return JadeDB(
                table("profiles", Profile.serializer()), table("transactions", Transaction.serializer()),
                table("incomes", IncomeEntry.serializer()), table("bank_connections", BankConnection.serializer()),
                table("custom_categories", CustomCategory.serializer()), plaintext, skipped,
            )
        }
    }
}
