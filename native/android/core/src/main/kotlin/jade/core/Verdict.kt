package jade.core

import java.time.Instant
import java.time.OffsetDateTime
import kotlin.math.floor
import kotlin.math.max

// Which form of "can I spend this, right now?" to say, and whether it is safe to say it at all.
// Port of Verdict.swift and Consent.swift, checked against hero_vectors.json.

const val HERO_PER_DAY_FLOOR = 3.0
const val HERO_EVENING_HOUR = 17

enum class HeroMood {
    shape, verdict, over;

    companion object {
        fun of(days: CycleDays?, remaining: Double, currency: String? = null): HeroMood {
            if (days == null || !days.isCurrent) return shape
            if (remaining < 0) return over
            if (days.passed <= 3) return shape   // payday wants the month's shape
            if (remaining / max(days.left, 1) < FX.threshold(HERO_PER_DAY_FLOOR, currency)) return shape
            return verdict
        }
    }
}

enum class HeroEmphasis {
    perDay, today;

    companion object {
        /** `hour` is the LOCAL hour, passed in so the decision can be checked against a vector. */
        fun of(days: CycleDays, hour: Int) = if (hour >= HERO_EVENING_HOUR || days.isLastDay) today else perDay
    }
}

data class Freshness(val state: State, val since: String?, val source: Source?, val bank: String?) {
    enum class State { empty, fresh, stale }
    enum class Source { bank, file }

    companion object {
        const val BANK_STALE_DAYS = 7
        const val FILE_STALE_DAYS = 14

        fun evaluate(transactions: List<Transaction>, banks: List<BankConnection>, now: Instant): Freshness {
            if (transactions.isEmpty()) return Freshness(State.empty, null, null, null)
            // The STALEST connection dates the number.
            val oldest = banks.filter { !it.lastSynced.isNullOrEmpty() }.minByOrNull { it.lastSynced!! }
            val everBank = banks.isNotEmpty()
            val syncAge = oldest?.lastSynced?.let(::isoInstant)?.let { wholeDays(it, now) }
            val newest = transactions.maxOf { it.date }
            val txAge = CalendarDay.ofIso(newest)?.let { wholeDays(Instant.ofEpochSecond(it.serial * 86_400L), now) }
            // A connection that has NEVER synced is stale: no sync date is not evidence of a recent one.
            // ...and that holds beside a bank that did sync (X8, 2026-11-24): the never-synced one names the banner
            val never = banks.firstOrNull { it.lastSynced.isNullOrEmpty() }
            if (everBank && (never != null || syncAge == null || syncAge > BANK_STALE_DAYS)) {
                val byNever = never != null && syncAge != null && syncAge <= BANK_STALE_DAYS   // only the never-synced bank makes it stale
                return Freshness(State.stale, if (byNever) null else oldest?.lastSynced?.take(10), Source.bank, if (byNever) never?.bankName else oldest?.bankName)
            }
            if (!everBank && txAge != null && txAge > FILE_STALE_DAYS) return Freshness(State.stale, newest, Source.file, null)
            return Freshness(State.fresh, newest.ifEmpty { null }, if (everBank) Source.bank else Source.file, oldest?.bankName)
        }

        internal fun wholeDays(from: Instant, to: Instant): Int = floor((to.toEpochMilli() - from.toEpochMilli()) / 86_400_000.0).toInt()

        internal fun isoInstant(s: String): Instant? =
            try { OffsetDateTime.parse(s).toInstant() }
            catch (_: Exception) { CalendarDay.ofIso(s)?.let { Instant.ofEpochSecond(it.serial * 86_400L) } }
    }
}

object Lapse {
    const val LAPSE_DAYS = 30
    const val VERY_OLD_DAYS = 180

    /** Whole cycles, as the user experiences the gap. The current, unclosed cycle is not "missed". */
    fun cyclesMissed(since: String?, rule: CycleRule, today: CalendarDay): Int {
        if (since.isNullOrEmpty()) return 0
        var n = 0
        for (o in 0 until 24) {
            if (CycleBounds.offset(o, rule, today).start.iso <= since) break
            n += 1
        }
        return max(0, n - 1)
    }

    data class State(val since: String, val days: Int, val missed: Int, val veryOld: Boolean, val source: Freshness.Source?, val bank: String?)

    fun state(f: Freshness, rule: CycleRule, today: CalendarDay): State? {
        if (f.state != Freshness.State.stale) return null
        val since = f.since ?: return null
        val s = CalendarDay.ofIso(since.take(10)) ?: return null
        val days = today.serial - s.serial
        val missed = cyclesMissed(since, rule, today)
        if (days <= LAPSE_DAYS && missed < 1) return null
        return State(s.iso, days, missed, days > VERY_OLD_DAYS, f.source, f.bank)
    }
}

/** Bank consent runs out 90 days at a time. The EARLIEST expiry wins and names its own bank. */
data class Consent(val state: State, val bank: String?, val date: String, val days: Int,
                   /** The consent session being renewed, and its bank's country: what Reconnect needs (Security, 2026-11-24). */
                   val sessionId: String? = null, val country: String? = null) {
    enum class State { warning, expired }

    /** Reconnect only in the last week or once it has run out: the old session still fills a cap slot (Security's rule). */
    val offersReconnect: Boolean get() = (state == State.expired || days <= RECONNECT_WITHIN_DAYS) && bank != null

    companion object {
        const val WARN_WITHIN_DAYS = 14
        const val RECONNECT_WITHIN_DAYS = 7

        fun evaluate(banks: List<BankConnection>, now: Instant): Consent? {
            val soonest = banks.filter { !it.validUntil.isNullOrEmpty() }.minByOrNull { it.validUntil!! } ?: return null
            val until = soonest.validUntil!!
            val at = Freshness.isoInstant(until) ?: return null
            // `Math.round`: a half goes UP, not away from zero.
            val days = floor((at.toEpochMilli() - now.toEpochMilli()) / 86_400_000.0 + 0.5).toInt()
            val date = until.take(10)
            if (days < 0) return Consent(State.expired, soonest.bankName, date, days, soonest.sessionId, soonest.bankCountry)
            if (days > WARN_WITHIN_DAYS) return null
            return Consent(State.warning, soonest.bankName, date, days, soonest.sessionId, soonest.bankCountry)
        }
    }
}
