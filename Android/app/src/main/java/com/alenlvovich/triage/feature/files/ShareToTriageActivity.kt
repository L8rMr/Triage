package com.alenlvovich.triage.feature.files

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.IntentCompat
import com.alenlvovich.triage.MainActivity
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.ui.components.ProLocked
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.theme.Triage
import com.alenlvovich.triage.ui.theme.TriageTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Something shared to Triage from any app: files go to a folder on the computer, text to its clipboard. */
data class Shared(val uri: Uri, val name: String, val size: Long?)

/**
 * "Share to Triage": Android's share sheet hands us files (or text) from any app, and we send them to the computer on
 * screen, into its Downloads unless you pick another folder. Text goes to the computer's clipboard.
 */
class ShareToTriageActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val i = intent
        val uris: List<Uri> = when (i?.action) {
            Intent.ACTION_SEND -> listOfNotNull(IntentCompat.getParcelableExtra(i, Intent.EXTRA_STREAM, Uri::class.java))
            Intent.ACTION_SEND_MULTIPLE -> IntentCompat.getParcelableArrayListExtra(i, Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
            else -> emptyList()
        }
        val text = if (uris.isEmpty()) i?.getStringExtra(Intent.EXTRA_TEXT) else null
        val items = uris.map { u -> Shared(u, PhoneFiles.nameOf(this, u), sizeOf(u)) }
        setContent { TriageTheme { ShareScreen(items, text, onDone = { finish() }, openApp = { startActivity(Intent(this, MainActivity::class.java)); finish() }) } }
    }

    private fun sizeOf(u: Uri): Long? = runCatching {
        contentResolver.query(u, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
    }.getOrNull()

    override fun onStart() {
        super.onStart()
        Core.discovery.start()
        Core.links.resumeAll()
        Core.pro.refresh()
    }

    override fun onStop() {
        if (isFinishing) { Core.links.suspendAll(); Core.discovery.stop() }
        super.onStop()
    }
}

@Composable
private fun ShareScreen(items: List<Shared>, text: String?, onDone: () -> Unit, openApp: () -> Unit) {
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val c = rememberChrome()
    val link by Core.links.active.collectAsState()
    val phase by link.phase.collectAsState()
    val name by link.macName.collectAsState()
    val info by link.info.collectAsState()
    val used by Core.links.computers.all.collectAsState()
    val found by Core.discovery.found.collectAsState()
    val asking by Core.pro.asking.collectAsState()
    var dir by remember { mutableStateOf<String?>(null) }
    var picking by remember { mutableStateOf(false) }
    var done by remember { mutableStateOf(false) }
    val ready = phase == Phase.Ready
    val w = link.words
    val target = dir ?: info?.home?.let { Paths.join(it, "Downloads") }

    // the same walk back in as the app: discovery first, then the long way round
    LaunchedEffect(found) { Core.links.discovered(found) }
    LaunchedEffect(link) { delay(2500); Core.links.fallBack(Core.discovery.found.value) }

    fun send() {
        if (!Core.pro.allow("Remote files")) return
        val to = target ?: return
        scope.launch {
            var sent = 0
            for (s in items) {
                c.busy = "Sending ${s.name}…"; c.progress = 0.0
                // straight from the shared file, a piece at a time: a 1–2 GB video no longer fails to read
                val input = withContext(Dispatchers.IO) { runCatching { ctx.contentResolver.openInputStream(s.uri) }.getOrNull() }
                if (input == null) { c.error = "Couldn't read ${s.name}"; continue }
                try {
                    withContext(Dispatchers.IO) { input.use { link.upload(it, PhoneFiles.sizeOf(ctx, s.uri), s.name, to) { p -> c.progress = p } } }
                    sent++
                } catch (e: Exception) { c.fail(e); break }
            }
            c.busy = null
            if (sent > 0) { c.say(FileWords.sent(sent, name)); done = true; delay(1500); onDone() }
        }
    }

    fun sendText() {
        val t = text ?: return
        scope.launch {
            try { link.call("setClipboard", args("text" to t)); c.say("On $name's clipboard"); done = true; delay(1500); onDone() } catch (e: Exception) { c.fail(e) }
        }
    }

    ThemeBackdrop(Modifier.systemBarsPadding()) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(if (ready) "Send to $name" else "Send to your computer", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = p.text)
            when {
                used.isEmpty() && !ready -> {
                    Text("Pair this phone with your Mac or PC in Triage first, then share again.", color = p.secondary)
                    Button(onClick = openApp) { Text("Open Triage") }
                }
                !ready -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    CircularProgressIndicator(Modifier.size(20.dp), color = p.accent, strokeWidth = 2.dp)
                    Text(if (phase is Phase.Failed) (phase as Phase.Failed).why else "Connecting to ${name.ifEmpty { "your computer" }}…", color = p.secondary)
                }
            }
            if (text != null) {
                Column(Modifier.fillMaxWidth().themedCard().padding(14.dp)) {
                    Text(text, color = p.text, maxLines = 8, overflow = TextOverflow.Ellipsis)
                }
                Button(onClick = { sendText() }, enabled = ready && !done, modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = p.accent)) {
                    Icon(Icons.Filled.ContentPaste, null); Text("  Put on $name's clipboard")
                }
            } else if (items.isEmpty()) {
                Text("Nothing to send.", color = p.secondary)
            } else {
                Column(Modifier.fillMaxWidth().themedCard()) {
                    items.forEachIndexed { i, s ->
                        if (i > 0) HorizontalDivider(color = p.stroke.copy(alpha = 0.5f))
                        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(s.name, Modifier.weight(1f), color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            s.size?.let { Text(Fmt.bytes(it.toDouble()), style = MaterialTheme.typography.labelSmall, color = p.secondary) }
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().themedCard().padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.Folder, null, tint = p.accent)
                    Column(Modifier.weight(1f).padding(start = 12.dp)) {
                        Text("Into", style = MaterialTheme.typography.labelSmall, color = p.secondary)
                        Text(target?.let { Paths.tilde(it, info?.home) } ?: "Downloads", color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    TextButton(onClick = { picking = true }, enabled = ready) { Text("Change…") }
                }
                Button(onClick = { send() }, enabled = ready && !done && target != null, modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = p.accent)) {
                    Text(if (items.size == 1) "Send to ${name.ifEmpty { w.mac }}" else "Send ${items.size} files to ${name.ifEmpty { w.mac }}", fontWeight = FontWeight.SemiBold)
                }
            }
            OutlinedButton(onClick = onDone, Modifier.fillMaxWidth()) { Text(if (done) "Done" else "Cancel") }
        }
        Box(Modifier.fillMaxSize()) { ChromeOverlay(c) }
    }
    if (picking) target?.let { start ->
        FolderPicker(start, "Choose", onCancel = { picking = false }) { d -> picking = false; dir = d }
    }
    asking?.let { f ->
        AlertDialog(onDismissRequest = { Core.pro.asking.value = null },
            confirmButton = { TextButton(onClick = { Core.pro.asking.value = null }) { Text("Not now") } },
            text = { Column { ProLocked(f) } })
    }
}
