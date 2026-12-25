package com.alenlvovich.triage.feature.settings

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Smartphone
import androidx.compose.material.icons.filled.SystemUpdate
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material.icons.outlined.Verified
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.BuildConfig
import com.alenlvovich.triage.BuildConfigInfo
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.TriageApp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Computer
import com.alenlvovich.triage.core.link.LinkException
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.pro.Buy
import com.alenlvovich.triage.feature.alerts.AlertCenter
import com.alenlvovich.triage.feature.alerts.AlertHistory
import com.alenlvovich.triage.feature.heart.HeartHaptics
import com.alenlvovich.triage.feature.widgets.Background
import com.alenlvovich.triage.ui.components.LicenseField
import com.alenlvovich.triage.ui.components.ReachVerdict
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.nav.Routes
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.skin.AlertDialog
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Choice
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LinearProgressIndicator
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.OutlinedTextField
import com.alenlvovich.triage.ui.skin.PageTitle
import com.alenlvovich.triage.ui.skin.Scrolled
import com.alenlvovich.triage.ui.skin.Slider
import com.alenlvovich.triage.ui.skin.Switch
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Which Settings page was open, for coming back to it. */
object SettingsPages { var last: String? = null }

@Composable
private fun GetComputer() {
    val ctx = LocalContext.current
    val clip = LocalClipboardManager.current
    val get = com.alenlvovich.triage.ui.connect.GetComputer
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) { if (copied) { delay(2000); copied = false } }
    // rows, the same size as every other one in Settings
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionLabel("Get Triage for your computer")
        Links({ LinkRow("Share Link", Icons.Filled.Share) { get.share(ctx) } },
            { LinkRow(if (copied) "Copied" else "Copy Link", if (copied) Icons.Filled.Check else Icons.Filled.ContentCopy) {
                clip.setText(AnnotatedString(get.URL)); copied = true } },
            { LinkRow("Email Me the Link", Icons.Filled.Email) { get.email(ctx) } })
        Text("Or open ${get.SHORT} on your Mac or PC.", Modifier.semantics { contentDescription = "Or open triage dot f y i slash get on your Mac or PC." },
            style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
    }
}

