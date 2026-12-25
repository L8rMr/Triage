package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.crypto.Handshake
import com.alenlvovich.triage.core.crypto.LinkCrypto
import com.alenlvovich.triage.core.crypto.Cpace
import com.alenlvovich.triage.core.crypto.P256Key
import com.alenlvovich.triage.core.discovery.Found
import com.alenlvovich.triage.core.models.MacInfo
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.core.models.decodeOrNull
import com.alenlvovich.triage.core.pairing.PairQr
import com.alenlvovich.triage.core.relay.Invite
import com.alenlvovich.triage.core.relay.KnockAnswer
import com.alenlvovich.triage.core.transport.Endpoints
import com.alenlvovich.triage.core.transport.OpenOptions
import com.alenlvovich.triage.core.transport.Transport
import com.alenlvovich.triage.core.transport.TransportListener
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.io.File
import java.util.Base64
import java.util.concurrent.Executors
import kotlin.math.min

// The phone's side of Triage Remote, ported from Link.swift. Mirrors RemoteServer on the Mac and the PC:
// hello ⇄ hello → pair (6-digit code or QR) | auth (stored secret) → ChaChaPoly frames.

class LinkException(message: String) : Exception(message)

sealed interface Phase {
    data object Idle : Phase
    data class Connecting(val name: String) : Phase
    data class NeedsCode(val wrong: Boolean) : Phase
    data object Ready : Phase
    data class Failed(val why: String) : Phase
}

/** One way of reaching the computer. Tried in order until one answers. */
sealed interface Route {
    val label: String
    data class Lan(val found: Found) : Route { override val label get() = "Wi-Fi" }
    data class Address(val host: String, override val label: String) : Route
    data class Secure(val host: String, override val label: String) : Route
    /** QUIC straight to the computer's internet address: its router's UDP door, or the address STUN saw. */
    data class Quic(val host: String, val port: Int) : Route { override val label get() = "Internet (QUIC)" }
    /** Straight across the internet, both sides opening their routers; the Triage relay carries the knock. */
    data class Knock(val card: Card) : Route { override val label get() = "Internet (relay knock)" }
    /** The same, with Triage's introducer carrying the knock: no router door, no iCloud, no port forwarding. */
    data class Introduce(val card: Card) : Route { override val label get() = "Internet (introduced)" }
    /** The same over IPv6: no NAT to fool, so it works where the carrier's IPv4 NAT changes ports (Verizon, T-Mobile). */
    data class Introduce6(val card: Card) : Route { override val label get() = "Internet (IPv6, introduced)" }
    /** The same way in, going out on the phone's own network instead of a VPN tunnel. */
    data class AroundVpn(val inner: Route) : Route { override val label get() = inner.label + " · around the VPN" }
}

/** What the computer pushes without being asked. Screen frames go through [MacLink.frames] instead. */
sealed interface LinkEvent {
    data class Theme(val id: String) : LinkEvent
    data class Clipboard(val text: String) : LinkEvent
    data class Cursor(val x: Double, val y: Double) : LinkEvent
    data class Alert(val body: JsonObject, val from: String) : LinkEvent
    data class Ctx(val body: JsonObject) : LinkEvent
    data class Windows(val body: JsonObject) : LinkEvent
    data class AppGone(val id: Int) : LinkEvent
    data object DesktopEnded : LinkEvent
    /** Anything newer than this build knows about. */
    data class Other(val t: String, val body: JsonObject) : LinkEvent
}

/** Is the phone on Wi-Fi, is a VPN carrying traffic (PathWatch in Cloud.swift). */
interface NetState {
    val onWiFi: Boolean
    val vpn: Boolean
    /** The phone's own network under a VPN, for routes that go around it. */
    val physical: android.net.Network? get() = null
}

/** What a link needs from the app around it (Links implements it). */
interface LinkHost {
    val prefs: com.alenlvovich.triage.core.store.Prefs
    val secrets: com.alenlvovich.triage.core.store.Secrets
    val computers: Computers
    val cards: Cards
    val net: NetState
    val transports: com.alenlvovich.triage.core.transport.TransportFactory
    val deviceID: String
    val deviceName: String
    fun ready(l: MacLink)
    fun forgot(name: String)
    /** Forget means everything: the pairing key (by the computer's id), its card, and its place in the list. */
    fun forgetEverything(name: String, id: String?) {
        val mac = id ?: computers.mac(name) ?: cards.all.value.firstOrNull { it.name == name }?.id
        if (mac != null) { secrets.delete("pair.$mac"); cards.forgetId(mac); forgotID(mac) }
        cards.forget(name)
        computers.forget(name)
        forgot(name)
    }
    /** Forget, by the computer's id: what's kept outside the cards (the relay mailbox). */
    fun forgotID(id: String) {}
    fun proRefusal(feature: String)
    fun proChanged(l: MacLink)
    fun themeChanged(l: MacLink, id: String)
    /** The computer moved something for this phone and can put it back ("undo" in its answer). */
    fun canUndo(l: MacLink, reply: JsonObject) {}
    /** Nothing from the sample stays behind. */
    fun demoOver() {}
    fun event(l: MacLink, e: LinkEvent)
    /** A link came up with a paired computer (its macID and pairing secret): the relay and push hook in here. */
    fun paired(l: MacLink, macID: String, secret: ByteArray) {}
    /** This phone has a relay mailbox with that computer: it can knock, and fetch fresh route cards. */
    fun relayKnows(macID: String): Boolean = false
    /** The computer's newest route card from the relay (saved into [cards] too). Blocking. */
    fun freshCard(macID: String): Card? = null
    /** Ask the computer, through the relay, to open its router toward this phone. */
    suspend fun knock(macID: String, network: android.net.Network?): KnockAnswer? = null
    /** Through Triage's introducer (see [Introducer]); throws with a reason to show when it can't. */
    suspend fun introduce(token: String, fallbackPort: Int?, network: android.net.Network?): KnockAnswer =
        throw IllegalStateException("No introducer here")
    /** The same over IPv6, toward the computer's IPv6 address [to]. */
    suspend fun introduce6(token: String, to: String): KnockAnswer = throw IllegalStateException("No introducer here")
    /** A computer's invite (pair from anywhere): its sealed card, opened. Blocking. */
    fun openInvite(token: ByteArray): JsonObject? = null
}

/** Words that depend on which kind of computer you're connected to. */
data class Words(val pc: Boolean) {
    val mac get() = if (pc) "PC" else "Mac"
    val trash get() = if (pc) "Recycle Bin" else "Trash"
    val finder get() = if (pc) "File Explorer" else "Finder"
    val os get() = if (pc) "Windows" else "macOS"
    /** The computer's page about phones is called "Phone" on a PC. */
    val phonePage get() = if (pc) "Settings › Phone" else "Settings › iPhone"
}

