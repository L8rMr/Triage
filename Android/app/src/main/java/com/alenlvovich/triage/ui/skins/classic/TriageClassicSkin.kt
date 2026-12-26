package com.alenlvovich.triage.ui.skins.classic

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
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
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/**
 * Triage Classic: the app as it was before the redesign (1.1.14). Flat cards with 16 corners, small capital headings, big
 * fixed-width numbers, a color for every reading, and the heart in a pill. Its type and its numbers are what
 * [ClassicSkin] starts from; its colors are in Palette.
 */
class TriageClassicSkin : ClassicSkin("classic") {
    override val titlesInShell get() = true
    override val iconsFromKit get() = true
    /** Night blue is its look; Light in Settings gives the light one. */
    override val darkOnAuto get() = true

    /** The old line: one strength from end to end, and a ring for the pen. */
    override fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook = when (place) {
        PulsePlace.Small -> PulseLook(color, width = 1.5f, old = 1f, gap = 10f, dot = 0f, base = 0.8f, top = 0.1f, ends = 0f)
        PulsePlace.Page -> PulseLook(color, width = 2f, old = 1f, ring = p.card, base = 0.76f, top = 0.08f, ends = 0f)
        PulsePlace.Monitor -> PulseLook(color, width = 2f, old = 1f, ring = p.bg, grid = color.copy(alpha = 0.08f), base = 0.74f, top = 0.08f, ends = 0f)
    }

    override fun deck(p: Palette) = Deck(p.bg, p.card, p.stroke, p.card, p.text, p.secondary, p.accent, p.onAccent, 16f, keyEdge = p.stroke)

    @Composable override fun Shell(s: ShellState, page: @Composable () -> Unit) = TcShell(s, page)
    @Composable override fun Home(s: HomeState) = TcHome(s)
    @Composable override fun Heart(s: HeartState) = TcHeart(s)
    @Composable override fun Tools(s: ToolsState) = TcTools(s)
    @Composable override fun Space(s: SpaceState) = TcSpace(s)

    @Composable
    override fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier {
        val p = Triage.palette; val r = p.radius.dp
        val shape = RoundedCornerShape(if (first) r else 0.dp, if (first) r else 0.dp, if (last) r else 0.dp, if (last) r else 0.dp)
        val card = modifier.clip(shape).background(p.card)
        // one row of a long card has no edge of its own: a line around each would cut the card in pieces
        return if (first && last) card.border(1.dp, p.stroke, shape) else card
    }

    @Composable
    override fun Title(text: String, kind: TitleKind, modifier: Modifier) {
        val t = MaterialTheme.typography
        Text(text, modifier.semantics { heading() }, color = Triage.palette.text, fontWeight = FontWeight.Bold,
            style = when (kind) { TitleKind.Sheet -> t.titleLarge; TitleKind.Sentence -> t.headlineMedium.copy(letterSpacing = (-0.4).sp); TitleKind.Page -> t.headlineLarge.copy(letterSpacing = (-0.6).sp) })
    }

    /** Small capitals. A sentence (a question an AI asks) stays a sentence. */
    @Composable
    override fun Label(text: String, modifier: Modifier) =
        if (text.endsWith("?") || text.length > 44) Text(text, modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = Triage.palette.text)
        else Caps(text, modifier.padding(start = 2.dp).semantics { heading() })

    @Composable override fun Divider(modifier: Modifier) = Hair(modifier)
    @Composable override fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit) = HeartPill(h, modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 8.dp), long = true, open = open)
    @Composable override fun Need(n: NeedSpec, modifier: Modifier) = TcNeed(n, modifier)
    @Composable override fun Level(l: LevelSpec, modifier: Modifier) = TcLevel(l, modifier)
    @Composable override fun Meter(m: MeterSpec, modifier: Modifier) = TcMeter(m, modifier)
    @Composable override fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = TcNote(text, act, modifier, run)
    @Composable override fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) = TcButton(b, modifier, content)
    @Composable override fun Round(a: ActionSpec, modifier: Modifier) = TcRound(a, modifier)
    @Composable override fun Monogram(name: String, modifier: Modifier) = TcMonogram(name, modifier)
    @Composable override fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) = TcSwitch(on, enabled, modifier, change)
    @Composable override fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = TcChoice(options, picked, enabled, modifier, pick)
    @Composable override fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = TcChip(text, icon, on, modifier, tap)
    @Composable override fun Field(f: FieldSpec, modifier: Modifier) = TcField(f, modifier)
    @Composable override fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) =
        super.Search(text, hint, modifier.border(1.dp, Triage.palette.quietEdge, RoundedCornerShape(16.dp)), set, go)
    @Composable override fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = TcMenu(open, modifier, close, content)
    @Composable override fun MenuItem(m: MenuSpec, modifier: Modifier) = TcMenuItem(m, modifier)
    @Composable override fun Dialog(d: DialogSpec) = TcDialog(d)
    @Composable override fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = TcSheet(close, content)
    @Composable override fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = TcCover(c, content)
}
