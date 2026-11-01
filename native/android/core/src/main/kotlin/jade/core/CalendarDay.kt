package jade.core

import java.time.LocalDate

/** A calendar day as three integers, never an instant: a purchase on the 14th is the 14th in any zone. */
data class CalendarDay(val year: Int, val month: Int, val day: Int) : Comparable<CalendarDay> {
    /** Days since a fixed epoch, for differences only (Howard Hinnant's civil-date algorithm). */
    val serial: Int get() {
        val y = year - if (month <= 2) 1 else 0
        val era = Math.floorDiv(y, 400)
        val yoe = y - era * 400
        val doy = (153 * (month + if (month > 2) -3 else 9) + 2) / 5 + day - 1
        val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    val iso: String get() = "%04d-%02d-%02d".format(java.util.Locale.ROOT, year, month, day)
    override fun toString() = iso
    override fun compareTo(other: CalendarDay) = serial.compareTo(other.serial)

    companion object {
        /** The leading `yyyy-MM-dd` of a date or timestamp; null rather than a guess when malformed. */
        fun ofIso(iso: String): CalendarDay? {
            val p = iso.take(10).split("-").filter { it.isNotEmpty() }
            if (p.size != 3) return null
            val y = p[0].toIntOrNull() ?: return null
            val m = p[1].toIntOrNull() ?: return null
            val d = p[2].toIntOrNull() ?: return null
            return if (m in 1..12 && d in 1..31) CalendarDay(y, m, d) else null
        }

        fun ofSerial(serial: Int): CalendarDay {
            val z = serial + 719_468
            val era = Math.floorDiv(z, 146_097)
            val doe = z - era * 146_097
            val yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
            val doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
            val mp = (5 * doy + 2) / 153
            val d = doy - (153 * mp + 2) / 5 + 1
            val m = mp + if (mp < 10) 3 else -9
            return CalendarDay(yoe + era * 400 + if (m <= 2) 1 else 0, m, d)
        }

        /** The device's current day. The app passes this in; tests pass a fixed day. */
        fun today(): CalendarDay = LocalDate.now().let { CalendarDay(it.year, it.monthValue, it.dayOfMonth) }

        /** `new Date(y, m, d)` with JS rollover, kept rather than fixed: a cycle day of 31 relies on it. */
        fun rolled(year: Int, month: Int, day: Int): CalendarDay {
            var y = year; var m = month
            while (m > 12) { m -= 12; y += 1 }
            while (m < 1) { m += 12; y -= 1 }
            return ofSerial(CalendarDay(y, m, 1).serial + day - 1)
        }
    }
}
