package com.alenlvovich.triage.feature.files

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.SpaceTarget
import java.time.LocalDate
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FileFilterTest {
    @Test fun words() {
        assertEquals("", FileFilter().asked("  ")); assertEquals("plan", FileFilter().asked(" plan "))
        assertEquals("largest video over 100 mb this week beach in downloads", FileFilter("video", "this week", "over 100 mb", "largest").asked("beach in downloads"))
        val f = FileFilter(kind = "pdf", size = "over 1 gb"); assertEquals(listOf("PDFs", "Over 1 GB"), f.picked(false).map { it.first }); assertEquals(FileFilter(size = "over 1 gb"), f.picked(false)[0].second)
        assertEquals(f, FileFilter.of(f.route())); assertEquals(FileFilter(), FileFilter.of("")); assertEquals(FileFilter(), FileFilter.of(null))
        assertTrue(FileFilter.ownOrder("largest video")); assertFalse(FileFilter.ownOrder("video"))
    }
}

class PathsTest {
    @Test fun names() {
        assertEquals("a.txt", Paths.name("/Users/me/a.txt"))
        assertEquals("me", Paths.name("/Users/me/"))
        assertEquals("/", Paths.name("/"))
        assertEquals("x.txt", Paths.name("C:\\Users\\me\\x.txt"))
        assertEquals("plain", Paths.name("plain"))
        assertEquals("", Paths.name(""))
    }

    @Test fun parents() {
        assertEquals("/Users/me", Paths.parent("/Users/me/a.txt"))
        assertEquals("/Users/me", Paths.parent("/Users/me/Downloads/"))
        assertEquals("/", Paths.parent("/Users"))
        assertEquals("/", Paths.parent("/"))
        assertEquals("", Paths.parent("a"))
        assertEquals("C:\\Users\\me", Paths.parent("C:\\Users\\me\\x.txt"))
        assertEquals("C:\\", Paths.parent("C:\\Users"))
    }

    @Test fun extensionsAndBases() {
        assertEquals("pdf", Paths.ext("Report.PDF"))
        assertEquals("gz", Paths.ext("archive.tar.gz"))
        assertEquals("", Paths.ext(".bashrc"))
        assertEquals("", Paths.ext("Folder"))
        assertEquals("", Paths.ext("trailing."))
        assertEquals("Report", Paths.base("Report.pdf"))
        assertEquals("archive.tar", Paths.base("/x/archive.tar.gz"))
        assertEquals(".bashrc", Paths.base(".bashrc"))
    }

    @Test fun tildeAndJoin() {
        assertEquals("~/Downloads", Paths.tilde("/Users/me/Downloads", "/Users/me"))
        assertEquals("/Volumes/Disk", Paths.tilde("/Volumes/Disk", "/Users/me"))
        assertEquals("/a", Paths.tilde("/a", null))
        assertEquals("/Users/me/Downloads", Paths.join("/Users/me", "Downloads"))
        assertEquals("/Downloads", Paths.join("/", "Downloads"))
        assertEquals("~/Downloads", Paths.join("~", "Downloads"))
        assertEquals("C:\\Users\\me\\Downloads", Paths.join("C:\\Users\\me", "Downloads"))
    }

    @Test fun rootsAndSafeNames() {
        assertTrue(Paths.isRoot("/"))
        assertTrue(Paths.isRoot("C:\\"))
        assertTrue(Paths.isRoot("D:"))
        assertFalse(Paths.isRoot("/Users"))
        assertEquals("a_b_c.txt", Paths.safeName("a/b\\c.txt"))
        assertEquals("file", Paths.safeName("  "))
        assertEquals("what_.pdf", Paths.safeName("what?.pdf"))
    }
}

class SortTest {
    private fun f(name: String, dir: Boolean = false, size: Double? = null, modified: Double? = null) =
        FileEntry(name, "/x/$name", dir = dir, size = size, modified = modified)

    @Test fun naturalOrderCountsLikeFinder() {
        val names = listOf("file10", "File2", "file1", "a", "B").sortedWith(naturalOrder)
        assertEquals(listOf("a", "B", "file1", "File2", "file10"), names)
    }

    @Test fun byNameFoldersFirst() {
        val l = listOf(f("b.txt"), f("Zeta", dir = true), f("a.txt"), f("Alpha", dir = true))
        assertEquals(listOf("Alpha", "Zeta", "a.txt", "b.txt"), sortEntries(l, FileSort.Name).map { it.name })
    }

