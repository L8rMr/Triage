package com.alenlvovich.triage.feature

import com.alenlvovich.triage.core.models.AppInfo
import com.alenlvovich.triage.core.models.Battery
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.feature.alerts.AlertHistory
import com.alenlvovich.triage.feature.alerts.AlertKind
import com.alenlvovich.triage.feature.alerts.ReceivedAlert
import com.alenlvovich.triage.feature.settings.Updates
import com.alenlvovich.triage.feature.settings.UpdateInstaller
import com.alenlvovich.triage.feature.widgets.CheckPlan
import com.alenlvovich.triage.feature.widgets.Glyph
import com.alenlvovich.triage.feature.widgets.Metric
import com.alenlvovich.triage.feature.widgets.Readings
import com.alenlvovich.triage.feature.widgets.Tone
import com.alenlvovich.triage.feature.widgets.WidgetConfig
import com.alenlvovich.triage.feature.widgets.WidgetSnap
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private fun json(s: String): JsonObject = WireJson.parseToJsonElement(s).jsonObject

/** An "alert" push as AIAlerts.swift / AiAlerts.cs send it, and what this phone keeps of it. */
class AlertTest {
    @Test fun alertsYouPick() {
        val a = ReceivedAlert.from(json("""{"id":"watch-disk-1f2e","title":"Only 4.2 GB of space left","message":"x","computer":"Lich"}"""), "Lich")
        assertEquals(AlertKind.Computer, a.kind)
        assertEquals(com.alenlvovich.triage.feature.alerts.AlertPage.Space, com.alenlvovich.triage.feature.alerts.AlertPage.of(a.id))
        assertEquals(com.alenlvovich.triage.feature.alerts.AlertPage.Apps, com.alenlvovich.triage.feature.alerts.AlertPage.of("watch-cpu-1"))
        assertNull(com.alenlvovich.triage.feature.alerts.AlertPage.of("alert-1"))
        // reached twice (over the link, and by push once the internet is back): kept once
        assertEquals(1, AlertHistory.add(AlertHistory.add(emptyList(), a), a.copy(message = "At 3:02 PM: x")).size)
        val r = WireJson.decodeFromString(com.alenlvovich.triage.feature.tools.ReportRow.serializer(), """{"id":"cpu","title":"The processor is busy","sub":"","value":"","tone":"plain","on":true,"flip":"on:cpu:0","picks":[{"label":"Over","value":"90%","options":[{"id":"limit:cpu:90","label":"90%"}]}]}""")
        assertTrue(r.on == true && r.picks.single().options.single().id == "limit:cpu:90")
    }

    @Test fun questionsSayHowTheyEnded() {
        fun q(id: String, at: Double) = ReceivedAlert(id, "Claude Code wants to run a command", "x", "Studio", at = at)
        var l = listOf(q("ask-p-1", 9000.0), q("ask-p-2", 1000.0), q("ask-p-3", 9000.0).copy(computer = "Lich"), q("watch-disk-1", 1000.0))
        l = AlertHistory.settle(l, "ask-p-1", "approved")
        l = AlertHistory.settle(l, "ask-p-1", "elsewhere")          // the first answer stands
        assertEquals("You approved it · now", l[0].line("now"))
        l = AlertHistory.still(l, emptySet(), "Studio", 10_000.0)
        assertEquals("over", l[1].end); assertNull(l[2].end); assertNull(l[3].end)
        assertEquals("elsewhere", AlertHistory.still(listOf(q("ask-p-9", 9900.0).copy(told = true)), emptySet(), "Studio", 10_000.0)[0].end)
        assertEquals("over", AlertHistory.still(listOf(q("ask-p-9", 9900.0).copy(told = false)), emptySet(), "Studio", 10_000.0)[0].end)      // nobody said when it was asked
        assertNull(AlertHistory.still(listOf(q("ask-p-9", 9900.0)), setOf("ask-p-9"), "Studio", 10_000.0)[0].end)
    }

