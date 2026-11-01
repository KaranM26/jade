package app.finly.mobile

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import jade.core.CustomCategories
import jade.core.CustomCategory
import jade.core.JadeDB
import jade.core.addingCategory
import jade.core.deletingCategory
import jade.core.updatingCategory

private val NEW = CustomCategory(key = "", label = "")

/** C7: Settings → Categories. */
@Composable
fun CategoriesPage(app: JadeApp, db: JadeDB, onBack: () -> Unit) {
    val c = Jade.colors
    var editing by remember { mutableStateOf<CustomCategory?>(null) }
    BackHandler(onBack = onBack)
    SettingsHead(stringResource(R.string.cats_title), onBack)
    if (db.customCategories.isEmpty()) Text(stringResource(R.string.cats_none), style = jade(14f), color = c.ink3)
    for (k in db.customCategories) Row(Modifier.fillMaxWidth().clickable { editing = k }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(k.emoji ?: "🏷️", style = jade(22f))
        Column(Modifier.weight(1f)) {
            Text(k.label, style = jade(15f), color = c.ink)
            if (!k.keywords.isNullOrEmpty()) Text(k.keywords!!.joinToString(", "), style = jade(12f), color = c.ink3, maxLines = 1)
        }
        Box(Modifier.size(10.dp).background(hexColor(k.color ?: CustomCategories.FALLBACK_COLOR), CircleShape))
    }
    OutlinedButton({ editing = NEW }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.cats_add)) }
    Text(stringResource(R.string.cats_foot), style = jade(12f), color = c.ink3)
    editing?.let { e ->
        val isNew = e === NEW
        CategoryEditor(if (isNew) null else e, db, { editing = null }, { d -> app.commit(if (isNew) db.addingCategory(d).first else db.updatingCategory(e.key, d)); editing = null }, { app.commit(db.deletingCategory(e.key)); editing = null })
    }
}

internal fun hexColor(h: String) = Color(0xFF000000 or (h.drop(1).toLongOrNull(16) ?: 0L))

/** New / edit. The colour defaults to the slot furthest from what is on screen, and a slot in use says so: two categories in one colour read as one wedge. */
@Composable
private fun CategoryEditor(cat: CustomCategory?, db: JadeDB, onCancel: () -> Unit, onSave: (CustomCategories.Draft) -> Unit, onDelete: () -> Unit) {
    val c = Jade.colors
    var name by remember { mutableStateOf(cat?.label ?: "") }; var emoji by remember { mutableStateOf(cat?.emoji ?: "🏷️") }
    var color by remember { mutableStateOf(cat?.color ?: CustomCategories.nextColor(db)) }; var kw by remember { mutableStateOf(cat?.keywords.orEmpty().joinToString(", ")) }
    var confirming by remember { mutableStateOf(false) }
    val used = remember(db) { CustomCategories.liveColors(db, cat?.key).toSet() }
    val draft = CustomCategories.Draft.of(name, emoji, color, kw)
    AlertDialog(onDismissRequest = onCancel, title = { Text(stringResource(if (cat == null) R.string.cats_new else R.string.cats_edit)) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(emoji, { emoji = it }, Modifier.weight(0.3f), singleLine = true)
                OutlinedTextField(name, { name = it }, Modifier.weight(0.7f), singleLine = true, label = { Text(stringResource(R.string.cats_name)) })
            }
            Text(stringResource(R.string.cats_colour), style = jade(13f, FontWeight.SemiBold), color = c.ink)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (s in CustomCategories.palette) Box(Modifier.size(34.dp).background(hexColor(s), CircleShape).then(if (color == s) Modifier.border(2.5.dp, c.ink, CircleShape) else Modifier).clickable { color = s }, contentAlignment = Alignment.Center) {
                    if (s in used && color != s) Box(Modifier.size(8.dp).background(c.surface, CircleShape))
                }
            }
            if (color.uppercase() in used) Text(stringResource(R.string.cats_taken), style = jade(12f), color = c.ink3)
            OutlinedTextField(kw, { kw = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.cats_keywords)) })
            Text(stringResource(R.string.cats_keywords_foot), style = jade(12f), color = c.ink3)
            if (cat != null) TextButton({ confirming = true }) { Text(stringResource(R.string.cats_delete), color = c.negative) }
        }
    }, confirmButton = { TextButton({ onSave(draft!!) }, enabled = draft != null) { Text(stringResource(if (cat == null) R.string.add else R.string.save)) } },
        dismissButton = { TextButton(onCancel) { Text(stringResource(R.string.cancel)) } })
    if (confirming) AlertDialog(onDismissRequest = { confirming = false }, title = { Text(stringResource(R.string.cats_delete_q, cat?.label ?: "")) }, text = { Text(stringResource(R.string.cats_delete_note)) },
        confirmButton = { TextButton(onDelete) { Text(stringResource(R.string.delete), color = c.negative) } }, dismissButton = { TextButton({ confirming = false }) { Text(stringResource(R.string.cancel)) } })
}
