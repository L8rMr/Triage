package com.alenlvovich.triage.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.pro.Buy
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.OutlinedTextField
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

/**
 * The locked card, laid out like the iPhone's ProLocked: the feature, the price, Buy, the trial, and Pro through a
 * computer. A sideloaded APK sells Pro through the website's checkout; a Play build has no prices or buying (Play
 * policy) and takes a key instead.
 */
@Composable
fun ProLocked(feature: String, modifier: Modifier = Modifier) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val s by Core.pro.state.collectAsState()
    val selling = Buy.enabled
    TriageCard(modifier.readable(), padding = 20) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(Icons.Filled.Lock, null, tint = p.secondary)
            Text(feature, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            Text((if (selling) "Part of the full version. \$5 once, for 3 computers and every phone." else "Part of the full version.") +
                (s.refusedBy?.let { " The free trial on ${com.alenlvovich.triage.core.link.Computers.pretty(it)} has ended." } ?: if (!s.trialStarted) " Try it free for 14 days." else ""),
                style = MaterialTheme.typography.bodyMedium, color = p.secondary, textAlign = TextAlign.Center)
            WhatYouGet()
            if (selling) {
                MainButton(Buy.Plan.Pro.label) { Buy.open(ctx, Buy.Plan.Pro) }
            }
            if (!s.trialStarted && (s.refusedBy == null || feature == "A second computer")) MainButton("Try Free for 14 Days", kind = ButtonKind.Soft) { Core.pro.startTrial(); Core.pro.asking.value = null }
            if (selling) Text("After you buy, tap Unlock Triage in the receipt email on this phone.",
                style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.Center)
            else LicenseField()
            Text("Already have the full version on your computer? Connect to it, and this phone gets it too.",
                style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.Center)
        }
    }
}

/** What the money buys, said as things you do. */
@Composable
fun WhatYouGet() {
    val p = Triage.palette
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("The full version adds", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
        for (t in listOf("See and use its screen from here", "Open, send, and clean up its files", "Quit apps, change the volume, and every other tool", "Answer your AI's questions", "More than one computer"))
            androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Filled.Check, null, Modifier.padding(top = 1.dp).size(20.dp), tint = p.accent)
                Text(t, style = MaterialTheme.typography.bodyLarge, color = p.text)
            }
        Text("Seeing how it's doing, and the widget, stay free.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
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
