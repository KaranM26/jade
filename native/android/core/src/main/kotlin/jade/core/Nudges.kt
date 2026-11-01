package jade.core

import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import kotlin.math.abs
import kotlin.math.max

/**
 * H4: local notifications, the rule registry and quiet hours. Port of Nudges.swift, checked against notif_vectors.json (the real JS, in Europe/Vienna).
 * Everything here is pure: the phone's clock, zone and alarms live in the app. Native fix: the weekly nudge steps calendar weeks, so it stays 09:00 across a clock change.
 */
object Nudges {
    class Rule(val id: String, private val en: String, private val enDesc: String) { val label get() = L10n.tr(en); val desc get() = L10n.tr(enDesc) }
    val rules = listOf(
        Rule("setup_nudge", "Finish setup", "One reminder, 48 hours after you defer. Never again after that."),
        Rule("consent_expiring", "Bank access expiring", "Two reminders before your bank consent runs out, so renewing never becomes urgent."),
        Rule("cycle_start", "New cycle", "When payday lands and a fresh cycle begins."),
        Rule("weekly", "Weekly check-in", "Your safe-to-spend for the week ahead."),
        Rule("harvest", "Cycle close", "When a cycle ends and your tree banks what you saved."),
        Rule("edge", "Near the edge", "A heads-up when you’re on track to overspend."),
        Rule("upcoming", "Upcoming expense", "A reminder before a planned expense is due."),
    )

    data class Item(val id: String, val at: Long, val title: String, val body: String)

    /** `notifQuiet()`: on, 22:00–08:00 unless changed. */
    data class Quiet(val on: Boolean = true, val start: Int = 22, val end: Int = 8) {
        /** `inQuiet`: wraps midnight; start == end is no window at all. */
        fun contains(h: Int): Boolean = on && start != end && (if (start < end) h in start until end else h >= start || h < end)
        /** `applyQuiet`: a time inside the window moves to the window's end (the next one if that hour has already passed today). */
        fun apply(t: Long, zone: ZoneId): Long {
            val d = zdt(t, zone)
            if (!on || !contains(d.hour)) return t
            var out = d.withHour(end).withMinute(0).withSecond(0).withNano(0)
            if (ms(out) <= t) out = out.plusDays(1)
            return ms(out)
        }
    }

    data class Input(
        val now: Instant, val zone: ZoneId, val demo: Boolean = false, val rule: CycleRule, val viewBudget: Double, val perWeek: Double?, val days: CycleDays?,
        val spent: Double, val transactionCount: Int, val setupDeferred: String?, val banks: List<BankConnection>, val upcoming: List<Upcoming>, val currency: String, val appName: String,
    )

    const val CAP = 32
    private const val DAY = 86_400_000L

    private fun zdt(t: Long, z: ZoneId) = Instant.ofEpochMilli(t).atZone(z)
    private fun ms(d: ZonedDateTime) = d.toInstant().toEpochMilli()
    private fun stamp(s: String): Long? = try { OffsetDateTime.parse(s).toInstant().toEpochMilli() } catch (_: Exception) { CalendarDay.ofIso(s)?.let { it.serial * DAY } }

    /** `rescheduleNotifications()` minus the platform: every enabled rule, nothing within a minute of now, quiet hours applied, soonest first (rule order on a tie), at most 32. */
    fun schedule(i: Input, ruleOn: (String) -> Boolean, quiet: Quiet): List<Item> {
        if (i.demo) return emptyList()
        val now = i.now.toEpochMilli()
        return rules.filter { ruleOn(it.id) }.flatMap { r -> build(r.id, i).filter { it.at > now + 60_000 } }
            .map { it.copy(at = quiet.apply(it.at, i.zone)) }.sortedBy { it.at }.take(CAP)
    }

