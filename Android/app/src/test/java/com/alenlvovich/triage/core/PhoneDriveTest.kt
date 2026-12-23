package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.files.PhoneDrive
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.util.Base64

/** The phone's own files, on a real disk: a folder made up to look like a phone's shared storage. */
class PhoneDriveTest {
    private val top: File = Files.createTempDirectory("phone").toFile().canonicalFile
    private val root = File(top, "storage").apply { mkdirs() }
    private var clock = 1_800_000_000_000L
    private val drive = PhoneDrive(listOf("This phone" to root), now = { clock })

    private fun put(path: String, bytes: ByteArray = path.toByteArray(), daysAgo: Int = 1) =
        File(root, path).apply { parentFile!!.mkdirs(); writeBytes(bytes); setLastModified(clock - daysAgo * 86_400_000L) }
    private fun j(v: Any?): JsonElement = when (v) { is String -> JsonPrimitive(v); is Number -> JsonPrimitive(v); is Boolean -> JsonPrimitive(v); is List<*> -> JsonArray(v.map { j(it) }); else -> error("?") }
    private fun ask(op: String, vararg a: Pair<String, Any>) = drive.answer(op, JsonObject(a.associate { it.first to j(it.second) }))
    private fun JsonObject.str(k: String) = (this[k] as? JsonPrimitive)?.contentOrNull
    private fun JsonObject.rows(k: String) = (this[k] as JsonArray).map { it as JsonObject }
    private fun JsonObject.strings(k: String) = (this[k] as JsonArray).map { (it as JsonPrimitive).contentOrNull }
    private fun refused(op: String, vararg a: Pair<String, Any>): String = try { ask(op, *a); "" } catch (e: PhoneDrive.Refused) { e.message ?: "?" }
    private fun names(vararg a: Pair<String, Any>) = ask("list", *a).rows("entries").map { it.str("name") }.toSet()
    private fun found(q: String) = ask("search", "q" to q).rows("hits").map { it.str("name") }

    @Test fun nothingOutsideTheStorage() {
        val secret = File(top, "secret.txt").apply { writeText("no") }
        File(top, "storage2").apply { mkdirs() }; File(top, "storage2/x.txt").writeText("no")
        Files.createSymbolicLink(File(root, "link").toPath(), secret.toPath())
        put("a.txt")
        for (p in listOf(secret.path, "${root.path}/../secret.txt", "${root.path}/link", "${top.path}/storage2/x.txt", "/etc/passwd", "~/../secret.txt", ""))
            for (op in listOf("fetch", "list", "thumb", "rename")) assertTrue("$op $p", refused(op, "path" to p, "name" to "z.txt").isNotEmpty())
        for (op in listOf("move", "copy", "trash")) assertTrue(refused(op, "paths" to listOf(secret.path), "dir" to root.path).isNotEmpty())
        assertTrue(refused("copy", "paths" to listOf("${root.path}/a.txt"), "dir" to top.path).isNotEmpty())
        assertTrue(refused("upload", "dir" to top.path, "name" to "x", "data" to "", "last" to true).isNotEmpty())
        for (n in listOf("../x", "a/b", "..", "", "a\u0000b", "a\\b")) assertTrue("name $n", refused("rename", "path" to "~/a.txt", "name" to n).isNotEmpty())
        assertEquals("no", secret.readText()); assertTrue(File(root, "a.txt").exists())
    }

    @Test fun placesAndListing() {
        put("Download/a.pdf"); put("Download/.hidden"); put("DCIM/Camera/1.jpg")
        assertEquals(listOf("This phone", "Downloads", "Camera"), ask("favorites").rows("places").map { it.str("name") })
        assertEquals(setOf("a.pdf"), names("path" to "~/Download"))
        assertEquals(setOf("a.pdf", ".hidden"), names("path" to "~/Download", "hidden" to true))
        val e = ask("list", "path" to "~/Download").rows("entries")[0]
        assertEquals("true", e.str("trashable")); assertEquals("false", e.str("dir")); assertEquals("14", e.str("size"))
        assertTrue(refused("list", "path" to "~/nope").isNotEmpty())
    }

