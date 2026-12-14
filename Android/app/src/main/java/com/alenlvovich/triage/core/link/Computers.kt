package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.core.store.Prefs
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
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
data class Computer(val name: String, val os: String, val last: Double) {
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

    fun note(name: String, os: String) = save((listOf(Computer(name, os, System.currentTimeMillis() / 1000.0)) + _all.value.filter { it.name != name }).take(12))
    fun forget(name: String) = save(_all.value.filter { it.name != name })
    fun os(name: String): String? = _all.value.firstOrNull { it.name == name }?.os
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
)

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
        write(listOf(JsonObject(c)) + raw().filter { it.str("id") != id }.take(11))
    }

    fun forget(name: String) = write(raw().filter { it.str("name") != name })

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
                v6 = d.strings("v6"), doors = d.str("doors"), rv = d.str("rv")?.takeIf { Regex("^[0-9a-f]{32}$").matches(it) },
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
