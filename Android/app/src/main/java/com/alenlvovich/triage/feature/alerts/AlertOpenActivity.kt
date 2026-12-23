package com.alenlvovich.triage.feature.alerts

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import com.alenlvovich.triage.MainActivity

/**
 * A tapped alert: remember which computer it came from, then bring Triage up (the shell's AlertsHook switches to that
 * computer and opens its screen). An activity rather than a broadcast, because Android 12+ won't let a receiver
 * start an activity from a notification tap. Shows nothing itself.
 */
class AlertOpenActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AlertCenter.start(this)
        intent?.getStringExtra(AlertCenter.EXTRA_ID)?.let { AlertCenter.markRead(it) }
        val id = intent?.getStringExtra(AlertCenter.EXTRA_ID).orEmpty()
        intent?.getStringExtra(AlertCenter.EXTRA_COMPUTER)?.takeIf { it.isNotEmpty() }?.let {
            if (AskRule.buttons(id) != null) AskCenter.open.value = AskCenter.Open(id, it) else { AlertCenter.openPage = AlertPage.of(id); AlertCenter.openRemote.value = it }
        }
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
        finish()
    }
}
