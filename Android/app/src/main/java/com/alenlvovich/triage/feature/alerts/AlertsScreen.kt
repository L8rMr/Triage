package com.alenlvovich.triage.feature.alerts

import com.alenlvovich.triage.ui.components.UndoOffer
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.feature.tools.section
import com.alenlvovich.triage.feature.tools.rememberToolState
import com.alenlvovich.triage.feature.tools.openTool
import com.alenlvovich.triage.feature.tools.macName
import com.alenlvovich.triage.feature.tools.canEdit
import com.alenlvovich.triage.feature.tools.ToolList
import com.alenlvovich.triage.feature.tools.ToolChrome
import com.alenlvovich.triage.feature.tools.Quiet
import com.alenlvovich.triage.feature.tools.RowPad
import com.alenlvovich.triage.feature.tools.RowDivider
import com.alenlvovich.triage.feature.tools.ReportRow
import com.alenlvovich.triage.feature.tools.Report
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.link.Computers
import com.alenlvovich.triage.core.link.args
import androidx.compose.material3.Switch
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.foundation.layout.heightIn
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import com.alenlvovich.triage.ui.components.SwipeTint
import com.alenlvovich.triage.ui.components.SwipeRow
import com.alenlvovich.triage.ui.components.SwipeAction
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.NotificationsOff
import androidx.compose.material.icons.filled.Science
import androidx.compose.material.icons.filled.SmartToy
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.components.ProGate
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.components.readable
import com.alenlvovich.triage.ui.theme.Triage
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Serializable data class UndoChange(val id: String, val t: Double = 0.0, val title: String = "", val count: Int = 0)

