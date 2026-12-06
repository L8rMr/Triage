package com.alenlvovich.triage.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.theme.Triage

/** A screen that's on its way: the feature agent replaces the call with the real thing. */
@Composable
fun FeaturePlaceholder(title: String, line: String, extra: @Composable () -> Unit = {}) {
    val p = Triage.palette
    ThemeBackdrop {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            TriageCard {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                Text(line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            }
            extra()
        }
    }
}
