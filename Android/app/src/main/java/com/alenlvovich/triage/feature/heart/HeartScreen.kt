package com.alenlvovich.triage.feature.heart

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Layers
import androidx.compose.material.icons.outlined.Storage
import androidx.compose.material.icons.outlined.Thermostat
import androidx.compose.material.icons.outlined.Timeline
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.AlertDialog
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Bedside manner: the reading, the cause in plain words, what to do (diagnosis in HeartScreen.swift). */
/** What needs you, by the same rules as Home: this page never worries about something Home calls fine. */
fun needsYou(v: Vitals, f: com.alenlvovich.triage.core.models.Factor): Boolean = when (f.id) {
    "disk" -> HomeText.diskStress(v) > 0
    "battery" -> v.battery?.let { HomeText.batteryLow(it) } ?: (f.stress >= 0.75)
    else -> f.stress >= 0.75
}

fun diagnosis(v: Vitals): String? {
    val all = v.factors?.takeIf { it.isNotEmpty() } ?: return null
    val worst = all.filter { needsYou(v, it) }.maxByOrNull { it.stress } ?: return "Doing well. Nothing here needs you."
    return when (worst.id) {
        "cpu" -> worst.cause?.let { "$it is keeping the processor busy." } ?: "The processor is working hard."
        "mem" -> worst.cause?.let { "Memory is nearly full. $it is using the most." } ?: "Memory is nearly full."
        "disk" -> "Storage is ${100 - (v.diskFreeFraction * 100).toInt()}% full."
        "thermal" -> "It's running warm. Give it some air, or quit something heavy."
        "battery" -> "The battery is getting low. Time for the charger."
        else -> null
    }
}

/** "2h 5m left" etc. under the battery. */
fun batteryDetail(health: Double?, cycles: Int?, minutesLeft: Int?): String = listOfNotNull(
    health?.takeIf { it > 0 }?.let { "Health ${it.toInt()}%" },
    cycles?.takeIf { it > 0 }?.let { "$it cycles" },
    minutesLeft?.takeIf { it > 0 }?.let { "${it / 60}h ${it % 60}m left" },
).joinToString(" · ")

/**
 * Heart for whichever skin arranges it: one sentence, the live pulse, how it's been, and what's driving it. The
 * [vitals] are the last real ones when [offline].
 */
class HeartState(
    val name: String, val vitals: Vitals, val offline: Boolean, val heart: HeartNow,
    /** What's going on, in one sentence. */
    val sentence: String,
    /** The button that deals with it, when there is one. */
    val fix: ActionSpec?,
    /** Processor, memory, heat, disk, and battery; each opens what's behind it. */
    val levels: List<LevelSpec>,
    /** Every beat in the hand, and its switch. */
    val feel: Boolean, val setFeel: (Boolean) -> Unit,
    val awake: Boolean, val awakeBusy: Boolean, val setAwake: (Boolean) -> Unit,
    /** Health History, Temperatures and Fans. */
    val more: List<ActionSpec>,
) {
    /** The last minute or two of bpm, oldest first. */
    val history get() = vitals.bpmHistory.orEmpty()
    val battery get() = vitals.battery?.let { batteryDetail(it.health, it.cycles, null) }?.takeIf { it.isNotEmpty() }
    val busiest get() = vitals.top.orEmpty().take(5)
}

