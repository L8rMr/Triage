package com.alenlvovich.triage.ui.connect

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.discovery.Found
import com.alenlvovich.triage.core.link.Card
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.Badge
import com.alenlvovich.triage.ui.components.Pulse
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay

/** Before there's a computer: a flat line looking for a pulse (ConnectView.swift). */
@Composable
fun ConnectScreen(link: MacLink, version: String) {
    val p = Triage.palette
    val phase by link.phase.collectAsState()
    val found by Core.discovery.found.collectAsState()
    val cards by Core.links.cards.all.collectAsState()
    val net by Core.net.state.collectAsState()
    val onWiFi = net.first
    // Discovery can remember a computer after you've left the Wi-Fi: only list it while actually on Wi-Fi.
    val lan = if (onWiFi) found else emptyList()
    val away = cards.filter { c -> lan.none { it.name == c.name } }
    val name by link.macName.collectAsState()
    val remembered by link.rememberedMac.collectAsState()
    val mac = link.words.mac
    val target = name.ifEmpty { remembered ?: "your $mac" }
    val shown = if (name.isEmpty() && remembered == null) target else com.alenlvovich.triage.core.link.Computers.pretty(target)
    val connecting = phase is Phase.Connecting || phase is Phase.NeedsCode
    val pairAllowed by link.pairAllowed.collectAsState()
    // nothing found, and nothing ever paired: this is somebody's first minute with Triage
    val used by Core.links.computers.all.collectAsState()
    val links by Core.links.all.collectAsState()
    if (phase == Phase.Idle && lan.isEmpty() && away.isEmpty() && remembered == null && links.size <= 1 && used.isEmpty()) { Welcome(link, onWiFi); return }

    val title = when (phase) {
        is Phase.Connecting -> "Connecting to ${(phase as Phase.Connecting).name}"
        is Phase.NeedsCode -> "Type the code on your $mac"
        is Phase.Failed -> if (otherWiFi(target, lan, cards, onWiFi) != null) "On a different Wi-Fi" else "Can't reach $shown from here"
        else -> if (lan.isEmpty() && away.isEmpty()) "Looking for your computer" else "Pick your computer"
    }
    val subtitle = when (phase) {
        is Phase.NeedsCode -> if (pairAllowed) "Scan the code on $name's screen, or type its six digits."
            else "Click Allow on $name if it asks, then type the six digits it shows."
        is Phase.Failed -> plainCause(target, lan, cards, onWiFi, mac).replace(target, shown)
        else -> when {
            away.isNotEmpty() -> "Your computers, here on Wi-Fi or from anywhere."
            lan.isEmpty() -> "Open Triage on your Mac or PC and turn on Settings › iPhone, or Phone on a PC. Pair once on the same Wi-Fi; after that it works from anywhere your router allows. Triage checks this for you."
            else -> "Computers on this Wi-Fi running Triage."
        }
    }

    ThemeBackdrop {
        Column(
            Modifier.fillMaxSize().systemBarsPadding().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 560.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(28.dp)) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Spacer(Modifier.height(30.dp))
                    Pulse(if (connecting) 72f else 0f, p.accent, Modifier.fillMaxWidth().height(120.dp))
                    Text(title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = p.text, textAlign = TextAlign.Center)
                    Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = p.secondary, textAlign = TextAlign.Center)
                }
                when (val ph = phase) {
                    is Phase.NeedsCode -> CodeEntry(link, ph.wrong)
                    is Phase.Failed -> Failed(link, ph.why, net.second, otherWiFi(target, lan, cards, onWiFi) != null)
                    is Phase.Connecting -> Connecting(link, target)
                    else -> MacList(link, lan, away, onWiFi)
                }
            }
            Spacer(Modifier.height(24.dp))
            Text("Triage for Android · $version", style = MaterialTheme.typography.labelSmall, color = p.secondary.copy(alpha = 0.6f))
            Spacer(Modifier.height(8.dp))
        }
    }
}

/** This phone's own files don't need a computer: a way to them when none is connected. */
object PhoneOnly { val open = kotlinx.coroutines.flow.MutableStateFlow(false) }

