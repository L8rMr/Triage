package com.alenlvovich.triage.feature.alerts

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.feature.tools.openTool
import com.alenlvovich.triage.ui.nav.Routes
import com.alenlvovich.triage.ui.nav.tab

/**
 * Lives in the tab shell (one line in Nav.kt). Shows Android's notification prompt when alerts ask for it, and when a
 * tapped alert names a computer: switches to it and opens its screen (TriageApp.swift's openRemoteIfAsked).
 */
@Composable
fun AlertsHook(nav: NavHostController) {
    val ask by AlertCenter.wantsAsk.collectAsState()
    val prompt = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { AlertCenter.refresh() }
    LaunchedEffect(ask) {
        if (!ask) return@LaunchedEffect
        AlertCenter.wantsAsk.value = false
        if (AlertCenter.needsPermission()) { AlertCenter.asking(); prompt.launch(AlertCenter.POST) } else AlertCenter.refresh()
    }
    // back from Android's settings: notifications may have been turned on or off there
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { AlertCenter.refresh() }

    val want by AlertCenter.openRemote.collectAsState()
    val active by Core.links.active.collectAsState()
    val session by active.session.collectAsState()
    LaunchedEffect(want, active, session) {
        val name = want ?: return@LaunchedEffect
        if (active.macName.value == name && active.phase.value == Phase.Ready) {
            AlertCenter.openRemote.value = null
            when (AlertCenter.openPage.also { AlertCenter.openPage = null }) {
                AlertPage.Apps -> nav.navigate(Routes.APPS)
                AlertPage.Space -> nav.openTool("space")
                AlertPage.Alerts -> nav.openTool("alerts")
                null -> nav.tab(Routes.REMOTE)
            }
            return@LaunchedEffect
        }
        val live = Core.links.link(name)
        when {
            live != null -> Core.links.select(live)
            Core.links.computers.all.value.any { it.name == name } -> Core.links.switchTo(name, Core.discovery.found.value)
        }
        // a computer this phone doesn't know (or a second one without Pro): show the alerts instead
        if (Core.links.active.value === active) {
            AlertCenter.openRemote.value = null
            nav.navigate(Routes.ALERTS)
        }
    }
}
