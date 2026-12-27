package com.alenlvovich.triage.feature.alerts

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationChannelGroup
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.alenlvovich.triage.R
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.LinkEvent
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer

// MARK: "Your AI needs you" on Android
//
// A computer sends an alert when an AI agent on it runs `triage notify "…" --from "Claude Code"`. It arrives over the
// encrypted link from any connected computer (LinkEvent.Alert; MacLink already sends the "alertSeen" receipt) and
// becomes a notification on the channel for its kind. Tapping it opens that computer's screen.
//
// With Triage closed the iPhone gets alerts through iCloud push. Here a computer that finds no phone on the link seals
// the alert for this phone and sends it through the Triage relay as a Firebase push (core/push/Push.kt), and keeps it
// to hand over on the next connection too. The background check (CheckWorker) stays as the fallback.

object AlertCenter {
    const val EXTRA_COMPUTER = "triage.alert.computer"
    const val EXTRA_ID = "triage.alert.id"
    const val POST = "android.permission.POST_NOTIFICATIONS"
    private const val HISTORY = "alerts.history"
    private const val PERM_ASKED = "alerts.permAsked"
    /** Look for alerts while Triage is closed (on by default; Settings › AI alerts). */
    const val BACKGROUND = "alerts.background"
    /** Settings › AI alerts: off keeps the phone quiet (no notification, no background checks); Recent alerts still fills in. */
    const val ON = "alerts.on"
    private val _enabled = kotlinx.coroutines.flow.MutableStateFlow(true)
    val enabled: kotlinx.coroutines.flow.StateFlow<Boolean> = _enabled
    fun setEnabled(on: Boolean) { Core.prefs.putBool(ON, on); _enabled.value = on }
    private const val GROUP = "triage.ai"

    private lateinit var app: Context
    @Volatile private var started = false
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val serializer = ListSerializer(ReceivedAlert.serializer())

    private val _history = MutableStateFlow<List<ReceivedAlert>>(emptyList())
    /** The last 50 alerts, newest first. */
    val history: StateFlow<List<ReceivedAlert>> = _history

    /** A tapped alert: open this computer's remote screen (the shell clears it once it's on screen). */
    val openRemote = MutableStateFlow<String?>(null)
    /** …or, for one of the computer's own alerts, the page that shows what's behind it. */
    @Volatile var openPage: AlertPage? = null

    /** Asking Android for permission needs an activity: the shell's AlertsHook shows the prompt when this is set. */
    val wantsAsk = MutableStateFlow(false)

    private val _allowed = MutableStateFlow<Boolean?>(null)
    /** null until we've asked; true when notifications can show; false when they're off in Android's settings. */
    val allowed: StateFlow<Boolean?> = _allowed

    val background: Boolean get() = Core.prefs.bool(BACKGROUND, true) && Core.prefs.bool(ON, true)

    /** Once per process. Safe to call from anywhere (the app's boot, a background check, a tapped notification). */
    @Synchronized
    fun start(context: Context) {
        _enabled.value = Core.prefs.bool(ON, true)
        if (started) return
        started = true
        app = context.applicationContext
        _history.value = load()
        createChannels()
        refresh()
        scope.launch {
            Core.links.events.collect { (l, e) ->
                if (e is LinkEvent.Alert) {
                    arrived(e)
                    if (AskRule.buttons((e.body["id"] as? kotlinx.serialization.json.JsonPrimitive)?.content ?: "") != null) AskCenter.refreshSoon(l)
                }
                if (e is LinkEvent.Other && e.t == "alertGone") (e.body["id"] as? kotlinx.serialization.json.JsonPrimitive)?.content?.let { AskCenter.gone(app, it) }
            }
        }
        // a computer that can send "your AI needs you" alerts: ask for notifications once, now that it's paired
        scope.launch {
            Core.links.version.collect {
                Core.links.all.value.filter { it.phase.value == Phase.Ready }.forEach { AskCenter.refreshSoon(it) }
            }
        }
    }

    // MARK: Permission

    /** Android 13+ asks before an app may post notifications. */
    fun needsPermission(): Boolean =
        Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(app, POST) != PackageManager.PERMISSION_GRANTED

    /** Where notifications stand. */
    fun refresh() {
        if (!started) return
        val on = !needsPermission() && NotificationManagerCompat.from(app).areNotificationsEnabled()
        _allowed.value = when {
            on -> true
            needsPermission() && !Core.prefs.bool(PERM_ASKED) -> null
            else -> false
        }
    }

    fun ask() { if (needsPermission()) wantsAsk.value = true else refresh() }

    /** The shell is about to show Android's prompt. */
    fun asking() { Core.prefs.putBool(PERM_ASKED, true) }

