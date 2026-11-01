package app.finly.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import jade.core.CalendarDay
import jade.core.DayText
import jade.core.FX
import jade.core.HeroEmphasis
import jade.core.HeroMood
import jade.core.Money
import jade.core.OverviewModel
import kotlin.math.abs
import kotlin.math.max

internal fun jade(size: Float, weight: FontWeight = FontWeight.Normal, tabular: Boolean = false) = TextStyle(
    fontFamily = HankenGrotesk, fontSize = size.sp, fontWeight = weight,
    fontFeatureSettings = if (tabular) "tnum" else null,
)

/** Flow 03's hero in its three forms. Port of VerdictHero.swift; the core decides which sentence is true, this how it reads. */
@Composable
fun VerdictHero(m: OverviewModel, today: CalendarDay, modifier: Modifier = Modifier) {
    val c = Jade.colors
    val days = m.days
    val money = { v: Double -> m.currency + Money.num(v) }
    val label = when (m.mood) {
        HeroMood.over -> stringResource(R.string.hero_over)
        HeroMood.verdict -> stringResource(if (m.emphasis == HeroEmphasis.today) R.string.hero_today else R.string.hero_per_day)
        HeroMood.shape -> stringResource(R.string.hero_left)
    }
    val amount = when (m.mood) {
        HeroMood.over -> abs(m.remaining)
        HeroMood.verdict -> max(0.0, m.perDay)
        HeroMood.shape -> max(0.0, m.remaining)
    }
    val line = when (m.mood) {
        HeroMood.over -> if (days.isLastDay) stringResource(R.string.hero_over_last) else pluralStringResource(R.plurals.hero_over_days, days.left, days.left)
        HeroMood.verdict -> if (days.isLastDay) stringResource(R.string.hero_verdict_last) else pluralStringResource(R.plurals.hero_verdict_days, days.left, days.left)
        HeroMood.shape -> pluralStringResource(R.plurals.hero_shape_days, days.left, days.left)
    }
    val sub = when (m.mood) {
        HeroMood.over -> stringResource(R.string.hero_sub_over, money(m.budget.viewBudget))
        HeroMood.verdict -> stringResource(R.string.hero_sub_verdict, money(m.remaining))
        HeroMood.shape -> if (days.left > 0) stringResource(R.string.hero_sub_shape, money(max(0.0, m.perDay))) else null
    }
    // On the moss card: pale green when fine, plain ink otherwise. The line under the number says how thin.
    val fine = when (m.mood) {
        HeroMood.over -> false
        HeroMood.verdict -> m.perDay >= m.perDayFloor * 3
        HeroMood.shape -> m.remaining > FX.threshold(60.0, m.currencyCode)
    }
    val tint: Color = if (fine) c.heroPos else c.heroInk

    Column(
        modifier.fillMaxWidth().background(c.hero, RoundedCornerShape(18.dp)).padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label.uppercase(), style = jade(12f, FontWeight.SemiBold).copy(letterSpacing = 0.8.sp), color = c.heroInk2)
            Spacer(Modifier.weight(1f))
            Text(
                stringResource(R.string.hero_day, days.passed, days.total), style = jade(12f, FontWeight.Medium), color = c.heroInk,
                modifier = Modifier.background(c.heroChip, CircleShape).padding(horizontal = 8.dp, vertical = 3.dp),
            )
        }
        CountingFigure(amount, jade(44f, FontWeight.Bold, tabular = true), tint) { money(it) }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(line, style = jade(13f), color = c.heroInk2)
            // A stale number is dated in the hero itself: a banner can be scrolled past.
            m.heroAsOf?.let { Text(stringResource(R.string.hero_as_of, DayText.short(it, today)), style = jade(13f, FontWeight.SemiBold), color = c.heroWarn) }
        }
        sub?.let { Text(it, style = jade(12.5f), color = c.heroInk2) }
        // Fey's strip: "usual by now" only exists with two past cycles to compare against
        val cells = buildList {
            add(stringResource(R.string.stat_earned) to Money.text(m.totals.income, m.currency))
            add(stringResource(R.string.stat_spent) to Money.text(m.totals.spent, m.currency))
            add(stringResource(R.string.stat_budget) to Money.text(m.budget.viewBudget, m.currency))
            m.usualByNow?.let { add(stringResource(R.string.stat_usual) to Money.text(it, m.currency)) }
        }
        HorizontalDivider(Modifier.padding(top = 8.dp), color = c.heroInk.copy(alpha = 0.18f))
        Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
            for ((l, v) in cells) Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(l, style = jade(11f), color = c.heroInk2)
                Text(v, style = jade(14f, FontWeight.SemiBold, tabular = true), color = c.heroInk)
            }
        }
    }
}
