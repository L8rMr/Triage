package com.alenlvovich.triage.ui.skins.aqua

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.cornerRadius
import com.alenlvovich.triage.ui.skin.Kit

// The look of summer 2007, on the first touch phones: a blue glass bar, a pale green display with the pulse in dark ink,
// white tables on upright stripes, and shiny tiles. The computer side of this theme is Aqua itself.

internal fun hex(v: Long) = Color(0xFF000000 or v)
internal fun shine(vararg s: Pair<Float, Long>) = s.map { it.first to hex(it.second) }.toTypedArray()

internal object Aq {
    val head = hex(0x3B4659); val title = hex(0x1C2634); val value = hex(0x324F85); val detail = hex(0x50596A); val chev = hex(0x6E7782)
    val edge = hex(0x9FA6AE); val rule = hex(0xC3C7CC); val ink = hex(0x26331A); val glass = hex(0x6C7659)
    val bar = shine(0f to 0x6C84A3, .49f to 0x4F698B, .5f to 0x425D81, 1f to 0x3C5679)
    val key = shine(0f to 0x58749A, .49f to 0x40608A, .5f to 0x30507C, 1f to 0x2D4D7C)
    val display = shine(0f to 0xCBD5B0, .6f to 0xE6EDD0, 1f to 0xDEE7C5)
    val red = shine(0f to 0xCF544C, .49f to 0xB4261E, .5f to 0xA40D07, 1f to 0xB3170F)
    val green = shine(0f to 0x5C9743, .49f to 0x2F7321, .5f to 0x1F600F, 1f to 0x286D16)
    val blue = shine(0f to 0x5F8CCB, .49f to 0x3467B4, .5f to 0x1F50A0, 1f to 0x2A5DB0)
    val gray = shine(0f to 0x7B828A, .49f to 0x555C65, .5f to 0x3E454E, 1f to 0x474F58)
    val white = shine(0f to 0xFFFFFF, .49f to 0xE9EBEE, .5f to 0xD6DADF, 1f to 0xE4E7EB)
    val off = shine(0f to 0xD6DADF, 1f to 0xD6DADF)
    val gelBlue = shine(0f to 0xE1EFFD, .44f to 0xA7CEF5, .5f to 0x6FB0EE, .76f to 0x8FC8F8, 1f to 0xC9ECFF)
    val gelWhite = shine(0f to 0xFFFFFF, .44f to 0xF4F4F4, .5f to 0xE3E3E3, .78f to 0xF1F1F1, 1f to 0xFFFFFF)
    val fillBlue = shine(0f to 0xD8EAFC, .42f to 0x8DBFF1, .5f to 0x4F97E3, .78f to 0x7FBEF4, 1f to 0xC5EBFF)
    val fillGreen = shine(0f to 0xE4F9D6, .42f to 0xA4DB82, .5f to 0x63B33C, .78f to 0x93D66C, 1f to 0xD6F9BE)
    val fillAmber = shine(0f to 0xFFF0CF, .42f to 0xFAC96F, .5f to 0xE89C22, .78f to 0xFBCB67, 1f to 0xFFF0BC)
    val badge = shine(0f to 0xEE8D86, .48f to 0xD9352B, .52f to 0xC10B06, 1f to 0xC91D12)
    val dock = shine(0f to 0x6E757D, .2f to 0x3F464E, .21f to 0x2B3138, 1f to 0x171B20)

    /** Each kind of tool has its color, the way the first phone's own apps did. The words never depend on it. */
    fun tile(name: String?): Pair<Color, Color> = when (name) {
        "space", "startup", "tidy", "drives" -> hex(0x77BE4C) to hex(0x2C7A14)
        "speedup", "apps", "forgotten", "rename", "sensors", "awake" -> hex(0xF0A33C) to hex(0xB55A04)
        "uninstall", "pdf", "crashes", "heart", "alerts", "game" -> hex(0xE4675A) to hex(0x9E1409)
        "sleep", "dupes", "autopilot", "ports", "history" -> hex(0x9C7BD0) to hex(0x4C2A8A)
        "browsers" -> hex(0x4FB0B8) to hex(0x0F6570)
        "emptytrash", "trash", "clips", "privacy", "displayoff", "play", "lock", "warning", "info" -> hex(0x8E99A5) to hex(0x444E59)
        else -> hex(0x5E9BE0) to hex(0x1D57A5)
    }
}

