package com.alenlvovich.triage.ui.skins.daybook

import androidx.compose.foundation.layout.Arrangement
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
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
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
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
import com.alenlvovich.triage.ui.theme.Triage

/**
 * Daybook: a pocket planner. Cream paper with dots, a cloth cover, washi tape for names, and two inks: plum for the computer,
 * blue for you. Evening turns the paper blue. Lists are written straight on the page; only a slip of paper has a surface.
 */
class DaybookSkin : ClassicSkin("daybook") {
    override val iconsFromKit get() = true

    override fun palette(dark: Boolean): Palette {
        val k = kit ?: return super.palette(dark); val p = k.palette(dark)
        val yours = k.color("yours", dark) ?: p.accent; val need = k.color("accent", dark) ?: p.warn
        return p.copy(accent = yours, onAccent = p.bg, warn = need, onWarn = k.color("accentInk", dark) ?: p.bg, heat = need, good = p.text, hint = p.secondary, edge = k.color("edge", dark) ?: p.edge, track = p.line)
    }

    override fun type(p: Palette): Typography {
        val serif = Kit.family("Newsreader"); val round = Kit.family("Zen Maru Gothic")
        fun n(size: Int, line: Int, w: Int = 400, space: Float = 0f) = TextStyle(fontFamily = serif, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = space.sp)
        fun z(size: Int, line: Int, w: Int = 500) = TextStyle(fontFamily = round, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = 0.sp)
        return Typography(
            displayLarge = n(80, 76, 300, -2.4f), displayMedium = n(56, 56, 300, -1.4f), displaySmall = n(32, 38, 400, -0.3f),
            headlineLarge = n(32, 38, 400, -0.3f), headlineMedium = n(27, 32, 400, -0.2f), headlineSmall = n(27, 32, 400, -0.2f),
            titleLarge = n(24, 29, 500), titleMedium = z(16, 22, 700), titleSmall = z(14, 20, 700),
            bodyLarge = z(16, 22), bodyMedium = z(15, 21), bodySmall = z(13, 18),
            labelLarge = z(14, 18), labelMedium = z(13, 18), labelSmall = z(12, 15),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = Kit.family("Newsreader"), fontSize = size.sp, lineHeight = (size * 1.05f).sp, fontWeight = FontWeight.Light, letterSpacing = (-size * 0.025f).sp)

    override fun pulseInk(p: Palette, level: Level) = kit?.pulseState(level, p.dark) ?: super.pulseInk(p, level)
    /** A fine pen: the newest ink is wet, the last pass has dried paler. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        PulsePlace.Small -> PulseLook(color, width = 1.5f, old = 0.62f, gap = 8f, dot = 0f, ends = 0f, speed = 44f, base = 0.8f, top = 0.06f)
        PulsePlace.Page -> PulseLook(color, width = 1.9f, old = 0.5f, gap = 24f, dot = 1.3f, ends = 0f, speed = 127f, base = 0.8f, top = 0.06f)
        PulsePlace.Monitor -> PulseLook(color, width = 2.1f, old = 0.5f, gap = 24f, dot = 1.2f, ends = 0f, speed = 130f, base = 0.8f, top = 0.06f)
    }
    override fun deck(p: Palette) = Deck(p.bg, p.card, p.edge, p.card, p.text, p.secondary, p.pick, p.onPick, 8f)

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = BookShell(s, page)
    @Composable override fun Home(s: HomeState) = BookHome(s)
    @Composable override fun Heart(s: HeartState) = BookHeart(s)
    @Composable override fun Tools(s: ToolsState) = BookTools(s)
    @Composable override fun Space(s: SpaceState) = BookSpace(s)

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().paper().ground(), content = content)
    /** Rows on the page itself, let out by their own padding so words start at the margin; in an AI question, a slip. */
    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val rule = Triage.palette.line
        if (LocalAsked.current) return modifier.slip(8f, Triage.palette.edge)
        return modifier.drawBehind { if (last) drawRect(rule, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }.letOut()
    }
    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth()) {
        if (title.isNotEmpty()) Taped(title, Modifier.padding(bottom = if (card) 2.dp else 10.dp))
        if (card) Column(surface(Modifier.fillMaxWidth(), first = true, last = true), content = content) else Column(verticalArrangement = Arrangement.spacedBy(8.dp), content = content)
    }
    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge)
    @Composable override fun Label(text: String, modifier: Modifier) = Taped(text, modifier)
    @Composable override fun Divider(modifier: Modifier) = Rule(modifier)
    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = BookFacts(rows, modifier)
    /** The top of the page has it on Remote too. */
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Spacer(modifier.height(4.dp))

    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = BookNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = BookLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = Circles(m.fraction, modifier, m.stress, m.mark)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = if (fraction == null) BusyCircles(modifier) else Circles(fraction.toDouble(), modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = BookEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = BookNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = BookButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = BookIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = BookRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = BookSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = BookCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = BookRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = BookChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = BookChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = BookSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = BookField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = BookField(searchSpec(text, hint, set, go, 22.dp), modifier)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = BookMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = BookMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = BookDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = BookSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = BookCover(c, content)
}
