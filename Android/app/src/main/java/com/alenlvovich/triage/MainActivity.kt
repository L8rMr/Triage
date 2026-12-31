package com.alenlvovich.triage

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.ui.components.ProLocked
import com.alenlvovich.triage.ui.connect.ConnectScreen
import com.alenlvovich.triage.ui.nav.MainShell
import com.alenlvovich.triage.ui.skin.AlertDialog
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.TriageTheme
import kotlinx.coroutines.delay

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // only a fresh launch: turning the phone rebuilds the activity with the same intent, which ran the link again
        if (savedInstanceState == null) handle(intent)
        setContent {
            TriageTheme {
                // locked: the app leaves the screen (its dialogs and sheets too) and comes back where it was
                val locked by com.alenlvovich.triage.core.AppLock.locked.collectAsState()
                val keep = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
                if (locked) LockScreen { com.alenlvovich.triage.core.AppLock.ask(this) }
                else keep.SaveableStateProvider("app") { Root() }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    /** One-tap activation: https://triage.fyi/activate#TRIAGE-… or triage://license?key=TRIAGE-… */
    private fun handle(intent: Intent?) {
        // long-press the app icon › "Open Lich": straight to that computer
        if (intent?.action == com.alenlvovich.triage.ui.nav.Shortcuts.ACTION) {
            if (intent.getStringExtra(com.alenlvovich.triage.ui.nav.Shortcuts.TOKEN) != com.alenlvovich.triage.ui.nav.Shortcuts.token(this)) return
            intent.getStringExtra(com.alenlvovich.triage.ui.nav.Shortcuts.EXTRA)?.let { Core.links.switchTo(it, Core.discovery.found.value) }
            return
        }
        val uri = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.dataString ?: return
        com.alenlvovich.triage.core.Guide.asked(uri)?.let { com.alenlvovich.triage.core.GuideWalk.want.value = it; return }      // it waits until a computer is on screen
        Core.pro.activate(uri)
    }

    // Switching apps for a moment keeps the connection: hang up only after a while in the background. Reconnecting
    // over cellular takes a few seconds (the introducer, punching through), so a quick switch shouldn't pay that.
    private val idle = android.os.Handler(android.os.Looper.getMainLooper())
    private val hangUp = Runnable { Core.links.suspendAll() }

    override fun onStart() {
        super.onStart()
        com.alenlvovich.triage.core.AppLock.onStart(this)
        idle.removeCallbacks(hangUp)
        com.alenlvovich.triage.feature.settings.UpdateJob.foreground = true
        com.alenlvovich.triage.feature.settings.UpdateJob.offer(this)      // an update finished while you were away
        com.alenlvovich.triage.ui.nav.Shortcuts.update(this)   // the icon's computer list stays current
        Core.discovery.start()
        Core.links.resumeAll()
        Core.pro.refresh()
        Core.pro.checkIn()
    }

    override fun onStop() {
        if (!isChangingConfigurations) com.alenlvovich.triage.core.AppLock.onStop()
        com.alenlvovich.triage.feature.settings.UpdateJob.foreground = false
        if (!isChangingConfigurations) idle.postDelayed(hangUp, 2 * 60_000L)       // turning the phone isn't leaving
        Core.discovery.stop()
        super.onStop()
    }
}

@Composable
private fun LockScreen(unlock: () -> Unit) {
    val p = com.alenlvovich.triage.ui.theme.Triage.palette
    val note by com.alenlvovich.triage.core.AppLock.note.collectAsState()
    androidx.compose.material3.Surface(Modifier.fillMaxSize(), color = p.bg) {
        Column(Modifier.fillMaxSize().padding(32.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(18.dp, Alignment.CenterVertically)) {
            Text("Triage is locked", style = androidx.compose.material3.MaterialTheme.typography.headlineSmall, color = p.text)
            note?.let { Text(it, color = p.secondary) }
            com.alenlvovich.triage.ui.skin.Button(onClick = unlock) { Text("Unlock") }
        }
    }
}

/** The computer on screen; the others stay connected underneath (Links). */
@Composable
private fun Root() {
    val link by Core.links.active.collectAsState()
    val phase by link.phase.collectAsState()
    val found by Core.discovery.found.collectAsState()
    val cards by Core.links.cards.all.collectAsState()
    val asking by Core.pro.asking.collectAsState()
    val note by Core.pro.note.collectAsState()

    // Paired before? Walk straight back in as soon as discovery sees that computer.
    LaunchedEffect(found) { Core.links.discovered(found) }
    // Not on its Wi-Fi? After a moment, go the long way round with the card it handed over.
    LaunchedEffect(link, cards.size) { delay(2500); Core.links.fallBack(Core.discovery.found.value) }
    // On screen and connected: bring back the other computers that were connected last time.
    val session by link.session.collectAsState()
    LaunchedEffect(session) { if (session > 0) Core.links.keepUp(found) }

    Box(Modifier.fillMaxSize()) {
        if (phase == Phase.Ready) MainShell(link, onPairAnother = { Core.links.addAnother() })
        else {
            val files by com.alenlvovich.triage.ui.connect.PhoneOnly.open.collectAsState()
            if (files) com.alenlvovich.triage.ui.nav.PhoneFilesShell { com.alenlvovich.triage.ui.connect.PhoneOnly.open.value = false }
            else ConnectScreen(link, BuildConfigInfo.version)
        }
        note?.let {
            com.alenlvovich.triage.ui.skin.LocalSkin.current.Note(it, null, Modifier.align(Alignment.BottomCenter).systemBarsPadding().padding(16.dp)) {}
        }
    }
    // A tapped alert, and answering an AI agent: over any page, and over the connect screen while the computer is still being found.
    com.alenlvovich.triage.feature.alerts.AskHook()
    // The launch after a crash: one question, and the report goes only on Send.
    val crashed by TriageApp.crashes.asking.collectAsState()
    if (crashed) AlertDialog(
        onDismissRequest = { TriageApp.crashes.answer(false) },
        title = { Text("Triage hit a problem last time") },
        text = { Text("Send a crash report to help fix it? It says what kind of error it was, where in Triage's code it happened, and your Triage and Android versions. No file names, screenshots, or anything you typed.") },
        confirmButton = { TextButton(onClick = { TriageApp.crashes.answer(true) }) { Text("Send report") } },
        dismissButton = { TextButton(onClick = { TriageApp.crashes.answer(false) }) { Text("Don't send") } },
    )
    asking?.let { f ->
        AlertDialog(
            onDismissRequest = { Core.pro.asking.value = null },
            confirmButton = { TextButton(onClick = { Core.pro.asking.value = null }) { Text("Not now") } },
            text = { Column { ProLocked(f) } },
        )
    }
}