    @Test fun byDateSizeKind() {
        val l = listOf(f("old.pdf", size = 5.0, modified = 1.0), f("new.mov", size = 50.0, modified = 9.0), f("mid.pdf", size = null, modified = 5.0), f("Dir", dir = true))
        assertEquals(listOf("new.mov", "mid.pdf", "old.pdf", "Dir"), sortEntries(l, FileSort.Date).map { it.name })
        assertEquals(listOf("new.mov", "old.pdf", "mid.pdf", "Dir"), sortEntries(l, FileSort.Size).map { it.name })
        assertEquals(listOf("Dir", "new.mov", "mid.pdf", "old.pdf"), sortEntries(l, FileSort.Kind).map { it.name })
    }

    @Test fun sortKeys() {
        assertEquals(FileSort.Date, FileSort.of("date"))
        assertEquals(FileSort.Name, FileSort.of(null))
        assertEquals(FileSort.Name, FileSort.of("nonsense"))
    }
}

class WordsTest {
    private val a = FileEntry("Report.pdf", "/x/Report.pdf", size = 2_100_000.0)
    private val b = FileEntry("clip.mov", "/x/clip.mov", size = 10_000_000.0)

    @Test fun sizes() {
        assertEquals("999 bytes", Fmt.bytes(999.0))
        assertEquals("1 KB", Fmt.bytes(1000.0))
        assertEquals("1.5 MB", Fmt.bytes(1_500_000.0))
        assertEquals("123 MB", Fmt.bytes(123_456_789.0))
        assertEquals("12.3 GB", Fmt.bytes(12_345_678_901.0))
    }

    @Test fun trashTitles() {
        assertEquals("Move Report.pdf (2.1 MB) to the Trash?", FileWords.trashTitle(listOf(a), "Trash"))
        assertEquals("Move 2 items (12.1 MB) to the Recycle Bin?", FileWords.trashTitle(listOf(a, b), "Recycle Bin"))
    }

    @Test fun sentences() {
        assertEquals("Moved 1 item to Documents", FileWords.movedOrCopied("move", 1, "/Users/me/Documents"))
        assertEquals("Copied 3 items to Desktop", FileWords.movedOrCopied("copy", 3, "/Users/me/Desktop"))
        assertEquals("Sent 1 file to Studio", FileWords.sent(1, "Studio"))
        assertEquals("Sent 2 files to Studio", FileWords.sent(2, "Studio"))
        assertEquals("Getting a.pdf…", FileWords.getting(0, 1, "a.pdf"))
        assertEquals("Getting 2 of 3: b.pdf", FileWords.getting(1, 3, "b.pdf"))
        assertEquals("Select", FileWords.selection(0, 0.0))
        assertEquals("2 · 12.1 MB", FileWords.selection(2, 12_100_000.0))
        assertEquals("Android 2026-12-06 3.png", FileWords.photoName(LocalDate.of(2026, 12, 6), 3, "png"))
        assertEquals("Android 2026-12-06 1.jpg", FileWords.photoName(LocalDate.of(2026, 12, 6), 1, ""))
    }

    @Test fun thumbsAndPdfs() {
        assertTrue(FileWords.wantsThumb(a))
        assertTrue(FileWords.wantsThumb(b))
        assertFalse(FileWords.wantsThumb(FileEntry("notes.txt", "/x/notes.txt")))
        assertFalse(FileWords.wantsThumb(FileEntry("Pics.png", "/x/Pics.png", dir = true)))
        assertTrue(FileWords.isPdf(a))
        assertFalse(FileWords.isPdf(b))
    }

    @Test fun clipsRecentAndAmounts() {
        assertEquals("Safari · now", clipLine("Safari", "now"))
        assertEquals("now", clipLine(null, "now"))
        assertEquals("Notes", clipLine("Notes", ""))
        assertEquals(listOf("c", "a", "b"), pushRecent(listOf("a", "b", "c"), "c"))
        assertEquals(6, pushRecent(listOf("1", "2", "3", "4", "5", "6"), "7").size)
        assertTrue(looksNumeric("$1,234.50"))
        assertTrue(looksNumeric("(42)"))
        assertTrue(looksNumeric("12%"))
        assertFalse(looksNumeric("Total"))
        assertFalse(looksNumeric("12 apples"))
    }
}

class SpaceTest {
    private fun t(id: String, safe: Boolean, vararg parts: Pair<String, Double>) =
        SpaceTarget(id, id, "", "sparkles", safe, parts.sumOf { it.second }, parts.size, parts.map { SpaceTarget.Part(it.first, it.first, it.second) })

