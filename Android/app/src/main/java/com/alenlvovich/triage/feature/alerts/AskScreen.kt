package com.alenlvovich.triage.feature.alerts

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.theme.Triage
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Info
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** The whole request, and your answer. Lives in the tab shell, over any page. */
@Composable
fun AskHook() {
    val open by AskCenter.open.collectAsState()
    open?.let { o ->
        Dialog(onDismissRequest = { AskCenter.open.value = null }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Surface(Modifier.fillMaxSize(), color = Triage.palette.bg) { AskBody(o) }
        }
    }
}

@Composable
private fun AskBody(o: AskCenter.Open) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var ask by remember(o.id) { mutableStateOf<PhoneAsk?>(null) }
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

    Column(Modifier.fillMaxSize().safeDrawingPadding().padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                val about = ask?.about.orEmpty()
                if (about.isNotEmpty()) Text("${ask?.from} wants to", style = MaterialTheme.typography.bodyLarge, color = p.secondary)
                Text(about.ifEmpty { ask?.headline ?: "Your AI" }, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = p.text)
                Text(listOfNotNull(ask?.folder?.takeIf { it.isNotEmpty() }?.let { "In $it" }, "on ${o.computer}").joinToString(" "), style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
            TextButton(onClick = { AskCenter.open.value = null }) { Text("Not now") }
        }
        val a = ask
        if (a == null && note == null) CircularProgressIndicator()
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (a != null) {
                if (a.kind == "permission") {
                    Text("What Triage can see in it", color = p.secondary, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    for (n in AskPlain.notes(a.title, a.text)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        androidx.compose.material3.Icon(Icons.Filled.Info, null, Modifier.padding(top = 1.dp), tint = p.accent)
                        Text(n, color = p.text, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                    }
                    Text("Exactly what it will do", Modifier.padding(top = 6.dp), color = p.secondary, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                }
                if (a.kind != "choice") SelectionContainer {
                    Text(a.text, if (a.kind == "permission") Modifier.fillMaxWidth().themedCard().padding(16.dp) else Modifier, color = p.text, style = MaterialTheme.typography.bodyMedium, fontFamily = if (a.kind == "permission") FontFamily.Monospace else null)
                }
                history.firstOrNull { it.id == a.id && it.told }?.let {
                    Text("Asked ${com.alenlvovich.triage.feature.home.HomeText.ago(System.currentTimeMillis() / 1000.0 - it.at).substringBefore(",")} ago. It waits here for about an hour, then goes back to the computer.", color = p.secondary, style = MaterialTheme.typography.bodyMedium)
                }
                if (a.cut) Text("This is only the first part. It's too long to approve from here: see the rest on the computer.", color = p.warn, style = MaterialTheme.typography.bodySmall)
                for (c in a.choices) {
                    Text(c.question, fontWeight = FontWeight.SemiBold, color = p.text)
                    for (opt in c.options) {
                        val on = opt in picked[c.question].orEmpty()
                        val tap: () -> Unit = {
                            val had = picked[c.question].orEmpty()
                            if (c.many) { picked[c.question] = if (on) had - opt else had + opt } else { picked[c.question] = setOf(opt); other.remove(c.question) }
                        }
                        Row(Modifier.fillMaxWidth().clickable(onClick = tap), verticalAlignment = Alignment.CenterVertically) {
                            if (c.many) Checkbox(on, onCheckedChange = { tap() }) else RadioButton(on, onClick = tap)
                            Text(opt, color = p.text)
                        }
                    }
                    OutlinedTextField(other[c.question].orEmpty(), { other[c.question] = it; if (it.isNotEmpty() && !c.many) picked.remove(c.question) }, Modifier.fillMaxWidth(), label = { Text("Something else") })
                }
                if (a.kind != "choice") OutlinedTextField(words, { words = it }, Modifier.fillMaxWidth(), label = { Text(if (a.kind == "reply") "What should it do next?" else "Why not (if you deny it)") })
            }
            note?.let { Text(it, color = p.warn, style = MaterialTheme.typography.bodyMedium) }
        }
        if (a != null) com.alenlvovich.triage.ui.components.Handed { Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (a.kind != "reply") MainButton("Deny", Modifier.weight(1f), ButtonKind.Soft, enabled = !working) { send(simple("deny", words)) }
            when (a.kind) {
                "permission" -> MainButton("Approve", Modifier.weight(1f), enabled = !working && !a.cut) { send(simple("allow")) }
                "choice" -> { val ans = AskRule.answers(a.choices, picked, other); MainButton("Send", Modifier.weight(1f), enabled = !working && ans.size == a.choices.size) { send(AskRule.choose(a.id, ans)) } }
                else -> MainButton("Send", Modifier.weight(1f), enabled = !working && words.isNotBlank()) { send(simple("reply", words)) }
            }
        } }
    }
}
