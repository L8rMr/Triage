package com.alenlvovich.triage.ui.skins.slumber

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.outlined.Notifications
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
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.StatusPill
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.theme.Triage

/** The case around everything: the name in beads between two round buttons, the page sunk below them, and the tabs. On a wide screen, the tray of pans at the left. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SlumberShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    val c = coat; val clips = rememberExtra(CLIPS)
    BoxWithConstraints(Modifier.fillMaxSize().vanity()) {
        val low = maxHeight < 480.dp; val side = s.tabs.isNotEmpty() && (low || maxWidth >= 600.dp); val typing = WindowInsets.isImeVisible
        val bare = s.route == "home" && !side; val under = !side && s.tabs.isNotEmpty() && !typing
        Column(Modifier.fillMaxSize().imePadding()) {
            CompositionLocalProvider(LocalOnCase provides true) { TopBar(s, side, low, clips && side && !low) }
            Row(Modifier.weight(1f).fillMaxWidth().let { if (under) it else it.navigationBarsPadding() }) {
                if (side) Tray(s, low, clips)
                Column(Modifier.weight(1f).fillMaxHeight().let { if (bare) it else it.padding(start = if (side) 14.dp else 10.dp, end = if (side) 16.dp else 10.dp, top = 2.dp, bottom = if (under) 8.dp else 12.dp).let { m -> if (side) m.sunk(26.dp) else m.sunk(34.dp, 34.dp, 30.dp, 30.dp) } }) {
                    if (!bare) Heading(s, side)
                    // a page of the app's own keeps 16 at the sides; the wide page's title stands at 24
                    val inset = side && s.route !in setOf("home", "heart", "tools", "space", "tool/space", "remote", "pdf")
                    Box(Modifier.weight(1f).fillMaxWidth().padding(horizontal = if (inset) 8.dp else 0.dp).consumeWindowInsets(WindowInsets.navigationBars), contentAlignment = Alignment.TopCenter) {
                        CompositionLocalProvider(LocalHoused provides true, LocalBare provides bare, LocalWide provides side) { page() }
                        StatusPill(s.status, Modifier.align(Alignment.TopCenter).padding(top = 6.dp))
                    }
                }
            }
            s.banner?.let { b ->
                Row(Modifier.fillMaxWidth().let { if (under) it else it.navigationBarsPadding() }.padding(start = 12.dp, end = 12.dp, bottom = 8.dp).background(Plum, RoundedCornerShape(24.dp)).padding(start = 18.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(b.text, Modifier.weight(1f).padding(vertical = 8.dp), color = Color.White, style = MaterialTheme.typography.bodySmall)
                    Text(b.act, Modifier.clip(CircleShape).clickable(role = Role.Button, onClick = b.run).heightIn(min = 48.dp).padding(horizontal = 14.dp, vertical = 14.dp), color = Color(0xFFFFB3D8), style = MaterialTheme.typography.titleSmall)
                }
            }
            if (under) Tabs(s)
        }
        // two clips hold a tablet's corners, clear of every control
        if (clips && side && !low) {
            Box(Modifier.align(Alignment.TopEnd).statusBarsPadding()) { Butterfly(60.dp, 18f, Modifier.offset(8.dp, (-8).dp)) }
            Box(Modifier.align(Alignment.BottomStart).navigationBarsPadding()) { Butterfly(52.dp, -28f, Modifier.offset((-6).dp, (-2).dp), lime = true) }
        }
    }
}

internal val Plum = Color(0xFF4A0B33)

// MARK: The bar

@Composable
private fun TopBar(s: ShellState, side: Boolean, low: Boolean, clip: Boolean) = Row(
    Modifier.fillMaxWidth().statusBarsPadding().padding(start = if (side) 14.dp else 10.dp, end = if (clip) 58.dp else if (side) 14.dp else 10.dp, top = if (low) 0.dp else if (side) 6.dp else 2.dp, bottom = if (low) 2.dp else if (side) 8.dp else 7.dp).heightIn(min = 48.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    val c = coat; val back = s.back; val face = s.computer; val t = MaterialTheme.typography
    val bell = face != null && s.route != "alerts"
    if (back != null) Box(Modifier.semantics { contentDescription = "Back" }) { SlumberIconButton(true, false, Modifier, back) { CaseIcon("back") } }
    else if (!side && bell) Bell(s)
    if (side) { Spacer(Modifier.width(8.dp)); Mark(); if (LocalDensity.current.fontScale < 1.5f) Text("Triage", Modifier.padding(start = 9.dp).clearAndSetSemantics {}, color = Color.White, style = t.headlineSmall.copy(shadow = androidx.compose.ui.graphics.Shadow(Color(0xFF7A0F4C), Offset(0f, 5f), 2f)), maxLines = 1) }
    Box(Modifier.weight(1f).padding(horizontal = 2.dp), contentAlignment = if (side) Alignment.CenterEnd else Alignment.Center) {
        if (face != null) Name(face, if (side) Modifier.widthIn(max = 420.dp).padding(end = 14.dp) else Modifier)
        else Edged(s.about ?: "", Modifier.padding(horizontal = 8.dp))
    }
    if (side && bell) Bell(s)
    if (face != null || s.help != null) HelpButton(s) { CaseIcon("help") }
    else if (!side) Spacer(Modifier.width(48.dp))
}

@Composable
private fun Bell(s: ShellState) = AlertsButton(s, badge = { n ->
    Box(Modifier.offset(5.dp, (-6).dp).background(if (coat.dark) coat.rasp else Color(0xFF7A0F4C), CircleShape).heightIn(min = 19.dp).widthIn(min = 19.dp).padding(horizontal = 5.dp), contentAlignment = Alignment.Center) { TabWord(if (n > 9) "9+" else "$n", MaterialTheme.typography.labelSmall, if (coat.dark) coat.onRasp else Color.White) }
}) { CaseIcon("alerts") }

/** A picture on one of the case's round buttons. */
@Composable
internal fun CaseIcon(name: String, side: Dp = 22.dp) = Icon(when (name) { "back" -> Icons.AutoMirrored.Filled.ArrowBack; "help" -> Icons.AutoMirrored.Outlined.HelpOutline; else -> Icons.Outlined.Notifications }, null, Modifier.size(side), tint = coat.softInk, name = name)

