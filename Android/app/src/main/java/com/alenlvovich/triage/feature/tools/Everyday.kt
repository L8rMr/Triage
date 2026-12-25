package com.alenlvovich.triage.feature.tools

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.home.HelpTip
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject

// MARK: Wi-Fi

@Serializable data class WiFiNet(val ssid: String, val rssi: Int = 0, val secure: Boolean = false, val known: Boolean = false, val channel: String = "", val bars: Int = 0)

/** "-60 dBm · good". */
fun signalWord(rssi: Int) = if (rssi > -55) "excellent" else if (rssi > -67) "good" else if (rssi > -75) "fair" else "weak"

@Composable
fun WiFiScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val name = macName(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var ssid by remember { mutableStateOf<String?>(null) }
    var power by remember { mutableStateOf(true) }
    var rssi by remember { mutableStateOf(0) }
    var tx by remember { mutableStateOf(0.0) }
    var ip by remember { mutableStateOf<String?>(null) }
    var nets by remember { mutableStateOf<List<WiFiNet>>(emptyList()) }
    var scanning by remember { mutableStateOf(false) }
    var locationAllowed by remember { mutableStateOf(true) }
    var joining by remember { mutableStateOf<WiFiNet?>(null) }
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf<String?>(null) }

    suspend fun load(scan: Boolean) {
        if (scan) scanning = true
        s.attempt {
            val d = Core.repo.call("toolWifi", args("scan" to scan))
            ssid = d.str("ssid"); power = d.bool("power") ?: false; rssi = d.int("rssi") ?: 0
            tx = d.dbl("txRate") ?: 0.0; ip = d.str("ip"); locationAllowed = d.bool("locationAllowed") ?: true
            val n: List<WiFiNet> = d.list("networks")
            if (n.isNotEmpty() || scan) nets = n
        }
        scanning = false
    }
    fun join(n: WiFiNet, pw: String?) = scope.launch {
        busy = n.ssid
        s.attempt {
            val a = mutableListOf<Pair<String, Any?>>("ssid" to n.ssid); pw?.let { a.add("password" to it) }
            val d = Core.repo.call("wifiJoin", args(*a.toTypedArray()))
            launch { load(false) }
            s.flash(view, d.str("message") ?: "Done")
        }
        busy = null
    }
    LaunchedEffect(Unit) { load(false); load(true) }

    TitleBar("Wi-Fi") {
        IconButton(onClick = { scope.launch { load(true) } }) { Icon(Icons.Filled.Refresh, "Scan again") }
        HelpTip("The ${w.mac}'s Wi-Fi: signal, speed, and nearby networks. Tap one to make the ${w.mac} join it.")
    }
    ToolChrome(s) {
        ToolList {
            section(name, key = "now") {
                Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Filled.Wifi, null, tint = p.accent)
                    Text("Wi-Fi", Modifier.weight(1f), color = p.text)
                    Switch(power, enabled = edit, onCheckedChange = { on ->
                        scope.launch { s.attempt { Core.repo.call("wifiPower", args("on" to on)); power = on; delay(2000); load(on) } }
                    })
                }
                val now = ssid
                if (now != null) {
                    Labeled("Network", now)
                    Labeled("Signal", "$rssi dBm · ${signalWord(rssi)}")
                    Labeled("Speed", "${tx.toInt()} Mbps")
                    ip?.let { Labeled("IP address", it) }
                } else if (power) { RowDivider(); Quiet("Not connected") }
            }
            if (power) {
                item(key = "nearby") {
                    Row(Modifier.padding(start = 4.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        com.alenlvovich.triage.ui.components.SectionLabel("Networks nearby", Modifier.weight(1f))
                        if (scanning) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                    }
                }
                rows(nets, key = { "n:" + it.ssid }, headerKey = "nets",
                    footer = if (!locationAllowed && nets.isEmpty()) "Allow Location for Triage on the ${w.mac} (System Settings › Privacy) so ${w.os} shares network names." else null) { n ->
                    Row(Modifier.clickable(enabled = edit) {
                        if (n.ssid != ssid) { if (n.secure && !n.known) { password = ""; joining = n } else join(n, null) }
                    }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(Icons.Filled.Wifi, null,
                            tint = if (n.bars >= 2) p.accent else p.secondary)
                        Column(Modifier.weight(1f)) {
                            Text(n.ssid, fontWeight = if (n.ssid == ssid) FontWeight.SemiBold else null, color = p.text)
                            Text(listOfNotNull(n.channel.takeIf { it.isNotEmpty() }, if (n.known) "saved" else null).joinToString(" · "),
                                style = MaterialTheme.typography.bodySmall, color = p.secondary)
                        }
                        when {
                            busy == n.ssid -> CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                            n.ssid == ssid -> Icon(Icons.Filled.Check, "Connected", tint = p.accent)
                            n.secure -> Icon(Icons.Filled.Lock, "Secured", Modifier.size(14.dp), tint = p.secondary)
                        }
                    }
                }
            }
        }
    }
    joining?.let { n ->
        AlertDialog(onDismissRequest = { joining = null },
            title = { Text("Join ${n.ssid}") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("The ${w.mac} joins this network. If your phone reaches the ${w.mac} over this Wi-Fi, it may drop for a moment.")
                    OutlinedTextField(password, { password = it }, label = { Text("Password") }, singleLine = true,
                        visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
                }
            },
            confirmButton = { TextButton(onClick = { joining = null; join(n, password) }) { Text("Join") } },
            dismissButton = { TextButton(onClick = { joining = null }) { Text("Cancel") } })
    }
}