    private val caches = t("caches", true, "/c/1" to 100.0, "/c/2" to 50.0)
    private val dls = t("downloads", false, "/d/1" to 1000.0)
    private val trash = t("trash", true, "/t/1" to 7.0)
    private val all = listOf(caches, dls, trash)

    @Test fun safeOnesStartPickedTrashNever() {
        assertEquals(setOf("/c/1", "/c/2"), SpaceLogic.initialPicks(all))
        assertEquals(listOf("caches", "downloads"), SpaceLogic.cleanable(all).map { it.id })
    }

    @Test fun ticksAndBytes() {
        var picks = SpaceLogic.initialPicks(all)
        assertEquals(150.0, SpaceLogic.pickedBytes(all, picks), 0.0)
        assertEquals(SpaceLogic.Tick.All, SpaceLogic.tick(caches, picks))
        picks = SpaceLogic.toggle("/c/2", picks)
        assertEquals(SpaceLogic.Tick.Some, SpaceLogic.tick(caches, picks))
        picks = SpaceLogic.toggleAll(caches, picks)
        assertEquals(SpaceLogic.Tick.All, SpaceLogic.tick(caches, picks))
        picks = SpaceLogic.toggleAll(caches, picks)
        assertEquals(SpaceLogic.Tick.None, SpaceLogic.tick(caches, picks))
        picks = SpaceLogic.toggleAll(dls, picks) + "/t/1"
        assertEquals(1000.0, SpaceLogic.pickedBytes(all, picks), 0.0)   // the Trash isn't counted
        assertEquals("Both go to the Trash, and you can undo it. The space comes back when the Trash is emptied.", SpaceLogic.question(2, 1.0, false, "Trash", true))
        assertEquals("They go to the Trash. The space comes back when the Trash is emptied.", SpaceLogic.question(1, 0.0, false, "Trash", false))
        assertTrue(SpaceLogic.question(2, 1.0, true, "Recycle Bin", false).startsWith("Your own files go to the Recycle Bin."))
    }
}

class PdfGeometryTest {
    private fun w(t: String, x: Float, base: Float, width: Float = 20f, size: Float = 10f) =
        Word(t, Rect(x, base - size * 0.85f, x + width, base + size * 0.22f), size, base)

    private val page = listOf(w("Total", 10f, 100f), w("due:", 35f, 100f), w("$1,234.50", 60f, 100f, 40f), w("Thank", 10f, 130f), w("you", 35f, 130f))

    @Test fun findsAcrossWordsIgnoringCase() {
        assertEquals(listOf(0 to 1), PdfGeometry.find(page, "total DUE"))
        assertEquals(listOf(2 to 2), PdfGeometry.find(page, "1,234"))
        assertEquals(listOf(1 to 3), PdfGeometry.find(page, "due: $1,234.50 thank"))
        assertTrue(PdfGeometry.find(page, "missing").isEmpty())
        assertTrue(PdfGeometry.find(page, "  ").isEmpty())
    }

    @Test fun linesGroupByBaseline() {
        val ls = PdfGeometry.lines(page)
        assertEquals(2, ls.size)
        assertEquals(10f, ls[0].box.left, 0.01f)
        assertEquals(100f, ls[0].box.right, 0.01f)
        assertEquals(130f, ls[1].baseline, 0.01f)
    }

    @Test fun wordUnderFinger() {
        assertEquals(0, PdfGeometry.wordAt(page, Offset(15f, 97f)))
        assertEquals(4, PdfGeometry.wordAt(page, Offset(58f, 128f)))       // just past "you", within reach
        assertNull(PdfGeometry.wordAt(page, Offset(400f, 400f)))
    }

