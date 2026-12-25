package com.alenlvovich.triage.feature.files

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.FileCopy
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.navigation.compose.currentBackStackEntryAsState
import com.alenlvovich.triage.core.files.PhoneShare
import com.alenlvovich.triage.core.files.Sharing
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.tools.DuplicatesScreen
import com.alenlvovich.triage.feature.tools.ForgottenScreen
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.composable
import androidx.navigation.navArgument
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Place
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.theme.Triage

/** The Files feature's routes. Tools links to [PDF], [CLIPS] and [SPACE]; Files opens folders with [folderRoute]. */
object FilesRoutes {
    const val FOLDER = "folder?path={path}&q={q}&global={global}&phone={phone}"
    const val PHONE_TOOL = "phonetool/{id}"
    const val PDF = "pdf"
    const val CLIPS = "clips"
    const val SPACE = "space"
}

fun folderRoute(path: String, query: String? = null, global: Boolean = false, phone: Boolean = false) =
    "folder?path=${Uri.encode(path)}&q=${Uri.encode(query ?: "")}&global=$global&phone=$phone"

/** Every Files route, added to the app's NavHost with one line in Nav.kt. */
fun NavGraphBuilder.filesRoutes(nav: NavHostController) {
    composable(FilesRoutes.FOLDER, arguments = listOf(
        navArgument("path") { type = NavType.StringType; defaultValue = "" },
        navArgument("q") { type = NavType.StringType; defaultValue = "" },
        navArgument("global") { type = NavType.BoolType; defaultValue = false },
        navArgument("phone") { type = NavType.BoolType; defaultValue = false },
    )) { e ->
        val a = e.arguments
        CompositionLocalProvider(LocalFiles provides if (a?.getBoolean("phone") == true) ThisPhone else ComputerFiles) {
            FolderScreen(nav, a?.getString("path").orEmpty(), a?.getBoolean("global") ?: false, a?.getString("q")?.ifEmpty { null })
        }
    }
    composable(FilesRoutes.PHONE_TOOL, arguments = listOf(navArgument("id") { type = NavType.StringType })) { e ->
        CompositionLocalProvider(LocalFiles provides ThisPhone) {
            if (e.arguments?.getString("id") == "forgotten") ForgottenScreen() else DuplicatesScreen()
        }
    }
    composable(FilesRoutes.PDF) { PdfEditorScreen(nav) }
    composable(FilesRoutes.CLIPS) { ClipsScreen(nav) }
    composable(FilesRoutes.SPACE) { SpaceScreen(nav) }
}

/** The "?" in a screen's corner: what it does, in one breath (helpTip on the iPhone). */
@Composable
fun HelpTip(text: String) {
    var open by remember { mutableStateOf(false) }
    IconButton(onClick = { open = true }) { Icon(Icons.AutoMirrored.Filled.HelpOutline, "Help", tint = Triage.palette.accent) }
    if (open) AlertDialog(onDismissRequest = { open = false }, text = { Text(text) },
        confirmButton = { TextButton(onClick = { open = false }) { Text("OK") } })
}

/** Files: this phone or any connected computer, one tap apart. */
@Composable
fun FilesScreen(nav: NavHostController, only: Boolean = false) {
    var phone by remember { mutableStateOf(only || Core.prefs.bool("files.phone")) }
    val active by Core.links.active.collectAsState()
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            if (!only) Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                WhoseChip("This phone", Icons.Filled.PhoneAndroid, phone) { phone = true; Core.prefs.putBool("files.phone", true) }
                for (l in Core.links.live) WhoseChip(l.macName.collectAsState().value, if (l.isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, !phone && l === active) {
                    phone = false; Core.prefs.putBool("files.phone", false); Core.links.select(l)
                }
            }
            CompositionLocalProvider(LocalFiles provides if (phone) ThisPhone else ComputerFiles) {
                if (phone) PhoneGate { PlacesList(nav) } else PlacesList(nav)
            }
        }
    }
}

@Composable
private fun WhoseChip(name: String, icon: ImageVector, on: Boolean, tap: () -> Unit) {
    val p = Triage.palette
    FilterChip(selected = on, onClick = tap, label = { Text(name) }, leadingIcon = { Icon(icon, null, Modifier.size(18.dp)) },
        colors = FilterChipDefaults.filterChipColors(labelColor = p.text, iconColor = p.secondary, selectedContainerColor = p.accent.copy(alpha = 0.18f), selectedLabelColor = p.accent, selectedLeadingIconColor = p.accent),
        border = FilterChipDefaults.filterChipBorder(true, on, borderColor = p.stroke, selectedBorderColor = p.accent))
}

