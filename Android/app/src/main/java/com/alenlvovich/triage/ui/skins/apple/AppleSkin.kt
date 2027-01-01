package com.alenlvovich.triage.ui.skins.apple

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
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
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.skins.aqua.capitals
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/** Apple Pro: what a first-party team would ship today. The page is content; the few controls float over it. */
class AppleSkin : ClassicSkin("apple") {
    override val iconsFromKit get() = true

    override fun palette(dark: Boolean): Palette {
        val p = kit?.palette(dark) ?: return super.palette(dark)
        val live = if (dark) Color(0xFF4CD6A0) else Fill
        return p.copy(accent = live, onAccent = if (dark) Color(0xFF06231B) else Color.White, onWarn = if (dark) Color(0xFF2A0507) else Color.White, radius = 26f, hint = if (dark) Color(0xFF7C7C82) else Color(0xFF8E8E93),
            stroke = if (dark) Color(0xFF3A3A3D) else Color(0xFFDCDCDF), line = if (dark) Color(0xFF2C2C2F) else Color(0xFFD5D5DA), edge = if (dark) Color(0xFF7C7C82) else Color(0xFF8E8E93),
            track = if (dark) Color(0xFF3B3B40) else Color(0xFFE2E2E5), pick = if (dark) Color(0xFF3A3A3D) else Color(0xFFE6E6EA), onPick = p.text, side = if (dark) Color(0xFF212124) else Color(0xFFF8F8FB))
    }

    override fun type(p: Palette): Typography {
        val f = kit?.font("body")
        fun s(size: Int, line: Int, w: Int = 400, tight: Float = -0.011f) = TextStyle(fontFamily = f, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = tight.em)
        return Typography(
            displayLarge = s(76, 80, 600, -0.02f), displayMedium = s(56, 58, 600, -0.02f), displaySmall = s(34, 41, 700, -0.02f), headlineLarge = s(34, 41, 700, -0.02f), headlineMedium = s(28, 34, 700, -0.018f), headlineSmall = s(28, 34, 700, -0.018f),
            titleLarge = s(20, 25, 600), titleMedium = s(17, 22, 600), titleSmall = s(15, 20, 600), bodyLarge = s(17, 22), bodyMedium = s(15, 20), bodySmall = s(14, 18, tight = -0.005f),
            labelLarge = s(15, 20), labelMedium = s(13, 16, tight = -0.003f), labelSmall = s(12, 14, tight = 0f),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = kit?.font("number"), fontSize = size.sp, lineHeight = (size * 1.08f).sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-0.02f).em, fontFeatureSettings = "tnum")
    override fun pulseInk(p: Palette, level: Level): Color = kit?.pulseState(level, p.dark) ?: p.good
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        PulsePlace.Small -> PulseLook(color, width = 1.75f, gap = 6f, fade = 8f, dot = 0f, base = 0.76f, top = 0.08f, speed = 58f, ends = 0f)      // its ends fade under [feather]
        PulsePlace.Page -> PulseLook(color, width = 2.5f, gap = 12f, fade = 14f, dot = 0f, base = 0.8f, top = 0.03f, speed = 96f, ends = 0f)
        PulsePlace.Monitor -> PulseLook(color, width = 2.5f, gap = 12f, fade = 14f, dot = 0f, base = 0.78f, top = 0.05f, speed = 96f, ends = 0f)
    }
    override fun deck(p: Palette) = Deck(p.bg, p.card, Color.Transparent, p.card, p.text, p.secondary, Fill, Color.White, 26f)

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = AppleShell(s, page)
    @Composable override fun Home(s: HomeState) = AppleHome(s)
    @Composable override fun Heart(s: HeartState) = AppleHeart(s)
    @Composable override fun Tools(s: ToolsState) = AppleTools(s)
    @Composable override fun Space(s: SpaceState) = AppleSpace(s)
    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Triage.palette.bg), content = content)

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val a = if (first) 26.dp else 0.dp; val b = if (last) 26.dp else 0.dp
        return modifier.clip(RoundedCornerShape(a, a, b, b)).background(Triage.palette.card)
    }
    @Composable override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge)
    @Composable override fun Label(text: String, modifier: Modifier) = Text(capitals(text), modifier.padding(horizontal = 16.dp).semantics { heading() }, color = Triage.palette.text, style = MaterialTheme.typography.titleMedium)
    @Composable override fun Divider(modifier: Modifier) = Sep(modifier)

    /** One color, the words' own: a symbol is green only inside something green you can press. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val p = Triage.palette
        super.Icon(i, said, modifier, if (tint == p.accent && i.name != "check" && i.name != "ok") p.text else tint)
    }
    @Composable override fun Monogram(name: String, modifier: Modifier) = Box(modifier.size(32.dp).background(glass.gray, RoundedCornerShape(9.dp)), contentAlignment = Alignment.Center) { Text(name.take(1).uppercase(), style = MaterialTheme.typography.titleSmall, color = Triage.palette.text) }

    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = AppleFacts(rows, modifier)
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Box(modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) { Accessory(h, null, open) }
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = AppleNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = AppleLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = AppleMeter(m, modifier)
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) { val g = glass; if (fraction == null) androidx.compose.material3.LinearProgressIndicator(modifier.fillMaxWidth().height(6.dp).clip(Capsule), color = Fill, trackColor = g.track) else AppleMeter(MeterSpec(fraction.toDouble(), color = Fill), modifier) }
    @Composable override fun Spinner(modifier: Modifier, color: Color) = ApplePetals(modifier, color)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = AppleEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = AppleNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = AppleButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = AppleIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = AppleTile(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = AppleSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = AppleCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = AppleRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = AppleChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = AppleChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = AppleSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = AppleField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = AppleSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = AppleMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = AppleMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = AppleAlert(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = AppleSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = AppleCover(c, content)
}