    /** Display space → PDF user space for each page rotation: the page's top-left corner lands where PDF draws it. */
    @Test fun rotationMaps() {
        fun map(m: FloatArray, u: Float, v: Float) = floatArrayOf(m[0] * u + m[2] * v + m[4], m[1] * u + m[3] * v + m[5])
        // crop box 0,0 → 600,800 (portrait)
        val r0 = PdfWriter.displayToUser(0, 0f, 0f, 600f, 800f)
        assertArrayEquals(floatArrayOf(0f, 0f), map(r0, 0f, 0f), 0.001f)
        // turned 90: displayed 800 wide, 600 tall; the displayed top-left (0, 600 in y-up) is the page's bottom-left... corner (0,0)
        val r90 = PdfWriter.displayToUser(90, 0f, 0f, 600f, 800f)
        assertArrayEquals(floatArrayOf(0f, 0f), map(r90, 0f, 600f), 0.001f)
        assertArrayEquals(floatArrayOf(600f, 800f), map(r90, 800f, 0f), 0.001f)
        val r180 = PdfWriter.displayToUser(180, 0f, 0f, 600f, 800f)
        assertArrayEquals(floatArrayOf(600f, 800f), map(r180, 0f, 0f), 0.001f)
        val r270 = PdfWriter.displayToUser(270, 0f, 0f, 600f, 800f)
        assertArrayEquals(floatArrayOf(600f, 800f), map(r270, 0f, 600f), 0.001f)
        assertArrayEquals(floatArrayOf(0f, 0f), map(r270, 800f, 0f), 0.001f)
        // an offset crop box moves with it
        val off = PdfWriter.displayToUser(0, 20f, 30f, 620f, 830f)
        assertArrayEquals(floatArrayOf(20f, 30f), map(off, 0f, 0f), 0.001f)
    }
    /** Marks become annotations in user space and fields come back to the screen: the two maps undo each other. */
    @Test fun displayAndUserSpaceRoundTrip() {
        for (rot in listOf(0, 90, 180, 270)) {
            val turned = rot % 180 != 0
            val pw = if (turned) 800f else 600f; val ph = if (turned) 600f else 800f
            val sp = PdfWriter.Space(PdfWriter.displayToUser(rot, 0f, 0f, 600f, 800f), 1f, 1f, ph)
            for ((x, y) in listOf(0f to 0f, 120f to 45f, pw to ph)) {
                val (ux, uy) = sp.toUser(x, y)
                val back = sp.pointToDisplay(ux, uy)
                assertEquals("rot $rot x", x, back.x, 0.01f); assertEquals("rot $rot y", y, back.y, 0.01f)
            }
            // a rect survives the trip, whatever the turn
            val r = Rect(100f, 50f, 180f, 70f)
            val u = sp.rectToUser(r)
            val again = sp.toDisplay(u[0], u[1], u[2], u[3])
            assertEquals(r.left, again.left, 0.01f); assertEquals(r.top, again.top, 0.01f)
            assertEquals(r.right, again.right, 0.01f); assertEquals(r.bottom, again.bottom, 0.01f)
        }
        // upright page: a word near the top of the screen is near the top of the PDF (y up), and the quad reads
        // top-left, top-right, bottom-left, bottom-right
        val sp = PdfWriter.Space(PdfWriter.displayToUser(0, 0f, 0f, 600f, 800f), 1f, 1f, 800f)
        assertArrayEquals(floatArrayOf(100f, 750f, 180f, 750f, 100f, 730f, 180f, 730f), sp.quad(Rect(100f, 50f, 180f, 70f)), 0.01f)
        // Android's rendering a different size than the crop box: scaled to fit
        val half = PdfWriter.Space(PdfWriter.displayToUser(0, 0f, 0f, 600f, 800f), 2f, 2f, 400f)
        assertEquals(600f to 800f, half.toUser(300f, 0f))
    }

    @Test fun changedWordsKeepTheirFace() {
        // the subset tag goes, the family and weight stay (PDFEditorModel.usable on the iPhone)
        assertEquals(TextLook("helvetica", bold = true), TextLook.of("ABCDEF+Helvetica-Bold"))
        assertEquals(TextLook("helvetica"), TextLook.of("ArialMT"))
        assertEquals(TextLook("times", italic = true), TextLook.of("TimesNewRomanPS-ItalicMT"))
        assertEquals(TextLook("courier"), TextLook.of("CourierNewPSMT"))
        assertEquals(TextLook("times", bold = true), TextLook.of("Georgia-Bold"))
        assertEquals(TextLook("sans", bold = true), TextLook.of("XYZABC+Inter-SemiBold"))
        assertEquals(TextLook("sans"), TextLook.of("NotoSansCJK"))     // "sans" isn't a serif
        assertEquals(TextLook(), TextLook.of(null))
        assertEquals("fonts/NotoSans-BoldItalic.ttf", PdfFonts.notoFile(TextLook(bold = true, italic = true)))
        assertEquals("fonts/NotoSans-Regular.ttf", PdfFonts.notoFile(TextLook.placed))
    }

