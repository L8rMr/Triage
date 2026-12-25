package com.alenlvovich.triage.core.link

import kotlinx.serialization.json.*

/** Throwaway, for pictures: canned answers from assets/demo.json. */
object Demo {
    var json: JsonObject? = null
    var route: String? = null
    fun answer(op: String, a: JsonObject): JsonObject {
        val j = json!!
        val k = when (op) { "toolReport" -> "toolReport:" + (a["id"]?.jsonPrimitive?.content ?: ""); "list" -> "list:" + (a["path"]?.jsonPrimitive?.contentOrNull ?: ""); else -> op }
        return (j[k] ?: j[op]) as? JsonObject ?: buildJsonObject { put("ok", true) }
    }
}
