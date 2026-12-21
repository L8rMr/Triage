package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.core.store.Prefs
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

/** Every computer this phone has used (Macs and PCs), newest first, so you can flip between them. */
@Serializable
data class Computer(
    val name: String, val os: String, val last: Double,
    /** The computer's own id (its macID): what pairing, cards and Forget go by. A name can change or repeat. */
    val mac: String? = null,
) {
    val isPC get() = os == "windows"
    val kind get() = if (isPC) "PC" else "Mac"
}

class Computers(private val prefs: Prefs) {
    private val _all = MutableStateFlow(load())
    val all: StateFlow<List<Computer>> = _all

    private fun load(): List<Computer> = prefs.string("link.computers")
        ?.let { runCatching { WireJson.decodeFromString(ListSerializer(Computer.serializer()), it) }.getOrNull() } ?: emptyList()

    private fun save(l: List<Computer>) {
        _all.value = l
        prefs.put("link.computers", WireJson.encodeToString(ListSerializer(Computer.serializer()), l))
    }

    fun note(name: String, os: String, mac: String? = null) {
        // the same computer under a new name (renamed): carry this phone's nickname, place and default over
        if (mac != null) _all.value.firstOrNull { it.mac == mac && it.name != name }?.name?.let { old ->
            _nicks.value[old]?.let { setNick(name, it); setNick(old, null) }
            setOrder(order.value.map { if (it == old) name else it })
            if (default.value == old) setDefault(name)
        }
        val keep = mac ?: _all.value.firstOrNull { it.name == name }?.mac
        save((listOf(Computer(name, os, System.currentTimeMillis() / 1000.0, keep)) +
            _all.value.filter { it.name != name && (mac == null || it.mac != mac) }).take(12))
    }
    fun mac(name: String): String? = _all.value.firstOrNull { it.name == name }?.mac
    fun forget(name: String) {
        save(_all.value.filter { it.name != name })
        setNick(name, null); setOrder(order.value - name)
        if (default.value == name) setDefault(null)
    }
    fun os(name: String): String? = _all.value.firstOrNull { it.name == name }?.os

    // MARK: the switcher's own choices (this phone only): a nickname, the order, and which computer opens first

    private val _nicks = MutableStateFlow(loadMap("link.nicks"))
    val nicks: StateFlow<Map<String, String>> = _nicks
    private val _order = MutableStateFlow(prefs.string("link.order")?.split('\n')?.filter { it.isNotEmpty() } ?: emptyList())
    val order: StateFlow<List<String>> = _order
    private val _default = MutableStateFlow(prefs.string("link.default"))
    val default: StateFlow<String?> = _default

    /** What to call it here: your nickname, else the computer's own name. */
    fun display(name: String) = _nicks.value[name]?.takeIf { it.isNotBlank() } ?: pretty(name)

    companion object {
        /**
         * The computer's own name, tidied: "user's MacBook Air" (macOS's name for a generic account) is just
         * "MacBook Air", ".local" and "(2)" go, and Windows' made-up "DESKTOP-4F7K2QX" becomes "Windows PC".
         */
        fun pretty(raw: String): String {
            var n = raw.trim().removeSuffix(".local").replace(Regex("""\s*\(\d+\)$"""), "")
            if (Regex("""^(DESKTOP|LAPTOP|WIN|PC)-[A-Z0-9]{5,}$""", RegexOption.IGNORE_CASE).matches(n)) return "Windows PC"
            Regex("""^(.+?)['’]s\s+(.+)$""").matchEntire(n)?.let { m ->
                val owner = m.groupValues[1].lowercase()
                if (owner in setOf("user", "admin", "administrator", "owner", "mac", "apple", "me", "guest")) return m.groupValues[2]
                n = n.replace("'s ", "’s ")
            }
            return n.ifEmpty { raw }
        }
    }

    fun setNick(name: String, nick: String?) {
        val m = _nicks.value.toMutableMap()
        if (nick.isNullOrBlank() || nick.trim() == name) m.remove(name) else m[name] = nick.trim().take(40)
        _nicks.value = m
        prefs.put("link.nicks", WireJson.encodeToString(kotlinx.serialization.builtins.MapSerializer(String.serializer(), String.serializer()), m))
    }

    fun setDefault(name: String?) { _default.value = name; prefs.put("link.default", name) }

    private fun setOrder(l: List<String>) { _order.value = l; prefs.put("link.order", l.joinToString("\n")) }

    /** The order you chose (dragged up and down), then the rest newest first. */
    fun sorted(names: List<String>): List<String> {
        val o = _order.value
        return names.sortedWith(compareBy<String> { o.indexOf(it).let { i -> if (i < 0) Int.MAX_VALUE else i } }.thenBy { n -> -(_all.value.firstOrNull { it.name == n }?.last ?: 0.0) })
    }

    fun move(name: String, names: List<String>, by: Int) {
        val l = sorted(names).toMutableList()
        val i = l.indexOf(name); if (i < 0) return
        val j = (i + by).coerceIn(0, l.size - 1); if (i == j) return
        l.removeAt(i); l.add(j, name)
        setOrder(l)
    }