/** Settings (SettingsScreen.swift): help, Pro, theme, this phone, heart, AI alerts, widgets, remote, connection, computers, updates, about. */
@Composable
fun SettingsScreen(nav: NavHostController) {
    val link by Core.links.active.collectAsState()
    var note by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    fun flash(s: String) { note = s; scope.launch { delay(2500); if (note == s) note = null } }
    val words = link.words
    val macName by link.macName.collectAsState()
    val pro by Core.pro.state.collectAsState()
    // the page you're on (survives turning the phone and a theme change); Back returns to the list
    var page by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(SettingsPages.last) }
    LaunchedEffect(page) { SettingsPages.last = page }
    androidx.activity.compose.BackHandler(enabled = page != null) { page = null }

    val at = page
    if (at != null) TitleBar(when (at) { "general" -> "This phone"; "computer" -> Core.links.computers.display(macName).ifEmpty { words.mac }; "appearance" -> "Appearance"
        "remote" -> "Remote desktop"; "computers" -> "Computers"; "pro" -> "Full version"; "help" -> "Help"; else -> "Updates" }, back = { page = null })

    ThemeBackdrop {
        // each page of Settings starts at its own top
        androidx.compose.runtime.key(at) { val far = rememberScrollState(); Scrolled(far) { Column(
            Modifier.fillMaxSize().verticalScroll(far).padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 40.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Column(Modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                when (at) {
                    null -> {
                        PageTitle("Settings")
                        val plan = pro.plan
                        Links({ LinkRow("Help", Icons.AutoMirrored.Filled.HelpOutline) { page = "help" } })
                        Links({ LinkRow("Alerts", Icons.Filled.Notifications) { nav.navigate(Routes.ALERTS) } },
                            { LinkRow("This phone", Icons.Filled.Smartphone) { page = "general" } },
                            { LinkRow(Core.links.computers.display(macName).ifEmpty { words.mac }, Icons.Filled.Computer) { page = "computer" } },
                            { LinkRow("Appearance", Icons.Filled.Palette) { page = "appearance" } },
                            { LinkRow("Remote desktop", Icons.Filled.DesktopWindows, name = "remote") { page = "remote" } },
                            { LinkRow("Computers", Icons.Filled.Devices) { page = "computers" } })
                        Links({ LinkRow("Connection Log", Icons.Filled.History) { nav.navigate(Routes.LOG) } },
                            if (BuildConfig.UPDATE_CHECK) ({ LinkRow("Updates", Icons.Filled.SystemUpdate) { page = "updates" } }) else null)
                        GetComputer()
                        // what you have, in one line, last
                        Links({ LinkRow(plan.title, Icons.Outlined.Verified, plan.line, "plan") { page = "pro" } })
                        Text("Triage ${BuildConfigInfo.version} (${BuildConfig.VERSION_CODE})", style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
                    }
                    "general" -> { PhoneSection(words.mac); LockSection(); HeartSection(words.mac); if (TriageApp.crashes.available) CrashSection()
                        Links({ LinkRow("Home screen widgets", Icons.Filled.Widgets) { nav.navigate(Routes.WIDGETS) } }) }
                    "computer" -> ConnectionSection(link)
                    "appearance" -> { ThemeSection(link, ::flash); ExtrasSection(); CustomizeSection(words.mac) }
                    "remote" -> RemoteSection(words.mac)
                    "computers" -> ComputersSection(link)
                    "pro" -> LicenseSection()
                    "help" -> {
                        val ctx = LocalContext.current
                        Links({ LinkRow("How to use Triage", Icons.AutoMirrored.Filled.HelpOutline) { nav.navigate(Routes.HELP) } },
                            { LinkRow("Contact the developer", Icons.Filled.Email, "A person answers", "send") {
                                    val body = "Feedback, a feature you wish for, a question, or a problem (if it's about connecting, attach the diagnostics):\n\n\n—\nTriage ${BuildConfigInfo.version} for Android · Android ${android.os.Build.VERSION.RELEASE} · ${android.os.Build.MODEL}"
                                    val i = android.content.Intent(android.content.Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:"))
                                        .putExtra(android.content.Intent.EXTRA_EMAIL, arrayOf("hello@triage.fyi"))
                                        .putExtra(android.content.Intent.EXTRA_SUBJECT, "Triage for Android")
                                        .putExtra(android.content.Intent.EXTRA_TEXT, body)
                                    runCatching { ctx.startActivity(i) }.onFailure {
                                        android.widget.Toast.makeText(ctx, "No email app here: write to hello@triage.fyi", android.widget.Toast.LENGTH_LONG).show()
                                    }
                                } })
                    }
                    "updates" -> UpdatesSection()
                }
            }
        } } }
        note?.let {
            Box(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.BottomCenter) {
                LocalSkin.current.Note(it, null, Modifier) {}
            }
        }
    }
}

// MARK: Triage Pro

/** Settings › Triage Pro: where Pro comes from on this phone, the key, and handing it to a computer. No buying here. */
@Composable
fun LicenseSection() {
    val p = Triage.palette
    val s by Core.pro.state.collectAsState()
    val link by Core.links.active.collectAsState()
    val phase by link.phase.collectAsState()
    val linkPro by link.pro.collectAsState()
    val name by link.macName.collectAsState()
    val clip = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    Section("Full version") {
        val line = when {
            s.revoked -> "This key was turned off"
            s.license?.beta == true && s.updatesEnded -> com.alenlvovich.triage.core.pro.LicenseInfo.BETA_ENDED_TITLE
            s.license != null && s.updatesEnded -> "${s.license!!.planName}: updates ended before this version"
            else -> s.plan.title
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (s.plan.open) { Icon(Icons.Filled.CheckCircle, null, tint = p.good); Spacer(Modifier.width(8.dp)) }
            Text(line, Modifier.padding(top = 4.dp), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = if (s.plan.open) p.accent else p.text)
        }
        if (!s.revoked && !s.updatesEnded) Text(s.plan.line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        if (s.revoked) Text("It was revoked, usually because it was shared publicly, so it doesn't unlock the full version any more. If you bought it, reply to your receipt email and we'll send a new one.",
            style = MaterialTheme.typography.bodySmall, color = p.secondary)
        else s.license?.let { Text(it.seats, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        s.license?.founder?.let { Text("Founder #$it of 1,000. Thank you for being early.", style = MaterialTheme.typography.bodySmall, color = p.accent) }
        if (s.license?.beta == true) {
            if (s.updatesEnded) {
                Text(com.alenlvovich.triage.core.pro.LicenseInfo.BETA_ENDED_LINE, style = MaterialTheme.typography.bodySmall, color = p.secondary)
                if (Buy.enabled) {
                    val ctx = LocalContext.current
                    Button(onClick = { runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(com.alenlvovich.triage.core.pro.LicenseInfo.BETA_OFFER_URL))) } },
                        Modifier.fillMaxWidth()) { Text("Keep the Full Version, \$5 Once") }
                }
            } else s.license?.updatesUntil?.let { Text("Full version until $it, then Triage keeps going on the free plan. Thank you for testing.", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        }
        if (!s.plan.open || s.plan.sells) {
            Spacer(Modifier.height(4.dp))
            com.alenlvovich.triage.ui.components.WhatYouGet()
            if (Buy.enabled) Text("\$5 once, not a subscription. For 3 computers and every phone you have." + if (!s.trialStarted && s.refusedBy == null && !s.isUnlocked) " Try all of it free for 14 days first." else "",
                style = MaterialTheme.typography.bodyMedium, color = p.text)
        }
        // a sideloaded APK sells Pro like the iPhone's Settings (the website's checkout); a Play build doesn't
        if (s.plan.sells && Buy.enabled) {
            val ctx = LocalContext.current
            Button(onClick = { Buy.open(ctx, Buy.Plan.Pro) }, Modifier.fillMaxWidth()) { Text(Buy.Plan.Pro.label) }
        }
        if (!s.isUnlocked && !s.trialStarted && s.refusedBy == null) OutlinedButton(onClick = { Core.pro.startTrial() }, Modifier.fillMaxWidth()) { Text("Try Free for 14 Days") }
        val key = Core.pro.key
        if (key != null) {
            Text("Your key for Macs and PCs", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            Text(key, style = LocalSkin.current.code(MaterialTheme.typography.bodySmall), color = p.text)
            OutlinedButton(onClick = { clip.setText(AnnotatedString(key)) }, Modifier.fillMaxWidth()) { Text("Copy Key") }
            if (phase == Phase.Ready && link.supports("license") && (!linkPro || link.needsKey)) {
                OutlinedButton(onClick = { scope.launch { Core.pro.unlock(link) } }, Modifier.fillMaxWidth()) { Text("Unlock $name Too") }
            }
            TextButton(onClick = { Core.pro.remove() }, danger = true) { Text("Remove Key From This Phone") }
        }
        if (!s.licensed) LicenseField()
    }
}

// MARK: Theme

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun ThemeSection(link: MacLink, flash: (String) -> Unit) {
    val p = Triage.palette
    val choice by Core.theme.choice.collectAsState()
    val macID by Core.theme.macThemeID.collectAsState()
    val name by link.macName.collectAsState()
    val mode by link.mode.collectAsState()
    val phase by link.phase.collectAsState()
    val follows = choice == "mac"
    val macPalette = Palette.all.firstOrNull { it.id == macID } ?: Palette.all[0]
    val scope = rememberCoroutineScope()
    val mac = link.words.mac
    Section("Theme") {
        Row(Modifier.fillMaxWidth().selectable(follows, role = androidx.compose.ui.semantics.Role.RadioButton) { Core.theme.choose("mac") }.heightIn(min = 48.dp).padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Swatch(Core.theme.palette(macPalette.id, androidx.compose.foundation.isSystemInDarkTheme(), Core.theme.mode.collectAsState().value))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text("Match $mac", style = MaterialTheme.typography.bodyLarge, color = p.text)
            }
            if (follows) Icon(Icons.Filled.CheckCircle, null, tint = p.accent)
        }
        BoxWithConstraints { val across = if (maxWidth > 480.dp) 5 else 3; val dark = androidx.compose.foundation.isSystemInDarkTheme(); val how by Core.theme.mode.collectAsState()
            Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for (row in Palette.all.chunked(across)) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (t in row) {
                        val on = !follows && choice == t.id
                        Column(
                            Modifier.weight(1f).selectable(on, role = androidx.compose.ui.semantics.Role.RadioButton) { Core.theme.choose(t.id) }.padding(vertical = 4.dp),
                            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Box {
                                Box(Modifier.border(3.dp, if (on) p.text else Color.Transparent, RoundedCornerShape(14.dp)).padding(3.dp)) { Swatch(Core.theme.palette(t.id, dark, how), big = true) }
                                // a check too, not just a ring (the ring alone vanishes on some themes)
                                if (on) Icon(Icons.Filled.CheckCircle, null, Modifier.align(Alignment.BottomEnd).padding(7.dp).background(p.card, androidx.compose.foundation.shape.CircleShape).size(20.dp), tint = p.accent)
                            }
                            Text(t.name, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.text, textAlign = androidx.compose.ui.text.style.TextAlign.Center, maxLines = 2)
                        }
                    }
                    repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
        // what the one you're wearing is after
        Palette.all.firstOrNull { it.id == Core.theme.activeID(choice, macID) }?.let { Text("${it.name}: ${it.era}", style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        // some themes come in both; the rest have one look of their own
        val activeID = Core.theme.activeID(choice, macID)
        val lightDark by Core.theme.mode.collectAsState()
        val modes = Palette.hasModes(activeID)
        Text("Light or dark", style = MaterialTheme.typography.bodyLarge, color = p.text, modifier = Modifier.padding(top = 8.dp))
        val opts = listOf("auto" to "Auto", "light" to "Light", "dark" to "Dark")
        Choice(opts, if (modes) lightDark else "", Modifier.padding(top = 6.dp), enabled = modes) { Core.theme.setMode(it) }
        if (!follows && choice != macID && mode == "full" && phase == Phase.Ready) {
            val picked = Palette.all.firstOrNull { it.id == choice }?.name ?: choice
            OutlinedButton(onClick = {
                scope.launch {
                    try { link.call("setTheme", com.alenlvovich.triage.core.link.args("id" to choice)); flash("$name is wearing $picked too") }
                    catch (e: LinkException) { flash(e.message ?: "") }
                }
            }, Modifier.fillMaxWidth()) { Text("Use $picked on the $mac too") }
        }
    }
}

/** What only this theme's era has, each with its own switch. Nothing here is the only way to do something. */
@Composable
private fun ExtrasSection() {
    val list = LocalSkin.current.extras
    if (list.isEmpty()) return
    val set by Core.theme.extras.collectAsState()
    Section("Extras") {
        for (e in list) {
            SwitchRow(e.title, set[e.key] ?: e.first) { Core.theme.setExtra(e.key, it) }
            Text(e.what, Modifier.padding(bottom = 6.dp), style = MaterialTheme.typography.bodyMedium, color = Triage.palette.secondary)
        }
    }
}

// MARK: This phone

@Composable
private fun PhoneSection(mac: String) {
    val p = Triage.palette
    var name by rememberText("device.name", "")
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    fun send() { focus.clearFocus(); scope.launch { Core.links.rename(name.trim()) } }
    Section("This phone") {
        OutlinedTextField(
            value = name, onValueChange = { name = it }, label = { Text("Name") }, placeholder = { Text(Core.links.defaultName) },
            singleLine = true, modifier = Modifier.fillMaxWidth(),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { send() }),
        )
        TextButton(onClick = { send() }, Modifier.offset(x = (-12).dp)) { Text("Rename on every computer") }
        var left by rememberBool("left.handed", false)
        SwitchRow("Left-handed", left, "Swaps sides on the remote controls and on Approve and Deny.") { left = it }
    }
}

// MARK: Lock

@Composable
private fun LockSection() {
    val a = LocalContext.current as? android.app.Activity ?: return
    if (!com.alenlvovich.triage.core.AppLock.possible(a)) return
    var on by remember { mutableStateOf(com.alenlvovich.triage.core.AppLock.on) }
    Section("Security") {
        SwitchRow("Unlock with fingerprint, face, or PIN", on) { v -> com.alenlvovich.triage.core.AppLock.set(a, v) { ok -> if (ok) on = v } }
    }
}

// MARK: Heart

@Composable
private fun HeartSection(mac: String) {
    val view = LocalView.current
    val vt by Core.repo.vitals.collectAsState(null)
    var haptics by rememberBool("heart.haptics", false)
    var strength by rememberInt("pulse.strength", 2)
    Section("Heart") {
        SwitchRow("Feel the pulse", haptics) { haptics = it }
        Choice(listOf(0 to "Soft", 1 to "Medium", 2 to "Strong"), strength) { strength = it }
        // the same beat as the monitor, at the computer's own heart rate (72 when there's no reading)
        OutlinedButton(onClick = { HeartHaptics.play(view, vt?.bpm ?: 72.0, strength) }, Modifier.fillMaxWidth()) { Text("Feel it") }
    }
}

/** One lub-dub, as strong as the setting. */

/** Android can't be told about an alert while Triage is closed, so it can go and look. On the Alerts page. */
@Composable
fun BackgroundCheck() {
    val p = Triage.palette
    val ctx = LocalContext.current
    var background by rememberBool(AlertCenter.BACKGROUND, true)
    SwitchRow("Check while Triage is closed", background, "About every 15 minutes") {
        background = it
        Background.reschedule(ctx)
    }
    Background.lastCheck()?.let { (t, what) ->
        Text("Last check: ${AlertHistory.ago(t, System.currentTimeMillis() / 1000.0)}${if (what.isNotEmpty()) " · $what" else ""}",
            style = MaterialTheme.typography.labelSmall, color = p.secondary)
    }
}

// MARK: Remote desktop

@Composable
private fun RemoteSection(mac: String) {
    val p = Triage.palette
    var quality by rememberText("remote.quality", "balanced")
    var pointer by rememberText("remote.mode", "trackpad")
    var keyboard by rememberText("remote.keyboard", "mac")
    var sensitivity by rememberDouble("remote.sensitivity", 1.6)
    var keyClicks by rememberBool("remote.keyClicks", true)
    var autocorrect by rememberBool("remote.autocorrect", true)
    var edgePan by rememberBool("remote.edgePan", true)
    var smartScroll by rememberBool("remote.smartScroll", true)
    var fingers by rememberInt("remote.fingers", 3)
    var clipAuto by rememberBool("remote.clipAuto", true)
    var gestures by remember { mutableStateOf(false) }
    Section("Remote desktop") {
        PickRow("Picture", listOf("fast" to "Fastest", "balanced" to "Balanced", "sharp" to "Sharpest"), quality) { quality = it }
        PickRow("Pointer", listOf("trackpad" to "Cursor", "touch" to "Finger"), pointer) { pointer = it }
        // "iphone" is the iPhone's own value for the phone's keyboard; kept so the remote screen reads one key everywhere
        PickRow("Keyboard", listOf("mac" to "$mac keyboard", "iphone" to "Android keyboard"), keyboard) { keyboard = it }
        Column {
            Text("Trackpad speed", style = MaterialTheme.typography.bodyLarge, color = p.text)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Slow", style = MaterialTheme.typography.labelSmall, color = p.secondary)
                Slider(sensitivity.toFloat(), { sensitivity = it.toDouble() }, Modifier.weight(1f).padding(horizontal = 8.dp), valueRange = 0.6f..3.2f)
                Text("Fast", style = MaterialTheme.typography.labelSmall, color = p.secondary)
            }
        }
        SwitchRow("Key clicks on the $mac keyboard", keyClicks) { keyClicks = it }
        SwitchRow("Autocorrect on the $mac keyboard", autocorrect) { autocorrect = it }
        SwitchRow("When zoomed in, scroll with the pointer", edgePan) { edgePan = it }
        SwitchRow("Smart scrolling", smartScroll) { smartScroll = it }
        PickRow("Swipe gestures", listOf(3 to "3 fingers, like a $mac", 4 to "4 fingers"), fingers) { fingers = it }
        SwitchRow("Copy from $mac to phone automatically", clipAuto) { clipAuto = it }
        Row(Modifier.fillMaxWidth().clickable { gestures = !gestures }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Trackpad gestures", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
            Icon(if (gestures) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, null, tint = p.secondary)
        }
        if (gestures) Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val list = mutableListOf(
                "Tap" to "Click", "Two-finger tap" to "Right-click", "Two-finger drag" to "Scroll", "Hold, then drag" to "Drag and select",
                "Pinch" to "Zoom in or out", "$fingers-finger swipe up" to "Mission Control", "$fingers-finger swipe down" to "App Exposé",
                "$fingers-finger swipe sideways" to "Switch Spaces",
            )
            if (fingers == 3) { list += "4-finger swipe sideways" to "Next or previous display"; list += "4-finger swipe down" to "Show desktop" }
            for ((g, does) in list) Row(Modifier.fillMaxWidth()) {
                Text(g, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.text)
                Text(does, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            }
        }
    }
}

// MARK: Connection

@Composable
private fun ConnectionSection(link: MacLink) {
    val p = Triage.palette
    val name by link.macName.collectAsState()
    val mode by link.mode.collectAsState()
    val route by link.route.collectAsState()
    val away by link.worksAway.collectAsState()
    val vitals by link.vitals.collectAsState()
    var details by rememberBool("connect.details", false)
    var confirmForget by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val mac = link.words.mac
    Section("Connection") {
        ValueRow(mac, name)
        ValueRow("Access", if (mode == "full") "Full control" else "View only")
        // "Internet (router door)" and friends only with details on; otherwise just where it's coming from
        ValueRow("Connected over", if (route.isEmpty()) "Wi-Fi" else if (details || !route.startsWith("Internet")) route else "Internet")
        away?.let { ReachVerdict(it, mac) }
        SwitchRow("Keep Awake", vitals?.keepAwake ?: false, "$name never sleeps, so you can always get in. Its screen still turns off.") { on ->
            scope.launch {
                error = try { link.setKeepAwake(on); null } catch (e: LinkException) { e.message }
            }
        }
        error?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.warn) }
        SwitchRow("Show connection details", details) { details = it }
        OutlinedButton(onClick = { link.disconnect() }, Modifier.fillMaxWidth()) { Text("Disconnect") }
        TextButton(onClick = { confirmForget = true }, Modifier.fillMaxWidth(), danger = true) { Text("Forget this $mac") }
    }
    if (confirmForget) AlertDialog(
        onDismissRequest = { confirmForget = false },
        title = { Text("Forget $name?") },
        text = { Text("You'll need a new code from the $mac to connect again.") },
        confirmButton = { TextButton(onClick = { confirmForget = false; link.forget() }, danger = true) { Text("Forget") } },
        dismissButton = { TextButton(onClick = { confirmForget = false }) { Text("Cancel") } },
    )
}

// MARK: Computers

/** Every computer this phone has used: switch to one, or forget it (its pairing, its card, the remembered name). */
@Composable
private fun ComputersSection(active: MacLink) {
    val p = Triage.palette
    val all by Core.links.computers.all.collectAsState()
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    val activeName by active.macName.collectAsState()
    var forget by remember { mutableStateOf<Computer?>(null) }
    if (all.isEmpty()) return
    Section("Computers") {
        for (c in all) {
            val live = Core.links.link(c.name)
            val here = c.name == activeName
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Icon(if (c.isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, tint = if (live != null) p.accent else p.secondary)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(c.name, style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 1)
                    Text(
                        when {
                            here -> "On screen"
                            isUp(live) -> "Connected"
                            else -> "${c.kind} · last used ${AlertHistory.ago(c.last, System.currentTimeMillis() / 1000.0)}"
                        },
                        style = MaterialTheme.typography.bodySmall, color = p.secondary,
                    )
                }
                if (!here) TextButton(onClick = { if (live != null) Core.links.select(live) else Core.links.switchTo(c.name, Core.discovery.found.value) }) { Text("Switch") }
                TextButton(onClick = { forget = c }, danger = true) { Text("Forget") }
            }
        }
    }
    forget?.let { c ->
        AlertDialog(
            onDismissRequest = { forget = null },
            title = { Text("Forget ${c.name}?") },
            text = { Text("You'll need a new code from the ${c.kind} to connect again.") },
            confirmButton = {
                TextButton(onClick = {
                    forget = null
                    val l = Core.links.link(c.name) ?: Core.links.active.value.takeIf { it.macName.value == c.name }
                    if (l != null) l.forget()
                    else Core.links.forgetEverything(c.name, c.mac)
                }, danger = true) { Text("Forget") }
            },
            dismissButton = { TextButton(onClick = { forget = null }) { Text("Cancel") } },
        )
    }
}

private fun isUp(l: MacLink?) = l?.phase?.value == Phase.Ready

// MARK: Updates (sideloaded builds only)

/** Ask after a crash (the default), always send, or never. */
@Composable
private fun CrashSection() {
    var choice by remember { mutableStateOf(TriageApp.crashes.choice) }
    Section("Crash reports", "A report has the kind of error, where in Triage's code it happened, and version numbers. Never file names, screenshots, or anything you typed.") {
        PickRow("Send a report after a crash", listOf("ask" to "Ask me", "always" to "Always", "never" to "Never"), choice) { choice = it; TriageApp.crashes.choice = it }
    }
}

@Composable
private fun UpdatesSection() {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var state by remember { mutableStateOf<String?>(null) }
    var apk by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    fun check() {
        if (busy) return
        busy = true
        scope.launch {
            try {
                val l = Updates.fetch()
                Core.prefs.put("update.checked", (System.currentTimeMillis() / 1000).toString())
                if (Updates.isNewer(l, BuildConfig.VERSION_CODE, Updates.shaOf(BuildConfigInfo.version), BuildConfig.BUILD_TIME)) {
                    apk = l.apk ?: Updates.PAGE
                    state = "A newer build is ready" + (l.published?.let { " (published ${it.take(10)})" } ?: "")
                } else { apk = null; state = "You're on the latest build" }
            } catch (e: Exception) {
                state = e.message ?: "Couldn't check right now"
            } finally { busy = false }
        }
    }
    // looks every time this page opens: a build from a few minutes ago shows up without hunting for Check Now
    LaunchedEffect(Unit) { check() }
    val job by UpdateJob.state.collectAsState()
    val installing = job is UpdateJob.State.Downloading || job is UpdateJob.State.Checking
    val progress = (job as? UpdateJob.State.Downloading)?.progress
    fun update(url: String) {
        if (installing) return
        // the release page (no APK attached): the browser is all that can help
        if (!url.endsWith(".apk", ignoreCase = true)) {
            ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return
        }
        if (!UpdateInstaller.allowed(ctx)) {
            state = "Turn on “Allow from this source” for Triage, then come back and tap Update again"
            runCatching { ctx.startActivity(UpdateInstaller.allowIntent(ctx)) }
            return
        }
        UpdateJob.start(ctx, url)
    }
    // what the background download is doing, in Settings' words
    val jobLine = when (val j = job) {
        is UpdateJob.State.Downloading -> "Downloading the update… You can keep using Triage; it installs when it's done."
        UpdateJob.State.Checking -> "Checking it…"
        is UpdateJob.State.Ready -> "Ready. Tap Update on Android's sheet; Triage restarts on the new build, and your settings stay."
        is UpdateJob.State.Failed -> j.why
        UpdateJob.State.Idle -> null
    }
    Section("Updates") {
        Text(jobLine ?: state ?: "Checking…", style = MaterialTheme.typography.bodyMedium, color = if (apk != null) p.accent else p.text)
        if (installing) {
            val v = progress
            if (v != null) LinearProgressIndicator(progress = { v }, modifier = Modifier.fillMaxWidth()) else LinearProgressIndicator(Modifier.fillMaxWidth())
        }
        apk?.let { url ->
            Button(onClick = { if (job is UpdateJob.State.Ready) UpdateJob.offer(ctx) else update(url) }, enabled = !installing, modifier = Modifier.fillMaxWidth()) {
                Text(if (installing) progress?.let { "Downloading ${(it * 100).toInt()}%" } ?: "Downloading…" else if (job is UpdateJob.State.Ready) "Install" else "Update")
            }
        }
        var beta by remember { mutableStateOf(Updates.channel() == Updates.BETA) }
        SwitchRow("Get beta builds", beta, if (beta) "Newest features first, sometimes rough" else "Release builds only. You move over at the next release.", enabled = !installing) {
            beta = it; Updates.setBeta(it); apk = null; state = null; check()
        }
        OutlinedButton(onClick = { check() }, enabled = !busy && !installing, modifier = Modifier.fillMaxWidth()) { Text(if (busy) "Checking…" else "Check Now") }
    }
}


// MARK: Colors, and Show and hide

/** The Home tiles you can hide, by the id HomeScreen checks. */
val HomeTiles = listOf("heart" to "Heart rate", "storage" to "Storage", "memory" to "Memory", "battery" to "Battery",
    "screentime" to "Screen time", "heartday" to "Heart rate today", "uptime" to "Uptime", "computer" to "About the computer",
    "hungry" to "Hungriest apps")

@Composable
private fun CustomizeSection(mac: String) {
    val p = Triage.palette
    val colors by Core.theme.colors.collectAsState()
    val hidden by Core.theme.hidden.collectAsState()
    var colorsOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var showOpen by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    Section("Customize") {
        Fold("Button colors", if (colors.isEmpty()) "Theme's own" else "Your colors", colorsOpen) { colorsOpen = !colorsOpen }
        if (colorsOpen) for (k in com.alenlvovich.triage.ui.theme.ColorKind.entries) {
            val cur = colors[k.id]
            Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                Text(k.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    // "Theme": no color of your own
                    Box(Modifier.size(32.dp).border(if (cur == null) 2.dp else 1.dp, if (cur == null) p.text else p.stroke, androidx.compose.foundation.shape.CircleShape)
                        .clickable(onClickLabel = "${k.title}: theme color") { Core.theme.setColor(k.id, null) }, contentAlignment = Alignment.Center) {
                        Text("A", style = MaterialTheme.typography.labelSmall, color = p.secondary)
                    }
                    for (c in com.alenlvovich.triage.ui.theme.SwatchColors) {
                        val on = cur == c
                        Box(Modifier.size(32.dp).background(androidx.compose.ui.graphics.Color(c), androidx.compose.foundation.shape.CircleShape)
                            .border(if (on) 3.dp else 1.dp, if (on) p.text else p.stroke, androidx.compose.foundation.shape.CircleShape)
                            .clickable(onClickLabel = "${k.title}: this color") { Core.theme.setColor(k.id, c) })
                    }
                }
            }
        }
        Fold("Show and hide", if (hidden.isEmpty()) "Everything shown" else "${hidden.size} hidden", showOpen) { showOpen = !showOpen }
        if (showOpen) {
        Text("Home", style = MaterialTheme.typography.labelLarge, color = p.secondary, modifier = Modifier.padding(top = 4.dp))
        for ((id, title) in HomeTiles) ShowRow(title, "home.$id", hidden)
        for (g in com.alenlvovich.triage.feature.tools.toolGroups) {
            Text(g, style = MaterialTheme.typography.labelLarge, color = p.secondary, modifier = Modifier.padding(top = 12.dp))
            for (t in com.alenlvovich.triage.feature.tools.allTools) if (t.group == g) ShowRow(t.title, "tool.${t.id}", hidden)
        }
        }
    }
}

/** A row that opens and closes the settings under it. */
@Composable
private fun Fold(title: String, value: String, open: Boolean, toggle: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().clickable(onClickLabel = if (open) "Close $title" else "Open $title", onClick = toggle).padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
        Text(value, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        Icon(if (open) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore,
            null, Modifier.padding(start = 6.dp), tint = p.secondary)
    }
}

@Composable
private fun ShowRow(title: String, id: String, hidden: Set<String>) {
    Row(Modifier.fillMaxWidth().clickable { Core.theme.setShown(id, id in hidden) }.padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = Triage.palette.text)
        Switch(id !in hidden, { Core.theme.setShown(id, it) })
    }
}
