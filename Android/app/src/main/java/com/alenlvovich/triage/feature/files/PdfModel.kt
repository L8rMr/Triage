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
import com.tom_roush.pdfbox.cos.COSName
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.font.PDType1Font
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
// Every mark is kept in the page's own points (as displayed, top-left origin) and is written into the page as real
// PDF drawing when saved: ink stays vector, text stays text, the original words stay selectable. Redacted pages are
// flattened to a picture so the hidden words are gone for good (as on the iPhone).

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
    /** Underline or strike-through. */
    class Line(val from: Offset, val to: Offset, val color: Int, val width: Float) : Mark() {
        override val bounds get() = Rect(minOf(from.x, to.x), minOf(from.y, to.y) - width - 2, maxOf(from.x, to.x), maxOf(from.y, to.y) + width + 2)
    }
    /** Typed words: [at] is the top-left of the first line; [rightEdge] keeps amounts lined up on their right edge. */
    class Text(val text: String, val at: Offset, val size: Float, val color: Int, val rightEdge: Boolean = false) : Mark() {
        val lines get() = text.split('\n')
        val width: Float get() = lines.maxOf { measure(it, size) }
        val height: Float get() = lines.size * size * 1.2f
        override val bounds get() = if (rightEdge) Rect(at.x - width, at.y, at.x, at.y + height) else Rect(at.x, at.y, at.x + width, at.y + height)
    }
    /** A picture or a signature. */
    class Picture(val bitmap: Bitmap, val rect: Rect) : Mark() { override val bounds get() = rect }

    companion object {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.SANS_SERIF }
        /** Helvetica-ish width of a line, in points. */
        fun measure(s: String, size: Float): Float = synchronized(paint) { paint.textSize = size; paint.measureText(s) }
    }
}

/** One page of the document as it will be saved: which original page (or a blank one), and the turn you gave it. */
data class PageRef(val key: Long, val src: Int, val rot: Int = 0, val blank: Boolean = false)

/** A word on a page, in the page's displayed points. */
data class Word(val text: String, val box: Rect, val size: Float, val baseline: Float)

/** A form field the phone can fill. */
data class FormField(val name: String, val label: String, val value: String, val checkbox: Boolean)

enum class PdfMode { View, Draw, Place, Erase, Box }
enum class InkKind { Pen, Marker, Eraser }

sealed class Placeable {
    class Words(val text: String, val color: Int) : Placeable()
    class Image(val bitmap: Bitmap, val width: Float) : Placeable()
}

@Stable
class PdfEditorModel(private val ctx: Context, val source: PdfSource) {
    /** The file the pages are drawn from (a new one after filling in the form). */
    var working: File = source.local; private set
    var pages: PdfPages? by mutableStateOf(null); private set
    /** Bumps when the pages need redrawing (the form was filled). */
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
    var selection by mutableStateOf<Triple<Long, Int, Int>?>(null)
    var failed by mutableStateOf<String?>(null)

    private var doc: PDDocument? = null
    private val lock = Mutex()
    private val wordCache = HashMap<Int, List<Word>>()
    private var nextKey = 1L

    val canUndo get() = marks.isNotEmpty()

    suspend fun open() { withContext(Dispatchers.IO) { openNow() } }