    @Test fun kindsFollowTheTitleTheComputerBuilt() {
        assertEquals(AlertKind.Claude, AlertKind.of("Claude Code needs you", "Waiting at a sign-in"))
        assertEquals(AlertKind.Codex, AlertKind.of("Codex needs you", "Approve the command"))
        assertEquals(AlertKind.Codex, AlertKind.of("ChatGPT needs you", "x"))
        assertEquals(AlertKind.Gemini, AlertKind.of("Gemini CLI needs you", "x"))
        assertEquals(AlertKind.Cursor, AlertKind.of("Cursor needs you", "x"))
        assertEquals(AlertKind.Other, AlertKind.of("Your AI needs you", "x"))
        assertEquals(AlertKind.Other, AlertKind.of("Deploy finished", "x"))
        assertEquals(AlertKind.Test, AlertKind.of("Test from Triage", "This is what it looks like when your AI needs you."))
        assertEquals(AlertKind.Held, AlertKind.of("Claude Code needs you", "(held during quiet hours) Sign in to GitHub"))
        // every kind has its own channel id
        assertEquals(AlertKind.entries.size, AlertKind.entries.map { it.channel }.toSet().size)
    }

    @Test fun readsTheBodyLikeTheIPhone() {
        val a = ReceivedAlert.from(json("""{"id":"alert-1","title":"Claude Code needs you","message":"(held during quiet hours) Sign in","computer":"Studio","macID":"M1","os":"mac","at":1700000000.5}"""), "link name")
        assertEquals("alert-1", a.id)
        assertEquals("Studio", a.computer)
        assertEquals("Sign in", a.text)
        assertEquals("Claude Code", a.from)
        assertEquals(1700000000.5, a.at, 0.0)
        assertEquals(AlertKind.Held, a.kind)
        assertFalse(a.read)
    }

    @Test fun missingFieldsGetTheIPhoneDefaults() {
        val a = ReceivedAlert.from(json("""{"message":"hi","os":"windows"}"""), "Gaming PC", now = 42.0)
        assertEquals("Your AI needs you", a.title)
        assertEquals("Gaming PC", a.computer)
        assertEquals(42.0, a.at, 0.0)
        assertTrue(a.id.isNotEmpty())
        assertTrue(a.isPC)
        assertNull(a.from)
    }

    @Test fun historyIsNewestFirstDedupedAndCapped() {
        fun a(id: String, at: Double) = ReceivedAlert(id, "t", "m", "Mac", at = at)
        var l = emptyList<ReceivedAlert>()
        l = AlertHistory.add(l, a("1", 10.0))
        l = AlertHistory.add(l, a("2", 20.0))
        l = AlertHistory.add(l, a("1", 10.0))
        assertEquals(listOf("2", "1"), l.map { it.id })
        for (i in 0 until 80) l = AlertHistory.add(l, a("x$i", 100.0 + i))
        assertEquals(AlertHistory.CAP, l.size)
        assertEquals("x79", l.first().id)
        assertEquals(AlertHistory.CAP, AlertHistory.unread(l))
        l = AlertHistory.markRead(l, "x79")
        assertEquals(AlertHistory.CAP - 1, AlertHistory.unread(l))
        assertEquals(0, AlertHistory.unread(AlertHistory.markAllRead(l)))
        assertEquals(AlertHistory.CAP - 1, AlertHistory.remove(l, "x79").size)
    }

    @Test fun sectionsAndAges() {
        val day = 86_400.0
        val now = 10 * day + 3600          // 01:00 UTC on day 10
        assertEquals("Today", AlertHistory.section(10 * day + 60, now, 0))
        assertEquals("Yesterday", AlertHistory.section(9 * day + 80_000, now, 0))
        assertEquals("Earlier", AlertHistory.section(8 * day, now, 0))
        // five hours west of UTC it's still the evening before
        assertEquals("Today", AlertHistory.section(9 * day + 80_000, now, -5 * 3600))
        assertEquals("now", AlertHistory.ago(now - 5, now))
        assertEquals("4 min ago", AlertHistory.ago(now - 240, now))
        assertEquals("3 h ago", AlertHistory.ago(now - 3 * 3600, now))
        assertEquals("2 d ago", AlertHistory.ago(now - 2 * day, now))
    }

