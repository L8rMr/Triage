package com.alenlvovich.triage.feature

import com.alenlvovich.triage.core.link.Demo
import com.alenlvovich.triage.core.link.Words
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.AppInfo
import com.alenlvovich.triage.core.models.Battery
import com.alenlvovich.triage.core.models.Factor
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.core.models.SpaceTarget
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.core.pro.Plan
import com.alenlvovich.triage.core.pro.ProState
import com.alenlvovich.triage.feature.apps.AppOrder
import com.alenlvovich.triage.feature.files.SpaceLogic
import com.alenlvovich.triage.feature.heart.EcgEngine
import com.alenlvovich.triage.feature.heart.HeartHaptics
import com.alenlvovich.triage.feature.heart.batteryDetail
import com.alenlvovich.triage.feature.heart.diagnosis
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.home.howTopics
import com.alenlvovich.triage.feature.tools.Drive
import com.alenlvovich.triage.feature.tools.DupFile
import com.alenlvovich.triage.feature.tools.Dupes
import com.alenlvovich.triage.feature.tools.History
import com.alenlvovich.triage.feature.tools.Installed
import com.alenlvovich.triage.feature.tools.Sample
import com.alenlvovich.triage.feature.tools.Tidy
import com.alenlvovich.triage.feature.tools.TidyItem
import com.alenlvovich.triage.feature.tools.ToolFind
import com.alenlvovich.triage.feature.tools.Treemap
import com.alenlvovich.triage.feature.tools.Uninstall
import com.alenlvovich.triage.feature.tools.allTools
import com.alenlvovich.triage.feature.tools.fileName
import com.alenlvovich.triage.feature.tools.folderOf
import com.alenlvovich.triage.feature.tools.hasQuality
import com.alenlvovich.triage.feature.tools.pickOrder
import com.alenlvovich.triage.feature.tools.plural
import com.alenlvovich.triage.feature.tools.rate
import com.alenlvovich.triage.feature.tools.signalWord
import com.alenlvovich.triage.feature.tools.toolGroups
import com.alenlvovich.triage.ui.components.UndoOffer
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Readable
import java.time.LocalDate
import java.time.ZoneOffset
import kotlin.math.abs
import kotlinx.serialization.decodeFromString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Home, Heart, Apps and Tools: the words, numbers and orders they show (the iPhone's rules). */
class GlanceTest {
    private fun f(id: String, stress: Double, cause: String? = null, label: String = id) = Factor(id, id.uppercase(), label, stress, "", cause)

    @Test fun greeting() {
        assertEquals("Good evening", HomeText.greeting(3, null))
        assertEquals("Good morning, Alen", HomeText.greeting(9, "Alen Lvovich"))
        assertEquals("Good afternoon", HomeText.greeting(13, "  "))
        assertEquals("Good evening, Sam", HomeText.greeting(20, "Sam"))
    }

    @Test fun oneSentence() {
        assertEquals("Checking on Studio…", HomeText.sentence("Studio", 0, true, false, null))
        assertEquals("Studio is on and doing well.", HomeText.sentence("Studio", 0, true, true, null))
        assertEquals("Studio is busy with Xcode.", HomeText.sentence("Studio", 0, true, true, "Xcode"))
        assertEquals("Studio is on and busy.", HomeText.sentence("Studio", 0, true, true, ""))
        assertEquals("Studio isn't connected right now.", HomeText.sentence("Studio", 0, false, true, "Xcode"))
        assertEquals("1 thing needs you.", HomeText.sentence("Studio", 1, true, true, "Xcode"))
        assertEquals("2 things need you.", HomeText.sentence("Studio", 2, true, true, null))
        assertEquals("Xcode", HomeText.busyWith(Vitals(factors = listOf(f("cpu", 0.8, "Xcode"), f("mem", 0.4)))))
        assertNull(HomeText.busyWith(Vitals(factors = listOf(f("cpu", 0.6, "Xcode")))))
        assertEquals("Calm", HomeText.pulse(77.0)); assertEquals("Busy", HomeText.pulse(120.0)); assertEquals("Working hard", HomeText.pulse(150.0))
        assertEquals("23 of 36 GB", HomeText.memory(23.2 * 1_073_741_824, 36.0 * 1_073_741_824))
    }

    @Test fun relativeAge() {
        assertEquals("12 sec", HomeText.ago(12.0))
        assertEquals("3 min", HomeText.ago(180.0))
        assertEquals("3 min, 5 sec", HomeText.ago(185.0))
        assertEquals("2 hr, 5 min", HomeText.ago(7500.0))
        assertEquals("1 day", HomeText.ago(86_400.0))
        assertEquals("2 days, 3 hr", HomeText.ago(2 * 86_400.0 + 3 * 3600))
        assertEquals("0 sec", HomeText.ago(-5.0))
    }

    @Test fun computerAge() {
        val setup = LocalDate.of(2022, 3, 10).atStartOfDay(ZoneOffset.UTC).toEpochSecond().toDouble()
        val now = LocalDate.of(2025, 7, 11).atStartOfDay(ZoneOffset.UTC).toEpochSecond().toDouble()
        assertEquals("3y 4m old", HomeText.age(setup, now, ZoneOffset.UTC))
        assertEquals("0y 0m old", HomeText.age(now, setup, ZoneOffset.UTC))
    }

    @Test fun batteryAndRestart() {
        val b = Battery(15.0, charging = false, onAC = false, minutesLeft = 125, cycles = 312, health = 92.0)
        assertEquals("On battery · health 92% · 312 cycles", HomeText.batteryLine(b))
        assertTrue(HomeText.batteryLow(b))
        assertFalse(HomeText.batteryLow(b.copy(onAC = true)))
        assertEquals("Plugged in", HomeText.batteryLine(Battery(80.0, false, true, cycles = 0)))
        assertEquals("Health 92% · 312 cycles · 2h 5m left", batteryDetail(92.0, 312, 125))
        assertEquals("A restart would freshen things up.", HomeText.restartAdvice(15 * 86_400.0))
        assertEquals("Fresh enough. No restart needed.", HomeText.restartAdvice(86_400.0))
    }

    @Test fun stressAndColumns() {
        assertEquals(0.0, HomeText.diskStress(Vitals(diskFree = 80.0, diskTotal = 100.0)), 1e-9)
        assertEquals(1.0, HomeText.diskStress(Vitals(diskFree = 5.0, diskTotal = 100.0)), 1e-9)
        assertEquals(0.0, HomeText.memStress(Vitals(memUsed = 4.0, memTotal = 16.0)), 1e-9)
        assertEquals(0.65, HomeText.diskStress(Vitals(diskFree = 9.0, diskTotal = 100.0)), 1e-9)
        assertEquals(null, HomeText.attention(0.5, 0.5, "Chrome", 80.0, false))
        assertEquals(HomeText.Attention.Battery(8), HomeText.attention(0.95, 0.95, null, 8.0, false))
        assertEquals(HomeText.Attention.Disk(95), HomeText.attention(0.95, 0.95, null, 8.0, true))
        assertEquals(HomeText.Attention.Memory("Chrome"), HomeText.attention(0.5, 0.93, "Chrome", null, true))
        assertEquals(1, HomeText.columns(400f)); assertEquals(2, HomeText.columns(800f)); assertEquals(3, HomeText.columns(1200f))
    }

    @Test fun hungry() {
        val g = Glance(hungry = listOf(Glance.Hungry("WindowServer", 0.2, true), Glance.Hungry("Chrome", 0.4), Glance.Hungry("Slack", 0.1)))
        val (apps, sys) = HomeText.hungry(g)
        assertEquals(listOf("Chrome", "Slack"), apps.map { it.name })
        assertEquals("WindowServer", sys?.name)
    }

    @Test fun diagnosisLines() {
        assertNull(diagnosis(Vitals()))
        assertEquals("Doing well. Nothing here needs you.", diagnosis(Vitals(factors = listOf(f("cpu", 0.2)))))
        assertEquals("Xcode is keeping the processor busy.", diagnosis(Vitals(bpm = 131.6, factors = listOf(f("cpu", 0.8, "Xcode")))))
        assertEquals("The processor is working hard.", diagnosis(Vitals(factors = listOf(f("cpu", 0.8)))))
        assertEquals("Memory is nearly full. Chrome is using the most.", diagnosis(Vitals(factors = listOf(f("mem", 0.8, "Chrome")))))
        assertEquals("Storage is 91% full.",
            diagnosis(Vitals(diskFree = 9.0, diskTotal = 100.0, factors = listOf(f("disk", 0.9)))))
        assertEquals("It's running warm. Give it some air, or quit something heavy.", diagnosis(Vitals(factors = listOf(f("thermal", 0.9)))))
        // never worries about something Home calls fine
        assertEquals("Doing well. Nothing here needs you.", diagnosis(Vitals(diskFree = 20.0, diskTotal = 100.0, factors = listOf(f("disk", 0.8), f("mem", 0.6)))))
        assertEquals("The battery is getting low. Time for the charger.", diagnosis(Vitals(factors = listOf(f("battery", 0.9)))))
    }

    @Test fun ecgIsTheComputersRate() {
        for (bpm in listOf(48.0, 72.0, 131.0)) {
            val e = EcgEngine(); var beats = 0; e.onBeat = { beats++ }
            repeat(3600) { e.step(1 / 60.0, bpm, false) }
            assertEquals("$bpm", bpm, beats.toDouble(), 1.6)                    // a minute of beats is the number itself
        }
        // a new reading counts from the next beat, not seconds later
        val e = EcgEngine(); repeat(600) { e.step(1 / 60.0, 60.0, false) }; e.step(1 / 60.0, 120.0, false)
        val next = e.beats.filter { it.t > e.now + 0.3 }.map { it.t }
        assertEquals(0.5, next[1] - next[0], 0.045)                             // give or take a breath
    }

    @Test fun ecgLine() {
        val e = EcgEngine(); repeat(600) { e.step(1 / 60.0, 78.0, false) }
        val p = ArrayList<Pair<Double, Double>>(); e.line(e.now - 4, e.now, 0.0111) { t, v -> p.add(t to v) }
        assertTrue(p.zipWithNext().all { (a, b) -> b.first >= a.first })
        // every spike is drawn to its tip, however the points fall, and none goes past the top
        for (b in e.beats.filter { it.t > e.now - 4 && it.t < e.now }) assertTrue(p.any { it.first == b.t && it.second in 0.68..1.03 })
        // no two beats are quite alike, in height or in spacing
        val past = e.beats.filter { it.t < e.now }.map { it.t }; val tall = past.map { e.signal(it) }; val gaps = past.zipWithNext { a, b -> b - a }
        assertTrue(tall.max() - tall.min() > 0.08); assertTrue(gaps.max() - gaps.min() > 0.03)
        // no signal is a flat line
        val f = EcgEngine.still(70.0, true); assertTrue((0..400).all { abs(f.signal(it / 100.0)) < 0.02 })
        // faster hearts pull the last bump in
        fun bump(bpm: Double): Double { val x = EcgEngine.still(bpm, false); val b = x.beats[1].t; return (100..400).map { it / 1000.0 }.maxByOrNull { x.signal(b + it) }!! }
        assertTrue(bump(130.0) < bump(60.0))
    }

    @Test fun heartHaptics() {
        assertEquals(0.45, HeartHaptics.lub(60.0, 0), 1e-9)
        assertEquals(1.0, HeartHaptics.lub(160.0, 2), 1e-9)
        assertEquals(0.95, HeartHaptics.lub(160.0, 1), 1e-9)
        assertEquals(0.3, HeartHaptics.gap(60.0), 1e-9)
        assertTrue(HeartHaptics.gap(150.0) < HeartHaptics.gap(60.0))
    }

    @Test fun heartWaveformFollowsTheIphoneCurve() {
        // firm, 60 bpm: lub at full strength, dub at 0.6 of it, 300 ms apart from lub start to dub start
        val (t, a) = HeartHaptics.waveform(60.0, 2)
        assertEquals(4, t.size); assertEquals(4, a.size)
        assertEquals(0, a[0]); assertEquals(0, a[2])
        assertEquals(255, a[1])
        assertEquals(HeartHaptics.amplitude(0.6), a[3])
        assertEquals(300L, t[1] + t[2])
        // soft is gentler than firm, and a racing heart is both stronger and quicker
        assertTrue(HeartHaptics.waveform(60.0, 0).second[1] < a[1])
        val fast = HeartHaptics.waveform(150.0, 0)
        assertTrue(fast.second[1] > HeartHaptics.waveform(60.0, 0).second[1])
        assertTrue(fast.first[1] + fast.first[2] < 300L)
        // amplitudes stay in the vibrator's range
        assertTrue(HeartHaptics.amplitude(-1.0) >= 1)
        assertTrue(HeartHaptics.amplitude(0.0) in 1..255 && HeartHaptics.amplitude(2.0) == 255)
    }

    private fun app(id: String, cpu: Double, mem: Double) = AppInfo(id, id, cpu, mem)

    @Test fun appOrder() {
        val a = listOf(app("a", 5.0, 300.0), app("b", 50.0, 100.0), app("c", 20.0, 200.0))
        assertEquals(listOf("b", "c", "a"), AppOrder.ranked(a, "cpu").map { it.id })
        assertEquals(listOf("a", "c", "b"), AppOrder.ranked(a, "mem").map { it.id })
        // rows keep their place, numbers update, quit apps go, new ones join at the bottom
        val old = AppOrder.ranked(a, "cpu")
        val fresh = listOf(app("a", 90.0, 300.0), app("c", 1.0, 200.0), app("d", 3.0, 1.0), app("e", 7.0, 1.0))
        val m = AppOrder.merge(old, fresh, "cpu")
        assertEquals(listOf("c", "a", "e", "d"), m.map { it.id })
        assertEquals(90.0, m[1].cpu, 0.0)
        assertEquals(listOf("a", "e", "d", "c"), AppOrder.merge(old, fresh, "cpu", rerank = true).map { it.id })
        assertEquals("Windows itself", AppOrder.subtitle(AppInfo("s", "System", 1.0, 1.0, system = true), "Windows"))
        assertEquals("1 process", AppOrder.subtitle(app("x", 0.0, 0.0), "macOS"))
        assertEquals("4 processes", AppOrder.subtitle(AppInfo("x", "x", 0.0, 0.0, processes = 4), "macOS"))
    }

    @Test fun spacePicks() {
        val t = listOf(
            SpaceTarget("caches", "Caches", "", "folder", safe = true, size = 300.0, count = 3, parts = listOf(SpaceTarget.Part("/c1", "c1", 100.0), SpaceTarget.Part("/c2", "c2", 200.0))),
            SpaceTarget("big", "Big", "", "doc", safe = false, size = 50.0, count = 1, parts = listOf(SpaceTarget.Part("/b", "b", 50.0))),
            SpaceTarget("trash", "Trash", "", "trash", safe = true, size = 10.0, count = 1, parts = listOf(SpaceTarget.Part("/t", "t", 10.0))),
        )
        assertEquals(listOf("caches", "big"), SpaceLogic.cleanable(t).map { it.id })
        val picks = SpaceLogic.initialPicks(t)
        assertEquals(setOf("/c1", "/c2"), picks)
        assertEquals(300.0, SpaceLogic.pickedBytes(t, picks), 0.0)
        assertEquals(SpaceLogic.Tick.All, SpaceLogic.tick(t[0], picks))
        assertEquals(SpaceLogic.Tick.Some, SpaceLogic.tick(t[0], setOf("/c1")))
        assertEquals(SpaceLogic.Tick.None, SpaceLogic.tick(t[1], picks))
        assertEquals(emptySet<String>(), SpaceLogic.toggleAll(t[0], picks))
        assertEquals(setOf("/c1", "/c2"), SpaceLogic.toggleAll(t[0], setOf("/c1")))
    }

    @Test fun treemapFillsTheBox() {
        val sizes = listOf(500.0, 300.0, 120.0, 60.0, 20.0)
        val r = Treemap.layout(sizes, 300.0, 200.0)
        assertEquals(sizes.size, r.size)
        val total = sizes.sum()
        // every tile's area is its share of the box, and they stay inside it
        r.zip(sizes).forEach { (b, s) ->
            assertEquals(s / total * 300 * 200, b.w * b.h, 1e-6)
            assertTrue(b.x >= -1e-9 && b.y >= -1e-9 && b.x + b.w <= 300 + 1e-6 && b.y + b.h <= 200 + 1e-6)
        }
        assertEquals(300.0 * 200, r.sumOf { it.w * it.h }, 1e-6)
        assertTrue(Treemap.layout(listOf(0.0, 0.0), 100.0, 100.0).all { it.w == 0.0 })
    }

    @Test fun duplicates() {
        val g = listOf(listOf(DupFile("/a/long/x", 10.0, 300.0), DupFile("/b/x", 10.0, 100.0), DupFile("/c/xx", 10.0, 200.0)))
        assertEquals(setOf("/a/long/x", "/c/xx"), Dupes.marked(g, Dupes.Keep.Oldest))
        assertEquals(setOf("/b/x", "/c/xx"), Dupes.marked(g, Dupes.Keep.Newest))
        assertEquals(setOf("/a/long/x", "/c/xx"), Dupes.marked(g, Dupes.Keep.ShortestPath))
        assertEquals(emptyList<List<DupFile>>(), Dupes.after(g, listOf("/a/long/x", "/c/xx")))
        assertEquals(2, Dupes.after(g, listOf("/c/xx")).single().size)
    }

    @Test fun uninstallerAndHistory() {
        val a = listOf(Installed("/A.app", "Alpha", 10.0, leftoverBytes = 1.0), Installed("/B.app", "beta", 5.0, leftoverBytes = 20.0))
        assertEquals(listOf("beta", "Alpha"), Uninstall.shown(a, "", true).map { it.name })
        assertEquals(listOf("Alpha", "beta"), Uninstall.shown(a, "", false).map { it.name })
        assertEquals(listOf("beta"), Uninstall.shown(a, "BET", true).map { it.name })
        assertEquals("v2.1 · never opened · 3 leftovers", Uninstall.detail(Installed("/x", "x", version = "2.1", leftovers = 3)))
        val s = listOf(Sample(1.0, 80.0), Sample(2.0, 120.0, top = "Xcode"), Sample(3.0, 70.0), Sample(4.0, 90.0))
        assertEquals(120.0, History.peak(s)!!.bpm, 0.0)
        assertEquals(90.0, History.avg(s), 1e-9)
        assertEquals(0.75, History.calm(s), 1e-9)
        assertEquals(0.0, History.avg(emptyList()), 0.0)
    }

    @Test fun tidy() {
        val i = listOf(TidyItem("/1", kind = "Images"), TidyItem("/2", kind = "Documents", flags = listOf("recent")), TidyItem("/3", kind = "Images"))
        assertEquals(listOf("Documents", "Images"), Tidy.kinds(i))
        assertEquals(setOf("/1", "/3"), Tidy.initial(i))
    }

    @Test fun smallWords() {
        assertEquals("excellent", signalWord(-50)); assertEquals("good", signalWord(-60)); assertEquals("fair", signalWord(-70)); assertEquals("weak", signalWord(-80))
        assertEquals("0", rate(0.5)); assertEquals("1.5 MB/s", rate(1_500_000.0))
        assertEquals("a.txt", fileName("/Users/me/a.txt")); assertEquals("Docs", fileName("C:\\Users\\me\\Docs\\"))
        assertEquals("~/Downloads", folderOf("/Users/me/Downloads/x.zip", "/Users/me"))
        assertEquals("C:\\Users\\me", folderOf("C:\\Users\\me\\x.zip", null))
        assertEquals("1 file", plural(1, "file")); assertEquals("3 files", plural(3, "file")); assertEquals("2 clashes", plural(2, "clash", "clashes"))
        assertTrue(hasQuality("jpg")); assertFalse(hasQuality("png"))
        val e = pickOrder(listOf(FileEntry("b.txt", "/b.txt"), FileEntry("Zed", "/Zed", dir = true), FileEntry("A.txt", "/A.txt"), FileEntry("apps", "/apps", dir = true)))
        assertEquals(listOf("apps", "Zed", "A.txt", "b.txt"), e.map { it.name })
    }

    @Test fun windowsWording() {
        val pc = Words(pc = true)
        assertEquals("Settings › Phone", pc.phonePage); assertEquals("Settings › Phone", Words(pc = false).phonePage)
        assertTrue(howTopics(pc).first { it.first == "Tools" }.third.last().contains("PC's Recycle Bin first"))
        assertTrue(howTopics(pc).first { it.first == "Connect" }.third.last().contains("Settings › Phone"))
        assertTrue(howTopics(Words(pc = false)).first { it.first == "Home" }.third[0].contains("your Mac is doing"))
    }

    @Test fun tools() {
        val ids = allTools.map { it.id }
        assertEquals(ids.size, ids.toSet().size)                                  // hiding and pinning go by id
        assertTrue(allTools.all { it.group in toolGroups })
        assertTrue(listOf("space", "apps", "sound", "pdf").all { it in ids })       // the first pins
        assertEquals("pdf", ToolFind.find("sign", allTools).first().id)
        assertEquals("sound", ToolFind.find("volume", allTools).first().id)
        assertTrue(ToolFind.find("slow", allTools).map { it.id }.containsAll(listOf("apps", "network")))
        assertEquals("sleep", ToolFind.find("Sleep", allTools).first().id)
        assertTrue(ToolFind.find("zzz", allTools).isEmpty())
        // the same tools as the iPhone, by the names both share. (Groups and order follow the themes' one map, which each phone takes on in its own time.)
        val ios = generateSequence(java.io.File("").absoluteFile) { it.parentFile }.map { java.io.File(it, "iOS/Triage/Sources/ToolsScreen.swift") }.first { it.exists() }.readText()
        val theirs = Regex("""\.init\(id: "(\w+)", title: "([^"]+)",.*group: "([^"]+)"""").findAll(ios).map { it.groupValues.drop(1) }.toList()
        val named = mapOf("apps" to "Apps", "heart" to "Heart")
        assertEquals(theirs.associate { it[0] to (named[it[0]] ?: it[1]) }, allTools.associate { it.id to it.title })
        assertEquals(listOf("apps", "startup", "network", "ports"), allTools.filter { it.group == "Speed up" }.map { it.id }.take(4))
    }

    @Test fun neverTheLastCopy() {
        assertTrue(Dupes.canMark("a", listOf("a", "b"), emptySet()))
        assertFalse(Dupes.canMark("a", listOf("a", "b"), setOf("b")))
        assertTrue(Dupes.canMark("a", listOf("a", "b", "c"), setOf("b")))
    }

    @Test fun plans() {
        assertEquals("Free trial, 1 day left", Plan.Trial(1, null).title)
        assertEquals("Everything is open on Studio. Buying it once keeps it that way.", Plan.Trial(9, "Studio").line)
        assertFalse(Plan.Full("Studio").sells); assertTrue(Plan.Over("Studio").sells); assertTrue(Plan.Free.sells)
        // a phone's own trial doesn't count on a computer whose trial is over: it would only be refused
        val s = ProState(trialStarted = true, trialDaysLeft = 9)
        assertTrue(s.isUnlocked); assertFalse(s.copy(refusedBy = "Studio").isUnlocked)
        assertEquals(Plan.Over("Studio"), s.copy(refusedBy = "Studio").plan)
        assertEquals(Plan.Full("Studio"), s.copy(viaComputer = "Studio").plan)
        assertEquals(Plan.Trial(5, "Studio"), s.copy(viaComputer = "Studio", viaTrialDays = 5).plan)
    }

    @Test fun readableButtons() {
        for (p in Palette.all + Palette.triageDark) {
            val l = Readable.luminance(p.accent); val on = Readable.luminance(p.onAccent)
            val r = (maxOf(l, on) + 0.05) / (minOf(l, on) + 0.05)
            assertTrue("${p.name}: $r", r >= 3.0)
        }
        for (p in listOf(Palette.all.first { it.id == "vitalos" }, Palette.triageDark)) for (c in listOf(p.text, p.secondary, p.accent, p.warn, p.heat)) for (b in listOf(p.bg, p.card)) {
            val x = Readable.luminance(c); val y = Readable.luminance(b)
            assertTrue("$c on $b", (maxOf(x, y) + 0.05) / (minOf(x, y) + 0.05) >= 4.5)
        }
    }

    @Test fun sampleMac() {
        val dir = generateSequence(java.io.File("").absoluteFile) { it.parentFile }.first { java.io.File(it, "iOS/Triage/sample.json").exists() }
        val mine = java.io.File(dir, "Android/app/src/main/assets/sample.json").readText()
        assertEquals(java.io.File(dir, "iOS/Triage/sample.json").readText(), mine)       // both phones carry the same one
        Demo.read = { mine }
        assertTrue(Demo.vitals()!!.memTotal > 0); assertTrue("space" in Demo.ops)
        val g = WireJson.decodeFromJsonElement(Glance.serializer(), Demo.answer("glance", args()))
        assertTrue(abs(System.currentTimeMillis() / 1000.0 - g.heart.last().t) < 2 * 86_400)      // its times are moved to now
        for ((span, n) in listOf("day" to 14, "week" to 12, "month" to 12, "year" to 5, "all" to 0)) {
            val s = WireJson.decodeFromJsonElement(com.alenlvovich.triage.feature.tools.Stats.serializer(), Demo.answer("toolStats", args("span" to span, "back" to 0)))
            assertEquals(span, s.span); assertEquals(n, s.at.size); assertEquals(n, s.labels.size); assertEquals(32, s.groups.sumOf { it.rows.size }); assertTrue(s.groups.all { g -> g.rows.all { it.bars.size == n && it.says.size == n && it.name.isNotEmpty() } })
        }
        assertTrue(runCatching { Demo.answer("trash", args("paths" to listOf("x"))) }.isFailure)
    }

    @Test fun putBackWords() {
        assertEquals("Put back", UndoOffer.result(1, 0)); assertEquals("Put back 3 files", UndoOffer.result(3, 0))
        assertTrue(UndoOffer.result(2, 1).startsWith("2 put back. 1 couldn't be"))
    }

    @Test fun driveDecodesInternalKey() {
        val d = WireJson.decodeFromString<Drive>("""{"id":"disk0","name":"APPLE SSD","internal":false,"ssd":true,"size":1e12,"smart":"Verified","level":"good","summary":"Healthy","notes":[],"hours":1200}""")
        assertFalse(d.isInternal)
        assertEquals(1200, d.hours)
    }
}
