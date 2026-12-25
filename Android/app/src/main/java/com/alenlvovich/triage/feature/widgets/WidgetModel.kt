package com.alenlvovich.triage.feature.widgets

import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Vitals
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlinx.serialization.Serializable

// What the home-screen widgets show (WidgetSnap.swift and TriageWidgets.swift on the iPhone), the pure half: the saved
// reading, the readings you can put in each spot, and how each one reads. The Glance views and the Widgets screen
// both draw from here, and the JVM tests check it.

/** The readings a spot can show. Ids are the iPhone's (Metric in TriageWidgets.swift). */
enum class Metric(val id: String, val label: String) {
    Cpu("cpu", "CPU"), Memory("memory", "Memory"), Storage("storage", "Storage"), Battery("battery", "Battery"),
    Network("network", "Network"), Health("health", "Health score"), Uptime("uptime", "Uptime"), Apps("apps", "Busiest app"),
    Temperature("temperature", "Temperature"), Heart("heart", "Heart rate"), None("nothing", "Nothing");

    companion object { fun of(id: String) = entries.firstOrNull { it.id == id } ?: None }
}

/** Which theme color a reading is drawn in (the palette decides the actual color). */
enum class Tone { Accent, Good, Heat, Warn }

@Serializable
data class WidgetSnap(
    /** When the reading was taken (seconds since 1970). */
    val t: Double,
    val mac: String,
    val connected: Boolean,
    val bpm: Double,
    val bpmHistory: List<Double> = emptyList(),
    val cpu: Double,
    val cpuHistory: List<Double> = emptyList(),
    val memUsed: Double,
    val memTotal: Double,
    val pressure: Int? = null,
    val diskFree: Double,
    val diskTotal: Double,
    val netIn: Double = 0.0,
    val netOut: Double = 0.0,
    val battery: Double? = null,
    val charging: Boolean? = null,
    val health: Int? = null,
    val status: String? = null,
    val uptime: Double? = null,
    val thermal: Int? = null,
    val top: List<TopApp> = emptyList(),
    val themeID: String = "vitalos",
    val pc: Boolean = false,
) {
    @Serializable data class TopApp(val name: String, val cpu: Double, val memory: Double)

    val memFraction get() = if (memTotal > 0) memUsed / memTotal else 0.0
    val diskUsedFraction get() = if (diskTotal > 0) 1 - diskFree / diskTotal else 0.0

    /** A reading from the last 10 minutes, from a computer that was there. */
    fun fresh(now: Double) = connected && now - t < 600

    companion object {
        /** The live vitals, trimmed to what a widget needs (system processes left out of the busiest apps). */
        fun of(v: Vitals, mac: String, themeID: String, pc: Boolean, now: Double = System.currentTimeMillis() / 1000.0) = WidgetSnap(
            t = now, mac = mac, connected = true, bpm = v.bpm, bpmHistory = (v.bpmHistory ?: emptyList()).takeLast(60),
            cpu = v.cpu, cpuHistory = (v.cpuHistory ?: emptyList()).takeLast(60), memUsed = v.memUsed, memTotal = v.memTotal,
            pressure = v.pressure, diskFree = v.diskFree, diskTotal = v.diskTotal, netIn = v.netIn ?: 0.0, netOut = v.netOut ?: 0.0,
            battery = v.battery?.percent, charging = v.battery?.charging, health = v.health, status = v.status,
            uptime = v.uptime, thermal = v.thermal,
            top = (v.top ?: emptyList()).filter { it.system != true }.take(5).map { TopApp(it.name, it.cpu, it.memory) },
            themeID = themeID, pc = pc,
        )

        /** What a widget shows before the first reading (drawn faded). */
        val sample = WidgetSnap(
            t = 0.0, mac = "MacBook Air", connected = true, bpm = 72.0,
            bpmHistory = (0 until 60).map { 68 + 10 * sin(it / 5.0) + it % 7 },
            cpu = 18.0, cpuHistory = (0 until 60).map { 12 + 9 * sin(it / 4.0) },
            memUsed = 11.2e9, memTotal = 16e9, pressure = 1, diskFree = 112e9, diskTotal = 494e9,
            netIn = 320_000.0, netOut = 41_000.0, battery = 86.0, charging = false, health = 92, status = "Running easy",
            uptime = 80_000.0, thermal = 0,
            top = listOf(TopApp("Safari", 8.2, 1.4e9), TopApp("Xcode", 5.1, 3.2e9), TopApp("Mail", 1.3, 0.4e9)),
        )
    }
}