    @Test fun historySurvivesTheStore() {
        val a = ReceivedAlert("i", "Codex needs you", "go", "Mac", "M", "mac", 5.0, read = true)
        val s = WireJson.encodeToString(ReceivedAlert.serializer(), a)
        assertEquals(a, WireJson.decodeFromString(ReceivedAlert.serializer(), s))
    }
}

/** The widgets read exactly like TriageWidgets.swift. */
class WidgetTest {
    private val s = WidgetSnap.sample

    @Test fun valuesAndUnits() {
        assertEquals("18", Readings.value(Metric.Cpu, s)); assertEquals("%", Readings.unit(Metric.Cpu, s))
        assertEquals("70", Readings.value(Metric.Memory, s))
        assertEquals("112 GB", Readings.value(Metric.Storage, s)); assertEquals(" free", Readings.unit(Metric.Storage, s))
        assertEquals("72", Readings.value(Metric.Heart, s)); assertEquals(" bpm", Readings.unit(Metric.Heart, s))
        assertEquals("92", Readings.value(Metric.Health, s)); assertEquals("/100", Readings.unit(Metric.Health, s))
        assertEquals("22h", Readings.value(Metric.Uptime, s))
        assertEquals("3d", Readings.value(Metric.Uptime, s.copy(uptime = 3.5 * 86_400)))
        assertEquals("Safari", Readings.value(Metric.Apps, s)); assertEquals(" 8%", Readings.unit(Metric.Apps, s))
        assertEquals("Cool", Readings.value(Metric.Temperature, s))
        assertEquals("Very hot", Readings.value(Metric.Temperature, s.copy(thermal = 9)))
        assertEquals("361 KB", Readings.value(Metric.Network, s)); assertEquals("/s", Readings.unit(Metric.Network, s))
        assertEquals("—", Readings.value(Metric.Apps, s.copy(top = emptyList())))
    }

    @Test fun fractionsAndTones() {
        assertEquals(0.18, Readings.fraction(Metric.Cpu, s)!!, 1e-9)
        assertEquals(1 - 112.0 / 494, Readings.fraction(Metric.Storage, s)!!, 1e-9)
        assertNull(Readings.fraction(Metric.Network, s))
        assertEquals(1.0, Readings.fraction(Metric.Cpu, s.copy(cpu = 250.0))!!, 0.0)
        assertEquals(Tone.Accent, Readings.tone(Metric.Heart, s))
        assertEquals(Tone.Heat, Readings.tone(Metric.Heart, s.copy(bpm = 100.0)))
        assertEquals(Tone.Heat, Readings.tone(Metric.Heart, s.copy(bpm = 139.0))); assertEquals(Tone.Warn, Readings.tone(Metric.Heart, s.copy(bpm = 140.0)))
        assertEquals(Tone.Warn, Readings.tone(Metric.Memory, s.copy(pressure = 2)))
        assertEquals(Tone.Warn, Readings.tone(Metric.Storage, s.copy(diskFree = 10e9)))
        assertEquals(Tone.Warn, Readings.tone(Metric.Battery, s.copy(battery = 12.0)))
        assertEquals(Tone.Heat, Readings.tone(Metric.Temperature, s.copy(thermal = 1)))
    }

    @Test fun spotsSkipNothingAndAMissingBattery() {
        val c = WidgetConfig(spots = listOf("cpu", "nothing", "battery", "bogus"))
        assertEquals(6, c.metrics.size)
        assertEquals(listOf(Metric.Cpu, Metric.Battery), Readings.spots(c, 6, s))
        assertEquals(listOf(Metric.Cpu), Readings.spots(c, 6, s.copy(battery = null)))
        assertEquals(listOf(Metric.Cpu), Readings.spots(c, 2, s))
        assertEquals(Metric.Heart, c.withSpot(1, Metric.Heart).metrics[1])
        assertEquals(Metric.Cpu, Metric.of("cpu")); assertEquals(Metric.None, Metric.of("?"))
        // the defaults are the iPhone's
        assertEquals(listOf(Metric.Cpu, Metric.Memory, Metric.Storage, Metric.Network, Metric.Battery, Metric.Health), WidgetConfig().metrics)
    }

