package com.alenlvovich.triage.feature.files

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.cos.COSDictionary
import com.tom_roush.pdfbox.cos.COSArray
import com.tom_roush.pdfbox.pdmodel.PDResources
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotation
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotationMarkup
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotationLink
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotationRubberStamp
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotationSquareCircle
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotationTextMarkup
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAnnotationWidget
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAppearanceDictionary
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDAppearanceStream
import com.tom_roush.pdfbox.pdmodel.interactive.annotation.PDBorderStyleDictionary
import com.tom_roush.pdfbox.pdmodel.interactive.form.PDChoice
import com.tom_roush.pdfbox.pdmodel.interactive.form.PDRadioButton
import com.tom_roush.pdfbox.pdmodel.interactive.form.PDTerminalField
import com.tom_roush.pdfbox.contentstream.operator.color.SetNonStrokingColor
import com.tom_roush.pdfbox.contentstream.operator.color.SetNonStrokingColorN
import com.tom_roush.pdfbox.contentstream.operator.color.SetNonStrokingColorSpace
import com.tom_roush.pdfbox.contentstream.operator.color.SetNonStrokingDeviceCMYKColor
import com.tom_roush.pdfbox.contentstream.operator.color.SetNonStrokingDeviceGrayColor
import com.tom_roush.pdfbox.contentstream.operator.color.SetNonStrokingDeviceRGBColor
import androidx.compose.runtime.mutableStateMapOf
import java.util.Calendar
import com.tom_roush.pdfbox.cos.COSName
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.graphics.color.PDColor
import com.tom_roush.pdfbox.pdmodel.graphics.color.PDDeviceRGB
import com.tom_roush.pdfbox.pdmodel.graphics.image.JPEGFactory
import com.tom_roush.pdfbox.pdmodel.graphics.image.LosslessFactory
import com.tom_roush.pdfbox.pdmodel.graphics.state.PDExtendedGraphicsState
import com.tom_roush.pdfbox.pdmodel.interactive.form.PDCheckBox
import com.tom_roush.pdfbox.pdmodel.interactive.form.PDTextField
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import com.tom_roush.pdfbox.util.Matrix
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.atomic.AtomicLong

// The PDF editor's document: Android's PdfRenderer draws the pages, PDFBox reads the words and writes the result.
// Every mark is kept in the page's own points (as displayed, top-left origin). Saved, they become real PDF
// annotations, like PDFKit writes them on the iPhone: ink, highlight / underline / strike-out, typed text (FreeText,
// in the PDF's own face or embedded Noto Sans), white-out boxes and pictures (stamps). Preview and Acrobat can move,
// edit or delete them later. Redacted pages are flattened to a picture so the hidden words are gone for good.

/** Where a PDF came from: a copy on the phone, and the computer's path when it came from there. */
data class PdfSource(val local: File, val macPath: String?)

private val ids = AtomicLong(1)

sealed class Mark {
    val id: Long = ids.getAndIncrement()
    abstract val bounds: Rect

    /** A pen or marker stroke. [width] in points. */
    class Ink(val points: List<Offset>, val color: Int, val width: Float, val marker: Boolean) : Mark() {
        override val bounds: Rect get() {
            val xs = points.map { it.x }; val ys = points.map { it.y }
            return Rect(xs.min() - width, ys.min() - width, xs.max() + width, ys.max() + width)
        }
    }
    enum class Fill { Highlight, White, Redact }
    class Box(val rect: Rect, val fill: Fill) : Mark() { override val bounds get() = rect }
    /** Underline or strike-through ([kind] "underline" / "strike") over the words in [box]. */
    class Line(val from: Offset, val to: Offset, val color: Int, val width: Float, val kind: String = "underline", val box: Rect? = null) : Mark() {
        override val bounds get() = Rect(minOf(from.x, to.x), minOf(from.y, to.y) - width - 2, maxOf(from.x, to.x), maxOf(from.y, to.y) + width + 2)
    }
    /**
     * Typed words: [at] is the top-left of the first line; [rightEdge] keeps amounts lined up on their right edge.
     * [look] is the face: the PDF's own for changed words, the system face for placed text.
     */
    class Text(val text: String, val at: Offset, val size: Float, val color: Int, val rightEdge: Boolean = false,
               val look: TextLook = TextLook.placed) : Mark() {
        val lines get() = text.split('\n')
        val width: Float get() = lines.maxOf { measure(it, size, look) }
        val height: Float get() = lines.size * size * 1.2f
        override val bounds get() = if (rightEdge) Rect(at.x - width, at.y, at.x, at.y + height) else Rect(at.x, at.y, at.x + width, at.y + height)
    }
    /** A picture or a signature. */
    class Picture(val bitmap: Bitmap, val rect: Rect) : Mark() { override val bounds get() = rect }

    companion object {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.SANS_SERIF }
        /** Width of a line in its face, in points. */
        fun measure(s: String, size: Float, look: TextLook = TextLook.placed): Float = synchronized(paint) {
            paint.typeface = PdfFonts.typeface(look); paint.textSize = size; paint.measureText(s)
        }
    }
}

/** One page of the document as it will be saved: which original page (or a blank one), and the turn you gave it. */
data class PageRef(val key: Long, val src: Int, val rot: Int = 0, val blank: Boolean = false)

/** A selection from word [a] on page [aKey] to word [b] on page [bKey] (either way round, possibly across pages). */
data class Sel(val aKey: Long, val a: Int, val bKey: Long, val b: Int)

/** A note or mark that was already in the file: original page, its index in that page's annotations, where it is. */
data class Existing(val src: Int, val index: Int, val rect: Rect)

/** Fields, links and pop-ups stay live annotations; everything else is a note or mark you see on the page. */
fun liveAnnotation(a: PDAnnotation) = a is PDAnnotationWidget || a is PDAnnotationLink || a.subtype == "Popup"

/** A word on a page, in the page's displayed points, with the PDF font it's set in and its color. */
data class Word(val text: String, val box: Rect, val size: Float, val baseline: Float, val font: String? = null, val color: Int = 0xFF000000.toInt())

/**
 * One form field's box on a page (a field can have several), in the page's displayed points. Tapped on the page like
 * on the iPhone: text fields type in place, check boxes and radio buttons toggle, lists open their choices.
 */
data class FormWidget(
    val field: String, val kind: Kind, val src: Int, val rect: Rect,
    /** A check box's or radio button's "on" name. */
    val on: String = "",
    /** A list's choices: (saved value, shown text). */
    val options: List<Pair<String, String>> = emptyList(),
    val multiline: Boolean = false,
    val readOnly: Boolean = false,
) {
    enum class Kind { Text, Check, Radio, Choice }
}