/** Icons on the blue bar and the dark dock are white drawings. */
internal val LocalOnBar = staticCompositionLocalOf { false }
/** Inside an AI's question: its two answers look like a call. */
internal val LocalCall = staticCompositionLocalOf { false }

/** A white line under dark letters, or a dark one over white letters, as if pressed into the page. */
@Composable internal fun TextStyle.pressed(): TextStyle { val y = with(LocalDensity.current) { 1.dp.toPx() }; return copy(shadow = Shadow(Color.White.copy(alpha = 0.85f), Offset(0f, y), 0f)) }
@Composable internal fun TextStyle.raised(): TextStyle { val y = with(LocalDensity.current) { 1.dp.toPx() }; return copy(shadow = Shadow(Color.Black.copy(alpha = 0.55f), Offset(0f, -y), 0f)) }

private val stripes = HashMap<Int, ShaderBrush>()
/** Upright stripes, 5 and 2 wide. */
@Composable
internal fun Modifier.striped(): Modifier {
    val d = LocalDensity.current.density; val a = Math.round(5 * d); val b = Math.round(2 * d).coerceAtLeast(1)
    val brush = synchronized(stripes) { stripes.getOrPut(a * 100 + b) {
        val m = android.graphics.Bitmap.createBitmap(a + b, 1, android.graphics.Bitmap.Config.ARGB_8888)
        for (x in 0 until a + b) m.setPixel(x, 0, if (x < a) 0xFFCED5DC.toInt() else 0xFFC2CAD3.toInt())
        ShaderBrush(ImageShader(m.asImageBitmap(), TileMode.Repeated, TileMode.Repeated))
    } }
    return drawBehind { drawRect(brush) }
}

/** Shiny, with an edge, and a light line inside its top. */
internal fun Modifier.gel(fill: Array<Pair<Float, Color>>, edge: Color, r: Dp, wide: Dp = 1.dp, light: Float = 0.45f, below: Float = 0f): Modifier = drawBehind {
    val c = CornerRadius(r.toPx()); val w = wide.toPx(); val u = 1.dp.toPx()
    if (below > 0) drawRoundRect(Color.White.copy(alpha = below), Offset(0f, u), size, c)
    drawRoundRect(edge, cornerRadius = c)
    val inner = Size(size.width - 2 * w, size.height - 2 * w); val ic = CornerRadius((r.toPx() - w).coerceAtLeast(0f))
    drawRoundRect(Brush.verticalGradient(*fill, startY = w, endY = size.height - w), Offset(w, w), inner, ic)
    if (light > 0) drawLine(Color.White.copy(alpha = light), Offset(r.toPx(), w + u / 2), Offset(size.width - r.toPx(), w + u / 2), u)
}

/** A white table: a gray line, round corners, and one light line below. A row of a long one draws only its part. */
internal fun Modifier.table(first: Boolean = true, last: Boolean = true): Modifier = drawBehind {
    val r = 9.dp.toPx(); val w = 1.dp.toPx()
    if (first && last) {
        drawRoundRect(Color.White.copy(alpha = 0.75f), Offset(0f, w), size, CornerRadius(r)); drawRoundRect(Aq.edge, cornerRadius = CornerRadius(r))
        drawRoundRect(Color.White, Offset(w, w), Size(size.width - 2 * w, size.height - 2 * w), CornerRadius(r - w)); return@drawBehind
    }
    fun part(o: Float, c: Color, k: Float) = drawPath(Path().apply {
        val t = CornerRadius(if (first) k else 0f); val b = CornerRadius(if (last) k else 0f)
        addRoundRect(RoundRect(Rect(o, if (first) o else 0f, size.width - o, if (last) size.height - o else size.height), t, t, b, b))
    }, c)
    if (last) drawRoundRect(Color.White.copy(alpha = 0.75f), Offset(0f, size.height / 2 + w), Size(size.width, size.height / 2), CornerRadius(r))
    part(0f, Aq.edge, r); part(w, Color.White, r - w)
}

