package com.alenlvovich.triage.feature.files

import android.content.Context
import android.graphics.Typeface
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.font.PDFont
import com.tom_roush.pdfbox.pdmodel.font.PDType0Font
import com.tom_roush.pdfbox.pdmodel.font.PDType1Font
import java.util.WeakHashMap

/**
 * How typed words look: a family and its weight and slant. The iPhone reads the PDF's own font for "Change words"
 * (PDFEditorModel.look / usable) and types placed text in the system font; this is the same choice for Android.
 * [family] is "helvetica", "times", "courier" (the PDF's standard faces) or "sans" (Noto Sans, bundled, OFL: Latin,
 * Greek and Cyrillic, standing in for the iPhone's system font).
 */
data class TextLook(val family: String = "sans", val bold: Boolean = false, val italic: Boolean = false) {
    companion object {
        /** Placed text: the system font at 14 pt on the iPhone. */
        val placed = TextLook()

        /**
         * The look for a PDF font name, like `PDFEditorModel.usable`: drop the subset tag ("ABCDEF+"), then match the
         * family (Helvetica/Arial, Times/serif, Courier/mono, Georgia, Verdana) and keep bold and italic. Anything
         * else is the system font (Noto Sans here), bold if the name says so.
         */
        fun of(fontName: String?): TextLook {
            var name = fontName ?: return TextLook()
            val plus = name.indexOf('+')
            if (plus == 6) name = name.substring(7)
            val lower = name.lowercase()
            val bold = listOf("bold", "black", "heavy", "semibold").any { it in lower }
            val italic = "italic" in lower || "oblique" in lower
            val family = when {
                "helvetica" in lower || "arial" in lower -> "helvetica"
                "times" in lower || ("serif" in lower && "sans" !in lower) -> "times"
                "courier" in lower || "mono" in lower -> "courier"
                "georgia" in lower -> "times"
                else -> "sans"     // Verdana and the rest: the system face, like the iPhone's fallback
            }
            return TextLook(family, bold, italic)
        }
    }
}

/** Fonts for typed words: the PDF's standard 14 where the words fit, Noto Sans (embedded) for other letters. */
object PdfFonts {
    private var assets: android.content.res.AssetManager? = null
    private val faces = HashMap<String, Typeface>()
    private val embedded = WeakHashMap<PDDocument, HashMap<String, PDType0Font>>()

    fun init(ctx: Context) { if (assets == null) assets = ctx.applicationContext.assets }

    /** The bundled Noto Sans file for a look. */
    fun notoFile(look: TextLook) = "fonts/NotoSans-" + when {
        look.bold && look.italic -> "BoldItalic"
        look.bold -> "Bold"
        look.italic -> "Italic"
        else -> "Regular"
    } + ".ttf"

    /** The PDF's own standard face for a look (no embedding needed), or null for the system face. */
    fun standard(look: TextLook): PDType1Font? = when (look.family) {
        "helvetica" -> when { look.bold && look.italic -> PDType1Font.HELVETICA_BOLD_OBLIQUE; look.bold -> PDType1Font.HELVETICA_BOLD
                              look.italic -> PDType1Font.HELVETICA_OBLIQUE; else -> PDType1Font.HELVETICA }
        "times" -> when { look.bold && look.italic -> PDType1Font.TIMES_BOLD_ITALIC; look.bold -> PDType1Font.TIMES_BOLD
                          look.italic -> PDType1Font.TIMES_ITALIC; else -> PDType1Font.TIMES_ROMAN }
        "courier" -> when { look.bold && look.italic -> PDType1Font.COURIER_BOLD_OBLIQUE; look.bold -> PDType1Font.COURIER_BOLD
                            look.italic -> PDType1Font.COURIER_OBLIQUE; else -> PDType1Font.COURIER }
        else -> null
    }

    private fun fits(f: PDFont, text: String) = runCatching { f.encode(text); true }.getOrDefault(false)

    /** Noto Sans in [d], loaded once per document and embedded as a subset when it's saved. */
    private fun noto(d: PDDocument, look: TextLook): PDType0Font? {
        val am = assets ?: return null
        val file = notoFile(look)
        val per = embedded.getOrPut(d) { HashMap() }
        per[file]?.let { return it }
        val f = runCatching { am.open(file).use { PDType0Font.load(d, it, true) } }.getOrNull() ?: return null
        per[file] = f
        return f
    }

    /** A bundled font for another script, loaded once per document and embedded as a subset. */
    private fun script(d: PDDocument, file: String): PDType0Font? {
        val am = assets ?: return null
        val per = embedded.getOrPut(d) { HashMap() }
        per[file]?.let { return it }
        val f = runCatching { am.open(file).use { PDType0Font.load(d, it, true) } }.getOrNull() ?: return null
        per[file] = f
        return f
    }

    /**
     * The font that writes [text] as real, selectable text: the standard face when its letters fit (Latin), else Noto
     * Sans. Null when a line needs more than one font: use [runs] for that.
     */
    fun pick(d: PDDocument, look: TextLook, text: String): PDFont? {
        val plain = text.replace("\n", "")
        standard(look)?.let { if (fits(it, plain)) return it }
        val n = noto(d, look) ?: noto(d, TextLook(bold = look.bold)) ?: return null
        return if (fits(n, plain)) n else null
    }