    @Test fun snapFromVitalsLeavesSystemAppsOut() {
        val v = Vitals(t = 1.0, bpm = 80.0, cpu = 30.0, memUsed = 4e9, memTotal = 8e9, diskFree = 1e9, diskTotal = 2e9,
            top = listOf(AppInfo("1", "kernel_task", 9.0, 1e8, system = true), AppInfo("2", "Safari", 5.0, 1e9)),
            battery = Battery(55.0, charging = true, onAC = true), bpmHistory = List(100) { it.toDouble() })
        val w = WidgetSnap.of(v, "Studio", "aqua", pc = false, now = 1000.0)
        assertEquals(listOf("Safari"), w.top.map { it.name })
        assertEquals(60, w.bpmHistory.size)
        assertEquals(99.0, w.bpmHistory.last(), 0.0)
        assertEquals(55.0, w.battery!!, 0.0)
        assertEquals(true, w.charging)
        assertEquals("aqua", w.themeID)
        assertTrue(w.fresh(1500.0))
        assertFalse(w.fresh(1700.0))
        assertFalse(w.copy(connected = false).fresh(1001.0))
        assertEquals(w, WireJson.decodeFromString(WidgetSnap.serializer(), WireJson.encodeToString(WidgetSnap.serializer(), w)))
    }

    @Test fun stripAndAge() {
        assertEquals("CPU 18% · Mem 70% · 112 GB free", Readings.strip(s))
        assertEquals("", Readings.age(0.0, 100.0))
        assertEquals("now", Readings.age(90.0, 100.0))
        assertEquals("5 min", Readings.age(0.5, 300.5))
    }

    @Test fun relativeTimeReadsLikeSwiftUI() {
        assertEquals("", Readings.relative(0.0, 100.0))
        assertEquals("0 sec", Readings.relative(100.0, 100.0))
        assertEquals("12 sec", Readings.relative(100.0, 112.0))
        assertEquals("4 min, 12 sec", Readings.relative(100.0, 352.0))
        assertEquals("4 min", Readings.relative(100.0, 340.0))
        assertEquals("1 hr, 5 min", Readings.relative(0.5, 3900.5))
        assertEquals("1 day, 3 hr", Readings.relative(1.0, 1.0 + 86_400 + 3 * 3600 + 59))
        assertEquals("2 days", Readings.relative(1.0, 1.0 + 2 * 86_400))
        // the small widget's narrow slot keeps the first unit
        assertEquals("4 min", Readings.relative(100.0, 352.0, compact = true))
        // a clock that's a little behind the computer's never reads negative
        assertEquals("0 sec", Readings.relative(200.0, 100.0))
    }

    @Test fun percentagesRoundLikeStringFormat() {
        assertEquals("9", Readings.whole(8.6))
        assertEquals("8", Readings.whole(8.2))
        assertEquals(" 9%", Readings.unit(Metric.Apps, s.copy(top = listOf(WidgetSnap.TopApp("Chrome", 8.6, 1e9)))))
        assertEquals("8%", Readings.appCpu(s.top[0]))
        assertEquals("5%", Readings.appCpu(s.top[1]))
        assertEquals("1%", Readings.appCpu(s.top[2]))
        // whole numbers elsewhere are cut off, like Int(x) on the iPhone
        assertEquals("18", Readings.value(Metric.Cpu, s.copy(cpu = 18.9)))
    }

    @Test fun lockScreenWidgets() {
        assertEquals("CPU 18% · Mem 70%", Readings.lockLine(s))
        assertEquals("112 GB free", Readings.lockFree(s))
        assertEquals(0.18, Readings.gauge(s), 1e-9)
        assertEquals(1.0, Readings.gauge(s.copy(cpu = 400.0)), 0.0)
        assertEquals(0.0, Readings.gauge(s.copy(cpu = -3.0)), 0.0)
        assertEquals("18", Readings.gaugeValue(s))
    }

