package com.alenlvovich.triage.feature.heart

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BatteryChargingFull
import androidx.compose.material.icons.filled.BatteryAlert
import androidx.compose.material.icons.filled.BatteryStd
import androidx.compose.material.icons.filled.SettingsInputAntenna
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.outlined.TouchApp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.tools.LevelBar
import com.alenlvovich.triage.feature.tools.hero
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.vitalColor
import com.alenlvovich.triage.ui.nav.TitleBar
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

@Composable
fun HeartScreen(nav: NavHostController) {
    val p = Triage.palette
    val view = LocalView.current
    val link by Core.repo.link.collectAsState()
    val v by link.vitals.collectAsState()
    val phase by link.phase.collectAsState()
    val reconnecting by link.reconnecting.collectAsState()
    val name by link.macName.collectAsState()
    var haptics by remember { mutableStateOf(Core.prefs.bool("heart.haptics")) }
    var back by remember { mutableStateOf(false) }          // "Pulse is back." for a moment after the link returns
    var error by remember { mutableStateOf<Pair<String, String>?>(null) }
    // the link dropped (or is finding its way back): what's on screen is the last reading, not a live one
    val offline = reconnecting || phase != Phase.Ready

    TitleBar("Heart Monitor") {
        TextButton(onClick = { haptics = !haptics; Core.prefs.putBool("heart.haptics", haptics) }, Modifier.semantics { selected = haptics }) {
            Icon(if (haptics) Icons.Filled.TouchApp else Icons.Outlined.TouchApp, null, Modifier.size(18.dp), tint = p.accent)
            Spacer(Modifier.size(6.dp))
            Text(if (haptics) "Pulse on" else "Feel pulse", color = p.accent)
        }
    }

    // back from LEADS OFF: one firm lub-dub, and the line says so for a moment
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
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val wide = maxWidth > 720.dp
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    // open foldable / tablet: monitor and vitals side by side. Closed: stacked.
                    if (wide) {
                        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                                Monitor(vt, offline, haptics, back, name, { nav.navigate(it) }) { t, m -> error = t to m }; BatteryCard(vt)
                            }
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) { Factors(vt); TopApps(vt) }
                        }
                    } else {
                        Monitor(vt, offline, haptics, back, name, { nav.navigate(it) }) { t, m -> error = t to m }
                        Factors(vt); BatteryCard(vt); TopApps(vt)
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }

    error?.let { (t, m) ->
        AlertDialog(onDismissRequest = { error = null }, confirmButton = { TextButton(onClick = { error = null }) { Text("OK") } },
            title = { Text(t) }, text = { Text(m) })
    }
}

@Composable
private fun Monitor(v: Vitals, offline: Boolean, haptics: Boolean, back: Boolean, name: String, go: (String) -> Unit, onError: (String, String) -> Unit) {
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var awakeBusy by remember { mutableStateOf(false) }
    val c = if (offline) p.heat else pulseColor(v.bpm)
    val glow = p.glow && !offline
    val big = LocalDensity.current.fontScale > 1.3f
    TriageCard(padding = 0) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {
                contentDescription = if (offline) "Leads off. No live reading." else "Heart rate ${Math.round(v.bpm)} beats per minute"
            }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(if (offline) "No signal" else HomeText.pulse(v.bpm), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold,
                    color = if (offline) p.heat else p.text)
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    // the number rolls like a monitor's digits when it changes
                    AnimatedContent(if (offline) "---" else "${Math.round(v.bpm)}", label = "bpm", transitionSpec = {
                        val up = (targetState.toIntOrNull() ?: 0) > (initialState.toIntOrNull() ?: 0)
                        (slideInVertically { if (up) it else -it } + fadeIn()) togetherWith (slideOutVertically { if (up) -it else it } + fadeOut())
                    }) { s ->
                        val style = hero(64f)
                        Text(s, style = if (glow) style.copy(shadow = androidx.compose.ui.graphics.Shadow(c.copy(alpha = 0.5f), blurRadius = 24f)) else style,
                            color = c, maxLines = 1)
                    }
                    Text("bpm", style = MaterialTheme.typography.bodyMedium, color = p.secondary, modifier = Modifier.padding(bottom = 12.dp))
                }
            }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                if (!offline) {
                    v.health?.let { Text("Health $it of 100", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                    v.uptime?.let { Text("On for ${Fmt.span(it)}", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                }
            }
        }
        EcgView(v.bpm, c, Modifier.fillMaxWidth().height(if (big) 110.dp else 150.dp).padding(bottom = 12.dp), flat = offline, haptics = haptics && !offline)
        DiagnosisLine(v, offline, back, name)
        if (!offline) v.factors.orEmpty().filter { needsYou(v, it) }.maxByOrNull { it.stress }?.let { f ->
            val (t, route) = when (f.id) {
                "disk" -> "Free Up Space" to com.alenlvovich.triage.feature.files.FilesRoutes.SPACE
                "cpu", "mem" -> "See Running Apps" to "apps"
                else -> null to ""
            }
            if (t != null) com.alenlvovich.triage.ui.components.MainButton(t, Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp)) { go(route) }
        }
        HorizontalDivider(color = p.stroke.copy(alpha = 0.5f))
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(Icons.Filled.SettingsInputAntenna, null, tint = p.accent)
            Text("Keep Awake", Modifier.weight(1f), color = p.text, style = MaterialTheme.typography.bodyLarge)
            Switch(checked = v.keepAwake ?: false, enabled = !awakeBusy && !offline, onCheckedChange = { on ->
                awakeBusy = true
                scope.launch {
                    try { Core.repo.call("keepAwake", com.alenlvovich.triage.core.link.args("on" to on)) }
                    catch (e: Exception) {
                        if (e is kotlinx.coroutines.CancellationException) throw e
                        val m = e.message ?: ""
                        if (!m.startsWith("Part of Triage Pro"))
                            onError(if (on) "Couldn't keep $name awake" else "Couldn't let $name sleep again", m)
                    }
                    awakeBusy = false
                }
            })
        }
    }
}

