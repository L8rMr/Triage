package com.alenlvovich.triage.feature.alerts

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.Checkbox
import com.alenlvovich.triage.ui.skin.CircularProgressIndicator
import com.alenlvovich.triage.ui.skin.FullSheet
import com.alenlvovich.triage.ui.skin.Group
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedTextField
import com.alenlvovich.triage.ui.skin.RadioButton
import com.alenlvovich.triage.ui.skin.SheetTitle
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** What a tapped notification opens: a question with its answer buttons, or an alert in its own words. Over any page, connected or not. */
@Composable
fun AskHook() {
    val open by AskCenter.open.collectAsState()
    open?.let { o ->
        val question = AskRule.buttons(o.id) != null
        FullSheet(Core.links.computers.display(o.computer), { AskCenter.open.value = null }, leave = if (question) "Not Now" else "Done", pulse = question, pad = true) { if (question) AskBody(o) else AlertBody(o) }
    }
}

/** An alert in its own words. */
@Composable
private fun AlertWords(a: ReceivedAlert) {
    val p = Triage.palette
    SheetTitle(a.title)
    if (a.text.isNotEmpty()) SelectionContainer { Text(a.text, color = p.text, style = MaterialTheme.typography.bodyLarge) }
    Text("On ${Core.links.computers.display(a.computer)}, ${AlertHistory.ago(a.at, System.currentTimeMillis() / 1000.0)}", color = p.secondary, style = MaterialTheme.typography.bodyMedium)
}

/** An alert with nothing to approve: what it said, and what you can do from here. If a question turns out to be waiting there, that takes its place. */
@Composable
private fun ColumnScope.AlertBody(o: AskCenter.Open) {
    val shown = Core.links.computers.display(o.computer)
    val p = Triage.palette
    val history by AlertCenter.history.collectAsState()
    var reached by remember(o.id) { mutableStateOf<Boolean?>(null) }
    var again by remember(o.id) { mutableStateOf(0) }
    val page = AlertPage.of(o.id)
    LaunchedEffect(o.id, again) {
        val l = AskCenter.reachable(o.computer, 30)
        reached = l != null
        if (l != null && page == null) AskCenter.refresh(l).firstOrNull()?.let { if (AskCenter.open.value == o) AskCenter.open.value = AskCenter.Open(it.id, o.computer) }
    }
    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        AlertWords(history.firstOrNull { it.id == o.id } ?: ReceivedAlert(o.id, "Your AI needs you", "", o.computer, at = System.currentTimeMillis() / 1000.0))
        when (reached) {
            null -> Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { CircularProgressIndicator(); Text("Connecting to $shown…", color = p.secondary) }
            false -> Text("Couldn't reach $shown. It may be asleep or off the internet.", color = p.secondary)
            true -> Unit
        }
    }
    if (reached != null) Row(Modifier.fillMaxWidth().padding(top = 12.dp)) {
        if (reached == false) MainButton("Try Again", Modifier.weight(1f)) { reached = null; again++ }
        else MainButton(when (page) { AlertPage.Apps -> "See Apps"; AlertPage.Space -> "See Storage"; AlertPage.Alerts -> "See Alerts"; null -> "Open Remote" }, Modifier.weight(1f)) {
            AskCenter.open.value = null; AlertCenter.openPage = page; AlertCenter.openRemote.value = o.computer
        }
    }
}

