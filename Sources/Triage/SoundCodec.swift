import Foundation

// The computer's sound on the phone, the pure half, shared by the Mac app and the iPhone app. 48,000 stereo samples a
// second, squeezed 4 to 1 (IMA ADPCM: simple, quick, no license, and the same few lines on all four platforms), in packets
// of 20 ms. Every packet carries what's needed to start from it, so a lost one is a tick, not a broken stream.
// Windows: Remote/SoundCodec.cs. Android: core/sound/SoundCodec.kt. The same test numbers are in all three.
//
// A packet: "A", 1, sequence (2 bytes), then for left and right the last value (2 bytes) and step (1), then one byte per
// moment, left in the low half. Big-endian.

enum SoundCodec {
    static let rate = 48_000, frames = 960, header = 10
    private static let steps: [Int] = [
        7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
        337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894,
        6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
    ]
    private static let moves = [-1, -1, -1, -1, 2, 4, 6, 8]

    struct Voice { var last = 0, step = 0 }

    private static func take(_ v: inout Voice, _ code: Int) {
        let step = steps[v.step]
        var d = step >> 3
        if code & 4 != 0 { d += step }
        if code & 2 != 0 { d += step >> 1 }
        if code & 1 != 0 { d += step >> 2 }
        v.last = min(max(v.last + (code & 8 != 0 ? -d : d), -32768), 32767)
        v.step = min(max(v.step + moves[code & 7], 0), 88)
    }

    private static func code(_ v: inout Voice, _ s: Int) -> Int {
        var d = s - v.last, c = 0
        let step = steps[v.step]
        if d < 0 { c = 8; d = -d }
        if d >= step { c |= 4; d -= step }
        if d >= step >> 1 { c |= 2; d -= step >> 1 }
        if d >= step >> 2 { c |= 1 }
        take(&v, c)
        return c
    }

    /// `pcm`: left, right, left, right…
    static func pack(_ pcm: [Int16], _ seq: UInt16, _ l: inout Voice, _ r: inout Voice) -> Data {
        let n = pcm.count / 2
        var o = [UInt8](repeating: 0, count: header + n)
        func two(_ i: Int, _ v: Int) { o[i] = UInt8(truncatingIfNeeded: v >> 8); o[i + 1] = UInt8(truncatingIfNeeded: v) }
        o[0] = 0x41; o[1] = 1; two(2, Int(seq))
        two(4, l.last); o[6] = UInt8(l.step); two(7, r.last); o[9] = UInt8(r.step)
        for i in 0..<n { let a = code(&l, Int(pcm[i * 2])); o[header + i] = UInt8(a | code(&r, Int(pcm[i * 2 + 1])) << 4) }
        return Data(o)
    }

    /// Nil for anything that isn't one of these packets.
    static func open(_ data: Data) -> (seq: UInt16, pcm: [Int16])? {
        let p = [UInt8](data)
        guard p.count > header, p.count <= header + 4800, p[0] == 0x41, p[1] == 1, p[6] <= 88, p[9] <= 88 else { return nil }
        func two(_ i: Int) -> Int { Int(Int16(bitPattern: UInt16(p[i]) << 8 | UInt16(p[i + 1]))) }
        var l = Voice(last: two(4), step: Int(p[6])), r = Voice(last: two(7), step: Int(p[9]))
        var o = [Int16](); o.reserveCapacity((p.count - header) * 2)
        for i in header..<p.count { take(&l, Int(p[i] & 15)); take(&r, Int(p[i] >> 4)); o.append(Int16(l.last)); o.append(Int16(r.last)) }
        return (UInt16(p[2]) << 8 | UInt16(p[3]), o)
    }
}

/// Cuts sound into packets, and stops sending once it's been quiet for a moment (so an idle computer sends nothing).
final class SoundSender {
    private let send: (Data) -> Void
    private var hold: [Int16] = [], still = SoundSender.tail + 1, seq: UInt16 = 0
    private var l = SoundCodec.Voice(), r = SoundCodec.Voice()
    /// Quiet still sent after the last sound (300 ms), so a short beep gets out of the phone's buffer.
    static let tail = 15
    init(_ send: @escaping (Data) -> Void) { self.send = send }

    func feed(_ pcm: [Int16]) {
        hold += pcm
        let size = SoundCodec.frames * 2
        var at = 0
        while hold.count - at >= size { out(Array(hold[at..<at + size])); at += size }
        if at > 0 { hold.removeFirst(at) }
    }

    private func out(_ p: [Int16]) {
        still = p.contains { $0 > 2 || $0 < -2 } ? 0 : min(still + 1, Self.tail + 1)
        guard still <= Self.tail else { return }
        send(SoundCodec.pack(p, seq, &l, &r))
        seq &+= 1
    }
}

/// What the phone plays from: a little sound kept in hand, so a late packet isn't heard. Counts are moments (left and
/// right together). Filled from the link, emptied by the speaker's own thread, so it's behind a lock.
final class SoundQueue {
    private var ring = [Int16](repeating: 0, count: 32_768 * 2)
    private var head = 0, count = 0          // in samples
    private(set) var playing = false
    private let lock = NSLock()
    var have: Int { lock.lock(); defer { lock.unlock() }; return count / 2 }
    /// Start once there's 100 ms; past 300 ms, skip ahead to 100 ms so sound never falls behind the picture.
    static let start = 4800, most = 14_400

