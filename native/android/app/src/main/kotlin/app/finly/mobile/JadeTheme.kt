package app.finly.mobile

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/** The moss theme, decided 2026-10-28. Same hexes as JadePalette.swift, which verify_native_palette.mjs checks for contrast. */
@Immutable
data class JadeColors(
    val bg: Color, val surface: Color, val ink: Color, val ink2: Color, val ink3: Color, val accent: Color, val onAccent: Color,
    val positive: Color, val negative: Color, val warn: Color, val hairline: Color,
    val hero: Color, val heroInk: Color, val heroInk2: Color, val heroChip: Color, val heroPos: Color, val heroWarn: Color, val heroNeg: Color,
)

private val Light = JadeColors(
    bg = Color(0xFFEFE7D7), surface = Color(0xFFFBF7EF), ink = Color(0xFF2B2A28), ink2 = Color(0xFF55534E), ink3 = Color(0xFF6A675F),
    accent = Color(0xFF45522F), onAccent = Color(0xFFF2ECDD), positive = Color(0xFF4E6233), negative = Color(0xFFA8321F),
    warn = Color(0xFF8A5A10), hairline = Color(0xFFE0D5C0), hero = Color(0xFF45522F), heroInk = Color(0xFFF2ECDD),
    heroInk2 = Color(0xFFD5D8C2), heroChip = Color(0xFF56653D), heroPos = Color(0xFFD8EAB0), heroWarn = Color(0xFFFFDFA0), heroNeg = Color(0xFFFFC7BC),
)
private val Dark = JadeColors(
    bg = Color(0xFF242321), surface = Color(0xFF353432), ink = Color(0xFFEDE4D2), ink2 = Color(0xFFC4BAA8), ink3 = Color(0xFFA59D8E),
    accent = Color(0xFFB7C792), onAccent = Color(0xFF242321), positive = Color(0xFFAFC283), negative = Color(0xFFF2804F),
    warn = Color(0xFFD9B98C), hairline = Color(0xFF4C4A47), hero = Color(0xFFE7DCC8), heroInk = Color(0xFF242321),
    heroInk2 = Color(0xFF4E4B45), heroChip = Color(0xFFD8CCB5), heroPos = Color(0xFF3E5226), heroWarn = Color(0xFF7A4E0C), heroNeg = Color(0xFF9E2F1E),
)

private val LocalJade = staticCompositionLocalOf { Light }

object Jade {
    val colors: JadeColors @Composable get() = LocalJade.current
}

private fun hanken(w: FontWeight) = Font(R.font.hanken_grotesk, w, variationSettings = FontVariation.Settings(FontVariation.weight(w.weight)))

/** Hanken Grotesk, one variable file, set on the `wght` axis. */
val HankenGrotesk = FontFamily(hanken(FontWeight.Normal), hanken(FontWeight.Medium), hanken(FontWeight.SemiBold), hanken(FontWeight.Bold))

@Composable
fun JadeTheme(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val c = if (dark) Dark else Light
    // Material's own controls (fields, buttons, dialogs) read the same moss values and Hanken.
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = c.accent, onPrimary = c.onAccent, background = c.bg, onBackground = c.ink, surface = c.surface, onSurface = c.ink,
        secondaryContainer = c.accent.copy(alpha = 0.16f), onSecondaryContainer = c.ink, surfaceContainerHigh = c.surface, onSurfaceVariant = c.ink2, outline = c.ink3, outlineVariant = c.hairline, error = c.negative,
    )
    val base = Typography()
    fun h(s: androidx.compose.ui.text.TextStyle) = s.copy(fontFamily = HankenGrotesk)
    val type = Typography(h(base.displayLarge), h(base.displayMedium), h(base.displaySmall), h(base.headlineLarge), h(base.headlineMedium), h(base.headlineSmall), h(base.titleLarge), h(base.titleMedium), h(base.titleSmall), h(base.bodyLarge), h(base.bodyMedium), h(base.bodySmall), h(base.labelLarge), h(base.labelMedium), h(base.labelSmall))
    val view = androidx.compose.ui.platform.LocalView.current
    // status bar ink follows the app's choice, not the phone's
    if (!view.isInEditMode) androidx.compose.runtime.SideEffect { (view.context as? android.app.Activity)?.window?.let { androidx.core.view.WindowCompat.getInsetsController(it, view).isAppearanceLightStatusBars = !dark } }
    val r = { d: Int -> androidx.compose.foundation.shape.RoundedCornerShape(d.dp) }
    CompositionLocalProvider(LocalJade provides c) { MaterialTheme(colorScheme = scheme, typography = type, shapes = androidx.compose.material3.Shapes(r(14), r(14), r(16), r(22), r(26)), content = content) }
}

/** Chart colours, re-tuned to the moss family. Same pairs as JadePalette.swift. */
private val categoryPairs = mapOf(
    "eating_out" to (0xFFB5472F to 0xFFE07A5F), "groceries" to (0xFF5F7A3A to 0xFF9DB06E), "subscriptions" to (0xFF7A5A8C to 0xFFB497C4),
    "shopping" to (0xFFC07A3A to 0xFFE0A060), "travel" to (0xFF2E6E8E to 0xFF6FA6C4), "fitness" to (0xFF2F7F70 to 0xFF6CB8A6),
    "gambling" to (0xFFA88A1E to 0xFFD8BE4A), "gaming" to (0xFF4A5A9A to 0xFF95A3DA), "gifting" to (0xFF9A3F63 to 0xFFD07A9C),
    "other" to (0xFF8F8676 to 0xFFA89C88), "fixed_costs" to (0xFF50606E to 0xFF8396AE), "cash" to (0xFF6E6A2C to 0xFFB4AE5E),
    "household" to (0xFF3F7A4E to 0xFF7FBF8A), "bills" to (0xFF6B4E3D to 0xFFC09A82), "health" to (0xFFB0384F to 0xFFE8798F), "transport" to (0xFF608789 to 0xFFA9D8DB),
)

@Composable
fun categoryColor(key: String?): Color {
    val dark = Appearance.dark()
    fun pick(p: Pair<Long, Long>) = Color(if (dark) p.second else p.first)
    if (key == null) return pick(0xFFB9B1A2 to 0xFF6F6A62)   // the merged "Smaller categories" slice
    return pick(categoryPairs[key] ?: (0xFF7D8A6E to 0xFF9AA68A))
}

/** H2: light, dark, or follow the phone. Per device, never in the encrypted store. */
object Appearance {
    private var prefs: android.content.SharedPreferences? = null
    var pick by androidx.compose.runtime.mutableStateOf("system"); private set
    fun load(c: android.content.Context) { prefs = c.getSharedPreferences("jade.look", 0); pick = prefs!!.getString("appearance", "system")!! }
    fun set(v: String) { pick = v; prefs?.edit()?.putString("appearance", v)?.apply() }
    @Composable fun dark() = when (pick) { "light" -> false; "dark" -> true; else -> isSystemInDarkTheme() }
}
