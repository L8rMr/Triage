package com.alenlvovich.triage.feature.tools

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.ui.skin.Choice
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.decodeFromJsonElement
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

// Your Stats: what Triage did on the computer, by day, week, month, and year. The computer counts, keeps it, and says it in
// words; this only draws it, and nothing of it stays on the phone (StatsScreen.swift on the iPhone).

@Serializable data class StatRow(val id: String, val name: String = "", val title: String = "", val value: String = "", val some: Boolean = false, val was: String = "", val bars: List<Double> = emptyList(), val says: List<String> = emptyList(), val most: String = "")
@Serializable data class StatGroup(val title: String = "", val rows: List<StatRow> = emptyList())
@Serializable data class Stats(
    val span: String = "week", val back: Int = 0, val name: String = "", val headline: String = "", val began: String = "", val more: Boolean = false,
    val labels: List<String> = emptyList(), val names: List<String> = emptyList(), val at: List<Int> = emptyList(), val groups: List<StatGroup> = emptyList(),
)

@Composable
fun StatsScreen() {
    val s = rememberToolState()
    val w = words(); val p = Triage.palette
    val link by Core.repo.link.collectAsState()
    val ops by link.ops.collectAsState()
    val old = ops.isNotEmpty() && "toolStats" !in ops
    var span by rememberSaveable { mutableStateOf("week") }
    var back by rememberSaveable { mutableIntStateOf(0) }
    var picked by rememberSaveable { mutableStateOf("space.deleted") }
    var stats by remember { mutableStateOf<Stats?>(null) }

    suspend fun load() { stats = WireJson.decodeFromJsonElement<Stats>(Core.repo.call("toolStats", args("span" to span, "back" to back))) }
    LaunchedEffect(old, span, back) { if (!old) s.attempt { load() } }

    HelpBar("Your Stats", "What Triage did on the ${w.mac}: space, apps, files, AI agents, and phones. Tap one to see it on the chart. Only numbers are kept, and they stay on the ${w.mac}.")
    ToolChrome(s) {
        ToolList(onRefresh = { if (!old) s.attempt { load() } }) {
            if (old) { section(key = "old") { Quiet("Update Triage on the ${w.mac} to use this.") }; return@ToolList }
            item(key = "span") {
                Choice(listOf("day" to "Day", "week" to "Week", "month" to "Month", "year" to "Year", "all" to "All"), span, Modifier.padding(bottom = 14.dp)) { span = it; back = 0 }
            }
            val r = stats
            if (r == null) { section(key = "wait") { Busy("Adding it up…") }; return@ToolList }
            val one = r.groups.flatMap { it.rows }.firstOrNull { it.id == picked }
            item(key = "headline") { Text(r.headline, Modifier.padding(start = 4.dp, end = 4.dp, bottom = 14.dp), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = p.text) }
            if (r.at.isNotEmpty() && one != null) section("${one.title} by ${r.span}", if (one.bars.any { it > 0 }) "The most was ${one.most}." else "Nothing yet. Tap anything below to see it here.", key = "chart") {
                Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(r.name, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                    if (r.more) OutlinedButton(onClick = { back = r.back + 1 }) { Text("Earlier") }
                    if (r.back > 0) OutlinedButton(onClick = { back = r.back - 1 }) { Text("Later") }
                }
                StatBars(r, one) { back = it }
            }
            r.groups.forEach { g ->
                rows(g.rows, key = { it.id }, header = g.title, headerKey = "g${g.title}") { row ->
                    val on = row.id == picked && r.at.isNotEmpty()
                    Row(Modifier.clickable(enabled = r.at.isNotEmpty()) { picked = row.id }.semantics(mergeDescendants = true) { selected = on }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Column(Modifier.weight(1f)) {
                            Text(row.name, style = MaterialTheme.typography.bodyMedium, color = p.text)
                            if (row.was.isNotEmpty()) Text(row.was, style = MaterialTheme.typography.bodySmall, color = p.secondary)
                        }
                        Text(row.value, style = MaterialTheme.typography.bodyMedium, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, textAlign = TextAlign.End, color = if (row.some) p.text else p.secondary)
                    }
                }
            }
            section(key = "began") { Quiet("Counting since ${runCatching { LocalDate.parse(r.began).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG)) }.getOrDefault(r.began)}.") }
        }
    }
}

/** One bar a period, the one you're on in full color. Tapping another goes there. */
@Composable
private fun StatBars(r: Stats, one: StatRow, go: (Int) -> Unit) {
    val p = Triage.palette
    val most = one.bars.maxOrNull() ?: 0.0
    val n = minOf(one.bars.size, r.at.size, r.labels.size)
    Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 18.dp, bottom = 12.dp), verticalAlignment = Alignment.Bottom) {
        for (i in 0 until n) {
            val on = r.at[i] == r.back
            Column(
                Modifier.weight(1f).clickable { go(r.at[i]) }.clearAndSetSemantics { contentDescription = "${r.names.getOrElse(i) { "" }}, ${one.says.getOrElse(i) { "" }}"; selected = on; onClick { go(r.at[i]); true } },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(Modifier.height(118.dp).fillMaxWidth().padding(horizontal = 3.dp), contentAlignment = Alignment.BottomCenter) {
                    if (most > 0 && one.bars[i] > 0) Box(Modifier.fillMaxWidth().height((110 * one.bars[i] / most).coerceAtLeast(3.0).dp).background(if (on) p.accent else p.accent.copy(alpha = 0.4f)))
                }
                // every other one: twelve dates side by side don't fit a phone
                Text(if (n < 7 || (n - 1 - i) % 2 == 0) r.labels[i] else "", Modifier.padding(top = 5.dp).wrapContentWidth(unbounded = true), style = MaterialTheme.typography.labelSmall, color = if (on) p.text else p.secondary, maxLines = 1, softWrap = false, overflow = androidx.compose.ui.text.style.TextOverflow.Visible)
            }
        }
    }
}