    @Test fun readsInPieces() {
        val big = ByteArray(PhoneDrive.PIECE + 1234) { (it * 31).toByte() }; put("big.bin", big)
        val one = ask("fetch", "path" to "~/big.bin", "offset" to 0); val two = ask("fetch", "path" to "~/big.bin", "offset" to PhoneDrive.PIECE)
        val got = Base64.getDecoder().decode(one.str("data")) + Base64.getDecoder().decode(two.str("data"))
        assertTrue(big.contentEquals(got)); assertEquals("false", one.str("done")); assertEquals("true", two.str("done"))
        put("empty.txt", ByteArray(0)); assertEquals("true", ask("fetch", "path" to "~/empty.txt").str("done"))
    }

    @Test fun trashAndBack() {
        val f = put("Download/a.pdf"); put("DCIM/1.jpg")
        assertEquals(listOf(f.path), ask("trash", "paths" to listOf(f.path)).strings("trashed"))
        assertFalse(f.exists()); assertFalse(PhoneDrive.TRASH in names("path" to "~"))
        val bin = ask("favorites").rows("places").first { it.str("name") == "Trash" }.str("path")!!
        val inside = ask("list", "path" to bin).rows("entries").single(); assertEquals("a.pdf", inside.str("name"))
        put("Download/a.pdf", "newer".toByteArray())
        assertEquals(File(root, "Download/a 2.pdf").path, ask("untrash", "paths" to listOf(inside.str("path")!!)).strings("done").single())
        assertEquals("Download/a.pdf", File(root, "Download/a 2.pdf").readText()); assertEquals("newer", f.readText())
        assertTrue(found("a").isNotEmpty())
        // the phone's own folders stay
        for (p in listOf("~", "~/DCIM", "~/Download")) assertTrue(p, refused("trash", "paths" to listOf(p)).isNotEmpty())
        // thrown away twice is gone, and so is anything 30 days old
        ask("trash", "paths" to listOf(f.path)); ask("trash", "paths" to listOf(ask("list", "path" to bin).rows("entries").single().str("path")!!))
        assertEquals(0, ask("list", "path" to bin).rows("entries").size)
        ask("trash", "paths" to listOf(File(root, "Download/a 2.pdf").path)); drive.sweep(); assertEquals(1, ask("list", "path" to bin).rows("entries").size)
        clock += 31L * 86_400_000; drive.sweep(); assertEquals(0, ask("list", "path" to bin).rows("entries").size)
    }

    @Test fun movingCopyingRenaming() {
        val a = put("Download/a.txt", "one".toByteArray()); put("Documents/a.txt", "two".toByteArray()); put("Download/dir/x.txt")
        assertEquals(File(root, "Documents/a 2.txt").path, ask("copy", "paths" to listOf(a.path), "dir" to "~/Documents").strings("done").single())
        assertEquals("two", File(root, "Documents/a.txt").readText()); assertTrue(a.exists())
        ask("move", "paths" to listOf(a.path, File(root, "Download/dir").path), "dir" to "~/Documents")
        assertFalse(a.exists()); assertTrue(File(root, "Documents/a 3.txt").exists() && File(root, "Documents/dir/x.txt").exists())
        assertTrue(refused("move", "paths" to listOf("${root.path}/Documents/dir"), "dir" to "~/Documents/dir").isNotEmpty())
        assertTrue(refused("rename", "path" to "~/Documents/a.txt", "name" to "a 2.txt").contains("already"))
        ask("rename", "path" to "~/Documents/a.txt", "name" to "b.txt"); assertEquals("two", File(root, "Documents/b.txt").readText())
        ask("copy", "paths" to listOf("${root.path}/Documents/dir"), "dir" to "~/Download"); assertTrue(File(root, "Download/dir/x.txt").exists())
        assertTrue(File(root, "Download").listFiles()!!.none { it.name.endsWith(".part") })
        ask("mkdir", "dir" to "~/Download", "name" to "New"); assertTrue(File(root, "Download/New").isDirectory)
    }

