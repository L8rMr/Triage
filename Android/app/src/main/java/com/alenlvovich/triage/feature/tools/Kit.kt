package com.alenlvovich.triage.feature.tools

import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.unit.sp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.decodeFromJsonElement
import com.alenlvovich.triage.core.models.WireJson

// Things every tool screen does (ToolChrome in MacTools.swift): the "Couldn't do that" alert, the little "done" toast,
// a success tap in the hand, and the grouped-list look of the iPhone's tool screens in the theme's cards.

/** A screen's error and toast. */
class ToolState {
    var error by mutableStateOf<String?>(null)
    var toast by mutableStateOf<String?>(null)

    /** Run a request; its failure becomes the alert (the computer's own sentence). */
    suspend fun attempt(block: suspend () -> Unit) {
        try { block() } catch (c: CancellationException) { throw c } catch (e: Exception) { fail(e) }
    }

    fun fail(e: Exception) {
        val m = e.message ?: "Something went wrong"
        // a "Part of Triage Pro" refusal already opened the locked card; one dialog is enough
        if (!m.startsWith("Part of Triage Pro")) error = m
    }

    /** The success tap and the toast, gone after a moment. */
    suspend fun flash(view: View, text: String, ms: Long = 2000) {
        Haptics.success(view)
        toast = text
        delay(ms)
        if (toast == text) toast = null
    }
}

@Composable fun rememberToolState() = remember { ToolState() }

object Haptics {
    /** UINotificationFeedbackGenerator's .success. */
    fun success(view: View) {
        view.performHapticFeedback(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY)
    }
    fun tick(view: View) { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
}

/** The error alert and the toast over a screen, plus the theme's backdrop behind it. [bottom]: a pinned action. */
@Composable
fun ToolChrome(s: ToolState, bottom: @Composable ColumnScope.() -> Unit = {}, content: @Composable BoxScope.() -> Unit) {
    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth(), content = content)
            Column(Modifier.fillMaxWidth(), content = bottom)
        }
        Toast(s.toast, Modifier.align(Alignment.BottomCenter))
    }
    s.error?.let { e ->
        AlertDialog(
            onDismissRequest = { s.error = null },
            confirmButton = { TextButton(onClick = { s.error = null }) { Text("OK") } },
            title = { Text("Couldn't do that") },
            text = { Text(e) },
        )
    }
}

/** The capsule that says what just happened. */
@Composable
fun Toast(text: String?, modifier: Modifier = Modifier) {
    val p = Triage.palette
    var last by remember { mutableStateOf("") }
    if (text != null) last = text
    AnimatedVisibility(text != null, modifier.padding(bottom = 24.dp).navigationBarsPadding(),
        enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
        Text(last, Modifier.background(p.card, RoundedCornerShape(50)).padding(horizontal = 16.dp, vertical = 10.dp),
            style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = p.text)
    }
}

/** The big action at the bottom ("Move 1.2 GB to the Trash"), like the iPhone's safe-area button. */
@Composable
fun BottomAction(text: String, danger: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val p = Triage.palette
    Button(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth().background(p.bg).padding(horizontal = 16.dp, vertical = 8.dp).navigationBarsPadding(),
        colors = if (danger) ButtonDefaults.buttonColors(containerColor = p.warn, contentColor = Color.White) else ButtonDefaults.buttonColors()) {
        Text(text, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(vertical = 4.dp), textAlign = TextAlign.Center)
    }
}

