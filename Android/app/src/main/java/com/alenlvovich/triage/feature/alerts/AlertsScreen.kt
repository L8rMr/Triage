package com.alenlvovich.triage.feature.alerts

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
import androidx.compose.material.icons.filled.CheckCircle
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

/** "Your AI needs you": the alerts this phone got, newest first, and one alert in full. Part of Triage Pro. */
@Composable
fun AlertsScreen(nav: NavHostController) {
    ProGate("AI alerts") { AlertsBody() }
}

@Composable
private fun AlertsBody() {
    val list by AlertCenter.history.collectAsState()
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    val sel = list.firstOrNull { it.id == open }
    if (sel != null) {
        BackHandler { open = null }
        AlertDetail(sel) { open = null }
        return
    }
    val p = Triage.palette
    val now = System.currentTimeMillis() / 1000.0
    val offset = java.util.TimeZone.getDefault().getOffset(System.currentTimeMillis()) / 1000
    ThemeBackdrop {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item { AlertsStatus() }
            if (list.isEmpty()) item {
                TriageCard {
                    Text("No alerts yet", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                    Text("When an AI agent on your computer needs you, it shows up here and as a notification.",
                        style = MaterialTheme.typography.bodySmall, color = p.secondary)
                }
            } else {
                item {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        SectionLabel("Recent", Modifier.weight(1f))
                        if (AlertHistory.unread(list) > 0) TextButton(onClick = { AlertCenter.markAllRead() }) { Text("Mark all read") }
                        TextButton(onClick = { AlertCenter.clear() }) { Text("Clear") }
                    }
                }
                for ((section, rows) in list.groupBy { AlertHistory.section(it.at, now, offset) }) {
                    item(key = "h-$section") { SectionLabel(section, Modifier.padding(top = 4.dp)) }
                    // swipe one away like a notification on the iPhone (Notification Center); tap opens it
                    items(rows, key = { it.id }) { a ->
                        SwipeRow(trailing = listOf(SwipeAction("Delete", SwipeTint.destructive, Icons.Filled.Delete) { AlertCenter.delete(a.id) })) {
                            AlertRow(a, now) { open = a.id; AlertCenter.markRead(a.id) }
                        }
                    }
                }
            }
            item { HowToCard() }
        }
    }
}

private fun icon(k: AlertKind): ImageVector = when (k) {
    AlertKind.Test -> Icons.Filled.Science
    AlertKind.Held -> Icons.Filled.Bedtime
    else -> Icons.Filled.SmartToy
}

@Composable
private fun AlertRow(a: ReceivedAlert, now: Double, onClick: () -> Unit) {
    val p = Triage.palette
    TriageCard(Modifier.clickable(onClick = onClick), padding = 14) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
            Icon(icon(a.kind), null, tint = if (a.read) p.secondary else p.accent)
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(a.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium,
                        fontWeight = if (a.read) FontWeight.Medium else FontWeight.Bold, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (!a.read) Box(Modifier.padding(start = 6.dp).size(8.dp).background(p.accent, CircleShape))
                }
                if (a.text.isNotEmpty()) Text(a.text, style = MaterialTheme.typography.bodySmall, color = p.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text("${a.computer} · ${AlertHistory.ago(a.at, now)}", style = MaterialTheme.typography.labelSmall, color = p.secondary)
            }
        }
    }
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
fun AlertsStatus() {
    val p = Triage.palette
    val ctx = LocalContext.current
    val allowed by AlertCenter.allowed.collectAsState()
    TriageCard {
        when (allowed) {
            null -> Button(onClick = { AlertCenter.ask() }, Modifier.fillMaxWidth()) { Text("Turn on AI alerts") }
            true -> {
                val on by AlertCenter.enabled.collectAsState()
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(if (on) Icons.Filled.CheckCircle else Icons.Filled.NotificationsOff, null, tint = if (on) p.good else p.secondary)
                    Spacer(Modifier.width(8.dp))
                    Column(Modifier.weight(1f)) {
                        Text(if (on) "On" else "Off", style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                        if (!on) Text("Alerts still land in Recent alerts, without a notification", style = MaterialTheme.typography.bodySmall, color = p.secondary)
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
}

/** How an agent sends one, and what Android can't do that the iPhone can. */
@Composable
private fun HowToCard() {
    val p = Triage.palette
    TriageCard {
        SectionLabel("How it works")
        Spacer(Modifier.size(6.dp))
        Text("When an AI agent on your computer needs you (a sign-in, a payment, an Allow button), it runs `triage notify` and this phone shows an alert. Tap it to open that computer's screen. Set up the command in Triage's Settings on the computer, under iPhone.",
            style = MaterialTheme.typography.bodySmall, color = p.secondary)
        Spacer(Modifier.size(8.dp))
        Text("triage notify \"Waiting at a sign-in\" --from \"Claude Code\"", style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
            color = p.text, modifier = Modifier.fillMaxWidth().background(p.bg).padding(8.dp))
        Spacer(Modifier.size(8.dp))
        Text(closedNote(), style = MaterialTheme.typography.bodySmall, color = p.secondary)
    }
}

/** Android has no iCloud push: say plainly what reaches the phone while Triage is closed. */
fun closedNote(): String =
    if (AlertCenter.background) "With Triage closed, Android has no iCloud push like the iPhone: Triage looks in about every 15 minutes while you're on Wi-Fi, and catches alerts sent while it's connected. Alerts sent in between don't reach this phone, so keep Triage open when you're waiting on your AI."
    else "Alerts arrive while Triage is open. Turn on background checks in Settings to also look in while it's closed."