enum class PdfMode { View, Draw, Place, Erase, Box }
enum class InkKind { Pen, Marker, Eraser }

sealed class Placeable {
    class Words(val text: String, val color: Int) : Placeable()
    class Image(val bitmap: Bitmap, val width: Float) : Placeable()
}

@Stable
class PdfEditorModel(private val ctx: Context, val source: PdfSource) {
    /** The file the pages are drawn from. */
    val working: File get() = source.local
    var pages: PdfPages? by mutableStateOf(null); private set
    /** Bumps when the pages need redrawing. */
    var version by mutableIntStateOf(0); private set
    val refs = mutableStateListOf<PageRef>()
    val marks = mutableStateListOf<Pair<Long, Mark>>()   // page key → mark, in the order they were added
    var mode by mutableStateOf(PdfMode.View)
    var ink by mutableStateOf(InkKind.Pen)
    var inkColor by mutableIntStateOf(0xFF0A84FF.toInt())
    var inkWidth by mutableStateOf(3f)
    var dirty by mutableStateOf(false)
    var placing: Placeable? = null
    /** The selected words: a page and a range of its words (inclusive). */
    var selection by mutableStateOf<Sel?>(null)
    /** Each page on screen right now and its points-to-pixels scale, for selecting across pages. */
    val frames = HashMap<Long, Pair<androidx.compose.ui.layout.LayoutCoordinates, Float>>()
    /** Notes and marks that were already in the file, by original page (the eraser can take them away). */
    var existing by mutableStateOf<Map<Int, List<Existing>>>(emptyMap()); private set
    /** Those you erased: (original page, its index in the page's annotations). Gone from the saved file. */
    val removedExisting = mutableStateListOf<Pair<Int, Int>>()
    var failed by mutableStateOf<String?>(null)
    /** The form's boxes, by original page. */
    var widgets by mutableStateOf<Map<Int, List<FormWidget>>>(emptyMap()); private set
    /** Every field's value as shown (a check box's or radio's "on" name, or "Off"); only [touched] ones are written. */
    val formValues = mutableStateMapOf<String, String>()
    private val touched = HashSet<String>()

    private var doc: PDDocument? = null
    private val lock = Mutex()
    private val wordCache = HashMap<Int, List<Word>>()
    private var nextKey = 1L

    val canUndo get() = marks.isNotEmpty()

    init { PdfFonts.init(ctx) }

    suspend fun open() { withContext(Dispatchers.IO) { openNow() } }

    private fun openNow() {
        try {
            PDFBoxResourceLoader.init(ctx.applicationContext)
            // Android's renderer draws no annotations: notes and marks already in the file are drawn into a copy
            // just for the screen, so they show like they do in PDFView
            val pg = PdfPages(runCatching { shownCopy(working, emptySet()) }.getOrNull() ?: working)
            pages = pg
            refs.clear()
            for (i in 0 until pg.count) refs += PageRef(nextKey++, i)
            val d = runCatching { PDDocument.load(working) }.getOrNull()
            doc = d
            if (d != null) { runCatching { readForm(d, pg.sizes) }; runCatching { readExisting(d, pg.sizes) } }
        } catch (e: Exception) {
            failed = "This PDF can't be opened here: ${e.message ?: "it may be locked with a password"}"
        }
    }

    /**
     * A copy of [f] with its annotations painted into the pages (fields and links stay live), leaving out the ones in
     * [gone], or null if there's nothing to paint.
     */
    private fun shownCopy(f: File, gone: Set<Pair<Int, Int>>): File? = PDDocument.load(f).use { d ->
        var any = false
        for (i in 0 until d.numberOfPages) {
            val page = d.getPage(i)
            val annots = page.annotations
            if (annots.all(::liveAnnotation)) continue
            val erased = annots.filterIndexed { j, _ -> (i to j) in gone }.toSet()
            PdfWriter.flattenAnnotations(d, page, skip = { liveAnnotation(it) || it in erased })
            page.annotations = annots.filter(::liveAnnotation)
            any = true
        }
        if (!any) return@use null
        val out = File(ctx.cacheDir, "pdf/shown-" + System.nanoTime().toString(36) + ".pdf").apply { parentFile?.mkdirs() }
        d.save(out)
        out
    }

    private fun readExisting(d: PDDocument, sizes: List<Pair<Int, Int>>) {
        val out = HashMap<Int, List<Existing>>()
        for (i in 0 until d.numberOfPages) {
            val page = d.getPage(i)
            val (pw, ph) = sizes.getOrElse(i) { 612 to 792 }
            val sp = PdfWriter.space(page, page.rotation, pw.toFloat(), ph.toFloat())
            val list = page.annotations.mapIndexedNotNull { j, a ->
                if (liveAnnotation(a) || a.isHidden) return@mapIndexedNotNull null
                val r = a.rectangle ?: return@mapIndexedNotNull null
                Existing(i, j, sp.toDisplay(r.lowerLeftX, r.lowerLeftY, r.upperRightX, r.upperRightY))
            }
            if (list.isNotEmpty()) out[i] = list
        }
        existing = out
    }

    /** The pages drawn again (after erasing a note that was in the file). */
    suspend fun redraw() {
        val gone = removedExisting.toSet()
        val fresh = withContext(Dispatchers.IO) { PdfPages(runCatching { shownCopy(working, gone) }.getOrNull() ?: working) }
        val old = pages
        pages = fresh
        old?.close()
        version++
    }

    fun close() {
        runCatching { pages?.close() }
        runCatching { doc?.close() }
    }

    /** Displayed size of a page in points. Blank pages take the first page's size (like the iPhone's blank page). */
    fun size(ref: PageRef): Pair<Int, Int> {
        val s = pages?.sizes ?: return 612 to 792
        return if (ref.blank) (s.firstOrNull() ?: (612 to 792)) else s.getOrElse(ref.src) { 612 to 792 }
    }

    fun marksOn(key: Long) = marks.filter { it.first == key }.map { it.second }

    fun add(key: Long, m: Mark) { marks += key to m; dirty = true }

    fun undo() { if (marks.isNotEmpty()) marks.removeAt(marks.lastIndex) }

