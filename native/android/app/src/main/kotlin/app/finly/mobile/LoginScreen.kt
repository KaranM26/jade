package app.finly.mobile

import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import jade.core.LoginTree
import kotlin.math.max
import kotlin.math.min

private val LoginInk = Color(0xFF2B2A28); private val LoginInk2 = Color(0xFF55534E); private val LoginAccent = Color(0xFF45522F); private val LoginOn = Color(0xFFF2ECDD)

/**
 * The front door, as iOS's LoginUI: the tree grows, in the season where the phone is, then the copy rises. A tap skips the growth. Light in both appearances, as the splash is.
 * Signing out lands here and never touches the store: the numbers are still on the phone when the same person signs back in. The demo needs no account.
 */
@Composable
fun LoginScreen(app: JadeApp, onDemo: () -> Unit) {
    val ctx = LocalContext.current
    val still = remember { Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    val scene = remember { LoginScenery.now }
    var clock by remember { mutableDoubleStateOf(0.0) }
    var settled by remember { mutableStateOf(false) }
    var mode by remember { mutableStateOf<Boolean?>(null) }
    androidx.compose.runtime.LaunchedEffect(still) {
        if (still) return@LaunchedEffect
        val s = withFrameNanos { it }
        while (true) withFrameNanos { clock = (it - s) / 1e9 }
    }
    fun rise(delay: Double) = Modifier.graphicsLayer {
        val e = if (settled || still) 1f else Ease.rise(min(1.0, max(0.0, (clock - delay * LoginTree.PACE) / (0.86 * LoginTree.PACE)))).toFloat()
        alpha = e; translationY = 14.dp.toPx() * (1 - e)
    }
    val view = androidx.compose.ui.platform.LocalView.current
    androidx.compose.runtime.SideEffect { (view.context as? android.app.Activity)?.window?.let { androidx.core.view.WindowCompat.getInsetsController(it, view).isAppearanceLightStatusBars = true } }   // the splash is light in both appearances
    Box(Modifier.fillMaxSize().background(Color.White).clickable(remember { MutableInteractionSource() }, null) { settled = true }) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(Brush.radialGradient(scene.paper, Offset(size.width / 2, size.height * 0.34f), max(size.width, size.height) * 0.75f))
            with(TreeArt) { weather(clock, scene, sceneryFade(clock, settled, still).toFloat(), still) }
        }
        Column(Modifier.fillMaxSize().safeDrawingPadding().padding(top = 4.dp, bottom = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Canvas(Modifier.weight(1f).fillMaxWidth()) { with(TreeArt) { draw(clock, settled, still, scene) } }
            Column(Modifier.padding(horizontal = 26.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(stringResource(R.string.app_name), rise(2.15), style = jade(38f, FontWeight.Bold).copy(letterSpacing = (-0.8).sp), color = LoginInk)
                Column(rise(2.3), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(R.string.lg_line), Modifier.padding(top = 6.dp), style = jade(21f).copy(letterSpacing = (-0.2).sp), color = LoginInk, textAlign = TextAlign.Center)
                    Row(Modifier.padding(top = 14.dp).background(LoginAccent.copy(alpha = 0.09f), CircleShape).padding(horizontal = 12.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Icon(Icons.Filled.Lock, null, Modifier.size(14.dp), tint = LoginAccent)
                        Text(stringResource(R.string.lg_private), style = jade(12.5f, FontWeight.Medium), color = LoginAccent)
                    }
                }
                Column(rise(2.44).padding(top = 22.dp), verticalArrangement = Arrangement.spacedBy(10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    val s = RoundedCornerShape(15.dp)
                    Box(Modifier.fillMaxWidth().height(56.dp).shadow(8.dp, s, ambientColor = Color(0xFF1E2C22), spotColor = Color(0xFF1E2C22)).background(LoginAccent, s).bounceClick { mode = true }, contentAlignment = Alignment.Center) { Text(stringResource(R.string.lg_start), style = jade(16.5f, FontWeight.SemiBold), color = LoginOn) }
                    Box(Modifier.fillMaxWidth().height(50.dp).border(1.dp, LoginInk2.copy(alpha = 0.45f), s).bounceClick(onClick = onDemo), contentAlignment = Alignment.Center) { Text(stringResource(R.string.lg_demo), style = jade(16f, FontWeight.SemiBold), color = LoginAccent) }
                    Row(Modifier.height(36.dp).bounceClick { mode = false }, verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.lg_have), style = jade(13.5f, FontWeight.Medium), color = LoginInk2)
                        Text(" " + stringResource(R.string.lg_sign_in), style = jade(13.5f, FontWeight.Bold), color = LoginInk2)
                    }
                }
            }
        }
    }
    mode?.let { up -> SignInDialog(app, up) { mode = null } }
}
