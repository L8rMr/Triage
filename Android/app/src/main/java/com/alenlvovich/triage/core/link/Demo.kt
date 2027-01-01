package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.core.models.decodeOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put

/**
 * "Try a Sample Mac": Triage with made-up numbers and no computer, for people looking around before they pair.
 * The answers are the same file the iPhone uses (Tools/sample/make.py), with their times moved to now.
 */
object Demo {
    const val NAME = "Sample Mac"
    /** Pictures of the sample leave out the strip that says it's one. */
    var quiet = false
    /** Where the file is read from (Core sets it to the app's assets). */
    var read: () -> String = { "{}" }
    val json: JsonObject by lazy {
        val j = runCatching { Json.parseToJsonElement(read()) as JsonObject }.getOrDefault(JsonObject(emptyMap()))
        val made = (j["_now"] as? JsonPrimitive)?.doubleOrNull ?: return@lazy j
        shift(j, System.currentTimeMillis() / 1000.0 - made) as JsonObject
    }
    val ops: Set<String> get() = (json["_ops"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content }?.toSet() ?: emptySet()

    private val times = setOf("t", "modified", "used", "date", "boot", "setup", "lastRun", "added")
    /** Every time in it, moved by [by] seconds. */
    fun shift(v: JsonElement, by: Double): JsonElement = when (v) {
        is JsonObject -> JsonObject(v.mapValues { (k, e) ->
            val n = (e as? JsonPrimitive)?.takeIf { k in times && !it.isString }?.doubleOrNull
            if (n != null && n > 1e9) JsonPrimitive(n + by) else shift(e, by)
        })
        is JsonArray -> JsonArray(v.map { shift(it, by) })
        else -> v
    }

    /** A pulse that wanders a little, so the page is alive. */
    fun vitals(): Vitals? {
        val v = json["vitals"]?.decodeOrNull<Vitals>() ?: return null
        val t = System.currentTimeMillis() / 1000.0
        val w = kotlin.math.sin(t / 7) * 3 + kotlin.math.sin(t / 3) * 1.5
        return v.copy(t = t, bpm = v.bpm + w, cpu = (v.cpu + w).coerceIn(1.0, 100.0))
    }

    private val fine = setOf("keepAwake", "renameDevice", "alertSeen", "subscribe", "sleepDisplay", "soundSet")
    fun answer(op: String, a: JsonObject): JsonObject {
        fun arg(k: String) = (a[k] as? JsonPrimitive)?.takeIf { it.isString }?.content ?: ""
        val r = when (op) {
            "toolTerm" -> term(a)
            "toolReport" -> json["toolReport:" + arg("id")]
            "toolStats" -> json["toolStats:" + arg("span")]
            "list" -> json["list:" + arg("path")] ?: json["list"]
            "search" -> {
                val w = com.alenlvovich.triage.core.files.PhoneDrive(emptyList()).understand(arg("q"))
                val all = json.filterKeys { it == "list" || it.startsWith("list:") }.values.flatMap { ((it as? JsonObject)?.get("entries") as? JsonArray).orEmpty() }.distinct()
                buildJsonObject { put("hits", JsonArray(all.filter { e ->
                    val n = ((e as? JsonObject)?.get("name") as? JsonPrimitive)?.content.orEmpty().lowercase(); val size = (e as? JsonObject)?.get("size").let { (it as? JsonPrimitive)?.doubleOrNull } ?: 0.0
                    w.words.all { it in n } && (w.kinds.isEmpty() || com.alenlvovich.triage.core.files.PhoneDrive.kind(n) in w.kinds) && (w.exts.isEmpty() || n.substringAfterLast('.', "") in w.exts) && size >= w.minBytes
                })) }
            }
            "soundSet" -> json["toolSound"]
            "clean" -> {
                val want = (a["paths"] as? JsonArray).orEmpty().map { (it as? JsonPrimitive)?.content }.toSet()
                val parts = ((json["space"] as? JsonObject)?.get("targets") as? JsonArray).orEmpty().flatMap { ((it as? JsonObject)?.get("parts") as? JsonArray).orEmpty() }.mapNotNull { it as? JsonObject }
                buildJsonObject { put("freed", parts.filter { (it["path"] as? JsonPrimitive)?.content in want }.sumOf { (it["size"] as? JsonPrimitive)?.doubleOrNull ?: 0.0 }) }
            }
            else -> json[op]
        } as? JsonObject
        return r ?: if (op in fine) buildJsonObject { put("ok", true) } else throw LinkException("The sample Mac can't do that. Pair your own computer to try it.")
    }

    // Terminal: what it says is made up, and it says so when you type

    private val said = HashMap<String, String>(); private val running = ArrayList<JsonObject>(); private val closed = HashSet<String>()
    private fun term(a: JsonObject): JsonObject {
        fun arg(k: String) = (a[k] as? JsonPrimitive)?.content ?: ""
        fun text(k: String) = ((json["toolTerm:said"] as? JsonObject)?.get(k) as? JsonPrimitive)?.content ?: ""
        fun obj(vararg p: Pair<String, Any?>) = args(*p)
        val id = arg("id")
        return when (arg("do")) {
            "docker" -> (json["toolTerm:docker"] as? JsonObject) ?: obj()
            "open" -> {
                val kind = arg("kind"); val logs = kind == "logs" || arg("verb") == "logs"; val new = "t${running.size + 1}"
                obj("id" to new, "name" to (if (logs) "shop-web logs" else if (kind == "shell") "zsh" else arg("project").ifEmpty { "shop-web" }), "kind" to (if (logs) "logs" else kind), "began" to System.currentTimeMillis() / 1000.0)
                    .also { running.add(it); said[new] = text(if (logs) "logs" else "prompt") }
            }
            "read" -> { val d = said.getOrPut(id) { text("shell") }.toByteArray(); val from = arg("from").toIntOrNull()?.coerceAtMost(d.size) ?: 0; obj("from" to from, "to" to d.size, "end" to d.size, "data" to java.util.Base64.getEncoder().encodeToString(d.copyOfRange(from, d.size))) }
            "write" -> {
                val b = StringBuilder(said.getOrPut(id) { text("shell") })
                for (c in String(java.util.Base64.getDecoder().decode(arg("data")))) if (c == '\r') b.append("\r\n").append(text("no")).append("\r\n").append(text("prompt")) else if (c == '\u007f') b.append("\b \b") else if (c >= ' ') b.append(c)
                said[id] = b.toString(); obj()
            }
            "close" -> { running.removeAll { (it["id"] as? JsonPrimitive)?.content == id }; closed.add(id); obj() }
            "size", "lock" -> obj()
            else -> { val h = (json["toolTerm:home"] as? JsonObject) ?: obj(); JsonObject(h + ("terminals" to JsonArray(((h["terminals"] as? JsonArray).orEmpty() + running).filter { ((it as? JsonObject)?.get("id") as? JsonPrimitive)?.content !in closed }))) }
        }
    }
}
