package com.alenlvovich.triage.feature.apps

import com.alenlvovich.triage.ui.components.SwipeTint
import com.alenlvovich.triage.ui.components.SwipeRow
import com.alenlvovich.triage.ui.components.SwipeAction
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.alenlvovich.triage.feature.tools.LevelBar
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.AppInfo
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.tools.Confirm
import com.alenlvovich.triage.feature.tools.ToolChrome
import com.alenlvovich.triage.feature.tools.ToolList
import com.alenlvovich.triage.feature.tools.canEdit
import com.alenlvovich.triage.feature.tools.macName
import com.alenlvovich.triage.feature.tools.rememberToolState
import com.alenlvovich.triage.feature.tools.rows
import com.alenlvovich.triage.feature.tools.words
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Which order the app list opens in: Home's Memory tile asks for "mem", the others for "cpu". */
object AppsLaunch { var sort: String? = null }

/** How the app list orders itself (AppsScreen.swift). Rows keep their place while you look; re-ranked on pull or sort. */
object AppOrder {
    fun ranked(a: List<AppInfo>, sort: String): List<AppInfo> =
        if (sort == "cpu") a.sortedByDescending { it.cpu } else a.sortedByDescending { it.memory }

    /** Update numbers in place, drop apps that quit, add new ones at the bottom (ranked among themselves). */
    fun merge(old: List<AppInfo>, fresh: List<AppInfo>, sort: String, rerank: Boolean = false): List<AppInfo> {
        if (old.isEmpty() || rerank) return ranked(fresh, sort)
        val byId = LinkedHashMap<String, AppInfo>().apply { for (f in fresh) putIfAbsent(f.id, f) }
        val next = old.mapNotNull { byId[it.id] }
        val known = next.map { it.id }.toSet()
        return next + ranked(fresh.filter { it.id !in known }.distinctBy { it.id }, sort)
    }

