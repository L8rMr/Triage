package com.alenlvovich.triage.feature.home

import com.alenlvovich.triage.core.models.Battery
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.core.models.Vitals
import java.time.Instant
import java.time.LocalDate
import java.time.Period
import java.time.ZoneId

// Home's words and numbers, kept out of the UI so they can be tested (HomeScreen.swift).

object HomeText {
    /** "Good morning, Alen" (first word of the computer's user name). */
    fun greeting(hour: Int, user: String?): String {
        val name = (user ?: "").trim().split(" ").firstOrNull().orEmpty()
        val part = if (hour < 5) "Good evening" else if (hour < 12) "Good morning" else if (hour < 17) "Good afternoon" else "Good evening"
        return if (name.isEmpty()) part else "$part, $name"
    }

    /** One plain sentence: what needs you, or how it's doing (HomeWords in Rules.swift). [busy]: the app behind it, "" when unknown. */
    fun sentence(name: String, needs: Int, connected: Boolean, reading: Boolean, busy: String?): String = when {
        needs > 0 -> if (needs == 1) "1 thing needs you." else "$needs things need you."
        !reading -> "Checking on $name…"
        !connected -> "$name isn't connected right now."
        busy != null -> if (busy.isEmpty()) "$name is on and busy." else "$name is busy with $busy."
        else -> "$name is on and doing well."
    }

    /** The app behind a busy computer; null when it isn't busy. */
    fun busyWith(v: Vitals?): String? = v?.factors.orEmpty().maxByOrNull { it.stress }?.takeIf { it.stress >= 0.75 }?.let { it.cause ?: "" }

    /** The three words for a heart rate, the same in every theme and on every device: under 100, 100 to 139, 140 and up. */
    fun pulse(bpm: Double) = when (Level.ofBpm(Math.round(bpm).toDouble())) { Level.Normal -> "Calm"; Level.Elevated -> "Busy"; Level.Critical -> "Working hard" }

    /** "23 of 36 GB": whole numbers, one unit. */
    fun memory(used: Double, total: Double): String { val g = 1_073_741_824.0; return "${Math.round(used / g)} of ${Math.round(total / g)} GB" }

    /** SwiftUI's relative style: "12 sec", "3 min", "2 hr, 5 min", "2 days, 3 hr". */
    fun ago(seconds: Double): String {
        val s = maxOf(0L, seconds.toLong())
        val d = s / 86_400; val h = (s % 86_400) / 3600; val m = (s % 3600) / 60; val sec = s % 60
        return when {
            d > 0 -> "${d} day${if (d == 1L) "" else "s"}" + if (h > 0) ", $h hr" else ""
            h > 0 -> "$h hr" + if (m > 0) ", $m min" else ""
            m > 0 -> "$m min" + if (sec > 0) ", $sec sec" else ""
            else -> "$sec sec"
        }
    }

    /** "3y 4m old" from the setup date. */
    fun age(setup: Double, now: Double, zone: ZoneId = ZoneId.systemDefault()): String {
        val from = Instant.ofEpochMilli((setup * 1000).toLong()).atZone(zone).toLocalDate()
        val to = Instant.ofEpochMilli((now * 1000).toLong()).atZone(zone).toLocalDate()
        val p = if (from.isAfter(to)) Period.ZERO else Period.between(from, to)
        return "${p.years}y ${p.months}m old"
    }

    fun restartAdvice(upSeconds: Double) = if (upSeconds > 14 * 86_400) "A restart would freshen things up." else "Fresh enough. No restart needed."

    /** "Charging · health 92% · 312 cycles". */
    fun batteryLine(b: Battery, capital: Boolean = false): String = listOfNotNull(
        if (b.charging) "Charging" else if (b.onAC) "Plugged in" else "On battery",
        b.health?.takeIf { it > 0 }?.let { (if (capital) "Health" else "health") + " ${it.toInt()}%" },
        b.cycles?.takeIf { it > 0 }?.let { "$it cycles" },
    ).joinToString(" · ")

    fun batteryLow(b: Battery) = b.percent < 20 && !b.onAC

    /** Where Home and Heart speak up: the mark on each bar. */
    const val DISK_MARK = 0.9; const val MEMORY_MARK = 0.9; const val BATTERY_MARK = 0.2

    /** A level turns amber, then red, only when there's something to do about it. */
    fun diskStress(v: Vitals) = if (v.diskFreeFraction <= 0.05) 1.0 else if (v.diskFreeFraction <= 0.1) 0.65 else 0.0
    fun memStress(v: Vitals) = if (v.memFraction >= 0.95) 1.0 else if (v.memFraction >= 0.9) 0.65 else 0.0
    fun batteryStress(b: Battery) = if (b.onAC) 0.0 else if (b.percent < 10) 1.0 else if (b.percent < 20) 0.65 else 0.0

    /** The busiest apps of the week (not the system), and the system's own share. */
    fun hungry(g: Glance): Pair<List<Glance.Hungry>, Glance.Hungry?> = g.hungry.filter { it.system != true } to g.hungry.firstOrNull { it.system == true }

    /** The one thing on the computer worth doing something about, for the top of Home. Null when all is well. */
    sealed interface Attention {
        data class Disk(val usedPercent: Int) : Attention
        data class Memory(val app: String?) : Attention
        data class Battery(val percent: Int) : Attention
    }
    fun attention(diskUsed: Double, memUsed: Double, topApp: String?, battery: Double?, onPower: Boolean): Attention? = when {
        battery != null && !onPower && battery <= 10 -> Attention.Battery(battery.toInt())
        diskUsed >= 0.9 -> Attention.Disk((diskUsed * 100).toInt())
        memUsed >= 0.9 -> Attention.Memory(topApp)
        else -> null
    }

    /** Tiles per row for a width in dp. */
    fun columns(widthDp: Float) = if (widthDp > 1000) 3 else if (widthDp > 640) 2 else 1

    /** Day labels for today. */
    fun today(): LocalDate = LocalDate.now()
}
