package com.alenlvovich.triage.ui.skins.win95

import androidx.compose.foundation.LocalIndication
import com.alenlvovich.triage.ui.theme.ground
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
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
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette

/**
 * August 1995: gray, beveled, sharp to the dot, and a black scope for the pulse. The phone is the same company's handheld.
 * Every line, letter, and icon is made of dots of one size (W95Draw.kt), so nothing is ever smoothed but the pulse.
 */
class Win95Skin : ClassicSkin("win95") {
    /** This screen's dots, for the few things asked for outside a composable. */
    private var screen = Density(2f)
    override val titlesInShell get() = true

    // the kit's good, busy, and warn are the scope's green, for the pulse alone; words need darker ones of the 16 colors
    override fun palette(dark: Boolean): Palette = (kit?.palette(false) ?: super.palette(false)).copy(good = Color(0xFF008000), heat = Maroon, warn = Maroon, onWarn = Color.White, stroke = Face, edge = Shadow, hint = Color.Black,
        track = Lit, cardStyle = CardStyle.Bevel)

    override fun type(p: Palette): Typography = letters(screen)
    private fun letters(d: Density): Typography {
        fun s(ep: Int, bold: Boolean = false) = d.letters(ep, bold)
        return Typography(displayLarge = s(24, true), displayMedium = s(24, true), displaySmall = s(24, true), headlineLarge = s(19, true), headlineMedium = s(19, true), headlineSmall = s(19, true),
            titleLarge = s(16, true), titleMedium = s(16, true), titleSmall = s(16, true), bodyLarge = s(16), bodyMedium = s(13), bodySmall = s(13), labelLarge = s(13), labelMedium = s(13), labelSmall = s(13))
    }
    override fun number(p: Palette, size: Float): TextStyle = screen.letters(if (size >= 40) 24 else 19, true)

    @Composable
    override fun Frame(content: @Composable () -> Unit) {
        val d = LocalDensity.current
        if (screen != d) screen = d
        MaterialTheme(MaterialTheme.colorScheme, MaterialTheme.shapes, remember(d) { letters(d) }) {
            CompositionLocalProvider(LocalIndication provides Turned, LocalTextSelectionColors provides TextSelectionColors(Navy, Navy.copy(alpha = 0.35f)), content = content)
        }
    }

