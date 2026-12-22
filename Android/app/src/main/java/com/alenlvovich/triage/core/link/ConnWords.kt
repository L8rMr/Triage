package com.alenlvovich.triage.core.link

/**
 * Connection steps and log lines in plain words. The exact ones (addresses, ports, error numbers) stay in the log and in
 * what Copy copies; Technical details shows them. The same rules as ConnWords in the iPhone's Rules.swift.
 */
object ConnWords {
    /** What the phone is doing right now. */
    fun step(s: String, n: String): String = when {
        s.isEmpty() || s == "Starting" -> "Getting ready"
        s.startsWith("Connected") -> "Connected to $n"
        "answered" in s -> "$n answered. Checking this phone is allowed in"
        "saying hello" in s -> "Found $n. Introducing this phone"
        "didn't answer" in s -> "That way didn't work. Trying another"
        "iCloud" in s || "relay" in s || "introducer" in s -> "Asking $n to let this phone in"
        "QUIC" in s || s.contains("internet", ignoreCase = true) -> "Trying $n over the internet"
        "Wi-Fi" in s || "computer's address" in s -> "Looking for $n on this Wi-Fi"
        s.startsWith("Pairing") -> "Pairing with $n"
        else -> "Trying another way to reach $n"
    }

    /** One line of the Connection Log. */
    fun log(s: String): String {
        val l = s.lowercase()
        val net = l.startsWith("internet")
        if (l.startsWith("connected over internet")) return "Connected over the internet"
        if (l.startsWith("connected over")) return if ("wi-fi" in l || "local" in l) "Connected over Wi-Fi" else "Connected"
        if (l.startsWith("ways to try")) return "Looked for the computer over the internet"
        if (l.startsWith("asked ") && "door" in l) return "Asked the computer to let this phone in"
        if (net || l.startsWith("wi-fi") || l.startsWith("address")) {
            val place = if (net) "over the internet" else "on this Wi-Fi"
            if ("refused" in l || "error 61" in l) return "Turned away $place: Triage may not be open on the computer, or its router is blocking it"
            if (listOf("no answer", "timed out", "error 60", "after 4000ms", "failed to connect", "didn't answer").any { it in l }) return "No answer $place"
            if (listOf("unreachable", "no route", "error 65", "error 50", "error 51").any { it in l }) return "This phone had no way out $place"
        }
        return s
    }
}
