package com.alenlvovich.triage.feature.files

import android.net.Uri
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
    const val FOLDER = "folder?path={path}&q={q}&global={global}"
    const val PDF = "pdf"
    const val CLIPS = "clips"
    const val SPACE = "space"
}

fun folderRoute(path: String, query: String? = null, global: Boolean = false) =
    "folder?path=${Uri.encode(path)}&q=${Uri.encode(query ?: "")}&global=$global"

/** Every Files route, added to the app's NavHost with one line in Nav.kt. */
fun NavGraphBuilder.filesRoutes(nav: NavHostController) {
    composable(FilesRoutes.FOLDER, arguments = listOf(
        navArgument("path") { type = NavType.StringType; defaultValue = "" },
        navArgument("q") { type = NavType.StringType; defaultValue = "" },
        navArgument("global") { type = NavType.BoolType; defaultValue = false },
    )) { e ->
        val a = e.arguments
        FolderScreen(nav, a?.getString("path").orEmpty(), a?.getBoolean("global") ?: false, a?.getString("q")?.ifEmpty { null })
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

/** Places (the sidebar of the computer's file manager) and "Ask your Mac". */
@Composable
fun FilesScreen(nav: NavHostController) {
    val p = Triage.palette
    val macName by Core.repo.macName.collectAsState("")
    val info by Core.repo.info.collectAsState(null)
    val session by Core.repo.session.collectAsState(0)
    val w = Core.repo.words
    var places by remember { mutableStateOf<List<Place>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var query by remember { mutableStateOf("") }

    LaunchedEffect(macName, session) {
        runCatching { Core.repo.fetch<List<Place>>("favorites", field = "places") }.getOrNull()?.let { places = it }
        loading = false
    }
    fun ask(q: String) {
        val t = q.trim()
        if (t.isNotEmpty()) nav.navigate(folderRoute(info?.home ?: "~", t, global = true))
    }

    ThemeBackdrop {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)) {
            item {
                OutlinedTextField(
                    value = query, onValueChange = { query = it },
                    placeholder = { Text("Ask: largest videos in Downloads") },
                    leadingIcon = { Icon(Icons.Filled.Search, null, tint = p.secondary) },
                    trailingIcon = { if (query.isNotEmpty()) IconButton(onClick = { query = "" }) { Icon(Icons.Filled.Close, "Clear", tint = p.secondary) } },
                    singleLine = true, shape = RoundedCornerShape(12.dp),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { ask(query) }),
                    colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = p.accent, unfocusedBorderColor = p.stroke, focusedTextColor = p.text, unfocusedTextColor = p.text, cursorColor = p.accent),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
            item {
                Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    SectionLabel("Ask your ${w.mac}", Modifier.weight(1f))
                    HelpTip("Browse your ${w.mac}'s folders. Ask in plain words (“big files in Downloads”). Tap a file to open it; long-press for Share, Open on ${w.mac}, Move, Rename, Info, and more.")
                }
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (s in listOf("largest videos", "big files in Downloads", "screenshots this week", "pdfs from last month", "dmg installers")) {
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
                        Row(Modifier.fillMaxWidth().clickable { nav.navigate(folderRoute(pl.path)) }.padding(horizontal = 16.dp, vertical = 13.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            Icon(symbolIcon(pl.symbol), null, tint = p.accent)
                            Text(pl.name, color = p.text)
                        }
                    }
                }
            }
        }
    }
}

