package com.alenlvovich.triage.core.pro

import com.alenlvovich.triage.core.link.LinkException
import com.alenlvovich.triage.core.link.Computers
import com.alenlvovich.triage.core.link.Links
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.bool
import com.alenlvovich.triage.core.link.string
import com.alenlvovich.triage.core.store.Prefs
import com.alenlvovich.triage.core.store.Secrets
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.time.LocalDate
import java.time.ZoneOffset
import kotlin.math.ceil

// Triage Pro on Android. Free: vitals and the widget for one computer. Pro: the remote screen, file actions, AI alerts,
// a second computer. The phone is Pro when (a) a license key is entered here (checked offline, like the Mac and PC),
// (b) its 14-day trial is running, or (c) a computer it's connected to says "pro". No purchases in the app (Play
// policy): a key comes from the receipt email, an activation link, or a computer that already has one.

data class ProState(
    val license: LicenseInfo? = null,
    /** A key that's good but whose updates ended before this build. */
    val updatesEnded: Boolean = false,
    val trialStarted: Boolean = false,
    val trialDaysLeft: Int? = null,
    val viaComputer: String? = null,
    /** …and it's only on its own free trial: this many days. */
    val viaTrialDays: Int? = null,
    /** The computer on screen, when its own trial is over and it has no key: it says no to files, tools, and its screen,
     *  whatever this phone's trial says. So that trial isn't offered, or counted, there. */
    val refusedBy: String? = null,
    val sample: Boolean = false,
    /** triage.fyi says this key was revoked (it leaked): it stops unlocking Pro until it's restored. */
    val revoked: Boolean = false,
) {
    val licensed get() = license != null && !updatesEnded && !revoked
    val isUnlocked get() = licensed || (trialDaysLeft != null && refusedBy == null) || viaComputer != null || sample

    /** What this phone has, in one place, for Settings. */
    val plan: Plan get() = when {
        licensed -> license!!.let { if (it.lifetime || it.gift) Plan.Full(null) else Plan.Key(it.planName) }
        viaComputer != null -> viaTrialDays?.let { Plan.Trial(it, Computers.pretty(viaComputer)) } ?: Plan.Full(Computers.pretty(viaComputer))
        refusedBy != null -> Plan.Over(Computers.pretty(refusedBy))
        trialDaysLeft != null -> Plan.Trial(trialDaysLeft, null)
        else -> Plan.Free
    }
}

/** What this phone has, and how Settings says it (PlanWords in Rules.swift). */
sealed interface Plan {
    /** Through this computer, or this phone's own. */
    data class Full(val via: String?) : Plan
    /** A key with an end date, by its name. */
    data class Key(val name: String) : Plan
    data class Trial(val days: Int, val on: String?) : Plan
    /** That computer's trial has ended, and it decides. */
    data class Over(val on: String) : Plan
    data object Free : Plan

    /** Buy is only for people who don't have all of it already. */
    val sells: Boolean get() = this !is Full
    val open: Boolean get() = this is Full || this is Key || this is Trial
    val title: String get() = when (this) {
        is Full, is Key -> "Full version"
        is Trial -> "Free trial, $days day${if (days == 1) "" else "s"} left"
        is Over -> "Free trial ended"
        Free -> "Free version"
    }
    val line: String get() = when (this) {
        is Full -> via?.let { "Through $it." } ?: "Yours for life, on 3 computers and every phone."
        is Key -> name
        is Trial -> "Everything is open" + (on?.let { " on $it" } ?: "") + ". Buying it once keeps it that way."
        is Over -> "$on now shows how it's doing, for free. Files, tools, its screen, and AI questions need the full version."
        Free -> "How your computer is doing, and the widget. The rest needs the full version."
    }
}

