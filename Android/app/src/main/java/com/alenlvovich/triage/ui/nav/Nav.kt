package com.alenlvovich.triage.ui.nav

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.IconButton
import androidx.compose.foundation.layout.RowScope
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import com.alenlvovich.triage.ui.theme.tabIcon
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.feature.alerts.AlertsHook
import com.alenlvovich.triage.feature.alerts.AlertsScreen
import com.alenlvovich.triage.feature.apps.AppsScreen
import com.alenlvovich.triage.feature.files.FilesScreen
import com.alenlvovich.triage.feature.files.filesRoutes
import com.alenlvovich.triage.feature.heart.HeartScreen
import com.alenlvovich.triage.feature.home.HomeScreen
import com.alenlvovich.triage.feature.remote.RemoteScreen
import com.alenlvovich.triage.feature.settings.SettingsScreen
import com.alenlvovich.triage.feature.tools.ToolsScreen
import com.alenlvovich.triage.feature.widgets.WidgetsHook
import com.alenlvovich.triage.feature.widgets.WidgetsScreen
import com.alenlvovich.triage.feature.home.HowToScreen
import com.alenlvovich.triage.feature.tools.TOOL_ROUTE
import com.alenlvovich.triage.feature.tools.ToolHost
import com.alenlvovich.triage.feature.tools.toolArgs
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.theme.Triage

/** The iPhone's panes (Pane in TriageApp.swift). The tab bar holds five; Heart lives on Home, How to in Settings. */
enum class Pane(val route: String, val title: String, val icon: ImageVector) {
    Home(Routes.HOME, "Home", Icons.Filled.Home),
    Heart(Routes.HEART, "Heart", Icons.Filled.MonitorHeart),
    Files(Routes.FILES, "Files", Icons.Filled.Folder),
    Remote(Routes.REMOTE, "Remote", Icons.Filled.DesktopWindows),
    Tools(Routes.TOOLS, "Tools", Icons.Filled.Build),
    Settings(Routes.SETTINGS, "Settings", Icons.Filled.Settings),
    Help(Routes.HELP, "How to", Icons.AutoMirrored.Filled.HelpOutline);

    companion object { val tabs = listOf(Home, Files, Remote, Tools, Settings) }
}

/** Every route in the app. Feature screens navigate with nav.navigate(Routes.X). */
object Routes {
    const val HOME = "home"
    const val HEART = "heart"
    const val FILES = "files"
    const val REMOTE = "remote"
    const val TOOLS = "tools"
    const val SETTINGS = "settings"
    const val HELP = "help"
    const val APPS = "apps"
    const val ALERTS = "alerts"
    const val WIDGETS = "widgets"
    const val LOG = "connection-log"
}

/** The tab you were on before Remote, so closing Remote goes back there, like the iPhone (`section = previous`). */
object TabMemory {
    private var last = Routes.HOME
    var beforeRemote = Routes.HOME; private set

    /** The shell reports every route it shows; pushed screens (a folder, a tool) belong to the tab under them. */
    fun saw(route: String) {
        if (route == Routes.REMOTE) beforeRemote = last
        else if (Pane.tabs.any { it.route == route }) last = route
    }
}

/**
 * What the screen on top wants in the title bar: its own title ("Disk Map", the computer's name on Heart) and buttons
 * (a help tip, refresh). A screen sets it with [TitleBar]; it's cleared when that screen leaves.
 */
object ScreenBar {
    var title by mutableStateOf<String?>(null)
    var actions by mutableStateOf<(@Composable RowScope.() -> Unit)?>(null)
    /** This page is about the phone itself, not the computer. */
    var phone by mutableStateOf(false)
    internal var owner: Any? = null
}

@Composable
fun TitleBar(title: String?, actions: (@Composable RowScope.() -> Unit)? = null) {
    val me = remember { Any() }
    val phone = com.alenlvovich.triage.feature.files.LocalFiles.current.phone
    SideEffect { ScreenBar.owner = me; ScreenBar.phone = phone; ScreenBar.title = title; ScreenBar.actions = actions }
    DisposableEffect(me) { onDispose { if (ScreenBar.owner === me) { ScreenBar.owner = null; ScreenBar.phone = false; ScreenBar.title = null; ScreenBar.actions = null } } }
}