    fun build(id: String, i: Input): List<Item> {
        val now = i.now.toEpochMilli(); val z = i.zone; val n = i.now.atZone(z)
        val today = CalendarDay(n.year, n.monthValue, n.dayOfMonth)
        fun at(d: CalendarDay, h: Int) = ms(ZonedDateTime.of(d.year, d.month, d.day, h, 0, 0, 0, z))
        fun future(k: Int) = CycleBounds.offset(-k, i.rule, today)
        fun amt(x: Double) = i.currency + Money.num(x, 0)
        return when (id) {
            // Flow 01: exactly one nudge, 48h after the deferral; a landed rail removes the reason.
            "setup_nudge" -> {
                val t = i.setupDeferred?.let(::stamp)?.plus(48 * 3_600_000L)
                if (t == null || i.transactionCount != 0 || t <= now) emptyList()
                else listOf(Item("setup_nudge", t, L10n.tr("Still want to finish setting up?"), L10n.tr("{0} still has no spending to work with. Two minutes makes the number real.", i.appName)))
            }
            // Flow 07: T-14 and T-3 before the EARLIEST expiry, 09:00, naming that bank.
            "consent_expiring" -> {
                val soonest = i.banks.filter { !it.validUntil.isNullOrEmpty() }.minByOrNull { it.validUntil!! }
                val end = soonest?.validUntil?.let(::stamp)
                if (soonest == null || end == null || end <= now) emptyList()
                else listOf(14, 3).mapNotNull { lead ->
                    val t = ms(zdt(end - lead * DAY, z).withHour(9).withMinute(0).withSecond(0).withNano(0))
                    if (t <= now) null else Item("consent_$lead", t, L10n.tr("Bank access runs out soon"),
                        L10n.tr("{0} access runs out on {1}. Renewing takes about a minute.", soonest.bankName ?: L10n.tr("Bank"), Insights.fmtDate(soonest.validUntil!!)))
                }
            }
            "cycle_start" -> (1..2).map { k -> Item("cycle_start_$k", at(future(k).start, 9), L10n.tr("New cycle started"), L10n.tr("You’ve got about {0} to work with this cycle.", amt(max(0.0, i.viewBudget)))) }
            "weekly" -> {
                val perWeek = max(0.0, i.perWeek ?: 0.0)
                val dow = n.dayOfWeek.value % 7   // JS getDay: 0 is Sunday
                val monday = today.serial + (if ((8 - dow) % 7 == 0) 7 else (8 - dow) % 7)
                (0 until 4).map { k -> Item("weekly_$k", at(CalendarDay.ofSerial(monday + 7 * k), 9), L10n.tr("This week’s spending"), L10n.tr("{0} safe to spend this week.", amt(perWeek))) }
            }
            "harvest" -> (0..1).map { k -> Item("harvest_$k", at(future(k).end, 19), L10n.tr("Your cycle just closed"), L10n.tr("Open {0} to see how you did — and harvest your tree.", i.appName)) }
            // Only while projected to overspend. Rescheduled on every open, so it fires only once the user has gone quiet WHILE tight.
            "edge" -> {
                val d = i.days
                if (d == null || !d.isCurrent || d.left <= 1) return emptyList()
                val remaining = i.viewBudget - i.spent
                val proj = if (d.passed > 0) i.spent / d.passed * d.total else i.spent
                if (remaining >= 0 && proj <= i.viewBudget) return emptyList()
                var t = at(CalendarDay.ofSerial(today.serial + 1), 18)
                if (t <= now) t = now + 3_600_000
                val body = if (remaining < 0) L10n.tr("You’re {0} over with {1} days left — ease off where you can.", amt(abs(remaining)), d.left) else L10n.tr("{0} left for {1} days — you’re close to the edge.", amt(max(0.0, remaining)), d.left)
                listOf(Item("edge", t, L10n.tr("Watch your pace"), body))
            }
            // A planned expense: a heads-up two days before at 09:00, within three weeks.
            "upcoming" -> i.upcoming.mapNotNull { u ->
                val day = CalendarDay.ofIso(u.date)
                if (u.kind != "out" || day == null) return@mapNotNull null
                val due = at(day, 9)
                if (due <= now || due > now + 21 * DAY) return@mapNotNull null
                var t = at(CalendarDay.ofSerial(day.serial - 2), 9)
                if (t <= now) t = now + 3_600_000
                Item("bill_${u.id}", t, L10n.tr("Coming up"), L10n.tr("{0} (~{1}) is due {2}.", u.label.ifEmpty { L10n.tr("Expense") }, amt(u.amount), Insights.fmtDate(u.date)))
            }
            else -> emptyList()
        }
    }
}
