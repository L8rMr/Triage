package com.alenlvovich.triage.ui.skins.aqua

import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TabWord

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AquaShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().striped().ground()) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty()
        Column(Modifier.fillMaxSize().imePadding()) {
            AquaBar(s.title, about = s.about, left = {
                if (s.back != null) BarButton(s.back, said = "Back", back = true) { Text(if (s.under != null && s.under.title != s.title) s.under.title else "Back") }
                else s.computer?.let { Machine(it) }
            }, right = {
                s.actions?.let { a -> Row { a() } }
                if (s.computer != null || s.help != null) Row(Modifier.drawBehind {
                    val t = 7.dp.toPx(); inset(0f, t, 0f, t) { barKey(0f, false) }
                    if (s.computer != null && s.here != null) drawRect(hex(0x263B57), Offset(size.width / 2, t), Size(1.dp.toPx(), size.height - 2 * t))
                }) {
                    if (s.computer != null && s.here != null) AlertsButton(s, Modifier.size(42.dp, 44.dp), badge = { Badge(it) }) { androidx.compose.material3.Icon(Icons.Filled.Notifications, null, Modifier.size(20.dp), tint = Color.White) }
                    HelpButton(s, Modifier.size(42.dp, 44.dp)) { Text("?", style = MaterialTheme.typography.titleLarge.raised(), color = Color.White) }
                }
            })
            if (!s.pulseInPage) AquaStrip(s.heart, Modifier, s.openHeart)
            Row(Modifier.weight(1f)) {
                if (side) SideTabs(s)
                Box(Modifier.weight(1f).fillMaxHeight().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    page()
                    s.status?.let { Box(Modifier.align(Alignment.TopCenter).padding(top = 6.dp)) { AquaNote(it, null, Modifier) {} } }
                }
            }
            s.banner?.let { b -> Row(Modifier.fillMaxWidth().blueBar().padding(start = 14.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) { Text(b.text, Modifier.weight(1f), style = MaterialTheme.typography.labelMedium.raised(), color = Color.White); BarButton(b.run) { Text(b.act) } } }
            if (!side && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) Tabs(s) else if (side || s.tabs.isEmpty()) Box(Modifier.fillMaxWidth().background(Color.Black).navigationBarsPadding())
        }
    }
}

