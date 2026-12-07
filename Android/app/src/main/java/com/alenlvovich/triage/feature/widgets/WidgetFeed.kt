package com.alenlvovich.triage.feature.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import androidx.glance.appwidget.updateAll
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlin.math.max

/** The widgets' reading and settings, kept in the app's prefs (the widgets run in the app's own process). */
object WidgetStore {
    private const val SNAP = "widget.snap"
    private const val CONFIG = "widget.config"

    private val _snap by lazy { MutableStateFlow(Core.prefs.string(SNAP)?.let { runCatching { WireJson.decodeFromString(WidgetSnap.serializer(), it) }.getOrNull() }) }
    private val _config by lazy { MutableStateFlow(Core.prefs.string(CONFIG)?.let { runCatching { WireJson.decodeFromString(WidgetConfig.serializer(), it) }.getOrNull() } ?: WidgetConfig()) }
    /** The latest reading; null before the first one. */
    val snap: StateFlow<WidgetSnap?> get() = _snap
    val config: StateFlow<WidgetConfig> get() = _config

    /** In memory right away; on disk when the widgets redraw (vitals come every second or two). */
    fun take(s: WidgetSnap) { _snap.value = s }

    fun persist() { _snap.value?.let { Core.prefs.put(SNAP, WireJson.encodeToString(WidgetSnap.serializer(), it)) } }

    fun setConfig(c: WidgetConfig) {
        _config.value = c
        Core.prefs.put(CONFIG, WireJson.encodeToString(WidgetConfig.serializer(), c))
    }

    /** A background check that couldn't reach the computer: the dot turns amber, the numbers stay. */
    fun markUnreachable() { _snap.value?.let { _snap.value = it.copy(connected = false) }; persist() }

    fun theme(id: String) { _snap.value?.let { if (it.themeID != id) _snap.value = it.copy(themeID = id) } }
}

/**
 * Keeps the home-screen widgets fed (WidgetFeed.swift).
 * - While Triage is open: every vitals update from the computer on screen is kept, and the widgets redraw at most every
 *   5 seconds (light enough to be free, quick enough to feel live).
 * - While it's closed: CheckWorker wakes up on the schedule the widgets asked for, reconnects, takes one fresh reading
 *   and redraws them.
 */
@OptIn(ExperimentalCoroutinesApi::class)
object WidgetFeed {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Volatile private var started = false
    private lateinit var app: Context
    private var last = 0L
    private var pending: Job? = null

    @Synchronized
    fun start(context: Context) {
        if (started) return
        started = true
        app = context.applicationContext
        // the computer on screen feeds the widget; switching computers switches the widget too
        scope.launch {
            Core.links.active.flatMapLatest { l -> l.vitals.filterNotNull().map { v -> l to v } }.collect { (l, v) ->
                WidgetStore.take(WidgetSnap.of(v, l.macName.value, Core.theme.activeID(), l.isPC))
                reloadSoon()
            }
        }
        // the theme changed: widgets follow right away
        scope.launch {
            combine(Core.theme.choice, Core.theme.macThemeID) { c, m -> Core.theme.activeID(c, m) }.distinctUntilChanged().collect {
                WidgetStore.theme(it)
                reloadSoon()
            }
        }
    }

    /** Is a Triage widget on the home screen? */
    fun placed(context: Context): Boolean = runCatching {
        AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, VitalsWidgetReceiver::class.java)).isNotEmpty()
    }.getOrDefault(false)

    private fun reloadSoon() {
        if (pending?.isActive == true) return
        pending = scope.launch {
            delay(max(0L, 5000L - (System.currentTimeMillis() - last)))
            last = System.currentTimeMillis()
            reload(app)
        }
    }

    /** Settings changed: redraw now. */
    fun reloadNow(context: Context) { scope.launch { reload(context.applicationContext) } }

    /** Save the reading and redraw every Triage widget now. */
    suspend fun reload(context: Context) {
        WidgetStore.persist()
        if (placed(context)) runCatching { VitalsWidget().updateAll(context) }
    }
}
