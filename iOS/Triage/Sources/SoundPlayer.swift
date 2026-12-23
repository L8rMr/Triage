import AVFoundation

/// Plays the computer's sound while its screen is up. It mixes with whatever else the phone is playing, and the phone's
/// volume buttons work as usual. Packets and the buffer: Sources/Triage/SoundCodec.swift, shared with the Mac app.
final class SoundPlayer {
    static let shared = SoundPlayer()
    let queue = SoundQueue()
    private var engine: AVAudioEngine?       // main thread, all of it
    private var watchers: [NSObjectProtocol] = []
    private let lock = NSLock()
    private var _on = false
    /// Read from the link's queue for every packet.
    private(set) var on: Bool { get { lock.lock(); defer { lock.unlock() }; return _on } set { lock.lock(); _on = newValue; lock.unlock() } }

    func start() {
        guard !on else { return }
        on = true
        queue.clear()
        run()
        let c = NotificationCenter.default
        // headphones in or out, a call, another app taking over: pick it up again after
        watchers = [
            c.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in self?.again() },
            c.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
                if (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue { self?.again() }
            },
            c.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in self?.again() },
        ]
    }

    func stop() {
        guard on else { return }
        on = false
        watchers.forEach(NotificationCenter.default.removeObserver); watchers = []
        engine?.stop(); engine = nil
        queue.clear()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func again() {
        guard on else { return }
        engine?.stop(); engine = nil
        queue.clear()
        run()
    }

    private func run() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? s.setActive(true)
        guard let f = AVAudioFormat(standardFormatWithSampleRate: Double(SoundCodec.rate), channels: 2) else { return }
        let q = queue
        let node = AVAudioSourceNode(format: f) { _, _, n, list in
            let b = UnsafeMutableAudioBufferListPointer(list)
            guard b.count > 1, let l = b[0].mData?.assumingMemoryBound(to: Float.self), let r = b[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            q.take(Int(n)) { i, a, c in l[i] = a; r[i] = c }
            return noErr
        }
        let e = AVAudioEngine()
        e.attach(node)
        e.connect(node, to: e.mainMixerNode, format: f)
        engine = e
        do { try e.start() } catch { engine = nil }
    }

    /// One packet off the link (on the link's queue).
    func take(_ packet: Data) {
        guard on, let p = SoundCodec.open(packet) else { return }
        queue.add(p.pcm)
    }
}