    /**
     * The eraser: the topmost mark under the finger, or else a note, mark or picture that was already in the file
     * (like the iPhone's eraser, which removes any annotation but a form field). True when the pages need [redraw].
     */
    fun eraseAt(key: Long, pt: Offset): Boolean {
        val hit = marks.lastOrNull { it.first == key && it.second.bounds.inflate(6f).contains(pt) }
        if (hit != null) { marks.remove(hit); dirty = true; return false }
        val ref = refs.firstOrNull { it.key == key } ?: return false
        if (ref.blank || refs.firstOrNull { !it.blank && it.src == ref.src }?.key != key) return false
        val old = existing[ref.src].orEmpty().lastOrNull { (it.src to it.index) !in removedExisting && it.rect.inflate(6f).contains(pt) } ?: return false
        removedExisting += old.src to old.index
        dirty = true
        return true
    }

    /** The ink eraser while drawing: strokes the finger passes over. */
    fun eraseInk(key: Long, pt: Offset) {
        val hit = marks.filter { (k, m) -> k == key && m is Mark.Ink && m.points.any { (it - pt).getDistance() < 8f + m.width } }
        if (hit.isNotEmpty()) { marks.removeAll(hit); dirty = true }
    }

    fun switchMode(m: PdfMode) {
        mode = m
        if (m != PdfMode.View) selection = null
    }

    fun place(p: Placeable) { placing = p; switchMode(PdfMode.Place) }

    fun placeAt(key: Long, pt: Offset) {
        when (val what = placing ?: return) {
            // like the iPhone's free text: the tap is the top-left corner, the system face at 14 pt
            is Placeable.Words -> add(key, Mark.Text(what.text, Offset(pt.x + 2f, pt.y), 14f, what.color, look = TextLook.placed))
            is Placeable.Image -> {
                val w = what.width
                val h = w * what.bitmap.height / maxOf(what.bitmap.width, 1)
                add(key, Mark.Picture(what.bitmap, Rect(pt.x - w / 2, pt.y - h / 2, pt.x + w / 2, pt.y + h / 2)))
            }
        }
        placing = null
        switchMode(PdfMode.View)
    }

    // MARK: Words

    suspend fun words(ref: PageRef): List<Word> {
        if (ref.blank) return emptyList()
        wordCache[ref.src]?.let { return it }
        val d = doc ?: return emptyList()
        val list = lock.withLock { withContext(Dispatchers.IO) { runCatching { WordStripper.read(d, ref.src) }.getOrDefault(emptyList()) } }
        wordCache[ref.src] = list
        return list
    }

    /** The selection's two ends in reading order: (page key, word) first, then last. Null when nothing is selected. */
    fun ends(): Pair<Pair<Long, Int>, Pair<Long, Int>>? {
        val sl = selection ?: return null
        val ia = refs.indexOfFirst { it.key == sl.aKey }; val ib = refs.indexOfFirst { it.key == sl.bKey }
        if (ia < 0 || ib < 0) return null
        return if (PdfGeometry.before(ia, sl.a, ib, sl.b)) (sl.aKey to sl.a) to (sl.bKey to sl.b) else (sl.bKey to sl.b) to (sl.aKey to sl.a)
    }

    /** The selected words page by page (a selection can run across pages): page key, first word index, the words. */
    fun selectedPieces(): List<Triple<Long, Int, List<Word>>> {
        val (start, end) = ends() ?: return emptyList()
        val i0 = refs.indexOfFirst { it.key == start.first }; val i1 = refs.indexOfFirst { it.key == end.first }
        val out = mutableListOf<Triple<Long, Int, List<Word>>>()
        for (pi in i0..i1) {
            val ref = refs[pi]
            if (ref.blank) continue
            val ws = wordCache[ref.src] ?: continue
            val lo = (if (pi == i0) start.second else 0).coerceAtLeast(0)
            val hi = (if (pi == i1) end.second else ws.lastIndex).coerceAtMost(ws.lastIndex)
            if (lo <= hi) out += Triple(ref.key, lo, ws.subList(lo, hi + 1))
        }
        return out
    }

    /** The first page's part of the selection (Change words works there, like the iPhone's). */
    fun selectedWords(): Pair<Long, List<Word>>? = selectedPieces().firstOrNull()?.let { it.first to it.third }

    val selectedText: String get() = selectedPieces().joinToString(" ") { p -> p.third.joinToString(" ") { it.text } }

    /** The word under a point on screen (window pixels), on whichever page is there: for dragging a selection across pages. */
    fun wordAtScreen(window: Offset): Pair<Long, Int>? {
        var best: Pair<Long, Offset>? = null; var bestD = Float.MAX_VALUE; var bestS = 1f
        for ((key, f) in frames) {
            val (c, sc) = f
            if (!c.isAttached) continue
            val local = c.windowToLocal(window)
            val h = c.size.height.toFloat()
            val d = if (local.y < 0f) -local.y else if (local.y > h) local.y - h else 0f
            if (d < bestD) { bestD = d; best = key to local; bestS = sc }
        }
        val (key, local) = best ?: return null
        val ref = refs.firstOrNull { it.key == key } ?: return null
        val ws = wordCache[ref.src] ?: return null
        val c = frames[key]?.first ?: return null
        val pt = Offset(local.x / bestS, local.y.coerceIn(0f, c.size.height.toFloat()) / bestS)
        return PdfGeometry.wordAt(ws, pt, 60f)?.let { key to it }
    }

    /** Highlight, underline, strike or redact the selected words, a line at a time (the iPhone's colors). */
    fun markSelection(kind: String) {
        for ((key, _, ws) in selectedPieces()) for (line in PdfGeometry.lines(ws)) {
            val r = line.box
            val w = maxOf(line.size * 0.07f, 0.8f)
            when (kind) {
                "highlight" -> add(key, Mark.Box(r, Mark.Fill.Highlight))
                "underline" -> add(key, Mark.Line(Offset(r.left, line.baseline + 1.5f), Offset(r.right, line.baseline + 1.5f), 0xFF0A84FF.toInt(), w, "underline", r))
                "strike" -> add(key, Mark.Line(Offset(r.left, line.baseline - line.size * 0.3f), Offset(r.right, line.baseline - line.size * 0.3f), 0xFFFF3B30.toInt(), w, "strike", r))
                "redact" -> add(key, Mark.Box(r.inflate(1f), Mark.Fill.Redact))
            }
        }
        selection = null
    }

    /**
     * "Edit" words: white them out and type the new ones in the same font, size, color and place, read from the PDF
     * itself (as the iPhone does). Numbers keep their right edge, so columns of amounts stay lined up.
     */
    fun replaceSelection(text: String) {
        val (key, ws) = selectedWords() ?: return
        val old = ws.joinToString(" ") { it.text }
        val lines = PdfGeometry.lines(ws)
        for (l in lines) add(key, Mark.Box(l.box.inflate(0.5f), Mark.Fill.White))
        val t = text.trim()
        val first = lines.firstOrNull()
        val lead = ws.firstOrNull()
        if (t.isNotEmpty() && first != null && lead != null) {
            val numeric = looksNumeric(old)
            val size = first.size.coerceIn(6f, 36f)
            val top = first.baseline - size * 0.8f
            val look = TextLook.of(lead.font)
            add(key, if (numeric) Mark.Text(t, Offset(first.box.right, top), size, lead.color, rightEdge = true, look = look)
                     else Mark.Text(t, Offset(first.box.left, top), size, lead.color, look = look))
        }
        selection = null
    }

