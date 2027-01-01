package com.alenlvovich.triage.ui.skin

import androidx.compose.animation.AnimatedVisibility
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material.icons.outlined.Cancel
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.paint
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.PulseLook
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.VitalFill
import com.alenlvovich.triage.ui.theme.Backdrop
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Readable
import com.alenlvovich.triage.ui.theme.Triage
import com.alenlvovich.triage.ui.theme.tabIcon

/**
 * The starting point for every theme: Material's shapes in the theme's colors, the way all of them looked before each
 * had a skin. A theme overrides what its era drew differently and keeps the rest, so it works from the first line.
 */
@OptIn(ExperimentalMaterial3Api::class)
open class ClassicSkin(final override val id: String) : Skin {
    /** This theme's part of the kit; null until it has one. */
    protected val kit: KitTheme? get() = Kit.theme(id)

    override val modes: Boolean get() = id == "vitalos" || id == "apple" || id == "win11" || kit?.scheme == "both"
    override val darkOnAuto: Boolean get() = false
    override val extras: List<Extra> get() = emptyList()
    override val titlesInShell: Boolean get() = false
    override val roundInList: Boolean get() = false

    /** The app's built-in colors, and the kit's where the app has none: the four new themes, and dark for themes that had only light. A finished skin uses `kit!!.palette(dark)`. */
    override fun palette(dark: Boolean): Palette {
        val own = Palette.builtIn(id, dark); val k = kit
        val night = k?.scheme == "dark" || dark && k?.scheme == "both"
        if (k == null || id !in setOf("rpg", "rig", "daybook", "flip", "slumber") && (!night || own.dark)) return own
        val p = k.palette(night)
        // an accent made for filling a button isn't always one you can read as a word
        return if (Readable.contrast(p.accent, p.card) >= 3.0) p else p.copy(accent = p.text, onAccent = p.card)
    }

    /** Material's sizes in the theme's face (monospace for mono themes), scaled like the iPhone's fontScale. */
    override fun type(p: Palette): Typography {
        val base = Typography()
        val family = p.font ?: if (p.mono) FontFamily.Monospace else null
        fun TextStyle.t(): TextStyle {
            var s = this
            if (family != null) s = s.copy(fontFamily = family)
            if (p.fontScale != 1f) s = s.copy(fontSize = s.fontSize * p.fontScale, lineHeight = s.lineHeight * p.fontScale)
            if (p.condensed) s = s.copy(letterSpacing = (-0.02).em)
            return s
        }
        return Typography(
            displayLarge = base.displayLarge.t(), displayMedium = base.displayMedium.t(), displaySmall = base.displaySmall.t(),
            headlineLarge = base.headlineLarge.t(), headlineMedium = base.headlineMedium.t(), headlineSmall = base.headlineSmall.t(),
            titleLarge = base.titleLarge.t(), titleMedium = base.titleMedium.t(), titleSmall = base.titleSmall.t(),
            bodyLarge = base.bodyLarge.t(), bodyMedium = base.bodyMedium.t(), bodySmall = base.bodySmall.t(),
            labelLarge = base.labelLarge.t(), labelMedium = base.labelMedium.t(), labelSmall = base.labelSmall.t(),
        )
    }

    override fun number(p: Palette, size: Float): TextStyle {
        val own = p.font != null || p.condensed || p.cardStyle == CardStyle.Quiet
        return TextStyle(fontFamily = p.font ?: if (own) null else FontFamily.Monospace, fontWeight = FontWeight.Bold, fontSize = (size * (if (own) p.fontScale else 1f)).sp, lineHeight = (size * 1.1f).sp)
    }

    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = PulseLook(color, width = 2f, old = 1f, glow = if (p.glow) 6f else 0f, ends = 0f, base = 0.74f, top = 0.08f,
        grid = if (place == PulsePlace.Monitor) color.copy(alpha = 0.08f) else null, dot = if (place == PulsePlace.Monitor) 1.5f else 0f, ring = p.card)

    override fun pulseInk(p: Palette, level: Level): Color = when (level) { Level.Normal -> p.good; Level.Elevated -> p.heat; Level.Critical -> p.warn }

