package com.alenlvovich.triage.feature.files

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.files.PhoneDrive
import com.alenlvovich.triage.core.files.PhoneShare
import com.alenlvovich.triage.core.link.LinkException
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.decodeFromJsonElement
import java.io.File

/**
 * Whose files a screen shows: the computer's or this phone's. Both answer the same questions, so every Files screen
 * (and Duplicates and Forgotten Files) works on either without knowing which.
 */
@Stable
interface FileSource {
    val phone: Boolean
    suspend fun call(op: String, args: JsonObject = JsonObject(emptyMap())): JsonObject
    /** A file as something on this phone: downloaded from the computer, or simply where it is. */
    suspend fun get(path: String, to: () -> File, progress: (Double) -> Unit): File
}

suspend inline fun <reified T> FileSource.fetch(op: String, a: JsonObject = JsonObject(emptyMap()), field: String): T =
    try { WireJson.decodeFromJsonElement<T>(call(op, a)[field] ?: JsonNull) } catch (e: kotlinx.serialization.SerializationException) { throw LinkException("Something came back this phone can't read") }

object ComputerFiles : FileSource {
    override val phone = false
    override suspend fun call(op: String, args: JsonObject) = Core.repo.call(op, args)
    override suspend fun get(path: String, to: () -> File, progress: (Double) -> Unit): File {
        val link = Core.links.active.value
        return withContext(Dispatchers.IO) { link.download(path, to(), progress) }
    }
}

object ThisPhone : FileSource {
    override val phone = true
    override suspend fun call(op: String, args: JsonObject): JsonObject = withContext(Dispatchers.IO) {
        try { PhoneShare.drive.answer(op, args) } catch (e: PhoneDrive.Refused) { throw LinkException(e.message ?: "Couldn't do that") }
    }
    override suspend fun get(path: String, to: () -> File, progress: (Double) -> Unit): File = withContext(Dispatchers.IO) { PhoneShare.drive.at(path) }
}

val LocalFiles = staticCompositionLocalOf<FileSource> { ComputerFiles }

/** What to call things for the files on screen. */
data class FileWordsFor(val phone: Boolean, val name: String, val short: String, val trash: String, val finder: String, val home: String?, val canEdit: Boolean) {
    /** "your Mac", "this phone". */
    val whose get() = if (phone) "this phone" else "your $short"
}

@Composable
fun fileWords(): FileWordsFor {
    val src = LocalFiles.current
    if (src.phone) return remember { FileWordsFor(true, "this phone", "phone", "Trash", "Files", PhoneShare.home, true) }
    val link by Core.repo.link.collectAsState()
    val name by link.macName.collectAsState(); val info by link.info.collectAsState(); val mode by link.mode.collectAsState()
    @Suppress("UNUSED_VARIABLE") val pf by link.platform.collectAsState()
    val w = link.words
    return FileWordsFor(false, Core.links.computers.display(name), w.mac, w.trash, w.finder, info?.home, mode == "full")
}
