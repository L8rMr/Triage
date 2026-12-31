package com.alenlvovich.triage.core

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import com.alenlvovich.triage.BuildConfig
import com.alenlvovich.triage.core.discovery.Discovery
import com.alenlvovich.triage.core.discovery.NetWatch
import com.alenlvovich.triage.core.link.LinkEvent
import com.alenlvovich.triage.core.link.Links
import com.alenlvovich.triage.core.link.Repo
import com.alenlvovich.triage.core.pro.Pro
import com.alenlvovich.triage.core.push.Push
import com.alenlvovich.triage.core.relay.Relay
import com.alenlvovich.triage.core.relay.RelayClient
import com.alenlvovich.triage.core.store.KeystoreSecrets
import com.alenlvovich.triage.core.store.Prefs
import com.alenlvovich.triage.core.store.Secrets
import com.alenlvovich.triage.core.store.SharedPrefs
import com.alenlvovich.triage.core.transport.Doors
import com.alenlvovich.triage.core.transport.Stun
import com.alenlvovich.triage.ui.theme.ThemeModel
import java.time.LocalDate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The app's one set of core services. TriageApp calls [init] once; everything else reads from here. */
object Core {
    lateinit var prefs: Prefs; private set
    lateinit var secrets: Secrets; private set
    lateinit var net: NetWatch; private set
    lateinit var discovery: Discovery; private set
    lateinit var links: Links; private set
    lateinit var repo: Repo; private set
    lateinit var pro: Pro; private set
    lateinit var theme: ThemeModel; private set
    /** The Triage relay: push, route cards, knocks and invites for a phone without iCloud. */
    lateinit var relay: Relay; private set
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    /** The computer's copies on this phone: which one is the newest, and whether anything else was copied since. */
    private var clipSet = 0
    @Volatile private var clipChangedSince = false
    @Volatile private var settingClip = false

    fun init(app: Context) {
        prefs = SharedPrefs(app.getSharedPreferences("triage", Context.MODE_PRIVATE))
        secrets = KeystoreSecrets(app)
        net = NetWatch(app)
        discovery = Discovery(app)
        relay = Relay(prefs, secrets, BuildConfig.RELAY_URL.takeIf { it.isNotBlank() }?.let { RelayClient(it) })
        links = Links(prefs, secrets, net, Doors())
        val io = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        links.relayKnowsHook = { relay.knows(it) }
        links.freshCardHook = { id -> relay.freshCard(id)?.let { o -> links.cards.save(o); links.cards.all.value.firstOrNull { it.id == id } } }
        links.forgetRelayHook = { id -> relay.forget(id) }
        links.knockHook = { id, network -> withContext(Dispatchers.IO) { Stun.query(network)?.let { (me, port) -> relay.knock(id, me, port) } } }
        links.inviteHook = { relay.openInvite(it) }
        links.onPaired = { l, id, secret -> io.launch { relay.paired(id, secret); Push.register(l) } }
        Push.init(app)
        links.defaultName = listOf(Build.MANUFACTURER.replaceFirstChar { it.uppercase() }, Build.MODEL).distinct().joinToString(" ")
        repo = Repo(links)
        com.alenlvovich.triage.ui.skin.Kit.init(app.assets)
        theme = ThemeModel(prefs)
        links.onTheme = { theme.setMacTheme(it) }
        pro = Pro(prefs, secrets, links, runCatching { LocalDate.parse(BuildConfig.BUILD_DATE) }.getOrDefault(LocalDate.now()))
        GuideWalk.read = { app.assets.open("guide.json").bufferedReader().use { it.readText() } }
        com.alenlvovich.triage.core.link.Demo.read = { app.assets.open("sample.json").bufferedReader().use { it.readText() } }
        links.onUndo = { d, computer -> com.alenlvovich.triage.ui.components.UndoOffer.take(d, computer) }
        links.onDemoOver = { com.alenlvovich.triage.feature.alerts.AskCenter.forget(com.alenlvovich.triage.core.link.Demo.NAME) }
        com.alenlvovich.triage.core.files.PhoneShare.init(app)
        net.changed = { scope.launch { links.networkChanged() } }
        net.start()
        val clip = app.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        clip.addPrimaryClipChangedListener { if (settingClip) settingClip = false else clipChangedSince = true }
        scope.launch {
            links.events.collect { (_, e) ->
                // Copies that come from the computer stay on this phone (marked sensitive, so they aren't previewed) and
                // clear after two minutes, as on the iPhone. Only when "Copy from Mac automatically" is on (Settings);
                // the event itself still reaches screens (the Clipboard list refreshes on it).
                if (e is LinkEvent.Clipboard && prefs.bool("remote.clipAuto", true)) {
                    val c = ClipData.newPlainText("Triage", e.text)
                    if (Build.VERSION.SDK_INT >= 33) c.description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
                    settingClip = true; clipChangedSince = false
                    clip.setPrimaryClip(c)
                    val mine = ++clipSet
                    scope.launch {
                        kotlinx.coroutines.delay(120_000)
                        // Android 10+ won't let an app in the background read the clipboard back, so "is it still
                        // ours?" can't always be asked: then it's cleared unless something else was copied since
                        // (the change listener saw it). A copied password doesn't sit there forever.
                        val now = runCatching { clip.primaryClip?.getItemAt(0)?.text?.toString() }.getOrNull()
                        val stillOurs = if (now != null) now == e.text else clipSet == mine && !clipChangedSince
                        if (stillOurs) runCatching { clip.clearPrimaryClip() }
                    }
                }
            }
        }
    }
}
