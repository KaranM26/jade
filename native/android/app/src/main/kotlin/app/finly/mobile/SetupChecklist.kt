package app.finly.mobile

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import jade.core.JadeDB
import jade.core.SetupState
import java.time.Instant
import java.time.temporal.ChronoUnit

/** Flow 01 §4's deferral, beside the store. Flags only, nothing personal; cleared with the store. */
class SetupStore(ctx: Context) {
    private val p = ctx.getSharedPreferences("jade.setup", 0)
    fun load() = SetupState(p.getString("deferred", null), p.getString("dismissed_cycle", null))
    /** The first deferral is the one that counts. */
    fun deferIfFirst() { if (load().deferred == null) p.edit { putString("deferred", Instant.now().truncatedTo(ChronoUnit.SECONDS).toString()) } }
    fun dismiss(cycleStart: String) = p.edit { putString("dismissed_cycle", cycleStart) }
    fun clear() = p.edit { clear() }
}

/** The four rails, each with its state on the right. */
@Composable
fun SetupChecklist(db: JadeDB, onBank: (() -> Unit)?, onManual: () -> Unit, onStatement: () -> Unit, onReceipt: () -> Unit, onClose: () -> Unit) {
    val manual = db.transactions.count { it.source == "manual" }
    val imported = db.transactions.count { it.source == "import" }
    val scanned = jade.core.Purchases.collapse(db.transactions.filter { it.source == "ocr" }).size
    AlertDialog(onDismissRequest = onClose, title = { Text(stringResource(R.string.sc_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (onBank != null) Rail(stringResource(R.string.sc_bank), stringResource(R.string.sc_bank_d), if (db.bankConnections.isNotEmpty()) stringResource(R.string.sc_bank_n, db.bankConnections.size) else stringResource(R.string.sc_not_started), onBank)
                Rail(stringResource(R.string.sc_statement), stringResource(R.string.sc_statement_d), if (imported > 0) stringResource(R.string.sc_imported, imported) else stringResource(R.string.sc_not_started), onStatement)
                Rail(stringResource(R.string.sc_receipt), stringResource(R.string.sc_receipt_d), if (scanned > 0) stringResource(R.string.sc_scanned, scanned) else stringResource(R.string.sc_not_started), onReceipt)
                Rail(stringResource(R.string.sc_hand), stringResource(R.string.sc_hand_d), if (manual > 0) stringResource(R.string.sc_added, manual) else stringResource(R.string.sc_not_started), onManual)
                Text(stringResource(R.string.sc_foot), style = jade(12.5f), color = Jade.colors.ink3)
            }
        },
        confirmButton = { TextButton(onClose) { Text(stringResource(R.string.close)) } })
}

@Composable
private fun Rail(name: String, desc: String, state: String, onClick: () -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(Modifier.weight(1f)) {
            Text(name, style = jade(15f, FontWeight.SemiBold), color = c.ink)
            Text(desc, style = jade(12.5f), color = c.ink3)
        }
        Text(state, style = jade(13f), color = c.ink2)
    }
}