    /** Find: every place the words appear, as selections, in page order. */
    suspend fun find(q: String): List<Sel> {
        val out = mutableListOf<Sel>()
        for (r in refs) out += PdfGeometry.find(words(r), q).map { (a, b) -> Sel(r.key, a, r.key, b) }
        return out
    }

    // MARK: Pages

    fun move(i: Int, d: Int) { val j = i + d; if (j in refs.indices) { val r = refs.removeAt(i); refs.add(j, r); dirty = true } }
    fun rotate(i: Int) { refs[i] = refs[i].copy(rot = (refs[i].rot + 90) % 360); dirty = true }
    fun duplicate(i: Int) {
        val r = refs[i]
        val nr = r.copy(key = nextKey++)
        refs.add(i + 1, nr)
        // the copy carries the marks made so far, like a copied page on the iPhone
        marks.filter { it.first == r.key }.forEach { marks += nr.key to it.second }
        dirty = true
    }
    fun blank(after: Int?) { refs.add(((after ?: refs.lastIndex) + 1).coerceIn(0, refs.size), PageRef(nextKey++, -1, blank = true)); dirty = true }
    fun delete(i: Int) { if (refs.size > 1) { val r = refs.removeAt(i); marks.removeAll { it.first == r.key }; dirty = true } }

    // MARK: Forms

    /** The form's boxes on a page. Only the first copy of a page has them (a duplicated page doesn't copy fields). */
    fun widgetsFor(ref: PageRef): List<FormWidget> {
        if (ref.blank) return emptyList()
        if (refs.firstOrNull { !it.blank && it.src == ref.src }?.key != ref.key) return emptyList()
        return widgets[ref.src].orEmpty()
    }

    /** The topmost field box under a point. */
    fun widgetAt(ref: PageRef, pt: Offset): FormWidget? = widgetsFor(ref).lastOrNull { !it.readOnly && it.rect.inflate(2f).contains(pt) }

    /** A field changed on the page. */
    fun setField(name: String, value: String) {
        if (formValues[name] == value) return
        formValues[name] = value
        touched += name
        dirty = true
    }

    /** Tap on a check box or radio button: toggles it like the iPhone. */
    fun toggle(w: FormWidget) {
        when (w.kind) {
            FormWidget.Kind.Check -> setField(w.field, if (formValues[w.field] == w.on) "Off" else w.on)
            FormWidget.Kind.Radio -> setField(w.field, w.on)
            else -> {}
        }
    }

    private fun readForm(d: PDDocument, sizes: List<Pair<Int, Int>>) {
        val form = d.documentCatalog?.acroForm ?: return
        val pageOf = java.util.IdentityHashMap<COSDictionary, Int>()
        for (i in 0 until d.numberOfPages) {
            for (a in runCatching { d.getPage(i).annotations }.getOrDefault(emptyList())) if (a is PDAnnotationWidget) pageOf[a.cosObject] = i
        }
        val out = HashMap<Int, MutableList<FormWidget>>()
        for (f in form.fieldTree) {
            if (f !is PDTerminalField) continue
            val kind = when (f) {
                is PDTextField -> FormWidget.Kind.Text
                is PDCheckBox -> FormWidget.Kind.Check
                is PDRadioButton -> FormWidget.Kind.Radio
                is PDChoice -> FormWidget.Kind.Choice
                else -> continue
            }
            val name = f.fullyQualifiedName ?: continue
            formValues[name] = when (f) {
                is PDTextField -> f.value ?: ""
                is PDCheckBox -> if (f.isChecked) f.onValue else "Off"
                is PDRadioButton -> f.value ?: "Off"
                is PDChoice -> f.value.firstOrNull() ?: ""
                else -> ""
            }
            val options = if (f is PDChoice) {
                val shown = f.optionsDisplayValues; val saved = f.optionsExportValues
                saved.indices.map { i -> saved[i] to (shown.getOrNull(i) ?: saved[i]) }
            } else emptyList()
            for (w in f.widgets) {
                val i = pageOf[w.cosObject] ?: continue
                val page = d.getPage(i)
                val (pw, ph) = sizes.getOrElse(i) { 612 to 792 }
                val sp = PdfWriter.space(page, page.rotation, pw.toFloat(), ph.toFloat())
                val r = w.rectangle ?: continue
                val on = runCatching { w.appearance?.normalAppearance?.subDictionary?.keys?.firstOrNull { it.name != "Off" }?.name }.getOrNull() ?: ""
                out.getOrPut(i) { mutableListOf() } += FormWidget(name, kind, i, sp.toDisplay(r.lowerLeftX, r.lowerLeftY, r.upperRightX, r.upperRightY),
                    on, options, (f as? PDTextField)?.isMultiline == true, f.isReadOnly)
            }
        }
        widgets = out
    }

    /** The values you changed, into [d]'s form; fields stay fields (still fillable on the computer). */
    private fun applyForm(d: PDDocument) {
        if (touched.isEmpty()) return
        val form = d.documentCatalog?.acroForm ?: return
        for (name in touched) {
            val v = formValues[name] ?: continue
            when (val f = form.getField(name)) {
                is PDTextField -> runCatching { f.setValue(v) }
                is PDCheckBox -> runCatching { if (v != "Off" && v.isNotEmpty()) f.check() else f.unCheck() }
                is PDRadioButton -> runCatching { f.setValue(v) }
                is PDChoice -> runCatching { f.setValue(v) }
                else -> {}
            }
        }
    }

    // MARK: Saving

