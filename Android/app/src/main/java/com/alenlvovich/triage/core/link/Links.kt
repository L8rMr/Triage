package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.discovery.Found
import com.alenlvovich.triage.core.store.Prefs
import com.alenlvovich.triage.core.store.Secrets
import com.alenlvovich.triage.core.transport.TransportFactory
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.util.UUID

/**
 * Keeps a live link to each computer you're using (up to three), so every pulse stays current and switching is instant.
 * Only the computer on screen streams its display; the others send vitals only. Call from the main thread.
 */
class Links(
    override val prefs: Prefs,
    override val secrets: Secrets,
    override val net: NetState,
    override val transports: TransportFactory,
) : LinkHost {
    companion object { const val MAX_LIVE = 3 }

    override val computers = Computers(prefs)
    override val cards = Cards(prefs)
    override val deviceID: String = prefs.string("link.deviceID") ?: UUID.randomUUID().toString().uppercase().also { prefs.put("link.deviceID", it) }
    /** Android hides nothing here, but the person names the phone once, right where it matters (the pairing screen). */
    override val deviceName: String get() = prefs.string("device.name")?.trim()?.takeIf { it.isNotEmpty() } ?: defaultName
    var defaultName = "Android phone"

    // Hooks the app wires up (Pro, theme, alerts)
    var allow: (feature: String) -> Boolean = { true }
    var unlocked: () -> Boolean = { true }
    var onProRefusal: (String) -> Unit = {}
    var onProChanged: (MacLink) -> Unit = {}
    var onTheme: (String) -> Unit = {}
    var onUndo: (kotlinx.serialization.json.JsonObject, String) -> Unit = { _, _ -> }
    /** The relay and push (Core wires them): a paired link came up; fresh cards, knocks and invites. */
    var onPaired: (MacLink, String, ByteArray) -> Unit = { _, _, _ -> }
    var relayKnowsHook: (String) -> Boolean = { false }
    var freshCardHook: (String) -> Card? = { null }
    /** Forget: the relay mailbox goes too (Core wires it), or its card and knocks bring the computer back. */
    var forgetRelayHook: (String) -> Unit = {}
    var knockHook: suspend (String, android.net.Network?) -> com.alenlvovich.triage.core.relay.KnockAnswer? = { _, _ -> null }
    var inviteHook: (ByteArray) -> kotlinx.serialization.json.JsonObject? = { null }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val watchers = HashMap<MacLink, Job>()

    private val first = MacLink(this)
    private val _all = MutableStateFlow(listOf(first)); val all: StateFlow<List<MacLink>> = _all
    private val _active = MutableStateFlow(first); val active: StateFlow<MacLink> = _active
    /** The computer on screen, right now. */
    val onScreen: MacLink get() = _active.value
    /** Bumps when any link connects, drops or changes computer, so switchers redraw (vitals don't bump it). */
    private val _version = MutableStateFlow(0); val version: StateFlow<Int> = _version
    /** Every link's pushes, with the link they came from (alerts and clipboard come from any computer). */
    private val _events = MutableSharedFlow<Pair<MacLink, LinkEvent>>(extraBufferCapacity = 64); val events: SharedFlow<Pair<MacLink, LinkEvent>> = _events

    init { watch(first) }

    private fun watch(l: MacLink) {
        watchers[l] = scope.launch { combine(l.phase, l.macName) { _, _ -> }.collect { _version.value += 1 } }
    }

    private fun drop(l: MacLink) { _all.value = _all.value.filter { it !== l }; watchers.remove(l)?.cancel() }

    /** Computers to keep connected next time (the one on screen comes back through rememberedMac). */
    private var saved: List<String>
        get() = prefs.string("link.live")?.split('\n')?.filter { it.isNotEmpty() } ?: emptyList()
        set(v) = prefs.put("link.live", v.take(MAX_LIVE).joinToString("\n"))

    /** Links that are connected, connecting or retrying: the switcher shows these. */
    val live: List<MacLink> get() = _all.value.filter { it.macName.value.isNotEmpty() && it.phase.value != Phase.Idle }

    fun link(name: String): MacLink? = _all.value.firstOrNull { it.macName.value == name && it.phase.value != Phase.Idle }

    /** Put this computer on screen. The one before stops streaming its display and keeps sending vitals. */
    fun select(l: MacLink) {
        val old = _active.value
        if (l === old) return
        if (old.phase.value == Phase.Ready) { old.send("screenStop"); old.send("clipSync", buildJsonObject { put("on", false) }) }
        old.foreground = false
        l.foreground = true
        _active.value = l
        if (l.phase.value == Phase.Ready && l.macName.value.isNotEmpty()) l.setRemembered(l.macName.value)
        l.macTheme?.let(onTheme)
        if (old.phase.value == Phase.Idle || old.macName.value.isEmpty()) drop(old)
        remember()
    }

    /** Go to a computer: instantly if it's already connected, otherwise on a new link (the others stay up). */
    fun switchTo(name: String, lan: List<Found>) {
        if (_active.value.demo.value) { if (name == Demo.NAME) return; _active.value.stopDemo() }          // from the sample to your own: the sample goes
        if (link(name) == null && _active.value.phase.value == Phase.Ready && !allow("A second computer")) return
        link(name)?.let { l ->
            select(l)
            if (l.phase.value is Phase.Failed) l.reach(name, lan)
            return
        }
        val l = fresh()
        l.setRemembered(name)
        select(l)
        l.reach(name, lan)
        trim()
    }

    /** "Pair another computer": a fresh link on the connect screen, the others stay connected. */
    fun addAnother() {
        // from the sample: your own computer takes its place
        if (_active.value.demo.value) { _active.value.stopDemo(); return }
        if (allow("A second computer")) select(fresh())
    }

    /** For answering an agent on a computer that isn't on screen: the idle link, or an extra one. */
    fun forAnswer(name: String): MacLink? {
        val a = _active.value
        return if (a.phase.value == Phase.Idle || a.macName.value.isEmpty() || a.macName.value == name) a else if (live.size < MAX_LIVE) fresh() else null
    }

    private fun fresh(): MacLink {
        _all.value.firstOrNull { it !== _active.value && it.phase.value == Phase.Idle }?.let { return it }
        val l = MacLink(this)
        l.foreground = false
        _all.value = _all.value + l
        watch(l)
        return l
    }

    /** At most MAX_LIVE links: the one used longest ago hangs up. */
    private fun trim() {
        while (live.size > MAX_LIVE) {
            val d = live.firstOrNull { it !== _active.value } ?: break
            d.disconnect(); drop(d)
        }
    }

    /** A link just connected. Two links to the same computer make no sense: keep this one. */
    override fun ready(l: MacLink) {
        scope.launch(Dispatchers.Main) {
            for (other in _all.value.filter { it !== l && it.macName.value == l.macName.value }) {
                if (other === _active.value) select(l)
                other.disconnect(); drop(other)
            }
            if (l === _active.value) l.setRemembered(l.macName.value)
            remember()
        }
    }

    /** Hang up one computer that isn't on screen. */
    fun close(l: MacLink) {
        if (l === _active.value) { l.disconnect(); return }
        l.disconnect(); drop(l); remember()
    }

    override fun forgot(name: String) { saved = saved.filter { it != name } }
    override fun forgotID(id: String) = forgetRelayHook(id)

    private fun remember() {
        val names = (listOf(_active.value) + _all.value.filter { it !== _active.value })
            .filter { it.phase.value == Phase.Ready }.map { it.macName.value }.filter { it.isNotEmpty() }
        if (names.isNotEmpty()) saved = names
    }

    /** After launch (or coming home): bring back the other computers that were connected last time. */
    fun keepUp(lan: List<Found>) {
        if (_active.value.phase.value != Phase.Ready || !unlocked()) return
        for (name in saved) {
            if (link(name) != null || name == _active.value.macName.value || live.size >= MAX_LIVE) continue
            val known = lan.any { it.name == name } || cards.all.value.any { it.name == name }
            if (!known) continue
            fresh().reach(name, lan)
        }
    }

    /** Paired before? Walk straight back in as soon as discovery sees that computer (the iPhone's Root does this). */
    fun discovered(lan: List<Found>) {
        // Already in over the internet and now home: hop onto Wi-Fi (every connected computer).
        for (l in _all.value) if (l.phase.value == Phase.Ready && l.viaInternet) lan.firstOrNull { it.name == l.macName.value }?.let { l.upgrade(it) }
        val a = _active.value
        if (a.phase.value == Phase.Ready) { keepUp(lan); return }
        val want = a.rememberedMac.value ?: return
        if (a.phase.value != Phase.Idle || !net.onWiFi || link(want) != null) return
        lan.firstOrNull { it.name == want }?.let { a.connect(it) }
    }

    /** Not on the computer's Wi-Fi? Go the long way round with the card it handed over. */
    fun fallBack(lan: List<Found>) {
        val a = _active.value
        if (a.phase.value != Phase.Idle && a.phase.value !is Phase.Failed) return
        val want = a.rememberedMac.value
        if (want != null) link(want)?.let { if (it !== a) return }
        if (net.onWiFi && want != null && lan.any { it.name == want }) return
        val all = cards.all.value
        val mine = all.firstOrNull { it.name == want } ?: all.singleOrNull() ?: return
        if (link(mine.name) == null || link(mine.name) === a) a.connectAnywhere(mine, lan)
    }

    // Everyone at once
    /** Leaving the app: MainActivity waits 2 minutes, then calls this, which keeps the connections 25 s more (about
     *  2.5 minutes in all), so checking a code in Messages doesn't drop the computer. Gone longer: hang up, and
     *  resumeAll() dials back in. */
    private var hangUp: Job? = null
    fun suspendAll() {
        hangUp?.cancel()
        hangUp = scope.launch { delay(25_000); _all.value.forEach { it.suspend() } }
    }
    /** Hang up now, not in 25 s: a background worker is about to return, and Android may freeze the app before a
     *  timer could fire, leaving half-open connections the computer keeps counting as connected. */
    fun suspendNow() {
        hangUp?.cancel(); hangUp = null
        _all.value.forEach { it.suspend() }
    }
    fun resumeAll() {
        hangUp?.cancel(); hangUp = null
        _all.value.forEach { it.resume() }
    }
    fun networkChanged() = _all.value.forEach { it.networkChanged() }
    suspend fun rename(name: String) { for (l in _all.value) if (l.phase.value == Phase.Ready) l.rename(name) }

    var onDemoOver: () -> Unit = {}
    override fun demoOver() = onDemoOver()
    override fun canUndo(l: MacLink, reply: kotlinx.serialization.json.JsonObject) = onUndo(reply, l.macName.value)
    override fun proRefusal(feature: String) = onProRefusal(feature)
    override fun proChanged(l: MacLink) = onProChanged(l)
    override fun themeChanged(l: MacLink, id: String) = onTheme(id)
    override fun event(l: MacLink, e: LinkEvent) { _events.tryEmit(l to e) }
    override fun paired(l: MacLink, macID: String, secret: ByteArray) = onPaired(l, macID, secret)
    override fun relayKnows(macID: String) = relayKnowsHook(macID)
    override fun freshCard(macID: String) = freshCardHook(macID)
    override suspend fun knock(macID: String, network: android.net.Network?) = knockHook(macID, network)
    override suspend fun introduce(token: String, fallbackPort: Int?, network: android.net.Network?): com.alenlvovich.triage.core.relay.KnockAnswer =
        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            val (me, localPort) = com.alenlvovich.triage.core.transport.Stun.query(network)
                ?: throw Introducer.Refused("Couldn't learn this network's internet address (STUN blocked)")
            val (h, p) = Introducer.knock(token, me, fallbackPort)
            com.alenlvovich.triage.core.relay.KnockAnswer(h, p, localPort)
        }
    override suspend fun introduce6(token: String, to: String): com.alenlvovich.triage.core.relay.KnockAnswer =
        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            // which of our addresses reaches theirs (picks the route, sends nothing), and a free local port to come from
            val me = java.net.DatagramSocket().use { s ->
                s.connect(java.net.InetAddress.getByName(to), Introducer.QUIC_PORT)
                (s.localAddress as? java.net.Inet6Address)?.takeIf { !it.isLinkLocalAddress && !it.isSiteLocalAddress && !it.isLoopbackAddress }
            } ?: throw Introducer.Refused("This network has no IPv6 route to the computer")
            val local = java.net.DatagramSocket(0).use { it.localPort }
            val (h, p) = Introducer.knock(token, (me.hostAddress ?: "").substringBefore('%') to local, null)
            // a newer PC answers with its IPv6 front gate (port 52386); an older one with an IPv4 address: aim at its door
            if (h.contains(':')) com.alenlvovich.triage.core.relay.KnockAnswer(h, p, local)
            else com.alenlvovich.triage.core.relay.KnockAnswer(to, Introducer.QUIC_PORT, local)
        }
    override fun openInvite(token: ByteArray) = inviteHook(token)
}
