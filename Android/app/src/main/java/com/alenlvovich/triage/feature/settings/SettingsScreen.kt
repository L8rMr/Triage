package com.alenlvovich.triage.feature.settings

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.text.font.FontWeight
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.components.FeaturePlaceholder
import com.alenlvovich.triage.ui.components.LicenseField
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.theme.Triage

/** Placeholder: the settings feature agent replaces the rest; License is here already (LicenseSection). */
@Composable
fun SettingsScreen(nav: NavHostController) {
    FeaturePlaceholder("Settings", "This phone's name, theme, your computers and Triage Pro.") { LicenseSection() }
}

/** Settings › Triage Pro: where Pro comes from on this phone, and the key field. */
@Composable
fun LicenseSection() {
    val p = Triage.palette
    val s by Core.pro.state.collectAsState()
    SectionLabel("Triage Pro")
    TriageCard {
        val line = when {
            s.licensed -> s.license!!.planName
            s.license != null && s.updatesEnded -> "${s.license!!.planName}: updates ended before this version"
            s.viaComputer != null -> "Pro through ${s.viaComputer}"
            s.trialDaysLeft != null -> "Pro trial: ${s.trialDaysLeft} day${if (s.trialDaysLeft == 1) "" else "s"} left"
            else -> "Free: vitals and the widget for one computer"
        }
        Text(line, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = if (s.isUnlocked) p.accent else p.text)
        s.license?.let { Text(it.seats, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        s.license?.founder?.let { Text("Founder #$it of 1,000. Thank you for being early.", style = MaterialTheme.typography.bodySmall, color = p.accent) }
        if (!s.licensed) LicenseField()
        Text("Pro adds the remote screen, file actions, AI alerts and a second computer. A computer with Triage Pro makes this phone Pro too.",
            style = MaterialTheme.typography.bodySmall, color = p.secondary)
    }
}
