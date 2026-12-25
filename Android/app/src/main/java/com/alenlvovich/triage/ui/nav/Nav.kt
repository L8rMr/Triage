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
import com.alenlvovich.triage.ui.skin.IconButton
import androidx.compose.foundation.layout.RowScope
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.material.icons.filled.Sync
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import com.alenlvovich.triage.ui.skin.HorizontalDivider
import com.alenlvovich.triage.ui.skin.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import com.alenlvovich.triage.ui.theme.tabIcon
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import com.alenlvovich.triage.ui.skin.TextButton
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
import com.alenlvovich.triage.core.link.Demo
import com.alenlvovich.triage.feature.heart.EcgEngine
import com.alenlvovich.triage.feature.heart.LocalBeat
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.ShellBanner
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.rememberHeart
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.movableContentOf
import androidx.navigation.NavGraphBuilder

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
    /** The page in a sentence or two, behind the Help button. */
    var help by mutableStateOf<String?>(null)
    /** A step inside this page: Back goes here first, and the shell shows it as a page of its own (a page of Settings). */
    var back by mutableStateOf<(() -> Unit)?>(null)
    /** How many of the page's own buttons sit at its bottom edge ([Pinned]). */
    var pinned by mutableStateOf(0)
    /** The page fills the whole screen for now (Remote's full screen): no shell. */
    var full by mutableStateOf(false)
    var actions by mutableStateOf<(@Composable RowScope.() -> Unit)?>(null)
    /** This page is about the phone itself, not the computer. */
    var phone by mutableStateOf(false)
    internal var owner: Any? = null
}

@Composable
fun TitleBar(title: String?, help: String? = null, back: (() -> Unit)? = null, actions: (@Composable RowScope.() -> Unit)? = null) {
    val me = remember { Any() }
    val phone = com.alenlvovich.triage.feature.files.LocalFiles.current.phone
    SideEffect { ScreenBar.owner = me; ScreenBar.phone = phone; ScreenBar.title = title; ScreenBar.help = help; ScreenBar.back = back; ScreenBar.actions = actions }
    DisposableEffect(me) { onDispose { if (ScreenBar.owner === me) { ScreenBar.owner = null; ScreenBar.phone = false; ScreenBar.title = null; ScreenBar.help = null; ScreenBar.back = null; ScreenBar.actions = null } } }
}

/** This page has a button of its own at the bottom right now: the shell doesn't fade or cover it. */
@Composable
fun Pinned() = DisposableEffect(Unit) { ScreenBar.pinned++; onDispose { ScreenBar.pinned-- } }

/** Go to a tab the way the tab bar does (one copy of each tab, state kept). */
fun NavHostController.tab(route: String) = navigate(route) {
    popUpTo(graph.findStartDestination().id) { saveState = true }
    launchSingleTop = true
    restoreState = true
}

