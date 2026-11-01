package jade.core

/** H6: what Jade says in a sentence, for the widget and shortcuts. Port of Voice.swift: it opens the store and says what the hero says, so there is no blob that can go stale. */
object Voice {
    enum class Closed { noData, locked }
    fun closed(c: Closed, app: String) = when (c) {
        Closed.noData -> L10n.tr("There’s no budget to read yet. Open {0} once to set it up, then ask me again.", app)
        // A2: the owner chose a lock, so nothing outside the app may walk round it
        Closed.locked -> L10n.tr("{0} is locked. Open it to see your numbers.", app)
    }

    fun safeToSpend(m: OverviewModel, app: String): String {
        m.lapse?.let { l -> return L10n.tr("Your numbers haven’t been updated since {0}. Open {1} to bring them up to date.", day(l.since)?.let(DayText::long) ?: "a while", app) }
        val left = m.remaining; val d = m.days.left
        val line = when {
            left <= 0 -> if (left == 0.0) L10n.tr("Your budget for this cycle is used up, with {0} to go.", days(d)) else L10n.tr("You’re {0} over budget, with {1} to go.", Money.text(-left, m.currency), days(d))
            m.days.isLastDay -> L10n.tr("{0} left, and today is the last day of this cycle.", Money.text(left, m.currency))
            else -> L10n.tr("{0} left for {1}, about {2} a day.", Money.text(left, m.currency), days(d), Money.text(m.perDay, m.currency))
        }
        val asOf = m.freshness.takeIf { it.state == Freshness.State.stale }?.since?.let(::day)
        return line + (asOf?.let { L10n.tr(" That’s as of {0}.", DayText.long(it)) } ?: "")
    }

    private fun day(s: String) = CalendarDay.ofIso(s.take(10))
    private fun days(n: Int) = if (n == 1) L10n.tr("1 day") else L10n.tr("{0} days", n)
}
