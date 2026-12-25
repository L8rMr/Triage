package com.alenlvovich.triage.feature.files

import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.MainButton
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.RemoveCircle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Clip
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.SpaceTarget
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull

// MARK: Free Up Space: the same suggestions as the computer, with the files behind each one

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SpaceScreen(nav: NavHostController) {
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val macName by Core.repo.macName.collectAsState("")
    val mode by Core.repo.mode.collectAsState("")
    val canEdit = mode == "full"
    val w = Core.repo.words
    var targets by remember { mutableStateOf<List<SpaceTarget>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var open by remember { mutableStateOf(setOf<String>()) }
    var picks by remember { mutableStateOf(setOf<String>()) }
    var confirm by remember { mutableStateOf(false) }
    var moved by remember { mutableStateOf<Double?>(null) }
    var askEmpty by remember { mutableStateOf(false) }
    var undo by remember { mutableStateOf<com.alenlvovich.triage.ui.components.UndoOffer.Offer?>(null) }
    // the ones that come back on their own first; your own files after, unticked
    val cleanable = SpaceLogic.cleanable(targets).sortedByDescending { it.safe }
    val pickedBytes = SpaceLogic.pickedBytes(targets, picks)
    // a PC deletes caches outright (apps make them again) and puts your own files in the Recycle Bin; a Mac puts it all in the Trash
    val own = SpaceLogic.pickedBytes(targets.filter { !it.safe }, picks)
    val how = if (!w.pc) "It stays in the ${w.trash} until you empty it."
        else if (own <= 0) "Deleted right away. Apps make these again when they need them."
        else "Your own files go to the ${w.trash}. The rest is deleted, and apps make it again."
    val verb = if (w.pc) "Clear ${Fmt.bytes(pickedBytes)}" else "Move ${Fmt.bytes(pickedBytes)} to the ${w.trash}"

    suspend fun load() {
        loading = true
        try {
            targets = Core.repo.fetch<List<SpaceTarget>>("space", field = "targets")
            if (picks.isEmpty()) picks = SpaceLogic.initialPicks(targets)   // safe ones start picked
        } catch (e: Exception) { c.fail(e) }
        loading = false
    }

    fun clean() = scope.launch {
        try {
            val d = Core.repo.call("clean", args("paths" to picks.toList()))
            val size = (d["freed"] as? JsonPrimitive)?.doubleOrNull ?: 0.0
            // a PC says how much is only in its Recycle Bin (an older one doesn't: your own files, then)
            val binned = if (!w.pc) size else (d["binned"] as? JsonPrimitive)?.doubleOrNull ?: minOf(size, own)
            picks = emptySet()
            // it isn't free until the Trash is emptied, so say that, and offer it. (A PC deletes caches outright: those are free now.)
            if (binned > 1) {
                undo = (d["undo"] as? JsonPrimitive)?.content?.let { com.alenlvovich.triage.ui.components.UndoOffer.Offer(it, "", macName) }
                moved = binned
            } else c.say("${Fmt.bytes(size)} freed on $macName")
            load()
        } catch (e: Exception) { c.fail(e) }
    }

    fun empty() = scope.launch {
        try {
            Core.repo.call("emptyTrash", args("confirm" to "EMPTY"))
            com.alenlvovich.triage.ui.components.UndoOffer.offer.value = null
            c.say("${w.trash} emptied"); load()
        } catch (e: Exception) { c.fail(e) }
    }

    LaunchedEffect(Unit) { load() }

    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            TitleBar("Free Up Space")
            PullToRefreshBox(isRefreshing = false, onRefresh = { scope.launch { load() } }, modifier = Modifier.weight(1f)) {
                LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (loading) item {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(8.dp)) {
                            CircularProgressIndicator(Modifier.size(20.dp), color = p.accent, strokeWidth = 2.dp)
                            Text("Measuring $macName…", color = p.secondary)
                        }
                    }
                    if (cleanable.any { it.safe }) item(key = "sum") {
                        Column(Modifier.padding(start = 4.dp, bottom = 4.dp)) {
                            Text(Fmt.bytes(cleanable.filter { it.safe }.sumOf { it.size }), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, color = p.text)
                            Text("you can safely remove on $macName", style = MaterialTheme.typography.bodyLarge, color = p.secondary)
                        }
                    }
                    if (!loading && cleanable.isEmpty()) item { Text("Nothing worth clearing right now.", Modifier.padding(8.dp), color = p.secondary) }
                    items(cleanable, key = { it.id }) { t ->
                        if (t.id == cleanable.firstOrNull { !it.safe }?.id) SectionLabel("Check these first", Modifier.padding(start = 4.dp, top = 8.dp, bottom = 10.dp))
                        val expanded = t.id in open
                        val tick = SpaceLogic.tick(t, picks)
                        Column(Modifier.fillMaxWidth().themedCard()) {
                            Row(Modifier.fillMaxWidth().clickable { open = if (expanded) open - t.id else open + t.id }.padding(start = 4.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
                                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                IconButton(onClick = { picks = SpaceLogic.toggleAll(t, picks) }) {
                                    Icon(when (tick) { SpaceLogic.Tick.None -> Icons.Filled.RadioButtonUnchecked; SpaceLogic.Tick.All -> Icons.Filled.CheckCircle; SpaceLogic.Tick.Some -> Icons.Filled.RemoveCircle },
                                        if (tick == SpaceLogic.Tick.None) "Pick all" else "Unpick all", tint = if (tick == SpaceLogic.Tick.None) p.secondary else p.accent)
                                }
                                                                Column(Modifier.weight(1f)) {
                                    Text(SpaceLogic.title(t), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                                    Text(SpaceLogic.detail(t), style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                }
                                Text(Fmt.bytes(t.size), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                                Icon(if (expanded) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, null, tint = p.secondary)
                            }
                            AnimatedVisibility(expanded) {
                                Column {
                                    for (part in t.parts) {
                                        val on = part.path in picks
                                        HorizontalDivider(color = p.stroke.copy(alpha = 0.5f))
                                        Row(Modifier.fillMaxWidth().clickable { picks = SpaceLogic.toggle(part.path, picks) }.padding(horizontal = 16.dp, vertical = 11.dp),
                                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                            Icon(if (on) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked, null, tint = if (on) p.accent else p.secondary)
                                            Text(part.name, Modifier.weight(1f), color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                            Text(Fmt.bytes(part.size), style = MaterialTheme.typography.labelSmall, color = p.secondary)
                                        }
                                    }
                                    if (t.count > t.parts.size) Text("+ ${t.count - t.parts.size} smaller items", Modifier.padding(16.dp),
                                        style = MaterialTheme.typography.bodySmall, color = p.secondary)
                                }
                            }
                        }
                    }
                    targets.firstOrNull { it.id == "trash" && it.size > 0 }?.let { trash ->
                        item {
                            Column {
                                Row(Modifier.fillMaxWidth().themedCard().padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    Icon(Icons.Filled.Delete, null, tint = p.accent)
                                    Text("In the ${w.trash}", Modifier.weight(1f), color = p.text)
                                    Text(Fmt.bytes(trash.size), color = p.secondary)
                                }
                                if (canEdit) TextButton(onClick = { askEmpty = true }) { Text("Empty ${w.trash}…", color = p.warn) }
                                Text("This space comes back when the ${w.trash} is emptied.", Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                                    style = MaterialTheme.typography.bodySmall, color = p.secondary)
                            }
                        }
                    }
                }
            }
            if (canEdit && picks.isNotEmpty()) {
                Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    MainButton(verb) { confirm = true }
                    Text(how, Modifier.padding(top = 6.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                }
            }
        }
        ChromeOverlay(c, bottomPad = 80)
    }
    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false },
        title = { Text(if (w.pc) "Clear ${picks.size} items (${Fmt.bytes(pickedBytes)}) on $macName?" else SpaceLogic.confirmTitle(picks.size, pickedBytes, w.trash, macName)) },
        text = { Text(if (w.pc) how else Core.links.onScreen.putBack) },
        confirmButton = { TextButton(onClick = { confirm = false; clean() }) { Text(if (w.pc) "Clear" else "Move to ${w.trash}", color = p.warn) } },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text("Cancel") } },
    )
    moved?.let { size ->
        ModalBottomSheet(onDismissRequest = { moved = null }, containerColor = p.bg) {
            Column(Modifier.fillMaxWidth().padding(24.dp).navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(Icons.Outlined.Delete, null, Modifier.size(44.dp), tint = p.accent)
                Text("${Fmt.bytes(size)} is in the ${w.trash}", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = p.text, textAlign = TextAlign.Center)
                Text("Empty the ${w.trash} to get the space back.", Modifier.padding(bottom = 16.dp), color = p.secondary, textAlign = TextAlign.Center)
                MainButton("Empty ${w.trash}…", kind = ButtonKind.Danger) { moved = null; askEmpty = true }
                MainButton("Not Now", kind = ButtonKind.Soft) { moved = null }
                undo?.let { u -> TextButton(onClick = { moved = null; com.alenlvovich.triage.ui.components.UndoOffer.undoSoon(u) }) { Text("Undo", color = p.accent, fontWeight = FontWeight.SemiBold) } }
            }
        }
    }
    if (askEmpty) AlertDialog(
        onDismissRequest = { askEmpty = false },
        title = { Text("Empty the ${w.trash} on $macName?") },
        text = { Text("Everything in it is deleted for good, including things you put there before. This can't be undone.") },
        confirmButton = { TextButton(onClick = { askEmpty = false; empty() }) { Text("Empty ${w.trash}", color = p.warn) } },
        dismissButton = { TextButton(onClick = { askEmpty = false }) { Text("Cancel") } },
    )
}

// MARK: Clipboard: the computer's history, both directions

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ClipsScreen(nav: NavHostController) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val macName by Core.repo.macName.collectAsState("")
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
                item { SectionLabel("$macName's clipboard history", Modifier.padding(start = 4.dp, top = 8.dp)) }
                item {
                    Column(Modifier.fillMaxWidth().themedCard()) {
                        if (clips.isEmpty()) Text(if (canEdit) "Nothing copied yet." else "This phone can only look, and copied text can hold secrets, so it isn't shown. Turn on Full control in Triage › ${Core.repo.words.phonePage} on the ${Core.repo.words.mac}.", Modifier.padding(16.dp), color = p.secondary)
                        clips.forEachIndexed { i, clip ->
                            if (i > 0) HorizontalDivider(color = p.stroke.copy(alpha = 0.5f))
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
