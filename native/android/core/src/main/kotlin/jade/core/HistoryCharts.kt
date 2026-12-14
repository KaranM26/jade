package jade.core

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max

/** History's charts (E1) and By Merchant. Ports of HistoryCharts.swift and MerchantSpend.swift, compared with the real Swift in DifferentialTest. */
object HistoryCharts {
    /** `donutDrill`: one slice's transactions in that cycle, newest first. */
    fun drill(slice: History.Slice, db: JadeDB, offset: Int, today: CalendarDay): List<Transaction> {
        val keys = (slice.keys ?: listOfNotNull(slice.key)).toSet()
        return History.transactions(db, offset, today).filter { it.excluded != true && it.category in keys }
    }

    enum class Range(val byMonth: Boolean) { week(false), month(false), sixMonths(true), year(true) }
    data class Bucket(val short: String, val label: String, val start: String, val end: String, val total: Int)
    data class Spending(val range: Range, val buckets: List<Bucket>) {
        val total: Int get() = buckets.sumOf { it.total }
        val average: Double get() = if (buckets.isEmpty()) 0.0 else total.toDouble() / buckets.size
    }

    private val weekdaysEn = listOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")
    private val weekdaysDe = listOf("Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag")
    private val monthsEn = listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December")
    private val monthsDe = listOf("Jänner", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember")
    internal fun monthName(m: Int) = (if (L10n.isGerman) monthsDe else monthsEn)[m - 1]
    private fun js(x: Double) = floor(x + 0.5).toInt()

    /** Days ending today, or calendar months ending this one. Signed: money back nets out. */
    fun spending(range: Range, transactions: List<Transaction>, today: CalendarDay): Spending {
        val counted = transactions.filter { it.excluded != true }
        val buckets = mutableListOf<Bucket>()
        if (range.byMonth) {
            val n = if (range == Range.year) 12 else 6
            for (i in n - 1 downTo 0) {
                val first = CalendarDay.rolled(today.year, today.month - i, 1)
                val last = CalendarDay.rolled(first.year, first.month + 1, 0)
                val ym = first.iso.take(7)
                buckets.add(Bucket(DayText.monthShort(first.month), "${monthName(first.month)} ${first.year}", first.iso, last.iso, js(counted.filter { it.date.take(7) == ym }.fold(0.0) { a, t -> a + t.amount })))
            }
        } else {
            val n = if (range == Range.week) 7 else 30
            for (i in n - 1 downTo 0) {
                val d = CalendarDay.ofSerial(today.serial - i)
                val wd = (if (L10n.isGerman) weekdaysDe else weekdaysEn)[Math.floorMod(d.serial + 4, 7)]
                buckets.add(Bucket(if (range == Range.week) wd.take(if (L10n.isGerman) 2 else 3) else "${d.day}",
                    if (L10n.isGerman) "$wd, ${d.day}. ${monthName(d.month)}" else "$wd, ${d.day} ${monthName(d.month)}", d.iso, d.iso, js(counted.filter { it.date == d.iso }.fold(0.0) { a, t -> a + t.amount })))
            }
        }
        return Spending(range, buckets)
    }

    /** What was spent and received in one bar's range, newest first. */
    data class Period(val expenses: List<Transaction>, val incomes: List<IncomeEntry>) {
        val spent: Double get() = expenses.fold(0.0) { a, t -> a + t.amount }
        val received: Double get() = incomes.fold(0.0) { a, e -> a + e.amount }
    }
    fun period(b: Bucket, tx: List<Transaction>, inc: List<IncomeEntry>) = Period(
        tx.filter { it.excluded != true && it.date >= b.start && it.date <= b.end }.sortedByDescending { it.date },
        inc.filter { it.excluded != true && it.date >= b.start && it.date <= b.end }.sortedByDescending { it.date })

    /** `hasData`: anything imported in this cycle, either side. A cycle with none is unknown, not a loss. */
    data class CycleColumn(val offset: Int, val label: String, val spent: Double, val income: Int, val outflow: Int, val saved: Double, val hasData: Boolean,
        /** D-founder-24: the out side split by group (the month chart's stacked bar). */
        val bills: Double = 0.0, val everyday: Double = 0.0)
    sealed interface Verdict { data class Steady(val c: String) : Verdict; data class Rose(val c: String, val a: Double) : Verdict; data class Fell(val c: String, val a: Double) : Verdict }
    data class Comparison(val keys: List<String>, val labels: Map<String, String>, val series: Map<String, List<Int>>, val verdict: Verdict?)
    data class Cycles(val columns: List<CycleColumn>, val comparison: Comparison) {
        private val done get() = columns.dropLast(1).filter { it.hasData }
        val kept: Boolean get() = done.fold(0.0) { a, c -> a + c.saved } >= 0
        val doneCount: Int get() = done.size
        val keptTotal: Double get() = done.fold(0.0) { a, c -> a + c.saved }
    }

    private val shortMonths = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec")

    fun cycles(db: JadeDB, today: CalendarDay, currentLabel: String = "Current"): Cycles? {
        val p = db.profile ?: return null
        val b = Budget.of(p)
        val cats = chartCategories(db, b)
        val order = cats.map { it.first }; val names = cats.reversed().toMap()
        val rule = db.cycleRule
        val columns = mutableListOf<CycleColumn>(); val per = mutableListOf<Map<String, Double>>()
        for (offset in History.CYCLES_SHOWN - 1 downTo 0) {
            val bounds = CycleBounds.offset(offset, rule, today)
            val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
            val fixedOut = 0.0   // ledger (D-founder-24): left over = in - out; the plan is never subtracted
            val saved = floor((t.income - fixedOut - t.spent) * 100 + 0.5) / 100
            val s = bounds.start
            val label = if (offset == 0) currentLabel else if (L10n.isGerman) DayText.dm(s) else "${shortMonths[s.month - 1]} ${s.day}"
            var bills = 0.0; var everyday = 0.0
            for ((k, v) in t.byCategory) if (Categories.group(k, p.categoryGroups) == Categories.Group.BILLS) bills += v else everyday += v
            columns.add(CycleColumn(offset, label, t.spent, js(t.income), js(t.spent + fixedOut), saved,
                db.incomes.any { it.excluded != true && bounds.contains(it.date) } || db.transactions.any { it.excluded != true && bounds.contains(it.date) },
                cents(bills), cents(everyday)))
            per.add(t.byCategory)
        }
        val all = hashMapOf<String, Double>()
        for (c in per) for (k in order) all[k] = (all[k] ?: 0.0) + (c[k] ?: 0.0)
        val keys = order.withIndex().filter { (all[it.value] ?: 0.0) > 0 }.sortedWith(compareByDescending<IndexedValue<String>> { all[it.value]!! }.thenBy { it.index }).take(6).map { it.value }
        // how the biggest moved between the two most recent COMPLETE cycles, never against the current one
        var verdict: Verdict? = null
        keys.firstOrNull()?.let { k ->
            val cur = per[per.size - 2][k] ?: 0.0; val prev = per[per.size - 3][k] ?: 0.0; val d = cur - prev; val name = names[k] ?: k
            verdict = if (abs(d) < max(FX.threshold(10.0, p.currency), prev * 0.08)) Verdict.Steady(name) else if (d > 0) Verdict.Rose(name, abs(d)) else Verdict.Fell(name, abs(d))
        }
        return Cycles(columns, Comparison(keys, names.filterKeys { it in keys }, keys.associateWith { k -> per.map { js(it[k] ?: 0.0) } }, verdict))
    }
}

/** One calendar month, per shop. Read only, nothing stored. Separate from `Corrections.key`, which rules are written against. */
object MerchantSpend {
    data class Identity(val key: String, val label: String)
    data class Group(val key: String, val label: String, val spent: Double, val received: Double, val count: Int)