/** The computer: its name in letter beads, or in plain words when it doesn't fit or the beads are put away. It opens the list of computers. */
@Composable
private fun Name(f: ComputerFace, modifier: Modifier) {
    val c = coat; val beads = rememberExtra(BEADS); val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState()
    Column(modifier.then(f.swipe).clickable(touch, null, role = Role.Button, onClick = f.open).semantics(mergeDescendants = true) { contentDescription = f.said }.let { if (focus) it.background(c.pick.copy(alpha = 0.6f), RoundedCornerShape(12.dp)) else it }.heightIn(min = 48.dp).alpha(if (f.up) 1f else 0.55f), Arrangement.Center, Alignment.CenterHorizontally) {
        Beads(f.name, beads) {
            Row(Modifier.padding(horizontal = 6.dp).clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) { Edged(f.name, Modifier.weight(1f, fill = false)); Icon(Icons.Filled.ExpandMore, null, Modifier.padding(start = 3.dp).size(16.dp), tint = c.onCase, name = "down") }
        }
        // which of the connected computers is on screen
        if (f.count > 1) Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(4.dp)) { for (i in 0 until f.count) Box(Modifier.size(6.dp).background(if (i == f.at) c.onCase else c.onCase.copy(alpha = 0.35f), CircleShape)) }
    }
}

