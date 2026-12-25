package com.alenlvovich.triage.feature.alerts

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.RemoteInput
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.alenlvovich.triage.R
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.LinkException
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.string
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

// MARK: Answering an AI agent from Android
//
// A computer sends what Claude Code or Codex wants to do; the answer goes back over the same encrypted link and only
// counts from a phone with Full control. Approve and Reply on the notification need the phone unlocked.

object AskCenter {
    data class Open(val id: String, val computer: String)
    /** The answer screen: set by a tapped notification, or the bar in the app. */
    val open = MutableStateFlow<Open?>(null)

    private val _waiting = MutableStateFlow<Map<String, List<PhoneAsk>>>(emptyMap())
    /** Waiting for an answer, by computer. */
    val waiting: StateFlow<Map<String, List<PhoneAsk>>> = _waiting
    /** A question as last heard, before asking its computer again. */
    fun known(o: Open): PhoneAsk? = waiting.value[o.computer]?.firstOrNull { it.id == o.id }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    fun refreshSoon(l: MacLink) { scope.launch { refresh(l) } }

    /** What's waiting on a computer right now. Empty from an older one, or for a view-only phone. */
    suspend fun refresh(l: MacLink): List<PhoneAsk> {
        val name = l.macName.value
        if (l.phase.value != Phase.Ready || l.mode.value != "full" || "aiAsks" !in l.ops.value || !l.open) { set(name, emptyList()); return emptyList() }
        val asks = try { PhoneAsk.list(l.call("aiAsks")["asks"]) } catch (e: LinkException) { return _waiting.value[name].orEmpty() }
        set(name, asks)
        if (!l.demo.value) AlertCenter.waiting(asks, name)
        return asks
    }

    private fun set(name: String, asks: List<PhoneAsk>) { _waiting.value = if (asks.isEmpty()) _waiting.value - name else _waiting.value + (name to asks) }

    /** That computer is gone from this phone (the sample, when you leave it). */
    fun forget(computer: String) { set(computer, emptyList()); if (open.value?.computer == computer) open.value = null }

    /** Settled somewhere (here, another phone, or the computer): take it down everywhere on this phone. */
    fun gone(context: Context, id: String) {
        AlertCenter.over(id)
        for ((c, a) in _waiting.value) set(c, a.filter { it.id != id })
        if (open.value?.id == id) open.value = null
        NotificationManagerCompat.from(context).cancel(id, 0)
    }

    /** Sends an answer, connecting first when Triage isn't open. Returns why it didn't get there, or null. */
    suspend fun send(context: Context, payload: JsonObject, computer: String): String? {
        val l = reachable(computer, 40) ?: return "Couldn't reach $computer, so nothing was sent. It's still waiting there."
        return try {
            l.call("aiAnswer", payload)
            payload["id"].string()?.let {
                AlertCenter.settle(it, when (payload["answer"].string()) { "allow" -> "approved"; "deny" -> "denied"; else -> "answered" })
                gone(context, it)
            }
            null
        } catch (e: LinkException) { e.message ?: "The computer didn't take it" }
    }

    /** This computer, connected: the link that's up, or a new one that gets there in time. */
    suspend fun reachable(name: String, seconds: Int): MacLink? = withContext(Dispatchers.Main) {
        if (name.isEmpty()) return@withContext null
        var was = -1      // a link says "ready" while it sleeps in the background: only a new session, or an answer, proves it
        val up = Core.links.link(name)
        val l = up ?: Core.links.forAnswer(name) ?: return@withContext null
        if (up != null) {
            if (l.phase.value == Phase.Ready) {
                if (runCatching { l.call("info", timeoutMs = 4_000) }.isSuccess) return@withContext l
                was = l.session.value
                l.suspend(); delay(100)
            }
            l.resume()
        } else {
            if (Core.net.onWiFi) { Core.discovery.start(); var i = 0; while (i++ < 12 && Core.discovery.found.value.none { it.name == name }) delay(250) }
            l.reach(name, Core.discovery.found.value)
        }
        val end = System.currentTimeMillis() + seconds * 1000L
        while (System.currentTimeMillis() < end) {
            if (l.phase.value == Phase.Ready && l.session.value != was) return@withContext l
            if (l.phase.value is Phase.Failed && System.currentTimeMillis() + 3000 < end) { l.reach(name, Core.discovery.found.value); delay(2000) }
            delay(200)
        }
        null
    }

    // MARK: The notification's buttons

    const val EXTRA_ACTION = "triage.ask.action"
    const val EXTRA_TITLE = "triage.ask.title"
    const val TEXT = "triage.ask.text"