    /** Turned off (or the prompt was declined twice): only Android's settings can turn it back on. */
    fun settingsIntent(): Intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        .putExtra(Settings.EXTRA_APP_PACKAGE, app.packageName)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    // MARK: Arriving

    /** An alert that came another way than the link (a push through the relay): same history, same notification. */
    @Synchronized
    fun receive(body: kotlinx.serialization.json.JsonObject, from: String) = arrived(LinkEvent.Alert(body, from))

    private fun arrived(e: LinkEvent.Alert) {
        val a = ReceivedAlert.from(e.body, e.from)
        if (_history.value.any { it.id == a.id && it.told }) return
        save(AlertHistory.add(_history.value, a))
        show(a)
    }

    /** One notification per alert, on its kind's channel; tapping it opens it ([AlertOpenActivity]). */
    @SuppressLint("MissingPermission")   // checked just below (needsPermission covers Android 13+)
    private fun show(a: ReceivedAlert) {
        val nm = NotificationManagerCompat.from(app)
        if (!Core.prefs.bool(ON, true) || needsPermission() || !nm.areNotificationsEnabled()) return
        val tap = Intent(app, AlertOpenActivity::class.java)
            .putExtra(EXTRA_COMPUTER, a.computer)
            .putExtra(EXTRA_ID, a.id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val pi = PendingIntent.getActivity(app, a.id.hashCode(), tap, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val k = a.kind
        val n = NotificationCompat.Builder(app, k.channel)
            .setSmallIcon(R.drawable.ic_stat_alert)
            .setContentTitle(a.title)
            .setContentText(a.text)
            .setSubText(a.computer)
            .setStyle(NotificationCompat.BigTextStyle().bigText(a.text))
            .setWhen((a.at * 1000).toLong())
            .setShowWhen(true)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(if (k.urgent) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .setGroup(GROUP)
            .setContentIntent(pi)

        // a question gets its buttons, unless this phone may only look at that computer
        if (AskRule.buttons(a.id) != null && Core.links.link(a.computer)?.let { it.phase.value == Phase.Ready && it.mode.value != "full" } != true) AskCenter.addButtons(app, n, a, pi)
        else n.addAction(0, "Open ${a.computer}", pi)
        nm.notify(a.id, 0, n.build())
    }

    private fun createChannels() {
        val nm = app.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannelGroup(NotificationChannelGroup("ai", "AI alerts"))
        nm.createNotificationChannels(AlertKind.entries.map { k ->
            NotificationChannel(k.channel, k.label, if (k.urgent) NotificationManager.IMPORTANCE_HIGH else NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = k.about
                group = "ai"
            }
        })
    }

    // MARK: History

    fun settle(id: String, how: String) { save(AlertHistory.settle(_history.value, id, how)) }

    /** Gone from the computer's list, and not answered here (that's settled first). */
    fun over(id: String) { _history.value.firstOrNull { it.id == id }?.let { settle(id, AlertHistory.ending(it, System.currentTimeMillis() / 1000.0)) } }

    /** What's waiting on a computer right now: write down any we hadn't heard about, and close the ones that are over. */
    @Synchronized
    fun waiting(asks: List<PhoneAsk>, computer: String) {
        val now = System.currentTimeMillis() / 1000.0
        var l = _history.value
        for (a in asks) if (l.none { it.id == a.id }) l = AlertHistory.add(l, ReceivedAlert(a.id, a.headline, a.text, computer, at = now, told = false))
        l = AlertHistory.still(l, asks.map { it.id }.toSet(), computer, now)
        if (l != _history.value) save(l)
    }

    fun markRead(id: String) { save(AlertHistory.markRead(_history.value, id)) }
    fun markAllRead() { save(AlertHistory.markAllRead(_history.value)) }

    fun delete(id: String) {
        save(AlertHistory.remove(_history.value, id))
        if (started) NotificationManagerCompat.from(app).cancel(id, 0)
    }

    fun clear() {
        val (stay, go) = _history.value.partition { it.ask && it.end == null && System.currentTimeMillis() / 1000.0 - it.at < AlertHistory.WAITS }        // one that can still be answered isn't history
        val ids = go.map { it.id }
        save(stay)
        if (started) ids.forEach { NotificationManagerCompat.from(app).cancel(it, 0) }
    }

    private fun load(): List<ReceivedAlert> =
        Core.prefs.string(HISTORY)?.let { runCatching { WireJson.decodeFromString(serializer, it) }.getOrNull() } ?: emptyList()

    private fun save(l: List<ReceivedAlert>) {
        _history.value = l
        Core.prefs.put(HISTORY, WireJson.encodeToString(serializer, l))
    }
}