/** A confirmation (the iPhone's confirmationDialog): a title, a line, the action in red when it removes something. */
@Composable
fun Confirm(title: String, message: String? = null, action: String, danger: Boolean = true, onDismiss: () -> Unit, onConfirm: () -> Unit) {
    val p = Triage.palette
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = message?.let { { Text(it) } },
        confirmButton = { TextButton(onClick = { onDismiss(); onConfirm() }) { Text(action, color = if (danger) p.warn else p.accent, fontWeight = FontWeight.SemiBold) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

/** A tool's list with pull to refresh (when it has something to refresh). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ToolList(onRefresh: (suspend () -> Unit)? = null, content: LazyListScope.() -> Unit) {
    val scope = rememberCoroutineScope()
    var refreshing by remember { mutableStateOf(false) }
    val list = @Composable {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp), content = content)
    }
    if (onRefresh == null) list()
    else PullToRefreshBox(isRefreshing = refreshing, onRefresh = { scope.launch { refreshing = true; try { onRefresh() } finally { refreshing = false } } }) { list() }
}

/** One inset-grouped section as one card: header above, footer below. */
fun LazyListScope.section(header: String? = null, footer: String? = null, key: Any? = null, content: @Composable ColumnScope.() -> Unit) {
    item(key = key) {
        Column(Modifier.fillMaxWidth().padding(bottom = 18.dp)) {
            if (header != null) SectionLabel(header, Modifier.padding(start = 4.dp, bottom = 6.dp))
            TriageCard(padding = 0) { Column(Modifier.padding(vertical = 4.dp), content = content) }
            if (footer != null) FooterText(footer)
        }
    }
}

@Composable
fun FooterText(text: String) {
    Text(text, Modifier.padding(start = 4.dp, end = 4.dp, top = 6.dp), style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
}

/**
 * A long section whose rows are each a lazy item (hundreds of apps stay smooth): the rows draw the card between them,
 * rounded at the ends.
 */
fun <T> LazyListScope.rows(
    items: List<T>, key: (T) -> Any, header: String? = null, footer: String? = null, headerKey: Any? = null,
    row: @Composable (T) -> Unit,
) {
    if (header != null) item(key = headerKey ?: "h:$header") { SectionLabel(header, Modifier.padding(start = 4.dp, bottom = 6.dp)) }
    val seen = HashSet<Any>()
    items.forEachIndexed { i, t ->
        // the computer can send two rows with the same name; a list can't hold one key twice
        val k = key(t).let { if (seen.add(it)) it else "$it#$i" }
        item(key = k) {
            Column(Modifier.fillMaxWidth().groupRow(i == 0, i == items.lastIndex)) {
                row(t)
                if (i != items.lastIndex) HorizontalDivider(Modifier.padding(start = 16.dp), color = Triage.palette.stroke.copy(alpha = 0.5f))
            }
        }
    }
    item(key = (headerKey ?: header ?: items.hashCode()).toString() + ":end") {
        Column(Modifier.padding(bottom = 18.dp)) { if (footer != null) FooterText(footer) }
    }
}

/** A row's slice of a grouped card. */
fun Modifier.groupRow(first: Boolean, last: Boolean): Modifier = composed {
    val p = Triage.palette
    val r = p.radius.dp
    val shape = RoundedCornerShape(
        topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp,
        bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp,
    )
    this.clip(shape).background(cardFill(p), shape)
}

private fun cardFill(p: Palette) = when (p.cardStyle) { CardStyle.Aqua, CardStyle.Xp, CardStyle.OneBit -> Color.White; else -> p.card }

/** A row's padding inside a section. */
val RowPad = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)

/** A thin divider between rows in a section. */
@Composable fun RowDivider() = HorizontalDivider(Modifier.padding(start = 16.dp), color = Triage.palette.stroke.copy(alpha = 0.5f))

/** "Measuring…" with a spinner. */
@Composable
fun Busy(text: String) {
    val p = Triage.palette
    androidx.compose.foundation.layout.Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = p.secondary)
        Text(text, color = p.secondary, style = MaterialTheme.typography.bodyMedium)
    }
}

/** A plain secondary line ("Nothing is listening."). */
@Composable
fun Quiet(text: String) {
    Text(text, RowPad, color = Triage.palette.secondary, style = MaterialTheme.typography.bodyMedium)
}

/** Full control on the computer (Settings › iPhone › Full control): actions that change things need it. */
@Composable
fun canEdit(): Boolean {
    val link by Core.repo.link.collectAsState()
    val m by link.mode.collectAsState()
    return m == "full"
}

/** The words for the computer on screen (Mac or PC), recomposed when the platform changes. */
@Composable
fun words(): com.alenlvovich.triage.core.link.Words {
    val link by Core.repo.link.collectAsState()
    @Suppress("UNUSED_VARIABLE") val pf by link.platform.collectAsState()
    return link.words
}

@Composable
fun macName(): String {
    val link by Core.repo.link.collectAsState()
    val n by link.macName.collectAsState()
    return n
}

// Reading the computer's loose replies (the iPhone reads them as [String: Any]).

fun JsonObject.str(k: String): String? = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
fun JsonObject.bool(k: String): Boolean? = (this[k] as? JsonPrimitive)?.booleanOrNull
fun JsonObject.int(k: String): Int? = (this[k] as? JsonPrimitive)?.let { it.intOrNull ?: it.doubleOrNull?.toInt() }
fun JsonObject.dbl(k: String): Double? = (this[k] as? JsonPrimitive)?.doubleOrNull
fun JsonObject.strings(k: String): List<String> = (this[k] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content } ?: emptyList()

/** One field decoded into a list of models; empty when it's missing or doesn't fit. */
inline fun <reified T> JsonObject.list(k: String): List<T> {
    val e: JsonElement = this[k] ?: return emptyList()
    return runCatching { WireJson.decodeFromJsonElement<List<T>>(e) }.getOrDefault(emptyList())
}

/** The last part of a path ("/Users/me/a.txt" → "a.txt"), for Mac and Windows paths alike. */
fun fileName(path: String): String = path.trimEnd('/', '\\').substringAfterLast('/').substringAfterLast('\\')

/** The folder a path is in, with the home folder shortened to "~" (tildePath in FilesScreen.swift). */
fun folderOf(path: String, home: String?): String {
    val cut = maxOf(path.lastIndexOf('/'), path.lastIndexOf('\\'))
    val dir = if (cut > 0) path.substring(0, cut) else path
    return tilde(dir, home)
}

fun tilde(path: String, home: String?): String = if (home != null && home.isNotEmpty() && path.startsWith(home)) "~" + path.removePrefix(home) else path

/** "1 file", "3 files". */
fun plural(n: Int, one: String, many: String = one + "s") = "$n ${if (n == 1) one else many}"

/** The big numbers (heart rate, free space): the theme's face, else monospaced bold (Font.hero on the iPhone). */
@Composable
fun hero(size: Float, weight: FontWeight = FontWeight.Bold): androidx.compose.ui.text.TextStyle {
    val p = Triage.palette
    val family = p.font ?: if (p.condensed || p.cardStyle == CardStyle.Quiet) null else androidx.compose.ui.text.font.FontFamily.Monospace
    return MaterialTheme.typography.displaySmall.copy(
        fontFamily = family, fontWeight = weight,
        fontSize = (size * (if (p.font != null || p.condensed) p.fontScale else 1f)).sp,
        lineHeight = (size * 1.1f).sp,
    )
}

/** Before the first reading: the shape of the content, greyed (SwiftUI's .redacted(reason: .placeholder)). */
fun Modifier.redacted(on: Boolean): Modifier = if (!on) this else composed {
    val c = Triage.palette.secondary.copy(alpha = 0.22f)
    this.drawWithContent { drawRoundRect(c, cornerRadius = androidx.compose.ui.geometry.CornerRadius(4.dp.toPx())) }
}

/**
 * A level bar (bar() in HomeScreen.swift): [stress] picks the color (or, on System 7, the dither); [color] overrides it.
 * No BoxWithConstraints here: tiles measure their height from their content.
 */
@Composable
fun LevelBar(fraction: Double, modifier: Modifier = Modifier, stress: Double = 0.0, color: Color? = null, height: Int = 7) {
    val p = Triage.palette
    Box(modifier.fillMaxWidth().height(height.dp).clip(RoundedCornerShape(50)).background(p.text.copy(alpha = 0.08f))) {
        com.alenlvovich.triage.ui.components.VitalFill(stress,
            Modifier.fillMaxWidth(fraction.coerceIn(0.0, 1.0).toFloat()).widthIn(min = (height - 1).dp).fillMaxHeight().clip(RoundedCornerShape(50)), color)
    }
}

/** A row's size bar: the bigger it is, the more of the row it fills (SizeBar in MacTools.swift). */
@Composable
fun SizeBar(fraction: Double, modifier: Modifier = Modifier, color: Color = Triage.palette.accent) {
    Box(modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(50)).background(color.copy(alpha = 0.18f))) {
        Box(Modifier.fillMaxWidth(fraction.coerceIn(0.0, 1.0).toFloat()).widthIn(min = 3.dp).fillMaxHeight().clip(RoundedCornerShape(50)).background(color))
    }
}
