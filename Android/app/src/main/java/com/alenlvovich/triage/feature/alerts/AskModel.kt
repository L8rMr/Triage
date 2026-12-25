package com.alenlvovich.triage.feature.alerts

import com.alenlvovich.triage.core.models.WireJson
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

// Answering an AI agent, the pure half (tested on the JVM): what a computer asks, which buttons its notification may
// carry, and what each one sends. The iPhone's AskRule is the same: change both together.

@Serializable
data class AskChoice(val question: String, val many: Boolean = false, val options: List<String> = emptyList())

@Serializable
data class PhoneAsk(
    val id: String, val from: String, val kind: String, val title: String, val text: String,
    val folder: String = "", val cut: Boolean = false, val choices: List<AskChoice> = emptyList(),
) {
    /** The last part of the folder, for a sentence: "website". */
    val place: String? get() = folder.trimEnd('/', '\\').split('/', '\\').last().ifEmpty { null }
    /** "Claude Code wants to run 3 commands": the title, with how much there is to read. */
    val headline: String get() {
        if (kind != "permission" || !title.endsWith("wants to run")) return title
        val n = text.lines().count { it.isNotBlank() }
        return if (n > 1) "$title $n commands" else "$title a command"
    }

    companion object {
        fun list(e: JsonElement?): List<PhoneAsk> =
            e?.let { runCatching { WireJson.decodeFromJsonElement(ListSerializer(serializer()), it) }.getOrNull() } ?: emptyList()
    }
}

enum class AskButtons { ApproveDeny, Reply, Open }

object AskRule {
    const val APPROVE = "approve"; const val DENY = "deny"; const val REPLY = "reply"

    /** The id says how much the notification may do, because it's all that survives every way an alert can arrive.
     *  "ask-p-": short enough to read in full, so it may carry Approve. Anything new or odd has to be opened. */
    fun buttons(id: String): AskButtons? = when {
        !id.startsWith("ask-") -> null
        id.startsWith("ask-p-") -> AskButtons.ApproveDeny
        id.startsWith("ask-r-") -> AskButtons.Reply
        else -> AskButtons.Open
    }

    /** What a tapped button sends; null when it isn't an answer. */
    fun payload(action: String?, id: String, text: String?): JsonObject? {
        val b = buttons(id) ?: return null
        val said = text?.trim().orEmpty()
        return when {
            action == APPROVE && b == AskButtons.ApproveDeny -> buildJsonObject { put("id", id); put("answer", "allow") }
            action == DENY && b != AskButtons.Reply -> buildJsonObject { put("id", id); put("answer", "deny") }
            action == REPLY && b == AskButtons.Reply && said.isNotEmpty() -> buildJsonObject { put("id", id); put("answer", "reply"); put("message", said) }
            else -> null
        }
    }

    /** Each question's answer, in the order the agent listed them, with anything typed last. Unanswered ones stay out. */
    fun answers(choices: List<AskChoice>, picked: Map<String, Set<String>>, other: Map<String, String>): Map<String, String> =
        choices.mapNotNull { c ->
            val l = c.options.filter { it in picked[c.question].orEmpty() } + listOfNotNull(other[c.question]?.trim()?.takeIf { it.isNotEmpty() })
            if (l.isEmpty()) null else c.question to l.joinToString(", ")
        }.toMap()

    fun choose(id: String, answers: Map<String, String>): JsonObject = buildJsonObject {
        put("id", id); put("answer", "choose")
        putJsonObject("answers") { answers.forEach { (q, a) -> put(q, a) } }
    }
}