    /**
     * Writes the edited PDF and returns it. Marks become annotations that stay editable in Preview and Acrobat; a
     * redacted page is flattened (marks and all) to a picture so the hidden words are gone.
     */
    suspend fun export(name: String = source.local.name): File = withContext(Dispatchers.IO) {
        PDFBoxResourceLoader.init(ctx.applicationContext)
        val dir = File(ctx.cacheDir, "pdf/" + System.nanoTime().toString(36)).apply { mkdirs() }
        val first = File(dir, "pass1.pdf")
        val redactedAt = mutableListOf<Int>()
        PDDocument.load(working).use { d ->
            applyForm(d)
            val orig = (0 until d.numberOfPages).map { d.getPage(it) }
            // inherited page attributes stay with each page once the tree is rebuilt
            for (pg in orig) { pg.resources = pg.resources; pg.mediaBox = pg.mediaBox; pg.cropBox = pg.cropBox; pg.rotation = pg.rotation }
            // notes you erased that were in the file: gone, with their pop-ups
            for ((src, idx) in removedExisting.groupBy({ it.first }, { it.second })) {
                val pg = orig.getOrNull(src) ?: continue
                val list = pg.annotations
                val gone = idx.mapNotNull { list.getOrNull(it) }
                val pops = gone.mapNotNull { (it as? PDAnnotationMarkup)?.let { m -> runCatching { m.popup }.getOrNull() } }
                pg.annotations = list.filter { a -> gone.none { it.cosObject === a.cosObject } && pops.none { it.cosObject === a.cosObject } }
            }
            val used = HashSet<Int>()
            val out = mutableListOf<PDPage>()
            for ((i, r) in refs.withIndex()) {
                val (pw, ph) = size(r)
                val page: PDPage = when {
                    r.blank || r.src !in orig.indices -> PDPage(PDRectangle(pw.toFloat(), ph.toFloat()))
                    used.add(r.src) -> orig[r.src]
                    else -> PDPage(PdfWriter.copyPage(orig[r.src].cosObject))
                }
                val base = if (r.blank) 0 else page.rotation
                val ms = marksOn(r.key)
                if (ms.any { it is Mark.Box && it.fill == Mark.Fill.Redact }) {
                    // everything on this page goes into its drawing, then the page becomes a picture below
                    PdfWriter.flattenAnnotations(d, page)
                    PdfWriter.draw(d, page, base, pw.toFloat(), ph.toFloat(), ms)
                    redactedAt += i
                } else if (ms.isNotEmpty()) PdfWriter.annotate(d, page, base, pw.toFloat(), ph.toFloat(), ms)
                page.rotation = ((base + r.rot) % 360 + 360) % 360
                out += page
            }
            val tree = d.pages
            for (pg in orig) tree.remove(pg)
            for (pg in out) tree.add(pg)
            d.save(first)
        }
        val final = File(dir, Paths.safeName(name))
        if (redactedAt.isEmpty()) { first.renameTo(final); return@withContext final }
        // redacted pages: drawn to a picture, so the words under the black boxes are gone for good
        val shots = HashMap<Int, Triple<Bitmap, Int, Int>>()
        PdfPages(first).use { pg ->
            for (i in redactedAt) {
                val (w, h) = pg.sizes[i]
                pg.render(i, (w * 2.5f).toInt())?.let { shots[i] = Triple(it, w, h) }
            }
        }
        PDDocument.load(first).use { d ->
            val all = (0 until d.numberOfPages).map { d.getPage(it) }.toMutableList()
            for (pg in all) { pg.resources = pg.resources; pg.mediaBox = pg.mediaBox; pg.cropBox = pg.cropBox; pg.rotation = pg.rotation }
            for ((i, shot) in shots) {
                val (bmp, w, h) = shot
                val flat = PDPage(PDRectangle(w.toFloat(), h.toFloat()))
                val img = JPEGFactory.createFromImage(d, bmp, 0.9f)
                PDPageContentStream(d, flat).use { cs -> cs.drawImage(img, 0f, 0f, w.toFloat(), h.toFloat()) }
                all[i] = flat
                bmp.recycle()
            }
            val tree = d.pages
            for (i in 0 until d.numberOfPages) tree.remove(d.getPage(0))
            for (pg in all) tree.add(pg)
            d.save(final)
        }
        first.delete()
        final
    }
}

/** Writing marks into a page: as annotations (the normal way) or as plain drawing (a page about to be flattened). */
object PdfWriter {
    /**
     * The page's displayed space (x right, y up, in points, the page's own rotation applied) → PDF user space.
     * Marks are kept as displayed, so a page that was already turned in the file still gets them the right way up.
     */
    fun displayToUser(rotation: Int, llx: Float, lly: Float, urx: Float, ury: Float): FloatArray = when (((rotation % 360) + 360) % 360) {
        90 -> floatArrayOf(0f, 1f, -1f, 0f, urx, lly)
        180 -> floatArrayOf(-1f, 0f, 0f, -1f, urx, ury)
        270 -> floatArrayOf(0f, -1f, 1f, 0f, llx, ury)
        else -> floatArrayOf(1f, 0f, 0f, 1f, llx, lly)
    }

    /**
     * A page's displayed points (top-left origin, as the marks are kept) ↔ its PDF user space. [m] is
     * [displayToUser]; [sx]/[sy] scale Android's rendering to the crop box when the two disagree. Pure, so tested.
     */
    class Space(val m: FloatArray, val sx: Float, val sy: Float, val ph: Float) {
        fun toUser(x: Float, y: Float): Pair<Float, Float> {
            val X = x * sx; val Y = (ph - y) * sy
            return (m[0] * X + m[2] * Y + m[4]) to (m[1] * X + m[3] * Y + m[5])
        }
        fun pointToDisplay(ux: Float, uy: Float): Offset {
            val det = m[0] * m[3] - m[1] * m[2]
            val dx = ux - m[4]; val dy = uy - m[5]
            val X = (m[3] * dx - m[2] * dy) / det
            val Y = (-m[1] * dx + m[0] * dy) / det
            return Offset(X / sx, ph - Y / sy)
        }
        /** A user-space box → the displayed rect around it. */
        fun toDisplay(llx: Float, lly: Float, urx: Float, ury: Float): Rect {
            val ps = listOf(pointToDisplay(llx, lly), pointToDisplay(urx, ury), pointToDisplay(llx, ury), pointToDisplay(urx, lly))
            return Rect(ps.minOf { it.x }, ps.minOf { it.y }, ps.maxOf { it.x }, ps.maxOf { it.y })
        }
        /** A displayed rect → the user-space box around it (an annotation's /Rect). */
        fun rectToUser(r: Rect): FloatArray {
            val ps = listOf(toUser(r.left, r.top), toUser(r.right, r.top), toUser(r.left, r.bottom), toUser(r.right, r.bottom))
            return floatArrayOf(ps.minOf { it.first }, ps.minOf { it.second }, ps.maxOf { it.first }, ps.maxOf { it.second })
        }
        /** A displayed rect as text-markup QuadPoints: top-left, top-right, bottom-left, bottom-right as you read it. */
        fun quad(r: Rect): FloatArray {
            val (x1, y1) = toUser(r.left, r.top); val (x2, y2) = toUser(r.right, r.top)
            val (x3, y3) = toUser(r.left, r.bottom); val (x4, y4) = toUser(r.right, r.bottom)
            return floatArrayOf(x1, y1, x2, y2, x3, y3, x4, y4)
        }
        val scaled get() = sx != 1f || sy != 1f
    }