    override fun deck(p: Palette): Deck = Deck(p.bg, p.card, p.stroke, p.card, p.text, p.secondary, p.accent, p.onAccent, minOf(p.radius, 16f))

    @Composable override fun Frame(content: @Composable () -> Unit) = content()

    // MARK: The shell: a title bar on top, five tabs at the bottom (or down the side on a wide screen)

    @OptIn(ExperimentalLayoutApi::class)
    @Composable
    override fun Shell(s: ShellState, page: @Composable () -> Unit) {
        val p = Triage.palette
        if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
        BoxWithConstraints(Modifier.fillMaxSize().background(p.bg)) {
            val rail = maxWidth >= 600.dp && s.tabs.isNotEmpty()
            Row(Modifier.fillMaxSize()) {
                if (rail) NavigationRail(containerColor = p.card, contentColor = p.text) {
                    Spacer(Modifier.weight(1f))
                    for (t in s.tabs) NavigationRailItem(selected = s.under == t, onClick = { s.go(t) }, icon = { Icon(p.tabIcon(t.name.lowercase(), t.icon), null, name = null) }, label = { TabWord(t.title) },
                        colors = NavigationRailItemDefaults.colors(selectedIconColor = p.accent, selectedTextColor = p.accent, indicatorColor = p.accent.copy(alpha = 0.14f), unselectedIconColor = p.secondary, unselectedTextColor = p.secondary))
                    Spacer(Modifier.weight(1f))
                }
                Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                    TopAppBar(
                        title = {
                            if (s.here == null || s.computer == null) Column {
                                Text(s.title, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                s.about?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1) }
                            }
                        },
                        navigationIcon = {
                            if (s.back != null) IconButton(s.back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.text) }
                            else s.computer?.let { ComputerName(it) }
                        },
                        actions = {
                            s.actions?.invoke(this)
                            if (s.here != null && s.computer != null) AlertsButton(s)
                            if (s.computer != null || s.help != null) HelpButton(s)
                        },
                        colors = TopAppBarDefaults.topAppBarColors(containerColor = p.bg, titleContentColor = p.text, navigationIconContentColor = p.text, actionIconContentColor = p.text),
                    )
                    // the pulse is on every page; Home, Heart, and Remote have their own
                    if (!s.pulseInPage) Row(Modifier.fillMaxWidth().padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        PulseButton(s.heart, Modifier.weight(1f).height(32.dp), open = s.openHeart)
                        HeartWord(s.heart)
                    }
                    Box(Modifier.weight(1f).fillMaxWidth().let { if (rail) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                        page()
                        StatusPill(s.status, Modifier.align(Alignment.TopCenter).padding(top = 4.dp))
                    }
                    s.banner?.let { BannerRow(it) }
                    if (!rail && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) NavigationBar(containerColor = if (p.cardStyle == CardStyle.Quiet) p.bg else p.card, contentColor = p.text, tonalElevation = 0.dp) {
                        for (t in s.tabs) NavigationBarItem(selected = s.under == t, onClick = { s.go(t) },
                            icon = { Icon(p.tabIcon(t.name.lowercase(), t.icon), null, name = null) }, label = { TabWord(t.title) },   // the theme's era: pixels on Phosphor
                            colors = NavigationBarItemDefaults.colors(selectedIconColor = p.accent, selectedTextColor = p.accent, indicatorColor = p.accent.copy(alpha = 0.14f), unselectedIconColor = p.secondary, unselectedTextColor = p.secondary))
                    }
                }
            }
        }
    }

    @Composable override fun Page(route: String, page: @Composable () -> Unit) = page()
    @Composable override fun Home(s: HomeState) = ClassicHome(s)
    @Composable override fun Heart(s: HeartState) = ClassicHeart(s)
    @Composable override fun Tools(s: ToolsState) = ClassicTools(s)
    @Composable override fun Space(s: SpaceState) = ClassicSpace(s)
    @Composable override fun Own() {}

    // MARK: Surfaces and words

    @Composable
    override fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) {
        val p = Triage.palette
        Box(modifier.fillMaxSize().drawBehind {
            drawRect(p.bg)
            when (p.backdrop) {
                Backdrop.Pinstripe -> { var y = 0f; while (y < size.height) { drawRect(Color.White.copy(alpha = 0.45f), Offset(0f, y), Size(size.width, 2f)); y += 4f } }
                Backdrop.Scanlines -> { var y = 0f; while (y < size.height) { drawRect(Color.Black.copy(alpha = 0.28f), Offset(0f, y), Size(size.width, 1f)); y += 3f } }
                Backdrop.Plain -> {}
            }
        }.ground(), content = content)
    }

    /**
     * The Mac's card styles on the phone (ThemedCard in Models.swift): Win95's bevel, System 7's frame and hard shadow,
     * Aqua's gloss, XP's blue rim, Phosphor's dashes. Corners are exactly the theme's radius.
     */
    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val p = Triage.palette
        val r = p.radius.dp
        if (!first || !last) {
            // one row of a long card: the fill, rounded only at the ends
            val fill = when (p.cardStyle) { CardStyle.Aqua, CardStyle.Xp, CardStyle.OneBit -> Color.White; else -> p.card }
            val part = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
            return modifier.clip(part).background(fill, part)
        }
        val shape = if (p.radius == 0f) RectangleShape else RoundedCornerShape(r)
        return when (p.cardStyle) {
            CardStyle.Quiet -> modifier.clip(shape).background(p.card, shape)
            CardStyle.Glass -> modifier.clip(shape).background(p.card, shape).border(0.5.dp, p.stroke.copy(alpha = 0.7f), shape)
            CardStyle.Flat -> modifier.clip(shape).background(p.card, shape).border(1.dp, p.stroke.copy(alpha = 0.6f), shape)
            CardStyle.Bevel -> modifier.background(p.card).drawBehind {
                // sunken, like a Windows 95 group box: dark on the top-left edge, white on the bottom-right
                val w = size.width; val h = size.height
                drawLine(Palette.hex(0x808080), Offset(0f, 0f), Offset(w, 0f), 2f)
                drawLine(Palette.hex(0x808080), Offset(0f, 0f), Offset(0f, h), 2f)
                drawLine(Color.White, Offset(0f, h - 1), Offset(w, h - 1), 2f)
                drawLine(Color.White, Offset(w - 1, 0f), Offset(w - 1, h), 2f)
            }
            CardStyle.OneBit -> modifier.drawBehind {
                drawRect(Color.Black, topLeft = Offset(2.dp.toPx(), 2.dp.toPx()), size = size)
                drawRect(Color.White)
                drawRect(Color.Black, style = Stroke(1.dp.toPx()))
            }
            CardStyle.Aqua -> modifier.shadow(2.dp, shape).background(Brush.verticalGradient(listOf(Color.White, Palette.hex(0xF2F2F2))), shape).border(1.dp, Palette.hex(0xA5A5A5), shape)
            CardStyle.Xp -> modifier.clip(shape).background(Color.White, shape).border(1.dp, Palette.hex(0x7F9DB9), shape)
            CardStyle.Dashed -> modifier.background(p.card).drawBehind {
                drawRect(p.stroke, style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))))
            }
        }
    }

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineSmall else MaterialTheme.typography.headlineLarge.copy(letterSpacing = (-0.6).sp)
        Text(text, modifier.semantics { heading() }, color = Triage.palette.text, style = style, fontWeight = FontWeight.Bold)
    }

    @Composable
    override fun Label(text: String, modifier: Modifier) = Text(text, modifier.semantics { heading() }, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.secondary)

    @Composable
    override fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit) {
        if (!card) { Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) { Label(title, Modifier); content() }; return }
        Column(modifier) {
            if (title.isNotEmpty()) Label(title, Modifier.padding(bottom = 8.dp))
            Column(surface(Modifier.fillMaxWidth(), first = true, last = true), content = content)
        }
    }

    @Composable override fun Scrolled(at: ScrollableState, modifier: Modifier, content: @Composable () -> Unit) = content()
    @Composable override fun code(style: TextStyle): TextStyle = style.copy(fontFamily = FontFamily.Monospace)

    @Composable
    override fun Divider(modifier: Modifier) = androidx.compose.material3.HorizontalDivider(modifier, color = Triage.palette.stroke.copy(alpha = 0.5f))

    @Composable
    override fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        for ((i, text) in rows) Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(i, null, Modifier.size(22.dp), Triage.palette.accent)
            Text(text, color = Triage.palette.text, style = MaterialTheme.typography.bodyLarge)
        }
    }

    @Composable
    override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Row(modifier.fillMaxWidth().padding(end = 16.dp, top = 4.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        PulseButton(h, Modifier.weight(1f).height(38.dp), open = open)
        HeartWord(h)
    }

    /** The kit's drawing when this theme has one, else Material's. Tinted unless the kit's icons carry their own colors. */
    @Composable
    override fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color) {
        val p = Triage.palette
        val drawn = if (iconsFromKit) i.name?.let { n -> androidx.compose.runtime.remember(id, n, i.chosen, p.dark) { kit?.icon(n, i.chosen, p.dark) } } else null
        val painter = drawn ?: rememberVectorPainter(i.vector)
        val filter = if (tint == Color.Unspecified || (drawn != null && kit?.tint == false)) null else ColorFilter.tint(tint)
        val spoken = if (said == null) Modifier else Modifier.semantics { contentDescription = said; role = Role.Image }
        Box(modifier.then(spoken).size(24.dp).paint(painter, colorFilter = filter, contentScale = ContentScale.Fit))
    }
    /** A skin that's been drawn turns this on; until then a theme keeps the icons it had. */
    protected open val iconsFromKit: Boolean get() = false

    @Composable
    override fun Need(n: NeedSpec, modifier: Modifier) {
        val p = Triage.palette
        Column(surface(modifier.fillMaxWidth(), first = true, last = true).padding(16.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(n.icon, null, Modifier.padding(top = 2.dp).size(22.dp), n.tone.of(p))
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(n.title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                    if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                }
            }
            n.act?.let { a ->
                Spacer(Modifier.height(14.dp))
                Button(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Soft, true, true, Place.Page, n.run), Modifier.fillMaxWidth()) { Text(a) }
            }
        }
    }

    @Composable
    override fun Level(l: LevelSpec, modifier: Modifier) {
        val p = Triage.palette
        val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
        Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 60.dp).padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(l.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text(l.value, style = MaterialTheme.typography.bodyLarge, color = p.secondary, textAlign = TextAlign.End)
                if (l.open != null) com.alenlvovich.triage.ui.skin.Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(20.dp), tint = p.secondary)
            }
            Meter(MeterSpec(l.fraction, l.stress, l.mark), Modifier.fillMaxWidth())
            l.note?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        }
    }

    @Composable
    override fun Meter(m: MeterSpec, modifier: Modifier) {
        val p = Triage.palette
        val h = m.height ?: if (p.oneBit) 7.dp else 3.dp
        Box(modifier.fillMaxWidth().height(h).clip(RoundedCornerShape(50)).background(p.text.copy(alpha = 0.1f))) {
            val fill = Modifier.fillMaxWidth(m.fraction.coerceIn(0.01, 1.0).toFloat()).fillMaxHeight().clip(RoundedCornerShape(50))
            if (p.oneBit) VitalFill(m.stress, fill) else Box(fill.background(m.color ?: if (m.stress >= 0.75) p.warn else if (m.stress >= 0.6) p.heat else p.text))
        }
    }

    @Composable
    override fun Progress(fraction: Float?, modifier: Modifier) {
        val p = Triage.palette
        if (fraction == null) androidx.compose.material3.LinearProgressIndicator(modifier, color = p.accent, trackColor = p.track)
        else androidx.compose.material3.LinearProgressIndicator({ fraction.coerceIn(0f, 1f) }, modifier, color = p.accent, trackColor = p.track)
    }

    @Composable
    override fun Spinner(modifier: Modifier, color: Color) {
        // drawn here so it still reads as one with the phone's animations off, where Material's stops as a dot
        val turn by rememberInfiniteTransition(label = "wait").animateFloat(0f, 360f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "turn")
        androidx.compose.foundation.Canvas(modifier.progressSemantics().size(22.dp)) {
            val w = 2.dp.toPx(); val at = Offset(w / 2, w / 2); val s = Size(size.width - w, size.height - w)
            drawArc(color.copy(alpha = color.alpha * 0.25f), 0f, 360f, false, at, s, style = Stroke(w))
            drawArc(color, turn - 90f, 100f, false, at, s, style = Stroke(w, cap = androidx.compose.ui.graphics.StrokeCap.Round))
        }
    }

    @Composable
    override fun Empty(title: String, line: String?, modifier: Modifier) {
        val p = Triage.palette
        Column(modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = p.secondary)
            line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        }
    }

    @Composable
    override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
        val p = Triage.palette
        Row(modifier.background(p.text, RoundedCornerShape(26.dp)).padding(start = 18.dp, end = if (act == null) 18.dp else 8.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = p.bg)
            if (act != null) Text(act, Modifier.padding(start = 8.dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = run).padding(horizontal = 14.dp, vertical = 12.dp), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold, color = p.bg)
        }
    }

    // MARK: Controls

    @Composable
    override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
        val p = Triage.palette; val c = MaterialTheme.colorScheme
        // a question's answers are words, the way Android asks
        val words = b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger || b.place == Place.Yes || b.place == Place.No
        if (words) {
            val ink = if (b.kind == ButtonKind.TextDanger || b.kind == ButtonKind.Danger) p.warn else c.primary
            androidx.compose.material3.TextButton(b.onClick, modifier, b.enabled, colors = ButtonDefaults.textButtonColors(contentColor = ink)) { content() }
            return
        }
        val shape = if (b.big) RoundedCornerShape(if (p.radius >= 12) 25.dp else p.radius.dp) else if (p.radius >= 12) ButtonDefaults.shape else RoundedCornerShape(p.radius.dp)
        if (b.kind == ButtonKind.Other) {
            androidx.compose.material3.OutlinedButton(b.onClick, modifier, b.enabled, shape = shape, border = BorderStroke(1.dp, p.stroke)) { content() }
            return
        }
        val fill = when (b.kind) { ButtonKind.Soft -> p.text.copy(alpha = 0.08f); ButtonKind.Danger -> c.error; else -> c.primary }
        val ink = when (b.kind) { ButtonKind.Soft -> p.text; ButtonKind.Danger -> c.onError; else -> c.onPrimary }
        androidx.compose.material3.Button(b.onClick, if (b.big) modifier.heightIn(min = 50.dp) else modifier, b.enabled, shape = shape, colors = ButtonDefaults.buttonColors(containerColor = fill, contentColor = ink), elevation = null,
            contentPadding = if (b.big) PaddingValues(horizontal = 18.dp, vertical = 12.dp) else ButtonDefaults.ContentPadding) {
            if (b.big) androidx.compose.material3.ProvideTextStyle(MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold)) { content() } else content()
        }
    }

    @Composable
    override fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) =
        androidx.compose.material3.IconButton(onClick, if (chosen) modifier.background(Triage.palette.pick, RoundedCornerShape(8.dp)) else modifier, enabled) { content() }

    @Composable
    override fun Round(a: ActionSpec, modifier: Modifier) {
        val p = Triage.palette
        val shape = RoundedCornerShape(if (p.radius < 12) p.radius.dp else if (a.square) 18.dp else 30.dp)
        Column(modifier.clip(RoundedCornerShape(12.dp)).clickable(enabled = a.enabled, role = Role.Button, onClick = a.run).padding(vertical = 4.dp).alpha(if (a.enabled) 1f else 0.4f),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(60.dp).background(p.card, shape).let { if (p.cardStyle != CardStyle.Quiet) it.border(1.dp, p.stroke, shape) else it }, contentAlignment = Alignment.Center) { Icon(a.icon, null, Modifier.size(25.dp), p.accent) }
            Text(a.title, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Medium, color = p.text, textAlign = TextAlign.Center)
        }
    }

    @Composable
    override fun Monogram(name: String, modifier: Modifier) {
        val p = Triage.palette
        Box(modifier.size(36.dp).background(p.pick, RoundedCornerShape(50)), contentAlignment = Alignment.Center) {
            Text(name.take(1).uppercase(), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.onPick)
        }
    }

    @Composable
    override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
        val c = MaterialTheme.colorScheme
        androidx.compose.material3.Switch(on, change, modifier, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = c.primary, checkedThumbColor = c.onPrimary))
    }

    @Composable
    override fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
        val p = Triage.palette
        androidx.compose.material3.TriStateCheckbox(state, tap, modifier, enabled, CheckboxDefaults.colors(checkedColor = p.accent, uncheckedColor = p.secondary, checkmarkColor = p.onAccent))
    }

    @Composable
    override fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
        val p = Triage.palette
        androidx.compose.material3.RadioButton(on, tap, modifier, enabled, RadioButtonDefaults.colors(selectedColor = p.accent, unselectedColor = p.secondary))
    }

    @Composable
    override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
        SingleChoiceSegmentedButtonRow(modifier.fillMaxWidth()) {
            options.forEachIndexed { i, t -> SegmentedButton(i == picked, { pick(i) }, SegmentedButtonDefaults.itemShape(i, options.size), enabled = enabled) { Text(t, maxLines = 1) } }
        }
    }

    @Composable
    override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
        val p = Triage.palette
        val shape = RoundedCornerShape(minOf(p.radius, 8f).dp)
        val base = modifier.heightIn(min = 40.dp).clip(shape).background(if (on == true) p.accent.copy(alpha = 0.18f) else Color.Transparent).border(1.dp, if (on == true) p.accent else p.stroke, shape)
        val press = if (on == null) base.clickable(role = Role.Button, onClick = tap) else base.selectableChip(on, tap)
        Row(press.padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val ink = if (on != false) p.accent else p.text
            icon?.let { Icon(it, null, Modifier.size(18.dp), if (on == true) p.accent else p.secondary) }
            Text(text, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1)
        }
    }

    @Composable
    override fun Slider(s: SliderSpec, modifier: Modifier) {
        val p = Triage.palette
        androidx.compose.material3.Slider(s.value, s.set, modifier, s.enabled, s.range, onValueChangeFinished = s.done, colors = SliderDefaults.colors(thumbColor = p.accent, activeTrackColor = p.accent,
            inactiveTrackColor = p.secondary.copy(alpha = 0.25f), activeTickColor = Color.Transparent, inactiveTickColor = Color.Transparent))
    }

    @Composable
    override fun Field(f: FieldSpec, modifier: Modifier) {
        val p = Triage.palette
        androidx.compose.material3.OutlinedTextField(f.value, f.set, modifier, enabled = f.enabled, textStyle = f.style ?: LocalTextStyle.current, label = f.label, placeholder = f.hint, leadingIcon = f.lead, trailingIcon = f.trail,
            visualTransformation = f.look, keyboardOptions = f.options, keyboardActions = f.actions, singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, shape = RoundedCornerShape(minOf(p.radius, 12f).dp),
            colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = p.accent, unfocusedBorderColor = p.stroke, focusedTextColor = p.text, unfocusedTextColor = p.text, cursorColor = p.accent))
    }

    @Composable
    override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
        val p = Triage.palette
        val focus = LocalFocusManager.current
        androidx.compose.material3.TextField(text, set, modifier.fillMaxWidth(), singleLine = true,
            placeholder = { Text(hint, color = p.secondary, maxLines = 1) },
            leadingIcon = { com.alenlvovich.triage.ui.skin.Icon(Icons.Outlined.Search, null, tint = p.secondary) },
            trailingIcon = if (text.isEmpty()) null else ({ IconButton({ set("") }) { com.alenlvovich.triage.ui.skin.Icon(Icons.Outlined.Cancel, "Clear", tint = p.secondary) } }),
            shape = RoundedCornerShape(minOf(p.radius, 18f).dp),
            keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus(); go() }),
            colors = TextFieldDefaults.colors(focusedContainerColor = p.card, unfocusedContainerColor = p.card, focusedTextColor = p.text, unfocusedTextColor = p.text,
                cursorColor = p.accent, focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent))
    }

    @Composable
    override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
        androidx.compose.material3.DropdownMenu(open, close, modifier, content = content)

    @Composable
    override fun MenuItem(m: MenuSpec, modifier: Modifier) = androidx.compose.material3.DropdownMenuItem(m.text, m.onClick, modifier, m.lead, m.trail, m.enabled)

    // MARK: Over the page

    @Composable
    override fun Dialog(d: DialogSpec) = androidx.compose.material3.AlertDialog(d.close, d.yes, dismissButton = d.no, icon = d.icon, title = d.title, text = d.text)

    @Composable
    override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = androidx.compose.material3.ModalBottomSheet(close, containerColor = Triage.palette.bg) { Column(Modifier.navigationBarsPadding(), content = content) }

    @Composable
    override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) {
        val p = Triage.palette
        androidx.compose.ui.window.Dialog(c.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
            EveryEdge()
            Backdrop(Modifier.pastEdge(p.bg, top = true)) {
                Column(Modifier.fillMaxSize().safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
                    CoverBar(c)
                    if (c.pulse) PulseButton(rememberHeart(), Modifier.fillMaxWidth().height(36.dp), open = null)
                    Column(Modifier.weight(1f).widthIn(max = 640.dp).fillMaxWidth().padding(horizontal = if (c.pad) 16.dp else 0.dp).padding(bottom = if (c.pad) 12.dp else 0.dp), content = content)
                }
            }
        }
    }
}

