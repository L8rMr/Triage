package com.alenlvovich.triage.ui.skins.rig

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
import com.alenlvovich.triage.ui.skin.RuleAcross
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.skin.searchSpec
import com.alenlvovich.triage.ui.theme.LocalPalette
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/**
 * Rig: plates with 2 dp seams, giant numbers, and one light that belongs to the player. The light marks the pulse, where
 * you are, what's on, and the main button, and never a warning: past its mark a plate flips to pale with dark ink. So
 * inside the app `accent` is ink, and the light is `good` (Frame), and shared pages can't use it for words by mistake.
 */
class RigSkin : ClassicSkin("rig") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    override fun palette(dark: Boolean): Palette = kit?.palette(true) ?: super.palette(true)

    override fun type(p: Palette): Typography {
        fun s(size: Int, line: Int, w: Int = 500, space: Float = 0f) = TextStyle(fontFamily = p.font, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = space.sp)
        return Typography(
            displayLarge = s(64, 68, 700), displayMedium = s(52, 56, 700), displaySmall = s(36, 40, 700),
            headlineLarge = s(30, 34, 700, -0.2f), headlineMedium = s(26, 30, 700, -0.2f), headlineSmall = s(26, 30, 700, -0.2f),
            titleLarge = s(28, 32, 700, -0.2f), titleMedium = s(20, 25, 700), titleSmall = s(18, 23, 700),
            bodyLarge = s(18, 22, 700), bodyMedium = s(16, 21), bodySmall = s(16, 20),
            labelLarge = s(17, 21, 700), labelMedium = s(16, 18, 600), labelSmall = s(15, 17, 600),
        )
    }

    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = kit?.font("number"), fontSize = (size * 1.27f).sp, lineHeight = (size * 1.27f).sp, fontWeight = FontWeight.ExtraBold, fontFeatureSettings = "tnum")

    override fun pulseInk(p: Palette, level: Level) = p.good
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val c = if (color == p.accent) p.good else color
        return when (place) {
            PulsePlace.Page -> PulseLook(c, width = 4f, gap = 32f, old = 0.42f, dot = 1.6f, base = 0.78f, top = 0.05f, speed = 105f, ends = 0f, on = p.card)
            PulsePlace.Monitor -> PulseLook(c, width = 4.5f, gap = 36f, old = 0.42f, dot = 1.6f, base = 0.76f, top = 0.08f, speed = 130f, ends = 0f, grid = Rig.raise, on = p.card)
            PulsePlace.Small -> PulseLook(c, width = 3f, gap = 24f, old = 0.42f, dot = 1.6f, base = 0.74f, top = 0.06f, speed = 95f, ends = 0f, on = p.card)
        }
    }

    override fun deck(p: Palette) = Deck(Rig.seam, Rig.plate, Color.Transparent, Rig.raise, Rig.ink, p.secondary, p.good, Rig.dark, 6f)

    @Composable
    override fun Frame(content: @Composable () -> Unit) {
        val p = Triage.palette
        CompositionLocalProvider(LocalPalette provides p.copy(good = p.accent, accent = Rig.ink, onAccent = Rig.dark)) { content() }
    }

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = RigShell(s, page)
    @Composable override fun Home(s: HomeState) = RigHome(s)
    @Composable override fun Heart(s: HeartState) = RigHeart(s)
    @Composable override fun Tools(s: ToolsState) = RigTools(s)
    @Composable override fun Space(s: SpaceState) = RigSpace(s)

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Rig.seam), content = content)

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val r = 7.dp
        val shape = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
        return modifier.clip(shape).background(if (LocalRoom.current == Room.Ask) Rig.seam else Triage.palette.card)
    }

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = when {
        kind == TitleKind.Sentence -> MaterialTheme.typography.headlineMedium
        kind == TitleKind.Sheet && LocalRoom.current == Room.Ask -> MaterialTheme.typography.headlineLarge.copy(lineHeight = 36.sp)
        kind == TitleKind.Sheet -> MaterialTheme.typography.titleLarge
        else -> MaterialTheme.typography.headlineLarge
    })

    @Composable
    override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }.padding(start = if (LocalRoom.current == Room.Page) 4.dp else 0.dp), color = Triage.palette.text,
        style = if (LocalRoom.current == Room.Ask) MaterialTheme.typography.titleSmall else MaterialTheme.typography.titleMedium)

    @Composable
    override fun Divider(modifier: Modifier) {
        val room = LocalRoom.current
        RuleAcross(if (room == Room.Menu || room == Room.Dialog) Rig.off else Rig.seam, if (room == Room.Menu) modifier.padding(vertical = 6.dp) else modifier, 2.dp)
    }

    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = RigFacts(rows, modifier)
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = RigStrip(h, modifier.padding(horizontal = 12.dp, vertical = 10.dp), open)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = RigNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = RigLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = RigMeter(m, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = RigProgress(fraction, modifier)
    @Composable override fun Spinner(modifier: Modifier, color: Color) = RigSpinner(modifier, color)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = RigEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = RigNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = RigButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = RigIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = RigRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = RigSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = RigCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = RigRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = RigChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = RigChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = RigSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = RigField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = RigField(searchSpec(text, hint, set, go), modifier)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = RigMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = RigMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = RigDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = RigSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = RigCover(c, content)
}
