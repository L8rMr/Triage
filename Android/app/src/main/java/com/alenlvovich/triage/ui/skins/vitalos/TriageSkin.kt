package com.alenlvovich.triage.ui.skins.vitalos

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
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
 * Triage's own look: one sentence, one pulse, then readings. The pulse never leaves: big on Home and Heart, and on every
 * other page a living rule under the title. Ink for readings; green only for the pulse and for things you can press.
 */
class TriageSkin : ClassicSkin("vitalos") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    override val extras get() = listOf(Extra("feel", "Feel the Pulse", "Hold the pulse on any page to feel your computer's heart, one tap for each beat."))

    override fun type(p: Palette): Typography {
        fun s(size: Int, line: Int, w: Int = 400, space: Float = 0f) = TextStyle(fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(w), letterSpacing = space.sp)
        return Typography(
            displayLarge = s(76, 80, 500, -1.5f), displayMedium = s(56, 60, 500, -1f), displaySmall = s(32, 38, 600, -0.4f),
            headlineLarge = s(32, 38, 600, -0.4f), headlineMedium = s(28, 34, 600, -0.3f), headlineSmall = s(28, 34, 600, -0.3f),
            titleLarge = s(20, 26, 600), titleMedium = s(17, 24, 600), titleSmall = s(15, 20, 600),
            bodyLarge = s(16, 22), bodyMedium = s(14, 20), bodySmall = s(13, 18),
            labelLarge = s(14, 18, 500), labelMedium = s(13, 18), labelSmall = s(12, 14),
        )
    }

    override fun number(p: Palette, size: Float) = TextStyle(fontSize = size.sp, lineHeight = (size * 1.08f).sp, fontWeight = FontWeight.Medium, letterSpacing = (-size * 0.02f).sp, fontFeatureSettings = "tnum")

    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        PulsePlace.Small -> PulseLook(color, width = 1.75f, gap = 20f, base = 0.82f)
        PulsePlace.Page -> PulseLook(color, gap = 20f)
        PulsePlace.Monitor -> PulseLook(color, gap = 30f, grid = p.line)
    }

    override fun deck(p: Palette) = Deck(p.bg, p.card, Color.Transparent, p.card, p.text, p.secondary, p.accent, p.onAccent, 22f)

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = TriageShell(s, page)
    @Composable override fun Home(s: HomeState) = TriageHome(s)
    @Composable override fun Heart(s: HeartState) = TriageHeart(s)
    @Composable override fun Tools(s: ToolsState) = TriageTools(s)
    @Composable override fun Space(s: SpaceState) = TriageSpace(s)

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier.fillMaxSize().ground(Triage.palette.bg), content = content)

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val r = Triage.palette.radius.dp
        val shape = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
        return modifier.clip(shape).background(Triage.palette.card)
    }

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text,
        style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge)

    @Composable
    override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = MaterialTheme.typography.titleMedium)

    @Composable override fun Divider(modifier: Modifier) = Hairline(modifier)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = TriageNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = TriageLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = TriageMeter(m, modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = TriageEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = TriageNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = TriageButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = TriageIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = TriageRound(a, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = TriageSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = TriageCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = TriageRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = TriageChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = TriageChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = TriageSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = TriageField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = TriageSearch(text, hint, modifier, set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = TriageMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = TriageMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = TriageDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = TriageSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = TriageCover(c, content)
}
