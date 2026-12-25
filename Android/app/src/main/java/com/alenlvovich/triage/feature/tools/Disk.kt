package com.alenlvovich.triage.feature.tools

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.InsertDriveFile
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.SdStorage
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.theme.Triage
import java.text.NumberFormat
import kotlinx.coroutines.delay
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// MARK: Disk Map: a map of what's eating the disk, tap to go inside

@Serializable data class DiskNode(val path: String, val name: String, val size: Double, val dir: Boolean = false)

/** A rectangle in the treemap. */
data class Box4(val x: Double, val y: Double, val w: Double, val h: Double)

/** Squarified layout (Bruls et al.): rows that keep tiles close to square (Treemap.layout in MacTools.swift). */
object Treemap {
    fun layout(sizes: List<Double>, w: Double, h: Double): List<Box4> {
        val total = sizes.sum()
        if (total <= 0 || w <= 0 || h <= 0) return sizes.map { Box4(0.0, 0.0, 0.0, 0.0) }
        val scale = w * h / total
        val areas = ArrayDeque(sizes.map { it * scale })
        val out = ArrayList<Box4>()
        var rx = 0.0; var ry = 0.0; var rw = w; var rh = h
        while (areas.isNotEmpty()) {
            val side = minOf(rw, rh)
            fun worst(row: List<Double>): Double {
                val s = row.sum(); val mx = row.maxOrNull() ?: 0.0; val mn = row.minOrNull() ?: 1.0
                return maxOf(side * side * mx / (s * s), (s * s) / (side * side * maxOf(mn, 0.0001)))
            }
            val row = ArrayList<Double>()
            while (areas.isNotEmpty() && (row.isEmpty() || worst(row + areas.first()) <= worst(row))) row.add(areas.removeFirst())
            val s = row.sum()
            val thick = s / side
            var pos = 0.0
            for (a in row) {
                val len = a / thick
                out.add(if (rw >= rh) Box4(rx, ry + pos, thick, len) else Box4(rx + pos, ry, len, thick))
                pos += len
            }
            if (rw >= rh) { rx += thick; rw -= thick } else { ry += thick; rh -= thick }
        }
        return out
    }
}

@Composable
fun DiskMapScreen(nav: NavHostController, path: String?) {
    val s = rememberToolState()
    var nodes by remember { mutableStateOf<List<DiskNode>>(emptyList()) }
    var here by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var round by remember { mutableIntStateOf(0) }       // bumps on ↻: measure again
    val total = nodes.sumOf { it.size }

    suspend fun load(refresh: Boolean) {
        try {
            val d = Core.repo.call("toolDiskMap", args(*listOfNotNull<Pair<String, Any?>>("refresh" to refresh, path?.let { "path" to it }).toTypedArray()))
            nodes = d.list("nodes")
            here = d.str("path") ?: ""
            loading = d.bool("loading") ?: false
        } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { s.fail(e); loading = false }
    }
    LaunchedEffect(round) {
        load(refresh = round > 0)
        while (loading) { delay(700); load(false) }
    }

    HelpBar(if (here.isEmpty()) "Disk Map" else fileName(here), "Bigger boxes are bigger folders. Tap a folder to go inside; pull ↻ to measure again.")
    ToolChrome(s) {
        ToolList(onRefresh = { round++ }) {
            item(key = "refresh") {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    IconButton(onClick = { round++ }) { Icon(Icons.Filled.Refresh, "Measure again", tint = Triage.palette.accent) }
                }
            }
            section(footer = if (loading) "Measuring… ${nodes.size} items so far" else "${Fmt.bytes(total)} in ${nodes.size} items. Tap a folder to go inside.", key = "map") {
                TreemapView(nodes.take(40), Modifier.fillMaxWidth().height(260.dp).padding(8.dp)) { nav.openTool("diskmap", it.path) }
            }
            val top = nodes.firstOrNull()?.size ?: 1.0
            rows(nodes, key = { it.path }, headerKey = "nodes") { n ->
                Column(Modifier.clickable(enabled = n.dir) { nav.openTool("diskmap", n.path) }.then(RowPad), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(if (n.dir) Icons.Filled.Folder else Icons.AutoMirrored.Filled.InsertDriveFile, null, Modifier.width(22.dp),
                            tint = if (n.dir) Triage.palette.accent else Triage.palette.secondary)
                        Text(n.name, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis, color = Triage.palette.text)
                        Text(Fmt.bytes(n.size), style = MaterialTheme.typography.bodyMedium, color = Triage.palette.secondary)
                        if (n.dir) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = Triage.palette.secondary)
                    }
                    SizeBar(n.size / maxOf(top, 1.0))
                }
            }
        }
    }
}

