package com.alenlvovich.triage.ui.skins.slumber

import android.graphics.Typeface
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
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
import com.alenlvovich.triage.ui.skin.Extra
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalRowTitle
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

/** The theme's two faces. */
private object Faces {
    private var kept: FontFamily? = null
    private var round: FontFamily? = null

    /** Nunito, a step stronger than it's asked for: its plain weight here is SemiBold, so what a page calls semibold still stands out. */
    val words: FontFamily? get() = kept ?: Kit.assets?.let { a ->
        fun f(file: String, weight: Int) = Font("fonts/Nunito-$file.ttf", a, FontWeight(weight))
        runCatching { FontFamily(f("SemiBold", 400), f("SemiBold", 500), f("Bold", 600), f("ExtraBold", 700), f("ExtraBold", 800)) }.getOrNull()?.also { kept = it }
    }

    /** Sniglet for titles and numbers. It has no Cyrillic, so a letter it lacks comes from Nunito ExtraBold. */
    val title: FontFamily? get() = round ?: Kit.assets?.let { a ->
        fun f(file: String) = android.graphics.fonts.FontFamily.Builder(android.graphics.fonts.Font.Builder(a, "fonts/$file.ttf").build()).build()
        runCatching { FontFamily(Typeface.CustomFallbackBuilder(f("Sniglet-ExtraBold")).addCustomFallback(f("Nunito-ExtraBold")).setSystemFallback("sans-serif").build()) }.getOrNull()?.also { round = it }
    }
}

/**
 * Slumber Party: a glittery vanity case from 1998, open on the carpet. A mirror with bulbs shows the computer's pulse, every
 * reading is a tube of lip gloss, every page is a pan of color, and the computer's name is spelled in letter beads. One rule
 * holds it together: glitter and shine belong to the case and the gloss, and the page itself is calm, flat, and nearly white.
 */
