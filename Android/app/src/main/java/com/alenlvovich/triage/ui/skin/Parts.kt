package com.alenlvovich.triage.ui.skin

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

// Parts with no look of their own, for skins to build with.

/** "268 GB free" as "268" and "GB free"; "82%, not plugged in" as "82" and "%, not plugged in"; "Normal" as "" and "Normal". */
fun reading(s: String): Pair<String, String> {
    val n = s.takeWhile { it.isDigit() || it == '.' || it == ',' }.trimEnd('.', ',')
    return n to s.drop(n.length).trim()
}

/** A line of large type that takes only the height of its digits: [cap] tall, standing on its baseline. */
fun Modifier.capHeight(cap: Dp) = layout { m, c ->
    val t = m.measure(Constraints(maxWidth = c.maxWidth)); val h = cap.roundToPx(); val base = t[FirstBaseline]
    layout(t.width, h, mapOf(FirstBaseline to h)) { t.place(0, h - base) }
}

/** Something that moves draws in a layer of its own, so the page around it isn't drawn again with every frame. */
fun Modifier.ownLayer() = graphicsLayer { clip = true }

/** Large and still: kept as a picture, not drawn again from its outlines whenever something near it moves. */
fun Modifier.asPicture() = graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }

/** A little wider than the room it's given, on both sides: pages keep 16 at the side, and some eras kept less. */
fun Modifier.spread(by: Dp) = layout { m, c ->
    val more = by.roundToPx()
    val t = m.measure(c.copy(minWidth = if (c.minWidth == c.maxWidth) c.maxWidth + more * 2 else c.minWidth, maxWidth = c.maxWidth + more * 2))
    layout(minOf(t.width, c.maxWidth), t.height) { t.place(-more, 0) }
}

/** A rule from edge to edge of whatever clips it (a card, a menu), however far in the page asked for it. */
@Composable
fun RuleAcross(color: Color, modifier: Modifier = Modifier, thick: Dp = 1.dp) = Box(modifier.fillMaxWidth().height(thick).drawBehind { drawRect(color, Offset(-size.width * 2, 0f), Size(size.width * 5, size.height)) })

/**
 * The middle of a top bar: the page's [name], then the pulse in what's left. With room, [wide] of the line and its [words];
 * without, [narrow] of the line alone, and the name keeps the rest. [name], [line], and [words] are one element each.
 */
@Composable
fun BarFit(line: @Composable (Dp) -> Unit, words: @Composable () -> Unit, modifier: Modifier = Modifier, wide: Dp = 64.dp, narrow: Dp = 40.dp, gap: Dp = 8.dp, name: @Composable () -> Unit) = androidx.compose.ui.layout.SubcomposeLayout(modifier.fillMaxWidth()) { c ->
    val room = c.maxWidth; val g = gap.roundToPx(); val loose = Constraints(maxHeight = c.maxHeight)
    val n = subcompose("name", name).first()
    val w = subcompose("words", words).first().measure(loose)
    val full = n.maxIntrinsicWidth(Constraints.Infinity) + g * 2 + wide.roundToPx() + w.width <= room
    val l = subcompose("line") { line(if (full) wide else narrow) }.first().measure(loose)
    val beat = l.width + if (full) g + w.width else 0
    val t = n.measure(Constraints(maxWidth = (room - beat - g).coerceAtLeast(0), maxHeight = c.maxHeight))
    val h = maxOf(t.height, l.height, if (full) w.height else 0).coerceAtLeast(c.minHeight)
    layout(room, h) { t.placeRelative(0, (h - t.height) / 2); l.placeRelative(room - beat, (h - l.height) / 2); if (full) w.placeRelative(room - w.width, (h - w.height) / 2) }
}

/** A window over the app that reaches every edge, over a shade [dim] strong: [content] sits at the bottom of a phone and in the middle of a tablet, and is told which. */
@Composable
fun Over(close: () -> Unit, dim: Float, content: @Composable (wide: Boolean) -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge(dim)
    BoxWithConstraints(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = close)) {
        val wide = maxWidth >= 600.dp
        Box(Modifier.fillMaxSize().statusBarsPadding().imePadding().let { if (wide) it.navigationBarsPadding() else it }, contentAlignment = if (wide) Alignment.Center else Alignment.BottomCenter) { content(wide) }
    }
}

/** What's inside a window doesn't close it. */
@Composable
fun Modifier.stopTaps() = this.clickable(remember { MutableInteractionSource() }, null) {}

/** Search as a field: the glass in front, a cross once something is typed. */
@Composable
fun searchSpec(text: String, hint: String, set: (String) -> Unit, go: () -> Unit, icon: Dp = 20.dp): FieldSpec {
    val focus = LocalFocusManager.current
    return FieldSpec(text, set, null, { Text(hint, maxLines = 1, overflow = TextOverflow.Ellipsis) }, { Icon(Icons.Outlined.Search, null, Modifier.size(icon)) },
        if (text.isEmpty()) null else ({ IconButton({ set("") }) { Icon(Icons.Filled.Close, "Clear", Modifier.size(18.dp)) } }), true, true, 1, 1, null, VisualTransformation.None,
        KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), KeyboardActions(onSearch = { focus.clearFocus(); go() }))
}

/**
 * A field without a look: typing, the label over it, the hint, and what's in front and behind. [frame] draws the box for
 * whether you're typing in it, and calls what it's given inside.
 */
@Composable
fun BareField(f: FieldSpec, modifier: Modifier, ink: Color, faint: Color, cursor: Color, label: TextStyle = MaterialTheme.typography.titleMedium, style: TextStyle = MaterialTheme.typography.bodyLarge, inset: Dp = 10.dp, frame: @Composable (on: Boolean, inside: @Composable () -> Unit) -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val on by touch.collectIsFocusedAsState()
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(label) { l() } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = style.merge(f.style).copy(color = if (f.enabled) ink else faint), keyboardOptions = f.options, keyboardActions = f.actions,
            singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(cursor)) { inner ->
            frame(on) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    CompositionLocalProvider(LocalContentColor provides faint) { f.lead?.invoke() }
                    Box(Modifier.weight(1f).padding(vertical = inset)) {
                        if (f.value.isEmpty()) CompositionLocalProvider(LocalContentColor provides faint) { ProvideTextStyle(style) { f.hint?.invoke() } }
                        inner()
                    }
                    CompositionLocalProvider(LocalContentColor provides faint) { f.trail?.invoke() }
                }
            }
        }
    }
}
