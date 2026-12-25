package com.alenlvovich.triage.feature.files

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.outlined.Delete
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
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Computers
import com.alenlvovich.triage.core.link.Words
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.SpaceTarget
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.UndoOffer
import com.alenlvovich.triage.ui.nav.Pinned
import com.alenlvovich.triage.ui.skin.AlertDialog
import com.alenlvovich.triage.ui.skin.HorizontalDivider
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.ModalBottomSheet
import com.alenlvovich.triage.ui.skin.SheetTitle
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.TriCheckbox
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull

// Free Up Space: the same suggestions as the computer, with the files behind each one

/** One suggestion: ticked, partly ticked, or not, and whether its files are showing. */
class SpaceGroup(val target: SpaceTarget, val tick: SpaceLogic.Tick, val open: Boolean) {
    val id get() = target.id
    val title get() = SpaceLogic.title(target)
    val detail get() = SpaceLogic.detail(target)
    val size get() = target.size
    val state get() = when (tick) { SpaceLogic.Tick.None -> ToggleableState.Off; SpaceLogic.Tick.All -> ToggleableState.On; SpaceLogic.Tick.Some -> ToggleableState.Indeterminate }
}

/** Free Up Space for whichever skin arranges it. */
class SpaceState(
    val name: String, val words: Words, val loading: Boolean,
    /** Biggest first; the Trash is on its own, below. */
    val groups: List<SpaceGroup>,
    val picks: Set<String>, val picked: Double, val total: Double,
    /** What's in the Trash now, or null when it's empty. */
    val trash: Double?,
    val canEdit: Boolean,
    val tick: (SpaceGroup) -> Unit, val tickPart: (String) -> Unit, val unfold: (SpaceGroup) -> Unit,
    /** Asks first. */
    val clear: () -> Unit, val emptyTrash: () -> Unit, val refresh: () -> Unit,
) {
    /** "You could get 23.5 GB back." */
    val headline get() = if (groups.isEmpty()) (if (loading) "Measuring $name…" else "Nothing worth clearing right now.") else "You could get ${Fmt.bytes(total)} back."
    val line get() = if (groups.isEmpty()) null else "Triage ticked what's safe. The rest is your call."
    val button get() = "Free Up ${Fmt.bytes(picked)}"
    val ready get() = canEdit && picked > 0
}

@Composable
fun SpaceScreen(nav: NavHostController) {
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val macName by Core.repo.macName.collectAsState("")
    val nicks by Core.links.computers.nicks.collectAsState()
    val name = nicks[macName] ?: Computers.pretty(macName)
    val mode by Core.repo.mode.collectAsState("")
    val link by Core.repo.link.collectAsState()
    val ops by link.ops.collectAsState()
    val w = Core.repo.words
    var targets by remember { mutableStateOf<List<SpaceTarget>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var open by remember { mutableStateOf(setOf<String>()) }
    var picks by remember { mutableStateOf(setOf<String>()) }
    var confirm by remember { mutableStateOf(false) }
    var moved by remember { mutableStateOf<Double?>(null) }
    var askEmpty by remember { mutableStateOf(false) }
    var undo by remember { mutableStateOf<UndoOffer.Offer?>(null) }
    val groups = SpaceLogic.cleanable(targets).sortedByDescending { it.size }.map { SpaceGroup(it, SpaceLogic.tick(it, picks), it.id in open) }
    val picked = SpaceLogic.pickedBytes(targets, picks)
    // a PC deletes caches outright (apps make them again) and puts your own files in the Recycle Bin; a Mac puts it all in the Trash
    val own = SpaceLogic.pickedBytes(targets.filter { !it.safe }, picks)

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
                undo = (d["undo"] as? JsonPrimitive)?.content?.let { UndoOffer.Offer(it, "", macName) }
                moved = binned
            } else c.say("${Fmt.bytes(size)} freed on $name")
            load()
        } catch (e: Exception) { c.fail(e) }
    }

    fun empty() = scope.launch {
        try {
            Core.repo.call("emptyTrash", args("confirm" to "EMPTY"))
            UndoOffer.offer.value = null
            c.say("${w.trash} emptied"); load()
        } catch (e: Exception) { c.fail(e) }
    }

    LaunchedEffect(Unit) { load() }
    HelpBar("Free Up Space", "What can go from $name, and how much you'd get back. Nothing is removed until you say so. Tap a line to see the files behind it.")

    ThemeBackdrop {
        LocalSkin.current.Space(SpaceState(name, w, loading, groups, picks, picked, groups.sumOf { it.size }, targets.firstOrNull { it.id == "trash" && it.size > 0 }?.size, mode == "full",
            { picks = SpaceLogic.toggleAll(it.target, picks) }, { picks = SpaceLogic.toggle(it, picks) }, { open = if (it.id in open) open - it.id else open + it.id },
            { confirm = true }, { askEmpty = true }, { scope.launch { load() } }))
        ChromeOverlay(c, bottomPad = 80)
    }
    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false },
        title = { Text("Free up ${Fmt.bytes(picked)}?") },
        text = { Text(SpaceLogic.question(groups.count { it.tick != SpaceLogic.Tick.None }, own, w.pc, w.trash, "undoRun" in ops)) },
        confirmButton = { TextButton(onClick = { confirm = false; clean() }) { Text("Free Up ${Fmt.bytes(picked)}") } },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text("Cancel") } },
    )
    moved?.let { size ->
        ModalBottomSheet(onDismissRequest = { moved = null }) {
            Column(Modifier.fillMaxWidth().padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(Icons.Outlined.Delete, null, Modifier.size(44.dp), tint = p.accent)
                SheetTitle("${Fmt.bytes(size)} is in the ${w.trash}")
                Text("The space comes back when the ${w.trash} is emptied.", Modifier.padding(bottom = 16.dp), color = p.secondary, textAlign = TextAlign.Center)
                undo?.let { u -> MainButton("Undo", kind = ButtonKind.Soft) { moved = null; UndoOffer.undoSoon(u) } }
                MainButton("Empty ${w.trash}…", kind = ButtonKind.Danger) { moved = null; askEmpty = true }
                TextButton(onClick = { moved = null }) { Text("Not Now") }
            }
        }
    }
    if (askEmpty) AlertDialog(
        onDismissRequest = { askEmpty = false },
        title = { Text("Empty the ${w.trash} on $name?") },
        text = { Text("Everything in it is gone for good, including things you put there before. You can't undo this.") },
        confirmButton = { TextButton(onClick = { askEmpty = false; empty() }, danger = true) { Text("Empty ${w.trash}") } },
        dismissButton = { TextButton(onClick = { askEmpty = false }) { Text("Cancel") } },
    )
}

