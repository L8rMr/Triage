package com.alenlvovich.triage.core.pro

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent
import com.alenlvovich.triage.BuildConfig

/**
 * Buying Pro on a sideloaded APK: the website's Paddle checkout (the same page the site's pricing buttons open), in a
 * Custom Tab. The receipt email's "Unlock Triage" link (/activate) comes back into the app and unlocks it. A Play
 * build (TRIAGE_PLAY_BUILD=1) shows none of this.
 */
object Buy {
    const val SITE = "https://triage.alenlvovich.com"

    enum class Plan(val query: String?, val label: String) {
        Pro(null, "Buy Pro \$39"),
        Lifetime("lifetime", "Founder's Lifetime \$59"),
    }

    /** Whether this build sells Pro at all. */
    val enabled get() = BuildConfig.PURCHASE_UI

    /** The checkout page for a plan, exactly as the site links it (pure, tested). */
    fun url(plan: Plan): String = "$SITE/buy/" + (plan.query?.let { "?plan=$it" } ?: "")

    fun open(ctx: Context, plan: Plan) {
        val uri = Uri.parse(url(plan))
        try {
            CustomTabsIntent.Builder().setShowTitle(true).build().launchUrl(ctx, uri)
        } catch (_: ActivityNotFoundException) {
            runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }
}
