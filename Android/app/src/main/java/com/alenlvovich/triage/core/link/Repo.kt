package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.models.MacInfo
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.decodeFromJsonElement

/**
 * What feature screens use to talk to the computer on screen. Pushes are flows (they follow whichever computer is
 * active); requests are suspend calls that decode into the models. Errors are [LinkException] with the computer's
 * own words, ready to show.
 *
 *   val vitals by Core.repo.vitals.collectAsState(null)
 *   val g: Glance = Core.repo.fetch("glance")
 *   val files: List<FileEntry> = Core.repo.fetch("list", args("path" to "~"), field = "items")
 */
@OptIn(ExperimentalCoroutinesApi::class)
class Repo(val links: Links) {
    val link: StateFlow<MacLink> get() = links.active
    private val now: MacLink get() = links.active.value

    val phase: Flow<Phase> = links.active.flatMapLatest { it.phase }
    val vitals: Flow<Vitals?> = links.active.flatMapLatest { it.vitals }
    val info: Flow<MacInfo?> = links.active.flatMapLatest { it.info }
    val macName: Flow<String> = links.active.flatMapLatest { it.macName }
    val platform: Flow<String> = links.active.flatMapLatest { it.platform }
    val ops: Flow<Set<String>> = links.active.flatMapLatest { it.ops }
    val mode: Flow<String> = links.active.flatMapLatest { it.mode }
    val reconnecting: Flow<Boolean> = links.active.flatMapLatest { it.reconnecting }
    /** Bumps on every (re)connection: streaming screens restart on it. */
    val session: Flow<Int> = links.active.flatMapLatest { it.session }
    /** Everything the computer on screen pushes. */
    val events: Flow<LinkEvent> = links.active.flatMapLatest { it.events }
    /** Decrypted remote-screen frames ("F" + JPEG, "V" + video) from the computer on screen. */
    val frames: Flow<ByteArray> = links.active.flatMapLatest { it.frames }
    inline fun <reified T : LinkEvent> eventsOf(): Flow<T> = events.filterIsInstance<T>()

    val words: Words get() = now.words
    fun supports(op: String) = now.supports(op)

    /** The raw reply's "data". */
    suspend fun call(op: String, args: JsonObject = JsonObject(emptyMap())): JsonObject = now.call(op, args)

    /** Fire and forget. */
    fun send(op: String, args: JsonObject = JsonObject(emptyMap())) = now.send(op, args)

    /** A reply decoded into a model: the whole "data", or one [field] of it (a list, say). */
    suspend inline fun <reified T> fetch(op: String, args: JsonObject = JsonObject(emptyMap()), field: String? = null): T {
        val d = call(op, args)
        val e: JsonElement = if (field == null) d else d[field] ?: JsonNull
        return try { WireJson.decodeFromJsonElement<T>(e) } catch (x: Exception) { throw LinkException("The ${words.mac} sent something this phone can't read") }
    }

    /** Ask again every [everyMs] while collected (a failed ask is skipped, not fatal). Restarts on a new computer. */
    inline fun <reified T> poll(op: String, everyMs: Long, args: JsonObject = JsonObject(emptyMap()), field: String? = null): Flow<T> =
        link.flatMapLatest {
            flow {
                while (true) {
                    runCatching { fetch<T>(op, args, field) }.getOrNull()?.let { emit(it) }
                    delay(everyMs)
                }
            }
        }
}

/** Build a request's args: args("path" to "/Users/me", "offset" to 0, "recursive" to true). */
fun args(vararg pairs: Pair<String, Any?>): JsonObject = JsonObject(pairs.associate { (k, v) -> k to toJson(v) })

fun toJson(v: Any?): JsonElement = when (v) {
    null -> JsonNull
    is JsonElement -> v
    is String -> JsonPrimitive(v)
    is Number -> JsonPrimitive(v)
    is Boolean -> JsonPrimitive(v)
    is Map<*, *> -> JsonObject(v.entries.associate { (k, x) -> k.toString() to toJson(x) })
    is Iterable<*> -> JsonArray(v.map { toJson(it) })
    is Array<*> -> JsonArray(v.map { toJson(it) })
    else -> JsonPrimitive(v.toString())
}
