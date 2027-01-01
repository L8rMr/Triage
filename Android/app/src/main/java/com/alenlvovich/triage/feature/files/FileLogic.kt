package com.alenlvovich.triage.feature.files

import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.SpaceTarget
import java.time.LocalDate

// The Files feature's pure logic (no Android here, so it's unit tested): paths the way NSString does them on the
// iPhone, sorting, and the sentences the screens show.

object Paths {
    /** NSString.lastPathComponent: "/Users/me/a.txt" → "a.txt", "/" → "/". Works for "C:\\Users\\me" too. */
    fun name(path: String): String {
        if (path.isEmpty()) return ""
        val t = path.trimEnd('/', '\\')
        if (t.isEmpty()) return "/"
        val i = maxOf(t.lastIndexOf('/'), t.lastIndexOf('\\'))
        return if (i < 0) t else t.substring(i + 1).ifEmpty { t }
    }

    /** NSString.deletingLastPathComponent: "/Users/me/a.txt" → "/Users/me", "/a" → "/", "a" → "". */
    fun parent(path: String): String {
        val t = path.trimEnd('/', '\\')
        if (t.isEmpty()) return if (path.isEmpty()) "" else path.take(1)
        val i = maxOf(t.lastIndexOf('/'), t.lastIndexOf('\\'))
        return when {
            i < 0 -> ""
            i == 0 -> t.substring(0, 1)
            // "C:\\Users" → "C:\\" (a drive root keeps its slash)
            i == 2 && t[1] == ':' -> t.substring(0, 3)
            else -> t.substring(0, i)
        }
    }

    /** The extension, lowercased ("" for none or a folder-ish name). */
    fun ext(name: String): String {
        val n = name(name)
        val i = n.lastIndexOf('.')
        return if (i <= 0 || i == n.lastIndex) "" else n.substring(i + 1).lowercase()
    }

    /** NSString.deletingPathExtension on the name. */
    fun base(name: String): String {
        val n = name(name)
        val i = n.lastIndexOf('.')
        return if (i <= 0) n else n.substring(0, i)
    }

    /** "~/Downloads" instead of "/Users/me/Downloads" (String.tildePath on the iPhone). */
    fun tilde(path: String, home: String?): String {
        if (home.isNullOrEmpty() || !path.startsWith(home)) return path
        return "~" + path.substring(home.length)
    }

    /** Join a folder and a name with the folder's own separator. */
    fun join(dir: String, name: String): String {
        val sep = if (dir.contains('\\') && !dir.contains('/')) "\\" else "/"
        return if (dir.endsWith(sep)) dir + name else dir + sep + name
    }

    /** The top of the tree: nothing above it to go up to. */
    fun isRoot(path: String) = path == "/" || path.isEmpty() || Regex("^[A-Za-z]:\\\\?$").matches(path)

    /** A name the phone can save under (no slashes or control characters). */
    fun safeName(name: String): String = name.replace(Regex("[/\\\\:*?\"<>|\\u0000-\\u001F]"), "_").trim().ifEmpty { "file" }
}

/** What the button in a Files search box narrows things down to. It's turned into the plain words every version of Triage on a computer already understands. */
data class FileFilter(val kind: String = "", val changed: String = "", val size: String = "", val order: String = "") {
    val on get() = this != FileFilter()
    /** The filters first: a folder ("in downloads") has to end what's asked. */
    fun asked(typed: String) = listOf(order, kind, size, changed, typed.trim()).filter { it.isNotEmpty() }.joinToString(" ")
    /** What's picked, each with the filter that's left without it. */
    fun picked(phone: Boolean) = Part.entries.mapNotNull { p -> p.options(phone).firstOrNull { it.first == p.of(this) }?.let { it.second to p.set(this, "") } }