    // First hit wins, so a payment rail never names the shop: no rail is listed. Short keywords match whole words: spar is not Sparkasse.
    private val brands = listOf(
        "Amazon" to listOf("amazon", "amzn"), "IKEA" to listOf("ikea"), "McDonald's" to listOf("mcdonald", "mc donald"), "Wien Mobil" to listOf("wienmobil", "wien mobil", "wiener linien"),
        "ÖBB" to listOf("öbb", "obb", "oebb"), "Westbahn" to listOf("westbahn"), "BILLA" to listOf("billa"), "SPAR" to listOf("spar", "interspar", "eurospar"), "Hofer" to listOf("hofer"), "Lidl" to listOf("lidl"), "Penny" to listOf("penny"),
        "MPREIS" to listOf("mpreis"), "Aldi" to listOf("aldi"), "Rewe" to listOf("rewe"), "Edeka" to listOf("edeka"), "dm" to listOf("dm drogerie", "dm-drogerie", "dm fil"), "BIPA" to listOf("bipa"), "Rossmann" to listOf("rossmann"),
        "Burger King" to listOf("burger king"), "KFC" to listOf("kfc"), "Starbucks" to listOf("starbucks"), "Subway" to listOf("subway"), "Wolt" to listOf("wolt"), "Lieferando" to listOf("lieferando"), "foodora" to listOf("foodora"), "Uber" to listOf("uber"), "Bolt" to listOf("bolt"),
        "Zalando" to listOf("zalando"), "H&M" to listOf("h&m"), "Zara" to listOf("zara"), "Uniqlo" to listOf("uniqlo"), "MediaMarkt" to listOf("mediamarkt", "media markt"), "Saturn" to listOf("saturn"), "Thalia" to listOf("thalia"), "OBI" to listOf("obi"), "Bauhaus" to listOf("bauhaus"), "Hornbach" to listOf("hornbach"),
        "Netflix" to listOf("netflix"), "Spotify" to listOf("spotify"), "Disney+" to listOf("disney"), "Apple" to listOf("apple.com", "apple services", "apple distribution", "itunes"), "Google" to listOf("google play", "google one", "google storage"),
        "OMV" to listOf("omv"), "BP" to listOf("bp tank", "bp station"), "Shell" to listOf("shell"), "Ryanair" to listOf("ryanair"), "Booking.com" to listOf("booking.com"), "Airbnb" to listOf("airbnb"),
    )
    private val legal = setOf("gmbh", "gesmbh", "mbh", "ag", "kg", "og", "ltd", "llc", "inc", "sarl", "co", "dankt", "filiale", "&")
    private val cities = setOf("wien", "vienna", "graz", "linz", "salzburg", "innsbruck", "klagenfurt", "berlin", "münchen")
    private val rFx = Regex("\\s*\\([\\d.,]+ [A-Za-z]{3}\\)\\s*$")

