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
import com.alenlvovich.triage.ui.components.vitalColor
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

    TitleBar("Apps")

    suspend fun load(rerank: Boolean = false) {
        val fresh = runCatching { Core.repo.fetch<List<AppInfo>>("apps", field = "apps") }.getOrNull() ?: return
        apps = AppOrder.merge(apps, fresh, sort, rerank)
    }

    // live while this screen is up
    LaunchedEffect(link) { apps = emptyList(); while (true) { load(); delay(3000) } }

    fun quit(a: AppInfo, force: Boolean) = scope.launch {
        s.attempt {
            Core.repo.call("quitApp", args("id" to a.id, "force" to force))
            launch { load() }
            s.flash(view, "${if (force) "Force quit" else "Quit"} ${a.name}")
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
            item(key = "summary") { Summary(sort, vitals, apps, w.mac) }
            rows(apps, key = { it.id }, headerKey = "apps",
                footer = if (!edit) "View only. Turn on Full control in Triage › Settings › iPhone on your ${w.mac} to quit apps from here." else null) { a ->
                AppRow(a, w.os, edit && a.system != true, onOpen = { inside = a }, onQuit = { confirm = a to false }, onForce = { confirm = a to true })
            }
        }
    }

    inside?.let { a -> InsideSheet(a, w.os, edit, name, onClose = { inside = null }) }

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
private fun AppRow(a: AppInfo, os: String, actions: Boolean, onOpen: () -> Unit, onQuit: () -> Unit, onForce: () -> Unit) {
    val p = Triage.palette
    val haptic = LocalHapticFeedback.current
    var menu by remember { mutableStateOf(false) }
    val c = vitalColor(minOf(a.cpu / 100, 1.0))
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
            Box(Modifier.size(36.dp).background(c.copy(alpha = 0.18f), RoundedCornerShape(9.dp)), contentAlignment = Alignment.Center) {
                Text(a.name.take(1).uppercase(), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = c)
            }
            Column(Modifier.weight(1f)) {
                Text(a.name, style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(AppOrder.subtitle(a, os), style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(Fmt.pct(a.cpu), style = MaterialTheme.typography.bodyLarge, color = c)
                Text(Fmt.bytes(a.memory), style = MaterialTheme.typography.bodySmall, color = p.secondary)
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
private fun InsideSheet(a: AppInfo, os: String, edit: Boolean, mac: String, onClose: () -> Unit) {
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
            Text("${procs?.size ?: a.processes ?: 0} processes · ${Fmt.bytes(a.memory)} · ${Fmt.pct(a.cpu)}",
                style = MaterialTheme.typography.bodySmall, color = p.secondary)
            Spacer(Modifier.height(12.dp))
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
                                Text(Fmt.bytes(pr.memory), style = MaterialTheme.typography.bodyLarge, color = p.text)
                                Text(Fmt.pct(pr.cpu), style = MaterialTheme.typography.bodySmall, color = vitalColor(minOf(pr.cpu / 100, 1.0)))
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


/** Above the list: the whole computer, for the order you picked. Memory: used of total, how full, swap. Processor: how
 *  busy, how many apps and processes, and how much of it the top three take. */
@Composable
private fun Summary(sort: String, v: com.alenlvovich.triage.core.models.Vitals?, apps: List<AppInfo>, mac: String) {
    val p = Triage.palette
    val procs = apps.sumOf { it.processes ?: 0 }
    Column(Modifier.fillMaxWidth().padding(bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (sort == "mem") {
            val f = v?.memFraction ?: 0.0
            Text(if (v != null) "${Fmt.bytes(v.memUsed)} of ${Fmt.bytes(v.memTotal)} in use" else "Memory",
                style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            LevelBar(f, stress = f)
            Text(buildString {
                append("${Fmt.pct(f * 100)} full")
                if (v != null) append(" · ${Fmt.bytes((v.memTotal - v.memUsed).coerceAtLeast(0.0))} free")
                v?.swap?.takeIf { it > 0 }?.let { append(" · ${Fmt.bytes(it)} swapped to disk") }
            }, style = MaterialTheme.typography.bodySmall, color = p.secondary)
        } else {
            val cpu = v?.cpu ?: 0.0
            Text(if (v != null) "Processor ${Fmt.pct(cpu)} busy" else "Processor",
                style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            LevelBar(minOf(cpu / 100, 1.0), stress = minOf(cpu / 100, 1.0))
            val top = apps.sortedByDescending { it.cpu }.take(3)
            Text(buildString {
                append("${apps.size} apps")
                if (procs > 0) append(" · $procs processes")
                if (top.isNotEmpty() && top.sumOf { it.cpu } > 0) append(" · busiest: " + top.joinToString(", ") { "${it.name} ${Fmt.pct(it.cpu)}" })
            }, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Text("Tap an app to see what's inside it.", style = MaterialTheme.typography.labelSmall, color = p.secondary)
    }
}
