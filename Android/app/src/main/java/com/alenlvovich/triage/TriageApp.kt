package com.alenlvovich.triage

import android.app.Application
import com.alenlvovich.triage.core.Core

class TriageApp : Application() {
    override fun onCreate() {
        super.onCreate()
        instance = this
        Core.init(this)
    }
    companion object { lateinit var instance: TriageApp }
}
