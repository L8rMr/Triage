package com.alenlvovich.triage

import android.app.Application
import android.content.Context
import android.os.Build
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.crash.CrashReports
import com.alenlvovich.triage.core.store.SharedPrefs

class TriageApp : Application() {
    override fun onCreate() {
        super.onCreate()
        instance = this
        // first, so a crash while starting up is caught too; opt-in, and nothing in builds without a report address
        crashes = CrashReports(SharedPrefs(getSharedPreferences("triage", Context.MODE_PRIVATE)), filesDir, BuildConfig.CRASH_DSN,
            "triage-android@${BuildConfig.VERSION_NAME.substringBefore(' ')}+${BuildConfig.VERSION_CODE}", Build.VERSION.RELEASE)
        crashes.start()
        Core.init(this)
    }
    companion object {
        lateinit var instance: TriageApp
        lateinit var crashes: CrashReports; private set
    }
}