    @Test fun glyphsFollowTheSymbols() {
        assertEquals(Glyph.Battery, Readings.glyph(Metric.Battery, s))
        assertEquals(Glyph.BatteryBolt, Readings.glyph(Metric.Battery, s.copy(charging = true)))
        assertEquals(Glyph.Ecg, Readings.glyph(Metric.Heart, s))
        assertEquals(Glyph.Cpu, Readings.glyph(Metric.Cpu, s))
        assertEquals(Glyph.MemoryChip, Readings.glyph(Metric.Memory, s))
        assertEquals(Glyph.UpDown, Readings.glyph(Metric.Network, s))
        assertEquals(Glyph.Flame, Readings.glyph(Metric.Apps, s))
        assertEquals(Glyph.Thermometer, Readings.glyph(Metric.Temperature, s))
    }

    @Test fun valuesShrinkToFitButNotPastSixtyPercent() {
        assertEquals(18f, Readings.valueSize("18", "%", 120f, mono = false), 0f)
        assertEquals(18f, Readings.valueSize("112 GB", " free", 120f, mono = false), 0f)
        val long = Readings.valueSize("Google Chrome Helper", " 12%", 120f, mono = false)
        assertTrue(long < 18f)
        assertEquals(18f * 0.6f, long, 0.01f)
        val mid = Readings.valueSize("Activity Mon", " 3%", 150f, mono = false)
        assertTrue(mid in (18f * 0.6f)..18f)
    }

    @Test fun longNamesGetAnEllipsis() {
        assertEquals("MacBook Air", Readings.fitName("MacBook Air", 200f))
        val cut = Readings.fitName("Alen's MacBook Pro (Work)", 66f)
        assertEquals(10, cut.length)
        assertTrue(cut.endsWith("…"))
        assertEquals(3, Readings.fitName("Studio Display", 1f).length)
    }

    @Test fun refreshChoicesAreTheIPhones() {
        assertEquals(listOf(5, 15, 30, 60), WidgetConfig.refreshChoices.map { it.first })
        assertEquals("Every 5 minutes (as often as Android allows)", WidgetConfig.refreshChoices[0].second)
        assertEquals(15, WidgetConfig().refresh)
    }
}

/** When the background check runs. */
class CheckPlanTest {
    @Test fun minutes() {
        assertNull(CheckPlan.minutes(paired = false, widgets = true, widgetRefresh = 15, alerts = true))
        assertNull(CheckPlan.minutes(paired = true, widgets = false, widgetRefresh = 15, alerts = false))
        assertNull(CheckPlan.minutes(paired = true, widgets = true, widgetRefresh = 0, alerts = false))
        assertEquals(60, CheckPlan.minutes(paired = true, widgets = true, widgetRefresh = 60, alerts = false))
        assertEquals(15, CheckPlan.minutes(paired = true, widgets = true, widgetRefresh = 60, alerts = true))
        assertEquals(15, CheckPlan.minutes(paired = true, widgets = false, widgetRefresh = 60, alerts = true))
        assertEquals(15, CheckPlan.minutes(paired = true, widgets = true, widgetRefresh = 5, alerts = false))
    }

    @Test fun theMostEagerWidgetWins() {
        assertEquals(0, CheckPlan.eagerest(emptyList()))
        assertEquals(0, CheckPlan.eagerest(listOf(0, 0)))
        assertEquals(30, CheckPlan.eagerest(listOf(60, 30, 0)))
        assertEquals(5, CheckPlan.eagerest(listOf(60, 5, 15)))
        assertEquals(15, CheckPlan.minutes(paired = true, widgets = true, widgetRefresh = CheckPlan.eagerest(listOf(60, 5)), alerts = false))
    }