/** The first minute: what Triage is, three steps, and a way to look around with no computer at all. */
@Composable
private fun Welcome(link: MacLink, onWiFi: Boolean) {
    val p = Triage.palette
    val ctx = androidx.compose.ui.platform.LocalContext.current
    var showAddress by remember { mutableStateOf(false) }
    ThemeBackdrop {
        Column(Modifier.fillMaxSize().systemBarsPadding().imePadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(Modifier.weight(1f).widthIn(max = 560.dp).fillMaxWidth().verticalScroll(rememberScrollState())) {
                Box(Modifier.padding(top = 36.dp).fillMaxWidth().height(2.dp).background(p.text.copy(alpha = 0.16f)))
                Column(Modifier.padding(horizontal = 24.dp).padding(top = 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Headline("Your computer, in your pocket")
                    Text("See how it's doing, fix it, and use it from anywhere.", style = MaterialTheme.typography.bodyLarge, color = p.secondary)
                    Spacer(Modifier.height(14.dp))
                    Step(1, androidx.compose.ui.text.buildAnnotatedString {
                        append("On your Mac or PC, go to "); pushStyle(androidx.compose.ui.text.SpanStyle(color = p.accent, fontWeight = FontWeight.SemiBold)); append(GetComputer.SHORT); pop()
                    })
                    Step(2, androidx.compose.ui.text.AnnotatedString("Open Triage there, then choose Settings › iPhone (it's for Android too), or Phone on a PC"))
                    Step(3, androidx.compose.ui.text.AnnotatedString("Turn on access, and come back here"))
                    Row(Modifier.padding(top = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        CircularProgressIndicator(Modifier.size(18.dp), color = p.secondary, strokeWidth = 2.dp)
                        Text(if (onWiFi) "Looking on this Wi-Fi…" else "Join the same Wi-Fi as your computer to pair", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                    }
                    var slow by remember { mutableStateOf(false) }
                    LaunchedEffect(Unit) { kotlinx.coroutines.delay(20_000); slow = true }
                    if (slow) Column(Modifier.padding(top = 18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("Don't see it yet?", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                        for (t in listOf("Is Triage open on the computer?", "Is access turned on there, on that same page?", "Are both on the same Wi-Fi? Guest networks keep devices apart.", "Is a VPN on? Try with it off."))
                            Text("• $t", style = MaterialTheme.typography.bodyMedium, color = p.text)
                    }
                    if (showAddress) { AddressField(link); PairAnywhere(link) }
                }
            }
            Column(Modifier.widthIn(max = 560.dp).padding(horizontal = 24.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                MainButton("Send Me the Link") { GetComputer.share(ctx) }
                MainButton("Try a Sample Mac", kind = ButtonKind.Soft) { link.startDemo() }
                Row(Modifier.fillMaxWidth()) {
                    TextButton(onClick = { showAddress = !showAddress }) { Text("Type its address") }
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = {
                        val i = android.content.Intent(android.content.Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:")).putExtra(android.content.Intent.EXTRA_EMAIL, arrayOf("hello@triage.fyi"))
                            .putExtra(android.content.Intent.EXTRA_SUBJECT, "Triage for Android")
                        runCatching { ctx.startActivity(i) }.onFailure { android.widget.Toast.makeText(ctx, "No email app here: write to hello@triage.fyi", android.widget.Toast.LENGTH_LONG).show() }
                    }) { Text("Need help?") }
                }
            }
        }
    }
}

@Composable
private fun Step(n: Int, text: androidx.compose.ui.text.AnnotatedString) {
    val p = Triage.palette
    Row(Modifier.padding(top = 8.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Box(Modifier.size(28.dp).background(p.card, androidx.compose.foundation.shape.CircleShape), contentAlignment = Alignment.Center) {
            Text("$n", style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Bold, color = p.accent)
        }
        Text(text, style = MaterialTheme.typography.bodyLarge, color = p.text)
    }
}

/** When discovery can't see it (another subnet, a guest network, a PC that won't announce itself): type its address. */
@Composable
private fun AddressField(link: MacLink) {
    val p = Triage.palette
    var address by remember { mutableStateOf(Core.prefs.string("link.lastAddress") ?: "") }
    fun go() { val a = address.trim(); if (a.isNotEmpty()) { Core.prefs.put("link.lastAddress", a); link.connect(a) } }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(address, { address = it }, Modifier.weight(1f), singleLine = true, placeholder = { Text("192.168.1.20") },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false),
                keyboardActions = KeyboardActions(onDone = { go() }))
            Button(onClick = { go() }, enabled = address.isNotBlank()) { Text("Connect") }
        }
        Text("Triage on the computer shows its address on the page where you turned on access.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
    }
}

/** The computer's network ("192.168.68.x") when this phone is on some other Wi-Fi: the commonest reason, said first. */
private fun otherWiFi(target: String, lan: List<Found>, cards: List<Card>, onWiFi: Boolean): String? {
    if (!onWiFi || lan.any { it.name == target }) return null
    val theirs = cards.firstOrNull { it.name == target }?.lan ?: return null
    return OtherWiFi.differs(theirs)
}

/** Compares the phone's own private Wi-Fi network with the private addresses the computer last published (OtherWiFi on the iPhone). */
object OtherWiFi {
    fun differs(theirs: List<String>): String? {
        val mine = phoneNets()
        val private4 = theirs.map { it.trim('[', ']') }.map { if (it.count { c -> c == ':' } == 1) it.substringBefore(':') else it }.filter(::isPrivate4)
        if (mine.isEmpty() || private4.isEmpty()) return null
        if (private4.any { net(it) in mine }) return null
        return net(private4[0]) + ".x"
    }
    private fun net(ip: String) = ip.split('.').take(3).joinToString(".")
    private fun isPrivate4(ip: String): Boolean {
        val o = ip.split('.').mapNotNull { it.toIntOrNull() }
        if (o.size != 4) return false
        return o[0] == 10 || (o[0] == 192 && o[1] == 168) || (o[0] == 172 && o[1] in 16..31)
    }
    private fun phoneNets(): Set<String> = runCatching {
        java.net.NetworkInterface.getNetworkInterfaces().toList()
            .filter { it.isUp && (it.name.startsWith("wlan") || it.name.startsWith("eth")) }
            .flatMap { it.inetAddresses.toList() }
            .filterIsInstance<java.net.Inet4Address>()
            .mapNotNull { it.hostAddress }.filter(::isPrivate4).map(::net).toSet()
    }.getOrDefault(emptySet())
}

/** One likely cause in plain words, from what the phone can see and what the computer last said about its doors. */
private fun plainCause(target: String, lan: List<Found>, cards: List<Card>, onWiFi: Boolean, mac: String): String {
    val card = cards.firstOrNull { it.name == target }
    val doors = card?.doors ?: ""
    // the computer's settings section for phones: "Phone" on a PC, "iPhone" on a Mac
    val section = if (card?.os == "windows") "Phone" else "iPhone"
    val other = otherWiFi(target, lan, cards, onWiFi)
    return when {
        lan.any { it.name == target } -> "It's on this Wi-Fi but didn't answer. Check that phone access is on in Settings › $section on the $mac."
        other != null -> "This phone and $target ($other) are on different Wi-Fi networks. Put them on the same one" +
            (if (card?.rv == null && doors.contains("UDP none") && doors.contains("TCP none")) "." else ", or switch the phone to mobile data.")
        // with the introducer, a closed router isn't the reason: it gets through without a door
        card?.rv == null && doors.contains("UDP none") && doors.contains("TCP none") ->
            "Your router doesn't let outside connections in yet, so it only works on home Wi-Fi. Update Triage on your $mac to reach it from anywhere."
        !onWiFi -> "It may be asleep, or Triage isn't open on it. Turn on Stay reachable on the $mac so it's always ready."
        else -> "Make sure your $mac is awake with Triage open and phone access on in Settings › $section."
    }
}

@Composable
private fun ComputerRow(name: String, pc: Boolean, detail: String, onClick: () -> Unit) {
    val p = Triage.palette
    Row(
        Modifier.fillMaxWidth().themedCard().clickable(onClick = onClick).padding(16.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Badge { Icon(if (pc) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, tint = p.accent) }
        Column(Modifier.weight(1f)) {
            Text(name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
        Icon(Icons.Filled.ChevronRight, null, tint = p.secondary.copy(alpha = 0.6f))
    }
}

@Composable
private fun MacList(link: MacLink, lan: List<Found>, away: List<Card>, onWiFi: Boolean) {
    val p = Triage.palette
    val remembered by link.rememberedMac.collectAsState()
    val notes by link.notes.collectAsState()
    var showAddress by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        BackToLive(link)
        for (m in lan) ComputerRow(m.name, m.isPC, "${m.kind} · ${if (m.name == remembered) "paired" else "tap to pair"}") {
            val l = Core.links.link(m.name)
            if (l != null && l !== link) Core.links.select(l) else link.connect(m)
        }
        for (c in away) ComputerRow(c.name, c.os == "windows",
            "${if (c.os == "windows") "PC" else "Mac"} · from anywhere · seen ${com.alenlvovich.triage.core.models.Fmt.date(c.seen)}") {
            val l = Core.links.link(c.name)
            if (l != null && l !== link) Core.links.select(l) else link.connectAnywhere(c, lan)
        }
        if (lan.isEmpty() && away.isEmpty()) {
            CircularProgressIndicator(Modifier.size(22.dp).padding(top = 8.dp), color = p.accent, strokeWidth = 2.dp)
            Text(if (onWiFi) "Looking on this Wi-Fi…" else "Looking for your computers…", style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.Center)
            if (!onWiFi) Text("Pair on the same Wi-Fi as your computer first. After that, the phone finds it from anywhere your router allows.",
                style = MaterialTheme.typography.labelSmall, color = p.secondary.copy(alpha = 0.7f), textAlign = TextAlign.Center)
            // the iPhone's "On cellular?" hint: Android can switch mobile data off per app too
            if (!onWiFi) Text("On mobile data? Check Settings › Apps › Triage › Mobile data is allowed.",
                style = MaterialTheme.typography.labelSmall, color = p.secondary.copy(alpha = 0.7f), textAlign = TextAlign.Center)
        }
        // never paired a computer: maybe it doesn't have Triage yet
        val links by Core.links.all.collectAsState()
        if (lan.isEmpty() && away.isEmpty() && remembered == null && links.size <= 1) GetComputerCard(Modifier.padding(top = 6.dp))
        TextButton(onClick = { showAddress = !showAddress }) { Text("Not listed? Type its address", color = p.secondary) }
        AnimatedVisibility(showAddress) { AddressField(link) }
        PairAnywhere(link)
        if (remembered != null) TextButton(onClick = { PhoneOnly.open.value = true }) { Text("Files on this phone") }
        if (notes.isNotEmpty()) DetailsCard(link, null)
    }
}

/** "Pair another computer" is on screen while others are connected: a way back to them. */
@Composable
private fun BackToLive(link: MacLink) {
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    for (l in Core.links.live) if (l !== link) BackRow(l)
}

@Composable
private fun BackRow(l: MacLink) {
    val phase by l.phase.collectAsState()
    val name by l.macName.collectAsState()
    if (phase == Phase.Ready) OutlinedButton(onClick = { Core.links.select(l) }, Modifier.fillMaxWidth()) { Text("Back to $name") }
}

@Composable
private fun CodeEntry(link: MacLink, wrong: Boolean) {
    val p = Triage.palette
    var code by remember { mutableStateOf("") }
    var scanning by remember { mutableStateOf(false) }
    var phoneName by remember { mutableStateOf(Core.prefs.string("device.name") ?: "") }
    val pairAllowed by link.pairAllowed.collectAsState()
    val scanNote by link.scanNote.collectAsState()
    val name by link.macName.collectAsState()
    val haptics = LocalHapticFeedback.current
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { code = ""; runCatching { focus.requestFocus() } }
    LaunchedEffect(wrong) { if (wrong) { code = ""; haptics.performHapticFeedback(HapticFeedbackType.LongPress) } }

    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        // the real field draws its own boxes
        BasicTextField(
            value = code,
            onValueChange = { v ->
                val digits = v.filter { it.isDigit() }.take(6)
                code = digits
                if (digits.length == 6) { haptics.performHapticFeedback(HapticFeedbackType.LongPress); link.submitCode(digits) }
            },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
            modifier = Modifier.focusRequester(focus).semantics { contentDescription = "Pairing code, 6 digits. Type the code $name is showing" },
            decorationBox = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    for (i in 0 until 6) {
                        val ch = code.getOrNull(i)?.toString() ?: ""
                        val here = i == code.length
                        Box(
                            Modifier.size(44.dp, 58.dp).background(p.card, RoundedCornerShape(12.dp))
                                .border(if (here) 2.dp else 1.dp, if (here) p.accent else p.stroke.copy(alpha = 0.5f), RoundedCornerShape(12.dp)),
                            contentAlignment = Alignment.Center,
                        ) { Text(ch, fontSize = 30.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, color = p.accent) }
                        Spacer(Modifier.width(if (i == 2) 14.dp else 8.dp))
                    }
                }
            },
        )
        // ask once, right where it matters: the computer shows this name in its settings and activity log
        Column(Modifier.widthIn(max = 300.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("Call this phone", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.secondary)
            OutlinedTextField(phoneName, { phoneName = it; Core.prefs.put("device.name", it) }, Modifier.fillMaxWidth(), singleLine = true,
                placeholder = { Text(Core.links.defaultName) })
            Text("Your ${link.words.mac} shows this name in its settings and activity log.", style = MaterialTheme.typography.labelSmall, color = p.secondary)
        }
        if (pairAllowed) OutlinedButton(onClick = { scanning = true }) {
            Icon(Icons.Filled.QrCodeScanner, null); Spacer(Modifier.width(8.dp)); Text("Scan the code instead")
        }
        val warn = scanNote ?: if (wrong) "That code didn't match. Try again." else null
        if (warn != null) Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.Warning, null, tint = p.warn, modifier = Modifier.size(16.dp)); Spacer(Modifier.width(6.dp))
            Text(warn, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = p.warn, textAlign = TextAlign.Center)
        }
        TextButton(onClick = { link.disconnect(); code = "" }) { Text("Cancel", color = p.secondary) }
    }
    if (scanning) PairScanner(onFound = { scanning = false; link.submitQr(it) }, onCancel = { scanning = false })
}

@Composable
private fun Failed(link: MacLink, why: String, vpn: Boolean, wrongWiFi: Boolean) {
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val p = Triage.palette
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        if (vpn) Row(Modifier.fillMaxWidth().background(p.card, RoundedCornerShape(12.dp)).padding(12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Filled.Lock, null, tint = p.secondary)
            Text("A VPN is on, and it may be blocking the way. Pause it, or connect on home Wi-Fi.",
                style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
        // the one button that fixes the likeliest cause; trying again is always there under it
        val fix = if (wrongWiFi) "Open Wi-Fi Settings" to android.provider.Settings.ACTION_WIFI_SETTINGS
            else if (vpn) "Open VPN Settings" to android.provider.Settings.ACTION_VPN_SETTINGS else null
        if (fix != null) {
            Button(onClick = { runCatching { ctx.startActivity(android.content.Intent(fix.second)) } }) { Text(fix.first) }
            OutlinedButton(onClick = { link.disconnect() }) { Text("Try again") }
        } else Button(onClick = { link.disconnect() }) { Text("Try again") }
        TextButton(onClick = { PhoneOnly.open.value = true }) { Text("Files on this phone") }
        DetailsCard(link, why)
    }
}

/** Live: what the phone is trying right now, how long it's been, and each way in that didn't work. */
@Composable
private fun Connecting(link: MacLink, target: String) {
    val p = Triage.palette
    val step by link.step.collectAsState()
    val started by link.startedAt.collectAsState()
    var details by remember { mutableStateOf(Core.prefs.bool("connect.details")) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(1000); now = System.currentTimeMillis() } }
    val plain = com.alenlvovich.triage.core.link.ConnWords.step(step, com.alenlvovich.triage.core.link.Computers.pretty(target))
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(Modifier.size(20.dp), color = p.accent, strokeWidth = 2.dp)
            Text(plain, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, color = p.text)
        }
        if (details) {
            val t = ((now - started) / 1000).toInt().coerceAtLeast(0)
            val left = (link.giveUpSeconds - t).coerceAtLeast(0)
            LinearProgressIndicator(progress = { (t.toFloat() / link.giveUpSeconds).coerceAtMost(1f) }, Modifier.width(240.dp), color = p.accent)
            Text("$t s · gives up in $left s", style = MaterialTheme.typography.labelSmall, color = p.secondary)
            if (step.isNotEmpty()) Text(step, style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.Center)
        }
        DetailsCard(link, null, details) { details = it; Core.prefs.putBool("connect.details", it) }
        OutlinedButton(onClick = { link.disconnect() }) { Text("Cancel") }
    }
}

/** The raw notes (each way tried and why it failed), folded away until asked for. */
@Composable
private fun DetailsCard(link: MacLink, why: String?, open: Boolean? = null, setOpen: ((Boolean) -> Unit)? = null) {
    val p = Triage.palette
    val notes by link.notes.collectAsState()
    var local by remember { mutableStateOf(false) }
    val expanded = open ?: local
    Column(Modifier.fillMaxWidth().background(p.card, RoundedCornerShape(12.dp)).padding(horizontal = 12.dp)) {
        TextButton(onClick = { val n = !expanded; if (setOpen != null) setOpen(n) else local = n }) {
            Text("Details", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold, color = p.secondary)
        }
        if (expanded) Column(Modifier.padding(bottom = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            why?.let { Text(it, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = p.heat) }
            for (n in notes) Text("• $n", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            if (notes.isEmpty() && why == null) Text("Nothing's gone wrong yet.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
    }
}
