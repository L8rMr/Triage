package com.alenlvovich.triage.feature.settings

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.ConnLog
import com.alenlvovich.triage.feature.tools.RowDivider
import com.alenlvovich.triage.feature.tools.ToolList
import com.alenlvovich.triage.feature.tools.section
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Settings › Connection Log: every attempt, every way in it tried, why one failed, connects and drops. */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun ConnectionLogScreen() {
    val ctx = LocalContext.current
    val p = Triage.palette
    val log = remember { ConnLog.of(Core.prefs) }
    val all by log.all.collectAsState()
    var filter by remember { mutableStateOf("all") }
    var technical by remember { mutableStateOf(Core.prefs.bool("log.technical")) }
    val shown = when (filter) { "trouble" -> all.filter { it.trouble }; "connects" -> all.filter { it.text.startsWith("Connected") || it.text == "Disconnected" }; else -> all }
    val fmt = remember { SimpleDateFormat("MMM d, h:mm:ss a", Locale.getDefault()) }
    TitleBar("Connection Log") {
        TextButton(onClick = {
            (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("Triage connection log", log.text(shown).ifEmpty { "(empty)" }))
            Toast.makeText(ctx, "Copied the log", Toast.LENGTH_SHORT).show()
        }) { Text("Copy") }
        TextButton(onClick = { log.clear() }) { Text("Clear") }
    }
    ThemeBackdrop {
        ToolList {
            item(key = "filters") {
                androidx.compose.foundation.layout.FlowRow(Modifier.padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for ((id, label) in listOf("all" to "Everything", "connects" to "Connects", "trouble" to "Failed connections"))
                        FilterChip(selected = filter == id, onClick = { filter = id }, label = { Text(label) })
                    FilterChip(selected = technical, onClick = { technical = !technical; Core.prefs.putBool("log.technical", technical) }, label = { Text("Technical details") })
                }
            }
            section("${shown.size} of the last ${all.size} events", if (all.isEmpty()) "It fills in as the phone connects, tries each way in, and drops." else null, key = "log") {
                if (shown.isEmpty()) Text(if (filter == "trouble") "No failed connections" else "Nothing yet", Modifier.padding(16.dp), color = p.secondary)
                shown.forEachIndexed { i, e ->
                    if (i > 0) RowDivider()
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
                        Text(if (technical) e.text else com.alenlvovich.triage.core.link.ConnWords.log(e.text), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = if (e.trouble) p.warn else p.text)
                        Text(listOf(e.computer, fmt.format(Date(e.t))).filter { it.isNotEmpty() }.joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                    }
                }
            }
        }
    }
}
