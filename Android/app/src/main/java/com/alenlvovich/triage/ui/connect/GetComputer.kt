package com.alenlvovich.triage.ui.connect

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Share
import com.alenlvovich.triage.ui.skin.Icon
import androidx.compose.material3.MaterialTheme
import com.alenlvovich.triage.ui.skin.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay

// "Get Triage for your computer". A phone can't scan its own screen, so instead of a QR: the short address, big,
// plus Share, Copy and "Email me the link". https://triage.fyi/get/ sends a Mac to the .dmg and a PC to the
// Microsoft Store. In Settings always; on the connect screen while no computer has ever been paired.

object GetComputer {
    const val URL = "https://triage.fyi/get/?from=android"
    const val SHORT = "triage.fyi/get"
    private const val SUBJECT = "Triage for your computer"

    fun share(ctx: Context) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_SUBJECT, SUBJECT).putExtra(Intent.EXTRA_TEXT, URL)
        runCatching { ctx.startActivity(Intent.createChooser(send, "Send the link to your computer").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    /** No address: the mail app opens with the person's own account, and they send it to themselves. */
    fun email(ctx: Context) {
        val uri = Uri.parse("mailto:?subject=" + Uri.encode(SUBJECT) + "&body=" + Uri.encode("Open this on your Mac or PC: https://triage.fyi/get/"))
        runCatching { ctx.startActivity(Intent(Intent.ACTION_SENDTO, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            .onFailure { share(ctx) }
    }
}

/** The short address, big enough to read across a desk. */
@Composable
fun GetComputerAddress() {
    Text(GetComputer.SHORT, Modifier.semantics { contentDescription = "triage dot f y i slash get" },
        fontSize = 32.sp, fontWeight = FontWeight.Bold, color = Triage.palette.accent, maxLines = 1)
}

@Composable
fun GetComputerActions() {
    val ctx = LocalContext.current
    val clip = LocalClipboardManager.current
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) { if (copied) { delay(2000); copied = false } }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedButton(onClick = { GetComputer.share(ctx) }, Modifier.fillMaxWidth()) { Icon(Icons.Filled.Share, null); Text("  Share Link") }
        OutlinedButton(onClick = { clip.setText(AnnotatedString(GetComputer.URL)); copied = true }, Modifier.fillMaxWidth()) {
            Icon(if (copied) Icons.Filled.Check else Icons.Filled.ContentCopy, null); Text(if (copied) "  Copied" else "  Copy Link")
        }
        OutlinedButton(onClick = { GetComputer.email(ctx) }, Modifier.fillMaxWidth()) { Icon(Icons.Filled.Email, null); Text("  Email Me the Link") }
    }
}

/** The connect screen's card, while this phone has never paired a computer. */
@Composable
fun GetComputerCard(modifier: Modifier = Modifier) {
    val p = Triage.palette
    TriageCard(modifier, padding = 16) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("No Triage on your computer yet?", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
            Text("On your Mac or PC, go to", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            GetComputerAddress()
            Text("or send yourself the link:", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            GetComputerActions()
        }
    }
}
