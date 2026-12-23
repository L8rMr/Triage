import Foundation
import ScreenCaptureKit
import AVFoundation
import CoreAudio

// MARK: - The Mac's sound during remote desktop
//
// Whatever the Mac is playing, taken by ScreenCaptureKit (the same permission as the screen), so it's heard on the phone
// even with the Mac's speakers off. Its own stream, apart from the picture's: changing displays or windows never
// interrupts it. Never the microphone. Windows: Remote/Sound.cs.

final class SoundShare: NSObject, SCStreamOutput, SCStreamDelegate {
    static let shared = SoundShare()
    private let q = DispatchQueue(label: "triage.sound", qos: .userInteractive)
    private let serial = SerialRunner()
    private let lock = NSLock()
    private var _owner: UUID?
    var owner: UUID? { lock.lock(); defer { lock.unlock() }; return _owner }
    private func own(_ o: UUID?) { lock.lock(); _owner = o; lock.unlock() }
    private var stream: SCStream?                // inside `serial`
    private var sender: SoundSender?             // on q
    private static let quietKey = "sound.quieted"

    /// Starts for one phone; whoever had it before loses it.
    func start(owner: UUID, send: @escaping (Data) -> Void) async throws {
        own(owner)
        try await serial.run { [self] in
            guard self.owner == owner else { return }
            await close()
            guard CGPreflightScreenCaptureAccess() else { throw RemoteError(message: "Allow Triage under Screen Recording on the Mac (System Settings › Privacy & Security), then try again.") }
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let d = content.displays.first else { throw RemoteError(message: "Couldn't find a display") }
            let c = SCStreamConfiguration()
            c.capturesAudio = true; c.sampleRate = SoundCodec.rate; c.channelCount = 2; c.excludesCurrentProcessAudio = true
            c.width = 2; c.height = 2; c.minimumFrameInterval = CMTime(value: 1, timescale: 1)      // it always has a picture: the smallest, once a second, thrown away
            let s = SCStream(filter: SCContentFilter(display: d, excludingWindows: []), configuration: c, delegate: self)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: q)
            try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: q)
            q.sync { sender = SoundSender(send) }
            try await s.startCapture()
            stream = s
            if self.owner != owner { await close() }
        }
    }

    /// Nil: whatever is running.
    func stop(owner: UUID?) {
        if let owner, owner != self.owner { return }
        own(nil)
        quiet(false)
        Task { try? await serial.run { [self] in if self.owner == nil { await close() } } }
    }

    private func close() async {
        q.sync { sender = nil }
        guard let s = stream else { return }
        stream = nil
        try? await s.stopCapture()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { Task { try? await serial.run { [self] in if self.stream === stream { self.stream = nil; own(nil); quiet(false) } } } }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let sender, let pcm = Self.samples(sb) else { return }
        sender.feed(pcm)
    }

    /// Left, right, left, right… from what macOS hands over: 32-bit floats, usually each side on its own.
    static func samples(_ sb: CMSampleBuffer) -> [Int16]? {
        guard let f = sb.formatDescription?.audioStreamBasicDescription, f.mFormatID == kAudioFormatLinearPCM, f.mFormatFlags & kAudioFormatFlagIsFloat != 0, f.mBitsPerChannel == 32 else { return nil }
        return try? sb.withAudioBufferList { list, _ in
            let n = sb.numSamples
            func side(_ i: Int) -> (UnsafePointer<Float>, Int)? {      // where it starts, and how far to the next
                let apart = list.count > 1
                guard let b = list.indices.contains(apart ? i : 0) ? list[apart ? i : 0] : nil, let m = b.mData else { return nil }
                let ch = Int(b.mNumberChannels), off = apart ? 0 : min(i, ch - 1)
                guard Int(b.mDataByteSize) >= n * ch * 4 else { return nil }
                return (UnsafePointer(m.assumingMemoryBound(to: Float.self)) + off, ch)
            }
            guard let l = side(0), let r = side(1) ?? side(0) else { return [] }
            return mix(n, l, r)
        }
    }

    static func mix(_ n: Int, _ l: (UnsafePointer<Float>, Int), _ r: (UnsafePointer<Float>, Int)) -> [Int16] {
        var o = [Int16](repeating: 0, count: n * 2)
        for i in 0..<n { o[i * 2] = whole(l.0[i * l.1]); o[i * 2 + 1] = whole(r.0[i * r.1]) }
        return o
    }
    static func whole(_ v: Float) -> Int16 { v.isFinite ? Int16(min(max(v, -1), 1) * 32767) : 0 }

    // MARK: The Mac's own speakers

    /// Off while the phone plays. Put back when it stops, and at the next start if Triage was cut off.
    @discardableResult
    func quiet(_ on: Bool) -> Bool {
        let d = UserDefaults.standard
        if on {
            if d.string(forKey: Self.quietKey) != nil { return true }
            let dev = CA.defaultOutput
            if CA.muted(dev) { return true }
            guard let uid = CA.string(dev, kAudioDevicePropertyDeviceUID) else { return false }
            CA.setMuted(dev, true)
            guard CA.muted(dev) else { return false }      // some outputs (an HDMI monitor) have no mute
            d.set(uid, forKey: Self.quietKey)
            return true
        }
        guard let uid = d.string(forKey: Self.quietKey) else { return true }
        d.removeObject(forKey: Self.quietKey)
        if let dev = CA.outputDevices().first(where: { CA.string($0.id, kAudioDevicePropertyDeviceUID) == uid }) { CA.setMuted(dev.id, false) }
        return true
    }

    static func selfCheck() -> Int32 {
        var bad = SoundCheck.run().count
        func check(_ ok: Bool, _ what: String) { print("\(ok ? "ok  " : "FAIL") sound: \(what)"); if !ok { bad += 1 } }
        // what macOS hands over, both ways it can be laid out
        for apart in [true, false] {
            let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: !apart)!
            let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 480)!; b.frameLength = 480
            for i in 0..<480 { if apart { b.floatChannelData![0][i] = 0.5; b.floatChannelData![1][i] = -0.25 } else { b.floatChannelData![0][i * 2] = 0.5; b.floatChannelData![0][i * 2 + 1] = -0.25 } }
            var sb: CMSampleBuffer?, t = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
            CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil, formatDescription: f.formatDescription, sampleCount: 480, sampleTimingEntryCount: 1, sampleTimingArray: &t, sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sb)
            guard let sb, CMSampleBufferSetDataBufferFromAudioBufferList(sb, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, bufferList: b.audioBufferList) == noErr else { check(false, "couldn't make a test buffer"); continue }
            let o = samples(sb) ?? []
            check(o.count == 960 && stride(from: 0, to: 960, by: 2).allSatisfy { o[$0] == 16383 && o[$0 + 1] == -8191 }, "macOS' own sound buffers, sides \(apart ? "apart" : "together")")
        }
        check(whole(.nan) == 0 && whole(4) == 32767 && whole(-4) == -32767, "too loud is clipped, not wrapped")
        return bad == 0 ? 0 : 1
    }
}
