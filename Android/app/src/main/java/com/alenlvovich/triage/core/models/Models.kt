package com.alenlvovich.triage.core.models

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.decodeFromJsonElement
import java.text.DecimalFormat
import kotlin.math.roundToInt

// The computer's messages, as Models.swift decodes them. Field names are the wire's; unknown fields are ignored so a
// newer computer never breaks an older phone.

val WireJson = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    coerceInputValues = true
    isLenient = true
    encodeDefaults = false
}

/** Decode a reply body (or any JSON) into a model; null when it doesn't fit (decode<T>() in Link.swift). */
inline fun <reified T> JsonElement.decodeOrNull(): T? = runCatching { WireJson.decodeFromJsonElement<T>(this) }.getOrNull()

@Serializable
data class MacInfo(
    val name: String = "",
    val model: String? = null,
    val chip: String? = null,
    val os: String? = null,
    val boot: Double? = null,
    val setup: Double? = null,
    val memTotal: Double? = null,
    val home: String? = null,
    val user: String? = null,
)

@Serializable
data class Factor(
    val id: String,
    val channel: String,
    val label: String,
    val stress: Double,
    val reading: String,
    val cause: String? = null,
)

@Serializable
data class Battery(
    val percent: Double,
    val charging: Boolean,
    val onAC: Boolean,
    val minutesLeft: Int? = null,
    val cycles: Int? = null,
    val health: Double? = null,
)

/** One process inside an app's row (appProcesses). */
@Serializable
data class ProcInfo(
    val pid: Int,
    val name: String,
    val title: String? = null,
    val cpu: Double = 0.0,
    val memory: Double = 0.0,
    val critical: Boolean? = null,
)

@Serializable
data class AppInfo(
    val id: String,
    val name: String,
    val cpu: Double,
    val memory: Double,
    val processes: Int? = null,
    val system: Boolean? = null,
    val bundle: String? = null,
)

@Serializable
data class Vitals(
    val t: Double = 0.0,
    val bpm: Double = 0.0,
    val bpmHistory: List<Double>? = null,
    val cpu: Double = 0.0,
    val cpuHistory: List<Double>? = null,
    val memUsed: Double = 0.0,
    val memTotal: Double = 0.0,
    val swap: Double? = null,
    val pressure: Int? = null,
    val netIn: Double? = null,
    val netOut: Double? = null,
    val diskFree: Double = 0.0,
    val diskTotal: Double = 0.0,
    val thermal: Int? = null,
    val uptime: Double? = null,
    val keepAwake: Boolean? = null,
    val top: List<AppInfo>? = null,
    val health: Int? = null,
    val status: String? = null,
    val factors: List<Factor>? = null,
    val battery: Battery? = null,
) {
    val memFraction get() = if (memTotal > 0) memUsed / memTotal else 0.0
    val diskFreeFraction get() = if (diskTotal > 0) diskFree / diskTotal else 0.0
}

@Serializable
data class FileEntry(
    val name: String,
    val path: String,
    val dir: Boolean? = null,
    val size: Double? = null,
    val modified: Double? = null,
    val used: Double? = null,
    val type: String? = null,
    val trashable: Boolean? = null,
) {
    val id get() = path
    val isDir get() = dir ?: (type == "public.folder")
    val ext get() = name.substringAfterLast('.', "").lowercase()
    /** The name as Windows' own File Explorer shows it: shortcuts (.lnk) and web links (.url) without the ending. */
    val shown get() = if (!isDir && ext in setOf("lnk", "url")) name.substringBeforeLast('.') else name

    /** Which kind of icon (the iPhone's SF Symbol names, so feature screens can map them the same way). */
    val symbol: String get() {
        if (isDir) return "folder.fill"
        val t = type ?: ""
        return when {
            "image" in t || ext in setOf("png", "jpg", "jpeg", "heic", "gif", "webp") -> "photo"
            "movie" in t || "video" in t || ext in setOf("mov", "mp4", "mkv", "avi") -> "film"
            "audio" in t || ext in setOf("mp3", "m4a", "wav", "flac") -> "waveform"
            "pdf" in t || ext == "pdf" -> "doc.richtext"
            ext == "lnk" -> "app.shortcut"                        // a Windows shortcut, usually to a program
            ext == "url" -> "globe.link"                          // a Windows web link
            "application" in t || ext in setOf("app", "exe", "msi") -> "app.dashed"
            ext in setOf("zip", "dmg", "pkg", "gz", "tar") -> "shippingbox"
            ext in setOf("swift", "js", "ts", "py", "json", "sh") -> "chevron.left.forwardslash.chevron.right"
            else -> "doc"
        }
    }
}

