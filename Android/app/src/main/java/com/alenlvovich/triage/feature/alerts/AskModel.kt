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
    /** The agent's own few words for what a command does. */
    val about: String = "",
    /** From an AI app that uses Triage as a connector: Triage wrote these words itself, so there's no command to make sense of. */
    val connector: Boolean = false,
) {
    /** The last part of the folder, for a sentence: "website". */
    val place: String? get() = folder.trimEnd('/', '\\').split('/', '\\').last().ifEmpty { null }
    /** The question as one sentence: "Claude Code wants to put the new website online". */
    val sentence: String get() = if (about.isEmpty()) headline else "$from wants to ${about.trim().trimEnd('.').replaceFirstChar { it.lowercase() }}"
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

/** What a request does, in plain words, for people who don't read commands. Worked out here from the request itself, not
 *  from what the agent says about it, and it never calls anything safe: at most, that it only reads. The iPhone's is the same. */
object AskPlain {
    const val UNKNOWN = "Triage can't tell what this does. If you can't either, deny it."
    private const val NET = "It talks to the internet."
    private val rules = listOf(
        Regex("""\brm\s|\brmdir\b|\bdel\s|\berase\s|remove-item|git\s+clean|reset\s+--hard|drop\s+(table|database)|\btruncate\b|\bmkfs|\bdd\s+if=|\s-delete\b|\bshred\b|\bunlink\b""") to "It can delete things.",
        Regex("""\bsudo\b|\brunas\b|\bchmod\b|\bchown\b|\blaunchctl\b|\bcrontab\b|\breg\s+add\b|\bdefaults\s+write\b|\bschtasks\b|set-executionpolicy""") to "It can change how the computer is set up.",
        Regex("""\.env\b|id_rsa|\.ssh\b|credential|keychain|password|secret|\btoken\b|\.pem\b|\.p8\b""") to "It touches passwords or keys.",
        Regex("""git\s+push|npm\s+publish|\bgh\s+(pr|release|repo|api)\b|deploy|\bvercel\b|\bnetlify\b|\bscp\b|\brsync\b|\baws\s|\bgcloud\s|docker\s+push|\bkubectl\b|terraform\s+apply""") to "It sends work online.",
        Regex("""\bnpm\s+(i|install|ci|add)\b|\bnpx\s|\b(yarn|pnpm|bun)\s+(add|install)\b|\bpip3?\s+install|\bbrew\s+install|\bapt(-get)?\s+install|\bwinget\s+install|\bchoco\s+install|\bcargo\s+install|\|\s*(ba|z)?sh\b""") to "It installs software from the internet.",
        Regex("""\bkill(all)?\s|\bpkill\b|\btaskkill\b|stop-process|\bshutdown\b|\breboot\b""") to "It can close running programs.",
        Regex("""\bcurl\b|\bwget\b|invoke-webrequest|\bssh\s""") to "It talks to the internet.",
        Regex("""\bgit\s+(commit|add|merge|rebase|checkout|switch|stash|pull)\b""") to "It changes the project's saved history.",
        Regex("""\b(npm|yarn|pnpm|bun)\s+(run\b|test\b|start\b|build\b)|\bmake\b|\bpytest\b|\b(cargo|swift|go|dotnet)\s+(build|test|run)\b|\bgradlew?\b|\bxcodebuild\b""") to "It runs the project's own scripts.",
    )

    fun notes(title: String, text: String): List<String> {
        val name = text.substringBefore('\n').split('/', '\\').last()
        if (title.endsWith("wants to change a file")) return listOf("It changes one file: $name.")
        if (title.endsWith("wants to read a file")) return listOf("It reads one file, $name, and changes nothing.")
        if (title.endsWith("wants to open")) return listOf("It opens a web address.")
        if (title.endsWith("has a plan")) return listOf("It's a plan. Approve it, and the agent starts.")
        if (!title.endsWith("wants to run")) return listOf(UNKNOWN)
        val t = text.lowercase()
        val out = rules.filter { it.first.containsMatchIn(t) }.map { it.second }
        if (out.isEmpty()) return listOf(if (onlyReads(t)) "It only reads. Nothing changes." else UNKNOWN)
        return if (out.size > 1) out - NET else out          // the others say more
    }

    /** Every part is a command that can't change anything, with nothing that writes, or runs something else, tucked inside. */
    private fun onlyReads(t: String): Boolean {
        if (listOf(">", "$(", "`", "<(", "-exec", "-ok", "-fprint", "-fls", "--output", " -o", "--pre", "ext-diff").any { it in t }) return false
        val looks = setOf("ls", "pwd", "cat", "head", "tail", "wc", "grep", "find", "which", "whoami", "echo", "dir", "type")
        val parts = t.split('\n', ';', '|', '&').map { it.trim().split(Regex("\\s+")) }.filter { it[0].isNotEmpty() }
        return parts.isNotEmpty() && parts.all { it[0] in looks || (it[0] == "git" && it.getOrNull(1) in setOf("status", "log", "diff", "show")) }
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
