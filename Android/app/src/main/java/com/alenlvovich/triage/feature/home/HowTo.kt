package com.alenlvovich.triage.feature.home

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Guide
import com.alenlvovich.triage.core.GuideEntry
import com.alenlvovich.triage.core.GuideWalk
import com.alenlvovich.triage.feature.tools.FooterText
import com.alenlvovich.triage.feature.tools.RowDivider
import com.alenlvovich.triage.feature.tools.RowPad
import com.alenlvovich.triage.feature.tools.ToolList
import com.alenlvovich.triage.feature.tools.rows
import com.alenlvovich.triage.feature.tools.words
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Triage

/** A screen's title, and what it does in a sentence, for the shell's Help button (helpTip(_:) on the iPhone). */
@Composable
fun HelpBar(title: String?, help: String, actions: (@Composable androidx.compose.foundation.layout.RowScope.() -> Unit)? = null) = TitleBar(title, help, actions = actions)

/** Settings › Help: everything Triage can do from here. Tap one to go there. */
@Composable
fun HowToScreen() {
    val w = words()
    val guide = GuideWalk.guide
    var query by rememberSaveable { mutableStateOf("") }
    val fresh = remember { guide.newSince(GuideWalk.seen ?: Guide.BEFORE, GuideWalk.version) }
    val lately = remember { guide.newSince("1.1.19", GuideWalk.version) }
    LaunchedEffect(Unit) { GuideWalk.markRead() }
    fun fits(e: GuideEntry, s: String): Boolean {
        val all = Guide.words("${e.title} ${e.what} $s ${e.how.joinToString(" ")}", w)
        return query.split(' ').filter { it.isNotBlank() }.all { all.contains(it, ignoreCase = true) }
    }
    val shown = guide.sections.map { (t, l) -> t to l.filter { fits(it, t) } }.filter { it.second.isNotEmpty() }
    TitleBar("How to use Triage")
    ThemeBackdrop {
        ToolList {
            item(key = "top") {
                Column(Modifier.fillMaxWidth().padding(bottom = 18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        val n = fresh.ifEmpty { lately }
                        Button({ GuideWalk.quick() }) { Text("Quick Tour") }
                        if (n.isNotEmpty()) OutlinedButton({ GuideWalk.news(n) }) { Text("What's New") }
                    }
                    SearchField(query, { query = it }, "Find a feature")
                }
            }
            for ((title, items) in shown) rows(items, { "$title/${it.id}" }, Guide.words(title, w), headerKey = "s:$title") { e -> GuideRow(e, e in fresh) }
            if (shown.isEmpty()) item(key = "none") { FooterText("Nothing by that name. Try fewer letters.") }
            item(key = "foot") { FooterText("Touch and hold one to copy a link to it.") }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun GuideRow(e: GuideEntry, new: Boolean) {
    val w = words()
    val p = Triage.palette
    val clip = LocalClipboardManager.current
    val ctx = androidx.compose.ui.platform.LocalContext.current
    Row(
        Modifier.combinedClickable(onClickLabel = if (e.opens) "Open" else null, onLongClickLabel = "Copy link", onLongClick = {
            clip.setText(AnnotatedString(e.link))
            android.widget.Toast.makeText(ctx, "Link copied", android.widget.Toast.LENGTH_SHORT).show()
        }) { if (e.opens) GuideWalk.want.value = e.id }.then(RowPad),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(Guide.words(e.title, w), Modifier.weight(1f, fill = false), style = MaterialTheme.typography.bodyLarge, color = p.text)
                if (new) Text("New", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.accent)
            }
            Text(Guide.words(e.what, w), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            e.how.forEachIndexed { i, h -> Text((if (e.how.size > 1) "${i + 1}. " else "") + Guide.words(h, w), style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        }
        if (e.opens) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = p.secondary, name = "forward")
    }
}

/** The tour's card, over the real pages, in the look you're wearing. */
@Composable
fun GuideCard(modifier: Modifier = Modifier) {
    val now by GuideWalk.now.collectAsState()
    val w = words()
    val p = Triage.palette
    val stop = now.offer ?: now.stops.getOrNull(now.at)
    var last by remember { mutableStateOf(now) }
    if (stop != null) last = now
    AnimatedVisibility(stop != null, modifier.padding(horizontal = 14.dp, vertical = 14.dp), enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
        val s = last.offer ?: last.stops.getOrNull(last.at) ?: return@AnimatedVisibility
        val end = last.at == last.stops.lastIndex
        val shape = RoundedCornerShape(p.radius.dp)
        Column(Modifier.widthIn(max = 480.dp).fillMaxWidth().background(p.bg, shape).background(p.card, shape).border(1.5.dp, p.accent, shape).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(Guide.words(s.title, w), Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                if (last.offer == null) Text("${last.at + 1} of ${last.stops.size}", style = MaterialTheme.typography.labelMedium, color = p.secondary)
            }
            Text(Guide.words(s.what, w), style = MaterialTheme.typography.bodyMedium, color = p.text)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.End), verticalAlignment = Alignment.CenterVertically) {
                if (last.offer != null) {
                    OutlinedButton({ GuideWalk.end() }) { Text("Not Now") }
                    Button({ GuideWalk.accept() }) { Text("Show Me") }
                } else {
                    if (!end) TextButton({ GuideWalk.end() }) { Text("Skip") }
                    if (last.at > 0) OutlinedButton({ GuideWalk.step(-1) }) { Text("Back") }
                    Button({ if (end) GuideWalk.end() else GuideWalk.step(1) }) { Text(if (end) "Done" else "Next") }
                }
            }
        }
    }
}