    fun addButtons(app: Context, b: NotificationCompat.Builder, a: ReceivedAlert, tap: PendingIntent) {
        fun action(what: String, label: String, unlocked: Boolean, input: RemoteInput? = null): NotificationCompat.Action {
            val i = Intent(app, AskReceiver::class.java).setAction("triage.ask.$what.${a.id}").putExtra(EXTRA_ACTION, what)
                .putExtra(AlertCenter.EXTRA_ID, a.id).putExtra(AlertCenter.EXTRA_COMPUTER, a.computer).putExtra(EXTRA_TITLE, a.title)
            // a typed reply is written into the intent, so that one can't be immutable; it names its receiver, so nobody else can take it
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or if (input != null && Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else if (input != null) 0 else PendingIntent.FLAG_IMMUTABLE
            return NotificationCompat.Action.Builder(0, label, PendingIntent.getBroadcast(app, (what + a.id).hashCode(), i, flags))
                .setAuthenticationRequired(unlocked).apply { input?.let { addRemoteInput(it) } }.build()
        }
        when (AskRule.buttons(a.id)) {
            // before Android 12 a button can't insist on the phone being unlocked, so there it has to be opened
            AskButtons.ApproveDeny -> {
                if (Build.VERSION.SDK_INT >= 31) b.addAction(action(AskRule.APPROVE, "Approve", true)) else b.addAction(0, "Open to answer", tap)
                b.addAction(action(AskRule.DENY, "Deny", false))
            }
            AskButtons.Reply -> if (Build.VERSION.SDK_INT >= 31) b.addAction(action(AskRule.REPLY, "Reply", true, RemoteInput.Builder(TEXT).setLabel("What should it do next?").build())) else b.addAction(0, "Open to answer", tap)
            else -> b.addAction(0, "Open to answer", tap)
        }
    }

    /** What the notification says while the answer is on its way, and if it never got there. */
    @SuppressLint("MissingPermission")
    fun note(app: Context, id: String, computer: String, title: String, text: String, busy: Boolean) {
        val nm = NotificationManagerCompat.from(app)
        if (!nm.areNotificationsEnabled()) return
        val tap = PendingIntent.getActivity(app, id.hashCode(), Intent(app, AlertOpenActivity::class.java).putExtra(AlertCenter.EXTRA_COMPUTER, computer)
            .putExtra(AlertCenter.EXTRA_ID, id).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val b = NotificationCompat.Builder(app, AlertKind.of(title, "").channel).setSmallIcon(R.drawable.ic_stat_alert).setContentTitle(if (busy) title else "Your answer didn't get through")
            .setContentText(text).setStyle(NotificationCompat.BigTextStyle().bigText(text)).setSubText(computer).setContentIntent(tap).setAutoCancel(true)
            .setOnlyAlertOnce(busy).setPriority(NotificationCompat.PRIORITY_HIGH)
        if (busy) b.setProgress(0, 0, true).setSilent(true) else b.addAction(0, "Open to answer", tap)
        nm.notify(id, 0, b.build())
    }
}

/** A tapped Approve, Deny, or Reply. */
class AskReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(AlertCenter.EXTRA_ID) ?: return
        val computer = intent.getStringExtra(AlertCenter.EXTRA_COMPUTER) ?: return
        val title = intent.getStringExtra(AskCenter.EXTRA_TITLE) ?: "Your AI"
        val text = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(AskCenter.TEXT)?.toString()
        val p = AskRule.payload(intent.getStringExtra(AskCenter.EXTRA_ACTION), id, text)
        if (p == null) { AskCenter.note(context, id, computer, title, "Nothing was sent. Open it to answer.", busy = false); return }
        AskCenter.note(context, id, computer, title, "Sending your answer…", busy = true)
        val w = OneTimeWorkRequestBuilder<AskWorker>().setInputData(workDataOf("p" to p.toString(), "c" to computer, "t" to title, "id" to id))
        if (Build.VERSION.SDK_INT >= 31) w.setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
        WorkManager.getInstance(context).enqueueUniqueWork("answer-$id", ExistingWorkPolicy.KEEP, w.build())      // a double tap is one answer
    }
}

class AskWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val computer = inputData.getString("c") ?: return Result.success()
        val id = inputData.getString("id") ?: return Result.success()
        val p = inputData.getString("p")?.let { runCatching { WireJson.parseToJsonElement(it).jsonObject }.getOrNull() } ?: return Result.success()
        withContext(Dispatchers.Main) { FeatureBoot.start(applicationContext) }
        val why = AskCenter.send(applicationContext, p, computer)
        // never leave someone thinking they approved (or stopped) something when they didn't
        if (why != null) AskCenter.note(applicationContext, id, computer, inputData.getString("t") ?: "Your AI", why, busy = false)
        withContext(Dispatchers.Main) { if (!ProcessLifecycleOwner.get().lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) Core.links.suspendNow() }
        return Result.success()        // never retried later: an approval that turns up an hour on is worse than none
    }
}