/** What the person chose on the Widgets screen. One choice for every Triage widget on the home screen. */
@Serializable
data class WidgetConfig(
    val spots: List<String> = listOf("cpu", "memory", "storage", "network", "battery", "health"),
    /** Large: the status line. */
    val status: Boolean = true,
    /** Large: the busiest apps. */
    val apps: Boolean = true,
    /** Minutes between readings while Triage is closed (5, 15, 30, 60; 0 from older builds = only while it's open). */
    val refresh: Int = 15,
) {
    val metrics: List<Metric> get() = (spots + List(6) { "nothing" }).take(6).map { Metric.of(it) }
    fun withSpot(spot: Int, m: Metric) = copy(spots = metrics.mapIndexed { i, x -> if (i == spot) m.id else x.id })

    companion object {
        /** The iPhone's four (RefreshEvery). Android's shortest background interval is 15 minutes, so 5 runs every 15. */
        val refreshChoices = listOf(5 to "Every 5 minutes (as often as Android allows)", 15 to "Every 15 minutes",
            30 to "Every 30 minutes", 60 to "Every hour")
    }
}

/** How each reading reads: the iPhone widget's title / value / unit / fraction / tint, one for one. */
object Readings {
    /** The spots a widget with [n] places shows: "Nothing" left out, battery only on a computer that has one. */
    fun spots(c: WidgetConfig, n: Int, s: WidgetSnap): List<Metric> =
        c.metrics.take(n).filter { it != Metric.None && !(it == Metric.Battery && s.battery == null) }

    fun title(m: Metric) = when (m) {
        Metric.Heart -> "HEART"; Metric.Cpu -> "CPU"; Metric.Memory -> "MEMORY"; Metric.Storage -> "STORAGE"
        Metric.Battery -> "BATTERY"; Metric.Network -> "NETWORK"; Metric.Health -> "HEALTH"; Metric.Uptime -> "UPTIME"
        Metric.Apps -> "BUSIEST"; Metric.Temperature -> "TEMP"; Metric.None -> ""
    }

    fun tone(m: Metric, s: WidgetSnap): Tone = when (m) {
        Metric.Heart -> when (com.alenlvovich.triage.core.models.Level.ofBpm(s.bpm)) { com.alenlvovich.triage.core.models.Level.Critical -> Tone.Warn; com.alenlvovich.triage.core.models.Level.Elevated -> Tone.Heat; else -> Tone.Accent }
        Metric.Memory -> if ((s.pressure ?: 0) >= 2) Tone.Warn else Tone.Accent
        Metric.Storage -> if (s.diskUsedFraction > 0.9) Tone.Warn else Tone.Accent
        Metric.Battery -> if ((s.battery ?: 100.0) < 20) Tone.Warn else Tone.Good
        Metric.Temperature -> (s.thermal ?: 0).let { if (it >= 2) Tone.Warn else if (it == 1) Tone.Heat else Tone.Good }
        else -> Tone.Accent
    }

    fun value(m: Metric, s: WidgetSnap): String = when (m) {
        Metric.Heart -> "${s.bpm.toInt()}"
        Metric.Cpu -> "${s.cpu.toInt()}"
        Metric.Memory -> "${(s.memFraction * 100).toInt()}"
        Metric.Storage -> Fmt.bytes(s.diskFree)
        Metric.Battery -> "${(s.battery ?: 0.0).toInt()}"
        Metric.Network -> Fmt.bytes(s.netIn + s.netOut)
        Metric.Health -> "${s.health ?: 0}"
        Metric.Uptime -> (s.uptime ?: 0.0).let { if (it > 86_400) "${(it / 86_400).toInt()}d" else "${(it / 3600).toInt()}h" }
        Metric.Apps -> s.top.firstOrNull()?.name ?: "—"
        Metric.Temperature -> listOf("Cool", "Warm", "Hot", "Very hot")[min(max(s.thermal ?: 0, 0), 3)]
        Metric.None -> ""
    }