    enum class Part(val title: String, val of: (FileFilter) -> String, val set: (FileFilter, String) -> FileFilter) {
        Kind("Kind", { it.kind }, { f, v -> f.copy(kind = v) }), Changed("Changed", { it.changed }, { f, v -> f.copy(changed = v) }),
        Size("Size", { it.size }, { f, v -> f.copy(size = v) }), Order("Order", { it.order }, { f, v -> f.copy(order = v) });
        fun options(phone: Boolean): List<Pair<String, String>> = when (this) {
            Kind -> listOf("photo" to "Photos", "video" to "Videos", "screenshot" to "Screenshots", "pdf" to "PDFs", "doc" to "Documents", "audio" to "Music and audio", "zip" to "Archives", "installer" to "Installers")
            Changed -> listOf("today" to "Today", "this week" to "This week", "this month" to "This month", "this year" to "This year", if (phone) "older than 1 year" to "Over a year old" else "last year" to "Last year")
            Size -> listOf("over 10 mb" to "Over 10 MB", "over 100 mb" to "Over 100 MB", "over 1 gb" to "Over 1 GB")
            Order -> listOf("largest" to "Largest first", "newest" to "Newest first")
        }
    }
    companion object {
        private val ordered = Regex("\\b(largest|biggest|newest|latest)\\b", RegexOption.IGNORE_CASE)
        /** Asked for the largest or the newest: that's the order, whatever folders are sorted by. */
        fun ownOrder(asked: String) = ordered.containsMatchIn(asked)
        /** A filter in a route, and back. */
        fun of(s: String?) = s?.split('|')?.takeIf { it.size == 4 }?.let { FileFilter(it[0], it[1], it[2], it[3]) } ?: FileFilter()
    }
    fun route() = listOf(kind, changed, size, order).joinToString("|")
}

/** The four orders the iPhone's Sort By menu offers. */
enum class FileSort(val key: String, val label: String) {
    Name("name", "Name"), Date("date", "Date Modified"), Size("size", "Size"), Kind("kind", "Kind");
    companion object { fun of(key: String?) = entries.firstOrNull { it.key == key } ?: Name }
}

/** Finder-ish "natural" order: "file2" before "file10", case ignored (localizedStandardCompare). */
val naturalOrder: Comparator<String> = Comparator { a, b ->
    var i = 0; var j = 0
    while (i < a.length && j < b.length) {
        val ca = a[i]; val cb = b[j]
        if (ca.isDigit() && cb.isDigit()) {
            var ei = i; while (ei < a.length && a[ei].isDigit()) ei++
            var ej = j; while (ej < b.length && b[ej].isDigit()) ej++
            val na = a.substring(i, ei).trimStart('0'); val nb = b.substring(j, ej).trimStart('0')
            if (na.length != nb.length) return@Comparator na.length - nb.length
            val c = na.compareTo(nb)
            if (c != 0) return@Comparator c
            i = ei; j = ej
        } else {
            val c = ca.lowercaseChar().compareTo(cb.lowercaseChar())
            if (c != 0) return@Comparator c
            i++; j++
        }
    }
    (a.length - i) - (b.length - j)
}

fun sortEntries(list: List<FileEntry>, sort: FileSort): List<FileEntry> = when (sort) {
    FileSort.Date -> list.sortedByDescending { it.modified ?: 0.0 }
    FileSort.Size -> list.sortedByDescending { it.size ?: -1.0 }
    FileSort.Kind -> list.sortedWith { x, y ->
        val a = if (x.isDir) "" else Paths.ext(x.name)
        val b = if (y.isDir) "" else Paths.ext(y.name)
        if (a == b) naturalOrder.compare(x.name, y.name) else a.compareTo(b)
    }
    FileSort.Name -> list.sortedWith { x, y ->
        if (x.isDir != y.isDir) (if (x.isDir) -1 else 1) else naturalOrder.compare(x.name, y.name)
    }
}

object FileWords {
    fun totalBytes(items: List<FileEntry>) = items.mapNotNull { it.size }.sum()

    /** "Move Report.pdf (2.1 MB) to the Trash?" / "Move 3 items (12 MB) to the Recycle Bin?" */
    fun trashTitle(items: List<FileEntry>, trash: String): String {
        val size = Fmt.bytes(totalBytes(items))
        return if (items.size == 1) "Move ${items[0].name} ($size) to the $trash?" else "Move ${items.size} items ($size) to the $trash?"
    }

    fun movedOrCopied(op: String, count: Int, dir: String) =
        "${if (op == "move") "Moved" else "Copied"} $count item${if (count == 1) "" else "s"} to ${Paths.name(dir)}"

    fun sent(count: Int, mac: String) = "Sent $count file${if (count == 1) "" else "s"} to $mac"

    fun getting(i: Int, count: Int, name: String) = if (count == 1) "Getting $name…" else "Getting ${i + 1} of $count: $name"

    /** The selection bar's middle: "Select" or "3 · 12 MB". */
    fun selection(count: Int, bytes: Double) = if (count == 0) "Select" else "$count · ${Fmt.bytes(bytes)}"