// MARK: Small parts any skin can use

/** Compose measures a dialog without the system bars, so its page stops at the gesture bar. This carries its color on past the edge. */
fun Modifier.pastEdge(color: Color, top: Boolean = false) = drawBehind {
    val more = 96.dp.toPx()
    drawRect(color, Offset(0f, size.height - 1f), Size(size.width, more))
    if (top) drawRect(color, Offset(0f, -more), Size(size.width, more + 1f))
}

/**
 * Call it first inside a Dialog that fills the screen (with decorFitsSystemWindows = false): its window then reaches under
 * the status bar and the gesture bar, where Android otherwise keeps a floating window out. Pad what's inside yourself.
 * [light]: it covers the status bar with a light color, so the clock is dark (or the other way). [low]: it stands on the screen's bottom edge.
 */
@Composable
fun EveryEdge(dim: Float? = null, light: Boolean? = null, low: Boolean = false) {
    val window = (androidx.compose.ui.platform.LocalView.current.parent as? androidx.compose.ui.window.DialogWindowProvider)?.window ?: return
    androidx.compose.runtime.SideEffect {
        val fill = android.view.WindowManager.LayoutParams.MATCH_PARENT
        window.setLayout(fill, fill)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or android.view.WindowManager.LayoutParams.FLAG_LAYOUT_INSET_DECOR)
        if (android.os.Build.VERSION.SDK_INT >= 30) window.attributes = window.attributes.apply { fitInsetsTypes = 0; fitInsetsSides = 0 }
        dim?.let { window.setDimAmount(it); if (it == 0f) window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_DIM_BEHIND) }      // a window that dims gets a white clock, whatever [light] says
        light?.let { l -> val on = l != (com.alenlvovich.triage.core.Core.theme.ground.value.invert.isNotEmpty() && !com.alenlvovich.triage.core.Core.theme.upright.value); androidx.core.view.WindowCompat.getInsetsController(window, window.decorView).run { isAppearanceLightStatusBars = on; isAppearanceLightNavigationBars = on } }
        if (low) window.setGravity(android.view.Gravity.BOTTOM)
    }
}