    fun unit(m: Metric, s: WidgetSnap): String = when (m) {
        Metric.Heart -> " bpm"
        Metric.Cpu, Metric.Memory, Metric.Battery -> "%"
        Metric.Storage -> " free"
        Metric.Network -> "/s"
        Metric.Health -> "/100"
        Metric.Apps -> s.top.firstOrNull()?.let { " ${whole(it.cpu)}%" } ?: ""
        Metric.Uptime, Metric.Temperature, Metric.None -> ""
    }

    /** A thin bar under readings that are a share of something. */
    fun fraction(m: Metric, s: WidgetSnap): Double? = when (m) {
        Metric.Cpu -> s.cpu / 100
        Metric.Memory -> s.memFraction
        Metric.Storage -> s.diskUsedFraction
        Metric.Battery -> (s.battery ?: 0.0) / 100
        Metric.Health -> (s.health ?: 0) / 100.0
        else -> null
    }?.coerceIn(0.0, 1.0)

    /** String(format: "%.0f", x): rounded, not cut off like Int(x). */
    fun whole(x: Double): String = String.format(Locale.US, "%.0f", x)

    /** One busiest-app row's figure (large widget). */
    fun appCpu(a: WidgetSnap.TopApp) = "${whole(a.cpu)}%"

    /** The header's age for Settings' "Last check": "now", "4 min", "2 h", "3 d"; nothing for the sample. */
    fun age(t: Double, now: Double): String {
        if (t <= 0) return ""
        val s = (now - t).coerceAtLeast(0.0)
        return when {
            s < 60 -> "now"
            s < 3600 -> "${(s / 60).toInt()} min"
            s < 86_400 -> "${(s / 3600).toInt()} h"
            else -> "${(s / 86_400).toInt()} d"
        }
    }

    /**
     * The header's time, as SwiftUI's Text(date, style: .relative) writes it: the two largest units, "12 sec",
     * "4 min, 12 sec", "1 hr, 5 min", "2 days, 3 hr". [compact] (the small widget's 48-point slot) keeps the first one.
     */
    fun relative(t: Double, now: Double, compact: Boolean = false): String {
        if (t <= 0) return ""
        val s = (now - t).coerceAtLeast(0.0).toLong()
        val parts = mutableListOf<String>()
        val d = s / 86_400; val h = s % 86_400 / 3600; val m = s % 3600 / 60; val sec = s % 60
        when {
            d > 0 -> { parts += "$d ${if (d == 1L) "day" else "days"}"; if (h > 0) parts += "$h hr" }
            h > 0 -> { parts += "$h hr"; if (m > 0) parts += "$m min" }
            m > 0 -> { parts += "$m min"; if (sec > 0) parts += "$sec sec" }
            else -> parts += "$sec sec"
        }
        return if (compact) parts.first() else parts.joinToString(", ")
    }

    /** The one-row strip a launcher squeezes the big widget into. */
    fun strip(s: WidgetSnap) = "CPU ${s.cpu.toInt()}% · Mem ${(s.memFraction * 100).toInt()}% · ${Fmt.bytes(s.diskFree)} free"

    /** The lock-screen rectangle's two lines under the computer's name. */
    fun lockLine(s: WidgetSnap) = "CPU ${s.cpu.toInt()}% · Mem ${(s.memFraction * 100).toInt()}%"
    fun lockFree(s: WidgetSnap) = "${Fmt.bytes(s.diskFree)} free"

