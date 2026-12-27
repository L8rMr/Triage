package com.alenlvovich.triage.ui.skin

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.PulseLook
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.theme.Palette

/**
 * One theme's whole look: the shell around the pages, the arrangement of Home, and how every piece a page is made of is
 * drawn. Pages say what they're made of (Pieces.kt) and never ask which theme is on. A new theme extends [ClassicSkin]
 * and draws what its era drew differently; it lives alone in ui/skins/<id>/. The guide is Android/SKINS.md.
 *
 * Nothing here has default values: Compose can't give them to functions a skin overrides. Pieces.kt has them.
 */
interface Skin {
    val id: String
    /** Comes in light and dark, so Settings offers the choice. */
    val modes: Boolean
    /** On Auto it's dark whatever the phone's setting is, because dark is its look; Light still gives its light one. */
    val darkOnAuto: Boolean
    /** Extras only this era has, each with a switch in Settings › Appearance. */
    val extras: List<Extra>
    /** The shell writes a tab's name itself, so the page doesn't. */
    val titlesInShell: Boolean
    /** Sleep and Display Off in the list of computers are this theme's own [Round] keys, not the app's soft ones. */
    val roundInList: Boolean

    fun palette(dark: Boolean): Palette
    fun type(p: Palette): Typography
    /** The big readings: the bpm, free space, screen time. [size] in sp. */
    fun number(p: Palette, size: Float): TextStyle
    fun pulse(p: Palette, place: PulsePlace, color: Color): PulseLook
    /** Remote's keyboard and trackpad. */
    /** The pulse's color when Calm, Busy, and Working hard. Some eras drew it in one ink whatever the news. */
    fun pulseInk(p: Palette, level: Level): Color
    fun deck(p: Palette): Deck

    /** Around the whole app, the connect screen too: a place for the skin's own CompositionLocals. */
    @Composable fun Frame(content: @Composable () -> Unit)
    /** The frame, navigation, and where the pulse, Alerts, and Help live. Must show [page] exactly once. */
    @Composable fun Shell(s: ShellState, page: @Composable () -> Unit)
    /** Any page by its route ("space", "tool/{id}", …): wrap it, or show something else over the same data. */
    @Composable fun Page(route: String, page: @Composable () -> Unit)
    @Composable fun Home(s: HomeState)
    @Composable fun Heart(s: HeartState)
    @Composable fun Tools(s: ToolsState)
    @Composable fun Space(s: SpaceState)

    /** Something only this theme lets you pick (the color of its case), under Light or dark in Settings › Appearance. */
    @Composable fun Own()

    // surfaces and words
    @Composable fun Backdrop(modifier: Modifier, content: @Composable BoxScope.() -> Unit)
    /** A card. [first] and [last]: this is one row of a long card, and only the ends are rounded. */
    @Composable fun surface(modifier: Modifier, first: Boolean, last: Boolean): Modifier
    @Composable fun Title(text: String, kind: TitleKind, modifier: Modifier)
    @Composable fun Label(text: String, modifier: Modifier)
    /** A named group: its name, then what's in it, on a card of its own when [card]. */
    @Composable fun Group(title: String, card: Boolean, modifier: Modifier, content: @Composable ColumnScope.() -> Unit)
    /** Around a page that scrolls, for an era that shows how far down you are. Must show [content] exactly once. */
    @Composable fun Scrolled(at: ScrollableState, modifier: Modifier, content: @Composable () -> Unit)
    /** [style] for commands, paths, and keys, where every letter counts. */
    @Composable fun code(style: TextStyle): TextStyle
    @Composable fun Divider(modifier: Modifier)
    /** Short facts, each with its picture: what Triage can see in an AI's request. */
    @Composable fun Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier)
    /** The pulse and its word in one line, on a page that places it itself (Remote). */
    @Composable fun Strip(h: HeartNow, modifier: Modifier, open: () -> Unit)
    @Composable fun Icon(i: IconSpec, said: String?, modifier: Modifier, tint: Color)
    @Composable fun Need(n: NeedSpec, modifier: Modifier)
    @Composable fun Level(l: LevelSpec, modifier: Modifier)
    @Composable fun Meter(m: MeterSpec, modifier: Modifier)
    @Composable fun Progress(fraction: Float?, modifier: Modifier)
    @Composable fun Spinner(modifier: Modifier, color: Color)
    @Composable fun Empty(title: String, line: String?, modifier: Modifier)
    /** What just happened, with Undo when it can be undone. */
    @Composable fun Note(text: String, act: String?, modifier: Modifier, run: () -> Unit)

    // controls
    @Composable fun Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit)
    @Composable fun IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit)
    /** A round button with its word under it (Home's four, and pinned tools). */
    @Composable fun Round(a: ActionSpec, modifier: Modifier)
    /** An app without its own picture here: the first letter of its name. */
    @Composable fun Monogram(name: String, modifier: Modifier)
    @Composable fun Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?)
    @Composable fun Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?)
    @Composable fun Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?)
    @Composable fun Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit)
    @Composable fun Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit)
    @Composable fun Slider(s: SliderSpec, modifier: Modifier)
    @Composable fun Field(f: FieldSpec, modifier: Modifier)
    @Composable fun Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit)
    @Composable fun Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit)
    @Composable fun MenuItem(m: MenuSpec, modifier: Modifier)

    // over the page
    @Composable fun Dialog(d: DialogSpec)
    @Composable fun Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit)
    /** A whole page over the app: an AI question, or picking a file. */
    @Composable fun Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit)
}

/** The skin on now. A page uses the pieces instead of reading this. */
val LocalSkin = staticCompositionLocalOf<Skin> { Skins.triage }