    private fun openNow() {
        try {
            PDFBoxResourceLoader.init(ctx.applicationContext)
            val pg = PdfPages(working)
            pages = pg
            refs.clear()
            for (i in 0 until pg.count) refs += PageRef(nextKey++, i)
            doc = runCatching { PDDocument.load(working) }.getOrNull()
        } catch (e: Exception) {
            failed = "This PDF can't be opened here: ${e.message ?: "it may be locked with a password"}"
        }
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

    /** The eraser: the topmost mark under the finger. */
    fun eraseAt(key: Long, pt: Offset) {
        val hit = marks.lastOrNull { it.first == key && it.second.bounds.inflate(6f).contains(pt) } ?: return
        marks.remove(hit); dirty = true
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
            is Placeable.Words -> {
                val size = 14f
                val h = what.text.split('\n').size * size * 1.2f
                add(key, Mark.Text(what.text, Offset(pt.x, pt.y - h - 2), size, what.color))
            }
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

    fun selectedWords(): Pair<Long, List<Word>>? {
        val (key, a, b) = selection ?: return null
        val ref = refs.firstOrNull { it.key == key } ?: return null
        val ws = wordCache[ref.src] ?: return null
        val lo = minOf(a, b).coerceAtLeast(0); val hi = maxOf(a, b).coerceAtMost(ws.lastIndex)
        if (lo > hi) return null
        return key to ws.subList(lo, hi + 1)
    }

    val selectedText: String get() = selectedWords()?.second?.joinToString(" ") { it.text } ?: ""

    /** Highlight, underline, strike or redact the selected words, a line at a time. */
    fun markSelection(kind: String) {
        val (key, ws) = selectedWords() ?: return
        for (line in PdfGeometry.lines(ws)) {
            val r = line.box
            when (kind) {
                "highlight" -> add(key, Mark.Box(r, Mark.Fill.Highlight))
                "underline" -> add(key, Mark.Line(Offset(r.left, line.baseline + 1.5f), Offset(r.right, line.baseline + 1.5f), 0xFF0A84FF.toInt(), maxOf(line.size * 0.07f, 0.8f)))
                "strike" -> add(key, Mark.Line(Offset(r.left, line.baseline - line.size * 0.3f), Offset(r.right, line.baseline - line.size * 0.3f), 0xFFFF3B30.toInt(), maxOf(line.size * 0.07f, 0.8f)))
                "redact" -> add(key, Mark.Box(r.inflate(1f), Mark.Fill.Redact))
            }
        }
        selection = null
    }

    /** "Edit" words: white them out and type the new ones in the same size and place. Numbers keep their right edge. */
    fun replaceSelection(text: String) {
        val (key, ws) = selectedWords() ?: return
        val old = ws.joinToString(" ") { it.text }
        val lines = PdfGeometry.lines(ws)
        for (l in lines) add(key, Mark.Box(l.box.inflate(0.5f), Mark.Fill.White))
        val t = text.trim()
        val first = lines.firstOrNull()
        if (t.isNotEmpty() && first != null) {
            val numeric = looksNumeric(old)
            val size = first.size
            val top = first.baseline - size * 0.8f
            add(key, if (numeric) Mark.Text(t, Offset(first.box.right, top), size, 0xFF000000.toInt(), rightEdge = true)
                     else Mark.Text(t, Offset(first.box.left, top), size, 0xFF000000.toInt()))
        }
        selection = null
    }

    /** Find: every place the words appear, as selections, in page order. */
    suspend fun find(q: String): List<Triple<Long, Int, Int>> {
        val out = mutableListOf<Triple<Long, Int, Int>>()
        for (r in refs) out += PdfGeometry.find(words(r), q).map { (a, b) -> Triple(r.key, a, b) }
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

    suspend fun formFields(): List<FormField> = lock.withLock {
        withContext(Dispatchers.IO) {
            val form = doc?.documentCatalog?.acroForm ?: return@withContext emptyList()
            form.fieldTree.mapNotNull { f ->
                when (f) {
                    is PDTextField -> FormField(f.fullyQualifiedName, f.alternateFieldName ?: f.partialName ?: f.fullyQualifiedName, f.value ?: "", false)
                    is PDCheckBox -> FormField(f.fullyQualifiedName, f.alternateFieldName ?: f.partialName ?: f.fullyQualifiedName, if (f.isChecked) "on" else "", true)
                    else -> null
                }
            }
        }
    }

    /** Fill the form, then redraw the pages from the filled copy. */
    suspend fun fill(values: Map<String, String>) {
        val d = doc ?: return
        val out = lock.withLock {
            withContext(Dispatchers.IO) {
                val form = d.documentCatalog?.acroForm ?: return@withContext null
                form.needAppearances = false
                for ((name, v) in values) {
                    when (val f = form.getField(name)) {
                        is PDTextField -> runCatching { f.value = v }
                        is PDCheckBox -> runCatching { if (v.isNotEmpty()) f.check() else f.unCheck() }
                    }
                }
                val f = File(ctx.cacheDir, "pdf/" + System.nanoTime().toString(36) + "/" + working.name).apply { parentFile?.mkdirs() }
                d.save(f)
                f
            }
        } ?: return
        val old = pages
        pages = withContext(Dispatchers.IO) { PdfPages(out) }
        old?.close()
        working = out
        version++
        dirty = true
    }

    // MARK: Saving

    /** Writes the edited PDF and returns it. Redacted pages become pictures; everything else stays real PDF. */
    suspend fun export(name: String = source.local.name): File = withContext(Dispatchers.IO) {
        PDFBoxResourceLoader.init(ctx.applicationContext)
        val dir = File(ctx.cacheDir, "pdf/" + System.nanoTime().toString(36)).apply { mkdirs() }
        val first = File(dir, "pass1.pdf")
        val redactedAt = mutableListOf<Int>()
        PDDocument.load(working).use { d ->
            val orig = (0 until d.numberOfPages).map { d.getPage(it) }
            // inherited page attributes stay with each page once the tree is rebuilt
            for (pg in orig) { pg.resources = pg.resources; pg.mediaBox = pg.mediaBox; pg.cropBox = pg.cropBox; pg.rotation = pg.rotation }
            val used = HashSet<Int>()
            val out = mutableListOf<PDPage>()
            for ((i, r) in refs.withIndex()) {
                val (pw, ph) = size(r)
                val page: PDPage = when {
                    r.blank || r.src !in orig.indices -> PDPage(PDRectangle(pw.toFloat(), ph.toFloat()))
                    used.add(r.src) -> orig[r.src]
                    else -> PDPage(COSDictionary(orig[r.src].cosObject).apply { removeItem(COSName.ANNOTS); removeItem(COSName.PARENT) })
                }
                val base = if (r.blank) 0 else page.rotation
                val ms = marksOn(r.key)
                if (ms.isNotEmpty()) PdfWriter.draw(d, page, base, pw.toFloat(), ph.toFloat(), ms)
                page.rotation = ((base + r.rot) % 360 + 360) % 360
                if (ms.any { it is Mark.Box && it.fill == Mark.Fill.Redact }) redactedAt += i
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

/** Writing marks into a page's content as plain PDF drawing. */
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

    private fun rgb(c: Int) = PDColor(floatArrayOf(((c shr 16) and 255) / 255f, ((c shr 8) and 255) / 255f, (c and 255) / 255f), PDDeviceRGB.INSTANCE)

    private fun alpha(a: Float) = PDExtendedGraphicsState().apply { setStrokingAlphaConstant(a); setNonStrokingAlphaConstant(a) }

    fun draw(d: PDDocument, page: PDPage, rotation: Int, pw: Float, ph: Float, marks: List<Mark>) {
        val box = page.cropBox
        val m = displayToUser(rotation, box.lowerLeftX, box.lowerLeftY, box.upperRightX, box.upperRightY)
        // the marks were made on Android's rendering of the page; scale them to the crop box if the two disagree
        val turned = rotation % 180 != 0
        val dw = if (turned) box.height else box.width
        val dh = if (turned) box.width else box.height
        PDPageContentStream(d, page, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
            cs.saveGraphicsState()
            cs.transform(Matrix(m[0], m[1], m[2], m[3], m[4], m[5]))
            if (pw > 0 && ph > 0 && (kotlin.math.abs(dw - pw) > 0.5f || kotlin.math.abs(dh - ph) > 0.5f)) cs.transform(Matrix(dw / pw, 0f, 0f, dh / ph, 0f, 0f))
            fun y(v: Float) = ph - v
            for (mk in marks) {
                cs.saveGraphicsState()
                when (mk) {
                    is Mark.Ink -> {
                        if (mk.marker) cs.setGraphicsStateParameters(alpha(0.35f))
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
                            Mark.Fill.Highlight -> { cs.setGraphicsStateParameters(alpha(0.5f)); cs.setNonStrokingColor(rgb(0xFFFFCC00.toInt())) }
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
            cs.restoreGraphicsState()
        }
    }

    /** Typed words as real text in Helvetica; letters Helvetica can't write (Cyrillic, say) go in as a crisp picture. */
    private fun text(d: PDDocument, cs: PDPageContentStream, mk: Mark.Text, ph: Float) {
        val font = PDType1Font.HELVETICA
        val fits = runCatching { font.encode(mk.text.replace("\n", "")); true }.getOrDefault(false)
        if (!fits) {
            val bmp = PdfGeometry.textBitmap(mk.lines, mk.size, mk.color, scale = 4f)
            val r = mk.bounds
            cs.drawImage(LosslessFactory.createFromImage(d, bmp), r.left, ph - r.bottom, r.width, r.height)
            bmp.recycle()
            return
        }
        cs.setNonStrokingColor(rgb(mk.color))
        for ((i, line) in mk.lines.withIndex()) {
            val w = font.getStringWidth(line) / 1000f * mk.size
            val x = if (mk.rightEdge) mk.at.x - w else mk.at.x
            val baseline = mk.at.y + mk.size * 0.85f + i * mk.size * 1.2f
            cs.beginText()
            cs.setFont(font, mk.size)
            cs.newLineAtOffset(x, ph - baseline)
            cs.showText(line)
            cs.endText()
        }
    }
}

/** Words on a page, in reading order, from PDFBox's text positions (page rotation applied, crop box origin). */
class WordStripper private constructor() : PDFTextStripper() {
    val words = mutableListOf<Word>()

    init { sortByPosition = true }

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
                words += Word(t, Rect(left, base - size * 0.85f, right, base + size * 0.22f), size, base)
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
    fun textBitmap(lines: List<String>, size: Float, color: Int, scale: Float): Bitmap {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.SANS_SERIF; textSize = size * scale; this.color = color }
        val w = maxOf(1, (lines.maxOf { p.measureText(it) } + 2).toInt())
        val h = maxOf(1, (lines.size * size * 1.2f * scale).toInt())
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        for ((i, l) in lines.withIndex()) c.drawText(l, 0f, (size * 0.85f + i * size * 1.2f) * scale, p)
        return bmp
    }
}
