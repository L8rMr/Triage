package com.alenlvovich.triage.ui.skins.xp

import androidx.compose.foundation.LocalIndication
import com.alenlvovich.triage.ui.theme.turned
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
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
import androidx.compose.ui.text.style.TextAlign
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
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.RuleAcross
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.skin.searchSpec
import com.alenlvovich.triage.ui.skin.spread
import com.alenlvovich.triage.ui.skins.win95.LocalCaption
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette

/**
 * 2001: a blue title bar, green blocks, blue strips over white lists, and the pulse on a dark green screen. The phone has
 * the manners of a Pocket PC, for thumbs. Gradients and small drawings are in XpDraw.kt, whole pages in XpPages.kt.
 */
class XpSkin : ClassicSkin("xp") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true

    // the kit's good, busy, and warn are for the dark screen; words on white need darker ones
    override fun palette(dark: Boolean): Palette = (kit?.palette(false) ?: super.palette(false)).copy(card = Color.White, stroke = X.line, line = X.line, edge = X.field, hint = X.arrow, track = hx(0xD5DDF0),
        good = hx(0x1C7A1C), heat = hx(0x8A5200), warn = hx(0xB02A10), onWarn = Color.White, pick = X.soft, onPick = Color.Black, side = Color.White, cardStyle = CardStyle.Xp)

    override fun type(p: Palette): Typography {
        fun page(size: Int, line: Int) = TextStyle(fontFamily = Kit.family("Libre Franklin"), fontWeight = FontWeight.Medium, fontSize = size.sp, lineHeight = line.sp, letterSpacing = 0.sp)
        return Typography(displayLarge = page(40, 46), displayMedium = page(34, 40), displaySmall = page(28, 34), headlineLarge = page(22, 28), headlineMedium = page(22, 28), headlineSmall = page(22, 28),
            titleLarge = tahoma(15, true), titleMedium = tahoma(15, true), titleSmall = tahoma(14, true), bodyLarge = tahoma(15), bodyMedium = tahoma(14), bodySmall = tahoma(13), labelLarge = tahoma(14), labelMedium = tahoma(13), labelSmall = tahoma(12))
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = Kit.family("Libre Franklin"), fontWeight = FontWeight.Medium, fontSize = size.sp, lineHeight = (size * 1.2f).sp)

    override fun pulseInk(p: Palette, level: Level) = when (level) { Level.Normal -> p.good; Level.Elevated -> p.heat; Level.Critical -> p.warn }
    /** On the screen each state has its bright color, and what's left of the last sweep a darker one: no glow, no fade. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val c = when (color) { p.good -> X.beam; p.heat -> X.busy; p.warn -> X.hard; p.secondary -> hx(0x7F9A88); else -> color }
        val look = PulseLook(c, width = 1.6f, old = 1f, ahead = if (c == X.beam) hx(0x1FA53A) else lerp(c, X.screen, 0.4f), dot = 1.7f, ends = 0f, base = 0.72f, top = 0.13f)
        return when (place) {
            PulsePlace.Small -> look.copy(width = 1.4f, gap = 7f, dot = 1.2f, speed = 40f)
            PulsePlace.Page -> look.copy(gap = 16f, speed = 126f)
            PulsePlace.Monitor -> look.copy(gap = 18f, speed = 110f)
        }
    }

    override fun deck(p: Palette) = Deck(Color.White, hx(0xF7F6EE), X.field, X.face, Color.Black, p.secondary, X.soft, Color.Black, 4f, face = { on -> if (on) here(p.accent, 4f) else face() }, words = tahoma(14))

    /** Blue behind the phone's own clock, so its letters are white. */
    @Composable
    override fun Frame(content: @Composable () -> Unit) {
        val view = LocalView.current; val over = !view.isInEditMode && turned()
        if (!view.isInEditMode) SideEffect { (view.context as? android.app.Activity)?.window?.let { w -> androidx.core.view.WindowCompat.getInsetsController(w, view).run { isAppearanceLightStatusBars = over; isAppearanceLightNavigationBars = !over } } }
        CompositionLocalProvider(LocalIndication provides Soft, LocalTextSelectionColors provides TextSelectionColors(X.accent, X.soft), content = content)
    }

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = XpShell(s, page)
    @Composable override fun Home(s: HomeState) = XpHome(s)
    @Composable override fun Heart(s: HeartState) = XpHeart(s)
    @Composable override fun Tools(s: ToolsState) = XpTools(s)
    @Composable override fun Space(s: SpaceState) = XpSpace(s)

    // MARK: Surfaces and words

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Color.White), content = content)
    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = modifier.sheet(first, last)
    @Composable override fun code(style: TextStyle): TextStyle = style.copy(fontFamily = FontFamily.Monospace, color = Color.Black)

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val caption = LocalCaption.current
        // a sheet's title is its window's own
        if (kind == TitleKind.Sheet && caption != null) { SideEffect { caption.value = text }; return }
        Text(text, modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = X.title)
    }
    @Composable override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }, style = MaterialTheme.typography.titleSmall, color = X.group)

    /** A blue strip with the group's name, and its rows under it from edge to edge. */
    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) {
        if (!card) { Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) { Text(title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = Color.Black); content() }; return }
        Column(modifier.fillMaxWidth().spread(16.dp).background(Color.White)) {
            if (title.isNotEmpty()) XpHead(title) else Hair()
            content()
            Hair()
        }
    }

    @Composable override fun Divider(modifier: Modifier) = RuleAcross(X.line, modifier)

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for ((icon, text) in rows) Row(horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.CenterVertically) { Icon(if (icon.name == "play") IconSpec(icon.vector, "settings") else icon, null, Modifier.size(20.dp), X.accent); Text(text, style = MaterialTheme.typography.bodyLarge, color = Color.Black) }
    }

    /** The little monitor in the title bar is on Remote too. */
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Spacer(modifier.height(8.dp))

    /** Arrows are drawn, not pictures; the rest come from the kit in their own colors. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val turn = when (i.vector.name.substringAfterLast('.')) {
            "KeyboardArrowRight", "ChevronRight" -> 0f; "ExpandMore", "ArrowDropDown", "KeyboardArrowDown", "UnfoldMore" -> 90f; "ExpandLess", "KeyboardArrowUp" -> -90f; "ArrowUpward" -> if (said == "up") -90f else null; "ArrowDownward" -> 90f; else -> null
        }
        if (turn == null) { super.Icon(i, said, modifier, tint); return }
        Box((if (said == null) modifier else modifier.semantics { contentDescription = said; role = Role.Image }).size(24.dp), contentAlignment = Alignment.Center) { XpArrow(color = if (tint == Color.Unspecified || tint == Color.Black) X.arrow else tint, turn = turn) }
    }

    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = XpNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = XpLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = XpMeter(m, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = XpProgress(fraction, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = XpSpinner(modifier)

    @Composable
    override fun Empty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(16.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
        Pix("info", 32.dp)
        Text(title, style = MaterialTheme.typography.titleMedium, color = Color.Black, textAlign = TextAlign.Center)
        line?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = Color.Black, textAlign = TextAlign.Center) }
    }

    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = XpNote(text, act, modifier, run)

    // MARK: Controls

    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = XpButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = XpIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = XpRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = XpCheck(ToggleableState(on), enabled, if (change == null) modifier.padding(end = 8.dp) else modifier, change?.let { c -> { c(!on) } }, Role.Switch)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = XpCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = XpRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = XpChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = XpChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = XpSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = XpField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = XpField(searchSpec(text, hint, set, go, icon = 22.dp), modifier.fillMaxWidth())
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = XpMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = XpMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = XpDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = XpSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = if (c.pulse) XpBalloon(c, content) else XpCover(c, content)
}
