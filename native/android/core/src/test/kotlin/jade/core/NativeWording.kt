package jade.core

/**
 * Package B (D-engineering-5 + D-research-1, 2026-11-25): native says some things in plainer words than the frozen web,
 * which the JS vectors still record. Each rule maps the web's line to the native one; amounts, order and timing are untouched.
 * The same rules as NativeWording.swift.
 */
object NativeWording {
    private fun sub(re: String, s: String, f: (List<String>) -> String): String? = Regex("^$re$").find(s)?.let { f(it.groupValues) }

    fun recap(s: String): String = when (s) {
        "You may have missed" -> "Worth a look"
        "The series" -> "Your streak"
        "One cycle at or under." -> "One cycle within budget."
        else -> sub("""(.+) appeared (\d+) times — (.+)""", s) { "${it[1]} charged you ${it[2]} times — ${it[3]}" }
            ?: sub("""Streak reset\. Best so far: (\d+)\.""", s) { if (it[1] == "1") "New start. Your best is one cycle." else "New start. Your best is ${it[1]} cycles." }
            ?: sub("""(\d+) cycles in a row at or under\.""", s) { "${it[1]} cycles in a row within budget." }
            ?: sub("""(.+) under budget\. Your tree banked it\.""", s) { "${it[1]} under budget." }
            ?: s
    }

    /** A reset already names the best, so its "Best run" sub-line goes. */
    fun recapSub(sub: String, line: String) = if (line.startsWith("Streak reset")) "" else sub

    /** A notification body: no amount worked out days before it fires. */
    fun nudge(s: String): String =
        sub(""".+ to work with this cycle\.""", s) { "A new cycle started. See what’s safe to spend." }
            ?: sub(""".+ safe to spend this week\.""", s) { "See what’s safe to spend this week." }
            ?: sub("""You’re .+ over with \d+ days left — ease off where you can\.""", s) { "You’re over budget this cycle — ease off where you can." }
            ?: sub(""".+ left for \d+ days — you’re close to the edge\.""", s) { "You’re close to the edge this cycle. See what’s left." }
            ?: s

    /** While Overview's usual-pace card has history, native drops the web's straight even-pace insight (X4). */
    fun usualPace(db: JadeDB, today: CalendarDay): Boolean {
        val d = CycleDays.of(CycleBounds.offset(0, db.cycleRule, today), true, today)
        return Pace.card(db.transactions, d, Pace.typicalCurve(db.transactions, db.cycleRule, today), db.profile?.currency) != null
    }
}
