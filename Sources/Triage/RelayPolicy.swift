import Foundation

/// When this Mac rewrites its route card in the Triage relay (Cloudflare KV, 1,000 writes a day on the free plan),
/// and how often it checks the mailbox for knocks. Foundation only, so CI checks it on Linux too.
enum RelayPolicy {
    /// How often the card is compared with the last one sent.
    static let checkEvery: TimeInterval = 1800
    /// An unchanged card is still rewritten after this long, so the relay's copy never goes stale.
    static let refreshAfter: TimeInterval = 86_400
    /// Knocks: every 3 s for 15 minutes after a phone was around, once a minute after that, and every 15 minutes
    /// once no Android phone has registered or knocked for 3 days.
    static let warmFor: TimeInterval = 900
    static let fast: TimeInterval = 3, slow: TimeInterval = 60, idle: TimeInterval = 900
    static let idleAfter: TimeInterval = 3 * 86_400

    /// The change check, from the stable parts of a card as Reach.card() builds it (router doors only, before any
    /// STUN address): id, name, os, port, sorted LAN IPv4s, the router's publicHost/publicPort, and tcp/tls.
    /// Rotating temporary IPv6 addresses ("v6"), STUN-only addresses and "doors"/"seen" still travel in the card,
    /// they just don't cause a rewrite.
    static func signature(_ c: [String: Any]) -> String {
        func s(_ k: String) -> String { c[k].map { "\($0)" } ?? "" }
        let lan = ((c["lan"] as? [String]) ?? []).filter { !$0.contains(":") }.sorted().joined(separator: ",")
        return ["id=\(s("id"))", "name=\(s("name"))", "os=\(s("os"))", "port=\(s("port"))", "lan=\(lan)",
                "ph=\(s("publicHost"))", "pp=\(s("publicPort"))", "tcp=\(s("tcp"))", "tls=\(s("tls"))"].joined(separator: "|")
    }

    /// Send the card to a mailbox only when it changed since the last one sent there, or that one is a day old.
    static func shouldSend(sig: String, last: (sig: String, at: Date)?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        return last.sig != sig || now.timeIntervalSince(last.at) >= refreshAfter
    }

    /// Seconds until the next knock check.
    static func knockDelay(now: Date, warmUntil: Date, current: TimeInterval, lastAndroid: Date?) -> TimeInterval {
        if now < warmUntil { return fast }
        guard let lastAndroid, now.timeIntervalSince(lastAndroid) < idleAfter else { return idle }
        return min(max(current * 2, fast), slow)
    }

    /// `Triage --relay-check` (and the Linux job in CI).
    static func selfCheck() -> Int32 {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: \(what)"); bad += 1 } }
        let base: [String: Any] = ["id": "mac-1", "name": "Studio", "os": "mac", "port": 52384,
                                   "lan": ["192.168.1.20", "10.0.0.5"], "v6": ["2001:db8::1a2b"],
                                   "publicHost": "203.0.113.9", "publicPort": 52385, "tcp": 52386, "tls": true,
                                   "doors": "QUIC listening · router UDP 52385 · router TCP 52386"]
        var rotated = base
        rotated["v6"] = ["2001:db8::9f9f", "2001:db8::77"]
        rotated["doors"] = "QUIC listening · router UDP 52385 · router TCP 52386"
        rotated["seen"] = 1_797_000_000.0
        check(signature(base) == signature(rotated), "a rotated IPv6 address changed the signature")
        var reordered = base
        reordered["lan"] = ["10.0.0.5", "192.168.1.20"]
        check(signature(base) == signature(reordered), "LAN order changed the signature")
        var moved = base
        moved["lan"] = ["192.168.7.20"]
        check(signature(base) != signature(moved), "a new LAN address didn't change the signature")
        var newDoor = base
        newDoor["publicPort"] = 60001
        check(signature(base) != signature(newDoor), "a new router door didn't change the signature")
        let now = Date()
        let sig = signature(base)
        check(!shouldSend(sig: sig, last: (sig, now.addingTimeInterval(-3600)), now: now), "an unchanged card was resent within a day")
        check(shouldSend(sig: sig, last: (sig, now.addingTimeInterval(-refreshAfter)), now: now), "a day-old card wasn't refreshed")
        check(shouldSend(sig: sig, last: ("other", now), now: now), "a changed card wasn't sent")
        check(shouldSend(sig: sig, last: nil, now: now), "a first card wasn't sent")
        check(knockDelay(now: now, warmUntil: now.addingTimeInterval(60), current: 60, lastAndroid: nil) == fast, "warm wasn't 3 s")
        check(knockDelay(now: now, warmUntil: now, current: 3, lastAndroid: now.addingTimeInterval(-3600)) == 6, "backoff didn't double")
        check(knockDelay(now: now, warmUntil: now, current: 60, lastAndroid: now.addingTimeInterval(-3600)) == slow, "backoff passed 60 s")
        check(knockDelay(now: now, warmUntil: now, current: 60, lastAndroid: now.addingTimeInterval(-idleAfter - 1)) == idle, "3 quiet days didn't idle")
        check(knockDelay(now: now, warmUntil: now, current: 3, lastAndroid: nil) == idle, "no Android phone didn't idle")
        print(bad == 0 ? "relay policy: ok" : "relay policy: \(bad) failed")
        return bad == 0 ? 0 : 1
    }
}
