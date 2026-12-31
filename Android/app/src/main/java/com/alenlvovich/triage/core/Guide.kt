package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.link.Words
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// The guide: everything Triage can do from here, and the way to each thing.
//
// Themes/guide.json, the same file in all four apps, the README, and the website (Tools/guide/guide.py writes it). Each
// entry has a link, triage://go/<id>, which only ever opens a page: it never does anything. The iPhone: HowTo.swift.

/** [place]: where it is on this phone. "": here, with no page of its own. */
data class GuideEntry(val id: String, val title: String, val what: String, val place: String, val how: List<String>, val new: String?) {
    val opens get() = place.isNotEmpty()
    val link get() = "triage://go/$id"
}
data class GuideStop(val id: String, val title: String, val what: String)

class Guide(json: String) {
    /** Everything that's on an Android phone. */
    val sections: List<Pair<String, List<GuideEntry>>>
    val tour: List<GuideStop>
    val all get() = sections.flatMap { it.second }

    init {
        fun JsonObject.s(k: String) = (this[k] as? JsonPrimitive)?.content
        val root = runCatching { Json.parseToJsonElement(json) as JsonObject }.getOrNull()
        sections = (root?.get("sections") as? JsonArray).orEmpty().map { it as JsonObject }.map { s ->
            s.s("title").orEmpty() to (s["items"] as JsonArray).map { it as JsonObject }.mapNotNull { e ->
                val place = (e["on"] as JsonObject).s("android") ?: return@mapNotNull null
                GuideEntry(e.s("id")!!, e.s("title")!!, e.s("what")!!, place, (e["how"] as? JsonArray).orEmpty().map { (it as JsonPrimitive).content }, e.s("new"))
            }
        }.filter { it.second.isNotEmpty() }
        tour = (root?.get("phoneTour") as? JsonArray).orEmpty().map { it as JsonObject }.map { GuideStop(it.s("id")!!, it.s("title")!!, it.s("what")!!) }
    }

    fun named(id: String) = all.firstOrNull { it.id == id }
    /** Newest first. */
    fun newSince(seen: String, now: String) = all.filter { e -> e.new != null && after(e.new, seen) && !after(e.new, now) }.sortedWith { a, b -> compare(b.new!!, a.new!!) }

    companion object {
        /** Someone who had Triage before there was a guide has seen none of it. */
        const val BEFORE = "1.1.13"
        fun compare(a: String, b: String): Int {
            val x = a.split('.').map { it.toIntOrNull() ?: 0 }
            val y = b.split('.').map { it.toIntOrNull() ?: 0 }
            for (i in 0 until maxOf(x.size, y.size)) (x.getOrElse(i) { 0 } - y.getOrElse(i) { 0 }).let { if (it != 0) return it }
            return 0
        }
        /** Android's version says which build it is too: "1.1.27 · 1a2b3c4". */
        fun plain(version: String) = version.trim().takeWhile { it.isDigit() || it == '.' }
        fun after(a: String, b: String) = compare(a, b) > 0
        fun words(s: String, w: Words) = s.replace("{c}", w.mac).replace("{trash}", w.trash).replace("{bar}", if (w.pc) "tray" else "menu bar").replace("{phone}", "phone").replace("`", "")
        /** "Exposure Map, Terminal, Your Stats, and 4 more" */
        fun names(l: List<GuideEntry>, w: Words): String {
            val t = l.map { words(it.title, w) }
            return when (t.size) {
                0 -> ""
                1 -> t[0]
                2 -> "${t[0]} and ${t[1]}"
                3 -> "${t[0]}, ${t[1]}, and ${t[2]}"
                else -> "${t[0]}, ${t[1]}, ${t[2]}, and ${t.size - 3} more"
            }
        }
        /** What a triage://go link asks for: an entry's id. null: it isn't one of those links. */
        fun asked(uri: String?): String? {
            val m = Regex("^triage://go(?:/([^/?#]*))?(?:[/?#].*)?$", RegexOption.IGNORE_CASE).find(uri?.trim() ?: return null) ?: return null
            return m.groupValues[1].lowercase()
        }
    }
}

/** Where the guide wants to go, and the tour's cards. MainShell does the going. */
object GuideWalk {
    var read: () -> String = { "" }
    val guide by lazy { Guide(runCatching { read() }.getOrDefault("")) }
    val want = MutableStateFlow<String?>(null)
    data class Now(val stops: List<GuideStop> = emptyList(), val at: Int = 0, val offer: GuideStop? = null)
    val now = MutableStateFlow(Now())
    private var fresh: List<GuideEntry> = emptyList()

    private const val SEEN = "guide.seen"
    val version get() = Guide.plain(com.alenlvovich.triage.BuildConfigInfo.version)
    val seen get() = Core.prefs.string(SEEN)
    fun markRead() = Core.prefs.put(SEEN, version)

    fun quick() { markRead(); now.value = Now(guide.tour); show() }
    fun news(list: List<GuideEntry>) { markRead(); now.value = Now(list.map { GuideStop(it.id, it.title, it.what) }); show() }
    fun step(d: Int) { now.value = now.value.let { it.copy(at = (it.at + d).coerceIn(0, it.stops.lastIndex)) }; show() }
    fun end() { now.value = Now(); markRead() }
    private fun show() { now.value.let { it.stops.getOrNull(it.at) }?.let { want.value = it.id } }

    /** Once, when a computer is on screen: a newcomer is offered the tour, everyone else what's new since last time. */
    fun offerOnce(newcomer: Boolean, w: Words) {
        if (now.value != Now()) return
        if (newcomer && seen == null) { fresh = emptyList(); now.value = Now(offer = GuideStop("tour", "Want a quick look around?", "${guide.tour.size} cards, about a minute.")); return }
        fresh = guide.newSince(seen ?: Guide.BEFORE, version)
        if (fresh.isEmpty()) { markRead(); return }
        now.value = Now(offer = GuideStop("news", if (fresh.size == 1) "One new thing in Triage" else "${fresh.size} new things in Triage", Guide.names(fresh, w) + "."))
    }
    fun accept() = if (fresh.isEmpty()) quick() else news(fresh)
}
