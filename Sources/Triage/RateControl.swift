import Foundation

/// Adaptive bitrate for the screen stream. Once a second it looks at what the link did: frames dropped because too
/// many were still on the wire, and how long sends took. A backed-up link (a big download, a busy uplink) cuts the
/// bitrate 40% (not under 1 Mbps), and if it's still backed up the next second, the frame rate too (not under 15).
/// After 3 clean seconds it steps back up 15% at a time toward what the phone asked for. Same rules as the PC's
/// (Windows/Triage.Core/Remote/RateControl.cs). Pure: the caller hands in the clock.
struct RateControl {
    static let floorBitrate = 1_000_000, floorFps = 15
    static let slowSendMs = 150.0       // a send that takes longer than this means the socket's buffer is full

    let maxBitrate: Int
    let maxFps: Int
    private(set) var bitrate: Int
    private(set) var fps: Int
    /// 0…1: where the bitrate stands between the floor and what was asked for (JPEG scales its quality by this).
    var level: Double {
        maxBitrate <= Self.floorBitrate ? 1 : min(max(Double(bitrate - Self.floorBitrate) / Double(maxBitrate - Self.floorBitrate), 0), 1)
    }

    private var drops = 0
    private var slowest = 0.0
    private var windowStart: Double?
    private var cleanFor = 0.0
    private var lastCongested = false

    init(bitrate: Int, fps: Int) {
        maxBitrate = max(bitrate, 100_000)
        maxFps = max(fps, 1)
        self.bitrate = maxBitrate
        self.fps = maxFps
    }

    /// A frame left (ms = how long the send took).
    mutating func sent(_ ms: Double) { slowest = max(slowest, ms) }

    /// A frame was dropped: the link still held too many.
    mutating func dropped() { drops += 1 }

    /// Call often with the time in seconds. True when bitrate or fps changed.
    mutating func tick(_ now: Double) -> Bool {
        guard let start = windowStart else { windowStart = now; return false }
        let span = now - start
        guard span >= 1 else { return false }
        let congested = drops > 0 || slowest > Self.slowSendMs
        drops = 0; slowest = 0
        windowStart = now
        let b = bitrate, f = fps
        let minBitrate = min(Self.floorBitrate, maxBitrate), minFps = min(Self.floorFps, maxFps)
        if congested {
            cleanFor = 0
            bitrate = max(minBitrate, bitrate * 3 / 5)
            // still backed up a second after a cut (or nothing left to cut): fewer frames too
            if lastCongested || b == minBitrate { fps = max(minFps, fps * 3 / 4) }
        } else {
            cleanFor += span
            if cleanFor >= 3, bitrate < maxBitrate || fps < maxFps {
                cleanFor = 0
                bitrate = min(maxBitrate, (bitrate * 115 + 99) / 100)
                fps = min(maxFps, (fps * 115 + 99) / 100)
            }
        }
        lastCongested = congested
        return b != bitrate || f != fps
    }

    /// `Triage --rate-check` (CI): the same cases as the PC's Smoke test. Exit code = failures.
    static func selfCheck() -> Int32 {
        var failures: Int32 = 0
        func check(_ ok: Bool, _ what: String) { print("rate: \(what) \(ok ? "ok" : "FAIL")"); if !ok { failures += 1 } }
        var r = RateControl(bitrate: 6_000_000, fps: 30)
        var t = 0.0
        func second(drops: Int = 0, slowMs: Double = 5) -> Bool {
            for _ in 0..<drops { r.dropped() }
            r.sent(slowMs); t += 1
            return r.tick(t)
        }
        _ = r.tick(t)
        check(!second() && r.bitrate == 6_000_000 && r.fps == 30, "a clean link stays put")
        check(second(drops: 3) && r.bitrate == 3_600_000 && r.fps == 30, "drops cut the bitrate 40%")
        check(second(drops: 1) && r.bitrate == 2_160_000 && r.fps < 30, "still backed up: fewer frames too")
        for _ in 0..<10 { _ = second(slowMs: 400) }
        check(r.bitrate == floorBitrate && r.fps == floorFps, "floors at 1 Mbps / 15 fps (\(r.bitrate), \(r.fps))")
        check(!second() && !second() && r.bitrate == 1_000_000, "waits out 3 clean seconds")
        check(second() && r.bitrate == 1_150_000 && r.fps > 15, "then steps up 15%")
        for _ in 0..<120 { _ = second() }
        check(r.bitrate == 6_000_000 && r.fps == 30 && r.level == 1, "climbs back to what the phone asked for")
        r.dropped(); _ = r.tick(t + 0.5)
        check(r.bitrate == 6_000_000, "decides once a second, not per frame")
        var low = RateControl(bitrate: 800_000, fps: 10)
        _ = low.tick(0); low.dropped(); _ = low.tick(1); low.dropped(); _ = low.tick(2)
        check(low.bitrate == 800_000 && low.fps == 10, "a low ask is its own floor")
        return failures
    }
}
