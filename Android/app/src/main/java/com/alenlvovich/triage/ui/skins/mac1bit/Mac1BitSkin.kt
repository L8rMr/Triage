package com.alenlvovich.triage.ui.skins.mac1bit

import androidx.compose.foundation.LocalIndication
import com.alenlvovich.triage.ui.theme.ground
import com.alenlvovich.triage.ui.theme.rememberGround
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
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
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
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
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Readable

private val Arrows = setOf("forward", "chevron", "down", "up")

/**
 * Macintosh: a pocket Triage on a one-bit screen, about 1991. Paper, index tabs, drawers, and slips. The pulse is ink on
 * ruled paper. The whole phone is drawn in dots a few pixels wide ([Dot]), and nothing is ever gray.
 */
class Mac1BitSkin : ClassicSkin("mac1bit") {
    /** The dot, and how many sp make a number of dots, on the screen now. */
    private var dot = Dot(3, 1.5f)
    private var sp: (Int) -> TextUnit = { (it * 1.5f).sp }

    override fun palette(dark: Boolean) = kit?.palette(dark)?.copy(cardStyle = CardStyle.OneBit) ?: super.palette(dark)
    @Composable override fun code(style: TextStyle) = style.copy(fontFamily = Kit.family("Ward Mono 12") ?: FontFamily.Monospace, fontSize = sp(16), lineHeight = sp(18))
    override fun pulseInk(p: Palette, level: Level) = Ink
    override fun number(p: Palette, size: Float) = if (size >= 48) face("Ward 48", 64, 64, true) else face("Ward 24", 32, 32, true)
    override fun deck(p: Palette) = Deck(Paper, Paper, Ink, Paper, Ink, Ink, Ink, Paper, 0f, words = face("Ward 12", 16, 16), keyEdge = Ink)

    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val d = dot.dp
        return when (place) {
            PulsePlace.Small -> PulseLook(Ink, pixel = d, pen = 2, gap = 6 * d, fade = 5 * d, dot = 2f, base = 0.72f, top = 0.14f, speed = 60 * d)
            else -> PulseLook(Ink, pixel = d, pen = 2, gap = 7 * d, fade = 8 * d, dot = 3f, base = 0.7f, top = 0.125f, speed = 60 * d)
        }
    }

    /** A Ward face at its own size: [size] and [line] in dots. */
    private fun face(name: String, size: Int, line: Int, bold: Boolean = false) = TextStyle(fontFamily = Kit.family(name), fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, fontSize = sp(size), lineHeight = sp(line),
        letterSpacing = 0.sp, lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None))

    private fun faces(): Typography {
        val big = face("Ward 24", 32, 28, true); val read = face("Ward 12", 16, 18); val bold = face("Ward 12", 16, 18, true); val small = face("Ward 9", 12, 14)
        return Typography(
            displayLarge = face("Ward 48", 64, 64, true), displayMedium = face("Ward 48", 64, 64, true), displaySmall = big,
            headlineLarge = big, headlineMedium = big, headlineSmall = big, titleLarge = bold, titleMedium = bold, titleSmall = bold,
            bodyLarge = read, bodyMedium = read, bodySmall = small, labelLarge = read, labelMedium = small, labelSmall = small,
        )
    }
    override fun type(p: Palette) = faces()

    @Composable
    override fun Frame(content: @Composable () -> Unit) {
        val density = LocalDensity.current; val wide = LocalConfiguration.current.screenWidthDp * density.density
        val now = remember(density, wide) { Dot.of(density.density, density.fontScale, wide) }
        val type = remember(density, now) {
            dot = now; sp = { n -> with(density) { (n * now.px).toFloat().toSp() } }
            faces()
        }
        MaterialTheme(typography = type) {
            CompositionLocalProvider(LocalDot provides now, LocalIndication provides Invert(now.px), LocalMinimumInteractiveComponentSize provides (32 * now.dp).dp,
                LocalTextSelectionColors provides TextSelectionColors(Ink, Ink.copy(alpha = 0.3f)), content = content)
        }
    }

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = MacShell(s, page)
    @Composable override fun Home(s: HomeState) = MacHome(s)
    @Composable override fun Heart(s: HeartState) = MacHeart(s)
    @Composable override fun Tools(s: ToolsState) = MacTools(s)
    @Composable override fun Space(s: SpaceState) = MacSpace(s)
    /** True color only where it matters: the computer's own screen, a PDF, and choosing a theme. */
    @Composable
    override fun Page(route: String, page: @Composable () -> Unit) = if (route in setOf("home", "heart", "remote", "settings", "pdf", "tool/pdf", "widgets") || rememberGround() != null) page() else Box(Modifier.fillMaxSize().oneBit()) { page() }

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Paper), content = content)

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val u = LocalDot.current.px.toFloat()
        return modifier.drawBehind {
            drawRect(Paper)
            drawRect(Ink, size = Size(u, size.height)); drawRect(Ink, Offset(size.width - u, 0f), Size(u, size.height))
            if (first) drawRect(Ink, size = Size(size.width, u)); if (last) drawRect(Ink, Offset(0f, size.height - u), Size(size.width, u))
        }
    }

    @Composable override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Ink, style = MaterialTheme.typography.headlineLarge)
    @Composable override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Ink, style = MaterialTheme.typography.titleMedium)
    @Composable override fun Divider(modifier: Modifier) = Box(modifier.fillMaxWidth().height(1.d).filled(Fill.Across))

    /** At its own size in dots, whatever room it's given: 16 in rows, 32 in windows. White on a black ground turns it over. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val px = LocalDot.current.px
        val pics = i.name?.let { n -> remember(n) { Kit.picture(id, "icons/$n.png")?.let { it to (Kit.picture(id, "icons/$n-s.png") ?: it) } } }
        if (pics == null) { super.Icon(i, said, modifier, tint); return }
        val small = i.name in Arrows
        val flip = tint != Color.Unspecified && Readable.luminance(tint) > 0.5
        val spoken = if (said == null) Modifier else Modifier.semantics { contentDescription = said; role = Role.Image }
        Box(modifier.then(spoken).size(16.d).drawBehind {
            // beside a row, an arrow is a small black triangle; as a button it's the full drawing
            if (small && size.width < 13.5f * px) { arrow(px.toFloat(), i.name!!, if (flip) Paper else Ink); return@drawBehind }
            val pic = if (minOf(size.width, size.height) < 28 * px) pics.second else pics.first
            val w = pic.width * px; val h = pic.height * px
            drawImage(pic, dstOffset = IntOffset(((size.width - w) / 2).toInt(), ((size.height - h) / 2).toInt()), dstSize = IntSize(w, h), colorFilter = if (flip) com.alenlvovich.triage.ui.skins.mac1bit.Flip else null, filterQuality = FilterQuality.None)
        })
    }

    /** A small window with the app's first letter. */
    @Composable
    override fun Monogram(name: String, modifier: Modifier) {
        val u = LocalDot.current.px.toFloat()
        Box(modifier.size(24.d).drawBehind { frame(u); box(u, 0f, 4f, size.width / u, 1f) }.padding(top = 4.d), contentAlignment = androidx.compose.ui.Alignment.Center) {
            Text(name.take(1).uppercase(), style = MaterialTheme.typography.titleMedium, color = Ink)
        }
    }

    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = MacFacts(rows, modifier)
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = MacStrip(h, modifier, open)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = MacNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = MacLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = MacMeter(m, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = MacProgress(fraction, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = MacWatch(modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = MacEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = MacNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = MacButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = MacIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = MacPicture(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = MacSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = MacCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = MacRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = MacChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = MacChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = MacSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = MacField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = MacSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = MacMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = MacMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = MacDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = MacSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = MacCover(c, content)
}