/** Black behind the clock, then the blue bar: something at the left, the name in the middle, something at the right. */
@Composable
internal fun AquaBar(title: String, about: String? = null, left: @Composable () -> Unit, right: (@Composable RowScope.() -> Unit)? = null) = CompositionLocalProvider(LocalOnBar provides true, LocalContentColor provides Color.White) {
    Layout({
        Box { left() }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(title, Modifier.semantics { heading() }, style = (if (about == null) MaterialTheme.typography.headlineLarge else MaterialTheme.typography.titleMedium).raised(), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            about?.let { Text(it, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal).raised(), color = hex(0xE4EBF4), maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
        Row(verticalAlignment = Alignment.CenterVertically) { right?.invoke(this) }
    }, Modifier.fillMaxWidth().background(Color.Black).statusBarsPadding().blueBar().padding(horizontal = 6.dp)) { m, c ->
        val loose = c.copy(minWidth = 0, minHeight = 0); val gap = 8.dp.roundToPx()
        val r = m[2].measure(loose); val l = m[0].measure(loose.copy(maxWidth = (c.maxWidth - r.width - gap).coerceAtLeast(0)))
        // the name sits in the middle of the bar when it fits there, else between its neighbors; with no room left it goes
        val room = c.maxWidth - l.width - r.width - 2 * gap
        // larger words draw in a little before they lose a letter
        val t = m[1].measure(loose.copy(maxWidth = (room.coerceAtLeast(0) / 0.7f).toInt())); val k = if (t.width > room && room > 0) room.toFloat() / t.width else 1f; val wide = (t.width * k).toInt()
        val h = maxOf(44.dp.roundToPx(), l.height, r.height, t.height)
        layout(c.maxWidth, h) {
            l.place(0, (h - l.height) / 2); r.place(c.maxWidth - r.width, (h - r.height) / 2)
            val mid = (c.maxWidth - wide) / 2
            if (room > 40.dp.roundToPx()) t.placeWithLayer(mid.coerceIn(l.width + gap, maxOf(l.width + gap, c.maxWidth - r.width - gap - wide)), (h - t.height) / 2) { scaleX = k; scaleY = k; transformOrigin = TransformOrigin(0f, 0.5f) }
        }
    }
}

/** The computer's name on the bar. */
@Composable
private fun Machine(c: ComputerFace) = BarButton(c.open, Modifier.then(c.swipe), c.said) {
    Canvas(Modifier.size(17.dp, 14.dp)) {
        val u = size.width / 17
        drawRect(Color.White, Offset(3.8f * u, 1.8f * u), Size(9.4f * u, 7f * u), style = Stroke(1.6f * u))
        drawPath(Path().apply { moveTo(0.5f * u, 11 * u); lineTo(16.5f * u, 11 * u); lineTo(15.5f * u, 13 * u); lineTo(1.5f * u, 13 * u); close() }, Color.White)
    }
    Text(c.name, Modifier.padding(horizontal = 6.dp).widthIn(max = 150.dp), maxLines = 1, overflow = TextOverflow.Ellipsis)
    if (!c.up) AquaSpinner(Modifier.size(13.dp))
    if (c.count > 1) Text("${c.at + 1}/${c.count}", Modifier.padding(end = 5.dp), style = MaterialTheme.typography.labelSmall)
    Canvas(Modifier.size(9.dp, 6.dp)) { drawPath(Path().apply { lineTo(size.width, 0f); lineTo(size.width / 2, size.height); close() }, Color.White) }
}

/** Red gel with a white rim. */
@Composable
internal fun Badge(n: Int) = Box(Modifier.offset(3.dp, (-3).dp).heightIn(min = 20.dp).widthIn(min = 20.dp).background(Color.White, CircleShape).padding(2.dp).background(Brush.verticalGradient(*Aq.badge), CircleShape).padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
    Text(if (n > 9) "9+" else "$n", style = MaterialTheme.typography.labelSmall, color = Color.White, maxLines = 1)
}

/** The display as a strip under the bar: the pulse on every page. [open] null: only a picture. */
@Composable
internal fun AquaStrip(h: HeartNow, modifier: Modifier, open: (() -> Unit)?) = Row(modifier.fillMaxWidth().glass(false).let { m -> if (open == null) m else m.clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClickLabel = "Open Heart", onClick = open) }.heightIn(min = 34.dp).padding(end = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
    PulseButton(h, Modifier.weight(1f).height(33.dp).ownLayer(), open = open)
    Text(buildAnnotatedString { append(h.word); h.number?.let { append(", "); pushStyle(SpanStyle(fontWeight = FontWeight.Bold)); append("$it"); pop(); append(" bpm") } }, style = MaterialTheme.typography.bodySmall, color = Aq.ink, maxLines = 1)
    if (open != null) Chev(hex(0x46532F))
}


/** The tab pictures: solid shapes in blue or gray metal, 30 by 31. */
private val Shapes = mapOf(
    "home" to "M3 14L15 4l12 10-2 2.3-1.5-1.2V26h-6v-7h-5v7h-6V15.1L5 16.3z", "files" to "M3 8c0-1 .7-1.7 1.7-1.7h7l2 2.7H25.3c1 0 1.7.7 1.7 1.7v12.6c0 1-.7 1.7-1.7 1.7H4.7c-1 0-1.700-.7-1.700-1.7z",
    "remote" to "M4.5 5h21c1 0 1.500.5 1.500 1.500v13c0 1-.5 1.500-1.500 1.500H17v2.500h4V26H9v-2.500h4V21H4.500c-1 0-1.500-.5-1.500-1.500v-13C3 5.500 3.500 5 4.500 5zm1.300 2.800v10.400h18.400V7.800z",
    "tools" to "M8.500 3.500v5l3 1.500 2.800-2.200V3.300c3.700 1 5.700 5 4.300 8.500l8 8c2.600 2.600-1.400 6.600-4 4l-8-8C10.500 17.500 5.700 15 5.200 10.500 5 7.500 6.300 5 8.500 3.500zM4.300 23.500l5.200-5.300 2.300 2.300-5.300 5.200c-1.700 1.500-3.700-.7-2.200-2.200z",
    "settings" to "M13 3h4l.7 3.300 2.200.9 2.900-1.800 2.800 2.800-1.800 2.900.9 2.200L28 14v4l-3.300.7-.9 2.200 1.800 2.900-2.800 2.800-2.900-1.800-2.200.9L17 29h-4l-.7-3.300-2.200-.9-2.900 1.800-2.800-2.800 1.800-2.900-.9-2.200L2 18v-4l3.300-.7.9-2.200-1.800-2.900 2.800-2.800 2.900 1.800 2.200-.9zM15 11.500a4.500 4.500 0 1 0 0 9 4.500 4.500 0 0 0 0-9z",
)

@Composable
private fun TabArt(route: String, on: Boolean, tall: Dp) {
    val shape = remember(route) { PathParser().parsePathString(Shapes[route] ?: Shapes.getValue("home")).toPath().apply { fillType = PathFillType.EvenOdd } }
    Canvas(Modifier.size(tall)) { val k = size.height / 31; scale(k, k, Offset.Zero) { drawPath(shape, if (on) Brush.verticalGradient(0f to hex(0xE3F3FF), .5f to hex(0x7DBDF5), .52f to hex(0x3E90E4), 1f to hex(0x8FD0FF), startY = 3f, endY = 27f) else Brush.verticalGradient(listOf(hex(0xC4C4C4), hex(0x6F6F6F)), startY = 3f, endY = 27f)) } }
}

@Composable
private fun TabButton(t: Pane, on: Boolean, modifier: Modifier, go: () -> Unit) = Column(modifier.clip(RoundedCornerShape(4.dp)).let { if (on) it.background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.12f)))) else it }.selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab, onClick = go).padding(top = 2.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    TabArt(t.route, on, if (LocalDensity.current.fontScale > 1.1f) 27.dp else 30.dp)      // larger words need the room
    TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontSize = 11.sp, lineHeight = 13.sp), if (on) Color.White else hex(0xA8A8A8))
}

