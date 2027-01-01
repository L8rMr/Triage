package com.alenlvovich.triage.ui.skins.flip

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.turned
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogWindowProvider
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.StatusPill
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.theme.Triage

/** The clock and the signal lie on the plastic, which is pale whatever the screen does. */
@Composable
internal fun DaylightBars() {
    val view = LocalView.current
    @Suppress("UNUSED_VARIABLE") val worn = Triage.palette; @Suppress("UNUSED_VARIABLE") val colors = MaterialTheme.colorScheme      // the app sets them from the page's color each time either changes
    val over = !view.isInEditMode && turned()
    if (!view.isInEditMode) SideEffect {
        val w = (view.parent as? DialogWindowProvider)?.window ?: (view.context as? android.app.Activity)?.window
        w?.let { androidx.core.view.WindowCompat.getInsetsController(it, view).run { isAppearanceLightStatusBars = !over; isAppearanceLightNavigationBars = !over } }
    }
}

/** The whole phone: pearl keys on top, the screen in its frame, the hinge, the little screen, and the five keys that never move. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun FlipShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    val c = coat
    BoxWithConstraints(Modifier.fillMaxSize().plastic()) {
        val low = maxHeight < 480.dp; val side = s.tabs.isNotEmpty() && (low || maxWidth >= 600.dp); val typing = WindowInsets.isImeVisible
        val bare = s.route == "home" || s.route == "remote"
        Row(Modifier.fillMaxSize().imePadding()) {
            if (side) SideKeys(s, low)
            Column(Modifier.weight(1f).fillMaxHeight()) {
                CompositionLocalProvider(LocalOnPlastic provides true) { TopKeys(s, little = low && !s.pulseInPage) }
                // with no keys under it, the screen itself stays off the phone's own bar
                val clear = if (side || typing || s.tabs.isEmpty()) Modifier.navigationBarsPadding().padding(bottom = 9.dp) else Modifier
                Column((if (bare) clear else Modifier.padding(horizontal = 9.dp).then(clear).screen(c)).weight(1f).fillMaxWidth()) {
                    if (!bare) Band(s)
                    Box(Modifier.weight(1f).fillMaxWidth().consumeWindowInsets(WindowInsets.navigationBars).padding(top = if (bare) 0.dp else 6.dp)) {
                        CompositionLocalProvider(LocalHoused provides true) { page() }
                        StatusPill(s.status, Modifier.align(Alignment.TopCenter).padding(top = 6.dp))
                    }
                }
                s.banner?.let { b ->
                    Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 8.dp).background(Glass, RoundedCornerShape(12.dp)).padding(start = 14.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.text, Modifier.weight(1f), color = Color.White, style = MaterialTheme.typography.bodySmall)
                        Text(b.act, Modifier.clickable(role = Role.Button, onClick = b.run).heightIn(min = 44.dp).padding(horizontal = 12.dp, vertical = 12.dp), color = c.accent, style = MaterialTheme.typography.titleSmall)
                    }
                }
                if (!side && s.tabs.isNotEmpty() && !typing) {
                    if (!bare) { Hinge(Modifier.padding(top = 6.dp)); Little(s.heart, Modifier.padding(start = 12.dp, end = 12.dp, top = 9.dp).fillMaxWidth(), s.openHeart) }
                    TabKeys(s)
                }
            }
        }
    }
}

// MARK: On the plastic

@Composable
private fun TopKeys(s: ShellState, little: Boolean) = Row(Modifier.fillMaxWidth().statusBarsPadding().padding(start = 13.dp, end = 13.dp, top = 3.dp, bottom = 6.dp).heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
    val c = coat; val back = s.back; val face = s.computer
    if (back != null) Box(Modifier.semantics { contentDescription = "Back" }) { FlipIconButton(true, false, Modifier, back) { Printed("back", 18.dp) } }
    if (face != null) Box(Modifier.weight(1f)) { NameKey(face, back == null || LocalDensity.current.fontScale <= 1.3f) }
    else Text(s.about ?: "", Modifier.weight(1f), color = c.print, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
    if (little) Little(s.heart, Modifier.width(210.dp), s.openHeart)
    if (face != null && s.route != "alerts") AlertsButton(s, badge = { Count(it) }) { Printed("alerts", 25.dp) }
    if (face != null || s.help != null) HelpButton(s) { Printed("help", 25.dp) }
}

@Composable
private fun NameKey(f: ComputerFace, picture: Boolean) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Row(f.swipe.clickable(touch, null, role = Role.Button, onClick = f.open).semantics(mergeDescendants = true) { contentDescription = f.said }.heightIn(min = 46.dp).pearl(c, 23.dp, down, focus = focus).padding(start = 13.dp, end = 15.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
        if (picture || !f.up) Printed("computer", 24.dp, Modifier.alpha(if (f.up) 1f else 0.4f))
        Text(f.name, Modifier.weight(1f, fill = false).clearAndSetSemantics {}, color = c.print, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (f.count > 1) Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) { for (i in 0 until f.count) Box(Modifier.width(6.dp).height(6.dp).background(if (i == f.at) c.print else c.deep.copy(alpha = 0.3f), CircleShape)) }
        Printed("down", 13.dp)
    }
}

/** Red with a white ring. */
@Composable
internal fun Count(n: Int) = Box(Modifier.offset(5.dp, (-4).dp).background(Color.White, CircleShape).padding(1.5.dp).background(Red, CircleShape).heightIn(min = 19.dp).widthIn(min = 19.dp).padding(horizontal = 5.dp), contentAlignment = Alignment.Center) {
    TabWord(if (n > 9) "9+" else "$n", MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.ExtraBold), Color.White)
}