    func add(_ pcm: [Int16]) {
        lock.lock(); defer { lock.unlock() }
        for s in pcm.suffix(ring.count / 2) {
            if count == ring.count { head = (head + 1) % ring.count; count -= 1 }
            ring[(head + count) % ring.count] = s; count += 1
        }
        if count / 2 > Self.most { let skip = count - Self.start * 2; head = (head + skip) % ring.count; count -= skip }
        if count / 2 >= Self.start { playing = true }
    }

    /// Fills left and right (-1…1) for the speaker; quiet when there's nothing.
    func take(_ n: Int, _ put: (Int, Float, Float) -> Void) {
        lock.lock(); defer { lock.unlock() }
        for i in 0..<n {
            guard playing, count >= 2 else { playing = false; put(i, 0, 0); continue }
            put(i, Float(ring[head]) / 32768, Float(ring[(head + 1) % ring.count]) / 32768)
            head = (head + 2) % ring.count; count -= 2
        }
    }
    func clear() { lock.lock(); head = 0; count = 0; playing = false; lock.unlock() }
}

/// The build's checks, run by the Mac app (--sound-check) and the iPhone's tests. The same cases as Windows' SoundTests.cs.
enum SoundCheck {
    static let packets: UInt32 = 2572533139, opened: UInt32 = 1033201173

    static func tune(_ frames: Int) -> [Int16] {
        var o = [Int16](), x: UInt32 = 12345
        for i in 0..<frames {
            x = x &* 1103515245 &+ 12345
            let saw = i * 601 % 48_000 - 24_000, sq = i / 55 % 2 == 0 ? 9000 : -9000, noise = Int(x >> 16 & 1023) - 512
            o.append(Int16(saw / 2 + noise)); o.append(Int16(sq + noise / 2))
        }
        return o
    }
    static func sum<S: Sequence>(_ b: S) -> UInt32 where S.Element == UInt8 { b.reduce(2166136261) { ($0 ^ UInt32($1)) &* 16777619 } }

    /// What failed; empty when all is well.
    static func run() -> [String] {
        var bad: [String] = []
        func check(_ ok: Bool, _ what: String) { print("\(ok ? "ok  " : "FAIL") sound: \(what)"); if !ok { bad.append(what) } }
        let t = tune(9600); var sent: [Data] = []
        var s = SoundSender { sent.append($0) }
        for i in stride(from: 0, to: t.count, by: 700) { s.feed(Array(t[i..<min(i + 700, t.count)])) }
        check(sent.count == 10 && sent.allSatisfy { $0.count == 970 }, "200 ms is ten packets of 970 bytes")
        check(sum(sent.flatMap { $0 }) == packets, "packets are the same as on every other platform: \(sum(sent.flatMap { $0 }))")
        let back = sent.flatMap { SoundCodec.open($0)?.pcm ?? [] }
        let bytes = back.flatMap { [UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
        check(sum(bytes) == opened, "and open the same: \(sum(bytes))")
        sent = []; s = SoundSender { sent.append($0) }
        s.feed([Int16](repeating: 0, count: 96_000)); check(sent.isEmpty, "an idle computer sends nothing")
        s.feed([Int16](repeating: 5000, count: 960)); s.feed([Int16](repeating: 0, count: 960 + 96_000))
        check(sent.count == 1 + SoundSender.tail, "a 10 ms click: itself, then 300 ms of quiet (\(sent.count) packets)")
        let q = SoundQueue(); var heard = false
        func ear(_ n: Int) -> [Float] { var o = [Float](repeating: 9, count: n); q.take(n) { i, l, _ in o[i] = l }; return o }
        for i in 0..<40 { if i < sent.count { q.add(SoundCodec.open(sent[i])!.pcm) }; if ear(960).contains(where: { $0 > 0.1 }) { heard = true } }
        check(heard && !q.playing, "the click is heard, then it's quiet")
        q.clear(); let part = [Int16](repeating: 1000, count: 1920)
        for _ in 0..<4 { q.add(part) }; check(ear(512).allSatisfy { $0 == 0 }, "80 ms isn't enough to start")
        q.add(part); check(ear(512).allSatisfy { $0 > 0.03 } && q.playing, "100 ms is")
        for _ in 0..<40 { q.add(part) }; check(q.have <= SoundQueue.most, "after a stall it skips ahead instead of falling behind (\(q.have / 48) ms in hand)")
        for _ in 0..<40 { _ = ear(512) }; check(!q.playing && ear(64).allSatisfy { $0 == 0 }, "runs dry quietly")
        var junkOK = true
        for i in 0..<5000 { var j = Data((0..<Int.random(in: 0..<1500)).map { _ in UInt8.random(in: 0...255) }); if i % 2 == 0, j.count > 2 { j[0] = 0x41; j[1] = 1 }; if let o = SoundCodec.open(j), o.pcm.count != (j.count - 10) * 2 { junkOK = false } }
        check(junkOK && SoundCodec.open(Data()) == nil && SoundCodec.open(Data([0x46, 1, 2])) == nil, "junk doesn't break it")
        return bad
    }
}