class SlumberSkin : ClassicSkin("slumber") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    override val extras get() = listOf(
        Extra("feel", "Feel the Pulse", "Hold the pulse to feel each beat."),
        Extra(GLITTER, "Glitter", "The flecks in the case and in the lip gloss."),
        Extra(BEADS, "Name in Beads", "Your computer's name on a string, at the top."),
        Extra(CLIPS, "Butterfly Clips", "One on the hinge on Home, or two at the corners of a tablet."),
    )

    override fun palette(dark: Boolean): Palette = kit?.palette(dark)?.let { it.copy(font = Faces.words ?: it.font) } ?: super.palette(dark)

    override fun type(p: Palette): Typography {
        fun s(size: Float, line: Int, weight: Int = 500) = TextStyle(fontFamily = p.font, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(weight), letterSpacing = 0.sp)
        fun big(size: Float, line: Int) = TextStyle(fontFamily = Faces.title ?: p.font, fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 0.2.sp)
        return Typography(
            displayLarge = big(52f, 50), displayMedium = big(44f, 44), displaySmall = big(34f, 38),
            headlineLarge = big(29f, 34), headlineMedium = big(24f, 30), headlineSmall = big(23f, 29),
            titleLarge = big(21f, 27), titleMedium = s(16f, 21, 800), titleSmall = s(15f, 19, 800),
            bodyLarge = s(16f, 22), bodyMedium = s(15f, 20), bodySmall = s(14f, 18),
            labelLarge = s(15f, 20, 800), labelMedium = s(13f, 16, 800), labelSmall = s(12f, 15, 800),
        )
    }
    override fun number(p: Palette, size: Float) = TextStyle(fontFamily = Faces.title ?: p.font, fontWeight = FontWeight.ExtraBold, fontSize = size.sp, lineHeight = (size * 0.88f).sp)

    override fun pulseInk(p: Palette, level: Level) = kit?.pulseState(level, p.dark) ?: super.pulseInk(p, level)
    /** Raspberry on the glass, with a soft light around it that costs no blur. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook {
        val glass = Cases.coat(p.dark).mirror[1]
        val look = PulseLook(color, old = 0.35f, gap = 26f, dot = 1.5f, ends = 0f, base = 0.735f, top = 0.12f, halo = color, ahead = color.copy(alpha = 0.4f).compositeOver(glass))
        return when (place) {
            PulsePlace.Small -> look.copy(width = 2f, gap = 18f, speed = 95f)
            PulsePlace.Page -> look.copy(width = 2.6f, speed = 125f)
            PulsePlace.Monitor -> look.copy(width = 3f, speed = 145f)
        }
    }

    /** Remote's pad is a white card, and its keys are the white candy; one that's held or on turns raspberry. */
    override fun deck(p: Palette): Deck {
        val c = Cases.coat(p.dark)
        return Deck(c.page, c.white, c.hem, c.softLow, c.heading, c.dim, c.rasp, c.onRasp, 16f, face = { on ->
            val d = 1.dp.toPx(); val r = CornerRadius(minOf(12 * d, size.minDimension / 3))
            drawRoundRect(if (on) c.under else c.softEdge.copy(alpha = 0.55f), Offset(0f, 2 * d), size, r)
            drawRoundRect(Brush.verticalGradient(if (on) c.candy else listOf(c.softTop, c.softLow)), cornerRadius = r)
            if (!on) drawRoundRect(c.softEdge, Offset(0.75f * d, 0.75f * d), Size(size.width - 1.5f * d, size.height - 1.5f * d), r, style = Stroke(1.5f * d))
        }, well = {
            val d = 1.dp.toPx(); val r = CornerRadius(20 * d)
            drawRoundRect(c.white, cornerRadius = r); drawRoundRect(Brush.verticalGradient(listOf(c.well.copy(alpha = 0.14f), Color.Transparent), 0f, 9 * d), cornerRadius = r)
            drawRoundRect(c.hem, Offset(0.75f * d, 0.75f * d), Size(size.width - 1.5f * d, size.height - 1.5f * d), r, style = Stroke(1.5f * d))
        })
    }

    @Composable override fun Frame(content: @Composable () -> Unit) = CompositionLocalProvider(LocalRowTitle provides MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.ExtraBold)) { content() }
    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = SlumberShell(s, page)
    @Composable override fun Page(route: String, page: @Composable () -> Unit) = CompositionLocalProvider(LocalRoute provides route) { page() }
    @Composable override fun Home(s: HomeState) = SlumberHome(s)
    @Composable override fun Heart(s: HeartState) = SlumberHeart(s)
    @Composable override fun Tools(s: ToolsState) = SlumberTools(s)
    @Composable override fun Space(s: SpaceState) = SlumberSpace(s)
    @Composable override fun Own() = CaseColors()

    @Composable override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) = SlumberBackdrop(modifier, content)

    /** A white card. A long list is one tall card, drawn a row at a time. */
    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val c = coat
        if (LocalAsk.current) return modifier.card(c, 20.dp, if (c.dark) c.field else Color(0xFFFFEAF4)).clip(RoundedCornerShape(20.dp))
        if (first && last) return modifier.card(c).clip(RoundedCornerShape(20.dp))
        val a = if (first) 20.dp else 0.dp; val b = if (last) 20.dp else 0.dp
        return modifier.drawWithCache {
            val more = 40.dp.toPx(); val w = 1.5.dp.toPx(); val at = round(Rect(0f, if (first) 0f else -more, size.width, size.height + if (last) 0f else more), 20.dp.toPx()); val body = at.path(); val pen = at.out(-w / 2).path()
            onDrawBehind { clipRect { drawPath(body, c.white); drawPath(pen, c.line, style = Stroke(w)) } }
        }.clip(RoundedCornerShape(a, a, b, b))
    }

    @Composable override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val c = coat; val t = MaterialTheme.typography; val page = kind != TitleKind.Sheet || LocalAsk.current
        Text(text, modifier.semantics { heading() }, color = if (page) c.rasp else c.heading, style = if (page) t.headlineLarge else t.headlineSmall)
    }
    @Composable override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }, color = coat.heading, style = MaterialTheme.typography.titleLarge.copy(fontSize = 17.sp, lineHeight = 22.sp))

    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) {
        val c = coat
        // what Triage can see in an AI's request is the page's one warning: name and all, it's on yellow
        if (LocalAsk.current && title.startsWith("What Triage")) Column(modifier.fillMaxWidth().card(c, 20.dp, c.needs, c.needsEdge, 2.dp).padding(horizontal = 16.dp, vertical = 14.dp), Arrangement.spacedBy(6.dp)) { Label(title, Modifier); content() }
        else Column(modifier.fillMaxWidth()) {
            if (title.isNotEmpty()) Label(title, Modifier.padding(start = 2.dp, bottom = 7.dp))
            if (card) Column(surface(Modifier.fillMaxWidth(), first = true, last = true), content = content) else Column(verticalArrangement = Arrangement.spacedBy(8.dp), content = content)
        }
    }

    @Composable override fun Divider(modifier: Modifier) { val c = coat.line; Box(modifier.fillMaxWidth().height(1.dp).drawBehind { drawRect(c.copy(alpha = 0.7f)) }) }
    @Composable override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, Arrangement.spacedBy(5.dp)) {
        val ask = LocalAsk.current
        for ((i, t) in rows) Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) { if (!ask) Icon(i, null, Modifier.size(22.dp), coat.softInk); Text(t, color = coat.ink, style = MaterialTheme.typography.bodyLarge) }
    }
    @Composable override fun code(style: TextStyle) = super.code(style).copy(color = coat.ink, fontSize = 15.sp, lineHeight = 24.sp, fontWeight = FontWeight.SemiBold)
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = PulseBar(h, modifier.padding(start = 16.dp, end = 16.dp, top = 11.dp, bottom = 9.dp), open)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = SlumberNeed(n, modifier, across = LocalConfiguration.current.screenWidthDp >= 600 && LocalDensity.current.fontScale <= 1.3f)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = SlumberLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) {
        val c = coat; val p = Triage.palette; val own = m.color; val route = LocalRoute.current
        // a bar that doesn't say what it measures takes the color of its page's reading
        val gloss = c.gloss(when { "network" in route || "wifi" in route -> "network"; "sensors" in route -> "heat"; "apps" in route -> "processor"; else -> "storage" })
        // a row's own small bar is thin and flat; a color made from the words' ink is only "some color", so it's the heart's
        if (own != null) ThinBar(m.fraction.toFloat(), if (own.copy(alpha = 1f) == p.text) c.pan("heart") else own, modifier)
        else if ((m.height ?: 20.dp) < 12.dp && m.mark == null) Tube(m.fraction.toFloat(), gloss, modifier, tall = 16.dp, cap = false)
        else Tube(m.fraction.toFloat(), gloss, modifier, m.mark?.toFloat(), tall = 24.dp)
    }
    @Composable override fun Progress(fraction: Float?, modifier: Modifier) = SlumberProgress(fraction, modifier)
    @Composable override fun Empty(title: String, line: String?, modifier: Modifier) = SlumberEmpty(title, line, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = SlumberNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = SlumberButton(b, modifier, content)
    @Composable override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) = SlumberIconButton(enabled, chosen, modifier, onClick, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = SlumberRound(a, modifier)
    @Composable override fun Monogram(name: String, modifier: Modifier) = SlumberMonogram(name, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = SlumberSwitch(on, enabled, modifier, change)
    @Composable override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = SlumberCheck(state, enabled, modifier, tap)
    @Composable override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) = SlumberRadio(on, enabled, modifier, tap)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = SlumberChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = SlumberChip(text, icon, on, modifier, tap)
    @Composable override fun Slider(s: SliderSpec, modifier: Modifier) = SlumberSlider(s, modifier)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = SlumberField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = SlumberField(searchSpec(text, hint, set, go, 20.dp), modifier.fillMaxWidth())
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = SlumberMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = SlumberMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = SlumberDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = SlumberSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = SlumberCover(c, content)
}