@Composable
private fun DiagnosisLine(v: Vitals, offline: Boolean, back: Boolean, name: String) {
    val p = Triage.palette
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }
    if (offline) LaunchedEffect(Unit) { while (true) { delay(1000); tick = System.currentTimeMillis() } }
    val (text, color) = when {
        offline -> "Lost the signal from $name. Last reading ${HomeText.ago(tick / 1000.0 - v.t)} ago." to p.heat
        back -> "Pulse is back." to p.text.copy(alpha = 0.85f)
        else -> (diagnosis(v) ?: " ") to p.text.copy(alpha = 0.85f)
    }
    Text(text, Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 14.dp), style = MaterialTheme.typography.bodyLarge,
        color = color, minLines = 1, maxLines = 4, overflow = TextOverflow.Ellipsis)
}

@Composable
private fun Factors(v: Vitals) {
    val p = Triage.palette
    val stacked = LocalDensity.current.fontScale > 1.3f
    TriageCard {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            SectionLabel("What it's made of")
            for (f in v.factors.orEmpty()) {
                val stress by animateFloatAsState(f.stress.toFloat(), tween(600), label = "stress")
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (!stacked) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(f.label, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                            Text(f.reading, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1)
                        }
                    } else {
                        // large text: stack it instead of squeezing
                        Text(f.label, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                        Text(f.reading, style = MaterialTheme.typography.bodySmall, color = p.secondary)
                    }
                    LevelBar(stress.toDouble(), stress = if (needsYou(v, f)) f.stress else 0.0, height = 5)
                    val cause = f.cause
                    val show = !cause.isNullOrEmpty() && f.stress > 0.3
                    if (show) Text("Mostly $cause", style = MaterialTheme.typography.bodyMedium, color = p.secondary, maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun BatteryCard(v: Vitals) {
    val p = Triage.palette
    val b = v.battery ?: return
    TriageCard {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Icon(if (b.charging) Icons.Filled.BatteryChargingFull else if (b.percent < 20) Icons.Filled.BatteryAlert else Icons.Filled.BatteryStd, null,
                Modifier.size(28.dp), tint = if (HomeText.batteryLow(b)) p.warn else p.accent)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("${b.percent.toInt()}% · ${if (b.charging) "Charging" else if (b.onAC) "Plugged in" else "On battery"}",
                    style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                Text(batteryDetail(b.health, b.cycles, b.minutesLeft), style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
        }
    }
}

@Composable
private fun TopApps(v: Vitals) {
    val p = Triage.palette
    val stacked = LocalDensity.current.fontScale > 1.3f
    TriageCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionLabel("Working hardest")
            for (a in v.top.orEmpty().take(5)) {
                if (!stacked) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(Fmt.pct(a.cpu), style = MaterialTheme.typography.bodyMedium, color = p.text)
                        Text(Fmt.mem(a.memory), Modifier.widthIn(min = 72.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary,
                            textAlign = androidx.compose.ui.text.style.TextAlign.End)
                    }
                } else {
                    Column {
                        Text(a.name, style = MaterialTheme.typography.bodyMedium, color = p.text)
                        Text("${Fmt.pct(a.cpu)} · ${Fmt.mem(a.memory)}", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                    }
                }
            }
        }
    }
}