    fun subtitle(a: AppInfo, os: String): String {
        if (a.system == true) return "$os itself"
        val n = a.processes ?: 1
        return "$n process" + if (n == 1) "" else "es"
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppsScreen(nav: NavHostController) {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words()
    val name = macName()
    val edit = canEdit()
    val scope = rememberCoroutineScope()
    val link by Core.repo.link.collectAsState()
    var apps by remember { mutableStateOf<List<AppInfo>>(emptyList()) }
    var sort by remember { mutableStateOf(AppsLaunch.sort?.also { AppsLaunch.sort = null } ?: "cpu") }
    var confirm by remember { mutableStateOf<Pair<AppInfo, Boolean>?>(null) }
    var inside by remember { mutableStateOf<AppInfo?>(null) }      // tapped: what this row is made of
    val vitals by Core.repo.vitals.collectAsState(null)

    TitleBar("Running Apps")

    suspend fun load(rerank: Boolean = false) {
        val fresh = runCatching { Core.repo.fetch<List<AppInfo>>("apps", field = "apps") }.getOrNull() ?: return
        apps = AppOrder.merge(apps, fresh, sort, rerank)
    }

    // live while this screen is up
    LaunchedEffect(link) { apps = emptyList(); while (true) { load(); delay(3000) } }

    fun quit(a: AppInfo, force: Boolean) = scope.launch {
        s.attempt {
            Core.repo.call("quitApp", args("id" to a.id, "force" to force))
            // the computer's list is a few seconds old, and an app may ask to save first
            var still = true
            for (i in 1..6) { delay(1000); load(); still = apps.any { it.id == a.id }; if (!still) break }
            s.flash(view, if (still) "${a.name} is still open. It may be asking you something on $name." else "${if (force) "Force quit" else "Quit"} ${a.name}", if (still) 4000 else 2000)
        }
    }

    ToolChrome(s) {
        ToolList(onRefresh = { load(rerank = true) }) {
            item(key = "sort") {
                SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(bottom = 14.dp)) {
                    listOf("cpu" to "Processor", "mem" to "Memory").forEachIndexed { i, (k, label) ->
                        SegmentedButton(selected = sort == k, onClick = { sort = k; apps = AppOrder.ranked(apps, k) },
                            shape = SegmentedButtonDefaults.itemShape(i, 2)) { Text(label) }
                    }
                }
            }
            apps.filter { it.system != true && it.name != "Triage" }.maxByOrNull { if (sort == "cpu") it.cpu else it.memory }?.let { a -> item(key = "most") { Culprit(a, sort, edit) { confirm = a to false } } }
            item(key = "summary") { Summary(sort, vitals, apps, w.os, edit) }
            rows(apps, key = { it.id }, headerKey = "apps",
                footer = if (!edit) "View only. Turn on Full control in Triage › ${w.phonePage} on your ${w.mac} to quit apps from here." else null) { a ->
                AppRow(a, sort != "cpu", w.os, edit && a.system != true, onOpen = { inside = a }, onQuit = { confirm = a to false }, onForce = { confirm = a to true })
            }
        }
    }

    inside?.let { a -> InsideSheet(a, w.os, edit, name, onQuit = { f -> confirm = a to f; inside = null }, onClose = { inside = null }) }

    confirm?.let { (a, force) ->
        Confirm(
            title = "${if (force) "Force quit" else "Quit"} ${a.name} on $name?",
            message = if (force) "Unsaved work in ${a.name} will be lost." else null,
            action = if (force) "Force Quit" else "Quit",
            onDismiss = { confirm = null },
        ) { quit(a, force) }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AppRow(a: AppInfo, mem: Boolean, os: String, actions: Boolean, onOpen: () -> Unit, onQuit: () -> Unit, onForce: () -> Unit) {
    val p = Triage.palette
    val haptic = LocalHapticFeedback.current
    var menu by remember { mutableStateOf(false) }
    // the iPhone's swipe from the right: Force Quit at the edge, Quit next to it (no full swipe); long-press too
    val swipes = if (actions) listOf(SwipeAction("Force Quit", SwipeTint.destructive) { onForce() }, SwipeAction("Quit", p.heat) { onQuit() }) else emptyList()
    SwipeRow(trailing = swipes, fullSwipe = false) { Box {
        Row(
            Modifier.fillMaxWidth()
                .combinedClickable(onClickLabel = "See what's inside", onClick = onOpen,
                    onLongClick = if (actions) ({ haptic.performHapticFeedback(HapticFeedbackType.LongPress); menu = true }) else null)
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(Modifier.size(36.dp).background(p.accent.copy(alpha = 0.14f), RoundedCornerShape(9.dp)), contentAlignment = Alignment.Center) {
                Text(a.name.take(1).uppercase(), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.accent)
            }
            Column(Modifier.weight(1f)) {
                Text(a.name, style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(AppOrder.subtitle(a, os), style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
            Column(horizontalAlignment = Alignment.End) {
                // the number you sorted by is the big one
                Text(if (mem) Fmt.mem(a.memory) else Fmt.pct(a.cpu), style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text(if (mem) Fmt.pct(a.cpu) else Fmt.mem(a.memory), style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
        }
        DropdownMenu(menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text("Quit ${a.name}") }, leadingIcon = { Icon(Icons.Filled.Cancel, null) }, onClick = { menu = false; onQuit() })
            DropdownMenuItem(text = { Text("Force Quit", color = p.warn) }, leadingIcon = { Icon(Icons.Filled.Bolt, null, tint = p.warn) }, onClick = { menu = false; onForce() })
        }
    } }
}


/**
 * What one row is made of: every process under it, biggest first, live every 3 seconds (Windows' own row is dozens of
 * them, and the total alone said nothing about which). With Full control, End or Force End one; never a process the
 * computer needs to keep running (it says so).
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
private fun InsideSheet(a: AppInfo, os: String, edit: Boolean, mac: String, onQuit: (Boolean) -> Unit, onClose: () -> Unit) {
    val p = Triage.palette
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    var procs by remember { mutableStateOf<List<com.alenlvovich.triage.core.models.ProcInfo>?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var ending by remember { mutableStateOf<Pair<com.alenlvovich.triage.core.models.ProcInfo, Boolean>?>(null) }
    LaunchedEffect(a.id) {
        while (true) {
            runCatching { Core.repo.fetch<List<com.alenlvovich.triage.core.models.ProcInfo>>("appProcesses", args("id" to a.id), field = "processes") }
                .onSuccess { procs = it; error = null }
                .onFailure { e -> error = if ("Unknown request" in (e.message ?: "")) "Update Triage on $mac to see what's inside each app." else e.message }
            delay(3000)
        }
    }
    androidx.compose.material3.ModalBottomSheet(onDismissRequest = onClose) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
            Text(a.name, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = p.text)
            Text("${procs?.size ?: a.processes ?: 0} processes · ${Fmt.mem(a.memory)} · ${Fmt.pct(a.cpu)}",
                style = MaterialTheme.typography.bodySmall, color = p.secondary)
            Spacer(Modifier.height(14.dp))
            if (edit && a.system != true) Row(Modifier.padding(bottom = 18.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                com.alenlvovich.triage.ui.components.MainButton("Quit", Modifier.weight(1f)) { onQuit(false) }
                com.alenlvovich.triage.ui.components.MainButton("Force Quit", Modifier.weight(1f), com.alenlvovich.triage.ui.components.ButtonKind.Soft) { onQuit(true) }
            }
            if (Core.links.onScreen.isDemo) return@Column
            if (edit && a.system != true) Text("What it's made of", Modifier.padding(bottom = 4.dp), style = MaterialTheme.typography.titleSmall, color = p.secondary)
            error?.let { Text(it, color = p.warn, style = MaterialTheme.typography.bodyMedium) }
            val list = procs
            if (list == null && error == null) Text("Looking inside…", color = p.secondary)
            if (list != null) androidx.compose.foundation.lazy.LazyColumn(Modifier.fillMaxWidth().heightIn(max = 520.dp)) {
                items(list.size, key = { list[it].pid }) { i ->
                    val pr = list[i]
                    var menu by remember { mutableStateOf(false) }
                    val canEnd = edit && pr.critical != true
                    Box {
                        Row(
                            Modifier.fillMaxWidth()
                                .combinedClickable(enabled = canEnd, onClick = { menu = true }, onLongClick = { menu = true })
                                .padding(vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(pr.title ?: pr.name, style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(if (pr.title != null && pr.title != pr.name) "${pr.name} · ${pr.pid}" else "Process ${pr.pid}",
                                    style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text(Fmt.mem(pr.memory), style = MaterialTheme.typography.bodyLarge, color = p.text)
                                Text(Fmt.pct(pr.cpu), style = MaterialTheme.typography.bodySmall, color = p.text)
                            }
                        }
                        DropdownMenu(menu, onDismissRequest = { menu = false }) {
                            DropdownMenuItem(text = { Text("End ${pr.title ?: pr.name}") }, leadingIcon = { Icon(Icons.Filled.Cancel, null) },
                                onClick = { menu = false; ending = pr to false })
                            DropdownMenuItem(text = { Text("Force End", color = p.warn) }, leadingIcon = { Icon(Icons.Filled.Bolt, null, tint = p.warn) },
                                onClick = { menu = false; ending = pr to true })
                        }
                    }
                }
            }
            if (!edit) Text("View only: turn on Full control on $mac to end processes from here.", style = MaterialTheme.typography.bodySmall, color = p.secondary,
                modifier = Modifier.padding(top = 8.dp))
        }
    }
    ending?.let { (pr, force) ->
        Confirm(
            title = "${if (force) "Force end" else "End"} ${pr.title ?: pr.name} on $mac?",
            message = "It's one part of ${a.name}. " + if (force) "Unsaved work in it will be lost." else "It's asked to close first.",
            action = if (force) "Force End" else "End",
            onDismiss = { ending = null },
        ) {
            scope.launch {
                runCatching { Core.repo.call("endProcess", args("pid" to pr.pid, "force" to force)) }
                    .onSuccess { procs = procs?.filter { it.pid != pr.pid }; view.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM) }
                    .onFailure { error = it.message }
            }
        }
    }
}


/** The answer first: which app, and the button. */
@Composable
private fun Culprit(a: AppInfo, sort: String, edit: Boolean, quit: () -> Unit) {
    val p = Triage.palette
    com.alenlvovich.triage.ui.components.TriageCard(Modifier.padding(bottom = 18.dp)) {
        Text("${a.name} is using the most", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
        Text(if (sort == "cpu") "${Fmt.pct(a.cpu)} of the processor and ${Fmt.mem(a.memory)} of memory." else "${Fmt.mem(a.memory)} of memory and ${Fmt.pct(a.cpu)} of the processor.",
            style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        if (edit) { Spacer(Modifier.height(14.dp)); com.alenlvovich.triage.ui.components.MainButton("Quit ${a.name}", onClick = quit) }
    }
}

/** Above the list: the whole computer, for the order you picked. Memory: used of total, how full, swap. Processor: how
 *  busy, how many apps and processes, and how much of it the top three take. */
@Composable
private fun Summary(sort: String, v: com.alenlvovich.triage.core.models.Vitals?, apps: List<AppInfo>, os: String, edit: Boolean) {
    val p = Triage.palette
    val procs = apps.sumOf { it.processes ?: 0 }
    Column(Modifier.fillMaxWidth().padding(bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (sort == "mem") {
            val f = v?.memFraction ?: 0.0
            Text(if (v != null) "${Fmt.mem(v.memUsed)} of ${Fmt.mem(v.memTotal)} in use" else "Memory",
                style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            LevelBar(f, stress = f)
            Text(buildString {
                append("${Fmt.pct(f * 100)} full")
                if (v != null) append(" · ${Fmt.mem((v.memTotal - v.memUsed).coerceAtLeast(0.0))} free")
                v?.swap?.takeIf { it > 0 }?.let { append(" · ${Fmt.mem(it)} swapped to disk") }
            }, style = MaterialTheme.typography.bodySmall, color = p.secondary)
        } else {
            val cpu = v?.cpu ?: 0.0
            Text(if (v != null) "Processor ${Fmt.pct(cpu)} busy" else "Processor",
                style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            LevelBar(minOf(cpu / 100, 1.0), stress = minOf(cpu / 100, 1.0))
            Text(buildString {
                append("${apps.size} apps")
                if (procs > 0) append(" · $procs processes")
            }, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Text(if (edit) "Tap an app to quit it or see what's inside. $os itself stays open." else "Tap an app to see what's inside it.", Modifier.padding(top = 10.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
    }
}