/** Duplicate Finder looks on the computer, or on this phone. */
@Composable
fun WhoseDuplicates() {
    var phone by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    val name by Core.repo.macName.collectAsState("")
    val opts = listOf(false to Core.links.computers.display(name), true to "This phone")
    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                opts.forEachIndexed { i, (v, t) -> SegmentedButton(phone == v, { phone = v }, androidx.compose.material3.SegmentedButtonDefaults.itemShape(i, 2)) { Text(t, maxLines = 1) } }
            }
            androidx.compose.runtime.key(phone) {
                CompositionLocalProvider(LocalFiles provides if (phone) ThisPhone else ComputerFiles) { if (phone) PhoneGate { DuplicatesScreen() } else DuplicatesScreen() }
            }
        }
    }
}

/** Android asks the person once, on its own page, before any app may see the phone's files. */
@Composable
private fun PhoneGate(content: @Composable () -> Unit) {
    val p = Triage.palette; val ctx = LocalContext.current
    var ok by remember { mutableStateOf(PhoneShare.allowed()) }
    val old = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok = PhoneShare.allowed() }
    // back from Android's page
    LifecycleResumeEffect(Unit) { val now = PhoneShare.allowed(); if (now != ok) { ok = now; PhoneShare.share(PhoneShare.sharing.value) }; onPauseOrDispose { } }
    if (ok) return content()
    Column(Modifier.padding(12.dp).themedCard().padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Your phone's files, here", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
        Text("Browse and search this phone, find duplicates and big old files, and send things to your computers. Android keeps this off until you allow “All files access” for Triage. Your files stay on this phone unless you send them.", color = p.secondary)
        Button(onClick = {
            if (android.os.Build.VERSION.SDK_INT >= 30) runCatching { ctx.startActivity(PhoneShare.permissionPage(ctx)) } else old.launch(android.Manifest.permission.WRITE_EXTERNAL_STORAGE)
        }) { Text("Open Android's setting") }
    }
}

/** Places (the sidebar of the computer's file manager) and "Ask your Mac". */
@Composable
private fun PlacesList(nav: NavHostController) {
    val p = Triage.palette
    val src = LocalFiles.current
    val w = fileWords(); val macName = w.name
    val session by Core.repo.session.collectAsState(0)
    val entry by nav.currentBackStackEntryAsState()
    var places by remember(src) { mutableStateOf<List<Place>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var query by remember { mutableStateOf("") }

    LaunchedEffect(src, macName, session, entry) {
        runCatching { src.fetch<List<Place>>("favorites", field = "places") }.getOrNull()?.let { places = it }
        loading = false
    }
    fun ask(q: String) {
        val t = q.trim()
        if (t.isNotEmpty()) nav.navigate(folderRoute(w.home ?: "~", t, global = true, phone = src.phone))
    }

    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)) {
            item {
                com.alenlvovich.triage.ui.components.SearchField(query, { query = it }, "Ask: largest videos in Downloads", Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) { ask(query) }
            }
            item {
                Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    SectionLabel("Ask ${w.whose}", Modifier.weight(1f))
                    HelpTip(if (src.phone) "Browse this phone's folders. Ask in plain words (“big files in Downloads”). Tap a file to open it; long-press for Share, Send to a computer, Move, Rename, Info, and more." else "Browse your ${w.short}'s folders. Ask in plain words (“big files in Downloads”). Tap a file to open it; long-press for Share, Open on ${w.short}, Move, Rename, Info, and more.")
                }
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (s in listOf("largest videos", "big files in Downloads", "screenshots this week", "pdfs from last month", if (src.phone) "apk installers" else "dmg installers")) {
                        AssistChip(onClick = { ask(s) }, label = { Text(s) },
                            colors = AssistChipDefaults.assistChipColors(labelColor = p.accent), border = AssistChipDefaults.assistChipBorder(true, borderColor = p.stroke))
                    }
                }
            }
            item { SectionLabel("Places on $macName", Modifier.padding(start = 16.dp, top = 20.dp, bottom = 8.dp)) }
            item {
                Column(Modifier.padding(horizontal = 12.dp).themedCard()) {
                    if (loading) Box(Modifier.fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = p.accent) }
                    places.forEachIndexed { i, pl ->
                        if (i > 0) HorizontalDivider(color = p.stroke.copy(alpha = 0.6f), modifier = Modifier.padding(start = 52.dp))
                        Row(Modifier.fillMaxWidth().clickable { nav.navigate(folderRoute(pl.path, phone = src.phone)) }.padding(horizontal = 16.dp, vertical = 13.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            Icon(symbolIcon(pl.symbol), null, tint = p.accent)
                            Text(pl.name, color = p.text)
                        }
                    }
                }
            }
            if (src.phone) { item { PhoneRoom() }; item { PhoneTools(nav) }; item { PhoneSharing() } }
        }
    }
}


