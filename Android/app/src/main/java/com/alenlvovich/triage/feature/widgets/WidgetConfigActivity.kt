package com.alenlvovich.triage.feature.widgets

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.readable
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.theme.Triage
import com.alenlvovich.triage.ui.theme.TriageTheme
import kotlinx.coroutines.launch

/**
 * The iPhone's Edit Widget for one widget: opens when a widget is placed (optional: Done keeps the defaults) and from
 * long-press › Widget settings afterwards. Changes apply as they're made, like on the iPhone.
 */
class WidgetConfigActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent?.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        // backing out before Done still keeps the widget: it starts with the defaults
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) { finish(); return }
        // older Androids don't draw a widget that has a settings screen until it's told to: draw it with the defaults now
        WidgetFeed.reloadNow(applicationContext)
        val provider = AppWidgetManager.getInstance(this).getAppWidgetInfo(id)?.provider?.className
        val full = provider == null || provider == VitalsWidgetReceiver::class.java.name
        enableEdgeToEdge()
        setContent { TriageTheme { EditWidget(id, full) { done() } } }
    }

    private fun done() {
        lifecycleScope.launch {
            Background.reschedule(applicationContext)
            WidgetFeed.reload(applicationContext)
            finish()
        }
    }
}

@Composable
private fun EditWidget(id: Int, full: Boolean, onDone: () -> Unit) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val live by WidgetStore.snap.collectAsState()
    var config by remember { mutableStateOf(WidgetStore.config(id)) }
    fun set(c: WidgetConfig) {
        config = c
        WidgetStore.setConfig(id, c)
        Background.reschedule(ctx)
        WidgetFeed.reloadNow(ctx)
    }
    ThemeBackdrop {
        Column(Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState()).padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Column(Modifier.readable(), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Computer vitals", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = p.text)
                    Text(if (full) "Pick what each spot shows. Small uses spots 1–2, medium 1–4, large 1–6."
                        else "Your Mac or PC at a glance.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                }
                if (full) Preview(live ?: WidgetSnap.sample, config, if (live == null) "Sample: connect to see yours" else null)
                ConfigRows(config, full) { set(it) }
                Button(onClick = onDone, Modifier.fillMaxWidth()) { Text("Done") }
            }
        }
    }
}
