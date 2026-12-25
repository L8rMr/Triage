package com.alenlvovich.triage.feature.tools

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.DropdownMenuItem
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.Switch
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.decodeFromJsonElement

// GPU, fans, and sensors; the camera and mic; crashes; and browsers. The computer sends a headline and sections of rows,
// some with a button, and this draws whatever comes (ReportScreen.swift on the iPhone).

@Serializable data class ReportAct(val id: String, val label: String = "", val ask: String = "", val danger: Boolean = false)
/** "Over 90%": a choice on a row; picking one runs its id like a button. `on` draws a switch, and flipping it runs `flip`. */
@Serializable data class ReportChoice(val id: String, val label: String = "")
@Serializable data class ReportPick(val label: String = "", val value: String = "", val options: List<ReportChoice> = emptyList())
@Serializable data class ReportRow(val id: String, val title: String = "", val sub: String = "", val value: String = "", val bar: Double? = null, val tone: String = "plain", val act: ReportAct? = null, val on: Boolean? = null, val flip: String = "", val picks: List<ReportPick> = emptyList())
@Serializable data class ReportSection(val title: String = "", val note: String = "", val rows: List<ReportRow> = emptyList())
@Serializable data class Report(val headline: String = "", val tone: String = "ok", val live: Double = 0.0, val sections: List<ReportSection> = emptyList())

@Composable
private fun toneColor(t: String) = Triage.palette.let { p -> when (t) { "bad" -> p.warn; "warn" -> p.heat; "ok" -> p.good; else -> p.accent } }

@Composable
fun ReportScreen(id: String, title: String, help: String) {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    val link by Core.repo.link.collectAsState()
    val ops by link.ops.collectAsState()
    val old = ops.isNotEmpty() && "toolReport" !in ops
    var report by remember { mutableStateOf<Report?>(null) }
    var asking by remember { mutableStateOf<ReportAct?>(null) }
    var working by remember { mutableStateOf<String?>(null) }

    suspend fun load() { report = WireJson.decodeFromJsonElement<Report>(Core.repo.call("toolReport", args("id" to id))) }
    LaunchedEffect(old) {
        if (old) return@LaunchedEffect
        s.attempt { load() }
        while (true) {
            delay(((report?.live ?: 0.0).coerceAtLeast(1.0) * 1000).toLong())
            if ((report?.live ?: 0.0) > 0) runCatching { load() }
        }
    }

    fun act(a: ReportAct) = scope.launch {
        working = a.id
        try { s.attempt { val d = Core.repo.call("reportAct", args("id" to id, "act" to a.id)); load(); working = null; s.flash(view, d.str("said") ?: "Done") } }
        finally { working = null }
    }

    HelpBar(title, help)
    ToolChrome(s) {
        ToolList(onRefresh = { s.attempt { load() } }) {
            val r = report
            if (old) section(key = "old") { Quiet("Update Triage on the ${w.mac} to use this.") }
            else if (r == null) section(key = "wait") { Busy("Checking…") }
            else {
                section(key = "headline") {
                    Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Box(Modifier.size(9.dp).background(toneColor(r.tone), CircleShape))
                        Text(r.headline, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                    }
                }
                r.sections.forEachIndexed { i, sec ->
                    val note = sec.note.ifEmpty { null }
                    if (sec.rows.isEmpty()) section(sec.title, key = "s$i") { Quiet(note ?: "Nothing here.") }
                    else rows(sec.rows, key = { "$i/${it.id}" }, header = sec.title, footer = note, headerKey = "s$i") { row ->
                        ReportLine(row, edit, working) { if (it.ask.isEmpty()) act(it) else asking = it }
                    }
                }
            }
        }
    }
    asking?.let { a ->
        Confirm(a.ask, action = a.label, danger = a.danger, onDismiss = { asking = null }) { act(a) }
    }
}

@Composable
private fun ReportLine(r: ReportRow, edit: Boolean, working: String?, ask: (ReportAct) -> Unit) {
    val p = Triage.palette
    Column(RowPad, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Column(Modifier.weight(1f)) {
                Text(r.title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                if (r.sub.isNotEmpty()) Text(r.sub, style = MaterialTheme.typography.bodySmall, color = if (r.tone == "warn" && r.value.isEmpty()) p.heat else p.secondary)
            }
            if (r.value.isNotEmpty()) Text(r.value, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.End,
                color = if (r.tone == "bad" || r.tone == "warn") toneColor(r.tone) else p.text)
            if (r.on != null) Switch(r.on, enabled = edit && working == null, onCheckedChange = { ask(ReportAct(r.flip)) }, modifier = Modifier.semantics { contentDescription = r.title })
        }
        if (r.picks.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (c in r.picks) Box {
                var open by remember { mutableStateOf(false) }
                OutlinedButton(onClick = { open = true }, enabled = edit && working == null) { Text("${c.label} ${c.value}") }
                DropdownMenu(open, onDismissRequest = { open = false }) {
                    for (o in c.options) DropdownMenuItem(text = { Text(o.label, fontWeight = if (o.label == c.value) FontWeight.Bold else null) }, onClick = { open = false; ask(ReportAct(o.id)) })
                }
            }
        }
        if (r.bar != null) SizeBar(r.bar, color = if (r.tone == "bad" || r.tone == "warn") toneColor(r.tone) else null)
        if (r.act != null && edit) OutlinedButton(onClick = { ask(r.act) }, enabled = working == null) { Text(if (working == r.act.id) "Working…" else r.act.label) }
    }
}
