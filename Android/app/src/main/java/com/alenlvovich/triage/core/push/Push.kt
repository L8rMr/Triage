package com.alenlvovich.triage.core.push

import android.content.Context
import android.util.Log
import com.alenlvovich.triage.BuildConfig
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.feature.alerts.AlertCenter
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.alenlvovich.triage.feature.widgets.WidgetFeed
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

// MARK: - "Your AI needs you" with Triage closed, as fast as the iPhone's push
//
// The iPhone gets an iCloud record and Apple's push. Here: this phone hands each paired computer its Firebase token
// over the encrypted link ("pushRegister"). When an alert finds no phone on the link, the computer seals it with the
// pairing's relay key and posts {token, envelope} to the Triage relay, which sends a Firebase data message. Google and
// the relay carry ciphertext only; this service opens it with the pairing's key and posts the same notification the
// link would have. Firebase is set up from build settings (FIREBASE_*), not a google-services.json: without them the
// app builds the same and alerts arrive over the link and the background check, as before.

object Push {
    private const val TAG = "TriagePush"
    private const val TOKEN = "push.token"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    val configured: Boolean
        get() = BuildConfig.FIREBASE_APP_ID.isNotBlank() && BuildConfig.FIREBASE_API_KEY.isNotBlank() && BuildConfig.FIREBASE_PROJECT_ID.isNotBlank()

    /** This phone's Firebase token, once Firebase has handed one over. */
    val token: String? get() = Core.prefs.string(TOKEN)

    fun init(app: Context) {
        if (!configured) return
        runCatching {
            if (FirebaseApp.getApps(app).isEmpty()) {
                // the sender (project number) is the second field of the app id, "1:<number>:android:<hash>"
                val sender = BuildConfig.FIREBASE_SENDER_ID.ifBlank { BuildConfig.FIREBASE_APP_ID.split(':').getOrNull(1) ?: "" }
                val o = FirebaseOptions.Builder()
                    .setApplicationId(BuildConfig.FIREBASE_APP_ID)
                    .setApiKey(BuildConfig.FIREBASE_API_KEY)
                    .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
                    .apply { if (sender.isNotBlank()) setGcmSenderId(sender) }
                    .build()
                FirebaseApp.initializeApp(app, o)
            }
            FirebaseMessaging.getInstance().token.addOnSuccessListener { tokenChanged(it) }
        }.onFailure { Log.w(TAG, "Firebase didn't start: ${it.message}") }
    }

    fun tokenChanged(t: String?) {
        if (t.isNullOrBlank() || t == token) return
        Core.prefs.put(TOKEN, t)
        // every computer that's connected right now learns the new token
        for (l in Core.links.all.value) if (l.phase.value == Phase.Ready) scope.launch { register(l) }
    }

    /** Tell a connected computer where to push (and that this phone wants alerts kept for it until it reconnects). */
    suspend fun register(l: MacLink) {
        if (!l.supports("pushRegister") || l.ops.value.isEmpty()) return
        runCatching {
            l.call("pushRegister", buildJsonObject { token?.let { put("token", it) }; put("platform", "android") })
        }.onFailure { Log.i(TAG, "pushRegister: ${it.message}") }
    }
}

/** Firebase hands pushes here, even with Triage closed. */
class TriageMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) = Push.tokenChanged(token)

    override fun onMessageReceived(message: RemoteMessage) {
        val d = message.data
        // any push from the relay: the home-screen widgets take a fresh reading too
        WidgetFeed.pushed(applicationContext)
        if (d["t"] != "alert") return
        val rid = d["rid"] ?: return
        val env = d["env"] ?: return
        val (macID, keys) = Core.relay.byID(rid) ?: return
        // only the pairing's own key opens it; anything else (a replay is fine: alerts are shown once per id) is dropped
        val body = keys.openJson("alert", env) ?: return
        val from = (body["computer"] as? JsonPrimitive)?.content
            ?: Core.links.cards.all.value.firstOrNull { it.id == macID }?.name ?: "Your computer"
        AlertCenter.start(applicationContext)
        AlertCenter.receive(body, from)
    }
}
