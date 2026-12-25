package com.alenlvovich.triage.ui.connect

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch

/**
 * Pair from anywhere (the iPhone does this through iCloud): a computer with Reach from anywhere on shows a code and QR
 * for 10 minutes (Settings › iPhone › Pair from anywhere). Typing or scanning it here pairs over the internet.
 */
@Composable
fun PairAnywhere(link: MacLink) {
    if (!Core.relay.enabled) return
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    var code by remember { mutableStateOf("") }
    var why by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var scanning by remember { mutableStateOf(false) }
    fun go(text: String) {
        if (text.isBlank() || busy) return
        busy = true; why = null
        scope.launch { why = link.pairAnywhere(text); busy = false }
    }
    TextButton(onClick = { open = !open }) { Text("Away from your computer? Pair with its code", color = p.secondary) }
    AnimatedVisibility(open) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(code, { code = it.uppercase(); why = null }, Modifier.weight(1f), singleLine = true, placeholder = { Text("ABCD-EFGH-JKLM-NPQR") },
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
                    keyboardActions = KeyboardActions(onDone = { go(code) }))
                IconButton(onClick = { scanning = true }) { Icon(Icons.Filled.QrCodeScanner, "Scan the code") }
                Button(onClick = { go(code) }, enabled = code.isNotBlank() && !busy) { Text(if (busy) "Pairing…" else "Pair") }
            }
            why?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = p.heat) }
            Text("On the computer, turn on Reach from anywhere, then choose Pair from anywhere in Triage › Settings › iPhone, or Phone on a PC. " +
                "It shows a code for 10 minutes. The code and the computer's address travel sealed: only this phone can open them.",
                style = MaterialTheme.typography.labelSmall, color = p.secondary)
        }
    }
    if (scanning) PairScanner(onFound = { scanning = false; code = it; go(it) }, onCancel = { scanning = false })
}