/** A Mac still on the old build calls the app by its old name. */
object OldName : KSerializer<String> {
    override val descriptor: SerialDescriptor = kotlinx.serialization.descriptors.PrimitiveSerialDescriptor("OldName", kotlinx.serialization.descriptors.PrimitiveKind.STRING)
    override fun deserialize(decoder: Decoder): String = decoder.decodeString().let { if (it == "VitalOS") "Triage" else it }
    override fun serialize(encoder: Encoder, value: String) = encoder.encodeString(value)
}

@Serializable
data class Glance(
    val todayTotal: Double = 0.0,
    val today: List<Span> = emptyList(),
    val week: List<Day> = emptyList(),
    val heart: List<Beat> = emptyList(),
    val heartAvg: Double = 0.0,
    val heartPeak: Double = 0.0,
    val beats: Double? = null,
    val hungry: List<Hungry> = emptyList(),
    val boot: Double? = null,
    val setup: Double? = null,
    val model: String? = null,
    val chip: String? = null,
    val os: String? = null,
    val memTotal: Double? = null,
) {
    @Serializable data class Span(val id: String, val name: String, val secs: Double)
    @Serializable data class Day(val label: String, val secs: Double)
    @Serializable data class Beat(val t: Double, val bpm: Double)
    @Serializable data class Hungry(@Serializable(with = OldName::class) val name: String, val share: Double, val system: Boolean? = null)
}

@Serializable
data class SpaceTarget(
    val id: String,
    val title: String,
    val detail: String,
    val symbol: String,
    val safe: Boolean,
    val size: Double,
    val count: Int,
    val parts: List<Part> = emptyList(),
) {
    @Serializable data class Part(val path: String, val name: String, val size: Double)
}

@Serializable
data class Clip(
    val id: String,
    val kind: String,
    val text: String,
    val date: Double,
    val source: String? = null,
    val pinned: Boolean? = null,
)

@Serializable
data class Place(val name: String, val path: String, val symbol: String)

/** Same three states as the Mac: normal, elevated, critical. */
enum class Level { Normal, Elevated, Critical;
    companion object {
        fun of(stress: Double) = if (stress < 0.45) Normal else if (stress < 0.75) Elevated else Critical
        fun ofBpm(bpm: Double) = if (bpm < 100) Normal else if (bpm < 140) Elevated else Critical
    }
}

object Fmt {
    /** ByteCountFormatter's .file style: decimal units, "12.3 GB". */
    fun bytes(v: Double): String {
        if (v < 1000) return "${v.toLong()} bytes"
        val units = listOf("KB", "MB", "GB", "TB", "PB")
        var x = v / 1000
        var i = 0
        while (x >= 1000 && i < units.lastIndex) { x /= 1000; i++ }
        val f = if (x >= 100 || i == 0) DecimalFormat("0") else DecimalFormat("0.#")
        return "${f.format(x)} ${units[i]}"
    }
    /** Memory, counted like the computer's maker does (1 GB = 1024 MB): a 16 GB Mac says 16 GB, not 17.2. */
    fun mem(v: Double): String {
        val units = listOf("KB", "MB", "GB", "TB")
        var x = v / 1024
        var i = 0
        while (x >= 1024 && i < units.lastIndex) { x /= 1024; i++ }
        val f = if (x >= 100 || i == 0) DecimalFormat("0") else DecimalFormat("0.#")
        return "${f.format(x)} ${units[i]}"
    }
    fun pct(v: Double) = "${v.roundToInt()}%"
    fun span(s: Double): String {
        val d = (s / 86_400).toInt(); val h = ((s % 86_400) / 3600).toInt(); val m = ((s % 3600) / 60).toInt()
        return if (d > 0) "${d}d ${h}h" else if (h > 0) "${h}h ${m}m" else "${m}m"
    }
    /** "5 minutes ago", "yesterday" (the iPhone's relative date). */
    fun date(t: Double?): String {
        if (t == null) return ""
        return android.text.format.DateUtils.getRelativeTimeSpanString((t * 1000).toLong()).toString()
    }
}
