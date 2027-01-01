package com.alenlvovich.triage.ui.skin

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.TurnedWindow
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.theme.Triage

// What pages are made of. These are named and shaped like Material's, so a page reads the way any Compose page does, but
// each asks the skin to draw it. A page imports from here, never from androidx.compose.material3 (except Text and
// MaterialTheme, which take the skin's type).

/** An icon by Material's name for it; the skin draws its own. [name]: the kit's name when Material's isn't exact (a tool's id). [chosen]: the on state. */
@Composable
fun Icon(imageVector: ImageVector, contentDescription: String?, modifier: Modifier = Modifier, tint: Color = LocalContentColor.current, name: String? = KitNames.of(imageVector), chosen: Boolean = false) =
    LocalSkin.current.Icon(IconSpec(imageVector, name, chosen), contentDescription, modifier, tint)

/** The main thing here: filled. [danger]: it removes something for good. */
@Composable
fun Button(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, danger: Boolean = false, content: @Composable RowScope.() -> Unit) =
    LocalSkin.current.Button(ButtonSpec(if (danger) ButtonKind.Danger else ButtonKind.Main, enabled, false, LocalPlace.current, onClick), modifier, content)

/** Any other button: an edge, no fill. */
@Composable
fun OutlinedButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, content: @Composable RowScope.() -> Unit) =
    LocalSkin.current.Button(ButtonSpec(ButtonKind.Other, enabled, false, LocalPlace.current, onClick), modifier, content)

/** Words that do something. In a question's buttons it becomes that question's answer. */
@Composable
fun TextButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, danger: Boolean = false, content: @Composable RowScope.() -> Unit) {
    val at = LocalPlace.current
    val kind = when (at) { Place.Yes -> if (danger) ButtonKind.Danger else ButtonKind.Main; Place.No -> ButtonKind.Other; else -> if (danger) ButtonKind.TextDanger else ButtonKind.Text }
    LocalSkin.current.Button(ButtonSpec(kind, enabled, false, at, onClick), modifier, content)
}

/** An icon that does something. Give its Icon a description. [chosen]: it's on. */
@Composable
fun IconButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, chosen: Boolean = false, content: @Composable () -> Unit) =
    LocalSkin.current.IconButton(enabled, chosen, modifier, onClick, content)

@Composable
fun Switch(checked: Boolean, onCheckedChange: ((Boolean) -> Unit)?, modifier: Modifier = Modifier, enabled: Boolean = true) = LocalSkin.current.Switch(checked, enabled, modifier, onCheckedChange)

@Composable
fun Checkbox(checked: Boolean, onCheckedChange: ((Boolean) -> Unit)?, modifier: Modifier = Modifier, enabled: Boolean = true) =
    LocalSkin.current.Check(ToggleableState(checked), enabled, modifier, onCheckedChange?.let { c -> { c(!checked) } })

/** A box for a group: on, off, or some of it. */
@Composable
fun TriCheckbox(state: ToggleableState, onClick: (() -> Unit)?, modifier: Modifier = Modifier, enabled: Boolean = true) = LocalSkin.current.Check(state, enabled, modifier, onClick)

@Composable
fun RadioButton(selected: Boolean, onClick: (() -> Unit)?, modifier: Modifier = Modifier, enabled: Boolean = true) = LocalSkin.current.Radio(selected, enabled, modifier, onClick)

/** Two to four short choices side by side. */
@Composable
fun <T> Choice(options: List<Pair<T, String>>, value: T, modifier: Modifier = Modifier, enabled: Boolean = true, onPick: (T) -> Unit) =
    LocalSkin.current.Choice(options.map { it.second }, options.indexOfFirst { it.first == value }, enabled, modifier) { onPick(options[it].first) }

/** A small button in a row that scrolls sideways. [on] null: it does something; true or false: it's one of a set. */
@Composable
fun Chip(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, icon: ImageVector? = null, on: Boolean? = null) = LocalSkin.current.Chip(text, icon?.let { IconSpec(it) }, on, modifier, onClick)

@Composable
fun Slider(value: Float, onValueChange: (Float) -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, valueRange: ClosedFloatingPointRange<Float> = 0f..1f, onValueChangeFinished: (() -> Unit)? = null) =
    LocalSkin.current.Slider(SliderSpec(value, valueRange, enabled, onValueChangeFinished, onValueChange), modifier)

@Composable
fun OutlinedTextField(
    value: String, onValueChange: (String) -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, textStyle: TextStyle? = null,
    label: (@Composable () -> Unit)? = null, placeholder: (@Composable () -> Unit)? = null, leadingIcon: (@Composable () -> Unit)? = null, trailingIcon: (@Composable () -> Unit)? = null,
    visualTransformation: VisualTransformation = VisualTransformation.None, keyboardOptions: KeyboardOptions = KeyboardOptions.Default, keyboardActions: KeyboardActions = KeyboardActions.Default,
    singleLine: Boolean = false, minLines: Int = 1, maxLines: Int = if (singleLine) 1 else Int.MAX_VALUE,
) = LocalSkin.current.Field(FieldSpec(value, onValueChange, label, placeholder, leadingIcon, trailingIcon, enabled, singleLine, minLines, maxLines, textStyle, visualTransformation, keyboardOptions, keyboardActions), modifier)

/** Search, the same on every page. */
@Composable
fun SearchField(text: String, set: (String) -> Unit, hint: String, modifier: Modifier = Modifier, go: () -> Unit = {}) = LocalSkin.current.Search(text, hint, modifier, set, go)

