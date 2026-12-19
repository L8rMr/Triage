package com.alenlvovich.triage.feature.settings

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.background
import androidx.compose.material3.Switch
import com.alenlvovich.triage.core.pro.Buy
import androidx.compose.ui.platform.LocalView
import com.alenlvovich.triage.feature.heart.HeartHaptics
import com.alenlvovich.triage.feature.home.HelpBar
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.BuildConfig
import com.alenlvovich.triage.BuildConfigInfo
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Computer
import com.alenlvovich.triage.core.link.LinkException
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.feature.alerts.AlertCenter
import com.alenlvovich.triage.feature.alerts.AlertHistory
import com.alenlvovich.triage.feature.alerts.AlertsStatus
import com.alenlvovich.triage.feature.alerts.closedNote
import com.alenlvovich.triage.feature.widgets.Background
import com.alenlvovich.triage.ui.components.LicenseField
import com.alenlvovich.triage.ui.components.ProLocked
import com.alenlvovich.triage.ui.components.ReachVerdict
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.components.readable
import com.alenlvovich.triage.ui.nav.Routes
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Settings (SettingsScreen.swift): help, Pro, theme, this phone, heart, AI alerts, widgets, remote, connection, computers, updates, about. */
@Composable
fun SettingsScreen(nav: NavHostController) {
    val link by Core.links.active.collectAsState()
    var note by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    fun flash(s: String) { note = s; scope.launch { delay(2500); if (note == s) note = null } }
    val words = link.words
    HelpBar(null, "How the phone talks to the ${words.mac}, how it looks, and how the remote feels. Theme changes reach the widgets too.")

    ThemeBackdrop {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp), horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.readable(), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Section("Help") { LinkRow("How to use Triage", Icons.AutoMirrored.Filled.HelpOutline) { nav.navigate(Routes.HELP) } }
                LicenseSection()
                Section("Get Triage for your computer", "Type that on your Mac or PC, or send it there. It picks the right download: the Mac app, or the Microsoft Store on a PC.") {
                    com.alenlvovich.triage.ui.connect.GetComputerAddress()
                    com.alenlvovich.triage.ui.connect.GetComputerActions()
                }
                ThemeSection(link, ::flash)
                CustomizeSection(words.mac)
                PhoneSection(words.mac)
                HeartSection(words.mac)
                AlertsSection(nav)
                Section("Home screen widgets", "Your ${words.mac}'s vitals on the home screen, small, medium, or large. Theme changes reach the widgets too.") {
                    LinkRow("Widgets", Icons.Filled.Widgets, "Pick what each spot shows") { nav.navigate(Routes.WIDGETS) }
                }
                RemoteSection(words.mac)
                ConnectionSection(link)
                Section("Connection log", "Every time this phone connects, each way in it tries, why one fails, and when it drops, for every ${words.mac}.") {
                    LinkRow("Connection Log", Icons.Filled.History, "Copy it to send when something won't connect") { nav.navigate(Routes.LOG) }
                }
                ComputersSection(link)
                if (BuildConfig.UPDATE_CHECK) UpdatesSection()
                Section("Talk to the developer", "Opens an email to hello@triage.fyi with the app version filled in. It goes straight to the person who makes Triage.") {
                    val ctx = LocalContext.current
                    for ((kind, title, prompt) in listOf(
                        Triple("feedback", "Send feedback", "What's on your mind:"),
                        Triple("feature request", "Request a feature", "I wish Triage could:"),
                        Triple("question", "Ask a question", "My question:"),
                        Triple("problem report", "Report a problem", "What happened, and what you expected:"),
                    )) LinkRow(title, Icons.Filled.Email) {
                        val body = "$prompt\n\n\n—\nTriage ${BuildConfigInfo.version} for Android · Android ${android.os.Build.VERSION.RELEASE} · ${android.os.Build.MODEL}"
                        val i = android.content.Intent(android.content.Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:"))
                            .putExtra(android.content.Intent.EXTRA_EMAIL, arrayOf("hello@triage.fyi"))
                            .putExtra(android.content.Intent.EXTRA_SUBJECT, "Triage $kind")
                            .putExtra(android.content.Intent.EXTRA_TEXT, body)
                        runCatching { ctx.startActivity(i) }.onFailure {
                            android.widget.Toast.makeText(ctx, "No email app here: write to hello@triage.fyi", android.widget.Toast.LENGTH_LONG).show()
                        }
                    }
                }
                Section("About") {
                    ValueRow("Version", "${BuildConfigInfo.version} (${BuildConfig.VERSION_CODE})")
                }
            }
        }
        note?.let {
            Box(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.BottomCenter) {
                TriageCard(Modifier.readable(), padding = 12) { Text(it, style = MaterialTheme.typography.bodyMedium, color = Triage.palette.text) }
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
    Section("Triage Pro", if (Buy.enabled) "Pro adds the remote screen, file actions, AI alerts, and a second computer. One purchase covers you on up to 3 computers, any mix of Mac and PC, and every phone. A computer with Triage Pro makes this phone Pro too." else "Pro adds the remote screen, file actions, AI alerts, and a second computer. One key covers you on up to 3 computers, any mix of Mac and PC, and every phone. A computer with Triage Pro makes this phone Pro too.") {
        val line = when {
            s.revoked -> "This key was turned off"
            s.licensed -> s.license!!.planName
            s.license?.beta == true && s.updatesEnded -> com.alenlvovich.triage.core.pro.LicenseInfo.BETA_ENDED_TITLE
            s.license != null && s.updatesEnded -> "${s.license!!.planName}: updates ended before this version"
            s.viaComputer != null -> "Pro through ${s.viaComputer}"
            s.trialDaysLeft != null -> "Pro trial: ${s.trialDaysLeft} day${if (s.trialDaysLeft == 1) "" else "s"} left"
            else -> "Free: vitals and the widget for one computer"
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (s.isUnlocked) { Icon(Icons.Filled.CheckCircle, null, tint = p.good); Spacer(Modifier.width(8.dp)) }
            Text(line, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = if (s.isUnlocked) p.accent else p.text)
        }
        if (s.revoked) Text("It was revoked, usually because it was shared publicly, so it doesn't unlock Pro any more. If you bought it, reply to your receipt email and we'll send a new one.",
            style = MaterialTheme.typography.bodySmall, color = p.secondary)
        else s.license?.let { Text(it.seats, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        s.license?.founder?.let { Text("Founder #$it of 1,000. Thank you for being early.", style = MaterialTheme.typography.bodySmall, color = p.accent) }
        if (s.license?.beta == true) {
            if (s.updatesEnded) {
                Text(com.alenlvovich.triage.core.pro.LicenseInfo.BETA_ENDED_LINE, style = MaterialTheme.typography.bodySmall, color = p.secondary)
                if (Buy.enabled) {
                    val ctx = LocalContext.current
                    Button(onClick = { runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(com.alenlvovich.triage.core.pro.LicenseInfo.BETA_OFFER_URL))) } },
                        Modifier.fillMaxWidth()) { Text("Keep Pro, \$5 Once") }
                }
            } else s.license?.updatesUntil?.let { Text("Pro until $it, then Triage keeps going on the free plan. Thank you for testing.", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        }
        // a sideloaded APK sells Pro like the iPhone's Settings (the website's checkout); a Play build doesn't
        if (!s.licensed && Buy.enabled) {
            val ctx = LocalContext.current
            Button(onClick = { Buy.open(ctx, Buy.Plan.Pro) }, Modifier.fillMaxWidth()) { Text(Buy.Plan.Pro.label) }
        }
        if (!s.isUnlocked && !s.trialStarted) OutlinedButton(onClick = { Core.pro.startTrial() }, Modifier.fillMaxWidth()) { Text("Try Free for 14 Days") }
        val key = Core.pro.key
        if (key != null) {
            Text("Your key for Macs and PCs", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            Text(key, style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace), color = p.text)
            OutlinedButton(onClick = { clip.setText(AnnotatedString(key)) }, Modifier.fillMaxWidth()) { Text("Copy Key") }
            if (phase == Phase.Ready && link.supports("license") && !linkPro) {
                OutlinedButton(onClick = { scope.launch { Core.pro.unlock(link) } }, Modifier.fillMaxWidth()) { Text("Unlock $name Too") }
            }
            TextButton(onClick = { Core.pro.remove() }) { Text("Remove Key From This Phone", color = p.warn) }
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
    Section("Theme", "Follow the $mac, or give the phone its own look. Each device keeps its own choice.") {
        Row(Modifier.fillMaxWidth().clickable { Core.theme.choose("mac") }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Swatch(macPalette)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text("Match $mac", style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text("Now ${macPalette.name}. Changes when the $mac's does.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
            if (follows) Icon(Icons.Filled.CheckCircle, "Selected", tint = p.accent)
        }
        for (row in Palette.all.chunked(3)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (t in row) {
                    val on = !follows && choice == t.id
                    Column(
                        Modifier.weight(1f).clickable(onClickLabel = "${t.name} theme, ${t.era}") { Core.theme.choose(t.id) }.padding(vertical = 4.dp),
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Box {
                            Box(Modifier.border(3.dp, if (on) p.text else Color.Transparent, RoundedCornerShape(14.dp)).padding(3.dp)) { Swatch(t, big = true) }
                            // a check too, not just a ring (the ring alone vanishes on some themes)
                            if (on) Icon(Icons.Filled.CheckCircle, "Selected", Modifier.align(Alignment.TopEnd).padding(6.dp).size(18.dp), tint = p.accent)
                        }
                        Text(t.name, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1)
                        Text(t.era, style = MaterialTheme.typography.labelSmall, color = p.secondary, maxLines = 1)
                    }
                }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
        // Light and Dark: Triage, Apple Pro, and Windows 11 come in both; the rest have one look of their own
        val activeID = Core.theme.activeID(choice, macID)
        val lightDark by Core.theme.mode.collectAsState()
        val modes = Palette.hasModes(activeID)
        Text("Mode", style = MaterialTheme.typography.bodyLarge, color = p.text, modifier = Modifier.padding(top = 8.dp))
        Text(when (activeID) {
            "vitalos" -> "Triage is dark on Auto and Dark. Light gives it a light version."
            "apple", "win11" -> "Auto follows the phone, or pick one."
            else -> "This theme has one look of its own. Pick Triage, Apple Pro, or Windows 11 for Light and Dark."
        }, style = MaterialTheme.typography.bodySmall, color = p.secondary)
        val opts = listOf("auto" to "Auto", "light" to "Light", "dark" to "Dark")
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(top = 6.dp)) {
            opts.forEachIndexed { i, (k, t) ->
                SegmentedButton(lightDark == k, { Core.theme.setMode(k) }, SegmentedButtonDefaults.itemShape(i, opts.size), enabled = modes) { Text(t, maxLines = 1) }
            }
        }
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

// MARK: This phone

@Composable
private fun PhoneSection(mac: String) {
    val p = Triage.palette
    var name by rememberText("device.name", "")
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    fun send() { focus.clearFocus(); scope.launch { Core.links.rename(name.trim()) } }
    Section("This phone", "What your $mac calls this phone in its phone settings and activity log. Left empty, it's \"${Core.links.defaultName}\".") {
        OutlinedTextField(
            value = name, onValueChange = { name = it }, label = { Text("Name") }, placeholder = { Text(Core.links.defaultName) },
            singleLine = true, modifier = Modifier.fillMaxWidth(),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { send() }),
        )
        TextButton(onClick = { send() }) { Text("Rename on every computer", color = p.accent) }
    }
}

// MARK: Heart

@Composable
private fun HeartSection(mac: String) {
    val view = LocalView.current
    val vt by Core.repo.vitals.collectAsState(null)
    var haptics by rememberBool("heart.haptics", false)
    var strength by rememberInt("pulse.strength", 2)
    Section("Heart", "A lub-dub tap for every beat of your $mac's heart while the monitor is on screen. It beats harder when the $mac is working hard.") {
        SwitchRow("Feel the pulse", haptics) { haptics = it }
        Segments(listOf(0 to "Soft", 1 to "Medium", 2 to "Strong"), strength) { strength = it }
        // the same beat as the monitor, at the computer's own heart rate (72 when there's no reading)
        OutlinedButton(onClick = { HeartHaptics.play(view, vt?.bpm ?: 72.0, strength) }, Modifier.fillMaxWidth()) { Text("Feel it") }
    }
}

/** One lub-dub, as strong as the setting. */

// MARK: AI alerts

@Composable
private fun AlertsSection(nav: NavHostController) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val s by Core.pro.state.collectAsState()
    val list by AlertCenter.history.collectAsState()
    var background by rememberBool(AlertCenter.BACKGROUND, true)
    if (!s.isUnlocked) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { SectionLabel("AI alerts", Modifier.padding(start = 4.dp)); ProLocked("AI alerts") }
        return
    }
    Section("AI alerts", "When an AI agent on your computer needs you (a sign-in, a payment, an Allow button), it runs `triage notify` and this phone shows an alert. Tap it to open that computer's screen. Set up the command in Triage's Settings on the computer, under iPhone. Each kind of alert has its own channel in Android's notification settings, so you can quiet tests or one agent.") {
        AlertsStatus()
        val unread = AlertHistory.unread(list)
        LinkRow("Recent alerts", Icons.Filled.Notifications, if (list.isEmpty()) "None yet" else if (unread > 0) "$unread new" else "${list.size}") { nav.navigate(Routes.ALERTS) }
        SwitchRow("Check while Triage is closed", background, "About every 15 minutes on Wi-Fi") {
            background = it
            Background.reschedule(ctx)
        }
        Text(closedNote(), style = MaterialTheme.typography.bodySmall, color = p.secondary)
        Background.lastCheck()?.let { (t, what) ->
            Text("Last check: ${AlertHistory.ago(t, System.currentTimeMillis() / 1000.0)}${if (what.isNotEmpty()) " · $what" else ""}",
                style = MaterialTheme.typography.labelSmall, color = p.secondary)
        }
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
    Section("Remote desktop", "Cursor: your finger moves the pointer and a tap clicks where it is. Finger: tap right where you want to click. The trackpad under the screen always works like a trackpad. Both switches are also on the remote screen itself. Smart scrolling: in Finger mode over a web page or list, one finger scrolls it like on the phone (hold, then drag to select). If three-finger swipes do something on the phone itself (some phones take a screenshot), pick 4 fingers here. Fastest favors smooth motion, Sharpest favors crisp text.") {
        PickRow("Picture", listOf("fast" to "Fastest", "balanced" to "Balanced", "sharp" to "Sharpest"), quality) { quality = it }
        PickRow("Pointer", listOf("trackpad" to "Cursor", "touch" to "Finger"), pointer) { pointer = it }
        // "iphone" is the iPhone's own value for the phone's keyboard; kept so the remote screen reads one key everywhere
        PickRow("Keyboard", listOf("mac" to "$mac keyboard", "iphone" to "Android keyboard"), keyboard) { keyboard = it }
        Column {
            Text("Trackpad speed", style = MaterialTheme.typography.bodyLarge, color = p.text)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Slow", style = MaterialTheme.typography.labelSmall, color = p.secondary)
                Slider(sensitivity.toFloat(), { sensitivity = it.toDouble() }, Modifier.weight(1f).padding(horizontal = 8.dp), valueRange = 0.6f..3.2f,
                    colors = SliderDefaults.colors(thumbColor = p.accent, activeTrackColor = p.accent))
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
    Section("Connection", "At home the phone finds the $mac on Wi-Fi. Away, it connects straight to it through your router, switching between Wi-Fi and cellular on its own. Nothing in between. Turn on Stay reachable so it's never asleep when you need it. Change what the phone may do in Triage › Settings › iPhone on the $mac.") {
        ValueRow(mac, name)
        ValueRow("Access", if (mode == "full") "Full control" else "View only")
        // "Internet (router door)" and friends only with details on; otherwise just where it's coming from
        ValueRow("Connected over", if (route.isEmpty()) "Wi-Fi" else if (details || !route.startsWith("Internet")) route else "Internet")
        away?.let { ReachVerdict(it, mac) }
        SwitchRow("Stay reachable", vitals?.keepAwake ?: false, "$name never sleeps, so you can always get in. Its screen still turns off.") { on ->
            scope.launch {
                error = try { link.setKeepAwake(on); null } catch (e: LinkException) { e.message }
            }
        }
        error?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.warn) }
        SwitchRow("Show connection details", details) { details = it }
        OutlinedButton(onClick = { link.disconnect() }, Modifier.fillMaxWidth()) { Text("Disconnect") }
        TextButton(onClick = { confirmForget = true }, Modifier.fillMaxWidth()) { Text("Forget this $mac", color = p.warn) }
    }
    if (confirmForget) AlertDialog(
        onDismissRequest = { confirmForget = false },
        title = { Text("Forget $name?") },
        text = { Text("You'll need a new code from the $mac to connect again.") },
        confirmButton = { TextButton(onClick = { confirmForget = false; link.forget() }) { Text("Forget", color = p.warn) } },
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
    Section("Computers", "Switch between them from the name at the top of any screen too. Forget one and it needs a new code to connect again.") {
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
                TextButton(onClick = { forget = c }) { Text("Forget", color = p.warn) }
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
                    else { Core.links.computers.forget(c.name); Core.links.cards.forget(c.name); Core.links.forgot(c.name) }
                }) { Text("Forget", color = p.warn) }
            },
            dismissButton = { TextButton(onClick = { forget = null }) { Text("Cancel") } },
        )
    }
}

private fun isUp(l: MacLink?) = l?.phase?.value == Phase.Ready

// MARK: Updates (sideloaded builds only)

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
    // looks once a day by itself when Settings opens
    LaunchedEffect(Unit) {
        val last = Core.prefs.string("update.checked")?.toLongOrNull() ?: 0
        if (System.currentTimeMillis() / 1000 - last > 86_400) check()
    }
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
    Section("Updates", "This copy of Triage was installed from its download page, so it checks GitHub for a newer build and installs it here. Android asks you to confirm each update.") {
        Text(jobLine ?: state ?: if (busy) "Checking…" else "Not checked yet", style = MaterialTheme.typography.bodyMedium, color = if (apk != null) p.accent else p.text)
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
    Section("Customize", "Folded away until you want it: tap a row to open it.") {
        Fold("Button colors", if (colors.isEmpty()) "Theme's own" else "Your colors", colorsOpen) { colorsOpen = !colorsOpen }
        if (colorsOpen) for (k in com.alenlvovich.triage.ui.theme.ColorKind.entries) {
            val cur = colors[k.id]
            Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                Text(k.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text(k.blurb, style = MaterialTheme.typography.bodySmall, color = p.secondary)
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
        for ((section, tools) in com.alenlvovich.triage.feature.tools.toolSections(mac)) {
            Text(section, style = MaterialTheme.typography.labelLarge, color = p.secondary, modifier = Modifier.padding(top = 12.dp))
            for (t in tools) ShowRow(t.title, "tool.${t.id}", hidden)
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
