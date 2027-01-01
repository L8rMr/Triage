package com.alenlvovich.triage.ui.skins.aqua

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.turned
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.paint
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.PulseLook
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.Art
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.ClassicSkin
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.Deck
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalRowTitle
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Readable

/**
 * Aqua: Triage as it would have been on the first touch phones of 2007. Blue glass on top, a black tab bar below, white
 * tables on stripes, and the pulse in dark ink on a pale green display.
 */
class AquaSkin : ClassicSkin("aqua") {
    override val iconsFromKit get() = true
    override val titlesInShell get() = true

    override fun palette(dark: Boolean): Palette = (kit?.palette(false) ?: super.palette(false)).copy(bg = hex(0xCBD2DA), card = Color.White, stroke = Aq.rule, line = Aq.edge, edge = Aq.edge, accent = hex(0x2B5BA8), onAccent = Color.White, good = hex(0x2F7321),
        heat = hex(0x8A5A08), warn = hex(0xB3170F), onWarn = Color.White, text = Color.Black, secondary = Aq.detail, hint = Aq.chev, track = hex(0xD3D3D3), pick = hex(0x3568C4), onPick = Color.White, side = hex(0xE3E9F1), radius = 9f)

    override fun type(p: Palette): Typography {
        val f = kit?.font("body")
        fun s(size: Int, line: Int, w: Int = 400) = TextStyle(fontFamily = f, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = 0.sp)
        return Typography(
            displayLarge = s(76, 80, 700), displayMedium = s(56, 60, 700), displaySmall = s(28, 33, 700), headlineLarge = s(20, 25, 700), headlineMedium = s(20, 25, 700), headlineSmall = s(20, 25, 700),
            titleLarge = s(18, 23, 700), titleMedium = s(17, 21, 700), titleSmall = s(15, 19, 700), bodyLarge = s(17, 22), bodyMedium = s(15, 19), bodySmall = s(14, 18),
            labelLarge = s(15, 19), labelMedium = s(13, 16), labelSmall = s(12, 14, 700),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = kit?.font("number"), fontSize = size.sp, lineHeight = (size * 1.08f).sp, fontWeight = FontWeight.Bold)
    @Composable override fun code(style: TextStyle) = style.copy(fontFamily = Kit.family("Go Mono") ?: FontFamily.Monospace)
    override fun pulseInk(p: Palette, level: Level) = if (level == Level.Critical) hex(0x9C1408) else Aq.ink
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        PulsePlace.Small -> PulseLook(color, width = 1.7f, old = 0.42f, gap = 10f, dot = 1.35f, base = 0.74f, top = 0.18f, speed = 80f, ends = 0f)
        PulsePlace.Page -> PulseLook(color, width = 2.2f, old = 0.42f, gap = 15f, dot = 1.35f, base = 0.76f, top = 0.14f, speed = 112f, ends = 0f)
        PulsePlace.Monitor -> PulseLook(color, width = 2.4f, old = 0.42f, gap = 18f, dot = 1.35f, base = 0.76f, top = 0.12f, speed = 112f, ends = 0f)
    }
    override fun deck(p: Palette) = Deck(hex(0xB4BDC8), hex(0xD5DAE0), Aq.edge, hex(0xFAFBFC), Color.Black, Aq.head, hex(0x3568C4), Color.White, 9f, keyEdge = hex(0x7D8792))

    /** Black behind the clock and the gesture bar, so their marks are white. */
    @Composable
    override fun Frame(content: @Composable () -> Unit) {
        val view = LocalView.current; val over = !view.isInEditMode && turned()
        if (!view.isInEditMode) SideEffect { (view.context as? android.app.Activity)?.window?.let { w -> androidx.core.view.WindowCompat.getInsetsController(w, view).run { isAppearanceLightStatusBars = over; isAppearanceLightNavigationBars = over } } }
        CompositionLocalProvider(LocalRowTitle provides MaterialTheme.typography.titleMedium, content = content)
    }

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = AquaShell(s, page)
    @Composable override fun Home(s: HomeState) = AquaHome(s)
    @Composable override fun Heart(s: HeartState) = AquaHeart(s)
    @Composable override fun Tools(s: ToolsState) = AquaTools(s)
    @Composable override fun Space(s: SpaceState) = AquaSpace(s)
    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().striped().ground(), content = content)
    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = modifier.table(first, last)

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val words = @Composable { m: Modifier -> Text(text, m.semantics { heading() }, color = Aq.title, style = MaterialTheme.typography.headlineLarge.pressed()) }
        if (LocalCall.current && kind == TitleKind.Sheet) Row(modifier.padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { Art("aqua", "icons/ai.png", Modifier.size(57.dp)); words(Modifier.weight(1f)) }
        else words(modifier)
    }

    @Composable override fun Label(text: String, modifier: Modifier) = Text(capitals(text), modifier.padding(horizontal = 10.dp).semantics { heading() }, color = Aq.head, style = MaterialTheme.typography.titleMedium.pressed())
    @Composable override fun Divider(modifier: Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(Aq.rule))

    /** Things have their own colored art. Small signs (an arrow, a tick) and anything on glass or a dark button are plain drawings. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val spoken = if (said == null) Modifier else Modifier.semantics { contentDescription = said; role = Role.Image }
        val white = LocalOnBar.current || tint != Color.Unspecified && Readable.luminance(tint) > 0.8
        if (i.name == "forward" || i.name == "chevron") { Box(modifier.then(spoken).size(16.dp), contentAlignment = Alignment.Center) { Chev(if (white) Color.White else Aq.chev) }; return }
        val sign = i.name?.takeIf { it in Signs }?.let { n -> remember(n) { kit?.icon(n) } }
        if (sign != null) { Box(modifier.then(spoken).size(if (white) 20.dp else 24.dp).padding(1.dp).paint(sign, colorFilter = ColorFilter.tint(if (white) Color.White else if (tint == Color.Unspecified) Color.Black else tint), contentScale = ContentScale.Fit)); return }
        if (white) androidx.compose.material3.Icon(i.vector, said, modifier.size(20.dp), tint = Color.White) else super.Icon(i, said, modifier, tint)
    }
    private val Signs = setOf("check", "down", "up", "back", "close", "more", "search", "undo", "add", "filter", "list", "grid", "send")

    /** An app we have no picture of: a gray tile with its letter. */
    @Composable
    override fun Monogram(name: String, modifier: Modifier) = Box(modifier.size(32.dp).gel(Aq.gray, hex(0x2E343B), 7.dp), contentAlignment = Alignment.Center) { Text(name.take(1).uppercase(), style = MaterialTheme.typography.titleMedium.raised(), color = Color.White) }

    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = AquaFacts(rows, modifier)
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = AquaStrip(h, modifier, open)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = AquaNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = AquaLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = GelBar(m.fraction, if (m.stress >= 0.6) Aq.fillAmber else Aq.fillBlue, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = AquaProgress(fraction, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = AquaSpinner(modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = AquaEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = AquaNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = AquaButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = AquaIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = AquaRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = AquaSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = AquaCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = AquaRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = AquaChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = AquaChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = AquaSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = AquaField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = AquaSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = AquaMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = AquaMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = AquaAlert(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = AquaSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = AquaCover(c, content)
}