/**
 * One live connection to one computer. The phone can hold several at once (see [Links]): the one on screen streams;
 * the others just keep their pulse coming. Every bit of connection state lives on the link's own thread.
 */
class MacLink internal constructor(private val host: LinkHost) {
    private val q = Executors.newSingleThreadExecutor { r -> Thread(r, "triage.link").apply { isDaemon = true } }.asCoroutineDispatcher()
    private val scope = CoroutineScope(SupervisorJob() + q)

    /** This link is the one on screen. */
    @Volatile var foreground = true
        internal set
    /** The computer's theme, kept so switching back to it repaints right away. */
    @Volatile var macTheme: String? = null
        private set

    private val _phase = MutableStateFlow<Phase>(Phase.Idle); val phase: StateFlow<Phase> = _phase
    private val _macName = MutableStateFlow(""); val macName: StateFlow<String> = _macName
    private val _mode = MutableStateFlow("view"); val mode: StateFlow<String> = _mode
    private val _info = MutableStateFlow<MacInfo?>(null); val info: StateFlow<MacInfo?> = _info
    private val _vitals = MutableStateFlow<Vitals?>(null); val vitals: StateFlow<Vitals?> = _vitals
    private val _reconnecting = MutableStateFlow(false); val reconnecting: StateFlow<Boolean> = _reconnecting
    /** Bumps every time a (re)connection is ready: screens that stream restart on it. */
    private val _session = MutableStateFlow(0); val session: StateFlow<Int> = _session
    /** How we're talking right now: Wi-Fi, Tailscale, Internet (router door)… */
    private val _route = MutableStateFlow(""); val route: StateFlow<String> = _route
    /** Someone clicked Allow on the computer's pairing HUD (newer computers say so, and show a QR). */
    private val _pairAllowed = MutableStateFlow(false); val pairAllowed: StateFlow<Boolean> = _pairAllowed
    /** Why a scanned pairing QR wasn't used. */
    private val _scanNote = MutableStateFlow<String?>(null); val scanNote: StateFlow<String?> = _scanNote
    /** Will this computer answer away from home? null when an older computer didn't say. */
    private val _worksAway = MutableStateFlow<Boolean?>(null); val worksAway: StateFlow<Boolean?> = _worksAway
    /** The first connection after pairing: the phone shows the away-from-home verdict once. */
    val justPaired = MutableStateFlow(false)
    /** "mac" or "windows". */
    private val _platform = MutableStateFlow(host.prefs.string("link.platform") ?: "mac"); val platform: StateFlow<String> = _platform
    /** What the computer can do (from its hello). Empty means an older Mac that didn't say: assume everything. */
    private val _ops = MutableStateFlow<Set<String>>(emptySet()); val ops: StateFlow<Set<String>> = _ops
    /** The computer is Triage Pro (licensed or in its trial), so this phone is too. */
    private val _pro = MutableStateFlow(false); val pro: StateFlow<Boolean> = _pro
    /** No key there yet: not Pro, or only trying it. */
    var needsKey = false; private set
    /** What happened on the last attempt, way by way. */
    private val _notes = MutableStateFlow<List<String>>(emptyList()); val notes: StateFlow<List<String>> = _notes
    /** What the phone is doing right now, and since when. */
    private val _step = MutableStateFlow(""); val step: StateFlow<String> = _step
    private val _startedAt = MutableStateFlow(System.currentTimeMillis()); val startedAt: StateFlow<Long> = _startedAt
    /** The computer we walk back into without asking, once paired. */
    // the computer you set to open first (switcher › long-press › Open first), else the last one on screen
    private val _remembered = MutableStateFlow(host.prefs.string("link.default") ?: host.prefs.string("link.mac")); val rememberedMac: StateFlow<String?> = _remembered

    private val _events = MutableSharedFlow<LinkEvent>(extraBufferCapacity = 64); val events: SharedFlow<LinkEvent> = _events
    /** Decrypted screen frames ("F" JPEG or "V" video), only while this link is on screen. */
    private val _frames = MutableSharedFlow<ByteArray>(extraBufferCapacity = 4); val frames: SharedFlow<ByteArray> = _frames

    val isPC get() = _platform.value == "windows"
    val canEdit get() = _mode.value == "full"
    val viaInternet get() = _route.value != "Wi-Fi" && _route.value.isNotEmpty()
    fun supports(op: String) = _ops.value.isEmpty() || op in _ops.value
    /** File rename needs a computer that tells it apart from the phone's own name. */
    val canRenameFiles get() = "renameDevice" in _ops.value

    /** Which kind of computer: the live link's word first, then what this phone remembers about the one it's reaching for. */
    val words: Words get() {
        if (_phase.value == Phase.Ready) return Words(isPC)
        return Words(host.computers.os(_macName.value)?.let { it == "windows" } ?: isPC)
    }

    /** This phone may ask it for the paid things. False: it would only say no, and each no opens the buy card, so nothing
     *  that runs by itself (what's waiting, the volume, what can be undone) asks. */
    val open get() = _demo.value || _pro.value || "license" !in _ops.value

    /** After something moved to the Trash: undone from here when the computer can, else from its Trash. */
    val putBack get() = if ("undoRun" in _ops.value && !words.pc) "You can undo it here for a day." else "You can put them back from the ${words.trash} on the ${words.mac}."

    /** The sample Mac: made-up answers, no computer. */
    private val _demo = MutableStateFlow(false); val demo: StateFlow<Boolean> = _demo
    val isDemo get() = _demo.value
    fun startDemo() {
        _demo.value = true
        _macName.value = Demo.NAME; _platform.value = "mac"; _mode.value = "full"; _route.value = "Wi-Fi"
        _ops.value = Demo.ops
        _info.value = Demo.json["info"]?.decodeOrNull<MacInfo>()?.copy(user = null); _vitals.value = Demo.vitals()
        _phase.value = Phase.Ready; _session.value += 1
        host.proChanged(this)
        scope.launch { while (_demo.value) { delay(2000); if (_demo.value) _vitals.value = Demo.vitals() } }
    }
    fun stopDemo() {
        _demo.value = false
        _phase.value = Phase.Idle; _vitals.value = null; _info.value = null; _macName.value = ""; _ops.value = emptySet(); _mode.value = "view"; _pro.value = false
        host.proChanged(this); host.demoOver()
    }

    /** Days left when the computer's full version is only its free trial. */
    private val _trialDays = MutableStateFlow<Int?>(null); val trialDays: StateFlow<Int?> = _trialDays

    fun setRemembered(name: String?) { _remembered.value = name; host.prefs.put("link.mac", name) }

