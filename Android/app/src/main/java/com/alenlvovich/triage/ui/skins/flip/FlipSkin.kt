package com.alenlvovich.triage.ui.skins.flip

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.PulseLook
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.ClassicSkin
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.Deck
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.Extra
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/**
 * Flip: a see-through phone from the spring of 2001 that opens on a hinge, a bright screen above and keys below. One rule
 * holds it together: shine belongs to plastic, and the screen is flat, drawn in one outline of ink. Pearl keys never
 * change; lit keys change with the page. Four faceplates, each with its own light.
 */
class FlipSkin : ClassicSkin("flip") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    override val extras get() = listOf(
        Extra("feel", "Feel the Pulse", "Hold the pulse to feel each beat."),
        Extra(STRAP, "The Strap", "A bead for each reading, and a little face, beside the keys on Home. A bead past its mark swells."),
        Extra(PARTS, "Show the Parts Inside", "Off makes the plastic solid."),
    )

    /** Words are ink. The bright colors are for fills and for the dark wells, never for words on the screen. */
    override fun palette(dark: Boolean): Palette {
        val p = kit?.palette(dark) ?: return super.palette(dark); val c = Plates.coat(dark)
        return p.copy(bg = c.lcd, card = c.paper, stroke = c.rule, line = c.rule, text = c.ink, secondary = c.soft, hint = c.soft, accent = c.ink, onAccent = c.lcd, good = c.ink, heat = c.ink, edge = c.ink, track = c.rule,
            warn = if (dark) Color(0xFFFF9A94) else Red, onWarn = if (dark) c.print else Color.White, pick = c.pick, onPick = c.ink, side = c.lcd, radius = 12f)
    }

    override fun type(p: Palette): Typography {
        val face = kit?.font("body")
        fun s(size: Float, line: Int, weight: Int = 500, space: Float = 0f) = TextStyle(fontFamily = face, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(weight), letterSpacing = space.sp)
        return Typography(
            displayLarge = s(56f, 58, 800, -1f), displayMedium = s(46f, 48, 800, -1f), displaySmall = s(32f, 36, 800),
            headlineLarge = s(24f, 29, 800), headlineMedium = s(22f, 27, 800), headlineSmall = s(22f, 27, 800),
            titleLarge = s(20f, 26, 800), titleMedium = s(15f, 20, 800), titleSmall = s(15f, 20, 700),
            bodyLarge = s(16f, 22), bodyMedium = s(15f, 20), bodySmall = s(14f, 18),
            labelLarge = s(15f, 19, 700), labelMedium = s(13f, 16, 500), labelSmall = s(12f, 14, 700),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = kit?.font("number"), fontWeight = FontWeight.ExtraBold, fontSize = size.sp, lineHeight = (size * 1.02f).sp, letterSpacing = (-size * 0.02f).sp, fontFeatureSettings = "tnum")
    @Composable override fun code(style: TextStyle) = style.copy(fontFamily = kit?.font("mono"))

    override fun pulseInk(p: Palette, level: Level) = Plates.coat(p.dark).light(level)
    /** Early color screens were slow: the last sweep lingers, faint, until the new one gets there. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val c = Plates.coat(p.dark)
        val look = PulseLook(color, old = 0.3f, dot = 1.5f, ends = 0f, ahead = color.copy(alpha = 0.38f).let { a -> Color(c.well.red + (color.red - c.well.red) * a.alpha, c.well.green + (color.green - c.well.green) * a.alpha, c.well.blue + (color.blue - c.well.blue) * a.alpha) }, halo = color, base = 0.76f, top = 0.1f)
        return when (place) {
            PulsePlace.Small -> look.copy(width = 2f, gap = 9f, speed = 100f)
            PulsePlace.Page -> look.copy(width = 2.5f, gap = 11f, speed = 112f)
            PulsePlace.Monitor -> look.copy(width = 3f, gap = 14f, speed = 150f)
        }
    }

    /** Remote's keys and pad are pearl, on the plastic. */
    override fun deck(p: Palette): Deck {
        val c = Plates.coat(p.dark)
        fun androidx.compose.ui.graphics.drawscope.DrawScope.cap(on: Boolean, corner: Float) {
            val d = 1.dp.toPx(); val r = CornerRadius(minOf(corner.dp.toPx(), size.minDimension / 3))
            drawRoundRect(c.deep.copy(alpha = 0.42f), Offset(0f, 2 * d), size, r)
            if (on) drawRoundRect(c.accent, cornerRadius = r) else {
                drawRoundRect(Color(0xFFF1ECF4), cornerRadius = r)
                clipPath(Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), r)) }) {
                    drawRect(Brush.linearGradient(0f to Color.White, 0.45f to Color.White.copy(alpha = 0f), start = Offset.Zero, end = Offset(size.width, size.height)))
                    drawRect(Brush.radialGradient(listOf(Color(0xFFC8ECF0).copy(alpha = 0.7f), Color(0x00C8ECF0)), Offset(0f, size.height), size.maxDimension * 0.6f)); drawRect(Brush.radialGradient(listOf(Color(0xFFFFD6E2).copy(alpha = 0.7f), Color(0x00FFD6E2)), Offset(size.width, size.height), size.maxDimension * 0.6f))
                }
            }
            drawRoundRect(c.deep.copy(alpha = 0.62f), Offset(d / 2, d / 2), Size(size.width - d, size.height - d), r, style = Stroke(d))
        }
        return Deck(Color.Transparent, Color(0xFFF1ECF4), c.deep, Color(0xFFF1ECF4), c.print, c.print, c.accent, c.print, 22f, face = { on -> cap(on, 11f) }, well = { cap(false, 22f) })
    }

    @Composable override fun Frame(content: @Composable () -> Unit) { DaylightBars(); content() }
    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = FlipShell(s, page)
    /** Home and Remote bring their own screens; the rest are shown on the shell's. */
    @Composable override fun Page(route: String, page: @Composable () -> Unit) = when (route) {
        "home" -> CompositionLocalProvider(LocalBare provides true) { page() }
        "remote" -> RemoteCase { page() }
        else -> page()
    }
    @Composable override fun Home(s: HomeState) = FlipHome(s)
    @Composable override fun Heart(s: HeartState) = FlipHeart(s)
    @Composable override fun Tools(s: ToolsState) = FlipTools(s)
    @Composable override fun Space(s: SpaceState) = FlipSpace(s)
    @Composable override fun Own() = Faceplates()

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = FlipBackdrop(modifier, content)
    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = modifier.onScreen(first, last)
    @Composable override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge)
    @Composable override fun Label(text: String, modifier: Modifier) = FlipHeading(text, modifier)
    @Composable override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth()) {
        if (title.isNotEmpty()) FlipHeading(title, Modifier.padding(bottom = if (card) 2.dp else 8.dp))
        if (card) Column(surface(Modifier.fillMaxWidth(), first = true, last = true), content = content) else Column(verticalArrangement = Arrangement.spacedBy(8.dp), content = content)
    }
    @Composable override fun Scrolled(at: ScrollableState, modifier: Modifier, content: @Composable () -> Unit) = Box(modifier.scrollMark(at)) { content() }
    @Composable override fun Divider(modifier: Modifier) {
        val c = coat.rule
        // from side to side of the screen, however far in it was asked for
        Box(modifier.fillMaxWidth().height(2.dp).drawBehind { val wide = size.width > 260.dp.toPx(); dotted(c, size.height / 2, if (wide) -72.dp.toPx() else 0f, size.width + if (wide) 34.dp.toPx() else 0f) })
    }
    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(11.dp)) {
        for ((i, t) in rows) Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) { Icon(i, null, Modifier.size(25.dp), Triage.palette.text); Text(t, color = Triage.palette.text, style = MaterialTheme.typography.bodyLarge) }
    }
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = RemoteStrip(h, modifier, open)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = FlipNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = FlipLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) {
        val c = coat; val p = Triage.palette
        FlipBar(m.fraction, if (m.stress >= 0.75) c.melon else if (m.stress >= 0.6) c.peach else m.color?.let { if (it.copy(alpha = 1f) == p.text) c.peach else it } ?: c.aqua, modifier, m.mark)
    }
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = if (fraction == null) BusyDots(modifier) else FlipBar(fraction.toDouble(), coat.leaf, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = BusyDots(modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = Row(modifier.fillMaxWidth().padding(vertical = 16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Icon(IconSpec(Icons.Filled.Search, "forgotten"), null, Modifier.size(38.dp), Triage.palette.text)
        Column { Text(title, color = Triage.palette.text, style = MaterialTheme.typography.titleMedium); line?.let { Text(it, color = Triage.palette.secondary, style = MaterialTheme.typography.bodySmall) } }
    }
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = FlipNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = FlipButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = FlipIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = FlipRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = FlipSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = FlipCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = FlipRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = FlipChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = FlipChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = FlipSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = FlipField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = FlipField(com.alenlvovich.triage.ui.skin.searchSpec(text, hint, set, go, 22.dp), modifier.fillMaxWidth())
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = FlipMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = FlipMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = FlipDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = FlipSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = FlipCover(c, content)
}