enum class PulsePlace { /** Home: on the page itself. */ Page, /** Heart: monitor paper behind it. */ Monitor, /** Every other page. */ Small }
enum class TitleKind { /** A page's name. */ Page, /** The sentence Home and Heart open with. */ Sentence, /** The top of a sheet. */ Sheet }

/** What a color means: the pulse and things you can press, warmth, strain, or nothing. */
enum class Tone { Live, Warm, Strain, Plain;
    fun of(p: Palette) = when (this) { Live -> p.accent; Warm -> p.heat; Strain -> p.warn; Plain -> p.text }
    companion object { fun of(stress: Double) = if (stress >= 0.75) Strain else if (stress >= 0.6) Warm else Plain }
}

/** Where a button sits: a question's two answers look different from a button on a page. */
enum class Place { Page, Yes, No, Bar }
val LocalPlace = staticCompositionLocalOf { Place.Page }

/** An extra only one era has. Never the only way to do something; off in Settings › Appearance. */
data class Extra(val id: String, val title: String, val what: String, val first: Boolean = true) { val key get() = "extra.$id" }

class IconSpec(val vector: ImageVector, val name: String? = KitNames.of(vector), val chosen: Boolean = false)
class ButtonSpec(val kind: ButtonKind, val enabled: Boolean, /** Full width, the main thing on the page. */ val big: Boolean, val place: Place, val onClick: () -> Unit)
class SliderSpec(val value: Float, val range: ClosedFloatingPointRange<Float>, val enabled: Boolean, val done: (() -> Unit)?, val set: (Float) -> Unit)
class MenuSpec(val text: @Composable () -> Unit, val lead: (@Composable () -> Unit)?, val trail: (@Composable () -> Unit)?, val enabled: Boolean, val onClick: () -> Unit)
/** A question. [yes] and [no] are its buttons, already told their [Place]. */
class DialogSpec(val icon: (@Composable () -> Unit)?, val title: (@Composable () -> Unit)?, val text: (@Composable () -> Unit)?, val yes: @Composable () -> Unit, val no: (@Composable () -> Unit)?, val close: () -> Unit)
/** [leave]: the word that closes it. [back]: a step inside it, instead of closing. [pulse]: the heart under the title. [pad]: keep the content off the sides (a list runs to them). */
class CoverSpec(val leave: String, val title: String, val pulse: Boolean, val pad: Boolean, val back: (() -> Unit)?, val actions: (@Composable () -> Unit)?, val close: () -> Unit)
class FieldSpec(
    val value: String, val set: (String) -> Unit, val label: (@Composable () -> Unit)?, val hint: (@Composable () -> Unit)?, val lead: (@Composable () -> Unit)?, val trail: (@Composable () -> Unit)?,
    val enabled: Boolean, val single: Boolean, val minLines: Int, val maxLines: Int, val style: TextStyle?, val look: VisualTransformation, val options: KeyboardOptions, val actions: KeyboardActions,
)

/** A bar. [mark]: where Triage speaks up, 0 to 1. [color]: a fill of its own instead of the level's. */
class MeterSpec(val fraction: Double, val stress: Double = 0.0, val mark: Double? = null, val color: Color? = null, val height: Dp? = null)
/** One reading with its bar. [note]: who's behind it. */
class LevelSpec(val id: String, val title: String, val value: String, val fraction: Double, val stress: Double, val mark: Double?, val note: String? = null, val open: (() -> Unit)? = null)
/** One thing that needs you. [main]: its button is the page's main one. */
class NeedSpec(val id: String, val icon: IconSpec, val tone: Tone, val title: String, val line: String, val act: String?, val main: Boolean, val run: () -> Unit)
/** Something to press: Home's four, a pinned tool, a fix. */
class ActionSpec(val id: String, val title: String, val icon: IconSpec, val enabled: Boolean = true, val square: Boolean = false, val run: () -> Unit)

/** Remote's keys and trackpad: over the page when the shell is there, over black in full screen (then [dark] is used). */
data class Deck(val bg: Color, val pad: Color, val padEdge: Color, val key: Color, val ink: Color, val dim: Color, val lit: Color, val onLit: Color, val radius: Float,
    /** The skin draws a key's face itself (a bevel); true when it's held down or on. */ val face: (DrawScope.(Boolean) -> Unit)? = null,
    /** The same for the trackpad. */ val well: (DrawScope.() -> Unit)? = null,
    /** The words on keys, for a typeface that only looks right at its own sizes. */ val words: TextStyle? = null,
    /** A line around each key, for looks whose keys are the page's own color. */ val keyEdge: Color = Color.Transparent) {
    @Composable fun word(size: Float, weight: FontWeight? = null) = words ?: LocalTextStyle.current.merge(TextStyle(fontSize = size.sp, fontWeight = weight))
    /** A key is smaller than the pad: never rounder than 12. */
    val keyShape get() = RoundedCornerShape(minOf(radius, 12f).dp)
    companion object {
        fun dark(accent: Color) = Deck(Color(0xFF121212), Color(0xFF242424), Color.White.copy(alpha = 0.1f), Color.White.copy(alpha = 0.11f), Color.White, Color.White.copy(alpha = 0.6f), accent, Color.Black, 16f)
    }
}
/** A key: the deck's color and corner (never rounder than [r]), or the skin's own drawing. */
fun Modifier.deckKey(d: Deck, on: Boolean = false, fill: Color = if (on) d.lit else d.key, r: Float = 12f): Modifier = d.face?.let { f -> drawBehind { f(on) } }
    ?: RoundedCornerShape(minOf(d.radius, r).dp).let { k -> background(fill, k).let { if (d.keyEdge == Color.Transparent) it else it.border(1.dp, d.keyEdge, k) } }
val LocalDeck = staticCompositionLocalOf { Deck.dark(Color.White) }