class Pro(
    private val prefs: Prefs,
    private val secrets: Secrets,
    private val links: Links,
    /** When this build was made (BuildConfig.BUILD_DATE), for the 12-months-of-updates rule. */
    private val buildDate: LocalDate,
) {
    companion object { const val TRIAL_DAYS = 14 }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val seen = LicenseCheckIn(prefs)
    private val _state = MutableStateFlow(ProState()); val state: StateFlow<ProState> = _state
    /** A Pro feature someone just reached for while locked: the root shows the calm locked card. */
    val asking = MutableStateFlow<String?>(null)
    /** A short line to show (key took, computer unlocked, why a key didn't check out). */
    val note = MutableStateFlow<String?>(null)

    val isUnlocked get() = _state.value.isUnlocked
    val key: String? get() = secrets.get("license.key")?.toString(Charsets.UTF_8)

    init {
        links.allow = ::allow
        links.unlocked = { isUnlocked || _state.value.trialDaysLeft != null }
        links.onProRefusal = { f -> asking.value = f }
        links.onProChanged = { l -> refresh(); if (l.needsKey) carryKey(l) else borrowKey(l) }
        scope.launch { links.active.collect { refresh() } }      // another computer on screen: its own rules
        refresh()
    }

    /** A clock wound back doesn't buy more trial. */
    private fun now(): Double {
        val seen = prefs.double("license.seen") ?: 0.0
        val n = maxOf(System.currentTimeMillis() / 1000.0, seen)
        if (n - seen > 3600) prefs.put("license.seen", n.toString())
        return n
    }

    /** The earliest of the encrypted store and the prefs: clearing one doesn't reset the trial. */
    private fun trialStart(): Double? {
        val a = secrets.get("license.trial")?.toString(Charsets.UTF_8)?.toDoubleOrNull()
        val b = prefs.double("pro.trialStarted")
        return listOfNotNull(a, b).minOrNull()
    }

    fun refresh() {
        val n = now()
        val today = LocalDate.ofEpochDay((n / 86400).toLong())
        val info = key?.let { LicenseKey.decode(it) }
        val ended = info != null && !LicenseKey.covers(info, buildDate, today)
        val start = trialStart()
        val left = start?.let { s ->
            val end = s + TRIAL_DAYS * 86400.0
            if (end > n) maxOf(1, ceil((end - n) / 86400).toInt()) else null
        }
        // one that has it for good says more than one that's only trying it
        val full = links.all.value.filter { it.phase.value == Phase.Ready && it.pro.value && !it.demo.value }.minByOrNull { if (it.trialDays.value == null) 0 else 1 }
        val a = links.active.value
        val no = a.macName.value.takeIf { a.phase.value == Phase.Ready && !a.pro.value && !a.demo.value && "license" in a.ops.value }
        _state.value = ProState(info, ended, start != null, left, full?.macName?.value, full?.trialDays?.value, no, a.demo.value, info != null && seen.revoked(key))
    }

    /** About once a day, and right after a key is entered: the key's hash and a random install id, nothing else. */
    fun checkIn(force: Boolean = false) {
        val k = key ?: return
        scope.launch {
            val answered = kotlinx.coroutines.withContext(Dispatchers.IO) { seen.run(k, com.alenlvovich.triage.BuildConfig.VERSION_NAME, force) }
            if (answered) refresh()
        }
    }

    /** For buttons: true when unlocked; otherwise shows the locked card and says no. */
    fun allow(feature: String): Boolean {
        refresh()
        // another computer decides for itself: this one's ended trial doesn't keep you on it
        if (isUnlocked || (feature == "A second computer" && _state.value.trialDaysLeft != null)) return true
        asking.value = feature
        return false
    }

    /** The 14 days start when the person asks for them (like the iPhone's free trial), once per install. */
    fun startTrial() {
        if (trialStart() != null) return
        val n = now().toString()
        secrets.set("license.trial", n.toByteArray(Charsets.UTF_8))
        prefs.put("pro.trialStarted", n)
        refresh()
    }

    /** Returns an error to show, or null when the key took. */
    fun enter(text: String): String? {
        val t = text.trim()
        if (t.isEmpty()) return "Paste your key first"
        val i = LicenseKey.decode(t) ?: return "That key doesn't check out. Copy it again from your receipt email, dashes and all."
        secrets.set("license.key", t.toByteArray(Charsets.UTF_8))
        seen.reset()
        refresh()
        checkIn(force = true)
        say(if (_state.value.updatesEnded) "${i.planName}: this key's updates ended before this version" else "Full version unlocked: ${i.planName}")
        // the computers this phone is connected to get it too (one person, up to 3 computers)
        for (l in links.all.value) if (l.phase.value == Phase.Ready && l.needsKey) carryKey(l)
        return null
    }

    /** An activation link (https://triage.fyi/activate#… or triage://license?key=…). */
    fun activate(uri: String): Boolean {
        val k = LicenseKey.fromLink(uri) ?: return false
        // a link (from any web page or app) never replaces a key that works: pasting it in Settings does
        if (_state.value.licensed && key?.trim() != k.trim()) {
            say("This phone's key still works, so the link didn't replace it. To use the new key, paste it in Settings › Full version.")
            return true
        }
        val e = enter(k)
        if (e != null) say(e)
        return true
    }

    fun remove() {
        secrets.delete("license.key")
        refresh()
    }

    /** The computer checks Pro for remote requests itself, so a key entered here goes along to it. Quietly. */
    fun carryKey(link: MacLink) {
        if (key == null || !link.supports("license")) return
        scope.launch { unlock(link, quiet = true) }
    }

    /** And the other way: a computer you entered a key on hands it to this phone (Full control only), so your other
     *  computers get it without you typing it again. */
    private fun borrowKey(link: MacLink) {
        if (key != null || link.mode.value != "full" || !link.supports("license")) return
        scope.launch {
            val k = runCatching { link.call("license", buildJsonObject { put("share", true) })["key"].string() }.getOrNull() ?: return@launch
            if (key != null || LicenseKey.decode(k) == null) return@launch
            secrets.set("license.key", k.toByteArray(Charsets.UTF_8))
            seen.reset()
            refresh()
            checkIn(force = true)
            for (l in links.all.value) if (l !== link && l.phase.value == Phase.Ready && l.needsKey) carryKey(l)
        }
    }

    /** Hand the key to a computer over the link: it checks it offline, like a key typed there. */
    suspend fun unlock(link: MacLink, quiet: Boolean = false) {
        val k = key ?: return
        try {
            // auto: the computer keeps a key it has, and one removed there stays removed
            val d = link.call("license", buildJsonObject { put("key", k); if (quiet) put("auto", true) })
            if (d["pro"].bool() != false && d["trialDays"] == null) say("${link.macName.value} has the full version now")
        } catch (e: LinkException) { if (!quiet) say(e.message ?: "") }
    }

    private fun say(s: String) {
        note.value = s
        scope.launch { delay(4000); if (note.value == s) note.value = null }
    }
}

/** Today's date as the license rules count it (UTC). */
fun todayUtc(): LocalDate = LocalDate.now(ZoneOffset.UTC)