    /**
     * One line as pieces, each in a font that has its letters, in the order they're drawn: Arabic is joined into its
     * connected forms and right-to-left words are put in display order first (PDFKit does this on the iPhone).
     * Latin uses the standard face or Noto Sans, then Noto Sans Arabic, Hebrew, SC/JP/KR (Japanese text keeps its
     * kanji in the JP face) and Noto Emoji. Null if some letter is in none of them.
     */
    fun runs(d: PDDocument, look: TextLook, line: String): List<Pair<String, PDFont>>? {
        val shown = Scripts.drawable(Shaping.visual(line))
        val ja = Scripts.japanese(line)
        val std = standard(look)
        val out = mutableListOf<Pair<StringBuilder, PDFont>>()
        var i = 0
        while (i < shown.length) {
            val cp = shown.codePointAt(i)
            val ch = String(Character.toChars(cp))
            i += Character.charCount(cp)
            val font = sequence {
                if (std != null) yield(std)
                noto(d, look)?.let { yield(it) }
                for (f in Scripts.files(cp, ja)) script(d, f)?.let { yield(it) }
            }.firstOrNull { fits(it, ch) } ?: return null
            val last = out.lastOrNull()
            if (last != null && last.second === font) last.first.append(ch) else out += StringBuilder(ch) to font
        }
        return out.map { it.first.toString() to it.second }
    }

    /** The face drawn on the phone's screen for a look, so what you see is what gets saved. */
    fun typeface(look: TextLook): Typeface = synchronized(faces) {
        val key = "${look.family}-${look.bold}-${look.italic}"
        faces.getOrPut(key) {
            val style = when { look.bold && look.italic -> Typeface.BOLD_ITALIC; look.bold -> Typeface.BOLD; look.italic -> Typeface.ITALIC; else -> Typeface.NORMAL }
            when (look.family) {
                "times" -> Typeface.create(Typeface.SERIF, style)
                "courier" -> Typeface.create(Typeface.MONOSPACE, style)
                "helvetica" -> Typeface.create(Typeface.SANS_SERIF, style)
                else -> assets?.let { am -> runCatching { Typeface.createFromAsset(am, notoFile(look)) }.getOrNull() } ?: Typeface.create(Typeface.SANS_SERIF, style)
            }
        }
    }
}

/** Which bundled face a letter needs (pure, so it's tested). */
object Scripts {
    private fun inRange(cp: Int, vararg r: IntRange) = r.any { cp in it }
    fun arabic(cp: Int) = inRange(cp, 0x0600..0x06FF, 0x0750..0x077F, 0x08A0..0x08FF, 0xFB50..0xFDFF, 0xFE70..0xFEFF)
    fun hebrew(cp: Int) = inRange(cp, 0x0590..0x05FF, 0xFB1D..0xFB4F)
    fun kana(cp: Int) = inRange(cp, 0x3040..0x30FF, 0x31F0..0x31FF, 0xFF66..0xFF9F)
    fun hangul(cp: Int) = inRange(cp, 0xAC00..0xD7A3, 0x1100..0x11FF, 0x3130..0x318F)
    fun han(cp: Int) = inRange(cp, 0x4E00..0x9FFF, 0x3400..0x4DBF, 0xF900..0xFAFF, 0x3000..0x303F, 0xFF00..0xFF65)
    fun emoji(cp: Int) = inRange(cp, 0x1F000..0x1FAFF, 0x2600..0x27BF, 0x2300..0x23FF, 0x2B00..0x2BFF, 0x1F1E6..0x1F1FF)

    /** Right-to-left letters in the line (Arabic, Hebrew): it's shaped and reordered before it's drawn. */
    fun rtl(s: String) = s.codePoints().anyMatch { arabic(it) || hebrew(it) }

    /** Kana anywhere in the line: its kanji are Japanese, drawn in the JP face. */
    fun japanese(s: String) = s.codePoints().anyMatch { kana(it) }

    /** Zero-width joiners and emoji style selectors have nothing to draw; they'd stop a line from being text. */
    fun drawable(s: String): String = buildString {
        s.codePoints().forEach { if (it != 0x200D && it != 0xFE0F && it != 0xFE0E && it != 0x200E && it != 0x200F) appendCodePoint(it) }
    }

    /** The bundled faces to try for a letter, best first. */
    fun files(cp: Int, japanese: Boolean): List<String> {
        val sc = "fonts/NotoSansSC-Regular.ttf"; val jp = "fonts/NotoSansJP-Regular.ttf"; val kr = "fonts/NotoSansKR-Regular.ttf"
        val ar = "fonts/NotoSansArabic-Regular.ttf"; val he = "fonts/NotoSansHebrew-Regular.ttf"; val em = "fonts/NotoEmoji-Regular.ttf"
        return when {
            arabic(cp) -> listOf(ar)
            hebrew(cp) -> listOf(he)
            kana(cp) -> listOf(jp)
            hangul(cp) -> listOf(kr)
            han(cp) -> if (japanese) listOf(jp, sc, kr) else listOf(sc, jp, kr)
            emoji(cp) -> listOf(em)
            else -> listOf(em, sc, jp, kr, ar, he)
        }
    }
}

/** Arabic joined into its connected forms and right-to-left text in display order, with Android's own ICU. */
object Shaping {
    fun visual(s: String): String {
        if (!Scripts.rtl(s)) return s
        return runCatching {
            val shaped = android.icu.text.ArabicShaping(android.icu.text.ArabicShaping.LETTERS_SHAPE or
                android.icu.text.ArabicShaping.LENGTH_GROW_SHRINK or android.icu.text.ArabicShaping.TEXT_DIRECTION_LOGICAL).shape(s)
            val bidi = android.icu.text.Bidi(shaped, android.icu.text.Bidi.DIRECTION_DEFAULT_LEFT_TO_RIGHT.toInt())
            bidi.writeReordered(android.icu.text.Bidi.DO_MIRRORING.toInt())
        }.getOrNull() ?: s
    }
}