    // Connection state (on q only)
    private var conn: Transport? = null
    private var target: Target? = null
    private var eph = P256Key.generate()
    private var hs: Handshake? = null
    var macID: String? = null; private set
    private var key: ByteArray? = null
    private var seq = 0
    private val pending = HashMap<Int, CompletableDeferred<JsonObject>>()
    @Volatile private var wantConnected = false
    private var attempt = 0
    private var plan = ArrayDeque<Route>()
    private var card: Card? = null
    private var gen = 0
    private var heard = false
    private var label = ""
    private var connectedOnce = false
    private var startID = 0
    private var linkUp = false
    private var pendingSecret: Pair<String, ByteArray>? = null
    /** The pairing secret this connection unlocked with. */
    private var liveSecret: ByteArray? = null
    /** This attempt goes out on the phone's own network, not the VPN tunnel (fails fast if the VPN forbids it). */
    private var aroundVPN = false
    /** Pair from anywhere: the invite code's token, while this link is pairing with it. */
    @Volatile private var invite: ByteArray? = null
    private var inviteMac: String? = null

    private data class Target(val id: String, val url: String, val lan: Found? = null, val local: Int? = null)

    /** A first connection gives up after this long and says why; a VPN doubles the ways to try. */
    /** How long this attempt gets: enough for every way in it plans to try (each gets ~5 s), never under the floor. */
    @Volatile private var budget = 0
    val giveUpSeconds: Int get() = maxOf(budget, if (host.net.vpn) GIVE_UP_SECONDS_VPN else GIVE_UP_SECONDS)

    companion object {
        /** A first connection gives up after this long and says why; a link that was up keeps retrying. */
        const val GIVE_UP_SECONDS = 16
        /** Every planned way gets its ~5 s try plus the knock's round trip, up to a minute. */
        fun budgetFor(routes: Int) = minOf(60, routes * 7 + 4)
        const val GIVE_UP_SECONDS_VPN = 28
        private fun secretKey(macID: String) = "pair.$macID"

        /**
         * From anywhere, in Link.swift's order: this Wi-Fi, the computer's own Wi-Fi addresses, then QUIC through the
         * router's door (encrypted from the first byte, so carrier middleboxes can't meddle), the TCP door, IPv6 straight
         * in, QUIC again (a just-woken computer answers the second knock), and the relay's knock when there's a mailbox.
         * With a VPN on, every internet way in is tried on the phone's own network first, then through the VPN.
         */
        fun plan(card: Card, lan: List<Found>, net: NetState, knock: Boolean = false): List<Route> {
            var p = mutableListOf<Route>()
            if (net.onWiFi) lan.firstOrNull { it.name == card.name }?.let { p += Route.Lan(it) }
            if (net.onWiFi) p += card.lan.take(2).map { Route.Address("$it:${card.port}", "Wi-Fi") }
            val h = card.publicHost
            val quic = h != null && card.publicPort != null
            if (quic) p += Route.Quic(h!!, card.publicPort!!)
            if (h != null && card.tcpPort != null) {
                p += if (card.tls) Route.Secure("$h:${card.tcpPort}", "Internet (secure door)") else Route.Address("$h:${card.tcpPort}", "Internet (router door)")
            }
            // Behind a work VPN only ordinary HTTPS tends to get out: outside port 443, if you forwarded it yourself.
            if (net.vpn && card.tls && h != null && card.tcpPort != 443) p += Route.Secure("$h:443", "Internet (secure door, HTTPS port)")
            // Triage's introducer: the computer opens its router toward us, so this works with no door at all
            if (card.rv != null && card.v6.isNotEmpty()) p += Route.Introduce6(card)
            if (card.rv != null) p += Route.Introduce(card)
            p += card.v6.take(2).map { Route.Address("[$it]:${card.port}", "Internet (IPv6)") }
            if (quic) p += Route.Quic(h!!, card.publicPort!!)
            if (knock) p += Route.Knock(card)
            if (net.vpn) {
                val home = p.filter { it is Route.Lan || (it is Route.Address && it.label == "Wi-Fi") }
                val around = p.filter { it !in home && it !is Route.Knock && it !is Route.Introduce && it !is Route.Introduce6 }.map { Route.AroundVpn(it) }
                val rest = p.filter { it !in home }
                p = (home + around + rest).toMutableList()
            }
            return p
        }
    }

    /** Settings › Connection Log (kept across launches, every computer). */
    val log: ConnLog by lazy { ConnLog.of(host.prefs) }
    private fun who(): String? = card?.name ?: target?.id ?: _macName.value
    private fun note(s: String) { _notes.value = (_notes.value + s).takeLast(8); log.add(who(), s) }
    private fun say(s: String) { _step.value = s }
    private fun emit(e: LinkEvent) { _events.tryEmit(e); host.event(this, e) }

    // MARK: Connect / disconnect

    /** A typed address: "192.168.1.20", "100.x" (Tailscale), "host:port". */
    fun connect(address: String) {
        val h = address.trim()
        if (h.isEmpty()) return
        start(listOf(Route.Address(h, if (h.startsWith("100.")) "Tailscale" else "Wi-Fi")), null)
    }

    /** A computer found on this Wi-Fi; if it also handed us a card, a dropped Wi-Fi can fall through to the internet. */
    fun connect(found: Found) {
        val c = host.cards.all.value.firstOrNull { it.name == found.name }
        start((if (host.net.onWiFi) listOf(Route.Lan(found)) else emptyList()) + (c?.let { planFor(it, emptyList()) } ?: emptyList()), c)
    }

    private fun planFor(c: Card, lan: List<Found>) = plan(c, lan, host.net, host.relayKnows(c.id)).also { p ->
        // the plan itself goes in the Connection Log: a way in that's missing (no introducer key, no router door) shows there
        if (!host.net.onWiFi) log.add(c.name, "Ways to try: " + p.joinToString(", ") { it.label.removePrefix("Internet (").removeSuffix(")") } +
            (if (c.rv == null) " · no introducer key from ${c.name} yet (connect once at home to get it)" else ""))
    }

