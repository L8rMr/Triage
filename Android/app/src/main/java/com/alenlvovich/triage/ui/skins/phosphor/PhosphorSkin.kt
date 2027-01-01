package com.alenlvovich.triage.ui.skins.phosphor

import androidx.compose.foundation.layout.Box
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontSynthesis
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.R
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
import com.alenlvovich.triage.ui.skin.Extra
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
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/**
 * Phosphor: a video terminal of 1987. One green in four strengths, one size of letter (and twice that for a headline),
 * lines two thick, and everything on cells ten wide. The pulse is the only curve.
 */
class PhosphorSkin : ClassicSkin("phosphor") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    override val roundInList get() = true
    override val extras get() = listOf(
        Extra(SCAN, "Scan Lines", "The faint rows of a glass screen."),
        Extra(GLOW, "Glow", "The soft light around letters."),
        Extra("feel", "Feel the Pulse", "Hold the pulse on any page to feel your computer's heart, one tap for each beat."),
    )

    override fun palette(dark: Boolean): Palette = kit?.palette(true)?.copy(track = Quarter, hint = Half, fontScale = 1.7f) ?: super.palette(dark)

    /** Capitals for a question's title, which sits on a box's line: the letters change, not the words, so it's still read aloud as a sentence. */
    private val caps by lazy { FontFamily(Font(R.font.vt323_caps)) }

    override fun type(p: Palette): Typography {
        fun s(size: Int = 25, line: Int = 24, face: FontFamily? = kit?.font("body")) = TextStyle(fontFamily = face, fontSize = size.sp, lineHeight = line.sp, letterSpacing = 0.sp, fontFeatureSettings = "\"liga\" 0, \"clig\" 0", fontSynthesis = FontSynthesis.None)
        val one = s(); val two = s(50, 48)
        return Typography(s(75, 66), two, two, two, two, two, s(face = caps), one, one, one, one, one, s(line = 22), one, one)
    }
    override fun number(p: Palette, size: Float) = type(p).let { if (size >= 60) it.displayLarge else if (size >= 28) it.headlineLarge else it.bodyLarge }
    @Composable override fun code(style: TextStyle) = style.copy(color = Bold)

    override fun pulseInk(p: Palette, level: Level) = Bold
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val live = color == Bold
        val look = PulseLook(color, width = 2f, dot = if (live) 1.6f else 0f, base = 0.74f, top = 0.08f, ends = 0f, ahead = if (live) Half else color, halo = if (live) Normal else null)
        return when (place) {
            PulsePlace.Page -> look.copy(speed = 112f, gap = 16.5f, base = 0.8f)
            PulsePlace.Monitor -> look.copy(speed = 112f, gap = 16.5f, ticks = Quarter)
            PulsePlace.Small -> look.copy(speed = 70f, gap = 10f, width = 1.5f, base = 0.78f, top = 0.04f)
        }
    }

    override fun deck(p: Palette) = Deck(Glass, Glass, Half, Glass, Normal, Half, p.accent, Glass, 0f, words = type(p).bodyLarge,
        face = { on -> if (on) drawRect(p.accent) else { drawRect(Glass); edges(Normal) } }, well = { drawRect(Glass); edges(Half) })

    @Composable override fun Frame(content: @Composable () -> Unit) = Cells(content)
    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = PhosphorShell(s, page)
    @Composable override fun Home(s: HomeState) = PhosphorHome(s)
    @Composable override fun Heart(s: HeartState) = PhosphorHeart(s)
    @Composable override fun Tools(s: ToolsState) = PhosphorTools(s)
    @Composable override fun Space(s: SpaceState) = PhosphorSpace(s)

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) {
        val scan = !LocalScanned.current && rememberExtra(SCAN)
        CompositionLocalProvider(LocalScanned provides true) { Box(modifier.fillMaxSize().scanLines(scan).ground(Glass), content = content) }
    }

    /** Inside a group that has its box already, a card is only its words, drawn out to where the group's own begin. */
    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier = if (!LocalBoxed.current) modifier.titledBox(first, last, Half) else modifier.layout { m, c ->
        val out = 16.dp.roundToPx()
        val it = m.measure(c.offset(out * 2, out * 2)); layout((it.width - out * 2).coerceAtLeast(0), (it.height - out * 2).coerceAtLeast(0)) { it.place(-out, -out) }
    }

    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) = CompositionLocalProvider(LocalBoxed provides false) {
        Column(modifier) {
            Box {
                Column(Modifier.padding(top = if (title.isEmpty()) 0.dp else 12.dp).fillMaxWidth().titledBox(true, true, Half, gap = false).let { if (card) it.padding(top = if (title.isEmpty()) 0.dp else 12.dp) else it.padding(start = 14.dp, end = 14.dp, top = 15.dp, bottom = 10.dp) }) {
                    CompositionLocalProvider(LocalBoxed provides !card) { content() }
                }
                if (title.isNotEmpty()) Label(title, Modifier)
            }
        }
    }

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier) {
        for ((_, t) in rows) Text(t, color = Normal, style = MaterialTheme.typography.bodyLarge.copy(textIndent = androidx.compose.ui.text.style.TextIndent(restLine = 20.sp)))
    }
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = BeatStrip(h, modifier.fillMaxWidth().padding(horizontal = 15.dp, vertical = 6.dp), open)

    /** The kit's own dots, at a whole number of the screen's: a hair of extra room, so 24 is 24 and not 18. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val drawn = i.name?.let { n -> remember(n, i.chosen) { kit?.icon(n, i.chosen, true) } } ?: InsteadOf[i.vector.name.substringAfterLast('.')]?.let { n -> remember(n) { kit?.icon(n) } }
        val painter = drawn ?: rememberVectorPainter(i.vector)
        val filter = if (tint == Color.Unspecified) null else ColorFilter.tint(tint)
        val spoken = if (said == null) Modifier else Modifier.semantics { contentDescription = said; role = Role.Image }
        Box(modifier.then(spoken).size(24.dp).drawBehind {
            val more = if (drawn == null) 0f else size.minDimension * 0.05f
            translate(-more / 2, -more / 2) { with(painter) { draw(Size(size.width + more, size.height + more), colorFilter = filter) } }
        })
    }

    @Composable override fun Title(text: String, kind: TitleKind, modifier: Modifier) = PhosphorTitle(text, kind, modifier)
    @Composable override fun Label(text: String, modifier: Modifier) = PhosphorLabel(text, modifier)
    @Composable override fun Divider(modifier: Modifier) = Box(modifier.fillMaxWidth().height(2.dp).drawBehind { drawRect(Quarter, Offset.Zero) })
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = PhosphorNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = PhosphorLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = Box(modifier.fillMaxWidth().height(14.dp).bar(m.fraction.toFloat(), if (m.stress >= 0.6) Bold else Normal))
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = Box(modifier.height(14.dp).bar(fraction ?: 0f, Normal))
    @Composable override fun Spinner(modifier: Modifier, color: Color) = PhosphorSpinner(modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = PhosphorEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = PhosphorNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = PhosphorButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = PhosphorIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = KeyRow(listOf(a.title), modifier, enabled = { a.enabled }) { a.run() }
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = PhosphorSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = PhosphorCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = PhosphorRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = PhosphorChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = PhosphorChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = PhosphorSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = PhosphorField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = PhosphorSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = PhosphorMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = PhosphorMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = PhosphorDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = PhosphorSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = PhosphorCover(c, content)

    private companion object {
        /** The nearest drawing in the kit for the few of Material's it has no name for. */
        val InsteadOf = mapOf("Refresh" to "convert", "Sync" to "convert", "RotateRight" to "convert", "RotateLeft" to "convert", "UnfoldMore" to "down", "Star" to "ok", "Terminal" to "document", "Code" to "document", "Email" to "send", "Mail" to "send",
            "OpenInNew" to "send", "Mic" to "volume", "VolumeDown" to "volume", "SdStorage" to "storage", "Science" to "tools", "Sort" to "list", "Fullscreen" to "remote", "FullscreenExit" to "remote", "Cloud" to "network", "Link" to "network", "Draw" to "rename", "EditNote" to "rename",
            "KeyboardHide" to "down", "NotificationsOff" to "alerts", "VisibilityOff" to "preview", "SelectAll" to "grid", "Battery" to "battery", "NightsStay" to "sleep", "BrightnessLow" to "displayoff", "SignalCellularAlt" to "history", "QrCodeScanner" to "grid", "CameraAlt" to "privacy")
    }
}