// MARK: Sound Mixer

@Serializable data class AudioApp(val id: String, val name: String = "", val playing: Boolean = false, val level: Double = 1.0)
@Serializable data class AudioDevice(val id: Int, val name: String = "")

@Composable
fun SoundScreen() {
    val s = rememberToolState()
    val w = words(); val name = macName(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var master by remember { mutableStateOf(0.5f) }
    var muted by remember { mutableStateOf(false) }
    var output by remember { mutableStateOf(0) }
    var devices by remember { mutableStateOf<List<AudioDevice>>(emptyList()) }
    var apps by remember { mutableStateOf<List<AudioApp>>(emptyList()) }
    var supported by remember { mutableStateOf(true) }
    var problem by remember { mutableStateOf<String?>(null) }
    var dragging by remember { mutableStateOf(false) }

    fun apply(d: JsonObject) {
        master = d.dbl("master")?.toFloat() ?: master
        muted = d.bool("muted") ?: false
        output = d.int("output") ?: output
        d.list<AudioDevice>("devices").takeIf { d["devices"] != null }?.let { devices = it }
        apps = d.list("apps")
        supported = d.bool("supported") ?: true
        problem = d.str("problem")
    }
    fun set(vararg a: Pair<String, Any?>) = scope.launch { s.attempt { apply(Core.repo.call("soundSet", args(*a))) } }
    LaunchedEffect(Unit) {
        while (true) {
            if (!dragging) runCatching { Core.repo.call("toolSound") }.getOrNull()?.let { apply(it) }
            delay(2000)
        }
    }

    HelpBar("Volume", "Volume for the whole ${w.mac} and for each app, and which speakers it plays through.")
    ToolChrome(s) {
        ToolList {
            section("$name volume", key = "master") {
                Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    IconButton(onClick = { set("muted" to !muted) }, enabled = edit) {
                        Icon(if (muted) Icons.AutoMirrored.Filled.VolumeOff else Icons.AutoMirrored.Filled.VolumeUp, if (muted) "Unmute" else "Mute",
                            tint = if (muted) p.warn else p.accent)
                    }
                    Slider(master, { master = it; dragging = true }, Modifier.weight(1f), enabled = edit, colors = mixerSlider(),
                        onValueChangeFinished = { dragging = false; set("master" to master.toDouble()) })
                    Text(Fmt.pct(master * 100.0), Modifier.width(40.dp), style = MaterialTheme.typography.bodySmall, color = p.text)
                }
                if (devices.isNotEmpty()) {
                    RowDivider()
                    ChoiceRow("Output", devices.map { it.id to it.name }, output, enabled = edit) { o -> output = o; set("output" to o) }
                }
            }
            section("Apps", key = "apps") {
                if (!supported) Quiet("Per-app volume needs ${w.os} 14.2 or later.")
                if (apps.isEmpty() && supported) Quiet("Nothing is playing sound.")
                apps.forEachIndexed { i, a ->
                    Column(RowPad, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Dot(a.playing)
                            Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                            Text(Fmt.pct(a.level * 100), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                        }
                        Slider(a.level.toFloat(), { v -> dragging = true; apps = apps.map { if (it.id == a.id) it.copy(level = v.toDouble()) else it } }, enabled = edit, colors = mixerSlider(),
                            onValueChangeFinished = { dragging = false; apps.firstOrNull { it.id == a.id }?.let { set("app" to a.id, "level" to it.level) } })
                    }
                    if (i != apps.lastIndex) RowDivider()
                }
                problem?.let { Text(it, RowPad, style = MaterialTheme.typography.bodySmall, color = p.heat) }
            }
            if (apps.isNotEmpty()) item(key = "reset") {
                TextButton(onClick = { set("reset" to true) }, enabled = edit) { Text("Reset all to 100%") }
            }
        }
    }
}

