package com.alenlvovich.triage

/** The version line shown at the bottom of the screen (CI stamps the commit into versionName). */
object BuildConfigInfo {
    val version: String get() = runCatching {
        val app = TriageApp.instance
        app.packageManager.getPackageInfo(app.packageName, 0).versionName ?: "1.0"
    }.getOrDefault("1.0")
}
