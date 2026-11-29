package com.alenlvovich.triage

import android.app.Application

class TriageApp : Application() {
    override fun onCreate() { super.onCreate(); instance = this }
    companion object { lateinit var instance: TriageApp }
}