/** What's taking up room on this phone, by kind. */
@Composable
private fun PhoneRoom() {
    val p = Triage.palette; val src = LocalFiles.current
    var d by remember { mutableStateOf<JsonObject?>(null) }
    LaunchedEffect(Unit) { d = runCatching { src.call("phoneSpace") }.getOrNull() }
    val s = d ?: return
    fun n(o: JsonObject, k: String) = (o[k] as? JsonPrimitive)?.doubleOrNull ?: 0.0
    val total = n(s, "total"); val free = n(s, "free")
    val kinds = (s["kinds"] as? JsonArray).orEmpty().map { it as JsonObject }.map { ((it["kind"] as JsonPrimitive).content.replaceFirstChar { c -> c.uppercase() }) to n(it, "bytes") }.filter { it.second > 0 }
    val colors = listOf(p.accent, p.good, p.warn, p.accent.copy(alpha = 0.55f), p.good.copy(alpha = 0.55f), p.warn.copy(alpha = 0.55f), p.secondary)
    SectionLabel("Room", Modifier.padding(start = 16.dp, top = 20.dp, bottom = 8.dp))
    Column(Modifier.padding(horizontal = 12.dp).themedCard().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("${Fmt.bytes(free)} free of ${Fmt.bytes(total)}", color = p.text)
        Row(Modifier.fillMaxWidth().height(10.dp).clip(RoundedCornerShape(5.dp)).background(p.stroke)) {
            kinds.forEachIndexed { i, (_, b) -> val f = (b / total).toFloat(); if (f > 0.002f) Box(Modifier.weight(f).fillMaxHeight().background(colors[i % colors.size])) }
            val rest = 1f - kinds.map { (it.second / total).toFloat() }.filter { it > 0.002f }.sum(); if (rest > 0) Box(Modifier.weight(rest))
        }
        kinds.forEachIndexed { i, (k, b) ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(10.dp).clip(CircleShape).background(colors[i % colors.size])); Text(k, Modifier.weight(1f), color = p.text, style = MaterialTheme.typography.bodyMedium)
                Text(Fmt.bytes(b), color = p.secondary, style = MaterialTheme.typography.bodyMedium)
            }
        }
        Text("Apps and Android itself take up the rest; no app may look inside them.", color = p.secondary, style = MaterialTheme.typography.bodySmall)
    }
}

@Composable
private fun PhoneTools(nav: NavHostController) {
    val p = Triage.palette
    SectionLabel("Clean up", Modifier.padding(start = 16.dp, top = 20.dp, bottom = 8.dp))
    Column(Modifier.padding(horizontal = 12.dp).themedCard()) {
        for ((i, t) in listOf(Triple("dupes", "Duplicates", Icons.Filled.FileCopy), Triple("forgotten", "Forgotten Files", Icons.Filled.Schedule)).withIndex()) {
            if (i > 0) HorizontalDivider(color = p.stroke.copy(alpha = 0.6f), modifier = Modifier.padding(start = 52.dp))
            Row(Modifier.fillMaxWidth().clickable { nav.navigate("phonetool/${t.first}") }.padding(horizontal = 16.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Icon(t.third, null, tint = p.accent); Text(t.second, color = p.text)
            }
        }
    }
}

/** Whether the computers this phone is paired with may see its files. Only ever changed here, on the phone. */
@Composable
private fun PhoneSharing() {
    val p = Triage.palette
    val now by PhoneShare.sharing.collectAsState()
    SectionLabel("From your computers", Modifier.padding(start = 16.dp, top = 20.dp, bottom = 8.dp))
    Column(Modifier.padding(horizontal = 12.dp).themedCard()) {
        for ((i, o) in listOf(Triple(Sharing.Off, "Off", "Computers can't see this phone's files."), Triple(Sharing.Look, "Look and copy", "See this phone in Files on your Mac or PC, and copy from it."),
            Triple(Sharing.Full, "Look and change", "Also add, move, rename, and throw away.")).withIndex()) {
            if (i > 0) HorizontalDivider(color = p.stroke.copy(alpha = 0.6f), modifier = Modifier.padding(start = 16.dp))
            Row(Modifier.fillMaxWidth().clickable { PhoneShare.share(o.first) }.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f)) { Text(o.second, color = p.text); Text(o.third, color = p.secondary, style = MaterialTheme.typography.bodySmall) }
                RadioButton(selected = now == o.first, onClick = null, colors = RadioButtonDefaults.colors(selectedColor = p.accent, unselectedColor = p.secondary))
            }
        }
    }
    Text("Only computers paired with this phone, over the same encrypted connection, and only while Triage is open here.", Modifier.padding(horizontal = 28.dp, vertical = 8.dp), color = p.secondary, style = MaterialTheme.typography.bodySmall)
}
