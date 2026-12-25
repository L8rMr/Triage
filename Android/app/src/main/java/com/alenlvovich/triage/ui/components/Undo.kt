package com.alenlvovich.triage.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Computers
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull

/** The computer says when a change can be put back ("undo" in its answer): offer it here, for long enough to read. */
object UndoOffer {
    data class Offer(val id: String, val title: String, val computer: String)
    val offer = MutableStateFlow<Offer?>(null)
    val said = MutableStateFlow<String?>(null)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    fun take(d: JsonObject, computer: String) {
        val id = (d["undo"] as? JsonPrimitive)?.contentOrNull ?: return
        val o = Offer(id, (d["undoTitle"] as? JsonPrimitive)?.contentOrNull ?: "Done", computer)
        scope.launch { offer.value = o; delay(10_000); if (offer.value == o) offer.value = null }
    }

    suspend fun undo(id: String, computer: String) {
        offer.value = null
        val link = Core.links.link(computer)?.takeIf { it.phase.value == Phase.Ready }
        if (link == null) { say("${Computers.pretty(computer)} isn't connected. You can still undo it from Alerts for a day."); return }
        try {
            val d = link.call("undoRun", args("id" to id), 60_000)
            fun n(k: String) = (d[k] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0
            say(result(n("back"), n("stuck")))
        } catch (c: kotlinx.coroutines.CancellationException) { throw c } catch (e: Exception) { say(e.message ?: "That couldn't be undone") }
    }
    fun undoSoon(o: Offer) { scope.launch { undo(o.id, o.computer) } }
    private fun say(s: String) { scope.launch { said.value = s; delay(4000); if (said.value == s) said.value = null } }

    fun result(back: Int, stuck: Int): String =
        if (stuck == 0) (if (back == 1) "Put back" else "Put back $back files")
        else (if (back == 0) "Nothing" else "$back") + " put back. $stuck couldn't be: the name is taken now, or it's open in another app or was moved again."
}

@Composable
fun UndoBar(modifier: Modifier = Modifier) {
    val p = Triage.palette
    val o by UndoOffer.offer.collectAsState()
    val said by UndoOffer.said.collectAsState()
    AnimatedVisibility(o != null || said != null, modifier.padding(horizontal = 16.dp, vertical = 12.dp), enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
        Row(Modifier.fillMaxWidth().background(p.text, RoundedCornerShape(26.dp)).padding(start = 18.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(o?.title ?: said ?: "", Modifier.weight(1f).padding(vertical = 14.dp), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = p.bg)
            o?.let { x -> TextButton(onClick = { UndoOffer.undoSoon(x) }) { Text("Undo", color = p.bg, fontWeight = FontWeight.Bold) } }
        }
    }
}