/** The little screen: the pulse, the number, and its word, on every page. */
@Composable
internal fun Little(h: HeartNow, modifier: Modifier, open: (() -> Unit)?, tall: Dp = 52.dp) {
    val c = coat
    Row(modifier.height(tall * LocalDensity.current.fontScale.coerceIn(1f, 1.18f)).drawBehind {
        val o = 1.5.dp.toPx(); drawRoundRect(c.thin.copy(alpha = 0.72f), Offset(-o, -o), Size(size.width + 2 * o, size.height + 2 * o), CornerRadius(17.5.dp.toPx())); drawRoundRect(Glass, cornerRadius = CornerRadius(16.dp.toPx()))
    }.padding(4.dp).well(c), verticalAlignment = Alignment.CenterVertically) {
        PulseButton(h, Modifier.weight(1f).fillMaxHeight().padding(start = 4.dp, end = 6.dp).ownLayer(), PulsePlace.Small, open)
        Column(Modifier.let { if (open != null) it.clickable(remember { MutableInteractionSource() }, null, onClick = open) else it }.fillMaxHeight().padding(end = 12.dp).clearAndSetSemantics {}, Arrangement.Center, Alignment.End) {
            h.number?.let { TabWord("$it", MaterialTheme.typography.titleLarge.let { t -> t.copy(lineHeight = t.fontSize, fontFeatureSettings = "tnum") }, Color.White) }
            TabWord(h.word, MaterialTheme.typography.labelMedium.let { t -> t.copy(lineHeight = t.fontSize * 1.1f) }, c.onWellDim)
        }
    }
}

@Composable
private fun TabKeys(s: ShellState) = Box(Modifier.fillMaxWidth().navigationBarsPadding().padding(start = 9.dp, end = 9.dp, top = 9.dp, bottom = 7.dp), contentAlignment = Alignment.Center) {
    Row(Modifier.widthIn(max = 640.dp).fillMaxWidth().selectableGroup(), Arrangement.spacedBy(7.dp)) { for (t in s.tabs) PageKey(s, t, Modifier.weight(1f).height(56.dp), beside = false) }
}

@Composable
private fun SideKeys(s: ShellState, low: Boolean) = Column(Modifier.fillMaxHeight().statusBarsPadding().navigationBarsPadding().width(if (low) 84.dp else 190.dp).padding(start = 12.dp, top = 6.dp, bottom = 10.dp), Arrangement.spacedBy(6.dp)) {
    Column((if (low) Modifier else Modifier.verticalScroll(rememberScrollState())).weight(1f).selectableGroup(), Arrangement.spacedBy(if (low) 5.dp else 7.dp)) {
        if (!low) Spacer(Modifier.height(52.dp))
        for (t in s.tabs) PageKey(s, t, if (low) Modifier.weight(1f).fillMaxWidth() else Modifier.height(48.dp).fillMaxWidth(), beside = !low)
    }
    if (!low && !s.pulseInPage) Little(s.heart, Modifier.fillMaxWidth(), s.openHeart, 60.dp)
}