    /** A shop with no brand keeps its name, less what varies between rows. A wrong merge is worse than a split, so the city only goes when two words stay. */
    fun identity(merchant: String): Identity {
        val raw = rFx.replace(merchant, "").trim(); val low = raw.lowercase()
        for ((n, ks) in brands) if (ks.any { Classifier.keywordMatch(low, it) }) return Identity(n.lowercase(), n)
        val w = Classifier.cleanMerchant(raw).split(" ").filter { it.isNotEmpty() }.toMutableList()
        while (w.isNotEmpty() && ((w.last() in legal && w.size > 1) || (w.last() in cities && w.size > 2))) w.removeAt(w.size - 1)
        if (w.isEmpty()) return Identity("unknown", raw.ifEmpty { L10n.tr("Unknown") })
        return Identity(w.joinToString(" "), raw)
    }

    /** The label is the shortest spelling seen: the tidiest. A split receipt is one visit. */
    fun groups(p: HistoryCharts.Period): List<Group> {
        class G(var label: String) { var spent = 0.0; var received = 0.0; val visits = hashSetOf<String>() }
        val g = linkedMapOf<String, G>()
        fun add(name: String, s: Double, r: Double, visit: String) {
            val i = identity(name); val x = g.getOrPut(i.key) { G(i.label) }
            if (i.label.length < x.label.length) x.label = i.label
            x.spent += s; x.received += r; x.visits.add(visit)
        }
        for (t in p.expenses) add(t.merchant, t.amount, 0.0, t.receiptId?.let { "receipt:$it" } ?: t.id)
        for (e in p.incomes) add(e.label ?: "Income", 0.0, e.amount, e.id)
        return g.map { (k, x) -> Group(k, x.label, x.spent, x.received, x.visits.size) }
    }
    fun spending(g: List<Group>) = g.filter { it.spent != 0.0 }.sortedByDescending { it.spent }
    fun income(g: List<Group>) = g.filter { it.received != 0.0 }.sortedByDescending { it.received }
    fun rows(key: String, p: HistoryCharts.Period) = HistoryCharts.Period(p.expenses.filter { identity(it.merchant).key == key }, p.incomes.filter { identity(it.label ?: "Income").key == key })

    fun month(year: Int, month: Int): HistoryCharts.Bucket {
        val first = CalendarDay.rolled(year, month, 1); val last = CalendarDay.rolled(first.year, first.month + 1, 0)
        return HistoryCharts.Bucket(DayText.monthShort(first.month), "${HistoryCharts.monthName(first.month)} ${first.year}", first.iso, last.iso, 0)
    }
    /** This month back to the one holding the oldest row, newest first. */
    fun months(tx: List<Transaction>, inc: List<IncomeEntry>, today: CalendarDay): List<HistoryCharts.Bucket> {
        val thisMonth = today.iso.take(7)
        val oldest = (tx.map { it.date } + inc.map { it.date }).filter { it.isNotEmpty() }.minOrNull()?.take(7) ?: thisMonth
        val out = mutableListOf<HistoryCharts.Bucket>(); var i = 0
        while (true) {
            val m = month(today.year, today.month - i); out.add(m)
            if (m.start.take(7) <= oldest || oldest >= thisMonth) return out
            i += 1
        }
    }
}