    @Test fun uploads() {
        val b = Base64.getEncoder(); File(root, "Download").mkdirs()
        val id = ask("upload", "dir" to "~/Download", "name" to "v.mp4", "data" to b.encodeToString("abc".toByteArray()), "last" to false).str("upload")!!
        assertEquals("not shown until it's whole", emptySet<String>(), names("path" to "~/Download"))
        val at = ask("upload", "upload" to id, "data" to b.encodeToString("def".toByteArray()), "last" to true).str("target")!!
        assertEquals("abcdef", File(at).readText()); assertEquals("v.mp4", File(at).name)
        assertTrue(refused("upload", "upload" to id, "data" to "", "last" to true).isNotEmpty())
        ask("upload", "dir" to "~/Download", "name" to "w.mp4", "data" to "", "last" to false); clock += 7_200_000; drive.sweep()
        assertEquals("a half-sent file doesn't stay", 1, File(root, "Download").listFiles()!!.size)
    }

    private fun scan(kind: String, vararg a: Pair<String, Any>): JsonObject {
        ask("toolScan", "kind" to kind, "action" to "start", *a)
        repeat(200) { val d = ask("toolScan", "kind" to kind, "action" to "state"); if (d.str("running") == "false") return d; Thread.sleep(25) }
        error("the scan never finished")
    }

    @Test fun duplicates() {
        val x = ByteArray(300_000) { it.toByte() }; val y = x.copyOf().also { it[150_000] = 9 }      // same size, same start and end, one byte apart
        put("Download/one.jpg", x, 9); put("DCIM/Camera/one.jpg", x, 3); put("DCIM/two.jpg", y, 1); put("a.txt", x.copyOf(100_000)); put("b.txt", x.copyOf(100_000))
        put("Android/data/z.jpg", x); put(".x/q.jpg", x)
        val g = (scan("dupes", "minMB" to 0.2)["groups"] as JsonArray).map { (it as JsonArray).map { f -> File((f as JsonObject).str("path")!!).relativeTo(root).path } }
        assertEquals("only the ones that match byte for byte, oldest first", listOf(listOf("Download/one.jpg", "DCIM/Camera/one.jpg")), g)
        assertEquals(2, (scan("dupes", "minMB" to 0.05)["groups"] as JsonArray).size)
        ask("trash", "paths" to listOf("${root.path}/DCIM/Camera/one.jpg")); assertEquals("what's in the Trash isn't a copy", 0, (scan("dupes", "minMB" to 0.2)["groups"] as JsonArray).size)
    }

    @Test fun forgottenFiles() {
        put("Movies/old.mp4", ByteArray(2_000_000), 800); put("Movies/new.mp4", ByteArray(2_000_000), 10); put("Movies/small.mp4", ByteArray(10), 800)
        assertEquals(listOf("old.mp4"), scan("forgotten", "months" to 12, "minMB" to 1).rows("items").map { File(it.str("path")!!).name })
    }

    @Test fun plainWords() {
        put("Download/trip.mp4", ByteArray(3000), 2); put("Movies/film.mkv", ByteArray(9000), 60); put("Download/tax.pdf", ByteArray(50), 20); put("Pictures/Screenshots/Screenshot_1.png", ByteArray(20), 3); put("DCIM/Camera/beach.jpg", ByteArray(70), 40); put("Download/app.apk", ByteArray(500), 5)
        assertEquals(listOf("film.mkv", "trip.mp4"), found("largest videos"))
        assertEquals(listOf("trip.mp4"), found("videos in Downloads"))
        assertEquals(listOf("Screenshot_1.png"), found("screenshots this week"))
        assertEquals(listOf("tax.pdf"), found("pdfs from last month"))
        assertEquals(listOf("app.apk"), found("apk installers"))
        assertEquals(listOf("beach.jpg"), found("photos in camera"))
        assertEquals(listOf("tax.pdf"), found("tax"))
        assertEquals(listOf("film.mkv"), found("videos over 5 kb"))
        assertEquals(emptyList<String>(), found("big videos"))
        assertEquals(listOf("beach.jpg", "film.mkv"), found("files older than 1 month"))
    }

    @Test fun roomByKind() {
        put("a.mp4", ByteArray(900)); put("b.jpg", ByteArray(100)); put("c.jpg", ByteArray(100))
        val k = ask("phoneSpace").rows("kinds"); assertEquals(listOf("videos", "photos"), k.map { it.str("kind") }); assertEquals("200", k[1].str("bytes")); assertEquals("2", k[1].str("count"))
    }

    @Test fun nothingUnknown() { assertTrue(refused("quitApp").contains("can't do that")) }
}