/** A button on the blue bar: 30 drawn, 44 to touch. */
@Composable
internal fun BarButton(onClick: () -> Unit, modifier: Modifier = Modifier, said: String? = null, back: Boolean = false, content: @Composable RowScope.() -> Unit) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row(modifier.heightIn(min = 44.dp).clickable(touch, null, role = Role.Button, onClick = onClick).let { m -> if (said == null) m else m.semantics(mergeDescendants = true) { contentDescription = said } }.padding(vertical = 7.dp)
        .drawBehind { barKey(if (back) 12.dp.toPx() else 0f, down) }.heightIn(min = 30.dp).padding(start = if (back) 17.dp else 10.dp, end = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        CompositionLocalProvider(LocalContentColor provides Color.White, LocalOnBar provides true) { ProvideTextStyle(MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold).raised()) { content() } }
    }
}

/** The sunken blue shape behind a bar's buttons, with a point at the left when it goes back. */
internal fun DrawScope.barKey(point: Float, down: Boolean) {
    val r = 5.dp.toPx(); val w = 1.dp.toPx()
    fun shape(o: Float, dy: Float = 0f) = Path().apply {
        val l = o; val t = o + dy; val x = size.width - o; val b = size.height - o + dy; val k = r - o
        if (point > 0) { moveTo(l, (t + b) / 2); lineTo(point, t); lineTo(x - k, t) } else { moveTo(l + k, t); lineTo(x - k, t) }
        arcTo(Rect(x - 2 * k, t, x, t + 2 * k), -90f, 90f, false); arcTo(Rect(x - 2 * k, b - 2 * k, x, b), 0f, 90f, false)
        if (point > 0) lineTo(point, b) else { arcTo(Rect(l, b - 2 * k, l + 2 * k, b), 90f, 90f, false); arcTo(Rect(l, t, l + 2 * k, t + 2 * k), 180f, 90f, false) }
        close()
    }
    drawPath(shape(0f, w), Color.White.copy(alpha = 0.3f)); drawPath(shape(0f), hex(0x263B57)); drawPath(shape(w), Brush.verticalGradient(*Aq.key))
    if (down) drawPath(shape(w), Color.Black.copy(alpha = 0.3f))
}

/** The glass bar itself. */
internal fun Modifier.blueBar(): Modifier = drawBehind {
    val u = 1.dp.toPx()
    drawRect(Brush.verticalGradient(*Aq.bar)); drawRect(hex(0xA9BACF), size = Size(size.width, u)); drawRect(hex(0x22344C), Offset(0f, size.height - u), Size(size.width, u))
}

/** A shiny square with a white drawing. */
@Composable
internal fun Tile(icon: ImageVector, name: String?, size: Dp, modifier: Modifier = Modifier, down: Boolean = false) {
    val (a, b) = Aq.tile(name); val r = if (size > 40.dp) 11.dp else 6.dp
    val shape = RoundedCornerShape(r)
    Box(modifier.size(size).drawBehind { drawRoundRect(Color.Black.copy(alpha = 0.35f), Offset(0f, 1.5.dp.toPx()), this.size, CornerRadius(r.toPx())) }.clip(shape).drawWithContent {
        drawRect(Brush.verticalGradient(listOf(a, b))); drawContent()
        // the shine: light from above, across the top half
        val w = this.size.width; val h = this.size.height
        drawOval(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.62f), Color.White.copy(alpha = 0.16f)), startY = -h * 0.5f, endY = h * 0.47f), Offset(-w * 0.2f, -h * 0.5f), Size(w * 1.4f, h * 0.97f))
        if (down) drawRect(Color.Black.copy(alpha = 0.4f))
    }.border(1.dp, Color.Black.copy(alpha = 0.35f), shape), contentAlignment = Alignment.Center) {
        val pic = remember(name) { name?.let { Kit.picture("aqua", "art/phone-$it.png") } }
        if (pic != null) Image(pic, null, Modifier.size(size * 0.68f), filterQuality = FilterQuality.High)
        else androidx.compose.material3.Icon(icon, null, Modifier.size(size * 0.62f), tint = Color.White)
    }
}

