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

    /**
     * The font that writes [text] as real, selectable text: the standard face when its letters fit (Latin), else Noto
     * Sans (Cyrillic, Greek, accents and symbols). Null when nothing bundled has the letters (Chinese, Arabic, emoji):
     * those go in as a sharp picture, with the words still in the annotation's text.
     */
    fun pick(d: PDDocument, look: TextLook, text: String): PDFont? {
        val plain = text.replace("\n", "")
        standard(look)?.let { if (fits(it, plain)) return it }
        val n = noto(d, look) ?: noto(d, TextLook(bold = look.bold)) ?: return null
        return if (fits(n, plain)) n else null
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
