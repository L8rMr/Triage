package com.alenlvovich.triage.feature.widgets

import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Vitals
import kotlinx.serialization.Serializable
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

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
    /** Minutes between readings while Triage is closed; 0 = only while it's open. Android's shortest is 15. */
    val refresh: Int = 15,
) {
    val metrics: List<Metric> get() = (spots + List(6) { "nothing" }).take(6).map { Metric.of(it) }
    fun withSpot(spot: Int, m: Metric) = copy(spots = metrics.mapIndexed { i, x -> if (i == spot) m.id else x.id })

    companion object {
        val refreshChoices = listOf(15 to "Every 15 minutes (as often as Android allows)", 30 to "Every 30 minutes",
            60 to "Every hour", 0 to "Only while Triage is open")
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
        Metric.Heart -> if (s.bpm > 120) Tone.Warn else if (s.bpm > 95) Tone.Heat else Tone.Accent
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
        Metric.Apps -> s.top.firstOrNull()?.let { " ${it.cpu.toInt()}%" } ?: ""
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

    /** The header's age: "now", "4 min", "2 h", "3 d"; nothing for the sample. */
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

    /** The one-row widget (the iPhone's lock-screen rectangle). */
    fun strip(s: WidgetSnap) = "CPU ${s.cpu.toInt()}% · Mem ${(s.memFraction * 100).toInt()}% · ${Fmt.bytes(s.diskFree)} free"
}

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
     * One check: does it connect at all? Widgets want a reading on any network (the computer's card reaches it from
     * anywhere); alerts alone only look on Wi-Fi, where a check is cheap, so cellular data and battery are left alone.
     * Battery saver skips everything but a widget that's been stale for over an hour.
     */
    fun shouldConnect(widgets: Boolean, alerts: Boolean, onWiFi: Boolean, powerSave: Boolean, snapAgeSeconds: Double): Boolean {
        val widgetWants = widgets && (!powerSave || snapAgeSeconds > 3600)
        val alertWants = alerts && onWiFi && !powerSave
        return widgetWants || alertWants
    }
}
