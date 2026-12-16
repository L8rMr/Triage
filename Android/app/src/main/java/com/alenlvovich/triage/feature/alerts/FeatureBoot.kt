package com.alenlvovich.triage.feature.alerts

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.feature.widgets.Background
import com.alenlvovich.triage.feature.widgets.WidgetFeed
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * Starts alerts, the widget feed and the background schedule in every process, whatever woke it (the launcher, a
 * widget, a background check, a tapped notification). A content provider is created before the app's onCreate, so the
 * start is posted to the main thread and runs right after it, once Core is up. Nothing else lives here.
 */
class FeatureBoot : ContentProvider() {
    override fun onCreate(): Boolean {
        val ctx = context?.applicationContext ?: return true
        Handler(Looper.getMainLooper()).post { start(ctx) }
        return true
    }

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0

    companion object {
        @Volatile private var started = false
        private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

        /** Main thread. Once per process. */
        fun start(context: Context) {
            if (started) return
            started = true
            val app = context.applicationContext
            AlertCenter.start(app)
            WidgetFeed.start(app)
            // first pairing (or forgetting the last computer) turns the background check on or off
            scope.launch {
                Core.links.computers.all.map { it.isEmpty() }.distinctUntilChanged().collect { Background.reschedule(app) }
            }
        }
    }
}