    /**
     * From anywhere. With a relay mailbox, first the computer's newest card (what iCloud's record is to the iPhone:
     * an address that changed since the last connection, the one STUN saw), then every way in.
     */
    fun connectAnywhere(card: Card, lan: List<Found>) {
        // Not paired (forgotten, say) and not on its Wi-Fi: a computer turns unknown phones from the internet away
        // without a word, so say it here instead of trying every way in and timing out
        if (invite == null && host.secrets.get(secretKey(card.id)) == null && lan.none { it.name == card.name }) {
            wantConnected = false
            fail("This phone isn't paired with ${Computers.pretty(card.name)}. To pair, join the same Wi-Fi as it, or use Pair from anywhere (turn it on in Triage › Settings on the computer).")
            return
        }
        if (!host.relayKnows(card.id)) { start(planFor(card, lan), card); return }
        wantConnected = true
        _notes.value = emptyList(); _step.value = "Asking the relay for ${card.name}'s newest address"; _startedAt.value = System.currentTimeMillis()
        if (_phase.value != Phase.Ready) _phase.value = Phase.Connecting(card.name)
        scope.launch {
            val fresh = withTimeoutOrNull(3000) { withContext(Dispatchers.IO) { runCatching { host.freshCard(card.id) }.getOrNull() } } ?: card
            if (wantConnected) start(planFor(fresh, lan), fresh)
        }
    }

    /**
     * Pair from anywhere with the code (or QR) a computer shows while Reach from anywhere is on: read its sealed card
     * from the relay, then connect the long way round and prove the code. Answers why not, or null when it's started.
     */
    suspend fun pairAnywhere(text: String): String? {
        val token = Invite.parse(text) ?: return "That isn't a Triage pairing code."
        val o = withContext(Dispatchers.IO) { runCatching { host.openInvite(token) }.getOrNull() }
            ?: return "No computer is showing that code right now. Codes last 10 minutes: make a new one and try again."
        val id = o["id"].string() ?: return "That code didn't come with a computer."
        Invite.macID(text)?.let { if (it != id) return "That code is for another computer." }
        host.cards.save(o)
        val card = host.cards.all.value.firstOrNull { it.id == id } ?: return "That code didn't come with a way in."
        invite = token
        inviteMac = id
        start(plan(card, emptyList(), host.net, false), card)
        return null
    }

    /** Connect this link to a computer you've used: Wi-Fi first when it's here, otherwise its card. */
    fun reach(name: String, lan: List<Found>) {
        _macName.value = name
        _phase.value = Phase.Connecting(name)
        val here = lan.firstOrNull { it.name == name }
        val c = host.cards.all.value.firstOrNull { it.name == name }
        when {
            host.net.onWiFi && here != null -> connect(here)
            c != null -> connectAnywhere(c, lan)
            here != null -> connect(here)
            else -> _phase.value = Phase.Failed("$name isn't on this Wi-Fi, and it hasn't told this phone how to reach it from anywhere yet")
        }
    }

    private fun start(routes: List<Route>, card: Card?) {
        if (_demo.value) stopDemo()
        _notes.value = emptyList(); _step.value = "Starting"; _startedAt.value = System.currentTimeMillis()
        wantConnected = true
        scope.launch {
            connectedOnce = false
            startID += 1
            val round = startID
            // 16 s cut the list short: QUIC, IPv6-introduced, and introduced used it all, so the relay knock never ran
            budget = budgetFor(routes.size)
            val giveUp = giveUpSeconds
            scope.launch {
                delay(giveUp * 1000L)
                if (wantConnected && !connectedOnce && key == null && startID == round) {
                    note("Gave up after $giveUp seconds")
                    card?.doors?.let { note("Last seen at home, it reported: $it") }
                    fail("Couldn't reach ${card?.name ?: target?.id ?: "your ${words.mac}"} in $giveUp seconds")
                }
            }
            this@MacLink.card = card
            plan = ArrayDeque(routes)
            attempt = 0
            next()
        }
    }

    /** Try the next way in. */
    private fun next() {
        if (!wantConnected) return
        var r = plan.removeFirstOrNull()
        if (r == null) {
            lost("Couldn't reach ${_macName.value.ifEmpty { "your ${words.mac}" }}")
            return
        }
        aroundVPN = false
        if (r is Route.AroundVpn) {
            r = r.inner
            aroundVPN = true
            if (host.net.physical == null) { next(); return }      // nothing under the VPN to go out on
        }
        label = r.label + if (aroundVPN) " · around the VPN" else ""
        when (r) {
            is Route.Lan -> { say("Looking on this Wi-Fi"); target = Target(r.found.name, Endpoints.HostPort(r.found.host, r.found.port).url(false), r.found) }
            is Route.Address -> {
                if (r.host.isBlank()) { next(); return }
                say(if (r.label == "Wi-Fi") "Trying the computer's address ${r.host}" else "Trying ${r.label.lowercase()} at ${r.host}")
                target = Target(card?.name ?: r.host, Endpoints.url(r.host, false))
            }
            is Route.Secure -> {
                say("Trying ${r.label.lowercase()} at ${r.host}")
                target = Target(card?.name ?: r.host, Endpoints.url(r.host, true))
            }
            is Route.Quic -> {
                say("Trying a fast internet link (QUIC) to ${r.host}")
                target = Target(card?.name ?: r.host, Endpoints.HostPort(r.host, r.port).quicUrl)
            }
            is Route.Knock -> { knock(r.card); return }
            is Route.Introduce -> { introduce(r.card); return }
            is Route.Introduce6 -> { introduce6(r.card); return }
            is Route.AroundVpn -> { next(); return }        // never nested
        }
        open()
    }

    /** Through the relay: the computer opens its router toward this phone's STUN address, then QUIC from that port. */
    private fun knock(card: Card) {
        say("Asking the computer through the Triage relay to open a door")
        if (_phase.value != Phase.Ready) _phase.value = Phase.Connecting(card.name) else _reconnecting.value = true
        val g = gen
        scope.launch {
            val ans = runCatching { host.knock(card.id, null) }.getOrNull()
            if (gen != g || !wantConnected) return@launch
            if (ans == null) { fellThrough("${card.name} didn't answer. Make sure it's awake with Triage open."); return@launch }
            note("Asked ${card.name} through the relay to open its door")
            target = Target(card.name, Endpoints.HostPort(ans.host, ans.port).quicUrl, local = ans.localPort)
            open()
        }
    }

    /** Through Triage's introducer: our STUN address goes to the computer, it opens its router toward it, then QUIC. */
    private fun introduce(card: Card) {
        val token = card.rv ?: run { next(); return }
        say("Asking Triage's introducer to knock on the computer's door")
        if (_phase.value != Phase.Ready) _phase.value = Phase.Connecting(card.name) else _reconnecting.value = true
        val g = gen
        scope.launch {
            val ans = runCatching { host.introduce(token, card.publicPort, null) }
            if (gen != g || !wantConnected) return@launch
            ans.exceptionOrNull()?.let { fellThrough(it.message ?: "The introducer couldn't reach ${card.name}"); return@launch }
            val a = ans.getOrNull()!!
            note("Asked ${card.name} through Triage's introducer to open its door")
            target = Target(card.name, Endpoints.HostPort(a.host, a.port).quicUrl, local = a.localPort)
            open()
        }
    }

