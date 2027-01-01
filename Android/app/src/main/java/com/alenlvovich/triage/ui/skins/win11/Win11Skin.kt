package com.alenlvovich.triage.ui.skins.win11

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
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
 * Windows 11, 2021: quiet cards on a pale page, one accent, light and dark, in the phone's own letters as Fluent asks.
 * The pulse sits in the top bar of every page and grows into the big one on Home and Heart.
 */
class Win11Skin : ClassicSkin("win11") {
    override val iconsFromKit get() = true

    /** The accent is what you read and what icons wear; a filled button takes [W11Ink.fill], darker in the dark. */
    override fun palette(dark: Boolean): Palette {
        val k = kit ?: return super.palette(dark); val p = k.palette(dark)
        return p.copy(accent = if (dark) k.color("phoneLink", true) ?: p.accent else p.accent, onAccent = if (dark) Color.Black else Color.White, onWarn = if (dark) Color.Black else Color.White,
            hint = p.secondary, edge = Color(if (dark) 0xFF757575 else 0xFF8A8A8A), track = Color(if (dark) 0xFF424242 else 0xFFE0E0E0), pick = Color(if (dark) 0xFF333333 else 0xFFE8E8E8), onPick = p.text)
    }

    override fun type(p: Palette): Typography {
        fun s(size: Int, line: Int, w: Int = 400, space: Float = 0f) = TextStyle(fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = space.sp)
        return Typography(
            displayLarge = s(68, 72, 600, -1.4f), displayMedium = s(46, 50, 600, -0.9f), displaySmall = s(28, 34, 700, -0.4f),
            headlineLarge = s(28, 34, 700, -0.4f), headlineMedium = s(22, 28, 700, -0.2f), headlineSmall = s(22, 28, 700, -0.2f),
            titleLarge = s(20, 26, 600, -0.1f), titleMedium = s(17, 22, 600), titleSmall = s(15, 20, 600),
            bodyLarge = s(17, 22), bodyMedium = s(15, 20), bodySmall = s(13, 18),
            labelLarge = s(15, 20), labelMedium = s(13, 18), labelSmall = s(12, 16),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontSize = size.sp, lineHeight = (size * 1.08f).sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-size * 0.02f).sp, fontFeatureSettings = "tnum")

    override fun pulseInk(p: Palette, level: Level) = kit?.pulseState(level, p.dark) ?: super.pulseInk(p, level)
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        // no soft ends: with them the line's gradient has six colors, which stops the test tablet's drawing for good
        PulsePlace.Small -> PulseLook(color, width = 1.5f, gap = 7f, dot = 1.35f, ends = 0f, speed = 36f, base = 0.78f, top = 0.06f)
        PulsePlace.Page -> PulseLook(color, width = 1.5f, gap = 16f, dot = 2.1f, ends = 0f, speed = 115f, base = 0.78f, top = 0.08f)
        PulsePlace.Monitor -> PulseLook(color, width = 1.5f, gap = 18f, dot = 2.3f, ends = 0f, speed = 115f, base = 0.78f, top = 0.08f, grid = kit?.color("grid", p.dark))
    }

    override fun deck(p: Palette) = Deck(p.bg, p.card, p.line, p.card, p.text, p.secondary, W11Ink.fill(p), Color.White, 12f)

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = W11Shell(s, page)
    @Composable override fun Home(s: HomeState) = W11Home(s)
    @Composable override fun Heart(s: HeartState) = W11Heart(s)
    @Composable override fun Tools(s: ToolsState) = W11Tools(s)
    @Composable override fun Space(s: SpaceState) = W11Space(s)

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Triage.palette.bg), content = content)
    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = modifier.w11Card(first, last)

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text,
        style = if (kind == TitleKind.Page) MaterialTheme.typography.headlineLarge else MaterialTheme.typography.headlineMedium)
    @Composable override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.secondary, style = MaterialTheme.typography.titleSmall)
    /** Fluent points onward with a chevron; the kit's "forward" is an arrow. */
    @Composable override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) = super.Icon(if (i.name == "forward") IconSpec(i.vector, "chevron", i.chosen) else i, said, modifier, tint)
    @Composable override fun Divider(modifier: Modifier) = W11Rule(modifier)
    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = W11Facts(rows, modifier)
    /** The top bar has it on Remote too. */
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Spacer(modifier.height(4.dp))

    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = W11Need(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = W11Level(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = W11Meter(m, modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = W11Empty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = W11Note(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = W11Button(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = W11IconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = W11Round(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = W11Switch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = W11Check(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = W11Radio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = W11Choice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = W11Chip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = W11Slider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = W11Field(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = W11Search(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = W11Menu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = W11MenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = W11Dialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = W11Sheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = W11Cover(c, content)
}
