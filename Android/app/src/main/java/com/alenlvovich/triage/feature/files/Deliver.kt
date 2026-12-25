package com.alenlvovich.triage.feature.files

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.SaveAlt
import androidx.compose.material.icons.filled.Share
import com.alenlvovich.triage.ui.skin.AlertDialog
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.OutlinedButton
import androidx.compose.material3.Text
import com.alenlvovich.triage.ui.skin.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

/** The system's "save as" dialog with a suggested name and type (CreateDocument, with the type chosen per file). */
class SaveAs : ActivityResultContract<Pair<String, String>, Uri?>() {
    override fun createIntent(context: Context, input: Pair<String, String>) =
        Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(input.second).putExtra(Intent.EXTRA_TITLE, input.first)
    override fun parseResult(resultCode: Int, intent: Intent?): Uri? = if (resultCode == Activity.RESULT_OK) intent?.data else null
}

/** Files that just arrived on the phone, waiting for the person to share them or save them somewhere. */
@Stable
class Deliver { var files by mutableStateOf<List<File>?>(null) }

/**
 * "Share or Save to phone": the iPhone's share sheet does both (Save to Files is one of its rows). Android splits them:
 * the share sheet for apps and Nearby Share, the system's save dialog for a folder on the phone or a cloud drive.
 */
@Composable
fun rememberDeliver(chrome: Chrome): Deliver {
    val d = remember { Deliver() }
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var waiting by remember { mutableStateOf<List<File>>(emptyList()) }
    val saveOne = rememberLauncherForActivityResult(SaveAs()) { u ->
        val f = waiting.firstOrNull() ?: return@rememberLauncherForActivityResult
        if (u == null) return@rememberLauncherForActivityResult
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { PhoneFiles.copyTo(ctx, f, u) } }
                .onSuccess { chrome.say("Saved ${f.name}") }.onFailure { chrome.fail(it) }
        }
    }
    val saveMany = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { tree ->
        if (tree == null) return@rememberLauncherForActivityResult
        val fs = waiting
        scope.launch {
            runCatching { withContext(Dispatchers.IO) { PhoneFiles.copyToTree(ctx, fs, tree) } }
                .onSuccess { n -> chrome.say("Saved $n file${if (n == 1) "" else "s"}") }.onFailure { chrome.fail(it) }
        }
    }
    d.files?.let { fs ->
        AlertDialog(
            onDismissRequest = { d.files = null },
            title = { Text(if (fs.size == 1) fs[0].name else "${fs.size} files") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { d.files = null; PhoneFiles.share(ctx, fs) }, Modifier.fillMaxWidth()) {
                        Icon(Icons.Filled.Share, null); Text("  Share…")
                    }
                    OutlinedButton(onClick = {
                        d.files = null; waiting = fs
                        if (fs.size == 1) saveOne.launch(fs[0].name to PhoneFiles.mime(fs[0].name)) else saveMany.launch(null)
                    }, Modifier.fillMaxWidth()) { Icon(Icons.Filled.SaveAlt, null); Text("  Save to this phone") }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { d.files = null }) { Text("Cancel") } },
        )
    }
    return d
}