    /** Over IPv6: tell the computer our IPv6 address and port; it opens its router's firewall toward it; then QUIC. */
    private fun introduce6(card: Card) {
        val token = card.rv ?: run { next(); return }
        val to = card.v6.firstOrNull() ?: run { next(); return }
        say("Asking Triage's introducer to open the computer's IPv6 door")
        if (_phase.value != Phase.Ready) _phase.value = Phase.Connecting(card.name) else _reconnecting.value = true
        val g = gen
        scope.launch {
            val ans = runCatching { host.introduce6(token, to) }
            if (gen != g || !wantConnected) return@launch
            ans.exceptionOrNull()?.let { fellThrough(it.message ?: "The introducer couldn't reach ${card.name}"); return@launch }
            val a = ans.getOrNull()!!
            note("Asked ${card.name} through Triage's introducer to open its IPv6 door")
            target = Target(card.name, Endpoints.HostPort(a.host, a.port).quicUrl, local = a.localPort)
            open()
        }
    }

    /** This way in didn't work. */
    private fun fellThrough(why: String) {
        note("$label: $why")
        if (plan.isNotEmpty()) { say("$label didn't answer · trying the next way"); teardown(); next() } else lost(why)
    }

    private fun open() {
        val t = target ?: return
        teardown()
        gen += 1
        heard = false
        val g = gen
        _macName.value = t.id
        if (_phase.value != Phase.Ready) _phase.value = Phase.Connecting(t.id) else _reconnecting.value = true
        eph = P256Key.generate()
        hs = null
        key = null
        seq = 0
        linkUp = false
        // a new way in may reach another computer: the last one's id doesn't carry over until this one says hello,
        // so Forget can never delete the wrong pairing
        macID = null
        // Quick fail: a way in that hasn't said hello in a few seconds isn't the one; move on.
        val quic = t.url.startsWith("quic://")
        val wait = if (quic || label != "Wi-Fi") 5 else 3
        scope.launch {
            delay(wait * 1000L)
            if (gen != g || heard || key != null) return@launch
            if (linkUp) {
                // the link is up and hello is on its way: a slow first handshake deserves a few more seconds
                delay(6000)
                if (gen == g && !heard && key == null) fellThrough("Reached it, but no hello back in ${wait + 6} s")
            } else fellThrough("No answer in $wait s")
        }
        // around a VPN: out on the phone's own network; after a knock: from the port the computer opened its router to
        val opts = OpenOptions(network = if (aroundVPN) host.net.physical else null, localPort = t.local)
        val c = host.transports.open(t.url, object : TransportListener {
            override fun onOpen() { scope.launch { if (gen == g) opened() } }
            override fun onMessage(bytes: ByteArray) { scope.launch { if (gen == g) handle(bytes) } }
            override fun onClosed(reason: String) { scope.launch { if (gen == g) lost("The ${words.mac} hung up") } }
            override fun onFailure(why: String) { scope.launch { if (gen == g) dropped("Couldn't reach ${t.id}: $why") } }
        }, opts)
        conn = c
    }

    /** "Pixel 9 · Android 16": what the computer shows next to this phone's name. */
    private fun phoneModel(): String {
        val model = (android.os.Build.MODEL as String?)?.trim().orEmpty().ifEmpty { "Android phone" }
        val release = (android.os.Build.VERSION.RELEASE as String?)?.trim().orEmpty()
        return if (release.isEmpty()) model else "$model · Android $release"
    }

    private fun opened() {
        linkUp = true
        say("Reached the ${words.mac} · saying hello")
        sendPlain(buildJsonObject {
            put("t", "hello"); put("v", 1); put("id", host.deviceID); put("name", host.deviceName)
            put("os", "android"); put("model", phoneModel())
            put("cloud", buildJsonArray { })
            put("pub", Base64.getEncoder().encodeToString(eph.publicRaw))
            // pairing from anywhere: tells a computer with an open invite that this unknown phone is expected
            invite?.let { put("invite", Invite.id(it)) }
        })
    }

    /** A connection ended. Before the computer answered: try the next way in. After: reconnect. */
    private fun dropped(why: String) {
        if (!heard && plan.isNotEmpty()) fellThrough(why) else { if (!heard) note("$label: $why"); lost(why) }
    }

    /** Going to the background: hang up politely, come back on resume. */
    fun suspend() { scope.launch { teardown() } }

    /** Back on screen. Still connected (a quick switch): nothing to do. Hung up: dial again the way we came in,
     *  keeping the screens up with "Reconnecting" instead of starting over. */
    fun resume() {
        scope.launch {
            if (!wantConnected || conn != null) return@launch
            if (target == null && card == null) return@launch
            attempt = 0
            if (_phase.value == Phase.Ready) _reconnecting.value = true
            replan()
        }
    }

    /** Start over from the best way in: Wi-Fi came back, or the network changed under us. */
    private fun replan() {
        val c = card
        if (c != null) {
            val lan = target?.lan?.let { listOf<Route>(Route.Lan(it)) } ?: emptyList()
            plan = ArrayDeque(lan + planFor(c, emptyList()))
            next()
        } else open()
    }

    /** Wi-Fi ↔ cellular: don't wait for the old road to time out, take the best one now. */
    fun networkChanged() {
        val c = card
        if (_phase.value is Phase.Failed && !host.net.vpn && c != null && !wantConnected) {
            scope.launch { delay(1000); connectAnywhere(c, emptyList()) }
            return
        }
        scope.launch {
            if (!wantConnected || conn == null) return@launch
            if (!host.net.onWiFi && label == "Wi-Fi") { attempt = 0; replan() }
        }
    }