/** Alerts: what's waiting, what you can put back, what happened, and what to hear about (AlertsScreen on the iPhone). */
@Composable
fun AlertsScreen(nav: NavHostController) {
    val list by AlertCenter.history.collectAsState()
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    val sel = list.firstOrNull { it.id == open }
    if (sel != null) {
        BackHandler { open = null }
        AlertDetail(sel) { open = null }
        return
    }
    val p = Triage.palette
    val s = rememberToolState()
    val scope = rememberCoroutineScope()
    val link by Core.repo.link.collectAsState()
    val ops by link.ops.collectAsState()
    val name = macName()
    val edit = canEdit()
    val pro by Core.pro.state.collectAsState()
    val nicks by Core.links.computers.nicks.collectAsState()
    val shown = { n: String -> nicks[n] ?: Computers.pretty(n) }
    val asks by AskCenter.waiting.collectAsState()
    val waiting = asks.entries.sortedBy { it.key }.flatMap { (c, l) -> l.map { c to it } }
    val earlier = list.filter { a -> waiting.none { it.second.id == a.id } }
    var changes by remember { mutableStateOf<List<UndoChange>>(emptyList()) }
    var watch by remember { mutableStateOf<List<ReportRow>>(emptyList()) }

    suspend fun loadChanges() { changes = if ("undoList" in link.ops.value) runCatching { Core.repo.fetch<List<UndoChange>>("undoList", field = "changes") }.getOrDefault(emptyList()) else emptyList() }
    // the two people look for; the rest are one tap away in All alerts
    suspend fun loadWatch() {
        val rows = if ("toolReport" !in link.ops.value || !link.open) emptyList() else runCatching { Core.repo.fetch<Report>("toolReport", args("id" to "alerts")) }.getOrNull()?.sections.orEmpty().flatMap { it.rows }
        watch = listOf("disk", "hot").mapNotNull { id -> rows.firstOrNull { it.id == id && it.flip.isNotEmpty() } }
    }
    suspend fun load() { AskCenter.refresh(link); loadChanges(); loadWatch() }
    LaunchedEffect(link) { load(); AlertCenter.markAllRead() }

    HelpBar("Alerts", "Questions from AI agents, things Triage moved that you can put back, and every alert this phone got. Choose what to hear about at the bottom.")
    ToolChrome(s) {
        ToolList(onRefresh = { load() }) {
            if (waiting.isNotEmpty()) item(key = "waiting") {
                Column(Modifier.padding(bottom = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionLabel("Waiting for you", Modifier.padding(start = 4.dp))
                    for ((c, a) in waiting) TriageCard {
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Icon(Icons.Outlined.Notifications, null, tint = p.accent)
                            Column {
                                Text(a.headline, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                                Text(shown(c), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                            }
                        }
                        Spacer(Modifier.size(14.dp))
                        MainButton("Review") { AskCenter.open.value = AskCenter.Open(a.id, c) }
                    }
                }
            }
            if (changes.isNotEmpty()) section("Changes you can undo", "Kept for a day on ${shown(name)}.", key = "changes") {
                changes.forEachIndexed { i, c ->
                    if (i > 0) RowDivider()
                    Row(RowPad, verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(c.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
                            Text(Fmt.date(c.t), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                        }
                        if (edit) OutlinedButton(onClick = { scope.launch { UndoOffer.undo(c.id, name); loadChanges() } }) { Text("Undo") }
                    }
                }
            }
            section("Earlier", key = "earlier") {
                if (earlier.isEmpty()) Quiet("Nothing yet. Alerts you get on this phone stay here.")
                earlier.take(30).forEachIndexed { i, a ->
                    if (i > 0) RowDivider()
                    Row(Modifier.clickable { open = a.id }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Column(Modifier.weight(1f)) {
                            Text(a.title, style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text(a.line(Fmt.date(a.at)), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                        }
                        if (a.ask && a.end == null) OutlinedButton(onClick = { AskCenter.open.value = AskCenter.Open(a.id, a.computer) }) { Text("Review") }
                        else if (a.end == "over") OutlinedButton(onClick = { AlertCenter.openPage = null; AlertCenter.openRemote.value = a.computer }) { Text("Open Remote") }
                    }
                }
                if (earlier.isNotEmpty()) { RowDivider(); TextButton(onClick = { AlertCenter.clear() }, Modifier.padding(horizontal = 4.dp)) { Text("Clear") } }
            }
            item(key = "tell") {
                Column(Modifier.padding(bottom = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionLabel("What to tell me about", Modifier.padding(start = 4.dp))
                    TriageCard(padding = 0) {
                        if (pro.isUnlocked) { Column(RowPad) { AlertsStatus(card = false) }; RowDivider() }
                        else { Text("AI questions are part of the full version", Modifier.clickable { Core.pro.allow("AI alerts") }.then(RowPad), style = MaterialTheme.typography.bodyLarge, color = p.accent); RowDivider() }
                        for (r in watch) {
                            Row(RowPad, verticalAlignment = Alignment.CenterVertically) {
                                Text(r.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
                                Switch(r.on ?: false, enabled = edit, onCheckedChange = { scope.launch { s.attempt { Core.repo.call("reportAct", args("id" to "alerts", "act" to r.flip)); loadWatch() } } })
                            }
                            RowDivider()
                        }
                        if (pro.isUnlocked) { Column(RowPad) { com.alenlvovich.triage.feature.settings.BackgroundCheck(); Text(closedNote(), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary) }; RowDivider() }
                        if (watch.isNotEmpty() || "toolReport" in ops) Row(Modifier.clickable { nav.openTool("alerts") }.then(RowPad).heightIn(min = 32.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("All alerts", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
                            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = p.secondary)
                        }
                    }
                }
            }
        }
    }
}

/** Home, after the first look: ask about notifications once, in words, before Android asks its own way. */
@Composable
fun NotifyCard() {
    val allowed by AlertCenter.allowed.collectAsState()
    val link by Core.repo.link.collectAsState()
    val ops by link.ops.collectAsState()
    val demo by link.demo.collectAsState()
    var offered by remember { mutableStateOf(Core.prefs.bool("alerts.offered")) }
    if (allowed != null || offered || demo || "aiAlerts" !in ops || !link.open) return
    val p = Triage.palette
    fun done() { offered = true; Core.prefs.putBool("alerts.offered", true) }
    TriageCard {
        Text("Hear when your computer needs you", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
        Text("When an AI agent has a question. Alerts for heat and low space are under the bell.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        Spacer(Modifier.size(14.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            MainButton("Turn On", Modifier.weight(1f)) { done(); AlertCenter.ask() }
            MainButton("Not Now", Modifier.weight(1f), ButtonKind.Soft) { done() }
        }
    }
}

private fun icon(k: AlertKind): ImageVector = when (k) {
    AlertKind.Test -> Icons.Filled.Science
    AlertKind.Held -> Icons.Filled.Bedtime
    else -> Icons.Filled.SmartToy
}

@Composable
private fun AlertDetail(a: ReceivedAlert, onClose: () -> Unit) {
    val p = Triage.palette
    val clip = LocalClipboardManager.current
    val known = Core.links.computers.all.collectAsState().value.any { it.name == a.computer } || Core.links.link(a.computer) != null
    val word = if (a.isPC) "PC" else "Mac"
    ThemeBackdrop {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp).readable(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            TextButton(onClick = onClose) { Text("‹ All alerts") }
            TriageCard {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(icon(a.kind), null, tint = p.accent, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    SectionLabel(a.kind.label)
                }
                Spacer(Modifier.size(8.dp))
                Text(a.title, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = p.text)
                if (a.text.isNotEmpty()) {
                    Spacer(Modifier.size(6.dp))
                    SelectionContainer { Text(a.text, style = MaterialTheme.typography.bodyLarge, color = p.text) }
                }
                if (a.kind == AlertKind.Held) Text("Your $word held this during its quiet hours and sent it when they ended.",
                    style = MaterialTheme.typography.bodySmall, color = p.secondary, modifier = Modifier.padding(top = 6.dp))
            }
            TriageCard {
                Meta("From", a.computer)
                a.from?.let { Meta("Agent", it) }
                Meta("Sent", DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
                    .withZone(ZoneId.systemDefault()).format(Instant.ofEpochMilli((a.at * 1000).toLong())))
            }
            if (known) Button(onClick = { AlertCenter.openPage = AlertPage.of(a.id); AlertCenter.openRemote.value = a.computer }, Modifier.fillMaxWidth()) {
                Icon(Icons.Filled.DesktopWindows, null); Spacer(Modifier.width(8.dp)); Text("Open ${a.computer}'s screen")
            } else Text("This phone isn't paired with ${a.computer} any more.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            OutlinedButton(onClick = { clip.setText(AnnotatedString(a.text)) }, Modifier.fillMaxWidth()) {
                Icon(Icons.Filled.ContentCopy, null); Spacer(Modifier.width(8.dp)); Text("Copy message")
            }
            TextButton(onClick = { AlertCenter.delete(a.id); onClose() }, Modifier.fillMaxWidth()) {
                Icon(Icons.Filled.Delete, null, tint = p.warn); Spacer(Modifier.width(8.dp)); Text("Delete", color = p.warn)
            }
        }
    }
}

@Composable
private fun Meta(label: String, value: String) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
        Text(label, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        Text(value, style = MaterialTheme.typography.bodyMedium, color = p.text)
    }
}

/** On, off, or not asked yet: the same three states as the iPhone's Settings › AI alerts. Used there too. */
@Composable
fun AlertsStatus(card: Boolean = true) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val allowed by AlertCenter.allowed.collectAsState()
    val inside: @Composable () -> Unit = {
        when (allowed) {
            null -> Button(onClick = { AlertCenter.ask() }, Modifier.fillMaxWidth()) { Text("Turn on notifications") }
            true -> {
                val on by AlertCenter.enabled.collectAsState()
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("AI questions", style = MaterialTheme.typography.bodyLarge, color = p.text)
                        if (!on) Text("They still show up here, without a notification", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                    }
                    androidx.compose.material3.Switch(checked = on, onCheckedChange = { AlertCenter.setEnabled(it); com.alenlvovich.triage.feature.widgets.Background.reschedule(ctx) })
                }
            }
            false -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.NotificationsOff, null, tint = p.heat)
                    Spacer(Modifier.width(8.dp))
                    Text("Notifications are off for Triage", style = MaterialTheme.typography.bodyMedium, color = p.text)
                }
                OutlinedButton(onClick = { ctx.startActivity(AlertCenter.settingsIntent()) }, Modifier.fillMaxWidth()) {
                    Text("Allow notifications in Android settings")
                }
            }
        }
    }
    if (card) TriageCard { inside() } else inside()
}

/** Say plainly what reaches the phone while Triage is closed. */
fun closedNote(): String = when {
    com.alenlvovich.triage.core.push.Push.let { it.configured && it.token != null } -> "With Triage closed, an AI's question still gets here right away."
    AlertCenter.background -> "With Triage closed, this phone looks every 15 minutes or so" +
        (if (com.alenlvovich.triage.feature.widgets.Background.away) "" else ", on Wi-Fi only") + ". To hear an AI's question right away, keep Triage open."
    else -> "Alerts arrive while Triage is open. Turn on “Check while Triage is closed” to also look now and then."
}