    @Test fun selectionHandles() {
        // words 0…1 selected: the start handle is at "Total"'s left edge, the end handle at "due:"'s right edge
        assertEquals(0, PdfGeometry.handleAt(page, 0, 1, Offset(11f, 95f), 6f))
        assertEquals(1, PdfGeometry.handleAt(page, 1, 0, Offset(54f, 100f), 6f))
        assertNull(PdfGeometry.handleAt(page, 0, 1, Offset(30f, 95f), 6f))
        assertNull(PdfGeometry.handleAt(page, 0, 9, Offset(11f, 95f), 6f))
    }

    @Test fun pinchZoom() {
        // 2× around (100, 100) from rest: the point under the fingers stays put
        val (l, x, y) = PdfZoom.step(1f, 1f, 0f, 0f, 2f, 0f, 0f, 100f, 100f)
        assertEquals(2f, l, 0.001f); assertEquals(-100f, x, 0.001f); assertEquals(-100f, y, 0.001f)
        // never past 4× in all, never below 1×
        assertEquals(4f / 3f, PdfZoom.step(3f, 1f, 0f, 0f, 10f, 0f, 0f, 0f, 0f).first, 0.001f)
        assertEquals(1f, PdfZoom.step(1f, 1f, 0f, 0f, 0.2f, 0f, 0f, 0f, 0f).first, 0.001f)
        // committed: a scroll of 50 at 2× with the picture shifted by -100 lands at 200
        assertEquals(200f, PdfZoom.scrollAfter(50f, 2f, -100f), 0.001f)
        assertEquals(6f, FormLayout.fontSize(4f, false), 0.001f)
        assertEquals(14f, FormLayout.fontSize(40f, false), 0.001f)
    }
    @Test fun everyScriptHasAFace() {
        // Chinese goes to SC, but kanji in a line with kana stay Japanese
        assertEquals("fonts/NotoSansSC-Regular.ttf", Scripts.files("中".codePointAt(0), japanese = false).first())
        assertEquals("fonts/NotoSansJP-Regular.ttf", Scripts.files("中".codePointAt(0), japanese = true).first())
        assertTrue(Scripts.japanese("東京へ行く")); assertFalse(Scripts.japanese("北京"))
        assertEquals(listOf("fonts/NotoSansKR-Regular.ttf"), Scripts.files("한".codePointAt(0), false))
        assertEquals(listOf("fonts/NotoSansArabic-Regular.ttf"), Scripts.files("س".codePointAt(0), false))
        assertEquals(listOf("fonts/NotoSansHebrew-Regular.ttf"), Scripts.files("ש".codePointAt(0), false))
        assertEquals(listOf("fonts/NotoEmoji-Regular.ttf"), Scripts.files("😀".codePointAt(0), false))
        // right to left: Arabic and Hebrew are shaped and reordered, the rest is left alone
        assertTrue(Scripts.rtl("مرحبا")); assertTrue(Scripts.rtl("Hi שלום")); assertFalse(Scripts.rtl("Привет 你好"))
        // joiners and emoji style selectors have nothing to draw
        assertEquals("👍🏽❤", Scripts.drawable("👍🏽\u200D❤\uFE0F"))
    }

    @Test fun selectionsReadAcrossPages() {
        assertTrue(PdfGeometry.before(0, 5, 1, 0))
        assertTrue(PdfGeometry.before(2, 3, 2, 3))
        assertFalse(PdfGeometry.before(2, 4, 2, 3))
        assertFalse(PdfGeometry.before(3, 0, 1, 9))
    }
    @Test fun arabicJoinsAndRightToLeftReads() {
        // سلام: seen (initial), lam-alef (final ligature), meem (isolated after the alef breaks the join)
        assertEquals("\uFEB3\uFEFC\uFEE1", Shaping.shape("سلام"))
        // drawn left to right, so the shaped word comes out backwards
        assertEquals("\uFEE1\uFEFC\uFEB3", Shaping.visual("سلام"))
        // a Hebrew word inside an English line: only it turns round; brackets mirror inside right-to-left text
        assertEquals("Hi םולש", Shaping.visual("Hi שלום"))
        assertEquals("(םולש)", Shaping.visual("(שלום)"))
        // nothing right-to-left: untouched
        assertEquals("Привет 你好", Shaping.visual("Привет 你好"))
        // beh between two joiners is medial; a mark stays after its letter
        assertEquals("\uFE91\uFE92\uFE90", Shaping.shape("ببب"))
        assertEquals("\uFE8F\u064E", Shaping.visual("\u0628\u064E"))
    }
}