/** The bar of a page over the app: the way out, the title in the middle, and its buttons. */
@Composable
fun CoverBar(c: CoverSpec, modifier: Modifier = Modifier) {
    if (LocalDensity.current.fontScale > 1.3f) {
        // large text: side by side, so the way out never touches the title
        Row(modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            if (c.back != null) IconButton(c.back) { com.alenlvovich.triage.ui.skin.Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = Triage.palette.text) } else TextButton(c.close) { Text(c.leave) }
            Text(c.title, Modifier.weight(1f).padding(horizontal = 12.dp).semantics { heading() }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = Triage.palette.text, textAlign = TextAlign.End, maxLines = 1, overflow = TextOverflow.Ellipsis)
            c.actions?.invoke()
        }
        return
    }
    Box(modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp).heightIn(min = 48.dp)) {
        Box(Modifier.align(Alignment.CenterStart)) {
            if (c.back != null) IconButton(c.back) { com.alenlvovich.triage.ui.skin.Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = Triage.palette.text) } else TextButton(c.close) { Text(c.leave) }
        }
        Text(c.title, Modifier.align(Alignment.Center).widthIn(max = 190.dp).semantics { heading() }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = Triage.palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
        c.actions?.let { Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically) { it() } }
    }
}


/** Five words have to fit side by side: they grow with the phone's text size only as far as there's room. */
@Composable
fun TabWord(t: String, style: TextStyle = LocalTextStyle.current, color: Color = Color.Unspecified) {
    val d = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1.15f))) { Text(t, style = style, color = color, maxLines = 1, softWrap = false) }
}