    /** "Android 2026-12-06 1.jpg": the iPhone names photos "iPhone <date> <n>". */
    fun photoName(day: LocalDate, n: Int, ext: String) = "Android $day $n.${ext.ifEmpty { "jpg" }}"

    /** Ask the computer for a real thumbnail for these (Quick Look / the shell does pictures, PDFs and videos). */
    private val thumbExts = setOf("png", "jpg", "jpeg", "heic", "gif", "webp", "tiff", "pdf", "mov", "mp4", "m4v", "key", "pages", "numbers", "psd", "svg")
    fun wantsThumb(e: FileEntry) = !e.isDir && Paths.ext(e.name) in thumbExts

    fun isPdf(e: FileEntry) = !e.isDir && Paths.ext(e.name) == "pdf"
}

/** Free Up Space: which parts are ticked, and how much that comes to. Same rules as SpaceScreen on the iPhone. */
object SpaceLogic {
    /** The usual suggestions in words anyone knows; anything new from the computer shows as it comes (SpaceWords on the iPhone). */
    private val known = mapOf(
        "derived" to ("Leftovers from Xcode" to "A coding app. It makes these again when it needs them."),
        "simcache" to ("iPhone simulator leftovers" to "From a coding app. Made again when needed."),
        "npm" to ("Leftovers from coding tools" to "Downloaded again when needed."),
        "brew" to ("Homebrew downloads" to "Old installers it no longer needs."),
        "pip" to ("Leftovers from Python" to "A coding tool. Downloaded again when needed."),
        "logs" to ("App logs" to "Notes apps write and rarely read."),
        "olddl" to ("Old downloads" to "In Downloads for more than 90 days."),
        "bigdl" to ("Big recent downloads" to "Over 500 MB, from the last 90 days."),
    )
    fun title(t: SpaceTarget) = known[t.id]?.first ?: t.title
    fun detail(t: SpaceTarget) = known[t.id]?.second ?: t.detail

    enum class Tick { None, Some, All }

    fun cleanable(targets: List<SpaceTarget>) = targets.filter { it.id != "trash" && it.size > 0 }

    /** The safe ones start ticked. */
    fun initialPicks(targets: List<SpaceTarget>): Set<String> =
        targets.filter { it.safe && it.id != "trash" }.flatMap { it.parts }.map { it.path }.toSet()

    fun pickedBytes(targets: List<SpaceTarget>, picks: Set<String>) =
        cleanable(targets).flatMap { it.parts }.filter { it.path in picks }.sumOf { it.size }

    fun tick(t: SpaceTarget, picks: Set<String>): Tick {
        val n = t.parts.count { it.path in picks }
        return if (n == 0) Tick.None else if (n == t.parts.size) Tick.All else Tick.Some
    }

    fun toggle(path: String, picks: Set<String>) = if (path in picks) picks - path else picks + path

    fun toggleAll(t: SpaceTarget, picks: Set<String>): Set<String> {
        val all = t.parts.map { it.path }.toSet()
        return if (picks.containsAll(all)) picks - all else picks + all
    }

    /** What the clear does, before it does it. A Mac moves everything to its Trash. A PC deletes caches and puts your own files ([own] bytes) in its Recycle Bin. */
    fun question(groups: Int, own: Double, pc: Boolean, trash: String, undo: Boolean): String = when {
        pc && own <= 0 -> "Deleted right away. Apps make these again when they need them."
        pc -> "Your own files go to the $trash. The rest is deleted, and apps make it again."
        else -> (if (groups == 2) "Both go" else "They go") + " to the $trash" + (if (undo) ", and you can undo it." else ".") + " The space comes back when the $trash is emptied."
    }
}

/** Clips: "Safari · 5 minutes ago" under each one (empty parts left out). */
fun clipLine(source: String?, date: String) = listOf(source, date).filter { !it.isNullOrEmpty() }.joinToString(" · ")

/** PDF editor: the recent list keeps the six newest, newest first, no repeats. */
fun pushRecent(recent: List<String>, path: String, keep: Int = 6) = (listOf(path) + recent.filter { it != path }).take(keep)

/** Change words: amounts keep their right edge so columns of numbers stay lined up. */
fun looksNumeric(s: String) = Regex("^[\\$€£(\\-+]?\\s*[\\d.,]+\\)?%?$").matches(s.trim())