@Composable
fun DropdownMenu(expanded: Boolean, onDismissRequest: () -> Unit, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = LocalSkin.current.Menu(expanded, modifier, onDismissRequest) {
    TurnedWindow()
    CompositionLocalProvider(LocalPlace provides Place.Page) { content() }
}

@Composable
fun DropdownMenuItem(text: @Composable () -> Unit, onClick: () -> Unit, modifier: Modifier = Modifier, leadingIcon: (@Composable () -> Unit)? = null, trailingIcon: (@Composable () -> Unit)? = null, enabled: Boolean = true) =
    LocalSkin.current.MenuItem(MenuSpec(text, leadingIcon, trailingIcon, enabled, onClick), modifier)

@Composable
fun HorizontalDivider(modifier: Modifier = Modifier) = LocalSkin.current.Divider(modifier)

/** A question. Its confirmButton and dismissButton are TextButtons; the skin turns them into its era's two answers. */
@Composable
fun AlertDialog(
    onDismissRequest: () -> Unit, confirmButton: @Composable () -> Unit, dismissButton: (@Composable () -> Unit)? = null,
    icon: (@Composable () -> Unit)? = null, title: (@Composable () -> Unit)? = null, text: (@Composable () -> Unit)? = null,
) = LocalSkin.current.Dialog(DialogSpec(icon, title, text?.let { t -> { CompositionLocalProvider(LocalPlace provides Place.Page) { t() } } },
    { CompositionLocalProvider(LocalPlace provides Place.Yes) { TurnedWindow(); confirmButton() } }, dismissButton?.let { b -> { CompositionLocalProvider(LocalPlace provides Place.No) { b() } } }, onDismissRequest))

/** A whole page over the app, with its own bar: an AI question, a file picker. Back goes [onBack] when there's a step to go back to, else closes. */
@Composable
fun FullSheet(title: String, onClose: () -> Unit, leave: String = "Cancel", onBack: (() -> Unit)? = null, pulse: Boolean = false, pad: Boolean = false, actions: (@Composable () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) =
    LocalSkin.current.Cover(CoverSpec(leave, title, pulse, pad, onBack, actions, onClose)) {
        TurnedWindow()
        androidx.activity.compose.BackHandler(onBack != null) { onBack?.invoke() }
        CompositionLocalProvider(LocalPlace provides Place.Page) { content() }
    }

/** A sheet from the bottom, for a task beside the page. */
@Composable
fun ModalBottomSheet(onDismissRequest: () -> Unit, content: @Composable ColumnScope.() -> Unit) = LocalSkin.current.Sheet(onDismissRequest) {
    TurnedWindow()
    CompositionLocalProvider(LocalPlace provides Place.Page) { content() }
}

@Composable
fun LinearProgressIndicator(progress: () -> Float, modifier: Modifier = Modifier) = LocalSkin.current.Progress(progress(), modifier)
@Composable
fun LinearProgressIndicator(modifier: Modifier = Modifier) = LocalSkin.current.Progress(null, modifier)
@Composable
fun CircularProgressIndicator(modifier: Modifier = Modifier, color: Color = Triage.palette.secondary) = LocalSkin.current.Spinner(modifier, color)

/** A named group of things. [card]: on a surface of its own; else only the name and what's under it. */
@Composable
fun Group(title: String, modifier: Modifier = Modifier, card: Boolean = true, content: @Composable ColumnScope.() -> Unit) = LocalSkin.current.Group(title, card, modifier, content)

/** Around a page that scrolls ([at]): some eras show how far down you are. */
@Composable
fun Scrolled(at: ScrollableState, modifier: Modifier = Modifier, content: @Composable () -> Unit) = LocalSkin.current.Scrolled(at, modifier, content)

/** Nothing here, said kindly. */
@Composable
fun Empty(title: String, modifier: Modifier = Modifier, line: String? = null) = LocalSkin.current.Empty(title, line, modifier)

/** A level, with the mark where Triage speaks up. */
@Composable
fun Meter(fraction: Double, modifier: Modifier = Modifier, stress: Double = 0.0, mark: Double? = null, color: Color? = null, height: androidx.compose.ui.unit.Dp? = null) =
    LocalSkin.current.Meter(MeterSpec(fraction, stress, mark, color, height), modifier)

/** A tab page's own name, on pages whose shell doesn't write it. */
@Composable
fun PageTitle(text: String, modifier: Modifier = Modifier) { if (!LocalSkin.current.titlesInShell) LocalSkin.current.Title(text, TitleKind.Page, modifier) }
/** The top of a sheet. */
@Composable
fun SheetTitle(text: String, modifier: Modifier = Modifier) = LocalSkin.current.Title(text, TitleKind.Sheet, modifier)

/** The name of a row in a list. Eras that set it bolder than a sentence say so in their Frame. */
val LocalRowTitle = androidx.compose.runtime.staticCompositionLocalOf<TextStyle?> { null }
@Composable
fun rowTitle(): TextStyle = LocalRowTitle.current ?: MaterialTheme.typography.bodyLarge

/** An app by its first letter. */
@Composable
fun Monogram(name: String, modifier: Modifier = Modifier) = LocalSkin.current.Monogram(name, modifier)

/** How many are waiting. */
@Composable
fun CountBadge(n: Int, fill: Color = Triage.palette.warn, ink: Color = Triage.palette.onWarn) {
    Box(Modifier.heightIn(min = 16.dp).widthIn(min = 16.dp).background(fill, RoundedCornerShape(50)).padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
        Text(if (n > 9) "9+" else "$n", color = ink, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold, maxLines = 1)
    }
}