/** The computer's name with a dot for live, and a dot for each of the others connected. */
@Composable
fun ComputerName(c: ComputerFace, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Row(modifier.then(c.swipe).clip(RoundedCornerShape(12.dp)).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 48.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).background(if (c.up) p.good else p.heat, RoundedCornerShape(50)))
        Spacer(Modifier.width(8.dp))
        Text(c.name, Modifier.widthIn(max = 200.dp), color = p.text, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.width(4.dp)); com.alenlvovich.triage.ui.skin.Icon(Icons.Filled.ExpandMore, null, Modifier.size(20.dp), tint = p.secondary)
        // which of the connected computers is on screen (swipe to change)
        if (c.count > 1) Row(Modifier.padding(start = 4.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            for (i in 0 until c.count) Box(Modifier.size(5.dp).background(if (i == c.at) p.accent else p.secondary.copy(alpha = 0.35f), RoundedCornerShape(50)))
        }
    }
}

/** "78 bpm, Calm" */
@Composable
fun HeartWord(h: HeartNow, modifier: Modifier = Modifier, style: TextStyle = MaterialTheme.typography.bodyMedium) {
    val p = Triage.palette
    Text(androidx.compose.ui.text.buildAnnotatedString {
        h.number?.let { pushStyle(androidx.compose.ui.text.SpanStyle(color = p.text, fontWeight = FontWeight.SemiBold)); append("$it"); pop(); append(" bpm, ") }
        append(h.word)
    }, modifier, style = style.copy(fontFeatureSettings = "tnum"), color = p.secondary, maxLines = 1)
}

