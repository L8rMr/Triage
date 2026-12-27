package com.alenlvovich.triage.feature

import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.feature.alerts.AskButtons
import com.alenlvovich.triage.feature.alerts.AskChoice
import com.alenlvovich.triage.feature.alerts.AskPlain
import com.alenlvovich.triage.feature.alerts.AskRule
import com.alenlvovich.triage.feature.alerts.PhoneAsk
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Answering an AI agent: the same rules as the iPhone's AskRule tests. */
class AskTest {
    @Test fun onlyAShortRequestCanBeApprovedFromTheNotification() {
        assertEquals(AskButtons.ApproveDeny, AskRule.buttons("ask-p-1"))
        assertEquals(AskButtons.Reply, AskRule.buttons("ask-r-1"))
        for (id in listOf("ask-l-1", "ask-c-1", "ask-zzz")) assertEquals(id, AskButtons.Open, AskRule.buttons(id))      // anything odd has to be opened
        assertNull(AskRule.buttons("alert-1"))
        assertEquals("""{"id":"ask-p-1","answer":"allow"}""", AskRule.payload(AskRule.APPROVE, "ask-p-1", null).toString())
        for (id in listOf("ask-l-1", "ask-c-1", "ask-r-1", "alert-1")) assertNull(id, AskRule.payload(AskRule.APPROVE, id, null))
        assertNull(AskRule.payload(null, "ask-p-1", null))
        assertNull(AskRule.payload(AskRule.REPLY, "ask-r-1", "  "))
        assertEquals("""{"id":"ask-r-1","answer":"reply","message":"run the tests"}""", AskRule.payload(AskRule.REPLY, "ask-r-1", " run the tests ").toString())
    }

    @Test fun aQuestionsAnswers() {
        val one = AskChoice("Color?", false, listOf("Red", "Blue")); val two = AskChoice("Sizes?", true, listOf("S", "M", "L"))
        val a = AskRule.answers(listOf(one, two), mapOf("Color?" to setOf("Blue"), "Sizes?" to setOf("L", "S")), mapOf("Sizes?" to "XL"))
        assertEquals(mapOf("Color?" to "Blue", "Sizes?" to "S, L, XL"), a)
        assertEquals("""{"id":"x","answer":"choose","answers":{"Color?":"Blue","Sizes?":"S, L, XL"}}""", AskRule.choose("x", a).toString())
        assertEquals(1, AskRule.answers(listOf(one, two), mapOf("Color?" to setOf("Blue")), emptyMap()).size)      // unanswered stays out, so Send stays off
    }

    @Test fun decodes() {
        val j = """{"asks":[{"id":"ask-p-1","from":"Codex","kind":"permission","title":"Codex wants to run","text":"npm test","folder":"shop","cut":false,"short":true,"blocks":true,"choices":[]}]}"""
        assertEquals("npm test", PhoneAsk.list(WireJson.parseToJsonElement(j).jsonObject["asks"]).single().text)
        assertEquals(emptyList<PhoneAsk>(), PhoneAsk.list(null))
    }

    @Test fun plainWords() {
        assertEquals(listOf("It can delete things."), AskPlain.notes("Codex wants to run", "rm -rf build"))
        assertEquals(listOf("It only reads. Nothing changes."), AskPlain.notes("Codex wants to run", "ls -la && git status"))
        assertEquals(listOf(AskPlain.UNKNOWN), AskPlain.notes("Codex wants to run", "cat notes.txt > all.txt"))
        assertEquals(listOf(AskPlain.UNKNOWN), AskPlain.notes("Codex wants to run", "find . -name x -exec touch {} +"))
        assertEquals(listOf(AskPlain.UNKNOWN), AskPlain.notes("Codex wants to run", "python3 fix.py"))
        assertEquals(listOf("It reads one file, index.html, and changes nothing."), AskPlain.notes("Codex wants to read a file", "/Users/a/site/index.html"))
        assertEquals(listOf(AskPlain.UNKNOWN), AskPlain.notes("Codex wants to use Browser", "{}"))
        assertEquals(listOf("It sends work online.", "It changes the project's saved history.", "It runs the project's own scripts."), AskPlain.notes("Codex wants to run", "git commit -am x\ngit push origin main\nnpm run deploy"))
    }
}
