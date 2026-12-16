package com.alenlvovich.triage.feature.widgets

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.navigation.NavHostController
import com.alenlvovich.triage.MainActivity
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.ui.nav.Routes
import com.alenlvovich.triage.ui.nav.tab
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * A tapped widget (or a triage://home link): remember which computer it showed, then bring Triage up on Home
 * (TriageWidgets.swift's widgetURL). Shows nothing itself.
 */
class WidgetOpenActivity : Activity() {
    companion object {
        const val EXTRA_COMPUTER = "computer"
        /** The computer a tapped widget showed, until the shell has switched to it. "" = just Home. */
        val open = MutableStateFlow<String?>(null)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        open.value = intent?.getStringExtra(EXTRA_COMPUTER) ?: intent?.data?.getQueryParameter("computer") ?: ""
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
        finish()
    }
}

/** Lives in the tab shell (one line in Nav.kt): a tapped widget opens Home on the computer it showed. */
@Composable
fun WidgetsHook(nav: NavHostController) {
    val want by WidgetOpenActivity.open.collectAsState()
    val active by Core.links.active.collectAsState()
    val session by active.session.collectAsState()
    LaunchedEffect(want, active, session) {
        val name = want ?: return@LaunchedEffect
        val here = name.isEmpty() || (active.macName.value == name && active.phase.value == Phase.Ready)
        if (!here) {
            val live = Core.links.link(name)
            when {
                live != null -> Core.links.select(live)
                Core.links.computers.all.value.any { it.name == name } -> Core.links.switchTo(name, Core.discovery.found.value)
            }
            // switching: Home opens once that computer is on screen; one this phone can't switch to just opens Home
            if (Core.links.active.value !== active) return@LaunchedEffect
        }
        WidgetOpenActivity.open.value = null
        nav.tab(Routes.HOME)
    }
}