// MARK: Tidy Downloads

@Serializable data class TidyItem(val path: String, val name: String = "", val size: Double = 0.0, val kind: String = "", val added: Double = 0.0,
    val source: String? = null, val flags: List<String> = emptyList())

object Tidy {
    fun kinds(items: List<TidyItem>) = items.map { it.kind }.toSortedSet().toList()
    /** Flagged ones (in progress, opened recently) stay unticked. */
    fun initial(items: List<TidyItem>) = items.filter { it.flags.isEmpty() }.map { it.path }.toSet()
}

@Composable
fun TidyScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<TidyItem>>(emptyList()) }
    var picks by remember { mutableStateOf<Set<String>>(emptySet()) }
    var loading by remember { mutableStateOf(true) }

    suspend fun load() {
        s.attempt { items = Core.repo.fetch<List<TidyItem>>("toolTidy", field = "items"); picks = Tidy.initial(items) }
        loading = false
    }
    LaunchedEffect(Unit) { load() }

    HelpBar("Tidy Downloads", "Sorts loose downloads into folders by kind (Images, Documents…). Things in progress or just opened stay unticked. You can undo it from here for a day.")
    ToolChrome(s, bottom = {
        if (edit && picks.isNotEmpty()) BottomAction("Tidy ${plural(picks.size, "file")} into folders") {
            scope.launch {
                s.attempt {
                    val d = Core.repo.call("tidyApply", args("paths" to picks.toList()))
                    launch { load() }
                    s.flash(view, "Tidied ${plural(d.int("moved") ?: 0, "file")}")
                }
            }
        }
    }) {
        ToolList(onRefresh = { load() }) {
            if (loading) item(key = "busy") { Busy("Looking in Downloads…") }
            else if (items.isEmpty()) item(key = "none") { Quiet("Downloads is already tidy.") }
            for (k in Tidy.kinds(items)) {
                val list = items.filter { it.kind == k }
                val all = list.all { it.path in picks }
                item(key = "h:$k") {
                    Row(Modifier.padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        com.alenlvovich.triage.ui.components.SectionLabel("$k → Downloads/$k", Modifier.weight(1f))
                        TextButton(onClick = { picks = if (all) picks - list.map { it.path }.toSet() else picks + list.map { it.path } }) {
                            Text(if (all) "None" else "All", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
                rows(list, key = { it.path }, headerKey = "k:$k") { i ->
                    val on = i.path in picks
                    Row(Modifier.clickable { picks = if (on) picks - i.path else picks + i.path }.then(RowPad),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Tick(on)
                        Column {
                            Text(i.name, maxLines = 1, overflow = TextOverflow.Ellipsis, color = p.text)
                            Text(listOfNotNull(Fmt.bytes(i.size), "added " + Fmt.date(i.added), i.source).joinToString(" · "),
                                style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }
}

// MARK: Folder Autopilot

@Serializable data class Rule(val id: String, val name: String = "", val enabled: Boolean = false, val sentence: String = "", val action: String = "",
    val lastCount: Int = 0, val waiting: Int = 0, val lastRun: Double? = null)

@Composable
fun AutopilotScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var rules by remember { mutableStateOf<List<Rule>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }

    var asking by remember { mutableStateOf<Rule?>(null) }

    suspend fun load() { s.attempt { rules = Core.repo.fetch<List<Rule>>("toolRules", field = "rules") }; loaded = true }
    LaunchedEffect(Unit) { load() }

    HelpBar("Folder Autopilot", "Rules that keep folders tidy on their own, every 15 minutes. Make rules on the ${w.mac}; switch them on and run them here.")
    ToolChrome(s) {
        ToolList(onRefresh = { load() }) {
            if (loaded && rules.isEmpty()) item(key = "none") { Quiet("No rules yet. Make them in Triage › Folder Autopilot on the ${w.mac}; they run every 15 minutes.") }
            for (r in rules) section(key = r.id) {
                Row(RowPad, verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(r.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                        Text(r.sentence, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                    }
                    Switch(r.enabled, enabled = edit, onCheckedChange = { on ->
                        scope.launch { s.attempt { rules = Core.repo.call("ruleSet", args("id" to r.id, "enabled" to on)).list<Rule>("rules").ifEmpty { rules } } }
                    })
                }
                RowDivider()
                Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(if (!r.enabled) "Off" else if (r.waiting == 0) "Nothing waiting" else "${plural(r.waiting, "file")} waiting", style = MaterialTheme.typography.bodySmall, color = p.text)
                    r.lastRun?.let { Text("· last ran ${Fmt.date(it)} (${r.lastCount})", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                    Spacer(Modifier.weight(1f))
                    if (edit) OutlinedButton(onClick = { asking = r }, enabled = r.waiting != 0 && r.enabled) { Text("Run Now", style = MaterialTheme.typography.labelMedium) }
                }
            }
        }
    }
    asking?.let { r ->
        val trash = r.action.equals("trash", ignoreCase = true)
        Confirm("Run “${r.name}” now?", r.sentence, if (trash) "Move ${r.waiting} to the ${w.trash}" else "Run on ${plural(r.waiting, "file")}", danger = trash, onDismiss = { asking = null }) {
            scope.launch {
                s.attempt {
                    val d = Core.repo.call("ruleRun", args("id" to r.id))
                    launch { load() }
                    s.flash(view, "Moved ${plural(d.int("moved") ?: 0, "file")}")
                }
            }
        }
    }
}

// MARK: Converter

@Serializable data class ConvTarget(val ext: String, val label: String? = null)

/** Formats that take a quality setting. */
fun hasQuality(to: String) = to in setOf("jpg", "heic", "jp2", "mp4", "mov", "m4v", "gif")

/** A file sent here from Files is already picked. */
object ConvertThis { var file: FileEntry? = null }

@Composable
fun ConverterScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val name = macName(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var files by remember { mutableStateOf(listOfNotNull(ConvertThis.file).also { ConvertThis.file = null }) }
    var targets by remember { mutableStateOf<List<ConvTarget>>(emptyList()) }
    var to by remember { mutableStateOf("") }
    var quality by remember { mutableStateOf(0.85f) }
    var picking by remember { mutableStateOf(false) }
    var running by remember { mutableStateOf(false) }
    var progress by remember { mutableStateOf(0f) }
    var outputs by remember { mutableStateOf<List<String>>(emptyList()) }
    var failed by remember { mutableStateOf<List<String>>(emptyList()) }

    suspend fun loadTargets() {
        targets = emptyList(); to = ""
        if (files.isEmpty()) return
        s.attempt {
            targets = Core.repo.fetch<List<ConvTarget>>("convertTargets", args("paths" to files.map { it.path }), field = "targets")
            to = targets.firstOrNull()?.ext ?: ""
        }
    }

    LaunchedEffect(Unit) { if (files.isNotEmpty()) loadTargets() }
    HelpBar("Converter", "Converts images, PDFs, documents, audio, video, and data files. The new files land next to the originals.")
    ToolChrome(s) {
        ToolList {
            section("Files", footer = "Images, PDFs, documents (Word, RTF, HTML, Markdown), audio, video, and data (CSV, TSV, JSON). The new files land next to the originals.", key = "files") {
                Row(Modifier.clickable { picking = true }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Filled.AddCircle, null, tint = p.accent)
                    Text(if (files.isEmpty()) "Choose files on $name" else "Change files", color = p.accent)
                }
                for (f in files) {
                    RowDivider()
                    Row(Modifier.padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(symbolIcon(f.symbol), null, tint = p.secondary)
                        Text(f.name, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis, color = p.text)
                        IconButton(onClick = { files = files - f; scope.launch { loadTargets() } }) { Icon(Icons.Filled.Close, "Remove ${f.name}", tint = p.secondary) }
                    }
                }
            }
            if (targets.isNotEmpty()) {
                section("Convert to", key = "to") {
                    ChoiceRow("Format", targets.map { it.ext to (it.label ?: it.ext) }, to) { to = it }
                    if (hasQuality(to)) {
                        RowDivider()
                        Column(RowPad) {
                            Text("Quality ${(quality * 100).toInt()}%", color = p.text)
                            Slider(quality, { quality = it }, valueRange = 0.3f..1f)
                        }
                    }
                }
                section(key = "go") {
                    Row(Modifier.clickable(enabled = !running && to.isNotEmpty() && edit) {
                        scope.launch {
                            running = true; progress = 0f; outputs = emptyList(); failed = emptyList()
                            s.attempt {
                                val d = Core.repo.call("convert", args("paths" to files.map { it.path }, "to" to to, "quality" to quality.toDouble()))
                                val job = d.str("job") ?: throw com.alenlvovich.triage.core.link.LinkException("The ${words0()} didn't start the job")
                                while (true) {
                                    delay(600)
                                    val st = Core.repo.call("jobState", args("job" to job))
                                    progress = (st.int("finished") ?: 0).toFloat() / maxOf(st.int("total") ?: 1, 1)
                                    outputs = st.strings("outputs"); failed = st.strings("failed")
                                    if (st.bool("running") != true) break
                                }
                                s.flash(view, "Converted ${plural(outputs.size, "file")}")
                            }
                            running = false
                        }
                    }.then(RowPad), verticalAlignment = Alignment.CenterVertically) {
                        Text(if (running) "Converting…" else "Convert ${plural(files.size, "file")}", Modifier.weight(1f), fontWeight = FontWeight.SemiBold,
                            color = if (!running && to.isNotEmpty() && edit) p.accent else p.secondary)
                        if (running) LinearProgressIndicator(progress = { progress }, modifier = Modifier.width(90.dp))
                    }
                }
            }
            if (outputs.isNotEmpty()) section("Made", key = "made") {
                outputs.forEachIndexed { i, o ->
                    Row(RowPad, horizontalArrangement = Arrangement.spacedBy(10.dp)) { Icon(Icons.Filled.CheckCircle, null, tint = p.good); Text(fileName(o), color = p.good) }
                    if (i != outputs.lastIndex) RowDivider()
                }
            }
            if (failed.isNotEmpty()) section("Didn't work", key = "failed") {
                for (f in failed) Text(f, RowPad, style = MaterialTheme.typography.bodySmall, color = p.warn)
            }
        }
    }
    if (picking) MacFilePicker("Files to convert", onClose = { picking = false }) { picked ->
        files = picked; outputs = emptyList(); failed = emptyList(); scope.launch { loadTargets() }
    }
}

/** The computer's word outside composition. */
private fun words0() = Core.repo.words.mac

// MARK: Batch Rename

data class RenameRow(val path: String, val name: String, val clash: Boolean)

@Composable
fun RenameScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val name = macName(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var files by remember { mutableStateOf<List<FileEntry>>(emptyList()) }
    var pattern by remember { mutableStateOf("{name}") }
    var find by remember { mutableStateOf("") }
    var replace by remember { mutableStateOf("") }
    var regex by remember { mutableStateOf(false) }
    var caseMode by remember { mutableStateOf("keep") }
    var start by remember { mutableStateOf(1) }
    var pad by remember { mutableStateOf(2) }
    var preview by remember { mutableStateOf<List<RenameRow>>(emptyList()) }
    var picking by remember { mutableStateOf(false) }
    var sure by remember { mutableStateOf(false) }

    fun a() = args("paths" to files.map { it.path }, "pattern" to pattern, "find" to find, "replace" to replace, "regex" to regex,
        "case" to caseMode, "start" to start, "pad" to pad)
    val key = listOf(pattern, find, replace, regex, caseMode, start, pad, files.joinToString("") { it.path })
    LaunchedEffect(key) {
        delay(250)     // let typing settle
        if (files.isEmpty()) { preview = emptyList(); return@LaunchedEffect }
        runCatching { Core.repo.call("renamePreview", a()) }.getOrNull()?.let { d ->
            preview = (d["preview"] as? kotlinx.serialization.json.JsonArray)?.mapNotNull { e ->
                (e as? JsonObject)?.let { RenameRow(it.str("path") ?: "", it.str("name") ?: "", it.bool("clash") ?: false) }
            } ?: emptyList()
        }
    }

    HelpBar("Batch Rename", "Renames many files at once. {name} keeps the old name, {n} numbers them, {date} adds the date. Red means that name is taken. Long-press a file to move it up or down.")
    val clashes = preview.count { it.clash }
    ToolChrome(s, bottom = {
        if (edit && files.isNotEmpty()) BottomAction(if (clashes > 0) "Rename ($clashes clash${if (clashes == 1) "" else "es"} skipped)" else "Rename ${plural(files.size, "file")}") { sure = true }
    }) {
        ToolList {
            section(key = "pick") {
                Row(Modifier.clickable { picking = true }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Filled.AddCircle, null, tint = p.accent)
                    Text(if (files.isEmpty()) "Choose files on $name" else "${plural(files.size, "file")} · change", color = p.accent)
                }
            }
            if (files.isNotEmpty()) {
                section("New name", footer = "{n} numbers the files in the order shown. {date} is the date modified.", key = "pattern") {
                    OutlinedTextField(pattern, { pattern = it }, RowPad, label = { Text("Pattern") }, singleLine = true,
                        textStyle = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace),
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false))
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (t in listOf("{name}", "{n}", "{date}", "{created}", "{folder}"))
                            OutlinedButton(onClick = { pattern += t }) { Text(t, style = MaterialTheme.typography.labelMedium.copy(fontFamily = FontFamily.Monospace)) }
                    }
                    Stepper("Numbers start at $start", start, 0..9999) { start = it }
                    RowDivider()
                    Stepper("Digits: $pad", pad, 1..6) { pad = it }
                }
                section("Find and replace", key = "find") {
                    OutlinedTextField(find, { find = it }, RowPad, label = { Text("Find") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false))
                    OutlinedTextField(replace, { replace = it }, RowPad, label = { Text("Replace with") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false))
                    Row(RowPad, verticalAlignment = Alignment.CenterVertically) {
                        Text("Regular expression", Modifier.weight(1f), color = p.text); Switch(regex, { regex = it })
                    }
                    RowDivider()
                    ChoiceRow("Letters", listOf("keep" to "Keep", "lower" to "lowercase", "upper" to "UPPERCASE", "title" to "Title Case", "kebab" to "kebab-case"), caseMode) { caseMode = it }
                }
                rows(preview, key = { "p:" + it.path }, header = "Preview", headerKey = "preview") { r ->
                    val idx = files.indexOfFirst { it.path == r.path }
                    MenuRow(idx >= 0 && files.size > 1, menu = { close ->
                        if (idx > 0) DropdownMenuItem(text = { Text("Move up") }, onClick = { close(); files = files.toMutableList().apply { add(idx - 1, removeAt(idx)) } })
                        if (idx in 0 until files.lastIndex) DropdownMenuItem(text = { Text("Move down") }, onClick = { close(); files = files.toMutableList().apply { add(idx + 1, removeAt(idx)) } })
                    }) {
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            val old = fileName(r.path)
                            Text(old, style = MaterialTheme.typography.bodySmall, color = p.secondary,
                                textDecoration = if (old != r.name) TextDecoration.LineThrough else null)
                            Text(r.name, style = MaterialTheme.typography.bodyMedium, color = if (r.clash) p.warn else p.text)
                        }
                    }
                }
            }
        }
    }
    if (picking) MacFilePicker("Files to rename", onClose = { picking = false }) { files = it }
    if (sure) {
        val change = preview.filter { !it.clash && fileName(it.path) != it.name }
        Confirm("Rename ${plural(change.size, "file")}?", change.firstOrNull()?.let { "“${fileName(it.path)}” becomes “${it.name}”, and so on." } ?: "Nothing would change: every name stays the same.",
            "Rename", danger = false, onDismiss = { sure = false }) {
            scope.launch {
                s.attempt {
                    val d = Core.repo.call("batchRename", a())
                    val n = d.int("renamed") ?: 0
                    val skipped = d.strings("skipped")
                    files = emptyList(); preview = emptyList()
                    s.flash(view, "Renamed $n" + if (skipped.isEmpty()) "" else ", skipped ${skipped.size}")
                }
            }
        }
    }
}

/** − value + (a SwiftUI Stepper). */
@Composable
fun Stepper(label: String, value: Int, range: IntRange, onChange: (Int) -> Unit) {
    val p = Triage.palette
    Row(RowPad, verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), color = p.text)
        IconButton(onClick = { onChange((value - 1).coerceIn(range)) }, enabled = value > range.first) { Icon(Icons.Filled.Remove, "Less") }
        IconButton(onClick = { onChange((value + 1).coerceIn(range)) }, enabled = value < range.last) { Icon(Icons.Filled.Add, "More") }
    }
}



/** The mixer's sliders in Triage's colors: accent fill on a faint track (not Material's pale lavender block). */
@androidx.compose.runtime.Composable
private fun mixerSlider() = androidx.compose.material3.SliderDefaults.colors(
    thumbColor = com.alenlvovich.triage.ui.theme.Triage.palette.accent,
    activeTrackColor = com.alenlvovich.triage.ui.theme.Triage.palette.accent,
    inactiveTrackColor = com.alenlvovich.triage.ui.theme.Triage.palette.secondary.copy(alpha = 0.25f),
    activeTickColor = androidx.compose.ui.graphics.Color.Transparent,
    inactiveTickColor = androidx.compose.ui.graphics.Color.Transparent,
)
