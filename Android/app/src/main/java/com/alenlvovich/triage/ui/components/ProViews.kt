package com.alenlvovich.triage.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.theme.Triage

/** `ProGate("Remote screen") { RemoteScreen() }`: the screen when unlocked, the calm locked card when not. */
@Composable
fun ProGate(feature: String, content: @Composable () -> Unit) {
    val s by Core.pro.state.collectAsState()
    if (s.isUnlocked) content()
    else ThemeBackdrop {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            ProLocked(feature)
        }
    }
}

/** The locked card. No prices and no buying here (Play policy): a trial, a key, or a computer that has Pro. */
@Composable
fun ProLocked(feature: String, modifier: Modifier = Modifier) {
    val p = Triage.palette
    val s by Core.pro.state.collectAsState()
    TriageCard(modifier.readable(), padding = 20) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(Icons.Filled.Lock, null, tint = p.secondary)
            Text(feature, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            Text("Part of Triage Pro." + if (!s.trialStarted) " Try it free for 14 days." else "",
                style = MaterialTheme.typography.bodyMedium, color = p.secondary, textAlign = TextAlign.Center)
            if (!s.trialStarted) Button(onClick = { Core.pro.startTrial() }, Modifier.fillMaxWidth()) { Text("Try Free for 14 Days") }
            LicenseField()
            Text("Already have Triage Pro on your computer? Connect to it and this phone is Pro too.",
                style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.Center)
        }
    }
}

/** Settings › License and the locked card: paste a key (checked here, offline). */
@Composable
fun LicenseField(modifier: Modifier = Modifier) {
    val p = Triage.palette
    var key by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    val note by Core.pro.note.collectAsState()
    val clip = LocalClipboardManager.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        // the iPhone's line; the email's Unlock Triage link opens this app too (triage://license, /activate)
        Text("Have a key? Tap Unlock Triage in your receipt email, or paste it here.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        OutlinedTextField(
            value = key, onValueChange = { key = it; error = null },
            label = { Text("License key") }, placeholder = { Text("TRIAGE-XXXXXXXX-XXXXXXXX-…") },
            textStyle = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { error = Core.pro.enter(key) }),
            minLines = 2, maxLines = 4, modifier = Modifier.fillMaxWidth(),
        )
        error?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.warn) }
        note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        Box(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Button(onClick = { error = Core.pro.enter(key) }, enabled = key.isNotBlank(), modifier = Modifier.fillMaxWidth()) { Text("Enter Key") }
                OutlinedButton(onClick = { key = clip.getText()?.text ?: ""; error = Core.pro.enter(key) }, modifier = Modifier.fillMaxWidth()) { Text("Paste") }
            }
        }
    }
}