    private fun loadMap(k: String): Map<String, String> = prefs.string(k)
        ?.let { runCatching { WireJson.decodeFromString(kotlinx.serialization.builtins.MapSerializer(String.serializer(), String.serializer()), it) }.getOrNull() } ?: emptyMap()
}

/**
 * A paired computer's card: how to find it again from anywhere, straight from the computer (no iCloud, no server).
 * The iPhone's CloudMac, for the cards half (Android has no iCloud, so nothing here can knock through it).
 */
data class Card(
    val id: String,
    val name: String,
    val lan: List<String> = emptyList(),
    val publicHost: String? = null,
    val publicPort: Int? = null,
    val port: Int = 52384,
    val tcpPort: Int? = null,
    val tls: Boolean = false,
    val os: String = "mac",
    val seen: Double = 0.0,
    val v6: List<String> = emptyList(),
    val doors: String? = null,
    /** Triage's introducer token: the computer can be reached from anywhere through the introducer. */
    val rv: String? = null,
    /** Wake-on-LAN: its network cards' hardware and broadcast addresses (to wake it from the same network). */
    val wol: List<WolTarget> = emptyList(),
) {
    /** Can this phone reach it away from home (not just on its Wi-Fi)? */
    val reachableAway get() = rv != null || publicHost != null || v6.isNotEmpty()
}

data class WolTarget(val mac: String, val bcast: String?, val wired: Boolean)

class Cards(private val prefs: Prefs) {
    private val key = "link.cards"
    private val _all = MutableStateFlow(parse(raw()))
    val all: StateFlow<List<Card>> = _all

    private fun raw(): List<JsonObject> = prefs.string(key)
        ?.let { runCatching { WireJson.parseToJsonElement(it).jsonArray.map { e -> e.jsonObject } }.getOrNull() } ?: emptyList()

    private fun write(l: List<JsonObject>) {
        prefs.put(key, JsonArray(l).toString())
        _all.value = parse(l)
    }

    /** Keep the newest card per computer. With no door this time (router asleep?), keep the last public address. */
    fun save(card: JsonObject) {
        val id = card.str("id") ?: return
        val c = card.toMutableMap()
        c["seen"] = JsonPrimitive(System.currentTimeMillis() / 1000.0)
        val old = raw().firstOrNull { it.str("id") == id }
        if (card["publicHost"] == null && old != null) {
            for (k in listOf("publicHost", "tcp", "publicPort", "tls")) old[k]?.let { c[k] = it }
        }
        if (card["rv"] == null) old?.get("rv")?.let { c["rv"] = it }      // a card that left it out keeps the way in
        if (card["wol"] == null) old?.get("wol")?.let { c["wol"] = it }    // and how to wake it
        write(listOf(JsonObject(c)) + raw().filter { it.str("id") != id }.take(11))
    }

    fun forget(name: String) = write(raw().filter { it.str("name") != name })
    fun forgetId(id: String) = write(raw().filter { it.str("id") != id })

    companion object {
        fun JsonObject.str(k: String): String? = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
        private fun JsonObject.int(k: String): Int? = (this[k] as? JsonPrimitive)?.intOrNull
        private fun JsonObject.strings(k: String): List<String> = (this[k] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content } ?: emptyList()

        fun parse(l: List<JsonObject>): List<Card> = l.mapNotNull { d ->
            val id = d.str("id") ?: return@mapNotNull null
            val name = d.str("name") ?: return@mapNotNull null
            Card(
                id = id, name = name, lan = d.strings("lan"), publicHost = d.str("publicHost"), publicPort = d.int("publicPort"),
                port = d.int("port") ?: 52384, tcpPort = d.int("tcp"), tls = (d["tls"] as? JsonPrimitive)?.booleanOrNull == true,
                os = d.str("os") ?: "mac", seen = (d["seen"] as? JsonPrimitive)?.doubleOrNull ?: 0.0,
                v6 = d.strings("v6"), doors = d.str("doors"), rv = d.str("rv")?.lowercase()?.takeIf { Regex("^[0-9a-f]{32}$").matches(it) },
                wol = (d["wol"] as? JsonArray)?.mapNotNull { e ->
                    val o = e as? JsonObject ?: return@mapNotNull null
                    val mac = o.str("mac")?.takeIf { Regex("^([0-9a-f]{2}:){5}[0-9a-f]{2}$").matches(it) } ?: return@mapNotNull null
                    WolTarget(mac, o.str("bcast"), (o["wired"] as? JsonPrimitive)?.booleanOrNull == true)
                } ?: emptyList(),
            )
        }
    }
}

internal fun JsonElement?.obj(): JsonObject? = this as? JsonObject
internal fun JsonElement?.prim(): JsonPrimitive? = this as? JsonPrimitive
internal fun JsonElement?.string(): String? = prim()?.takeIf { it.isString }?.content
internal fun JsonElement?.bool(): Boolean? = prim()?.booleanOrNull
internal fun JsonElement?.int(): Int? = prim()?.intOrNull
internal fun JsonElement?.double(): Double? = prim()?.doubleOrNull
internal fun JsonElement?.stringList(): List<String>? = (this as? JsonArray)?.mapNotNull { it.string() }