/** Black glass: lighter in its upper half. */
@Composable
private fun Tabs(s: ShellState) = Row(Modifier.fillMaxWidth().drawBehind {
    drawRect(Color.Black); val u = 1.dp.toPx()
    drawRect(Brush.verticalGradient(listOf(hex(0x3A3A3A), hex(0x1B1B1B)), endY = 25.dp.toPx()), size = Size(size.width, 25.dp.toPx())); drawRect(hex(0x5A5A5A), Offset(0f, u), Size(size.width, u))
}.navigationBarsPadding().padding(horizontal = 3.dp, vertical = 2.dp).selectableGroup()) { for (t in s.tabs) TabButton(t, s.under == t, Modifier.weight(1f).padding(horizontal = 1.dp).height(48.dp)) { s.go(t) } }

@Composable
private fun SideTabs(s: ShellState) = Column(Modifier.fillMaxHeight().width(84.dp).background(Brush.horizontalGradient(listOf(hex(0x3A3A3A), hex(0x141414)))).padding(6.dp).selectableGroup(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
    // on a phone on its side they share what height there is, so the last one is never cut
    for (t in s.tabs) TabButton(t, s.under == t, Modifier.fillMaxWidth().weight(1f, fill = false).height(54.dp)) { s.go(t) }
}