/** The page you're on is the key that has become screen. */
@Composable
private fun PageKey(s: ShellState, t: Pane, modifier: Modifier, beside: Boolean) {
    val c = coat; val on = s.under == t; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val ink = if (on) c.ink else c.print
    Box(modifier.pearl(c, if (beside) 13.dp else 15.dp, down, on, focus).selectable(on, touch, null, role = Role.Tab) { s.go(t) }.semantics { contentDescription = t.title }, contentAlignment = if (beside) Alignment.CenterStart else Alignment.Center) {
        if (beside) Row(Modifier.padding(horizontal = 12.dp).clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Printed(t.route, 24.dp, low = on); TabWord(t.title, MaterialTheme.typography.titleSmall.copy(fontWeight = if (on) FontWeight.ExtraBold else FontWeight.Bold), ink)
        } else Column(Modifier.clearAndSetSemantics {}, horizontalAlignment = Alignment.CenterHorizontally) {
            Printed(t.route, 27.dp, low = on); TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.ExtraBold else FontWeight.Bold), ink)
        }
    }
}

// MARK: On the screen

/** The bar across the top of the screen: which page this is, and the page's own buttons. */
@Composable
private fun Band(s: ShellState) {
    val large = LocalDensity.current.fontScale > 1.3f
    BandRow(s.title, (s.here?.route ?: s.route).takeIf { it in setOf("files", "tools", "settings", "heart", "help", "apps", "alerts", "space", "pdf", "clips") }, if (s.computer == null) null else s.about, s.actions == null && !large) { s.actions?.invoke(this) }
}

@Composable
internal fun BandRow(title: String, icon: String?, about: String?, beside: Boolean, actions: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = {}) {
    val c = coat
    Row(Modifier.fillMaxWidth().background(c.band).drawBehind { drawRect(c.rule, Offset(0f, size.height - 1.5.dp.toPx()), Size(size.width, 1.5.dp.toPx())) }.heightIn(min = 48.dp).padding(start = 16.dp, end = 6.dp, top = 2.dp, bottom = 3.dp), verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) { Printed(icon, 26.dp, low = true); Spacer(Modifier.width(12.dp)) }
        Column(Modifier.weight(1f)) {
            Text(title, Modifier.semantics { heading() }, color = c.ink, style = MaterialTheme.typography.titleLarge, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (about != null && !beside) Text(about, color = c.soft, style = MaterialTheme.typography.labelMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (about != null && beside) Text(about, Modifier.padding(start = 10.dp, end = 10.dp), color = c.soft, style = MaterialTheme.typography.bodySmall, maxLines = 1)
        actions()
    }
}

/** On a page of the shell this is only the screen's color. Anywhere else (connecting, a shared file) it's the whole gadget, with one tall screen. */
@Composable
internal fun FlipBackdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit) {
    val c = coat
    if (LocalBare.current) Box(modifier.fillMaxSize(), content = content)
    else if (LocalHoused.current) Box(modifier.fillMaxSize().ground(c.lcd), content = content)
    else {
        val d = LocalDensity.current; val top = WindowInsets.statusBars.getTop(d).toFloat(); val foot = WindowInsets.navigationBars.getBottom(d).toFloat()
        Box(Modifier.fillMaxSize().plastic().drawWithContent {
            val at = Rect(9.dp.toPx(), top + 3.dp.toPx(), size.width - 9.dp.toPx(), size.height - foot - 5.dp.toPx()); val g = 5.dp.toPx()
            frame(c, at); drawRoundRect(c.lcd, Offset(at.left + g, at.top + g), Size(at.width - 2 * g, at.height - 2 * g), CornerRadius(15.dp.toPx()))
            clipRect(at.left + g, at.top + g, at.right - g, at.bottom - g) { this@drawWithContent.drawContent() }
        }.padding(horizontal = 14.dp).then(modifier).ground(), content = content)
    }
}

/** How far down you are: a short bar at the right, never in the way of a touch. */
@Composable
internal fun Modifier.scrollMark(at: ScrollableState): Modifier {
    val c = coat.mark
    return drawWithContent {
        drawContent()
        val (from, part) = when (at) {
            is ScrollState -> { val all = at.maxValue + size.height; if (at.maxValue <= 0 || at.maxValue == Int.MAX_VALUE) return@drawWithContent; at.value / all to size.height / all }
            is LazyListState -> { val i = at.layoutInfo; val seen = i.visibleItemsInfo.size; if (seen == 0 || seen >= i.totalItemsCount) return@drawWithContent; at.firstVisibleItemIndex / i.totalItemsCount.toFloat() to seen / i.totalItemsCount.toFloat() }
            else -> return@drawWithContent
        }
        val inset = 8.dp.toPx(); val room = size.height - 2 * inset; val tall = (room * part).coerceAtLeast(28.dp.toPx()); val w = 5.dp.toPx()
        drawRoundRect(c, Offset(size.width - w - 3.dp.toPx(), inset + (room * from).coerceAtMost(room - tall)), Size(w, tall), CornerRadius(w / 2))
    }
}
