package com.alenlvovich.triage.ui.skins.rpg

import androidx.compose.foundation.LocalIndication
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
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
import com.alenlvovich.triage.ui.skin.searchSpec
import com.alenlvovich.triage.ui.theme.Palette
import kotlin.math.roundToInt

/**
 * Save Point: 1994, the menu of a role-playing game from a small studio of our own. The computer leads the party, every
 * page is a window with a brass frame, and all of them look out on one sky. The hand is on what you'd press next, and
 * something you can take back is a save point. Every edge sits on a pixel of 2 dp (RpgDraw.kt); only the pulse is smooth.
 */
class RpgSkin : ClassicSkin("rpg") {
    /** This screen's dots, for the few things asked for outside a composable. */
    private var screen = Density(2f)
    override val titlesInShell get() = true
    override val iconsFromKit get() = true

    override fun palette(dark: Boolean): Palette = (kit?.palette(true) ?: super.palette(true)).copy(hint = Sp.gold, edge = Sp.edge, stroke = Sp.line, line = Sp.line, track = Sp.ink, pick = Color(0xFF39398C), onPick = Sp.gold)

    override fun type(p: Palette): Typography = letters(screen)
    private fun letters(d: Density): Typography {
        val m = d.main(); val s = d.small()
        return Typography(m, m, m, m, m, m, m, s, s, s, s, s, s, s, s)
    }
    override fun number(p: Palette, size: Float): TextStyle = screen.main()

    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        PulsePlace.Small -> PulseLook(color, width = 1.8f, old = 0.45f, gap = 12f, dot = 1f, base = 0.76f, top = 0.1f, speed = 88f, ends = 0f, on = Sp.well)
        PulsePlace.Page -> PulseLook(color, width = 2.4f, old = 0.45f, gap = 18f, dot = 1.25f, base = 0.72f, top = 0.08f, speed = 112f, ends = 0f, on = Sp.well)
        PulsePlace.Monitor -> PulseLook(color, width = 2.4f, old = 0.45f, gap = 18f, dot = 1.25f, base = 0.72f, top = 0.08f, speed = 112f, ends = 0f, on = Sp.well)
    }

    override fun deck(p: Palette) = Deck(Color.Transparent, Sp.well, Sp.edge, Color(0xFF4252B5), Sp.ivory, Sp.blue, Sp.gold, Sp.goldInk, 0f, face = { on -> plate(if (on) Look.Gold else Look.Blue) }, well = { well() }, words = screen.small(1.3f, 1.5f).copy(shadow = null))

    @Composable
    override fun Frame(content: @Composable () -> Unit) {
        val d = LocalDensity.current
        if (screen != d) screen = d
        MaterialTheme(MaterialTheme.colorScheme, MaterialTheme.shapes, remember(d) { letters(d) }) {
            CompositionLocalProvider(LocalIndication provides Banded, LocalTextSelectionColors provides TextSelectionColors(Sp.gold, Sp.gold.copy(alpha = 0.35f)), content = content)
        }
    }

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = RpgShell(s, page)
    @Composable override fun Home(s: HomeState) = RpgHome(s)
    @Composable override fun Heart(s: HeartState) = RpgHeart(s)
    @Composable override fun Tools(s: ToolsState) = RpgTools(s)
    @Composable override fun Space(s: SpaceState) = RpgSpace(s)

    // MARK: Surfaces and words

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) {
        // in the shell the window is already there; a page on its own is one
        if (LocalClear.current) Box(modifier.fillMaxSize(), content = content)
        else CompositionLocalProvider(LocalClear provides true) { Box(modifier.fillMaxSize().background(Sp.ink).padding(3.dp).window(), content = content) }
    }

    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = if (LocalAsk.current) modifier.well() else modifier.group(first)
    @Composable override fun Scrolled(at: ScrollableState, modifier: Modifier, content: @Composable () -> Unit) = More(at, modifier, content)
    @Composable override fun code(style: TextStyle): TextStyle = small()

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        if (kind == TitleKind.Sheet && LocalAsk.current) Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { Portrait("cast-helper"); Name(text, Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, lines = 4) }
        else Name(text, modifier.semantics(mergeDescendants = true) { heading() }, if (kind == TitleKind.Sheet) Sp.gold else Sp.ivory, lines = 4)
    }

    @Composable override fun Label(text: String, modifier: Modifier) = Heading(text, modifier)

    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (title.isNotEmpty()) Label(title, Modifier)
        if (card) Column(surface(Modifier.fillMaxWidth(), first = true, last = true), content = content) else content()
    }

    @Composable override fun Divider(modifier: Modifier) = Rule(modifier)

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for ((_, text) in rows) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Art16("bullet", Modifier.padding(top = 6.dp)); Text(text, style = small(), color = Sp.ivory) }
    }

    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = PulseLine(h, open, modifier.padding(horizontal = 14.dp, vertical = 6.dp))

    /** The kit's icons are 16 pixels a side, so they're drawn at 16 of ours whatever a page asks for, and at a whole number of dots where it wants a small one. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val picture = remember(i.name) { drawn(i.name) }
        if (picture == null) { super.Icon(IconSpec(i.vector, null), said, modifier, if (tint == Color.Unspecified) Sp.ivory else tint); return }
        val spoken = if (said == null) modifier else modifier.semantics { contentDescription = said; role = Role.Image }
        Box(spoken.size(24.dp).drawBehind {
            val room = size.minDimension
            picture(picture, if (room >= 21.dp.toPx()) maxOf(1, (room / 16 / ap).toInt()) * ap else maxOf(1, (room / 16).roundToInt()), if (tint == Color.Unspecified) 1f else tint.alpha)
        })
    }

    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) { Rule(); NeedLines(n) }
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = RpgLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = RpgMeter(m, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = RpgProgress(fraction, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = RpgSpinner(modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = RpgEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = RpgNote(text, act, modifier, run)

    // MARK: Controls

    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = RpgButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = RpgIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = RpgRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = RpgSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = RpgCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = RpgRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = RpgChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = RpgChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = RpgSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = RpgField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = RpgField(searchSpec(text, hint, set, go, 32.dp), modifier)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = RpgMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = RpgMenuItem(m, modifier)

    // MARK: Over the page

    @Composable override fun Dialog(d: DialogSpec) = RpgDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = RpgSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = RpgCover(c, content)
}