/** The app once a computer is connected. What's here is where you can go; what it looks like is the skin's ([Skin.Shell]). */
@Composable
fun MainShell(link: MacLink, onPairAnother: () -> Unit) {
    val nav = rememberNavController()
    com.alenlvovich.triage.feature.alerts.AskHook()      // answering an AI agent, over any page
    AlertsHook(nav)   // notification permission prompt, and a tapped alert opening its computer's screen
    WidgetsHook(nav)  // a tapped home-screen widget opening Home on its computer
    val skin = LocalSkin.current
    val demo by link.demo.collectAsState()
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
    LaunchedEffect(route) { TabMemory.saw(route) }
    val inner = ScreenBar.back
    val here = Pane.tabs.firstOrNull { it.route == route && inner == null }
    var under by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(Routes.HOME) }
    if (here != null && under != here.route) under = here.route
    // the pages, once, wherever the skin puts them: changing the theme moves them without losing your place
    val pages = remember(nav) { movableContentOf { Pages(nav) } }
    val state = ShellState(
        tabs = Pane.tabs, here = here, under = Pane.tabs.firstOrNull { it.route == under }, route = route,
        title = ScreenBar.title ?: here?.title ?: Pane.entries.firstOrNull { it.route == route }?.title ?: "",
        // a page says which computer it's about
        about = if (here != null || route in Pane.tabs.map { it.route } || route == Routes.ALERTS || route == Routes.HELP) null else if (ScreenBar.phone) "This phone" else Core.links.computers.display(name),
        go = { nav.tab(it.route) }, back = inner ?: if (here == null && nav.previousBackStackEntry != null) ({ nav.popBackStack() }) else null,
        computer = rememberComputerFace(link, onPairAnother),
        alerts = asks.values.sumOf { it.size }, openAlerts = { nav.navigate(Routes.ALERTS) }, help = ScreenBar.help, openHelp = { if (route != Routes.HELP) nav.navigate(Routes.HELP) },
        actions = ScreenBar.actions, heart = rememberHeart(), openHeart = { if (route != Routes.HEART) nav.navigate(Routes.HEART) },
        full = ScreenBar.full, pinned = ScreenBar.pinned > 0,
        banner = if (demo && !Demo.quiet) ShellBanner("A sample Mac, made-up numbers", "Connect Yours") { link.stopDemo() } else null,
        status = if (!reconnecting) null else if (step.isEmpty() || step.startsWith("Connected")) "Reconnecting to $name…" else com.alenlvovich.triage.core.link.ConnWords.step(step, name),
    )
    CompositionLocalProvider(LocalBeat provides remember { EcgEngine() }) {
        skin.Shell(state) {
            Box(Modifier.fillMaxSize()) {
                pages()
                com.alenlvovich.triage.ui.components.UndoBar(Modifier.align(Alignment.BottomCenter))
            }
        }
    }
    if (beat) com.alenlvovich.triage.ui.components.FirstBeat(com.alenlvovich.triage.core.link.Computers.pretty(name)) { beat = false }
}

/** Every page. The skin may wrap or replace one ([Skin.Page]); going there and back is always this. */
@Composable
private fun Pages(nav: NavHostController) {
    NavHost(nav, startDestination = Routes.HOME) {
        page(Routes.HOME) { HomeScreen(nav) }
        page(Routes.HEART) { HeartScreen(nav) }
        page(Routes.FILES) { FilesScreen(nav) }
        page(Routes.REMOTE) { RemoteScreen(nav) }
        page(Routes.TOOLS) { ToolsScreen(nav) }
        page(Routes.SETTINGS) { SettingsScreen(nav) }
        page(Routes.HELP) { HowToScreen() }
        composable(TOOL_ROUTE, arguments = toolArgs) { e -> LocalSkin.current.Page("tool/" + e.arguments?.getString("id").orEmpty()) { ToolHost(nav, e.arguments) } }
        page(Routes.APPS) { AppsScreen(nav) }
        page(Routes.ALERTS) { AlertsScreen(nav) }
        page(Routes.WIDGETS) { WidgetsScreen(nav) }
        page(Routes.LOG) { com.alenlvovich.triage.feature.settings.ConnectionLogScreen() }
        filesRoutes(nav)   // Files: folders, PDF Editor, Clipboard, Free Up Space
    }
}

/** A route whose page the skin may take over. */
fun NavGraphBuilder.page(route: String, content: @Composable () -> Unit) = composable(route) { LocalSkin.current.Page(route, content) }

/** This phone's own files, with no computer connected. */
@Composable
fun PhoneFilesShell(onClose: () -> Unit) {
    val nav = rememberNavController()
    val entry by nav.currentBackStackEntryAsState()
    val top = entry?.destination?.route.let { it == null || it == Routes.FILES }
    androidx.activity.compose.BackHandler(enabled = top) { onClose() }
    val pages = remember(nav) { movableContentOf { NavHost(nav, startDestination = Routes.FILES) { page(Routes.FILES) { FilesScreen(nav, only = true) }; filesRoutes(nav) } } }
    LocalSkin.current.Shell(ShellState(tabs = emptyList(), here = null, under = null, route = entry?.destination?.route ?: Routes.FILES, title = if (top) "Files on this phone" else ScreenBar.title ?: "", about = null,
        go = {}, back = { if (top) onClose() else nav.popBackStack() }, computer = null, alerts = 0, openAlerts = {}, help = ScreenBar.help, openHelp = {}, actions = ScreenBar.actions, heart = HeartNow(null, false), openHeart = {},
        full = false, pinned = ScreenBar.pinned > 0, banner = null, status = null)) { pages() }
}

// The computer switcher lives in ComputerSwitcher.kt.