/** Go to a tab the way the tab bar does (one copy of each tab, state kept). */
fun NavHostController.tab(route: String) = navigate(route) {
    popUpTo(graph.findStartDestination().id) { saveState = true }
    launchSingleTop = true
    restoreState = true
}

/** The app once a computer is connected: tabs, the computer switcher in the title bar, the reconnecting pill. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainShell(link: MacLink, onPairAnother: () -> Unit) {
    val nav = rememberNavController()
    com.alenlvovich.triage.feature.alerts.AskHook()      // answering an AI agent, over any page
    AlertsHook(nav)   // notification permission prompt, and a tapped alert opening its computer's screen
    WidgetsHook(nav)  // a tapped home-screen widget opening Home on its computer
    val p = Triage.palette
    val demo by link.demo.collectAsState()
    val barName by link.macName.collectAsState()
    // a first pairing gets its one heartbeat across the screen
    val fresh by link.justPaired.collectAsState()
    var beat by remember(link) { mutableStateOf(false) }
    var played by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }        // turning the phone isn't pairing again
    LaunchedEffect(fresh) { if (fresh && !played) { beat = true; played = true }; if (!fresh) played = false }
    val asks by com.alenlvovich.triage.feature.alerts.AskCenter.waiting.collectAsState()
    val entry by nav.currentBackStackEntryAsState()
    val route = entry?.destination?.route ?: Routes.HOME
    val reconnecting by link.reconnecting.collectAsState()
    val step by link.step.collectAsState()
    val name by link.macName.collectAsState()
    // Remote is edge to edge with its own controls, like the iPhone hides its tab and title bars there
    val full = route == Routes.REMOTE
    LaunchedEffect(route) { TabMemory.saw(route) }
    Scaffold(
        containerColor = p.bg,
        topBar = {
            if (!full) TopAppBar(
                title = {
                    // a page says which computer it's about
                    if (Pane.tabs.none { it.route == route }) androidx.compose.foundation.layout.Column {
                        Text(ScreenBar.title ?: Pane.entries.firstOrNull { it.route == route }?.title ?: "", fontWeight = FontWeight.SemiBold, maxLines = 1)
                        if (route != Routes.ALERTS && route != "help") Text(if (ScreenBar.phone) "This phone" else com.alenlvovich.triage.core.Core.links.computers.display(barName), style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1)
                    }
                },
                // a pushed screen gets a back arrow (the system back gesture works too); a tab gets the computer switcher
                navigationIcon = {
                    if (Pane.tabs.none { it.route == route } && nav.previousBackStackEntry != null)
                        IconButton(onClick = { nav.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") }
                    else ComputerMenu(link, onPairAnother)
                },
                actions = {
                    ScreenBar.actions?.invoke(this)
                    if (Pane.tabs.any { it.route == route }) {
                        val n = asks.values.sumOf { it.size }
                        IconButton(onClick = { nav.navigate(Routes.ALERTS) }) {
                            androidx.compose.material3.BadgedBox(badge = { if (n > 0) androidx.compose.material3.Badge(containerColor = p.accent, contentColor = com.alenlvovich.triage.ui.theme.Readable.on(p.accent)) { Text("$n") } }) {
                                Icon(Icons.Outlined.Notifications, if (n > 0) "Alerts, $n waiting" else "Alerts", tint = p.text)
                            }
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = p.bg, titleContentColor = p.text, navigationIconContentColor = p.text, actionIconContentColor = p.text),
            )
        },
        bottomBar = {
            if (!full) Column {
                if (demo) Row(Modifier.fillMaxWidth().background(p.text).padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("A sample Mac, made-up numbers", Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.bg)
                    TextButton(onClick = { link.stopDemo() }) { Text("Connect Yours", color = p.bg, fontWeight = FontWeight.Bold) }
                }
                NavigationBar(containerColor = if (p.cardStyle == com.alenlvovich.triage.ui.theme.CardStyle.Quiet) p.bg else p.card, contentColor = p.text, tonalElevation = 0.dp) {
                for (t in Pane.tabs) {
                    NavigationBarItem(
                        selected = route == t.route, onClick = { nav.tab(t.route) },
                        icon = { Icon(p.tabIcon(t.name.lowercase(), t.icon), null) }, label = { TabWord(t.title) },   // the theme's era: pixels on Phosphor
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = p.accent, selectedTextColor = p.accent, indicatorColor = p.accent.copy(alpha = 0.14f),
                            unselectedIconColor = p.secondary, unselectedTextColor = p.secondary,
                        ),
                    )
                }
            }
            }
        },
    ) { pad ->
        Box(Modifier.fillMaxSize().padding(if (full) PaddingValues(0.dp) else pad)) {
            NavHost(nav, startDestination = Routes.HOME) {
                composable(Routes.HOME) { HomeScreen(nav) }
                composable(Routes.HEART) { HeartScreen(nav) }
                composable(Routes.FILES) { FilesScreen(nav) }
                composable(Routes.REMOTE) { RemoteScreen(nav) }
                composable(Routes.TOOLS) { ToolsScreen(nav) }
                composable(Routes.SETTINGS) { SettingsScreen(nav) }
                composable(Routes.HELP) { HowToScreen() }
                composable(TOOL_ROUTE, arguments = toolArgs) { e -> ToolHost(nav, e.arguments) }
                composable(Routes.APPS) { AppsScreen(nav) }
                composable(Routes.ALERTS) { AlertsScreen(nav) }
                composable(Routes.WIDGETS) { WidgetsScreen(nav) }
                composable(Routes.LOG) { com.alenlvovich.triage.feature.settings.ConnectionLogScreen() }
                filesRoutes(nav)   // Files: folders, PDF Editor, Clipboard, Free Up Space
            }
            com.alenlvovich.triage.ui.components.UndoBar(Modifier.align(Alignment.BottomCenter))
            AnimatedVisibility(reconnecting, Modifier.align(Alignment.TopCenter).padding(top = 4.dp), enter = fadeIn(), exit = fadeOut()) {
                Row(Modifier.background(p.card, RoundedCornerShape(50)).padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.Sync, null, Modifier.size(16.dp), tint = p.secondary)
                    Spacer(Modifier.width(6.dp))
                    Text(if (step.isEmpty() || step.startsWith("Connected")) "Reconnecting to $name…" else com.alenlvovich.triage.core.link.ConnWords.step(step, name),
                        style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                }
            }
        }
    }
    if (beat) com.alenlvovich.triage.ui.components.FirstBeat(com.alenlvovich.triage.core.link.Computers.pretty(name)) { beat = false }
}

/** Five words have to fit side by side: they grow with the phone's text size only as far as there's room. */
@Composable
private fun TabWord(t: String) {
    val d = androidx.compose.ui.platform.LocalDensity.current
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(d.density, minOf(d.fontScale, 1.15f))) { Text(t, maxLines = 1, softWrap = false) }
}

/** This phone's own files, with no computer connected. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PhoneFilesShell(onClose: () -> Unit) {
    val nav = rememberNavController()
    val p = Triage.palette
    val entry by nav.currentBackStackEntryAsState()
    val top = entry?.destination?.route.let { it == null || it == Routes.FILES }
    androidx.activity.compose.BackHandler(enabled = top) { onClose() }
    Scaffold(containerColor = p.bg, topBar = {
        TopAppBar(title = { Text(if (top) "Files on this phone" else ScreenBar.title ?: "", fontWeight = FontWeight.SemiBold, maxLines = 1) },
            navigationIcon = { IconButton(onClick = { if (top) onClose() else nav.popBackStack() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") } },
            actions = { ScreenBar.actions?.invoke(this) },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = p.bg, titleContentColor = p.text, navigationIconContentColor = p.text, actionIconContentColor = p.text))
    }) { pad ->
        Box(Modifier.fillMaxSize().padding(pad)) {
            NavHost(nav, startDestination = Routes.FILES) { composable(Routes.FILES) { FilesScreen(nav, only = true) }; filesRoutes(nav) }
        }
    }
}

// The computer switcher lives in ComputerSwitcher.kt.