    // the trace is the scope's green whatever the news (the word changes); a color for words on white is the darker one
    override fun pulseInk(p: Palette, level: Level) = p.good
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val c = when (color) { p.good -> Trace; p.secondary -> Shadow; else -> color }
        return when (place) {
            PulsePlace.Small -> PulseLook(c, width = 1.25f, old = 1f, gap = 6f, dot = 0f, base = 0.76f, top = 0.08f, speed = 48f, ends = 0f)
            PulsePlace.Page -> PulseLook(c, width = 1.75f, old = 1f, gap = 12f, dot = 0f, base = 0.75f, top = 0.1f, speed = 84f, ends = 0f)
            PulsePlace.Monitor -> PulseLook(c, width = 1.75f, old = 1f, gap = 14f, dot = 0f, base = 0.74f, top = 0.1f, speed = 96f, ends = 0f)
        }
    }

    override fun deck(p: Palette) = Deck(p.bg, Face, Shadow, Face, Color.Black, Color.Black, Color.White, Color.Black, 0f,
        face = { on -> if (on) { bevel(Bevel.Pressed, Face); val e = 2f * dot; drawRect(dither(dot), Offset(e, e), Size(size.width - 2 * e, size.height - 2 * e)) } else bevel(Bevel.Button, Face) },
        well = { bevel(Bevel.Field, Face) }, words = screen.letters(13, most = 1.15f))

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = W95Shell(s, page)
    @Composable override fun Home(s: HomeState) = W95Home(s)
    @Composable override fun Heart(s: HeartState) = W95Heart(s)
    @Composable override fun Tools(s: ToolsState) = W95Tools(s)
    @Composable override fun Space(s: SpaceState) = W95Space(s)

    // MARK: Surfaces and words

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Face), content = content)
    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = modifier.well(first, last)
    @Composable override fun Scrolled(at: ScrollableState, modifier: Modifier, content: @Composable () -> Unit) = W95Scrolled(at, modifier, content)
    @Composable override fun code(style: TextStyle): TextStyle { val d = LocalDensity.current; return remember(d, style.fontSize) { d.letters(if (style.fontSize < d.letters(16).fontSize) 13 else 16, fixed = true) } }

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val caption = LocalCaption.current
        // a sheet's title is its window's own
        if (kind == TitleKind.Sheet && caption != null) { SideEffect { caption.value = text }; return }
        if (kind == TitleKind.Sheet) Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp)) { Pix("warning", 32); Text(text, Modifier.weight(1f).semantics { heading() }, style = type(19, true), color = Color.Black) }
        else Text(text, modifier.semantics { heading() }, style = type(19, true), color = Color.Black)
    }

    /** A list's name ends in a colon. */
    @Composable
    override fun Label(text: String, modifier: Modifier) = Text(if (text.isEmpty() || text.last() in ":?.!" || '·' in text) text else "$text:", modifier.semantics { heading() }, style = type(16), color = Color.Black)

    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) =
        if (card) GroupBox(title, modifier, side = 0.dp, low = 4.dp, content = content) else GroupBox(title, modifier, side = 10.dp, low = 10.dp) { Column(verticalArrangement = Arrangement.spacedBy(8.dp), content = content) }

    @Composable
    override fun Divider(modifier: Modifier) = when (LocalGround.current) {
        // in a list the line runs from edge to edge, whatever its row keeps clear
        Ground.Well -> Box(modifier.fillMaxWidth().height(LocalDensity.current.dots(1)).drawBehind { drawRect(Face, Offset(-size.width, 0f), Size(size.width * 3, size.height)) })
        Ground.Face -> Etch(modifier)
        Ground.Menu -> Etch(modifier.padding(horizontal = 2.dp, vertical = 4.dp))
    }

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        rows.forEachIndexed { i, (icon, text) -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Icon(if (icon.name == "play") IconSpec(icon.vector, "settings") else icon, null, Modifier.size(LocalDensity.current.dots(16)), Color.Black); Text(text, style = type(16, i == 0), color = Color.Black) } }
    }

    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Scope(h, 34.dp, PulsePlace.Small, modifier.padding(horizontal = 8.dp, vertical = 6.dp), side = true, open = open)

    /** Black arrows and ticks are drawn, not pictures; the rest come from the kit, dot for dot. In a menu only a tick shows. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val spoken = if (said == null) modifier else modifier.semantics { contentDescription = said; role = Role.Image }
        val glyph = when (i.vector.name.substringAfterLast('.')) {
            "KeyboardArrowRight", "ChevronRight" -> Pic.right; "ExpandMore", "ArrowDropDown", "KeyboardArrowDown", "UnfoldMore" -> Pic.down; "ExpandLess", "KeyboardArrowUp" -> Pic.up
            "ArrowUpward" -> if (said == "up") Pic.up else null     // sent, not a folder up
            "Check" -> Pic.tick; "Close", "Clear" -> Pic.cross; else -> null
        }
        if (LocalGround.current == Ground.Menu && glyph !== Pic.tick) return
        val name = i.name
        if (glyph != null) Box(spoken.size(24.dp), contentAlignment = Alignment.Center) { Glyph(glyph, n = if (glyph === Pic.cross) 1 else 2) }
        else if (name == null || com.alenlvovich.triage.ui.skin.Kit.picture("win95", "icons/$name.png") == null) super.Icon(IconSpec(i.vector, null), said, modifier, if (tint == Color.Unspecified) Color.Black else tint)
        else Box(spoken.size(32.dp).drawBehind { icon(name) })
    }

    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = GroupBox("", modifier) { NeedLines(n) }
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = W95Level(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = W95Meter(m, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = W95Progress(fraction, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = W95Spinner(modifier)

    @Composable
    override fun Empty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().heightIn(min = 72.dp).padding(16.dp), Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Text(title, style = type(16).copy(textAlign = TextAlign.Center), color = Color.Black)
        line?.let { Text(it, style = type(13).copy(textAlign = TextAlign.Center), color = Color.Black) }
    }

    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = W95Note(text, act, modifier, run)

    // MARK: Controls

    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = W95Button(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = W95IconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = W95Round(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = W95Check(ToggleableState(on), enabled, if (change == null) modifier.padding(end = 8.dp) else modifier, change?.let { c -> { c(!on) } }, Role.Switch)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = W95Check(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = W95Radio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = W95Choice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = W95Chip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = W95Slider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = W95Field(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = W95Search(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = W95Menu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = W95MenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = W95Dialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = W95Sheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = W95Cover(c, content)
}