@Composable
private fun ColumnScope.AskBody(o: AskCenter.Open) {
    val shown = Core.links.computers.display(o.computer)
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var ask by remember(o.id) { mutableStateOf(AskCenter.known(o)) }        // what the phone already heard, then the computer's own word on it
    var note by remember(o.id) { mutableStateOf<String?>(null) }
    var working by remember(o.id) { mutableStateOf(false) }
    var words by remember(o.id) { mutableStateOf("") }
    val picked = remember(o.id) { mutableStateMapOf<String, Set<String>>() }
    val other = remember(o.id) { mutableStateMapOf<String, String>() }
    val history by AlertCenter.history.collectAsState()
    LaunchedEffect(o.id) {
        val l = AskCenter.reachable(o.computer, 30)
        if (l == null) { note = "Couldn't reach ${o.computer}. It's still waiting there."; return@LaunchedEffect }
        ask = AskCenter.refresh(l).firstOrNull { it.id == o.id }
        if (ask == null) note = if (l.mode.value == "full") "That one's settled: it was answered already, or the agent moved on."
            else "This phone can only look at ${o.computer}. Answering needs Full control."
    }
    fun send(j: JsonObject) {
        working = true
        scope.launch {
            val why = AskCenter.send(ctx, j, o.computer)
            working = false
            if (why == null) AskCenter.open.value = null else note = why
        }
    }
    fun simple(what: String, message: String = "") = buildJsonObject { put("id", o.id); put("answer", what); if (message.isNotBlank()) put("message", message.trim()) }

    val a = ask
    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        // what the notification said is here already, however long the computer takes
        if (a == null) history.firstOrNull { it.id == o.id }?.let { AlertWords(it) }
        if (a == null && note == null) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { CircularProgressIndicator(); Text("Connecting to $shown so you can answer…", color = p.secondary) }
        if (a != null) {
            SheetTitle(a.sentence)
            if (a.kind == "permission" && a.connector) {
                Group("Exactly what happens if you approve", Modifier.padding(top = 8.dp), card = false) {
                    SelectionContainer { Text(a.text, Modifier.fillMaxWidth().themedCard().padding(16.dp), color = p.text, style = MaterialTheme.typography.bodyLarge) }
                    Text("On $shown", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                }
            } else if (a.kind == "permission") {
                Group("What Triage can see in it", Modifier.padding(top = 8.dp), card = false) {
                    LocalSkin.current.Facts(AskPlain.notes(a.title, a.text).map { n -> noteIcon(n).let { (icon, name) -> IconSpec(icon, name) } to n }, Modifier)
                }
                Group(if (a.text.lines().count { it.isNotBlank() } > 1) "The exact commands" else "The exact command", Modifier.padding(top = 10.dp), card = false) {
                    val code = LocalSkin.current.code(MaterialTheme.typography.bodyLarge)
                    SelectionContainer { Text(a.text, Modifier.fillMaxWidth().themedCard().padding(16.dp), color = if (code.color == androidx.compose.ui.graphics.Color.Unspecified) p.text else code.color, style = code) }
                    Text(listOfNotNull(a.folder.takeIf { it.isNotEmpty() }?.let { "In $it" }, "on $shown").joinToString(", ").replaceFirstChar { it.uppercase() }, style = MaterialTheme.typography.bodySmall, color = p.secondary)
                }
            } else if (a.kind != "choice") SelectionContainer { Text(a.text, color = p.text, style = MaterialTheme.typography.bodyLarge) }
            history.firstOrNull { it.id == a.id && it.told }?.let {
                Text("Asked ${com.alenlvovich.triage.feature.home.HomeText.ago(System.currentTimeMillis() / 1000.0 - it.at).substringBefore(",")} ago. ${if (a.connector) "It waits for 10 minutes. After that, nothing happens." else "It waits here for about an hour, then goes back to the computer."}", color = p.secondary, style = MaterialTheme.typography.bodyMedium)
            }
            if (a.cut) Text("This is only the first part. It's too long to approve from here: see the rest on the computer.", color = p.warn, style = MaterialTheme.typography.bodyMedium)
            for (c in a.choices) {
                GroupLabel(c.question, Modifier.padding(top = 6.dp))
                for (opt in c.options) {
                    val on = opt in picked[c.question].orEmpty()
                    val tap: () -> Unit = {
                        val had = picked[c.question].orEmpty()
                        if (c.many) { picked[c.question] = if (on) had - opt else had + opt } else { picked[c.question] = setOf(opt); other.remove(c.question) }
                    }
                    Row((if (c.many) Modifier.toggleable(on, role = Role.Checkbox) { tap() } else Modifier.selectable(on, role = Role.RadioButton, onClick = tap)).fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        if (c.many) Checkbox(on, null) else RadioButton(on, null)
                        Text(opt, color = p.text, style = MaterialTheme.typography.bodyLarge)
                    }
                }
                OutlinedTextField(other[c.question].orEmpty(), { other[c.question] = it; if (it.isNotEmpty() && !c.many) picked.remove(c.question) }, Modifier.fillMaxWidth(), placeholder = { Text("Something else") })
            }
            if (a.kind != "choice") OutlinedTextField(words, { words = it }, Modifier.fillMaxWidth().padding(top = 10.dp), label = { Text(if (a.kind == "reply") androidx.compose.ui.text.AnnotatedString("What should it do next?") else androidx.compose.ui.text.buildAnnotatedString {
                append("Why not"); pushStyle(androidx.compose.ui.text.SpanStyle(color = p.secondary, fontWeight = FontWeight.Normal)); append(" (if you deny it)"); pop() }) }, placeholder = if (a.kind == "reply") null else ({ Text("Optional") }))
        }
        note?.let { Text(it, color = p.warn, style = MaterialTheme.typography.bodyLarge) }
    }
    if (a != null) com.alenlvovich.triage.ui.components.Handed { Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (a.kind != "reply") MainButton("Deny", Modifier.weight(1f), ButtonKind.Other, enabled = !working) { send(simple("deny", words)) }
        when (a.kind) {
            "permission" -> MainButton("Approve", Modifier.weight(1f), enabled = !working && !a.cut) { send(simple("allow")) }
            "choice" -> { val ans = AskRule.answers(a.choices, picked, other); MainButton("Send", Modifier.weight(1f), enabled = !working && ans.size == a.choices.size) { send(AskRule.choose(a.id, ans)) } }
            else -> MainButton("Send", Modifier.weight(1f), enabled = !working && words.isNotBlank()) { send(simple("reply", words)) }
        }
    } }
}

/** A picture for each thing Triage can see in a request. */
private fun noteIcon(n: String): Pair<androidx.compose.ui.graphics.vector.ImageVector, String> = when {
    "online" in n -> Icons.Filled.Share to "send"
    "history" in n -> Icons.Filled.History to "history"
    "scripts" in n -> Icons.Filled.PlayArrow to "play"
    "delete" in n -> Icons.Filled.Delete to "trash"
    "passwords" in n -> Icons.Filled.Lock to "lock"
    "software" in n -> Icons.Filled.Download to "download"
    "internet" in n -> Icons.Filled.Language to "browsers"
    "can't tell" in n -> Icons.Filled.Warning to "warning"
    else -> Icons.Filled.Info to "info"
}