    fun space(page: PDPage, rotation: Int, pw: Float, ph: Float): Space {
        val box = page.cropBox
        val m = displayToUser(rotation, box.lowerLeftX, box.lowerLeftY, box.upperRightX, box.upperRightY)
        // the marks were made on Android's rendering of the page; scale them to the crop box if the two disagree
        val turned = rotation % 180 != 0
        val dw = if (turned) box.height else box.width
        val dh = if (turned) box.width else box.height
        val off = pw > 0 && ph > 0 && (kotlin.math.abs(dw - pw) > 0.5f || kotlin.math.abs(dh - ph) > 0.5f)
        return Space(m, if (off) dw / pw else 1f, if (off) dh / ph else 1f, ph)
    }

    /** A second copy of a page: its own annotation list and its own list of content streams, sharing the rest. */
    fun copyPage(src: COSDictionary): COSDictionary = COSDictionary(src).apply {
        removeItem(COSName.ANNOTS); removeItem(COSName.PARENT)
        (src.getDictionaryObject(COSName.CONTENTS) as? COSArray)?.let { a ->
            val own = COSArray(); for (i in 0 until a.size()) own.add(a.get(i)); setItem(COSName.CONTENTS, own)
        }
    }

    private fun rgb(c: Int) = PDColor(floatArrayOf(((c shr 16) and 255) / 255f, ((c shr 8) and 255) / 255f, (c and 255) / 255f), PDDeviceRGB.INSTANCE)

    private fun alpha(a: Float) = PDExtendedGraphicsState().apply { setStrokingAlphaConstant(a); setNonStrokingAlphaConstant(a) }

    private fun into(cs: PDPageContentStream, sp: Space) {
        cs.transform(Matrix(sp.m[0], sp.m[1], sp.m[2], sp.m[3], sp.m[4], sp.m[5]))
        if (sp.scaled) cs.transform(Matrix(sp.sx, 0f, 0f, sp.sy, 0f, 0f))
    }

    /** Marks drawn into the page itself (only for a page that's about to be flattened). */
    fun draw(d: PDDocument, page: PDPage, rotation: Int, pw: Float, ph: Float, marks: List<Mark>) {
        val sp = space(page, rotation, pw, ph)
        PDPageContentStream(d, page, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
            cs.saveGraphicsState()
            into(cs, sp)
            for (mk in marks) drawMark(d, cs, mk, ph)
            cs.restoreGraphicsState()
        }
    }

    /**
     * One mark, in displayed points (the stream is already in the page's displayed space). In an annotation's own
     * appearance ([viaCA]) the see-through of a marker or highlight comes from the annotation's /CA instead.
     */
    private fun drawMark(d: PDDocument, cs: PDPageContentStream, mk: Mark, ph: Float, viaCA: Boolean = false) {
        fun y(v: Float) = ph - v
        cs.saveGraphicsState()
        when (mk) {
            is Mark.Ink -> {
                if (mk.marker && !viaCA) cs.setGraphicsStateParameters(alpha(0.35f))
                cs.setStrokingColor(rgb(mk.color))
                cs.setLineWidth(mk.width)
                cs.setLineCapStyle(1); cs.setLineJoinStyle(1)
                val f = mk.points.first()
                cs.moveTo(f.x, y(f.y))
                if (mk.points.size == 1) cs.lineTo(f.x + 0.5f, y(f.y) - 0.5f)
                for (pt in mk.points.drop(1)) cs.lineTo(pt.x, y(pt.y))
                cs.stroke()
            }
            is Mark.Box -> {
                when (mk.fill) {
                    Mark.Fill.Highlight -> { if (!viaCA) cs.setGraphicsStateParameters(alpha(0.5f)); cs.setNonStrokingColor(rgb(0xFFFFCC00.toInt())) }
                    Mark.Fill.White -> cs.setNonStrokingColor(rgb(0xFFFFFFFF.toInt()))
                    Mark.Fill.Redact -> cs.setNonStrokingColor(rgb(0xFF000000.toInt()))
                }
                val r = mk.rect
                cs.addRect(r.left, y(r.bottom), r.width, r.height)
                cs.fill()
            }
            is Mark.Line -> {
                cs.setStrokingColor(rgb(mk.color)); cs.setLineWidth(mk.width)
                cs.moveTo(mk.from.x, y(mk.from.y)); cs.lineTo(mk.to.x, y(mk.to.y)); cs.stroke()
            }
            is Mark.Text -> text(d, cs, mk, ph)
            is Mark.Picture -> {
                val img = if (mk.bitmap.hasAlpha()) LosslessFactory.createFromImage(d, mk.bitmap) else JPEGFactory.createFromImage(d, mk.bitmap, 0.92f)
                val r = mk.rect
                cs.drawImage(img, r.left, y(r.bottom), r.width, r.height)
            }
        }
        cs.restoreGraphicsState()
    }

    /**
     * Typed words as real text: each line in pieces, each piece in a font that has its letters (Latin, Cyrillic,
     * Greek, Chinese, Japanese, Korean, Arabic and Hebrew shaped right to left, emoji). Only letters no bundled face
     * has go in as a crisp picture. Returns the first font's name (for the annotation's DA).
     */
    private fun text(d: PDDocument, cs: PDPageContentStream, mk: Mark.Text, ph: Float): String? {
        val lines = mk.lines.map { PdfFonts.runs(d, mk.look, it) }
        if (lines.any { it == null }) {
            val bmp = PdfGeometry.textBitmap(mk.lines, mk.size, mk.color, scale = 4f, face = PdfFonts.typeface(mk.look))
            val r = mk.bounds
            cs.drawImage(LosslessFactory.createFromImage(d, bmp), r.left, ph - r.bottom, r.width, r.height)
            bmp.recycle()
            return null
        }
        cs.setNonStrokingColor(rgb(mk.color))
        var first: String? = null
        for ((i, runs) in lines.withIndex()) {
            val pieces = runs ?: continue
            if (pieces.isEmpty()) continue
            val w = pieces.sumOf { (t, f) -> (f.getStringWidth(t) / 1000f * mk.size).toDouble() }.toFloat()
            val x = if (mk.rightEdge) mk.at.x - w else mk.at.x
            val baseline = mk.at.y + mk.size * 0.85f + i * mk.size * 1.2f
            cs.beginText()
            cs.newLineAtOffset(x, ph - baseline)
            for ((t, f) in pieces) {
                if (first == null) first = f.name
                cs.setFont(f, mk.size)
                cs.showText(t)
            }
            cs.endText()
        }
        return first ?: "Helv"
    }

