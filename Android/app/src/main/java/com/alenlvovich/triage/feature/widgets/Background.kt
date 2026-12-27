package com.alenlvovich.triage.feature.widgets

import android.content.Context
import android.os.PowerManager
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.feature.alerts.AlertCenter
import com.alenlvovich.triage.feature.alerts.FeatureBoot
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.util.concurrent.TimeUnit

/**
 * Readings and alerts while Triage is closed, with no foreground service and no server: WorkManager wakes the app on
 * a schedule (CheckPlan), it reconnects to the computer, takes one reading, listens a few seconds for alerts, and
 * hangs up. Android decides the exact moment (Doze, battery saver, App Standby), like iOS's background refresh.
 */
object Background {
    private const val WORK = "triage.check"
    private const val NOW = "triage.check.now"
    private const val LAST = "check.last"
    private const val LAST_NOTE = "check.note"

    /** A computer that said how to reach it from outside: a check works on mobile data too. */
    val away: Boolean get() = Core.links.cards.all.value.any { it.rv != null }

    /** Paired with a computer before: there's something to reconnect to. */
    fun paired(): Boolean = Core.links.computers.all.value.isNotEmpty() || Core.links.cards.all.value.isNotEmpty()

    /** Schedule (or stop) the background check to match the widgets on the home screen and Settings. */
    fun reschedule(context: Context) {
        val wm = WorkManager.getInstance(context)
        val minutes = CheckPlan.minutes(paired(), WidgetFeed.placed(context), WidgetFeed.refresh(context), AlertCenter.background)
        if (minutes == null) { wm.cancelUniqueWork(WORK); return }
        val req = PeriodicWorkRequestBuilder<CheckWorker>(minutes.toLong(), TimeUnit.MINUTES)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).setRequiresBatteryNotLow(true).build())
            .build()
        wm.enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.UPDATE, req)
    }

    /** One reading as soon as Android lets it (a push came in): the same check, once, ahead of the schedule. */
    fun now(context: Context) {
        val req = OneTimeWorkRequestBuilder<CheckWorker>()
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(NOW, ExistingWorkPolicy.KEEP, req)
    }

    /** For Settings: when the last background check ran and what it found. */
    fun lastCheck(): Pair<Double, String>? {
        val t = Core.prefs.double(LAST) ?: return null
        return t to (Core.prefs.string(LAST_NOTE) ?: "")
    }

    internal fun noteCheck(what: String) {
        Core.prefs.put(LAST, (System.currentTimeMillis() / 1000.0).toString())
        Core.prefs.put(LAST_NOTE, what)
    }
}

class CheckWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val ctx = applicationContext
        withContext(Dispatchers.Main) { FeatureBoot.start(ctx) }
        // Triage is on screen: the live feed already has everything
        if (withContext(Dispatchers.Main) { appOpen() }) { WidgetFeed.reload(ctx); return Result.success() }

        val now = System.currentTimeMillis() / 1000.0
        val widgets = WidgetFeed.placed(ctx)
        val powerSave = ctx.getSystemService(PowerManager::class.java)?.isPowerSaveMode == true
        val age = now - (WidgetStore.snap.value?.t ?: 0.0)
        if (!CheckPlan.shouldConnect(widgets, AlertCenter.background, Core.net.onWiFi, powerSave, age, Background.away)) {
            Background.noteCheck(if (powerSave) "Skipped: battery saver is on" else "Skipped: not on Wi-Fi")
            return Result.success()
        }

        val link = Core.links.active.value
        val before = link.vitals.value?.t ?: 0.0
        withContext(Dispatchers.Main) {
            // links that were up when Triage went to the background pick up where they were
            Core.links.resumeAll()
            if (link.phase.value == Phase.Idle || link.phase.value is Phase.Failed) {
                val want = link.rememberedMac.value ?: Core.links.computers.all.value.firstOrNull()?.name
                if (want != null) link.reach(want, lookAround(want))
            }
        }

        // one fresh reading, 25 seconds at most
        var got = false
        for (i in 0 until 50) {
            delay(500)
            if ((link.vitals.value?.t ?: 0.0) > before) { got = true; break }
        }
        // an alert sent while the link is up arrives now (the computer waits 4 s for the phone's receipt)
        if (got && AlertCenter.background) delay(6000)

        if (!got) WidgetStore.markUnreachable()
        WidgetFeed.reload(ctx)
        Background.noteCheck(if (got) "Got a reading from ${link.macName.value}" else "Couldn't reach ${link.macName.value.ifEmpty { "your computer" }}")

        withContext(Dispatchers.Main) {
            if (!appOpen()) {
                // hang up; opening Triage reconnects (a link that never got in goes back to idle, so Wi-Fi walks back in)
                if (!got) link.disconnect()
                Core.links.suspendNow()        // before returning: a frozen app never runs a later timer
            }
        }
        return Result.success()
    }

    private fun appOpen() = ProcessLifecycleOwner.get().lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)

    /** On Wi-Fi, a few seconds of Bonjour-style discovery finds the computer on the spot. */
    private suspend fun lookAround(want: String) = if (!Core.net.onWiFi) emptyList() else {
        Core.discovery.start()
        var i = 0
        while (i < 12 && Core.discovery.found.value.none { it.name == want }) { delay(250); i++ }
        val found = Core.discovery.found.value
        Core.discovery.stop()
        found
    }
}
