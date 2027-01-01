package com.alenlvovich.triage.ui.skins.gnome

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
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
 * Linux: GNOME as Ubuntu ships it. One header bar, boxed lists, plain icons, one orange button a page, and "now beating"
 * at the bottom the way a music player keeps its song.
 */
class GnomeSkin : ClassicSkin("gnome") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true

    /** Icons and words are plain here, so the accent pages see is the text's own color; orange stays on what's switched on, the main button, and the pulse. */
    override fun palette(dark: Boolean): Palette {
        val p = kit?.palette(dark) ?: return super.palette(dark); val k = Adwaita(dark)
        return p.copy(accent = p.text, onAccent = p.bg, stroke = k.hair, line = k.border, track = k.track, hint = p.secondary, edge = k.off, pick = k.gray, onPick = p.text, onWarn = if (dark) Color(0xFF333338) else Color.White)
    }

    override fun type(p: Palette): Typography {
        fun s(size: Float, line: Int, w: Int = 400) = TextStyle(fontFamily = kit?.font("body"), fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = 0.sp)
        return Typography(
            displayLarge = s(56f, 62, 700), displayMedium = s(44f, 50, 700), displaySmall = s(32f, 38, 700),
            headlineLarge = s(28f, 34, 700), headlineMedium = s(21.5f, 28, 700), headlineSmall = s(21.5f, 28, 700),
            titleLarge = s(21.5f, 28, 700), titleMedium = s(16f, 22, 700), titleSmall = s(16f, 22, 700),
            bodyLarge = s(16f, 22), bodyMedium = s(15f, 20), bodySmall = s(13.5f, 18),
            labelLarge = s(13.5f, 17, 500), labelMedium = s(13.5f, 18), labelSmall = s(12f, 14, 700),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = kit?.font("body"), fontSize = size.sp, lineHeight = (size * 1.2f).sp, fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum")
    @Composable override fun code(style: TextStyle) = style.copy(fontFamily = kit?.font("mono"))

    override fun pulseInk(p: Palette, level: Level) = Adwaita(p.dark).orange
    /** A pen crosses the page and each beat jumps as it's drawn, as in the Mac and PC apps' Linux. It used to be a strip sliding by with every beat already on it, and that never looked like it was beating. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val look = PulseLook(color, width = 2f, old = 0.35f, gap = 24f, dot = 1.6f, ends = 0f, base = 0.77f, top = 0.08f)
        return when (place) {
            PulsePlace.Page -> look.copy(speed = 112f)
            PulsePlace.Monitor -> look.copy(speed = 125f)
            PulsePlace.Small -> look.copy(speed = 70f, gap = 12f, ends = 8f, top = 0.13f)
        }
    }

    override fun deck(p: Palette) = Deck(p.bg, p.card, Adwaita(p.dark).border, Adwaita(p.dark).gray, p.text, p.secondary, Adwaita(p.dark).fill, Color.White, 12f)

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = GnomeShell(s, page)
    @Composable override fun Home(s: HomeState) = GnomeHome(s)
    @Composable override fun Heart(s: HeartState) = GnomeHeart(s)
    @Composable override fun Tools(s: ToolsState) = GnomeTools(s)
    @Composable override fun Space(s: SpaceState) = GnomeSpace(s)

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Triage.palette.bg), content = content)
    @Composable override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = modifier.boxed(first, last)

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier.fillMaxWidth().boxed(true, true)) {
        rows.forEachIndexed { i, (icon, t) ->
            if (i > 0) Divider(Modifier)
            Row(Modifier.heightIn(min = 48.dp).padding(horizontal = 14.dp, vertical = 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Icon(icon, null, Modifier.size(20.dp), Triage.palette.text); Text(t, color = Triage.palette.text, style = MaterialTheme.typography.bodyLarge) }
        }
    }
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = BeatBar(h, modifier.padding(bottom = 10.dp), open)

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val asking = kind == TitleKind.Sheet && LocalAsking.current
        Text(text, (if (asking) modifier.fillMaxWidth() else modifier).semantics { heading() }, color = Triage.palette.text, style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge, textAlign = if (asking) TextAlign.Center else null)
    }
    @Composable override fun Label(text: String, modifier: Modifier) = Text(headline(text), modifier.semantics { heading(); contentDescription = text }, color = Triage.palette.text, style = MaterialTheme.typography.titleMedium)
    @Composable override fun Divider(modifier: Modifier) { val c = adwaita.hair; Box(modifier.fillMaxWidth().height(1.dp).background(c)) }
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = GnomeNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = GnomeLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) { val p = Triage.palette; GnomeBar(m.fraction.toFloat(), if (m.stress >= 0.75) p.warn else if (m.stress >= 0.6) p.heat else adwaita.orange, modifier) }
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) { if (fraction != null) GnomeBar(fraction, adwaita.orange, modifier, 8.dp) else androidx.compose.material3.LinearProgressIndicator(modifier.height(8.dp), color = adwaita.orange, trackColor = adwaita.track) }
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 16.dp), Arrangement.spacedBy(4.dp)) {
        Text(title, color = if (line == null) Triage.palette.secondary else Triage.palette.text, style = if (line == null) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.titleMedium)
        line?.let { Text(it, color = Triage.palette.secondary, style = MaterialTheme.typography.bodyMedium) }
    }
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = GnomeNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = GnomeButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = GnomeIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = GnomeRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = GnomeSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = GnomeCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = GnomeRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = GnomeChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = GnomeChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = GnomeSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = GnomeField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = GnomeSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = GnomeMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = GnomeMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = GnomeDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = GnomeSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = GnomeCover(c, content)
}