/** An amount in a glass tube. */
@Composable
internal fun GelBar(f: Double, fill: Array<Pair<Float, Color>>, modifier: Modifier = Modifier, height: Dp = 9.dp) = Box(modifier.fillMaxWidth().height(height).drawBehind {
    val u = 1.dp.toPx()
    drawRect(hex(0xA2A2A2)); drawRect(hex(0x7E7E7E), size = Size(size.width, u)); drawRect(hex(0xB8B8B8), Offset(0f, size.height - u), Size(size.width, u))
    drawRect(Brush.verticalGradient(0f to hex(0xD3D3D3), .6f to hex(0xF9F9F9), 1f to Color.White), Offset(u, u), Size(size.width - 2 * u, size.height - 2 * u))
    val w = ((size.width - 2 * u) * f.coerceIn(0.0, 1.0)).toFloat()
    if (w > u) { drawRect(Brush.verticalGradient(*fill), Offset(u, u), Size(w, size.height - 2 * u)); drawRect(fill[2].second.let { androidx.compose.ui.graphics.lerp(it, Color.Black, 0.45f) }, Offset(w, u), Size(u, size.height - 2 * u)) }
})

@Composable internal fun Chev(color: Color = Aq.chev, down: Boolean = false) = Canvas(Modifier.size(10.dp, 14.dp)) {
    val w = 2.6.dp.toPx(); val x = size.width; val y = size.height
    if (down) { val a = y * 0.36f; drawLine(color, Offset(0f, a), Offset(x / 2, a + x / 2), w, StrokeCap.Square); drawLine(color, Offset(x / 2, a + x / 2), Offset(x, a), w, StrokeCap.Square) }
    else { drawLine(color, Offset(x * 0.2f, y * 0.12f), Offset(x * 0.75f, y / 2), w, StrokeCap.Square); drawLine(color, Offset(x * 0.75f, y / 2), Offset(x * 0.2f, y * 0.88f), w, StrokeCap.Square) }
}

/** The display's pale green glass. [round]: a panel in the page; else a strip from side to side. */
internal fun Modifier.glass(round: Boolean): Modifier = drawBehind {
    val u = 1.dp.toPx(); val r = if (round) 8.dp.toPx() else 0f
    if (round) { drawRoundRect(Color.White.copy(alpha = 0.9f), Offset(0f, u), size, CornerRadius(r)); drawRoundRect(Aq.glass, cornerRadius = CornerRadius(r)) }
    val o = if (round) u else 0f; val s = Size(size.width - 2 * o, size.height - 2 * o); val c = CornerRadius((r - o).coerceAtLeast(0f))
    drawRoundRect(Brush.verticalGradient(*Aq.display), Offset(o, o), s, c)
    if (round) drawRoundRect(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.42f), Color.White.copy(alpha = 0.06f)), endY = size.height * 0.46f), Offset(2 * u, 2 * u), Size(size.width - 4 * u, size.height * 0.46f), CornerRadius(r - 2 * u))
    drawRoundRect(Brush.verticalGradient(listOf(Aq.ink.copy(alpha = 0.34f), Color.Transparent), endY = 5 * u), Offset(o, o), s, c)
    if (!round) drawRect(Aq.glass, Offset(0f, size.height - u), Size(size.width, u))
}

/** Lines 16 apart, etched in the glass. */
internal fun Modifier.etched(): Modifier = drawBehind {
    val c = Color(0x577E8C5C); val s = 16.dp.toPx(); val u = 1.dp.toPx()
    var x = s; while (x < size.width) { drawRect(c, Offset(x, 0f), Size(u, size.height)); x += s }
    var y = s; while (y < size.height) { drawRect(c, Offset(0f, y), Size(size.width, u)); y += s }
}

private val Little = setOf("a", "an", "and", "at", "by", "for", "in", "of", "on", "or", "the", "to", "with")
/** Headings of the era take capitals: "What's Driving It". */
internal fun capitals(s: String): String {
    if ('/' in s || '·' in s) return s
    val w = s.split(' ')
    return w.mapIndexed { i, x -> if (i > 0 && i < w.lastIndex && x in Little) x else x.replaceFirstChar { it.uppercase() } }.joinToString(" ")
}
