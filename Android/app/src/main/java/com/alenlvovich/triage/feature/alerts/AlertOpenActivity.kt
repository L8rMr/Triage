package com.alenlvovich.triage.feature.alerts

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import com.alenlvovich.triage.MainActivity
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase

/**
 * A tapped alert: open it (AskHook, over whatever is on screen), then bring Triage up. It never waits for the computer,
 * which may be asleep, locked, or a minute from connecting. An activity rather than a broadcast, because Android 12+ won't let a receiver
 * start an activity from a notification tap. Shows nothing itself.
 */
class AlertOpenActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AlertCenter.start(this)
        intent?.getStringExtra(AlertCenter.EXTRA_ID)?.let { AlertCenter.markRead(it) }
        val id = intent?.getStringExtra(AlertCenter.EXTRA_ID).orEmpty()
        intent?.getStringExtra(AlertCenter.EXTRA_COMPUTER)?.takeIf { it.isNotEmpty() }?.let {
            // connected, and it's one of the computer's own: straight to what's behind it
            val page = AlertPage.of(id)
            if (page != null && Core.links.link(it)?.let { l -> l.phase.value == Phase.Ready && l.open } == true) { AlertCenter.openPage = page; AlertCenter.openRemote.value = it }
            else AskCenter.open.value = AskCenter.Open(id, it)
        }
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP))
        finish()
    }
}
