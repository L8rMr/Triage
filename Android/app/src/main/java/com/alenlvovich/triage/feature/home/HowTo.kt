package com.alenlvovich.triage.feature.home

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.Settings
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.link.Words
import com.alenlvovich.triage.feature.tools.FooterText
import com.alenlvovich.triage.feature.tools.RowDivider
import com.alenlvovich.triage.feature.tools.RowPad
import com.alenlvovich.triage.feature.tools.ToolList
import com.alenlvovich.triage.feature.tools.section
import com.alenlvovich.triage.feature.tools.words
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage

/** A little question mark that explains whatever it sits next to, in a sentence or two (HelpTip in HowTo.swift). */
@Composable
fun HelpTip(text: String) {
    val p = Triage.palette
    var shown by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { shown = true }) { Icon(Icons.AutoMirrored.Filled.HelpOutline, "Help", tint = p.secondary) }
        DropdownMenu(shown, onDismissRequest = { shown = false }) {
            Text(text, Modifier.widthIn(max = 300.dp).padding(horizontal = 16.dp, vertical = 8.dp),
                style = MaterialTheme.typography.bodyMedium, color = p.text)
        }
    }
}

/** A screen's title, and what it does in a sentence, for the shell's Help button (helpTip(_:) on the iPhone). */
@Composable
fun HelpBar(title: String?, help: String, actions: (@Composable androidx.compose.foundation.layout.RowScope.() -> Unit)? = null) = TitleBar(title, help, actions = actions)

/** The topics, worded for the computer on screen. Android has no iCloud: away from home it uses the computer's card. */
fun howTopics(w: Words): List<Triple<String, ImageVector, List<String>>> = listOf(
    Triple("Something wrong?", Icons.AutoMirrored.Filled.HelpOutline, listOf(
        "It's slow: Tools › Apps shows what's using the most, with a button to quit it.",
        "It's full: Tools › Free Up Space shows what can safely go.",
        "It won't connect: check that Triage is open on the ${w.mac}, that access is on under ${w.phonePage}, and that no VPN is running.",
        "Its screen is black: tap it to wake it, then try Settings › Connection log.",
        "You paid and it's still locked: paste the key from your receipt email in Settings › Full version.",
        "Still stuck? Write to hello@triage.fyi. A person answers.",
    )),
    Triple("Connect", Icons.Filled.Link, listOf(
        "At home, Triage finds your ${w.mac} on Wi-Fi by itself.",
        "Away, it finds it with the card the ${w.mac} handed over the last time you connected. No code.",
        "First time on a new phone: pair on the same Wi-Fi with the 6-digit code (or the QR code) the ${w.mac} shows.",
        "On the ${w.mac}: ${w.phonePage} chooses Off, View only, or Full control.",
    )),
    Triple("Home", Icons.Filled.Home, listOf(
        "One sentence says how your ${w.mac} is doing. Anything that needs you comes first, with the button that deals with it.",
        "Tap the pulse for Heart, or Storage, Memory, and Battery for what's behind them.",
        "Tap the computer's name at the top for its volume, sleep, and display, or to switch to another computer.",
        "“Last reading” in amber means you're not connected and the numbers are old.",
    )),
    Triple("Remote", Icons.Filled.DesktopWindows, listOf(
        "Cursor or Finger, one tap at the top of the controls. Cursor: sliding on the screen moves the pointer, a tap clicks where it is. Finger: tap right where you want to click.",
        "The trackpad below the screen is always a trackpad: one finger moves, tap clicks, two-finger tap right-clicks, two fingers scroll.",
        "Three-finger swipes (or four, in Settings) do Mission Control, App Exposé, and Spaces.",
        "${w.mac} or phone keyboard, also one tap. The ${w.mac} keyboard has the F-row and modifiers: tap a modifier once for the next key, twice to lock. The phone keyboard has swipe typing and autocorrect, and it appears on the ${w.mac} as you go. A hardware keyboard works with either.",
        "Shortcuts holds common key combos. Apps opens and switches ${w.mac} apps. Paste pastes your phone's clipboard on the ${w.mac}.",
        "Foldable: half-fold it like a laptop for screen above, keyboard and trackpad below.",
    )),
    Triple("Files", Icons.Filled.Folder, listOf(
        "Browse the ${w.mac}'s folders. Tap a file to open it; long-press for Share, Open on ${w.mac}, Move, Rename, Info, and more.",
        "Ask in plain words: “pdfs from last month”, “largest videos”.",
        "Send files and photos to the ${w.mac} from the ⋮ menu.",
    )),
    Triple("Tools", Icons.Filled.Build, listOf(
        "Search for what you want to do: “sign”, “slow”, “quieter”.",
        "Touch and hold a tool to pin it to the top, four at most.",
        "Anything that deletes goes to the ${w.mac}'s ${w.trash} first, so it can be undone.",
    )),
    Triple("Alerts", Icons.Filled.Notifications, listOf(
        "The bell at the top holds questions from AI agents, changes you can undo for a day, and every alert this phone got.",
        "Choose what to hear about at the bottom of that page.",
    )),
    Triple("Widgets", Icons.Filled.GridView, listOf(
        "Long-press the home screen › Widgets › Triage. Long-press a widget to choose what it shows.",
        "Live while Triage is open. When it's closed, Android refreshes them every 15 minutes or so; tap one to refresh now.",
    )),
    Triple("Settings", Icons.Filled.Settings, listOf(
        "Theme: match the ${w.mac} or pick your own. Widgets follow it.",
        "Remote: picture quality, pointer speed, gestures, and key clicks.",
    )),
)

/** How to use Triage, in as few words as possible. */
@Composable
fun HowToScreen() {
    val w = words()
    val p = Triage.palette
    TitleBar("How to")
    ThemeBackdrop {
        ToolList {
            for ((title, icon, lines) in howTopics(w)) {
                item(key = "t:$title") {
                    Row(Modifier.padding(start = 4.dp, bottom = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(icon, null, Modifier.size(16.dp), tint = p.secondary)
                        Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.secondary)
                    }
                }
                section(key = "s:$title") {
                    lines.forEachIndexed { i, line ->
                        Text(line, RowPad, style = MaterialTheme.typography.bodyMedium, color = p.text)
                        if (i != lines.lastIndex) RowDivider()
                    }
                }
            }
            item(key = "foot") { FooterText("Tap any question mark in the app for a quick explanation of what's next to it.") }
        }
    }
}