    /**
     * Discovery just saw our computer while we're on the long way round: hop onto Wi-Fi, but only once Wi-Fi is known
     * to answer. Discovery runs every time the app comes back, and hopping blind dropped a working connection each
     * time ("Reconnecting" on every app switch) whenever the computer's Wi-Fi door was shut, e.g. by its firewall.
     */
    private var lanRefusedAt = 0L
    fun upgrade(to: Found) {
        scope.launch {
            if (!wantConnected || label == "Wi-Fi") return@launch
            if (System.currentTimeMillis() - lanRefusedAt < 10 * 60_000L) return@launch
            val answers = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                runCatching { java.net.Socket().use { it.connect(java.net.InetSocketAddress(to.host, to.port), 1500) } }.isSuccess
            }
            if (!answers) { lanRefusedAt = System.currentTimeMillis(); note("Wi-Fi door at ${to.host}:${to.port} didn't answer · staying on the way that works"); return@launch }
            if (!wantConnected || label == "Wi-Fi") return@launch
            plan = ArrayDeque(card?.let { planFor(it, emptyList()) } ?: emptyList())
            target = Target(to.name, Endpoints.HostPort(to.host, to.port).url(false), to)
            label = "Wi-Fi"
            open()
        }
    }

    fun disconnect() {
        if (_demo.value) { stopDemo(); return }
        if (_phase.value == Phase.Ready) log.add(who(), "Disconnected")
        wantConnected = false
        invite = null; inviteMac = null
        scope.launch { teardown() }
        _phase.value = Phase.Idle; _vitals.value = null; _reconnecting.value = false
    }

    /** Forget this computer: its pairing secret, its card, the remembered name. */
    fun forget() {
        if (_demo.value) { stopDemo(); return }
        val name = _macName.value
        val id = macID
        scope.launch { host.forgetEverything(name, id) }
        setRemembered(null)
        disconnect()
    }

    private fun teardown() {
        conn?.close()
        conn = null
        key = null
        heard = false
        gen += 1
        val p = pending.values.toList()
        pending.clear()
        p.forEach { it.completeExceptionally(LinkException("Disconnected")) }
    }

    private fun lost(why: String) {
        val wasReady = key != null
        teardown()
        if (!wantConnected) return
        attempt += 1
        if (wasReady || (connectedOnce && attempt <= 6)) {
            if (wasReady) _reconnecting.value = true
            val wait = min(attempt * 1.5, 8.0)
            scope.launch {
                delay((wait * 1000).toLong())
                if (wantConnected && conn == null) replan()
            }
        } else {
            _phase.value = Phase.Failed(why); _reconnecting.value = false
        }
    }

    private fun fail(why: String, forget: Boolean = false) {
        log.add(who(), why)
        wantConnected = false
        if (forget) macID?.let { host.secrets.delete(secretKey(it)) }
        teardown()
        _phase.value = Phase.Failed(why); _reconnecting.value = false
    }

    // MARK: Wire

    private fun sendRaw(d: ByteArray) { conn?.send(d) }
    private fun sendPlain(o: JsonObject) = sendRaw(o.toString().toByteArray(Charsets.UTF_8))
    private fun sendSealed(o: JsonObject) { val k = key ?: return; sendRaw(LinkCrypto.seal(k, o.toString().toByteArray(Charsets.UTF_8))) }

    private fun unlock(secret: ByteArray) { key = hs?.sessionKey(secret); liveSecret = secret }

    private fun parse(d: ByteArray): JsonObject? = runCatching { WireJson.parseToJsonElement(d.toString(Charsets.UTF_8)) as? JsonObject }.getOrNull()

    private fun handle(data: ByteArray) {
        val k = key
        if (k != null) {
            val plain = LinkCrypto.open(k, data)
            if (plain != null) {
                sealedSeen = true
                if (plain.isNotEmpty() && plain[0] == 0x41.toByte()) { if (foreground) com.alenlvovich.triage.core.sound.SoundPlayer.take(plain); return }      // the computer's sound
                if (plain.isNotEmpty() && (plain[0] == 0x46.toByte() || plain[0] == 0x56.toByte())) { if (foreground) _frames.tryEmit(plain); return }
                parse(plain)?.let { handleSecure(it); return }
            }
            // A rejected auth (or a wrong code) comes back in plain JSON, but only before anything sealed arrived: once
            // the session is up, plain JSON is someone else talking, never the computer.
            val o = (if (sealedSeen) null else parse(data)) ?: run { lost("Garbled message"); return }
            key = null
            pendingSecret = null
            handlePlain(o)
            return
        }
        parse(data)?.let { handlePlain(it) }
    }

    private fun b64(s: String?): ByteArray? = s?.let { runCatching { Base64.getDecoder().decode(it) }.getOrNull() }

    private fun handlePlain(o: JsonObject) {
        when (o["t"].string()) {
            "hello" -> {
                val pub = b64(o["pub"].string())
                val n = b64(o["nonce"].string())
                if (pub == null || n == null || !P256Key.isValid(pub)) { fail("That doesn't look like Triage"); return }
                val h = Handshake(eph, pub, n)
                hs = h
                heard = true
                sealedSeen = false
                pake = null
                serverPake = (o["pake"]?.toString()?.toIntOrNull() ?: 0) >= 1
                say("The ${words.mac} answered · checking this phone is paired")
                macID = o["macID"].string() ?: o["name"].string()
                _macName.value = o["name"].string() ?: "Mac"
                val os = o["platform"].string() ?: "mac"
                _platform.value = os; host.prefs.put("link.platform", os)
                val id = macID
                val secret = id?.let { host.secrets.get(secretKey(it)) }
                if (o["paired"].bool() == true && id != null && secret != null) {
                    val mac = h.authMac(secret)
                    unlock(secret)
                    sendPlain(buildJsonObject { put("t", "auth"); put("mac", Base64.getEncoder().encodeToString(mac)) })
                } else if (invite != null && id != null && (inviteMac == null || inviteMac == id)) {
                    // Pair from anywhere: the invite code stands in for the 6-digit one, bound to both keys like the QR.
                    val token = invite!!
                    val s = Invite.secret(h, token)
                    pendingSecret = id to s
                    say("Pairing with the code ${_macName.value} showed")
                    sendPlain(buildJsonObject {
                        put("t", "pair"); put("invite", true); put("proof", Base64.getEncoder().encodeToString(Invite.proof(h, token))); put("name", host.deviceName)
                    })
                    unlock(s)
                } else {
                    // (The iPhone's same-iCloud pairing has no Android equivalent: a new phone pairs with the code or QR.)
                    // The key stays until a new pairing replaces it or you choose Forget: an unsigned "not paired"
                    // could come from anyone on the network.
                    // the computer still knows this phone but the phone forgot it (Forget here): ask to pair again,
                    // so it shows Allow and a code instead of waiting for a key this phone no longer has
                    if (o["paired"].bool() == true) sendPlain(buildJsonObject { put("t", "repair") })
                    _phase.value = Phase.NeedsCode(false); _reconnecting.value = false; _pairAllowed.value = false; _scanNote.value = null
                }
            }
            "pairing" -> if (o["state"].string() == "allowed") _pairAllowed.value = true
            "pake" -> pakeAnswer(o)
            "error" -> {
                if (o["retry"].bool() == true) _phase.value = Phase.NeedsCode(true)
                else fail(o["error"].string() ?: "The ${words.mac} said no")     // plain JSON: never a reason to forget the key
            }
        }
    }

    /** The person typed the code shown on the computer. As CPace: the code itself never leaves the phone. */
    fun submitCode(code: String) {
        scope.launch {
            // every way this can stop says why, on screen and in the Connection Log (a typed code used to just stall)
            val h = hs ?: run { fail("Lost the connection to ${_macName.value.ifEmpty { "the computer" }} before the code went out. Try again."); return@launch }
            macID ?: run { fail("The computer didn't say who it is. Try again."); return@launch }
            log.add(who(), "Typed the pairing code")
            if (!serverPake) {
                // an older computer only takes the old proof, which someone in the middle could crack: scan instead
                fail("Update Triage on ${_macName.value.ifEmpty { "the computer" }} to pair with a typed code, or scan its QR code.")
                return@launch
            }
            val side = runCatching { Cpace.Side(Cpace.generator(code, h.pakeSid)) }
                .getOrElse { fail("Couldn't start pairing with that code (${it.javaClass.simpleName}: ${it.message}). Try again, or scan the QR code."); return@launch }
            pake = side
            sendPlain(buildJsonObject { put("t", "pair"); put("pake", Base64.getEncoder().encodeToString(side.share)); put("name", host.deviceName) })
        }
    }

    /** The computer's share and tag: the right code makes the same tag here. Then our tag, and the sealed "ready".
     *  A wrong code: an empty tag, so the computer counts the try and says "Wrong code". */
    private fun pakeAnswer(o: JsonObject) {
        val side = pake ?: run { log.add(who(), "Pairing: an answer came for a code we didn't send"); return }
        val h = hs ?: return
        val id = macID ?: return
        val y = b64(o["y"].string()) ?: run { fail("${_macName.value} sent a pairing answer this phone can't read. Update Triage on both, or scan the QR code."); return }
        val tag = b64(o["tag"].string()) ?: run { fail("${_macName.value} sent a pairing answer this phone can't read. Update Triage on both, or scan the QR code."); return }
        pake = null
        log.add(who(), "Pairing: ${_macName.value} answered the code")
        val k = side.shared(y)
        val isk = k?.let { Cpace.isk(h.pakeSid, side.share, y, it) }
        if (isk == null || !java.security.MessageDigest.isEqual(Cpace.tag(isk, "pc"), tag)) {
            log.add(who(), if (k == null) "Pairing: ${_macName.value}'s answer wasn't a valid key" else "Pairing: the code didn't match ${_macName.value}'s")
            sendPlain(buildJsonObject { put("t", "pakeConfirm"); put("tag", "") })
            return
        }
        val secret = h.pakeSecret(isk)
        pendingSecret = id to secret
        sendPlain(buildJsonObject { put("t", "pakeConfirm"); put("tag", Base64.getEncoder().encodeToString(Cpace.tag(isk, "phone"))) })
        unlock(secret)
    }
    private var pake: Cpace.Side? = null
    private var serverPake = false
    /** Something sealed came in on this connection: from now on plain JSON is ignored. */
    private var sealedSeen = false

    /** The person scanned the QR on the computer's pairing HUD. */
    fun submitQr(qr: String) {
        scope.launch {
            val h = hs ?: return@launch
            val id = macID ?: return@launch
            when (val r = PairQr.check(qr, id, h.fingerprint)) {
                is PairQr.Result.Refused -> _scanNote.value = r.why
                is PairQr.Result.Ok -> {
                    val proof = h.qrProof(r.token)
                    val secret = h.qrSecret(r.token)
                    _scanNote.value = null
                    pendingSecret = id to secret
                    sendPlain(buildJsonObject {
                        put("t", "pair"); put("qr", true); put("proof", Base64.getEncoder().encodeToString(proof)); put("name", host.deviceName)
                    })
                    unlock(secret)
                }
            }
        }
    }

    private fun handleSecure(o: JsonObject) {
        val body = o["body"].obj() ?: JsonObject(emptyMap())
        when (val t = o["t"].string() ?: "") {
            "ready" -> {
                val fresh = pendingSecret != null
                pendingSecret?.let { (id, s) -> host.secrets.set(secretKey(id), s) }
                pendingSecret = null
                attempt = 0
                connectedOnce = true
                say("Connected over $label")
                log.add(target?.id ?: card?.name, "Connected over $label (phone on ${if (host.net.onWiFi) "Wi-Fi" else "cellular"}${if (host.net.vpn) ", VPN" else ""})")
                val ops = body["ops"].stringList()?.toSet() ?: emptySet()
                // a computer that knows licensing always says; one from before licensing has nothing to lock
                val pro = body["pro"].bool() ?: ("license" !in ops)
                val via = label
                val away = body["away"].obj()?.get("reachable").bool()
                    ?: body["reach"].obj()?.let { r -> r["away"].bool() ?: (r["publicHost"] != null) }
                val name = target?.id
                body["reach"].obj()?.let { reach ->
                    val c = if (reach["name"].string().isNullOrEmpty()) JsonObject(reach + ("name" to JsonPrimitive(name ?: ""))) else reach
                    host.cards.save(c)
                    if (card == null) card = host.cards.all.value.firstOrNull { it.id == c["id"].string() }
                }
                _route.value = via
                // the computer's own verdict, or it gave this phone an introducer token (that reaches it through any router)
                _worksAway.value = if (via != "Wi-Fi") true else (away == true || card?.rv != null).takeIf { it || away != null }
                if (fresh) justPaired.value = true
                val os = body["platform"].string() ?: "mac"
                _platform.value = os; host.prefs.put("link.platform", os)
                _ops.value = ops
                _pro.value = pro
                needsKey = !pro || body["trialDays"] != null
                _trialDays.value = body["trialDays"].int()
                if (name != null) host.computers.note(name, os, macID)
                body["theme"].string()?.let { macTheme = it; if (foreground) host.themeChanged(this, it) }
                _info.value = body.decodeOrNull<MacInfo>()
                _mode.value = body["mode"].string() ?: "view"
                _phase.value = Phase.Ready
                _reconnecting.value = false
                _session.value += 1
                if (target?.lan != null && foreground && name != null) setRemembered(name)
                if (invite != null && foreground && name != null) setRemembered(name)
                invite = null; inviteMac = null
                val sec = liveSecret
                macID?.let { id -> if (sec != null) host.paired(this, id, sec) }
                host.ready(this)
                host.proChanged(this)
                scope.launch { runCatching { call("subscribe", buildJsonObject { put("vitals", true) }) } }
            }
            "reply" -> {
                val id = o["id"].int() ?: -1
                val done = pending.remove(id) ?: return
                if (o["ok"].bool() == true) done.complete(o["data"].obj() ?: JsonObject(emptyMap()))
                else {
                    val msg = o["error"].string() ?: "Something went wrong"
                    // the computer checks Pro itself: its "Part of Triage Pro: Remote screen. …" opens the locked card here
                    featureFromRefusal(msg)?.let { host.proRefusal(it) }
                    done.completeExceptionally(LinkException(msg))
                }
            }
            "vitals" -> {
                body.decodeOrNull<Vitals>()?.let { _vitals.value = it }
                _trialDays.value = body["trialDays"].int()
                body["pro"].bool()?.let { p -> needsKey = !p || body["trialDays"] != null; if (_pro.value != p) { _pro.value = p; host.proChanged(this) } }
            }
            "theme" -> body["id"].string()?.let { macTheme = it; if (foreground) host.themeChanged(this, it); emit(LinkEvent.Theme(it)) }
            "clipboard" -> body["text"].string()?.let { emit(LinkEvent.Clipboard(it)) }
            "cursor" -> { val x = body["x"].double(); val y = body["y"].double(); if (x != null && y != null && foreground) emit(LinkEvent.Cursor(x, y)) }
            "alert" -> {
                emit(LinkEvent.Alert(body, _macName.value.ifEmpty { target?.id ?: "" }))
                // A receipt: the computer only trusts the link if the phone answers.
                body["id"].string()?.let { send("alertSeen", buildJsonObject { put("id", it) }) }
            }
            "ctx" -> if (foreground) emit(LinkEvent.Ctx(body))
            "windows" -> if (foreground) emit(LinkEvent.Windows(body))
            "appGone" -> body["id"].int()?.let { if (foreground) emit(LinkEvent.AppGone(it)) }
            "desktopEnded" -> if (foreground) emit(LinkEvent.DesktopEnded)
            "bye" -> {
                val why = body["reason"].string() ?: "The ${words.mac} closed the connection"
                fail(why, forget = why.contains("removed"))
            }
            else -> emit(LinkEvent.Other(t, body))
        }
    }

    // MARK: Requests

    /** Ask the computer something and wait for its answer (25 s at most). Throws [LinkException] with its words. */
    suspend fun call(op: String, args: JsonObject = JsonObject(emptyMap()), timeoutMs: Long = 25_000): JsonObject {
        if (_demo.value) return Demo.answer(op, args)
        val d = CompletableDeferred<JsonObject>()
        val id = withContext(q) {
            if (key == null || conn == null) throw LinkException("Not connected to your ${words.mac}")
            seq += 1
            pending[seq] = d
            sendSealed(buildJsonObject { put("id", seq); put("n", seq); put("op", op); put("args", args) })
            seq
        }
        return try {
            withTimeout(timeoutMs) { d.await() }.also { if ("undo" in it) host.canUndo(this, it) }
        } catch (e: TimeoutCancellationException) {
            withContext(q) { pending.remove(id) }
            throw LinkException("Your ${words.mac} took too long to answer")
        }
    }

    /** Fire and forget (mouse and keys): no reply, no waiting. */
    fun send(op: String, args: JsonObject = JsonObject(emptyMap())) {
        scope.launch {
            if (key == null || conn == null) return@launch
            seq += 1
            sendSealed(buildJsonObject { put("id", seq); put("n", seq); put("op", op); put("args", args) })
        }
    }

    /** Tell the connected computer this phone's new name (older computers call it `rename`). */
    suspend fun rename(name: String) {
        val n = name.trim()
        if (n.isEmpty()) return
        val a = buildJsonObject { put("name", n) }
        if ("renameDevice" in _ops.value) runCatching { call("renameDevice", a) }
        else if ("rename" in _ops.value) runCatching { call("rename", a) }
    }

    suspend fun setKeepAwake(on: Boolean) { call("keepAwake", buildJsonObject { put("on", on) }) }

    /** Computer → phone, 4 MB at a time, into [out]. */
    suspend fun download(path: String, out: File, progress: (Double) -> Unit = {}): File {
        out.parentFile?.mkdirs()
        out.outputStream().use { os ->
            var offset = 0L
            while (true) {
                val d = call("fetch", buildJsonObject { put("path", path); put("offset", offset) })
                val data = b64(d["data"].string()) ?: throw LinkException("The ${words.mac} sent something unreadable")
                os.write(data)
                offset += data.size
                val size = maxOf(d["size"].double() ?: 1.0, 1.0)
                progress(min(offset / size, 1.0))
                if (d["done"].bool() == true || data.isEmpty()) break
            }
        }
        return out
    }

    /** Phone → computer, 4 MB at a time. Returns the path it landed at (renamed if the name was taken). */
    suspend fun upload(data: ByteArray, name: String, dir: String, progress: (Double) -> Unit = {}): String =
        upload(java.io.ByteArrayInputStream(data), data.size.toLong(), name, dir, progress)

    /**
     * A file straight from its stream, a piece at a time: a 2 GB video never sits in memory whole. Away from home the
     * pieces are 1 MB (4 MB at home), and each gets time for its size at a crawling 64 kbit/s, never under 25 s.
     * `size` only drives the progress bar (null: unknown).
     */
    suspend fun upload(input: java.io.InputStream, size: Long?, name: String, dir: String, progress: (Double) -> Unit = {}): String {
        val chunk = if (viaInternet) 1 shl 20 else 4 shl 20
        var target: String? = null
        var uploadID: String? = null
        var sentBytes = 0L
        fun readPiece(): ByteArray {
            val buf = ByteArray(chunk)
            var n = 0
            while (n < chunk) { val r = input.read(buf, n, chunk - n); if (r < 0) break; n += r }
            return if (n == chunk) buf else buf.copyOf(n)
        }
        var piece = readPiece()
        do {
            val next = if (piece.size == chunk) readPiece() else ByteArray(0)     // one ahead, to know which is last
            val last = next.isEmpty()
            val args = buildJsonObject {
                put("data", Base64.getEncoder().encodeToString(piece)); put("last", last)
                when {
                    uploadID != null -> put("upload", uploadID)
                    target != null -> put("target", target)
                    else -> { put("dir", dir); put("name", name) }
                }
            }
            val d = call("upload", args, timeoutMs = maxOf(25_000L, piece.size * 4L / 32))
            target = d["target"].string()
            uploadID = d["upload"].string()
            sentBytes += piece.size
            if (size != null && size > 0) progress(minOf(1.0, sentBytes.toDouble() / size))
            piece = next
        } while (!last)
        progress(1.0)
        return target ?: dir
    }
}

/** "Part of Triage Pro: Remote screen. Unlock it on …" → "Remote screen". */
fun featureFromRefusal(m: String): String? {
    if (!m.startsWith("Part of Triage Pro")) return null
    val rest = m.removePrefix("Part of Triage Pro").dropWhile { it == ':' || it == ' ' }
    val f = rest.takeWhile { it != '.' }
    return f.ifEmpty { "Full version" }
}