/** Plain bold words on the case, with an edge around the letters so they read over the glitter. */
@Composable
internal fun Edged(text: String, modifier: Modifier = Modifier) {
    val c = coat; val style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.ExtraBold); val pen = with(LocalDensity.current) { 4.dp.toPx() }
    Box(modifier) {
        Text(text, Modifier.clearAndSetSemantics {}, color = if (c.dark) c.case[2] else Color.White, style = style.copy(drawStyle = Stroke(pen, join = StrokeJoin.Round)), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(text, color = c.onCase, style = style, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/**
 * A name on a string: letters and digits are cubes in the six bead colors in turn, a space is a white round bead, anything
 * else a small one. From 22 (more with large text) down to 16 to fit the room; when even that's too wide, [plain].
 */
@Composable
internal fun Beads(name: String, on: Boolean, modifier: Modifier = Modifier, plain: @Composable () -> Unit) = BoxWithConstraints(modifier, contentAlignment = Alignment.Center) {
    val c = coat; val m = rememberTextMeasurer(64); val face = MaterialTheme.typography.headlineLarge.fontFamily; val d = LocalDensity.current
    val signs = name.trim().uppercase().toList(); val cubes = signs.count { it.isLetterOrDigit() }; val spaces = signs.count { it == ' ' }; val dots = signs.size - cubes - spaces
    fun wide(ends: Int) = cubes * 22f + spaces * 15f + dots * 10f + ends * 2 * 15f + (signs.size + ends * 2 - 1)         // at 22 a cube
    val top = 22f * d.fontScale.coerceIn(1f, 1.3f); val ends = if (maxWidth.value >= wide(2) * top / 22f) 2 else 1; val cube = minOf(top, (maxWidth.value - 1) / wide(ends) * 22f)
    if (!on || signs.isEmpty() || cube < 16f) { plain(); return@BoxWithConstraints }
    val k = cube / 22f; val letter = with(d) { (13f * k).dp.toSp() }
    Box(Modifier.clearAndSetSemantics {}.fillMaxWidth().height((cube + 4).dp).drawWithCache {
        val u = 1.dp.toPx() * k; val mid = this.size.height / 2; val plum = Color(0xFF7A0F4C); val ink = Color(0xFF3D0A2B); val drop = plum.copy(alpha = 0.22f)
        class Bead(val x: Float, val w: Float, val color: Color, val text: androidx.compose.ui.text.TextLayoutResult?)
        var x = (this.size.width - wide(ends) * u) / 2; var n = 0; val all = ArrayList<Bead>()
        fun add(w: Float, color: Color, t: androidx.compose.ui.text.TextLayoutResult? = null) { all.add(Bead(x, w * u, color, t)); x += (w + 1) * u }
        val rose = Color(0xFFFFD1E7); val sea = c.beads.getOrElse(3) { rose }; val leaf = c.beads.getOrElse(2) { rose }
        if (ends == 2) add(15f, rose); add(15f, sea)
        for (ch in signs) if (ch.isLetterOrDigit()) add(22f, c.beads[n++ % c.beads.size], m.measure(ch.toString(), TextStyle(color = ink, fontSize = letter, fontFamily = face, fontWeight = FontWeight.ExtraBold), maxLines = 1, softWrap = false)) else if (ch == ' ') add(15f, Color.White) else add(10f, rose)
        add(15f, leaf); if (ends == 2) add(15f, rose)
        val string = if (c.dark) Color(0xFFD9C3CF) else Color.White
        val faces = all.map { b ->
            if (b.text == null) { val r = b.w / 2; Brush.radialGradient(0f to Color.White, 0.2f to Color.White, 0.62f to b.color, 1f to lerp(b.color, plum, 0.3f), center = Offset(b.x + r * 0.7f, mid - r * 0.44f), radius = r * 1.5f) }
            else Brush.verticalGradient(listOf(Color.White, Color(0xFFF6E9F1)), mid - b.w / 2, mid + b.w / 2)
        }
        val shapes = all.map { b -> if (b.text == null) null else round(Rect(b.x, mid - b.w / 2, b.x + b.w, mid + b.w / 2), 6 * u).let { r -> listOf(r.path(), r.out(-0.75f * u).path(), round(Rect(b.x + 1.5f * u, mid + b.w / 2 - 6 * u, b.x + b.w - 1.5f * u, mid + b.w / 2 - 1.5f * u), 0f, 0f, 4.5f * u, 4.5f * u).path()) } }
        onDrawBehind {
            drawRect(plum.copy(alpha = 0.3f), Offset(0f, mid + u), Size(this.size.width, u)); drawRect(string, Offset(0f, mid - u), Size(this.size.width, 2 * u))
            all.forEachIndexed { i, b ->
                val s = shapes[i]
                if (s == null) { val o = Offset(b.x + b.w / 2, mid); drawCircle(drop, b.w / 2, o.copy(y = mid + 1.2f * u)); drawCircle(faces[i], b.w / 2, o) }
                else {
                    drawRoundRect(drop, Offset(b.x, mid - b.w / 2 + 1.5f * u), Size(b.w, b.w), androidx.compose.ui.geometry.CornerRadius(6 * u))
                    drawPath(s[0], faces[i]); drawPath(s[2], b.color.copy(alpha = 0.3f)); drawPath(s[1], b.color, style = Stroke(1.5f * u))
                    b.text?.let { t -> drawText(t, topLeft = Offset(b.x + (b.w - t.size.width) / 2, mid - t.size.height / 2f - 0.8f * u)) }
                }
            }
        }
    })
}

// MARK: Getting around

@Composable
private fun Tabs(s: ShellState) {
    val c = coat; val fill = candyFill()
    Box(Modifier.fillMaxWidth().drawWithCache {
        val at = round(Rect(0f, 0f, size.width, size.height + 40.dp.toPx()), 26.dp.toPx()); val body = at.path(); val rim = at.out(2.dp.toPx()).path()
        onDrawBehind { drawPath(rim, c.rim); drawPath(body, c.tabs) }
    }.navigationBarsPadding().padding(start = 6.dp, end = 6.dp, top = 8.dp, bottom = 8.dp), contentAlignment = Alignment.Center) {
        Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().selectableGroup()) {
            for (t in s.tabs) {
                val on = s.under == t; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
                val ink = if (on) MaterialTheme.colorScheme.onPrimary else c.dim
                Column(Modifier.weight(1f).padding(horizontal = 2.dp).heightIn(min = 52.dp).let { if (on) it.block(fill) else if (down || focus) it.background(c.pick, RoundedCornerShape(18.dp)) else it }.selectable(on, touch, null, role = Role.Tab) { s.go(t) }.padding(vertical = 4.dp), Arrangement.spacedBy(2.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                    Icon(t.icon, null, Modifier.size(25.dp), tint = ink, name = t.route)
                    TabWord(t.title, MaterialTheme.typography.labelSmall, ink)
                }
            }
        }
    }
}

private fun panOf(t: Pane) = when (t) { Pane.Home -> "home"; Pane.Files -> "files"; Pane.Remote -> "hardware"; Pane.Tools -> "tools"; Pane.Settings -> "settings"; else -> "heart" }

/** The desktop's tray of pans. On its side a phone has room for the pans alone. */
@Composable
private fun Tray(s: ShellState, low: Boolean, clips: Boolean) {
    val c = coat
    Column(Modifier.fillMaxHeight().width(if (low) 84.dp else 210.dp).padding(start = if (low) 12.dp else 14.dp, top = 2.dp, bottom = 12.dp).sunk(26.dp, fill = c.tray.copy(alpha = 0.88f)).let { if (low) it.verticalScroll(rememberScrollState()) else it }.padding(horizontal = if (low) 6.dp else 10.dp, vertical = 12.dp).selectableGroup(), Arrangement.spacedBy(4.dp), if (low) Alignment.CenterHorizontally else Alignment.Start) {
        for (t in s.tabs) {
            val on = s.under == t; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
            if (t == Pane.Settings && !low) Spacer(Modifier.weight(1f))
            Row(Modifier.let { if (low) it else it.fillMaxWidth() }.heightIn(min = 48.dp).drawWithCache {
                val at = round(Rect(Offset.Zero, size), size.height / 2); val body = at.path(); val pen = at.out(-1.25.dp.toPx()).path(); val drop = at.out(1.5.dp.toPx()).path()
                onDrawBehind {
                    if (on) { drawPath(drop, c.well.copy(alpha = 0.12f)); drawPath(body, if (c.dark) c.page else Color.White); drawPath(pen, c.rasp, style = Stroke(2.5.dp.toPx())) }
                    else if (down || focus) drawPath(body, c.pick)
                }
            }.selectable(on, touch, null, role = Role.Tab) { s.go(t) }.semantics { contentDescription = t.title }.padding(horizontal = 4.dp, vertical = 3.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Pan(IconSpec(t.icon, t.route), c.pan(panOf(t)), 35.dp, down = down)
                if (!low) Text(t.title, Modifier.clearAndSetSemantics {}, color = if (on) c.rasp else c.ink, style = MaterialTheme.typography.titleSmall)
            }
        }
        // the clip in the corner stays below Settings
        if (clips && !low) Spacer(Modifier.height(26.dp))
    }
}

/** Which page this is, whose it is when that isn't plain, its own buttons, and the small mirror. Home, Heart, and Remote open with words or a picture of their own. */
@Composable
private fun Heading(s: ShellState, side: Boolean) {
    val c = coat; val t = MaterialTheme.typography; val named = s.route != "home" && s.route != "heart" && s.route != "remote"
    val about = s.about?.takeIf { it != s.computer?.name }; val actions = s.actions; val large = LocalDensity.current.fontScale > 1.3f
    if (!named && actions == null) return
    Column(Modifier.fillMaxWidth().padding(start = if (side) 24.dp else 16.dp, end = if (side) 20.dp else 12.dp, top = if (side) 12.dp else 13.dp, bottom = 8.dp)) {
        Row(Modifier.fillMaxWidth().heightIn(min = if (actions != null) 48.dp else 36.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                if (named) Text(s.title, Modifier.semantics { heading() }, color = c.rasp, style = t.headlineLarge, maxLines = if (large) 3 else 2, overflow = TextOverflow.Ellipsis)
                if (named && about != null) Text(about, color = c.dim, style = t.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            actions?.invoke(this)
            if (side && !s.pulseInPage) PulseBar(s.heart, Modifier.padding(start = 16.dp).width(340.dp), s.openHeart)
        }
        if (!side && !s.pulseInPage) PulseBar(s.heart, Modifier.padding(top = 7.dp, bottom = 3.dp, end = 4.dp), s.openHeart)
    }
}

/** The state the bulbs and the line show: null with no live reading. */
internal fun level(h: HeartNow): Level? = if (h.live && h.bpm != null) Level.ofBpm(h.bpm) else null

/** The small mirror: the number, its word, and the line. */
@Composable
internal fun PulseBar(h: HeartNow, modifier: Modifier = Modifier, open: (() -> Unit)?) {
    val c = coat; val t = MaterialTheme.typography
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.let { if (open != null) it.clickable(remember { MutableInteractionSource() }, null, onClick = open) else it }.clearAndSetSemantics {}.heightIn(min = 44.dp).padding(end = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            h.number?.let { Text("$it", Modifier.padding(end = 10.dp), color = c.rasp, style = t.titleLarge, maxLines = 1) }
            Column {
                if (h.number != null) TabWord("bpm,", t.bodyMedium, c.ink)
                TabWord(h.word, t.bodyMedium.copy(fontWeight = FontWeight.ExtraBold), c.ink)
            }
        }
        Mirror(Modifier.weight(1f).height(44.dp), 16.dp, 4.dp, level = level(h)) { PulseButton(h, Modifier.fillMaxSize().ownLayer(), PulsePlace.Small, open) }
    }
}

/** On a page of the shell this is only the page's own color. Anywhere else (connecting, a shared file) it's the whole case, with one sheet in it. */
@Composable
internal fun SlumberBackdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) {
    val c = coat
    if (LocalBare.current) Box(modifier.fillMaxSize(), content = content)
    else if (LocalHoused.current) Box(modifier.fillMaxSize().ground(c.page), content = content)
    else Box(Modifier.fillMaxSize().vanity().safeDrawingPadding().padding(start = 10.dp, end = 10.dp, top = 6.dp, bottom = 10.dp).sunk(34.dp, 34.dp, 30.dp, 30.dp)) {
        CompositionLocalProvider(LocalHoused provides true) { Box(modifier.fillMaxSize().ground(), content = content) }
    }
}
