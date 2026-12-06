package com.alenlvovich.triage.feature.remote

import androidx.compose.runtime.Composable
import androidx.navigation.NavHostController
import com.alenlvovich.triage.ui.components.FeaturePlaceholder
import com.alenlvovich.triage.ui.components.ProGate

/** Placeholder: the remote feature agent replaces this file's body (keep the signature; the nav graph calls it). */
@Composable
fun RemoteScreen(nav: NavHostController) {
    ProGate("Remote screen") {
        FeaturePlaceholder("Remote", "Your computer's screen, with touch, keyboard and mouse.")
    }
}