    @Test fun connectOnlyWhenItsWorthIt() {
        assertTrue(CheckPlan.shouldConnect(widgets = true, alerts = false, onWiFi = false, powerSave = false, snapAgeSeconds = 0.0))
        assertFalse(CheckPlan.shouldConnect(widgets = false, alerts = true, onWiFi = false, powerSave = false, snapAgeSeconds = 0.0))
        assertTrue(CheckPlan.shouldConnect(widgets = false, alerts = true, onWiFi = true, powerSave = false, snapAgeSeconds = 0.0))
        assertTrue(CheckPlan.shouldConnect(widgets = false, alerts = true, onWiFi = false, powerSave = false, snapAgeSeconds = 0.0, away = true))
        assertFalse(CheckPlan.shouldConnect(widgets = false, alerts = true, onWiFi = false, powerSave = true, snapAgeSeconds = 0.0, away = true))
        assertFalse(CheckPlan.shouldConnect(widgets = false, alerts = true, onWiFi = true, powerSave = true, snapAgeSeconds = 0.0))
        assertFalse(CheckPlan.shouldConnect(widgets = true, alerts = false, onWiFi = true, powerSave = true, snapAgeSeconds = 600.0))
        assertTrue(CheckPlan.shouldConnect(widgets = true, alerts = false, onWiFi = true, powerSave = true, snapAgeSeconds = 7200.0))
    }
}

/** The sideload update check against GitHub's release JSON. */
class UpdatesTest {
    private val release = """{"tag_name":"android-latest","target_commitish":"0123456789abcdef0123456789abcdef01234567",
        "body":"Built from 0123456789abcdef0123456789abcdef01234567","published_at":"2026-12-06T18:00:00Z",
        "assets":[{"name":"version.txt","browser_download_url":"https://x/version.txt"},{"name":"Triage.apk","browser_download_url":"https://x/Triage.apk"}]}"""

    @Test fun parsesTheRelease() {
        val l = Updates.parse(release)!!
        assertEquals("0123456789abcdef0123456789abcdef01234567", l.sha)
        assertEquals("https://x/Triage.apk", l.apk)
        assertNull(l.code)
        assertEquals(57, Updates.parse(release.replace("\"body\":\"Built from", "\"body\":\"versionCode 57 · Built from"))!!.code)
        assertNull(Updates.parse("""{"message":"Not Found"}"""))
        assertNull(Updates.parse("not json"))
    }

    @Test fun shaFromVersionName() {
        assertEquals("abc1234", Updates.shaOf("1.4 · abc1234"))
        assertNull(Updates.shaOf("1.4 · local"))
        assertNull(Updates.shaOf("1.4"))
    }

    @Test fun newer() {
        val l = Updates.parse(release)!!
        val before = java.time.Instant.parse("2026-12-06T12:00:00Z").epochSecond
        val after = java.time.Instant.parse("2026-12-06T20:00:00Z").epochSecond
        assertTrue(Updates.isNewer(l, 10, "fedcba9", before))
        assertFalse(Updates.isNewer(l, 10, "0123456", before))          // this very build
        assertFalse(Updates.isNewer(l, 10, "fedcba9", after))           // built after it was published
        assertTrue(Updates.isNewer(l, 10, null, before))                // a local build
        assertTrue(Updates.isNewer(l.copy(code = 11), 10, "0123456", after))
        assertFalse(Updates.isNewer(l.copy(code = 10), 10, "fedcba9", before))
    }

    @Test fun updateDownloadsOnlyFromGitHub() {
        assertTrue(UpdateInstaller.trustedUrl("https://github.com/L8rMr/Triage/releases/download/android-beta/Triage-beta.apk"))
        // the asset hosts only as where GitHub redirects to, never as the URL handed in
        assertFalse(UpdateInstaller.trustedUrl("https://release-assets.githubusercontent.com/github-production-release-asset/1/abc"))
        assertFalse(UpdateInstaller.trustedUrl("https://github.com/L8rMr/OtherRepo/releases/download/x/Triage.apk"))
        assertFalse(UpdateInstaller.trustedUrl("http://github.com/L8rMr/Triage/releases/download/android-beta/Triage-beta.apk"))
        assertFalse(UpdateInstaller.trustedUrl("https://github.com/someone/else/releases/download/x/Triage.apk"))
        assertFalse(UpdateInstaller.trustedUrl("https://github.com.evil.example/L8rMr/Triage.apk"))
        assertFalse(UpdateInstaller.trustedUrl("not a url"))
    }
}