    /** An appearance for an annotation over [rect]: drawn in the page's displayed space, like the page itself. */
    private fun appearance(d: PDDocument, rect: PDRectangle, sp: Space, body: (PDPageContentStream) -> Unit): PDAppearanceDictionary {
        val ap = PDAppearanceStream(d)
        ap.setBBox(rect)
        ap.setResources(PDResources())
        PDPageContentStream(d, ap).use { cs -> into(cs, sp); body(cs) }
        return PDAppearanceDictionary().apply { setNormalAppearance(ap) }
    }

    private fun rect(a: FloatArray) = PDRectangle(a[0], a[1], a[2] - a[0], a[3] - a[1])

    private fun border(w: Float) = PDBorderStyleDictionary().apply { width = w }

    /**
     * Marks as real annotations on the page, like PDFKit writes them on the iPhone: Ink, Highlight / Underline /
     * StrikeOut (with QuadPoints), FreeText, a white Square for covered words, and Stamps for pictures and signatures.
     * Each carries its own appearance, so every viewer shows it the same, and stays a separate object you can edit.
     */
    fun annotate(d: PDDocument, page: PDPage, rotation: Int, pw: Float, ph: Float, marks: List<Mark>) {
        val sp = space(page, rotation, pw, ph)
        val list = page.annotations
        val now = Calendar.getInstance()
        for (mk in marks) {
            val a: PDAnnotation = when (mk) {
                is Mark.Ink -> PDAnnotationMarkup().apply {
                    cosObject.setName(COSName.SUBTYPE, "Ink")
                    setInkList(arrayOf(FloatArray(mk.points.size * 2).also { arr ->
                        mk.points.forEachIndexed { i, o -> val (x, y) = sp.toUser(o.x, o.y); arr[i * 2] = x; arr[i * 2 + 1] = y }
                    }))
                    borderStyle = border(mk.width * sp.sx)
                    if (mk.marker) constantOpacity = 0.35f
                    color = rgb(mk.color)
                }
                is Mark.Box -> when (mk.fill) {
                    Mark.Fill.Highlight -> PDAnnotationTextMarkup(PDAnnotationTextMarkup.SUB_TYPE_HIGHLIGHT).apply {
                        quadPoints = sp.quad(mk.rect); color = rgb(0xFFFFCC00.toInt()); constantOpacity = 0.5f
                    }
                    else -> PDAnnotationSquareCircle(PDAnnotationSquareCircle.SUB_TYPE_SQUARE).apply {
                        val c = rgb(if (mk.fill == Mark.Fill.White) 0xFFFFFFFF.toInt() else 0xFF000000.toInt())
                        color = c; interiorColor = c; borderStyle = border(0f)
                        if (mk.fill == Mark.Fill.Redact) annotationName = "triage-redact"
                    }
                }
                is Mark.Line -> PDAnnotationTextMarkup(if (mk.kind == "strike") PDAnnotationTextMarkup.SUB_TYPE_STRIKEOUT else PDAnnotationTextMarkup.SUB_TYPE_UNDERLINE).apply {
                    quadPoints = sp.quad(mk.box ?: mk.bounds); color = rgb(mk.color)
                }
                is Mark.Text -> PDAnnotationMarkup().apply {
                    cosObject.setName(COSName.SUBTYPE, "FreeText")
                    contents = mk.text
                    q = if (mk.rightEdge) 2 else 0
                    borderStyle = border(0f)
                }
                is Mark.Picture -> PDAnnotationRubberStamp().apply { contents = "Picture" }
            }
            val pad = when (mk) { is Mark.Ink -> mk.width; is Mark.Text -> 2f; else -> 0.5f }
            val r = rect(sp.rectToUser(mk.bounds.inflate(pad)))
            a.rectangle = r
            a.isPrinted = true
            a.page = page
            a.setModifiedDate(now)
            if (a is PDAnnotationMarkup) { a.creationDate = now; a.titlePopup = "Triage" }
            var fontName: String? = null
            a.appearance = appearance(d, r, sp) { cs ->
                if (mk is Mark.Text) fontName = text(d, cs, mk, ph) else drawMark(d, cs, mk, ph, viaCA = true)
            }
            if (mk is Mark.Text && a is PDAnnotationMarkup) {
                // how a viewer types it again if you edit the words: the face, size and color
                val res = a.normalAppearanceStream?.resources?.fontNames?.firstOrNull()?.name ?: "Helv"
                val c = rgb(mk.color).components
                a.defaultAppearance = "/$res ${mk.size} Tf ${c[0]} ${c[1]} ${c[2]} rg"
                if (fontName == null) a.contents = mk.text
            }
            list.add(a)
        }
        page.annotations = list
    }

    /**
     * Draws every annotation's appearance into the page itself (a page about to be flattened by a redaction keeps
     * its notes and form values in the picture, as on the iPhone).
     */
    fun flattenAnnotations(d: PDDocument, page: PDPage, skip: (PDAnnotation) -> Boolean = { false }) {
        val annots = runCatching { page.annotations }.getOrNull().orEmpty()
        if (annots.isEmpty()) return
        PDPageContentStream(d, page, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
            for (a in annots) {
                if (a.isHidden || a.isNoView || skip(a)) continue
                val ap = runCatching { a.normalAppearanceStream }.getOrNull() ?: continue
                val r = a.rectangle ?: continue
                val bb = ap.bBox ?: continue
                val fm = ap.matrix
                // the appearance's box after its own matrix, fitted to the annotation's rect (PDF 12.5.5)
                val xs = floatArrayOf(bb.lowerLeftX, bb.upperRightX, bb.lowerLeftX, bb.upperRightX)
                val ys = floatArrayOf(bb.lowerLeftY, bb.lowerLeftY, bb.upperRightY, bb.upperRightY)
                val tx = xs.indices.map { fm.scaleX * xs[it] + fm.shearX * ys[it] + fm.translateX }
                val ty = xs.indices.map { fm.shearY * xs[it] + fm.scaleY * ys[it] + fm.translateY }
                val w = tx.max() - tx.min(); val h = ty.max() - ty.min()
                if (w <= 0f || h <= 0f) continue
                val kx = r.width / w; val ky = r.height / h
                cs.saveGraphicsState()
                cs.transform(Matrix(kx, 0f, 0f, ky, r.lowerLeftX - tx.min() * kx, r.lowerLeftY - ty.min() * ky))
                cs.drawForm(ap)
                cs.restoreGraphicsState()
            }
        }
    }
}