/** Pull to look again, around whatever a skin's list is. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SpacePull(s: SpaceState, modifier: Modifier = Modifier, content: @Composable () -> Unit) = PullToRefreshBox(isRefreshing = false, onRefresh = s.refresh, modifier = modifier) { content() }

/** One suggestion and, unfolded, the files behind it. The box ticks all of it; the row shows what's inside. */
@Composable
fun SpaceGroupRow(s: SpaceState, g: SpaceGroup) {
    val p = Triage.palette
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).clickable(onClickLabel = if (g.open) "Hide its files" else "See its files") { s.unfold(g) }.padding(start = 6.dp, end = 14.dp, top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            TriCheckbox(g.state, { s.tick(g) }, Modifier.semantics { contentDescription = g.title })
            Column(Modifier.weight(1f)) {
                Text(g.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text(g.detail, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Text(Fmt.bytes(g.size), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = p.text)
            Icon(if (g.open) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, null, Modifier.size(18.dp), tint = p.hint)
        }
        AnimatedVisibility(g.open) {
            Column {
                for (part in g.target.parts) {
                    HorizontalDivider(Modifier.padding(start = 18.dp))
                    Row(Modifier.fillMaxWidth().toggleable(part.path in s.picks, role = Role.Checkbox) { s.tickPart(part.path) }.heightIn(min = 48.dp).padding(start = 6.dp, end = 18.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        TriCheckbox(ToggleableState(part.path in s.picks), null, Modifier.padding(horizontal = 12.dp))
                        Text(part.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(Fmt.bytes(part.size), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                    }
                }
                if (g.target.count > g.target.parts.size) Text("And ${g.target.count - g.target.parts.size} smaller items", Modifier.padding(horizontal = 18.dp, vertical = 12.dp),
                    style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
        }
    }
}

/** What's in the Trash already, and the way to empty it. Never ticked for you: it can't be undone. */
@Composable
fun SpaceTrashRow(s: SpaceState) {
    val p = Triage.palette; val size = s.trash ?: return
    Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(start = 18.dp, end = 8.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(Icons.Outlined.Delete, null, tint = p.secondary)
        Column(Modifier.weight(1f)) {
            Text("In the ${s.words.trash}: ${Fmt.bytes(size)}", style = MaterialTheme.typography.bodyLarge, color = p.text)
            Text("Emptying it can't be undone.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
        if (s.canEdit) TextButton(onClick = s.emptyTrash, danger = true) { Text("Empty…") }
    }
}

/** The foot of the page: the one button. */
@Composable
fun SpaceFoot(s: SpaceState, modifier: Modifier = Modifier) {
    if (!s.ready) return
    Pinned()
    Column(modifier.fillMaxWidth()) { MainButton(s.button, onClick = s.clear) }
}
