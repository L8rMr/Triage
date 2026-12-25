package com.alenlvovich.triage.feature.alerts

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import java.util.UUID

// "Your AI needs you", the pure half: what an alert from a computer is, which kind it is (each kind is its own Android
// notification channel, so people can mute tests or one agent without muting the rest), and the short history this
// phone keeps. The computer sends: id, title, message, computer, macID, os, at (AIAlerts.swift / AiAlerts.cs).

/** One Android notification channel per kind. Ids are stable: Android remembers what the person set for each. */
enum class AlertKind(val channel: String, val label: String, val about: String, val urgent: Boolean) {
    Claude("ai.claude", "Claude Code", "Claude Code needs you: a sign-in, an Allow button, a decision.", true),
    Codex("ai.codex", "Codex and ChatGPT", "OpenAI's Codex or ChatGPT needs you.", true),
    Gemini("ai.gemini", "Gemini", "Gemini CLI needs you.", true),
    Cursor("ai.cursor", "Cursor", "Cursor's agent needs you.", true),
    Other("ai.other", "Other AI agents", "Any other agent or script that runs triage notify.", true),
    Computer("ai.computer", "Your computer", "The alerts you picked on a computer: a busy processor, heat, space, battery, or the internet going down.", true),
    Held("ai.held", "Held for quiet hours", "Alerts your computer held during its quiet hours, sent when they ended.", false),
    Test("ai.test", "Test alerts", "The test button in Triage's settings on the computer.", false);

    companion object {
        /** From the title the computer built ("<from> needs you", or one the agent chose) and the message. */
        fun of(title: String, message: String): AlertKind {
            if (title.startsWith("Test from Triage")) return Test
            if (message.startsWith(HELD_PREFIX)) return Held
            val who = title.removeSuffix(" needs you").lowercase()
            return when {
                "claude" in who -> Claude
                "codex" in who || "chatgpt" in who || "openai" in who -> Codex
                "gemini" in who -> Gemini
                "cursor" in who -> Cursor
                else -> Other
            }
        }
        const val HELD_PREFIX = "(held during quiet hours) "
    }
}

@Serializable
data class ReceivedAlert(
    val id: String,
    val title: String,
    val message: String,
    /** The computer's own name (the body's "computer"), falling back to the link's. */
    val computer: String,
    val macID: String = "",
    val os: String = "mac",
    /** When the computer sent it (seconds since 1970). */
    val at: Double,
    val read: Boolean = false,
    /** How a question ended: approved, denied, answered, elsewhere, over (nobody told this phone). Null: still open, or nothing to answer. */
    val end: String? = null,
    /** False: found by looking at what's waiting, so its notification hasn't been shown yet. */
    val told: Boolean = true,
) {
    val ask get() = id.startsWith("ask-")

    /** The line under the title: how it ended when that says more, and when it was. */
    fun line(time: String): String = when (end) {
        "approved" -> "You approved it · $time"
        "denied" -> "You denied it · $time"
        "answered" -> "You answered · $time"
        "over" -> "No longer waiting: answered there, or it timed out · $time"
        "elsewhere" -> "Answered on the computer or another phone · $time"
        else -> time
    }

    val kind get() = if (id.startsWith("watch-")) AlertKind.Computer else AlertKind.of(title, message)
    /** The message without the computer's "(held during quiet hours)" note (the kind says it). */
    val text get() = message.removePrefix(AlertKind.HELD_PREFIX)
    /** "Claude Code" from "Claude Code needs you"; null when the agent picked its own title. */
    val from: String? get() = title.takeIf { it.endsWith(" needs you") && it != "Your AI needs you" }?.removeSuffix(" needs you")
    val isPC get() = os == "windows"

    companion object {
        /** An "alert" push's body, as Link.swift reads it: anything missing gets the iPhone's defaults. */
        fun from(body: JsonObject, linkName: String, now: Double = System.currentTimeMillis() / 1000.0): ReceivedAlert {
            fun s(k: String) = (body[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
            return ReceivedAlert(
                id = s("id")?.takeIf { it.isNotEmpty() } ?: UUID.randomUUID().toString(),
                title = s("title")?.takeIf { it.isNotEmpty() } ?: "Your AI needs you",
                message = s("message") ?: "",
                computer = s("computer")?.takeIf { it.isNotEmpty() } ?: linkName,
                macID = s("macID") ?: "",
                os = s("os") ?: "mac",
                at = (body["at"] as? JsonPrimitive)?.doubleOrNull ?: now,
            )
        }
    }
}

/** Where one of the computer's own alerts opens. The id says what it's about ("watch-disk-…"); an agent's alert has no page. */
enum class AlertPage { Apps, Space, Alerts;
    companion object {
        fun of(id: String): AlertPage? {
            val p = id.split("-")
            if (p.size < 3 || p[0] != "watch") return null
            return when (p[1]) { "cpu", "mem", "hot", "heart" -> Apps; "disk" -> Space; else -> Alerts }
        }
    }
}

/** The last [CAP] alerts, newest first. Pure, so the rules are tested on the JVM. */
object AlertHistory {
    const val CAP = 50
    /** Agents wait this long for a phone; after that the question is back at the computer. */
    const val WAITS = 55 * 60.0

    /** A question ended. The first answer stands. */
    fun settle(list: List<ReceivedAlert>, id: String, how: String) = list.map { if (it.id == id && it.end == null) it.copy(end = how) else it }

    /** How a question that wasn't answered here ended. Inside the hour, from an alert that says when it was asked, somebody
     *  answered it. After that nobody told this phone, so it doesn't guess. */
    fun ending(a: ReceivedAlert, now: Double) = if (a.told && now - a.at < WAITS - 60) "elsewhere" else "over"

    /** What's really still waiting on a computer: any other open question from it is over. */
    fun still(list: List<ReceivedAlert>, open: Set<String>, computer: String, now: Double) = list.map {
        if (it.ask && it.end == null && it.computer == computer && it.id !in open) it.copy(end = ending(it, now)) else it
    }

    /** A new alert goes on top. The same id twice (two links to one computer, a resend) is kept once. */
    fun add(list: List<ReceivedAlert>, a: ReceivedAlert): List<ReceivedAlert> =
        (listOf(a) + list.filter { it.id != a.id }).sortedByDescending { it.at }.take(CAP)

    fun markRead(list: List<ReceivedAlert>, id: String) = list.map { if (it.id == id) it.copy(read = true) else it }
    fun markAllRead(list: List<ReceivedAlert>) = list.map { it.copy(read = true) }
    fun remove(list: List<ReceivedAlert>, id: String) = list.filter { it.id != id }
    fun unread(list: List<ReceivedAlert>) = list.count { !it.read }

    /** Grouped the way the list shows them: Today, Yesterday, Earlier (by the phone's day boundaries). */
    fun section(at: Double, now: Double, utcOffsetSeconds: Int): String {
        val day = { t: Double -> Math.floorDiv((t + utcOffsetSeconds).toLong(), 86_400L) }
        return when (day(now) - day(at)) {
            0L -> "Today"
            1L -> "Yesterday"
            else -> "Earlier"
        }
    }

    /** "now", "4 min ago", "3 h ago", "2 d ago": short enough for a list row. */
    fun ago(at: Double, now: Double): String {
        val s = (now - at).coerceAtLeast(0.0)
        return when {
            s < 60 -> "now"
            s < 3600 -> "${(s / 60).toInt()} min ago"
            s < 86_400 -> "${(s / 3600).toInt()} h ago"
            else -> "${(s / 86_400).toInt()} d ago"
        }
    }
}