/** Words on a page, in reading order, from PDFBox's text positions (page rotation applied, crop box origin). */
class WordStripper private constructor() : PDFTextStripper() {
    val words = mutableListOf<Word>()
    /** The fill color each letter was drawn in (the text stripper doesn't keep colors on its own). */
    private val colors = java.util.IdentityHashMap<TextPosition, Int>()

    init {
        sortByPosition = true
        // follow color changes too, so changed words come out in the color they had (like the iPhone)
        addOperator(SetNonStrokingColorSpace()); addOperator(SetNonStrokingColor()); addOperator(SetNonStrokingColorN())
        addOperator(SetNonStrokingDeviceRGBColor()); addOperator(SetNonStrokingDeviceGrayColor()); addOperator(SetNonStrokingDeviceCMYKColor())
    }

    override fun processTextPosition(text: TextPosition?) {
        if (text != null) runCatching { colors[text] = graphicsState.nonStrokingColor.toRGB() or 0xFF000000.toInt() }
        super.processTextPosition(text)
    }

    override fun writeString(text: String?, textPositions: MutableList<TextPosition>?) {
        val ps = textPositions ?: return
        var cur = mutableListOf<TextPosition>()
        fun flush() {
            if (cur.isEmpty()) return
            val t = cur.joinToString("") { it.unicode ?: "" }.trim()
            if (t.isNotEmpty()) {
                val size = cur.maxOf { maxOf(it.fontSizeInPt, it.heightDir, 1f) }
                val left = cur.minOf { it.x }; val right = cur.maxOf { it.x + it.width }
                val base = cur.maxOf { it.y }
                val lead = cur.first()
                words += Word(t, Rect(left, base - size * 0.85f, right, base + size * 0.22f), size, base,
                    runCatching { lead.font?.name }.getOrNull(), colors[lead] ?: 0xFF000000.toInt())
            }
            cur = mutableListOf()
        }
        for (tp in ps) { if ((tp.unicode ?: "").isBlank()) flush() else cur += tp }
        flush()
    }

    companion object {
        fun read(d: PDDocument, index: Int): List<Word> {
            val s = WordStripper()
            s.startPage = index + 1
            s.endPage = index + 1
            s.getText(d)
            return s.words
        }
    }
}

/** Geometry for selections and find (pure, so it's unit tested). */
object PdfGeometry {
    data class Line(val box: Rect, val baseline: Float, val size: Float)

    /** Words that share a baseline become one line box. */
    fun lines(ws: List<Word>): List<Line> {
        val out = mutableListOf<MutableList<Word>>()
        for (w in ws) {
            val last = out.lastOrNull()
            if (last != null && kotlin.math.abs(last.last().baseline - w.baseline) < maxOf(w.size, last.last().size) * 0.4f) last += w else out += mutableListOf(w)
        }
        return out.map { l ->
            Line(Rect(l.minOf { it.box.left }, l.minOf { it.box.top }, l.maxOf { it.box.right }, l.maxOf { it.box.bottom }),
                l.maxOf { it.baseline }, l.maxOf { it.size })
        }
    }

    /** The word under (or nearest to) a point. */
    fun wordAt(ws: List<Word>, pt: Offset, slop: Float = 12f): Int? {
        var best: Int? = null; var bestD = Float.MAX_VALUE
        for ((i, w) in ws.withIndex()) {
            if (w.box.contains(pt)) return i
            val dx = maxOf(w.box.left - pt.x, 0f, pt.x - w.box.right)
            val dy = maxOf(w.box.top - pt.y, 0f, pt.y - w.box.bottom)
            val dd = dx * dx + dy * dy
            if (dd < bestD) { bestD = dd; best = i }
        }
        return if (bestD <= slop * slop) best else null
    }

    /**
     * Which selection handle is under a point: 0 the start (left edge of the first word), 1 the end (right edge of
     * the last word), or null. [tol] is how far off a finger may land, in points.
     */
    fun handleAt(ws: List<Word>, lo: Int, hi: Int, pt: Offset, tol: Float): Int? {
        if (lo !in ws.indices || hi !in ws.indices) return null
        val a = ws[minOf(lo, hi)].box; val b = ws[maxOf(lo, hi)].box
        fun near(x: Float, top: Float, bottom: Float) = kotlin.math.abs(pt.x - x) <= tol && pt.y >= top - tol && pt.y <= bottom + tol
        val dStart = kotlin.math.abs(pt.x - a.left); val dEnd = kotlin.math.abs(pt.x - b.right)
        val s = near(a.left, a.top, a.bottom); val e = near(b.right, b.top, b.bottom)
        return when { s && e -> if (dStart <= dEnd) 0 else 1; s -> 0; e -> 1; else -> null }
    }

    /** Reading order: is (page [pa], word [a]) at or before (page [pb], word [b])? */
    fun before(pa: Int, a: Int, pb: Int, b: Int) = pa < pb || (pa == pb && a <= b)

    /** Where [q] appears in the words (case ignored, across word gaps): word index ranges, inclusive. */
    fun find(ws: List<Word>, q: String): List<Pair<Int, Int>> {
        val needle = q.trim().lowercase().replace(Regex("\\s+"), " ")
        if (needle.isEmpty() || ws.isEmpty()) return emptyList()
        val starts = IntArray(ws.size)
        val sb = StringBuilder()
        for ((i, w) in ws.withIndex()) { if (i > 0) sb.append(' '); starts[i] = sb.length; sb.append(w.text.lowercase()) }
        val hay = sb.toString()
        val out = mutableListOf<Pair<Int, Int>>()
        var from = 0
        while (true) {
            val at = hay.indexOf(needle, from)
            if (at < 0) break
            val end = at + needle.length - 1
            val a = starts.indexOfLast { it <= at }
            val b = starts.indexOfLast { it <= end }
            out += a to b
            from = at + 1
        }
        return out
    }

    /** Lines of text as a transparent picture ([scale] pixels per point). */
    fun textBitmap(lines: List<String>, size: Float, color: Int, scale: Float, face: Typeface = Typeface.SANS_SERIF): Bitmap {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = face; textSize = size * scale; this.color = color }
        val w = maxOf(1, (lines.maxOf { p.measureText(it) } + 2).toInt())
        val h = maxOf(1, (lines.size * size * 1.2f * scale).toInt())
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        for ((i, l) in lines.withIndex()) c.drawText(l, 0f, (size * 0.85f + i * size * 1.2f) * scale, p)
        return bmp
    }
}