/** "Reconnecting to MacBook Pro…", over the top of the page. */
@Composable
fun StatusPill(text: String?, modifier: Modifier = Modifier) {
    val p = Triage.palette
    AnimatedVisibility(text != null, modifier, enter = fadeIn(), exit = fadeOut()) {
        Row(Modifier.shadow(4.dp, RoundedCornerShape(50)).background(p.card, RoundedCornerShape(50)).padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            com.alenlvovich.triage.ui.skin.Icon(Icons.Filled.Sync, null, Modifier.size(16.dp), tint = p.secondary)
            Spacer(Modifier.width(6.dp))
            Text(text ?: "", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.text)
        }
    }
}

/** The sample computer says so on every page. */
@Composable
fun BannerRow(b: ShellBanner, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().background(p.text).padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(b.text, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.bg)
        Text(b.act, Modifier.clickable(role = Role.Button, onClick = b.run).heightIn(min = 44.dp).padding(horizontal = 12.dp, vertical = 12.dp), style = MaterialTheme.typography.bodyMedium, color = p.bg, fontWeight = FontWeight.Bold)
    }
}

/** One of a set, for TalkBack too. */
fun Modifier.selectableChip(on: Boolean, tap: () -> Unit) = this.then(Modifier.selectable(on, role = Role.RadioButton, onClick = tap))
