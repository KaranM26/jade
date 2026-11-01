package app.finly.mobile

import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity

/** A2. A flag only, nothing personal, so plain preferences (in the excluded-from-backup rules with everything else). */
class AppLock(private val activity: FragmentActivity) {
    private val prefs = activity.getSharedPreferences("jade.lock", 0)
    var enabled: Boolean
        get() = prefs.getBoolean("enabled", false)
        set(v) { prefs.edit().putBoolean("enabled", v).apply() }
    var locked by mutableStateOf(false)
    private val kinds = BIOMETRIC_WEAK or DEVICE_CREDENTIAL
    val canAuthenticate: Boolean get() = BiometricManager.from(activity).canAuthenticate(kinds) == BiometricManager.BIOMETRIC_SUCCESS

    fun authenticate(title: String, done: (Boolean) -> Unit) {
        BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) = done(true)
            override fun onAuthenticationError(code: Int, msg: CharSequence) = done(false)
        }).authenticate(BiometricPrompt.PromptInfo.Builder().setTitle(title).setAllowedAuthenticators(kinds).build())
    }
}

/** Nothing is shown, and the store is not opened for display, until the owner has confirmed it is them. */
@Composable
fun LockScreen(lock: AppLock) {
    val c = Jade.colors
    val name = stringResource(R.string.app_name); val title = stringResource(R.string.lock_title, name)
    var failed by remember { mutableStateOf(false) }
    fun ask() { failed = false; lock.authenticate(title) { ok -> if (ok) lock.locked = false else failed = true } }
    LaunchedEffect(Unit) { ask() }
    Column(Modifier.fillMaxSize().background(c.bg).safeDrawingPadding().padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, style = jade(22f, FontWeight.Bold), color = c.ink)
        Text(stringResource(R.string.lock_body, name), style = jade(14f), color = c.ink2)
        if (failed) Text(stringResource(R.string.lock_failed), style = jade(13f, FontWeight.SemiBold), color = c.negative)
        Button(::ask, Modifier.fillMaxWidth()) { Text(title) }
    }
}
