package app.finly.mobile

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.core.content.edit
import jade.core.BankRail
import jade.core.LoginRail
import jade.core.PKCE
import kotlinx.coroutines.CancellationException
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import jade.core.CloudError
import jade.core.PasswordRules
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** A6. The account is optional in Settings for now; the hard login gate comes last (Karan). The password is never stored. */
object GoogleLogin {
    private fun prefs(c: Context) = c.getSharedPreferences("jade.login", 0)
    /** The system browser, as for the bank: Google's own page, so Jade never sees the password. The verifier is useless without the code Google returns. */
    fun start(c: Context, app: JadeApp): Boolean {
        val v = PKCE.verifier()
        prefs(c).edit(commit = true) { putString("verifier", v); putLong("at", System.currentTimeMillis()) }
        return try { c.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(app.cloud.oauthUrl("google", PKCE.challenge(v))))); true } catch (_: Exception) { false }
    }
    suspend fun finish(c: Context, app: JadeApp, url: String) {
        val p = prefs(c); val at = if (p.contains("at")) p.getLong("at", 0) else null; val v = p.getString("verifier", null)
        if (v == null || !LoginRail.accepts(url, at, System.currentTimeMillis())) return
        p.edit(commit = true) { clear() }
        try { withContext(Dispatchers.IO) { app.cloud.finishOAuth(url, v) }; app.signedIn = true }
        catch (e: CancellationException) { throw e }
        catch (e: Exception) { app.notice = c.getString(R.string.ac_google_failed, BankRail.message(e, c.getString(R.string.app_name))) }
    }
}
@Composable
fun AccountSection(app: JadeApp) {
    val c = Jade.colors
    val scope = rememberCoroutineScope()
    var mode by remember { mutableStateOf<String?>(null) }
    var leaving by remember { mutableStateOf(false) }
    Text(stringResource(R.string.ac_title), style = jade(15f, FontWeight.SemiBold), color = c.ink)
    val session = if (app.signedIn) app.cloud.currentSession() else null
    if (session != null) {
        Text(session.email ?: stringResource(R.string.ac_signed_in), style = jade(13f), color = c.ink2)
        TextButton({ leaving = true }) { Text(stringResource(R.string.ac_sign_out), color = c.negative) }
    } else {
        val context = LocalContext.current
        val noBrowser = stringResource(R.string.ac_no_browser)
        TextButton({ if (!GoogleLogin.start(context, app)) app.notice = noBrowser }) { Text(stringResource(R.string.ac_google)) }
        TextButton({ mode = "in" }) { Text(stringResource(R.string.ac_sign_in)) }
        TextButton({ mode = "up" }) { Text(stringResource(R.string.ac_create)) }
    }
    if (leaving) AlertDialog(onDismissRequest = { leaving = false }, title = { Text(stringResource(R.string.ac_sign_out)) },
        confirmButton = { TextButton({ leaving = false; scope.launch { withContext(Dispatchers.IO) { app.cloud.signOut() }; app.signedIn = false } }) { Text(stringResource(R.string.ac_sign_out), color = c.negative) } },
        dismissButton = { TextButton({ leaving = false }) { Text(stringResource(R.string.cancel)) } })
    mode?.let { m -> SignInDialog(app, m == "up") { mode = null } }
}

@Composable
internal fun SignInDialog(app: JadeApp, up: Boolean, onClose: () -> Unit) {
    val c = Jade.colors
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }; var email by remember { mutableStateOf("") }; var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }; var error by remember { mutableStateOf<String?>(null) }; var confirm by remember { mutableStateOf(false) }
    val failed = stringResource(R.string.ac_failed)
    AlertDialog(onDismissRequest = onClose, title = { Text(stringResource(if (up) R.string.ac_create else R.string.ac_sign_in)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (confirm) Text(stringResource(R.string.ac_confirm), style = jade(14f), color = c.ink)
                else {
                    val ctx = androidx.compose.ui.platform.LocalContext.current; val noBrowser = stringResource(R.string.ac_no_browser)
                    OutlinedButton({ if (!GoogleLogin.start(ctx, app)) error = noBrowser }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ac_google)) }
                    if (up) OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.ob_name)) })
                    OutlinedTextField(email, { email = it.trim() }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.ac_email)) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email))
                    OutlinedTextField(password, { password = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.ac_password)) }, visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
                    if (up) for ((l, ok) in PasswordRules.all) Text((if (ok(password)) "✓ " else "· ") + jade.core.L10n.tr(l), style = jade(12.5f), color = if (ok(password)) c.positive else c.ink3)
                }
                error?.let { Text(it, style = jade(13f), color = c.negative) }
            }
        },
        confirmButton = {
            if (confirm) TextButton(onClose) { Text(stringResource(R.string.close)) }
            else TextButton({
                busy = true; error = null
                scope.launch {
                    try {
                        val s = withContext(Dispatchers.IO) { if (up) app.cloud.signUp(email, password, name.trim()) else app.cloud.signIn(email, password) }
                        if (s == null) confirm = true else { app.signedIn = true; onClose() }
                    } catch (e: CloudError) { error = e.message ?: failed }
                    busy = false
                }
            }, enabled = !busy && email.isNotEmpty() && password.isNotEmpty() && (!up || PasswordRules.ok(password))) { Text(stringResource(if (up) R.string.ob_next else R.string.ac_sign_in)) }
        },
        dismissButton = { if (!confirm) TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
}
