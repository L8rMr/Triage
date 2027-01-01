package com.alenlvovich.triage.ui

import androidx.compose.ui.graphics.Color
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.heart.EcgEngine
import com.alenlvovich.triage.feature.heart.Sweep
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.tools.allTools
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.KitNames
import com.alenlvovich.triage.ui.skin.KitTheme
import com.alenlvovich.triage.ui.skin.Skins
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Readable
import java.io.File
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** The registry of skins, and the kit they draw with. */
class SkinTest {
    private val themes = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "Themes") }.first { File(it, "names.json").exists() }

    @Before fun kit() { Kit.read = { p -> File(themes, p).takeIf { it.isFile }?.readBytes() } }

    @Test fun everyThemeHasItsSkin() {
        assertEquals(16, Skins.ids.size); assertEquals("slumber", Skins.ids.last()); assertEquals("slumber", Palette.all.last().id)
        assertEquals(listOf("vitalos", "classic", "apple"), Palette.all.take(3).map { it.id })       // Triage Classic comes right after Triage
        assertEquals(Skins.ids.toSet(), Palette.all.map { it.id }.toSet())       // the picker offers exactly these
        for (id in Skins.ids) { assertEquals(id, Skins.of(id).id); assertEquals(id, Skins.of(id).palette(false).id) }
        assertSame(Skins.of("aqua"), Skins.of("aqua"))
        // a newer computer's theme looks like Triage instead of breaking
        assertSame(Skins.triage, Skins.of("hologram")); assertSame(Skins.triage, Skins.of(""))
    }

    /** Your own background, in every theme: the same cases on all four apps (Themes/ground.json). */
    @Test fun ground() {
        val (ran, wrong) = com.alenlvovich.triage.core.GroundMath.check(Json.parseToJsonElement(File(themes, "ground.json").readText()) as kotlinx.serialization.json.JsonArray)
        assertTrue(ran > 100); assertEquals(emptyList<String>(), wrong)
        for (p in com.alenlvovich.triage.ui.theme.Ground.papers) for (s in listOf("wide", "tall")) assertTrue(p.id, File(themes, "wallpapers/${p.id}-$s.png").exists())
        // words read on any color, in every theme as this phone draws it
        for (id in Skins.ids) for (hex in listOf("FF0000", "FFD60A", "0A2A6B", "000000", "FFFFFF", "808080")) {
            val k = Skins.of(id); val pick = com.alenlvovich.triage.core.Rgb.of(hex); val was = k.palette(com.alenlvovich.triage.ui.theme.Ground.dark(pick, k) ?: false); val p = com.alenlvovich.triage.ui.theme.Ground.dress(was, pick)
            assertTrue("$id $hex", Readable.contrast(p.text, p.bg) >= minOf(6.9, Readable.contrast(was.text, was.bg) - 0.1)); assertTrue("$id $hex dim", Readable.contrast(p.secondary, p.bg) >= minOf(4.4, Readable.contrast(was.secondary, was.bg) - 0.1))
        }
    }

    @Test fun namesPeopleSee() {
        assertEquals("Ulm", Palette.all.first { it.id == "braun" }.name)
        for (p in Palette.all) assertFalse("${p.name} ${p.era}".let { "Braun" in it || "Rams" in it })
        assertEquals(listOf("Save Point", "Rig", "Daybook", "Flip", "Slumber Party"), listOf("rpg", "rig", "daybook", "flip", "slumber").map { id -> Palette.all.first { it.id == id }.name })
    }

    @Test fun extras() {
        for (id in Skins.ids) { val e = Skins.of(id).extras; assertEquals(e.size, e.map { it.id }.toSet().size); assertTrue(e.all { it.title.isNotBlank() && it.what.isNotBlank() }) }
        assertEquals("extra.feel", Skins.triage.extras.first { it.id == "feel" }.key)
    }

    @Test fun kitColors() {
        assertEquals(Color(0xFF0B7A5C), Kit.color("#0B7A5C")); assertEquals(Color(0x520A1411), Kit.color("#0A141152"))      // alpha last
        assertNull(Kit.color("blue")); assertNull(Kit.color(null)); assertNull(Kit.theme("hologram"))
        // Triage's built-in colors (widgets use them before anything is read) are the kit's
        val t = Kit.theme("vitalos")!!
        assertEquals("both", t.scheme); assertEquals(22f, t.metric("radius", 0f))
        for (dark in listOf(false, true)) {
            val k = t.palette(dark); val p = Skins.triage.palette(dark)
            assertEquals(listOf(k.bg, k.card, k.text, k.secondary, k.accent, k.onAccent, k.heat, k.warn, k.edge, k.track, k.pick), listOf(p.bg, p.card, p.text, p.secondary, p.accent, p.onAccent, p.heat, p.warn, p.edge, p.track, p.pick))
            fun ratio(a: Color, b: Color): Double { val x = Readable.luminance(a); val y = Readable.luminance(b); return (maxOf(x, y) + 0.05) / (minOf(x, y) + 0.05) }
            assertTrue(ratio(p.onAccent, p.accent) >= 4.5); assertTrue(ratio(p.text, p.pick) >= 4.5)
        }
    }

    /** Triage Classic: night blue unless Light is picked, in the kit's colors, with the old cards' corners. */
    @Test fun triageClassic() {
        val s = Skins.of("classic"); val t = Kit.theme("classic")!!
        assertTrue(s.modes); assertTrue(s.darkOnAuto); assertEquals(listOf("classic"), Skins.ids.filter { Skins.of(it).darkOnAuto })
        for (dark in listOf(false, true)) {
            val k = t.palette(dark); val p = s.palette(dark)
            assertEquals(listOf(k.bg, k.card, k.text, k.secondary, k.accent, k.onAccent, k.good, k.heat, k.warn, k.edge, k.pick, k.onPick, k.side, k.line), listOf(p.bg, p.card, p.text, p.secondary, p.accent, p.onAccent, p.good, p.heat, p.warn, p.edge, p.pick, p.onPick, p.side, p.line))
            assertEquals(16f, p.radius); assertEquals(dark, p.dark)
            for (c in listOf(p.text, p.secondary, p.accent, p.warn, p.heat)) for (b in listOf(p.bg, p.card)) assertTrue("$c on $b", Readable.contrast(c, b) >= 4.5)
            assertTrue(Readable.contrast(p.onPick, p.pick) >= 4.5); assertTrue(Readable.contrast(p.onAccent, p.accent) >= 4.5)
        }
        // and the other themes' dark colors are still their own
        assertEquals("apple", Palette.appleDark.id); assertEquals("win11", Palette.win11Dark.id)
    }

    /** Slumber Party: light and dark in the kit's colors, words you can read on both, and all it draws with is there. */
    @Test fun slumberParty() {
        val s = Skins.of("slumber"); val t = Kit.theme("slumber")!!
        assertTrue(s.modes); assertFalse(s.darkOnAuto); assertEquals(listOf("feel", "slumber-glitter", "slumber-beads", "slumber-clips"), s.extras.map { it.id }); assertTrue(s.extras.all { it.first })
        for (dark in listOf(false, true)) {
            val k = t.palette(dark); val p = s.palette(dark)
            assertEquals(listOf(k.bg, k.card, k.text, k.secondary, k.accent, k.onAccent, k.heat, k.warn, k.edge, k.pick), listOf(p.bg, p.card, p.text, p.secondary, p.accent, p.onAccent, p.heat, p.warn, p.edge, p.pick))
            for (c in listOf(p.text, p.secondary, p.accent, p.warn, p.heat)) for (b in listOf(p.bg, p.card)) assertTrue("$c on $b", Readable.contrast(c, b) >= 4.5)
            assertTrue(Readable.contrast(p.onAccent, p.accent) >= 4.5)
        }
        // the list's own colors (before the kit is read) are the kit's light ones
        val own = Palette.all.last(); val k = t.palette(false)
        assertEquals(listOf(k.bg, k.card, k.stroke, k.accent, k.text, k.secondary, k.warn, k.heat, k.edge, k.pick, k.side), listOf(own.bg, own.card, own.stroke, own.accent, own.text, own.secondary, own.warn, own.heat, own.edge, own.pick, own.side))
        assertEquals(setOf("Bubblegum", "Grape Soda", "Tangerine", "Pool Party"), (t.more["cases"] as JsonObject).keys)
    }

    /** The list in Settings says what the kit says, every font a theme asks for is there, and the default skin can be read. */
    @Test fun everyKitThemeWorks() {
        for (p in Palette.all) {
            val t = Kit.theme(p.id); assertNotNull(p.id, t); t!!
            assertEquals(t.name, p.name); assertEquals(p.id, t.era, p.era)
            for (k in listOf("body", "bold", "title", "mono", "number")) t.fontName(k)?.takeIf { it !in setOf("system", "system-mono", "Ubuntu", "VT323") }?.let { f ->
                val files = Kit.fontFiles(f)
                assertTrue("${p.id} $f", files.isNotEmpty()); for ((_, file) in files) assertNotNull(file, Kit.read("fonts/$file"))
            }
            for (dark in listOf(false, true)) {
                val q = Skins.of(p.id).palette(dark)
                assertEquals(p.id, q.id)
                assertTrue("${p.id} text ${Readable.contrast(q.text, q.card)}", Readable.contrast(q.text, q.card) >= 4.5)
                assertTrue("${p.id} words ${Readable.contrast(q.accent, q.card)}", Readable.contrast(q.accent, q.card) >= 2.9)
            }
            if (t.scheme == "both") { assertTrue(p.id, Skins.of(p.id).modes); assertTrue(p.id, Readable.luminance(Skins.of(p.id).palette(true).bg) < 0.2) }
            for (l in Level.entries) assertNotNull("${p.id} $l", t.pulseState(l, t.scheme == "dark"))
        }
    }

    @Test fun kitIcons() {
        val names = ((Json.parseToJsonElement(File(themes, "names.json").readText()) as JsonObject)["names"] as JsonObject).keys
        assertEquals(emptySet<String>(), KitNames.all - names)                    // every name a screen can ask for exists
        assertEquals(emptySet<String>(), allTools.map { it.kit }.toSet() - names)  // the picture each tool asks for
        assertEquals("back", KitNames.named("AutoMirrored.Filled.ArrowBack")); assertEquals("folder", KitNames.named("Filled.Folder")); assertNull(KitNames.named("Filled.Mic"))
        for (id in Skins.ids) for (n in names) assertNotNull("$id $n", Kit.read("$id/icons/$n.png"))
    }

    @Test fun darkIcons() {
        // `true` in theme.json is every icon; a list is only those
        val all = Kit.theme("daybook")!!
        assertEquals("folder-dark", all.iconFile("folder", dark = true)); assertEquals("folder", all.iconFile("folder")); assertNotNull(Kit.read("daybook/icons/folder-dark.png"))
        val some = KitTheme("some", Json.parseToJsonElement("""{"more": {"darkIcons": ["ai"], "on": ["home"]}}""") as JsonObject)
        assertEquals(listOf("ai-dark", "folder", "home-on"), listOf(some.iconFile("ai", dark = true), some.iconFile("folder", dark = true), some.iconFile("home", chosen = true, dark = true)))
        assertEquals("folder", Kit.theme("rpg")!!.iconFile("folder", dark = true))
    }

    @Test fun threeWords() {
        assertEquals(listOf("Calm", "Calm", "Busy", "Busy", "Working hard"), listOf(60.0, 99.4, 99.6, 139.4, 140.0).map { HomeText.pulse(it) })
    }

    @Test fun aPassHoldsWholeBeats() {
        for (bpm in listOf(45.0, 78.0, 124.0)) {
            val e = EcgEngine(); e.seed(bpm); val s = Sweep(e)
            repeat(1500) { e.step(1 / 60.0, bpm, false); s.follow(3.9) }
            val beats = s.span / (60 / bpm)
            assertEquals("$bpm", Math.round(beats).toDouble(), beats, 1e-6)
            assertTrue(e.now >= s.start && e.now < s.start + s.span)
        }
    }
}