/** Big things look big. Tap a folder tile to open it. */
@Composable
private fun TreemapView(nodes: List<DiskNode>, modifier: Modifier, open: (DiskNode) -> Unit) {
    val p = Triage.palette
    BoxWithConstraints(modifier) {
        val boxes = Treemap.layout(nodes.map { it.size }, maxWidth.value.toDouble(), maxHeight.value.toDouble())
        nodes.zip(boxes).forEachIndexed { i, (n, r) ->
            Box(Modifier.offset((r.x + 1).dp, (r.y + 1).dp).size(maxOf(r.w - 2, 1.0).dp, maxOf(r.h - 2, 1.0).dp)
                .background(p.accent.copy(alpha = if (n.dir) (0.85f - (i % 6) * 0.1f) else 0.25f), RoundedCornerShape(6.dp))
                .clickable(enabled = n.dir) { open(n) }.padding(5.dp)) {
                if (r.w > 54 && r.h > 30) Column {
                    val c = if (n.dir) p.bg else p.text
                    Text(n.name, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold, color = c, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(Fmt.bytes(n.size), style = MaterialTheme.typography.labelSmall, color = c.copy(alpha = 0.8f), maxLines = 1)
                }
            }
        }
    }
}

// MARK: Drive Health

@Serializable data class Drive(
    val id: String, val name: String, val bus: String = "", @SerialName("internal") val isInternal: Boolean = true, val ssd: Boolean = true,
    val size: Double = 0.0, val smart: String = "", val level: String = "", val summary: String = "", val notes: List<String> = emptyList(),
    val trim: String? = null, val percentUsed: Int? = null, val hours: Int? = null, val written: Double? = null, val temp: Int? = null,
    val spare: Int? = null, val mediaErrors: Int? = null, val unsafeShutdowns: Int? = null,
)
@Serializable data class Volume(val name: String, val path: String, val format: String = "", val total: Double = 0.0, val free: Double = 0.0, val importantFree: Double = 0.0)

@Composable
fun DrivesScreen() {
    val s = rememberToolState()
    val w = words()
    val p = Triage.palette
    var drives by remember { mutableStateOf<List<Drive>>(emptyList()) }
    var volumes by remember { mutableStateOf<List<Volume>>(emptyList()) }
    var snapshots by remember { mutableIntStateOf(0) }
    var smartctl by remember { mutableStateOf(true) }
    var loading by remember { mutableStateOf(true) }

    suspend fun load(refresh: Boolean) {
        s.attempt {
            val d = Core.repo.call("toolDrives", args("refresh" to refresh))
            drives = d.list("drives"); volumes = d.list("volumes")
            snapshots = d.int("snapshots") ?: 0; smartctl = d.bool("smartctl") ?: true
        }
        loading = false
    }
    LaunchedEffect(Unit) { load(false) }
    fun color(level: String): Color = when (level) { "good" -> p.good; "critical" -> p.warn; "watch" -> p.heat; else -> p.secondary }

    HelpBar("Drive Health", "SMART status and wear for each drive, plus free space per volume. Wear and temperature need smartctl on the ${w.mac}.")
    ToolChrome(s) {
        ToolList(onRefresh = { load(true) }) {
            if (loading && drives.isEmpty()) item(key = "busy") { Busy("Asking the drives…") }
            for (d in drives) {
                section(key = "d:" + d.id) {
                    Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(if (d.ssd) Icons.Filled.Storage else Icons.Filled.SdStorage, null, Modifier.size(28.dp), tint = color(d.level))
                        Column(Modifier.weight(1f)) {
                            Text(d.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                            Text("${Fmt.bytes(d.size)} · ${d.bus} · ${if (d.isInternal) "internal" else "external"}", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                        }
                        Text(d.summary, Modifier.widthIn(max = 130.dp), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = color(d.level), textAlign = TextAlign.End)
                    }
                    Labeled("SMART status", d.smart)
                    d.percentUsed?.let { Labeled("Wear", "$it% used") }
                    d.hours?.let { Labeled("Hours in use", "${NumberFormat.getIntegerInstance().format(it)} h") }
                    d.written?.let { Labeled("Data written", Fmt.bytes(it)) }
                    d.temp?.let { Labeled("Temperature", "$it °C") }
                    d.spare?.let { Labeled("Spare blocks left", "$it%") }
                    d.mediaErrors?.let { Labeled("Media errors", "$it") }
                    d.unsafeShutdowns?.let { Labeled("Unsafe shutdowns", "$it") }
                    d.trim?.let { Labeled("TRIM", it) }
                    for (n in d.notes) {
                        RowDivider()
                        Row(RowPad, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Icon(Icons.Filled.Info, null, Modifier.size(16.dp), tint = p.secondary)
                            Text(n, style = MaterialTheme.typography.bodySmall, color = p.secondary)
                        }
                    }
                }
            }
            if (!smartctl && drives.isNotEmpty()) section(key = "smartctl") {
                Text("Install smartctl from Triage › Drive Health on the ${w.mac} for wear, hours, and temperature.", RowPad,
                    style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
            if (volumes.isNotEmpty()) section("Volumes", key = "volumes") {
                volumes.forEachIndexed { i, v ->
                    Column(RowPad, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(v.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                            Text(v.format, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                            Text("${Fmt.bytes(v.importantFree)} free", style = MaterialTheme.typography.bodySmall, color = p.text)
                        }
                        SizeBar(if (v.total > 0) (v.total - v.importantFree) / v.total else 0.0)
                    }
                    if (i != volumes.lastIndex) RowDivider()
                }
                if (snapshots > 0) Labeled("Local Time Machine snapshots", "$snapshots")
            }
        }
    }
}

/** LabeledContent: a name on the left, its value on the right. */
@Composable
fun Labeled(label: String, value: String) {
    val p = Triage.palette
    RowDivider()
    Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        // the label keeps its words whole (no "Outp / ut"); a long value wraps on its side instead
        Text(label, color = p.text, style = MaterialTheme.typography.bodyMedium, softWrap = false)
        Text(value, Modifier.weight(1f), color = p.secondary, style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.End)
    }
}