@Composable
fun HeartScreen(nav: NavHostController) {
    val p = Triage.palette
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val link by Core.repo.link.collectAsState()
    val v by link.vitals.collectAsState()
    val ops by link.ops.collectAsState()
    val phase by link.phase.collectAsState()
    val reconnecting by link.reconnecting.collectAsState()
    val name by link.macName.collectAsState()
    var haptics by remember { mutableStateOf(Core.prefs.bool("heart.haptics")) }
    var awakeBusy by remember { mutableStateOf(false) }
    var back by remember { mutableStateOf(false) }          // "Pulse is back." for a moment after the link returns
    var error by remember { mutableStateOf<Pair<String, String>?>(null) }
    // the link dropped (or is finding its way back): what's on screen is the last reading, not a live one
    val offline = reconnecting || phase != Phase.Ready

    com.alenlvovich.triage.feature.home.HelpBar("Heart", "One heart rate for the whole computer, made from its processor, memory, heat, disk, and battery. Under 100 is calm, 100 to 139 is busy, and 140 and up is working hard.")

    // back from no signal: one firm lub-dub, and the line says so for a moment
    var was by remember { mutableStateOf(offline) }
    LaunchedEffect(offline) {
        if (was && !offline) {
            HeartHaptics.beat(view, 90.0)
            back = true
            delay(3000)
            back = false
        }
        was = offline
    }
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }
    if (offline) LaunchedEffect(Unit) { while (true) { delay(1000); tick = System.currentTimeMillis() } }

    fun awake(on: Boolean) {
        awakeBusy = true
        scope.launch {
            try { Core.repo.call("keepAwake", com.alenlvovich.triage.core.link.args("on" to on)) }
            catch (e: Exception) {
                if (e is kotlinx.coroutines.CancellationException) throw e
                val m = e.message ?: ""
                if (!m.startsWith("Part of Triage Pro")) error = (if (on) "Couldn't keep $name awake" else "Couldn't let $name sleep again") to m
            }
            awakeBusy = false
        }
    }

    ThemeBackdrop {
        val vt = v
        if (vt == null) {
            // first load: the same flat trace a monitor shows before the leads are on
            Column(Modifier.fillMaxSize().padding(top = 60.dp, start = 16.dp, end = 16.dp), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                EcgView(60.0, p.accent, Modifier.fillMaxWidth().height(120.dp), flat = true)
                Text("Listening for a heartbeat…", style = MaterialTheme.typography.bodyLarge, color = p.secondary)
            }
        } else {
            val apps = { by: String -> com.alenlvovich.triage.feature.apps.AppsLaunch.sort = by; nav.navigate("apps") }
            val space = { nav.navigate(com.alenlvovich.triage.feature.files.FilesRoutes.SPACE) }
            fun tool(id: String) = nav.navigate("tool/$id")
            val levels = vt.factors.orEmpty().map { f ->
                val strain = if (needsYou(vt, f)) maxOf(f.stress, 0.6) else 0.0
                val who = f.cause?.takeIf { it.isNotEmpty() && f.stress > 0.25 }?.let { "$it is using the most" }
                when (f.id) {
                    "cpu" -> LevelSpec("processor", "Processor", f.reading, (vt.cpu / 100).coerceIn(0.0, 1.0), strain, null, who) { apps("cpu") }
                    "mem" -> LevelSpec("memory", "Memory", "${HomeText.memory(vt.memUsed, vt.memTotal)} used", vt.memFraction, strain, HomeText.MEMORY_MARK, who) { apps("mem") }
                    "disk" -> LevelSpec("storage", "Disk", "${Fmt.bytes(vt.diskFree)} free", 1 - vt.diskFreeFraction, strain, HomeText.DISK_MARK, null, space)
                    "battery" -> LevelSpec("battery", "Battery", f.reading, (vt.battery?.percent ?: (100 - f.stress * 100)) / 100, strain, HomeText.BATTERY_MARK, vt.battery?.let { if (it.charging) "Charging" else if (it.onAC) "Plugged in" else "Not plugged in" }) { apps("cpu") }
                    "thermal" -> LevelSpec("sensors", "Heat", f.reading, f.stress, strain, null, f.cause?.takeIf { f.stress > 0.45 }?.let { "$it is making most of it" }) { tool("sensors") }
                    else -> LevelSpec(f.id, f.label, f.reading, f.stress, strain, null, who)
                }
            }.let { l ->
                // an older computer leaves the battery out of its factors; it's still worth a line
                val b = vt.battery
                if (b == null || l.any { it.id == "battery" }) l
                else l + LevelSpec("battery", "Battery", "${b.percent.toInt()}%", b.percent / 100, HomeText.batteryStress(b), HomeText.BATTERY_MARK, if (b.charging) "Charging" else if (b.onAC) "Plugged in" else "Not plugged in") { apps("cpu") }
            }
            val fix = if (offline) null else when (vt.factors.orEmpty().filter { needsYou(vt, it) }.maxByOrNull { it.stress }?.id) {
                "disk" -> ActionSpec("space", "Free Up Space", IconSpec(Icons.Outlined.Storage, "space")) { space() }
                "cpu" -> ActionSpec("apps", "See in Apps", IconSpec(Icons.Outlined.Layers, "apps")) { apps("cpu") }
                "mem" -> ActionSpec("apps", "See in Apps", IconSpec(Icons.Outlined.Layers, "apps")) { apps("mem") }
                else -> null
            }
            val sentence = when {
                offline -> "Lost the signal from $name. Last reading ${HomeText.ago(tick / 1000.0 - vt.t)} ago."
                back -> "Pulse is back."
                else -> diagnosis(vt) ?: "Nothing is working hard."
            }
            LocalSkin.current.Heart(HeartState(name, vt, offline, HeartNow(vt.bpm, !offline), sentence, fix, levels, haptics, { haptics = it; Core.prefs.putBool("heart.haptics", it) },
                vt.keepAwake ?: false, awakeBusy || offline, ::awake,
                listOfNotNull(ActionSpec("history", "Health History", IconSpec(Icons.Outlined.Timeline, "history")) { tool("history") }.takeIf { "toolHistory" in ops || ops.isEmpty() },
                    ActionSpec("sensors", "Temperatures and Fans", IconSpec(Icons.Outlined.Thermostat, "sensors")) { tool("sensors") }.takeIf { "toolReport" in ops || ops.isEmpty() })))
        }
    }

    error?.let { (t, m) ->
        AlertDialog(onDismissRequest = { error = null }, confirmButton = { TextButton(onClick = { error = null }) { Text("OK") } },
            title = { Text(t) }, text = { Text(m) })
    }
}

/** The apps behind it, busiest first. */
@Composable
fun BusiestApps(s: HeartState) {
    val p = Triage.palette
    val stacked = LocalDensity.current.fontScale > 1.3f
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (a in s.busiest) {
            if (!stacked) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(Fmt.pct(a.cpu), style = MaterialTheme.typography.bodyMedium, color = p.text)
                    Text(Fmt.mem(a.memory), Modifier.widthIn(min = 72.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary,
                        textAlign = androidx.compose.ui.text.style.TextAlign.End)
                }
            } else {
                Column {
                    Text(a.name, style = MaterialTheme.typography.bodyLarge, color = p.text)
                    Text("${Fmt.pct(a.cpu)} · ${Fmt.mem(a.memory)}", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                }
            }
        }
    }
}
