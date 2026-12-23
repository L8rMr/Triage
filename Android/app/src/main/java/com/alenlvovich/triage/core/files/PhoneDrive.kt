package com.alenlvovich.triage.core.files

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull
import java.io.File
import java.io.RandomAccessFile
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.nio.file.attribute.BasicFileAttributes
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import kotlin.concurrent.thread

/**
 * This phone's own files, answering the same questions a Mac or PC does ("list", "search", "toolScan", "trash"…) in the
 * same words. So the Files screens work on the phone as they are, and a computer can ask the phone just as the phone
 * asks a computer. Nothing outside [roots] is ever read or touched, whoever asks and however the path is written.
 *
 * Android has no Trash for files, so this keeps one: a hidden folder on the same storage, emptied after 30 days.
 */
class PhoneDrive(
    private val roots: List<Pair<String, File>>,
    private val now: () -> Long = System::currentTimeMillis,
    /** A small JPEG of a picture, video, or PDF (Android draws it; tests don't need to). */
    private val thumb: (File, Int) -> ByteArray? = { _, _ -> null },
    /** Something changed on disk, so the Gallery and other apps should look again. */
    private val changed: (List<File>) -> Unit = {},
) {
    class Refused(message: String) : Exception(message)

    companion object {
        const val TRASH = ".Triage Trash"
        const val KEEP_DAYS = 30
        const val PIECE = 4 shl 20
        /** Everything the phone can answer about itself. */
        val READ = setOf("favorites", "list", "search", "thumb", "fetch", "toolScan", "phoneSpace")
        val WRITE = setOf("rename", "mkdir", "move", "copy", "trash", "untrash", "upload")
        /** The most a listing or a scan holds. */
        const val MOST = 20_000

        val IMAGES = setOf("jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp", "dng", "raw", "avif")
        val VIDEOS = setOf("mp4", "mov", "mkv", "avi", "webm", "3gp", "m4v", "ts")
        val AUDIO = setOf("mp3", "m4a", "wav", "flac", "ogg", "opus", "aac", "amr")
        val DOCS = setOf("pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "csv", "rtf", "epub", "pages", "numbers", "key")
        val ARCHIVES = setOf("zip", "rar", "7z", "tar", "gz", "xz", "bz2")
        val INSTALLERS = setOf("apk", "apks", "xapk", "apkm")

        fun kind(name: String): String = when (name.substringAfterLast('.', "").lowercase()) {
            in IMAGES -> "photos"; in VIDEOS -> "videos"; in AUDIO -> "audio"; in DOCS -> "documents"
            in ARCHIVES -> "archives"; in INSTALLERS -> "installers"; else -> "other"
        }
    }

    // MARK: Asking

    /** Throws [Refused] with words a person can read. Call it off the main thread. */
    fun answer(op: String, a: JsonObject): JsonObject = when (op) {
        "favorites" -> obj("places" to places())
        "list" -> obj("entries" to list(at(a.s("path")), a.b("hidden") ?: false))
        "search" -> obj("hits" to search(a.s("q") ?: "", a.s("scope")?.let { at(it) }, (a.l("limit") ?: 200).toInt()))
        "thumb" -> obj("jpg" to thumb(at(a.s("path")), (a.l("size") ?: 80).toInt().coerceIn(32, 1024))?.let { b64(it) })
        "fetch" -> fetch(at(a.s("path")), a.l("offset") ?: 0, (a.l("max") ?: PIECE.toLong()).coerceIn(1, PIECE.toLong()))
        "rename" -> rename(at(a.s("path")), a.s("name") ?: "")
        "mkdir" -> { val d = free(at(a.s("dir")), clean(a.s("name") ?: "")); if (!d.mkdir()) throw Refused("Couldn't make that folder"); obj("path" to d.path) }
        "move" -> obj("done" to carry(a.list("paths"), at(a.s("dir")), move = true))
        "copy" -> obj("done" to carry(a.list("paths"), at(a.s("dir")), move = false))
        "trash" -> obj("trashed" to trash(a.list("paths")))
        "untrash" -> obj("done" to untrash(a.list("paths")))
        "upload" -> upload(a)
        "toolScan" -> scan(a)
        "phoneSpace" -> space()
        else -> throw Refused("This phone can't do that yet. Update Triage on it.")
    }

    // MARK: Where things may be

    private val real = roots.map { it.first to it.second.canonicalFile }

    /** The file a path means, if it's really inside this phone's shared storage (links and ".." are followed first). */
    fun at(path: String?): File {
        if (path.isNullOrEmpty()) throw Refused("No file was named")
        val home = real.first().second
        val f = (if (path == "~") home else if (path.startsWith("~/")) File(home, path.drop(2)) else File(path)).canonicalFile
        if (real.none { inside(f, it.second) }) throw Refused("That's outside this phone's shared storage")
        return f
    }

    private fun inside(f: File, root: File) = f == root || f.path.startsWith(root.path + File.separator)
    private fun rootOf(f: File) = real.first { inside(f, it.second) }.second
    private fun bin(root: File) = File(root, TRASH)
    private fun inBin(f: File) = inside(f, bin(rootOf(f)))
    /** What must stay where it is: the storage itself, its usual folders, other apps' folders, and the Trash. */
    private fun fixed(f: File): Boolean {
        val r = rootOf(f)
        return f == r || f == bin(r) || inside(f, File(r, "Android")) || (f.parentFile == r && f.name in setOf("DCIM", "Download", "Pictures", "Movies", "Music", "Documents", "Android"))
    }

    private fun clean(name: String): String {
        val n = name.trim()
        if (n.isEmpty() || n == "." || n == ".." || n.any { it in "/\\:*?\"<>|" || it < ' ' } || n.toByteArray().size > 240) throw Refused("That name can't be used")
        return n
    }

    /** A name nobody has yet: "photo.jpg", then "photo 2.jpg". */
    private fun free(dir: File, name: String): File {
        if (!dir.isDirectory) throw Refused("That folder isn't there any more")
        var f = File(dir, name)
        val dot = name.lastIndexOf('.').takeIf { it > 0 } ?: name.length
        var n = 2
        while (f.exists()) f = File(dir, "${name.take(dot)} ${n++}${name.drop(dot)}")
        return f
    }

    // MARK: Looking

    private fun entry(f: File): JsonObject? {
        val at = runCatching { Files.readAttributes(f.toPath(), BasicFileAttributes::class.java) }.getOrNull() ?: return null
        return obj("name" to f.name, "path" to f.path, "dir" to at.isDirectory, "size" to if (at.isDirectory) null else at.size(),
            "modified" to at.lastModifiedTime().toMillis() / 1000.0, "trashable" to (!fixed(f) && !inBin(f)))
    }

    private fun places(): List<JsonObject> {
        val out = mutableListOf<JsonObject>()
        for ((i, r) in real.withIndex()) {
            val (name, root) = r
            out += obj("name" to name, "path" to root.path, "symbol" to if (i == 0) "iphone" else "externaldrive")
            if (i > 0) continue
            for ((dir, label, icon) in listOf(Triple("Download", "Downloads", "arrow.down.circle"), Triple("DCIM", "Camera", "photo.on.rectangle"),
                Triple("Pictures", "Pictures", "photo.on.rectangle"), Triple("Movies", "Movies", "film"), Triple("Music", "Music", "music.note"), Triple("Documents", "Documents", "doc")))
                if (File(root, dir).isDirectory) out += obj("name" to label, "path" to File(root, dir).path, "symbol" to icon)
            if (bin(root).list()?.isNotEmpty() == true) out += obj("name" to "Trash", "path" to bin(root).path, "symbol" to "trash")
        }
        return out
    }

    private fun list(dir: File, hidden: Boolean): List<JsonObject> {
        // the Trash shows what was thrown away, not how it's kept
        if (dir == bin(rootOf(dir))) return dir.listFiles().orEmpty().mapNotNull { it.listFiles()?.firstOrNull { f -> f.name != ".from" } }.mapNotNull { entry(it) }
        val all = dir.listFiles() ?: throw Refused(if (dir.isDirectory) "Android doesn't let any app look in there" else "That folder isn't there any more")
        return all.asSequence().filter { hidden || !it.name.startsWith(".") }.take(MOST).mapNotNull { entry(it) }.toList()
    }

    /** Every file in a folder and below, never following links, skipping the Trash and other apps' folders. */
    private fun walk(from: File, each: (File) -> Boolean) {
        val stack = ArrayDeque(listOf(from))
        while (stack.isNotEmpty()) {
            for (f in stack.removeLast().listFiles() ?: continue) {
                if (f.name.startsWith(".") || Files.isSymbolicLink(f.toPath())) continue
                if (f.isDirectory) { if (f != File(rootOf(f), "Android")) stack.addLast(f) } else if (!each(f)) return
            }
        }
    }

    // MARK: Search in plain words

    /** What "big videos in Downloads from last week" asks for. */
    data class Wanted(val words: List<String>, val kinds: Set<String>, val exts: Set<String>, val minBytes: Long, val since: Long, val until: Long, val folder: String?, val bySize: Boolean, val byDate: Boolean)

    fun understand(q: String): Wanted {
        var t = " " + q.lowercase().replace(Regex("[?!,.]+(\\s|$)"), " ") + " "
        fun take(r: String): MatchResult? { val m = Regex(r).find(t) ?: return null; t = t.removeRange(m.range).let { it.take(m.range.first) + " " + it.drop(m.range.first) }; return m }
        val day = 86_400_000L; val n = now()
        var min = 0L; var since = 0L; var until = Long.MAX_VALUE; var bySize = false; var byDate = false
        take(" (?:over|bigger than|larger than|more than|above) (\\d+(?:\\.\\d+)?) ?(kb|mb|gb)\\b")?.let { m ->
            min = (m.groupValues[1].toDouble() * when (m.groupValues[2]) { "kb" -> 1e3; "mb" -> 1e6; else -> 1e9 }).toLong(); bySize = true
        }
        if (take(" (?:largest|biggest)\\b") != null) bySize = true
        if (take(" (?:big|large|huge)\\b") != null) { bySize = true; if (min == 0L) min = 50_000_000 }
        if (take(" (?:newest|latest|recent)\\b") != null) byDate = true
        when {
            take(" (?:from |modified |taken )?today\\b") != null -> since = n - day
            take(" (?:from |modified |taken )?yesterday\\b") != null -> { since = n - 2 * day; until = n - day }
            take(" (?:from |modified |taken )?(?:this|last|past|the past|the last) week\\b") != null -> since = n - 7 * day
            take(" (?:from |modified |taken )?(?:this|last|past|the past|the last) month\\b") != null -> since = n - 31 * day
            take(" (?:from |modified |taken )?(?:this|last|past|the past|the last) year\\b") != null -> since = n - 366 * day
            else -> take(" older than (\\d+|a|one) (day|week|month|year)s?\\b")?.let { m ->
                until = n - (m.groupValues[1].toLongOrNull() ?: 1) * when (m.groupValues[2]) { "day" -> 1; "week" -> 7; "month" -> 31; else -> 366 } * day
            }
        }
        val kinds = mutableSetOf<String>(); val exts = mutableSetOf<String>(); val words = mutableListOf<String>()
        if (take(" screen ?shots?\\b") != null) { kinds += "photos"; words += "screenshot" }
        for ((r, k) in listOf("photos?|pictures?|images?|pics?" to "photos", "videos?|movies?|clips?" to "videos", "songs?|audio|music|recordings?" to "audio",
            "documents?|docs?" to "documents", "zips?|archives?" to "archives", "installers?|apks?" to "installers"))
            while (take(" (?:$r)\\b") != null) kinds += k
        take(" (pdf|csv|txt|docx?|xlsx?|pptx?|heic|gif|png|jpe?g)s?\\b")?.let { exts += it.groupValues[1].let { e -> if (e == "jpg" || e == "jpeg") "jpg" else e } }
        val folder = take(" in (?:my |the )?([\\p{L}\\d _-]+?)(?: folder)? *$")?.groupValues?.get(1)?.trim()
        val stop = setOf("the", "a", "an", "my", "all", "of", "from", "files", "file", "find", "show", "me", "any", "with", "named", "called", "and", "that", "are", "is", "on", "phone")
        words += t.split(Regex("\\s+")).filter { it.isNotBlank() && it !in stop }
        return Wanted(words, kinds, exts, min, since, until, folder, bySize, byDate)
    }

    private fun search(q: String, scope: File?, limit: Int): List<JsonObject> {
        val w = understand(q)
        var from = listOf(scope ?: real.first().second) + if (scope == null) real.drop(1).map { it.second } else emptyList()
        var words = w.words
        if (w.folder != null && scope == null) {
            val named = listOf(w.folder, w.folder.removeSuffix("s")).firstNotNullOfOrNull { n -> from[0].listFiles()?.firstOrNull { it.isDirectory && it.name.equals(n, true) } }
                ?: if (w.folder in setOf("camera", "camera roll")) File(from[0], "DCIM").takeIf { it.isDirectory } else null
            if (named != null) from = listOf(named) else words = words + w.folder.split(' ')
        }
        val hits = mutableListOf<File>()
        for (r in from) walk(r) { f ->
            val low = f.name.lowercase()
            if (words.all { it in low || (it == "screenshot" && "screenshot" in f.path.lowercase()) } && (w.kinds.isEmpty() || kind(f.name) in w.kinds)
                && (w.exts.isEmpty() || low.substringAfterLast('.', "").let { if (it == "jpeg") "jpg" else it } in w.exts)
                && (w.minBytes == 0L || f.length() >= w.minBytes) && (w.since == 0L || f.lastModified() >= w.since) && (w.until == Long.MAX_VALUE || f.lastModified() < w.until)) hits += f
            hits.size < MOST
        }
        val sorted = when { w.bySize -> hits.sortedByDescending { it.length() }; else -> hits.sortedByDescending { it.lastModified() } }
        return sorted.take(limit.coerceIn(1, 1000)).mapNotNull { entry(it) }
    }

    // MARK: Changing

    private fun fetch(f: File, offset: Long, max: Long): JsonObject {
        if (!f.isFile) throw Refused("That file isn't there any more")
        RandomAccessFile(f, "r").use { r ->
            val size = r.length()
            val n = (size - offset).coerceIn(0, max).toInt()
            val b = ByteArray(n); r.seek(offset.coerceIn(0, size)); r.readFully(b)
            return obj("data" to b64(b), "size" to size, "done" to (offset + n >= size))
        }
    }

    private fun rename(f: File, name: String): JsonObject {
        if (fixed(f) || inBin(f)) throw Refused("“${f.name}” has to keep its name")
        val to = File(f.parentFile, clean(name))
        // only the capitals changed: it's the same file to a phone's storage
        if (to.exists() && !to.path.equals(f.path, true)) throw Refused("There's already a “${to.name}” here")
        if (!f.renameTo(to)) throw Refused("Couldn't rename “${f.name}”")
        changed(listOf(f, to))
        return obj("path" to to.path)
    }

    private fun carry(paths: List<String>, dir: File, move: Boolean): List<String> {
        if (inBin(dir)) throw Refused("Use Move to Trash for that")
        val done = mutableListOf<String>(); var why: String? = null
        for (p in paths) try {
            val f = at(p)
            if (move && fixed(f)) throw Refused("“${f.name}” has to stay where it is")
            if (f.isDirectory && inside(dir, f)) throw Refused("“${f.name}” can't go inside itself")
            if (move && f.parentFile == dir) { done += f.path; continue }
            val to = free(dir, f.name)
            if (!move) copyWhole(f, to) else if (!f.renameTo(to)) { copyWhole(f, to); if (!f.deleteRecursively()) throw Refused("Copied “${f.name}”, but the original couldn't be removed") }
            changed(listOf(f, to)); done += to.path
        } catch (e: Exception) { why = e.message ?: "Couldn't do that" }
        if (done.isEmpty() && why != null) throw Refused(why)
        return done
    }

    /** All of it or none of it: a copy cut short is never left looking whole. */
    private fun copyWhole(from: File, to: File) {
        val part = File(to.parentFile, ".${UUID.randomUUID()}.part")
        try {
            from.walkTopDown().onEnter { !Files.isSymbolicLink(it.toPath()) }.forEach { f ->
                val t = if (f == from) part else File(part, f.relativeTo(from).path)
                if (f.isDirectory) t.mkdirs() else Files.copy(f.toPath(), t.toPath(), StandardCopyOption.COPY_ATTRIBUTES)
            }
            if (!part.renameTo(to)) throw Refused("Couldn't write “${to.name}”")
        } catch (e: java.io.IOException) { throw Refused(if (part.usableSpace in 0..1_000_000) "This phone is out of space" else "Couldn't copy “${from.name}”") }
        finally { if (part.exists()) part.deleteRecursively() }
    }

    private fun trash(paths: List<String>): List<String> {
        val done = mutableListOf<String>(); var why: String? = null
        for (p in paths) try {
            val f = at(p)
            // thrown away a second time, from the Trash itself: gone for good
            if (inBin(f)) { val slot = slotOf(f) ?: throw Refused("Couldn't delete that"); if (!slot.deleteRecursively()) throw Refused("Couldn't delete “${f.name}”"); done += p; continue }
            if (fixed(f)) throw Refused("“${f.name}” has to stay")
            if (!f.exists()) throw Refused("“${f.name}” isn't there any more")
            val slot = File(bin(rootOf(f)), "${now()}-${UUID.randomUUID().toString().take(8)}")
            if (!slot.mkdirs()) throw Refused("Couldn't open the Trash")
            // keeps the Gallery from showing what's been thrown away
            File(slot.parentFile, ".nomedia").createNewFile()
            File(slot, ".from").writeText(f.path)
            if (!f.renameTo(File(slot, f.name))) { slot.deleteRecursively(); throw Refused("Couldn't move “${f.name}” to the Trash") }
            changed(listOf(f)); done += p
        } catch (e: Exception) { why = e.message ?: "Couldn't do that" }
        if (done.isEmpty() && why != null) throw Refused(why)
        return done
    }

    private fun slotOf(f: File): File? { var s: File? = f; val b = bin(rootOf(f)); while (s != null && s.parentFile != b) s = s.parentFile; return s?.takeIf { it.isDirectory } }

    /** Back to where each came from (its folder is made again if it's gone too). */
    private fun untrash(paths: List<String>): List<String> {
        val done = mutableListOf<String>()
        for (p in paths) {
            val f = at(p); if (!inBin(f)) throw Refused("That isn't in the Trash")
            val slot = slotOf(f) ?: throw Refused("That isn't in the Trash")
            val thing = slot.listFiles()?.firstOrNull { it.name != ".from" } ?: continue
            val home = at(File(slot, ".from").takeIf { it.isFile }?.readText() ?: File(rootOf(f), f.name).path)
            home.parentFile?.mkdirs()
            val to = free(home.parentFile!!, home.name)
            if (!thing.renameTo(to)) throw Refused("Couldn't put “${thing.name}” back")
            slot.deleteRecursively(); changed(listOf(to)); done += to.path
        }
        return done
    }

    /** What's been in the Trash for 30 days goes. Run once a day. */
    fun sweep() {
        for ((_, r) in real) for (s in bin(r).listFiles().orEmpty())
            if ((s.name.substringBefore('-').toLongOrNull() ?: continue) < now() - KEEP_DAYS * 86_400_000L) s.deleteRecursively()
        for (u in uploads.values.filter { now() - it.at > 3_600_000 }) { u.part.delete(); uploads.remove(u.id) }
    }

    private class Upload(val id: String, val part: File, val dir: File, val name: String, @Volatile var at: Long)
    private val uploads = java.util.concurrent.ConcurrentHashMap<String, Upload>()

    private fun upload(a: JsonObject): JsonObject {
        val data = runCatching { Base64.getDecoder().decode(a.s("data") ?: "") }.getOrNull() ?: throw Refused("That piece arrived damaged")
        val u = a.s("upload")?.let { uploads[it] ?: throw Refused("That upload stopped. Start it again.") } ?: run {
            val dir = at(a.s("dir")); if (inBin(dir)) throw Refused("Pick another folder")
            if (!dir.isDirectory) throw Refused("That folder isn't there any more")
            val id = UUID.randomUUID().toString()
            Upload(id, File(dir, ".$id.part"), dir, clean(a.s("name") ?: ""), now()).also { uploads[id] = it }
        }
        u.at = now()
        try { java.io.FileOutputStream(u.part, true).use { it.write(data) } }
        catch (e: java.io.IOException) { u.part.delete(); uploads.remove(u.id); throw Refused(if (u.dir.usableSpace < 1_000_000) "This phone is out of space" else "Couldn't write in that folder") }
        if (a.b("last") != true) return obj("upload" to u.id)
        uploads.remove(u.id)
        val to = free(u.dir, u.name)
        if (!u.part.renameTo(to)) { u.part.delete(); throw Refused("Couldn't save “${u.name}”") }
        changed(listOf(to))
        return obj("target" to to.path)
    }

    // MARK: Duplicates and forgotten files

    private class Scan { @Volatile var running = false; @Volatile var stop = false; @Volatile var status = ""; @Volatile var groups: List<List<JsonObject>> = emptyList(); @Volatile var items: List<JsonObject> = emptyList() }
    private val scans = mapOf("dupes" to Scan(), "forgotten" to Scan())

    private fun scan(a: JsonObject): JsonObject {
        val kind = a.s("kind") ?: ""
        val s = scans[kind] ?: throw Refused("This phone can't look for that")
        when (a.s("action")) {
            "stop" -> s.stop = true
            "start" -> synchronized(s) {
                if (!s.running) {
                    s.running = true; s.stop = false; s.status = "Looking…"; s.groups = emptyList(); s.items = emptyList()
                    val root = a.s("root")?.let { at(it) } ?: real.first().second
                    val min = ((a["minMB"] as? JsonPrimitive)?.doubleOrNull ?: 1.0) * 1e6
                    val months = a.l("months") ?: 12
                    thread(name = "phone-$kind", isDaemon = true, priority = Thread.MIN_PRIORITY) {
                        try { if (kind == "dupes") dupes(s, root, min.toLong()) else forgotten(s, root, min.toLong(), months) }
                        catch (e: Exception) { s.status = "Stopped: ${e.message}" }
                        finally { s.running = false }
                    }
                }
            }
        }
        return if (kind == "dupes") obj("running" to s.running, "status" to s.status, "groups" to s.groups) else obj("running" to s.running, "status" to s.status, "items" to s.items)
    }

    /** Same size first, then the same start and end, then the whole thing: only files that match byte for byte count. */
    private fun dupes(s: Scan, root: File, min: Long) {
        val bySize = HashMap<Long, MutableList<File>>(); var seen = 0
        walk(root) { f -> val n = f.length(); if (n >= maxOf(min, 1)) bySize.getOrPut(n) { mutableListOf() } += f; if (++seen % 200 == 0) s.status = "Looked at $seen files…"; !s.stop }
        val near = bySize.values.filter { it.size > 1 }.flatMap { g -> g.groupBy { edges(it) }.filter { it.key != null }.values }.filter { it.size > 1 }.sortedByDescending { it[0].length() }
        val out = mutableListOf<List<JsonObject>>(); var done = 0; val all = near.sumOf { it.size }
        for (g in near) {
            val same = g.groupBy { f -> s.status = "Comparing ${++done} of $all…"; if (s.stop) null else whole(f) { s.stop } }.filter { it.key != null }.values.filter { it.size > 1 }
            for (m in same) out += m.sortedBy { it.lastModified() }.map { obj("path" to it.path, "size" to it.length(), "modified" to it.lastModified() / 1000.0) }
            s.groups = out.toList()
            if (s.stop) break
        }
        s.status = if (s.stop) "Stopped" else ""
    }

    private fun edges(f: File): String? = runCatching {
        RandomAccessFile(f, "r").use { r ->
            val n = minOf(r.length(), 65_536L).toInt(); val b = ByteArray(n); val d = MessageDigest.getInstance("SHA-256")
            r.readFully(b); d.update(b); r.seek(r.length() - n); r.readFully(b); d.update(b)
            b64(d.digest())
        }
    }.getOrNull()

    private fun whole(f: File, stop: () -> Boolean): String? = runCatching {
        val d = MessageDigest.getInstance("SHA-256"); val b = ByteArray(1 shl 18)
        f.inputStream().use { i -> while (true) { val n = i.read(b); if (n < 0) break; if (stop()) return null; d.update(b, 0, n) } }
        b64(d.digest())
    }.getOrNull()

    /** Android doesn't keep when a file was last opened, so this goes by when it was last changed. */
    private fun forgotten(s: Scan, root: File, min: Long, months: Long) {
        val before = now() - months * 2_629_746_000L; val out = mutableListOf<File>()
        walk(root) { f -> if (f.length() >= min && f.lastModified() < before) out += f; !s.stop }
        s.items = out.sortedByDescending { it.length() }.take(500).map { obj("path" to it.path, "size" to it.length(), "used" to it.lastModified() / 1000.0) }
        s.status = ""
    }

    /** What's taking up room, by kind. */
    private fun space(): JsonObject {
        val root = real.first().second; val by = HashMap<String, LongArray>()
        walk(root) { f -> by.getOrPut(kind(f.name)) { LongArray(2) }.let { it[0] += f.length(); it[1]++ }; true }
        val t = bin(root).walkTopDown().filter { it.isFile }.sumOf { it.length() }
        return obj("total" to root.totalSpace, "free" to root.usableSpace, "trash" to t,
            "kinds" to by.entries.sortedByDescending { it.value[0] }.map { obj("kind" to it.key, "bytes" to it.value[0], "count" to it.value[1]) })
    }
}

private fun b64(b: ByteArray) = Base64.getEncoder().encodeToString(b)
private fun el(v: Any?): JsonElement = when (v) {
    null -> JsonNull; is JsonElement -> v; is String -> JsonPrimitive(v); is Number -> JsonPrimitive(v); is Boolean -> JsonPrimitive(v)
    is Iterable<*> -> JsonArray(v.map { el(it) }); else -> JsonPrimitive(v.toString())
}
private fun obj(vararg p: Pair<String, Any?>) = JsonObject(p.filter { it.second != null }.associate { it.first to el(it.second) })
private fun JsonObject.s(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
private fun JsonObject.b(k: String) = (this[k] as? JsonPrimitive)?.booleanOrNull
private fun JsonObject.l(k: String) = (this[k] as? JsonPrimitive)?.let { it.longOrNull ?: it.doubleOrNull?.toLong() }
private fun JsonObject.list(k: String) = (this[k] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
