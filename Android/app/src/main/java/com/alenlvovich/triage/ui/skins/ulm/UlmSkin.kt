package com.alenlvovich.triage.ui.skins.ulm

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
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
 * Ulm: a receiver and a pocket calculator of about 1970. Off-white case, charcoal glass, a paper recorder. Square keys stay
 * down and round keys spring back; the answer is yellow, at the lower right; the only orange thing is the needle.
 */
class UlmSkin : ClassicSkin("braun") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    override val roundInList get() = true

    /** Ink for everything you read; the yellow belongs to one key, so it never comes to a page as its accent. */
    override fun palette(dark: Boolean): Palette {
        val p = kit?.palette(dark) ?: return super.palette(dark); val k = Case(dark)
        return p.copy(accent = p.text, onAccent = p.bg, heat = p.text, track = k.hole, hint = p.secondary, edge = k.edge, good = if (dark) Color(0xFF6BB587) else p.good, warn = if (dark) Color(0xFFF08A7E) else p.warn, onWarn = if (dark) Color(0xFF23211E) else Color.White)
    }

    override fun type(p: Palette): Typography {
        fun s(size: Float, line: Int, bold: Boolean = false, space: Float = 0f) = TextStyle(fontFamily = kit?.font("body"), fontSize = size.sp, lineHeight = line.sp, fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, letterSpacing = space.sp)
        return Typography(
            displayLarge = s(56f, 56, space = -1.5f), displayMedium = s(44f, 44, space = -1.2f), displaySmall = s(32f, 36, space = -0.3f),
            headlineLarge = s(24f, 29, space = -0.2f), headlineMedium = s(26f, 31, space = -0.3f), headlineSmall = s(26f, 31, space = -0.3f),
            titleLarge = s(26f, 31, space = -0.3f), titleMedium = s(15f, 20, true), titleSmall = s(17f, 23, true),
            bodyLarge = s(16f, 21), bodyMedium = s(15f, 20), bodySmall = s(14f, 18),
            labelLarge = s(13f, 16), labelMedium = s(13f, 16), labelSmall = s(12f, 14),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = kit?.font("body"), fontSize = size.sp, lineHeight = (size * 1.12f).sp, letterSpacing = (-size * 0.02f).sp, fontFeatureSettings = "tnum")
    @Composable override fun code(style: TextStyle) = style.copy(fontFamily = kit?.font("mono"), fontWeight = FontWeight.Bold, color = if (LocalRoll.current) case.pen else Triage.palette.text)

    override fun pulseInk(p: Palette, level: Level) = Case(p.dark).pen
    /** Paper at 25 mm a second: a wide square is five of them. The pen stands still, 14 from the edge. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val k = Case(p.dark)
        val look = PulseLook(color, width = 1.5f, flow = true, penInset = 14f, grid = k.grid5, gridWidth = 0.75f, dot = 1.67f, ends = 0f, base = 0.68f)
        return when (place) {
            PulsePlace.Page -> look.copy(speed = 100f, top = 0.18f)
            PulsePlace.Small -> look.copy(speed = 65f, width = 1.4f, top = 0.2f)
            PulsePlace.Monitor -> look.copy(speed = 160f, width = 1.75f, top = 0.12f, fine = k.grid1, gridWidth = 1f)
        }
    }

    override fun deck(p: Palette): Deck {
        val k = Case(p.dark)
        return Deck(p.bg, k.recess, k.edge, k.keyBottom, p.text, p.secondary, k.down, k.onDown, 3f, words = type(p).bodyMedium, face = { on ->
            val line = 1.dp.toPx(); val r = androidx.compose.ui.geometry.CornerRadius(3.dp.toPx())
            if (!on) drawRoundRect(k.thick, Offset(0f, 2 * line), size, r)
            drawRoundRect(if (on) androidx.compose.ui.graphics.SolidColor(k.down) else androidx.compose.ui.graphics.Brush.verticalGradient(listOf(k.keyTop, k.keyBottom)), cornerRadius = r)
            drawRoundRect(if (on) k.glassEdge else k.edge, Offset(line / 2, line / 2), Size(size.width - line, size.height - line), r, style = androidx.compose.ui.graphics.drawscope.Stroke(line))
        })
    }

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = UlmShell(s, page)
    @Composable override fun Home(s: HomeState) = UlmHome(s)
    @Composable override fun Heart(s: HeartState) = UlmHeart(s)
    @Composable override fun Tools(s: ToolsState) = UlmTools(s)
    @Composable override fun Space(s: SpaceState) = UlmSpace(s)

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = CompositionLocalProvider(LocalHeads provides remember { Heads() }) { Box(modifier.fillMaxSize().ground(Triage.palette.bg), content = content) }

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = if (LocalRoll.current) modifier.roll(case, Triage.palette.line) else modifier.onCase(first)

    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().drawBehindLine()) {
        if (title.isNotEmpty()) Text(small(title), Modifier.padding(top = 9.dp, bottom = 4.dp).semantics { heading(); contentDescription = title }, color = Triage.palette.text, style = MaterialTheme.typography.titleMedium)
        CompositionLocalProvider(LocalRoll provides !card) { Column(if (card) Modifier.letOut() else Modifier.padding(top = 4.dp), verticalArrangement = if (card) androidx.compose.foundation.layout.Arrangement.Top else androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp), content = content) }
    }
    @Composable private fun Modifier.drawBehindLine(): Modifier { val ink = Triage.palette.text; return drawBehind { drawRect(ink, size = Size(size.width, 1.dp.toPx())) } }

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier) {
        rows.forEachIndexed { i, (_, t) -> if (i > 0) Divider(Modifier); Text(t, Modifier.padding(vertical = 9.dp), color = Triage.palette.text, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Normal)) }
    }
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = MiniGlass(h, modifier.padding(horizontal = 16.dp, vertical = 8.dp), open)

    @Composable override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) = super.Icon(if (i.name == "forward" && i.vector.name.endsWith("Right")) IconSpec(i.vector, "chevron", i.chosen) else i, said, modifier, LocalGlyph.current ?: tint)

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge)

    @Composable override fun Label(text: String, modifier: Modifier) = UlmLabel(text, modifier)
    @Composable override fun Divider(modifier: Modifier) = UlmHair(modifier)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = UlmNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = UlmLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = HoleRow(m.fraction, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = HoleRow((fraction ?: 0f).toDouble(), modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = UlmSpinner(modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(vertical = 14.dp)) {
        Text(title, color = Triage.palette.text, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Normal))
        line?.let { Text(it, color = Triage.palette.secondary, style = MaterialTheme.typography.bodyMedium) }
    }
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = UlmNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = UlmButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = UlmIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = UlmRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = UlmSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = UlmCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = UlmRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = UlmChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = UlmChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = UlmSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = UlmField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = UlmSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = UlmMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = UlmMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = UlmDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = UlmSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = UlmCover(c, content)
}