    /** The lock-screen circle: CPU out of 100, and the number in the middle. */
    fun gauge(s: WidgetSnap) = (min(s.cpu, 100.0) / 100).coerceAtLeast(0.0)
    fun gaugeValue(s: WidgetSnap) = "${s.cpu.toInt()}"

    /** Each reading's SF Symbol (symbol(_:) in TriageWidgets.swift), drawn on Android with the nearest Material icon. */
    fun glyph(m: Metric, s: WidgetSnap): Glyph = when (m) {
        Metric.Heart -> Glyph.Ecg; Metric.Cpu -> Glyph.Cpu; Metric.Memory -> Glyph.MemoryChip; Metric.Storage -> Glyph.Drive
        Metric.Battery -> if (s.charging == true) Glyph.BatteryBolt else Glyph.Battery
        Metric.Network -> Glyph.UpDown; Metric.Health -> Glyph.Stethoscope; Metric.Uptime -> Glyph.Clock
        Metric.Apps -> Glyph.Flame; Metric.Temperature -> Glyph.Thermometer; Metric.None -> Glyph.Circle
    }

    /**
     * The tile's number is 18 points and shrinks to 60% to fit one line (.minimumScaleFactor(0.6)). Glance can't scale
     * text to fit, so the size is worked out from how many characters the tile has room for.
     */
    fun valueSize(value: String, unit: String, tileWidthDp: Float, mono: Boolean): Float {
        val perChar = if (mono) 11f else 10.5f          // an 18-point bold digit, about
        val room = (tileWidthDp - 16f - unit.length * 6.5f).coerceAtLeast(1f)
        val fits = room / perChar
        val n = value.length.coerceAtLeast(1)
        return if (n <= fits) 18f else (18f * fits / n).coerceIn(18f * 0.6f, 18f)
    }

    /** The computer's name with an ellipsis when it would push the header's time off the edge (lineLimit(1)). */
    fun fitName(name: String, roomDp: Float): String {
        val max = (roomDp / 6.6f).toInt().coerceAtLeast(3)
        return if (name.length <= max) name else name.take(max - 1).trimEnd() + "…"
    }
}

/** The SF Symbols the iPhone widget uses, by meaning. */
enum class Glyph { Laptop, Cpu, MemoryChip, Drive, Battery, BatteryBolt, UpDown, Stethoscope, Clock, Flame, Thermometer, Ecg, App, Circle }

/** When background readings run (WorkManager). Pure, so the rules are tested. */
object CheckPlan {
    /** Android's shortest periodic interval. */
    const val MIN_MINUTES = 15

    /**
     * Minutes between checks, or null for none. Nothing to do without a computer paired before. Widgets on the home
     * screen ask for their refresh; background alerts ask for the shortest Android allows.
     */
    fun minutes(paired: Boolean, widgets: Boolean, widgetRefresh: Int, alerts: Boolean): Int? {
        if (!paired) return null
        val want = listOfNotNull(
            widgetRefresh.takeIf { widgets && it > 0 },
            MIN_MINUTES.takeIf { alerts },
        ).minOrNull() ?: return null
        return max(MIN_MINUTES, want)
    }

    /**
     * What the widgets on the home screen ask for together: the most eager one wins (TriageWidgets.swift's Provider
     * keeps the shortest). 0 when none wants background readings.
     */
    fun eagerest(refreshes: List<Int>): Int = refreshes.filter { it > 0 }.minOrNull() ?: 0

    /**
     * One check: does it connect at all? Widgets want a reading on any network (the computer's card reaches it from
     * anywhere); alerts look on Wi-Fi, and on mobile data when the computer can be reached from [away].
     * Battery saver skips everything but a widget that's been stale for over an hour.
     */
    fun shouldConnect(widgets: Boolean, alerts: Boolean, onWiFi: Boolean, powerSave: Boolean, snapAgeSeconds: Double, away: Boolean = false): Boolean {
        val widgetWants = widgets && (!powerSave || snapAgeSeconds > 3600)
        val alertWants = alerts && (onWiFi || away) && !powerSave
        return widgetWants || alertWants
    }
}
