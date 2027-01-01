package com.alenlvovich.triage.feature.files

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Clip
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.skin.HorizontalDivider
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch

// MARK: Clipboard: the computer's history, both directions

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ClipsScreen(nav: NavHostController) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val macName = Core.links.computers.display(Core.repo.macName.collectAsState("").value)
    val mode by Core.repo.mode.collectAsState("")
    val canEdit = mode == "full"
    var clips by remember { mutableStateOf<List<Clip>>(emptyList()) }

    suspend fun load() { runCatching { Core.repo.fetch<List<Clip>>("clips", field = "clips") }.getOrNull()?.let { clips = it } }

    fun sendPhoneClipboard() {
        val s = PhoneClipboard.read(ctx)
        if (s.isNullOrEmpty()) { c.say("The phone clipboard is empty"); return }
        scope.launch {
            try { Core.repo.call("setClipboard", args("text" to s)); c.say("On $macName's clipboard"); load() } catch (e: Exception) { c.fail(e) }
        }
    }

    LaunchedEffect(Unit) { load() }
    // a copy on the computer shows up here as it happens
    LaunchedEffect(Unit) { Core.repo.eventsOf<com.alenlvovich.triage.core.link.LinkEvent.Clipboard>().collect { load() } }

    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            TitleBar("Clipboard")
            var refreshing by remember { mutableStateOf(false) }
            PullToRefreshBox(isRefreshing = refreshing, onRefresh = { scope.launch { refreshing = true; load(); refreshing = false } }, modifier = Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item {
                    Row(Modifier.fillMaxWidth().themedCard().clickable(enabled = canEdit) { sendPhoneClipboard() }.padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(Icons.Filled.PhoneAndroid, null, tint = if (canEdit) p.accent else p.stroke)
                        Text("Send phone clipboard to $macName", color = if (canEdit) p.accent else p.secondary)
                    }
                }
                item { SectionLabel("$macName's clipboard history", Modifier.padding(top = 8.dp)) }
                item {
                    Column(Modifier.fillMaxWidth().themedCard()) {
                        if (clips.isEmpty()) Text(if (canEdit) "Nothing copied yet." else "This phone can only look, and copied text can hold secrets, so it isn't shown. Turn on Full control in Triage › ${Core.repo.words.phonePage} on the ${Core.repo.words.mac}.", Modifier.padding(16.dp), color = p.secondary)
                        clips.forEachIndexed { i, clip ->
                            if (i > 0) HorizontalDivider()
                            Column(Modifier.fillMaxWidth().clickable {
                                PhoneClipboard.copyLocal(ctx, clip.text)
                                c.say("Copied to phone")
                            }.padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(clip.text, color = p.text, maxLines = 3, overflow = TextOverflow.Ellipsis)
                                Text(clipLine(clip.source, Fmt.date(clip.date)), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                            }
                        }
                    }
                }
            }
            }
        }
        ChromeOverlay(c)
    }
}
