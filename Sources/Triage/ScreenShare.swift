import Foundation
import Carbon
import AppKit
import ScreenCaptureKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import ApplicationServices
import VideoToolbox
import IOKit.pwr_mgt

// MARK: - Remote desktop: the screen out, the mouse and keyboard in
//
// Frames: ScreenCaptureKit only hands over a frame when something on screen changed, so an idle desktop costs
// nothing and a moving one streams at up to the phone's chosen fps. Each frame is JPEG'd and sent as a sealed
// binary message ("F" + width + height + jpeg), never JSON/base64, and a viewer never has more than two frames in
// flight: if Wi-Fi hiccups we drop stale frames instead of queueing lag.

final class ScreenShare: NSObject, SCStreamOutput, SCStreamDelegate {
    static let shared = ScreenShare()
    private let q = DispatchQueue(label: "triage.screen", qos: .userInteractive)
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private var stream: SCStream?
    private(set) var displayID: CGDirectDisplayID = CGMainDisplayID()
    private var quality: CGFloat = 0.55
    /// Hands a finished frame (already JPEG) to whoever is watching. Set on main, read on the capture queue: locked.
    var onFrame: ((Data) -> Void)? {
        get { frameLock.lock(); defer { frameLock.unlock() }; return _onFrame }
        set { frameLock.lock(); _onFrame = newValue; frameLock.unlock() }
    }
    private var _onFrame: ((Data) -> Void)?
    private let frameLock = NSLock()

    /// Start and stop run one at a time, in the order asked, and each start belongs to one connection (its owner).
    /// A late stop from an older connection is ignored instead of stopping, or blanking, the newer stream.
    private let serial = SerialRunner()
    private let ownerLock = NSLock()
    private var _owner: UUID?
    private var _gen = 0
    var owner: UUID? { ownerLock.lock(); defer { ownerLock.unlock() }; return _owner }
    private var generation: Int { ownerLock.lock(); defer { ownerLock.unlock() }; return _gen }
    private func claim(_ o: UUID?) -> Int { ownerLock.lock(); defer { ownerLock.unlock() }; _owner = o; _gen += 1; return _gen }
    private(set) var running = false
    private var encoder: VideoEncoder?
    private var lastPB: CVPixelBuffer?
    private var lastPTS = CMTime.zero
    private(set) var codecName = "jpeg"
    /// Bitrate, frame rate and JPEG quality that follow the link: down when it backs up, back up when it clears (on q).
    private var rate = RateControl(bitrate: 6_000_000, fps: 30)
    private var askedQuality: CGFloat = 0.55
    private var config: SCStreamConfiguration?
    private var rateTimer: DispatchSourceTimer?
    /// App mode: the window shown, the part of the screen captured around it (global points) and the picture's size.
    /// Read from the input queue too, so behind a lock.
    struct AppView: Equatable { let id: CGWindowID; var crop: CGRect; let out: CGSize }
    private let appLock = NSLock()
    private var _app: AppView?
    var app: AppView? { appLock.lock(); defer { appLock.unlock() }; return _app }
    private func setApp(_ a: AppView?) { appLock.lock(); _app = a; appLock.unlock() }
    /// The App mode window closed.
    var onAppGone: ((CGWindowID) -> Void)?
    private var appTimer: Timer?             // main thread

    static var displays: [[String: Any]] {
        NSScreen.screens.compactMap { s in
            guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let id = CGDirectDisplayID(n.uint32Value)
            let b = CGDisplayBounds(id)
            return ["id": Int(id), "name": s.localizedName, "w": b.width, "h": b.height, "main": CGDisplayIsMain(id) != 0]
        }
    }

    /// `app`: App mode, just this window (its frame now) in a picture of `out` pixels, the phone's own size.
    func start(owner: UUID?, display: CGDirectDisplayID?, fps: Int, maxWidth: Int, quality: CGFloat, codec: String = "jpeg", bitrate: Int = 6_000_000,
               app: (id: CGWindowID, frame: CGRect, out: CGSize)? = nil) async throws {
        let my = claim(owner)
        try await serial.run { [self] in
            guard generation == my else { throw RemoteError(message: "A newer screen request took over") }
            try await startNow(display: display, fps: fps, maxWidth: maxWidth, quality: quality, codec: codec, bitrate: bitrate, app: app)
            if generation != my { await stopAsync(); throw RemoteError(message: "A newer screen request took over") }
        }
    }

    private func startNow(display: CGDirectDisplayID?, fps: Int, maxWidth: Int, quality: CGFloat, codec: String, bitrate: Int,
                          app: (id: CGWindowID, frame: CGRect, out: CGSize)?) async throws {
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            throw RemoteError(message: "Allow Triage under Screen Recording on the Mac (System Settings › Privacy & Security), then try again.")
        }
        await stopAsync()
        var wake: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("Triage remote desktop" as CFString, kIOPMUserActiveLocal, &wake)
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let want = display ?? CGMainDisplayID()
        guard let d = content.displays.first(where: { $0.displayID == want }) ?? content.displays.first else {
            throw RemoteError(message: "Couldn't find that display")
        }
        displayID = d.displayID
        self.quality = min(max(quality, 0.2), 0.9)
        let scale = min(1, CGFloat(maxWidth) / CGFloat(d.width * 2))
        let cfg = SCStreamConfiguration()
        cfg.width = max(320, Int(CGFloat(d.width * 2) * scale))
        cfg.height = max(200, Int(CGFloat(d.height * 2) * scale))
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(min(max(fps, 5), 60)))
        cfg.showsCursor = true
        cfg.queueDepth = 4
        // video wants YUV straight from the GPU (no conversion); JPEG wants BGRA
        cfg.pixelFormat = codec == "jpeg" ? kCVPixelFormatType_32BGRA : kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        cfg.colorSpaceName = CGColorSpace.sRGB
        cfg.capturesAudio = false
        var view: AppView?
        if let app {
            // just the window, grown to the phone's shape, at the phone's resolution: it fills the phone edge to edge
            let db = CGDisplayBounds(d.displayID)
            let crop = AppFit.crop(app.frame, display: db, aspect: app.out.width / max(app.out.height, 1))
            cfg.width = Int(app.out.width); cfg.height = Int(app.out.height)
            cfg.sourceRect = crop.offsetBy(dx: -db.minX, dy: -db.minY)
            cfg.preservesAspectRatio = true
            view = AppView(id: app.id, crop: crop, out: app.out)
        }
        setApp(view)
        // Hardware video: the Mac's media engine compresses each change into a few KB, instead of a whole JPEG.
        q.sync {
            encoder = nil; lastPB = nil
            rate = RateControl(bitrate: bitrate, fps: min(max(fps, 5), 60))
            askedQuality = self.quality
            config = cfg
            if codec != "jpeg", let e = VideoEncoder(width: Int32(cfg.width), height: Int32(cfg.height), fps: min(max(fps, 5), 60),
                                                     bitrate: bitrate, preferHEVC: codec == "hevc") {
                e.output = { [weak self] d in self?.onFrame?(d) }
                encoder = e
                codecName = e.isHEVC ? "hevc" : "h264"
            } else {
                codecName = "jpeg"
            }
        }
        let filter = SCContentFilter(display: d, excludingWindows: [])
        let s = SCStream(filter: filter, configuration: cfg, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: q)
        try await s.startCapture()
        stream = s
        running = true
        if view != nil {
            DispatchQueue.main.async {
                self.appTimer?.invalidate()
                let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.trackApp() }
                RunLoop.main.add(t, forMode: .common)
                self.appTimer = t
            }
        }
        q.sync {
            let t = DispatchSource.makeTimerSource(queue: q)
            t.schedule(deadline: .now() + 1, repeating: 1)
            t.setEventHandler { [weak self] in self?.followLink() }
            t.resume()
            rateTimer = t
        }
    }

    /// App mode, 4 times a second (main): follow the window as it moves or resizes; say so when it closes.
    private func trackApp() {
        guard let a = app else { appTimer?.invalidate(); appTimer = nil; return }
        guard let w = AppWindows.find(a.id) else {
            appTimer?.invalidate(); appTimer = nil
            setApp(nil)
            onAppGone?(a.id)
            return
        }
        let db = CGDisplayBounds(displayID)
        let crop = AppFit.crop(w.bounds, display: db, aspect: a.out.width / max(a.out.height, 1))
        guard crop != a.crop else { return }
        setApp(AppView(id: a.id, crop: crop, out: a.out))
        q.async {
            guard let c = self.config, let s = self.stream else { return }
            c.sourceRect = crop.offsetBy(dx: -db.minX, dy: -db.minY)
            s.updateConfiguration(c) { _ in }
        }
    }

    /// The link's report on each frame, for the bitrate to follow.
    func frameSent(_ ms: Double) { q.async { self.rate.sent(ms) } }
    func frameDropped() { q.async { self.rate.dropped() } }

    /// Once a second (on q): step the encoder, the JPEG quality and the capture rate to what the link takes now.
    private func followLink() {
        guard rate.tick(ProcessInfo.processInfo.systemUptime) else { return }
        encoder?.setBitrate(rate.bitrate)
        quality = min(askedQuality, 0.2 + (askedQuality - 0.2) * CGFloat(rate.level))
        if let c = config, let s = stream, c.minimumFrameInterval.timescale != CMTimeScale(rate.fps) {
            c.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(rate.fps))
            s.updateConfiguration(c) { _ in }
        }
    }

    /// Stop the stream `owner` started (nil: whatever is running, for the person at the Mac). Ignored when a newer
    /// start belongs to someone else.
    func stop(owner: UUID?) {
        if let owner, owner != self.owner { return }
        let my = claim(nil)
        onFrame = nil
        Task { try? await serial.run { [self] in if generation == my { await stopAsync() } } }
        RemoteInput.releaseHeld()       // a drag the stream ended mid-way doesn't leave the button down
    }

    /// A frame went missing on the way (or the phone just joined): send a fresh full picture.
    private var lastKeyRequest = Date.distantPast

    func requestKeyframe() {
        q.async {
            guard let e = self.encoder else { return }
            e.forceKey = true
            // a busy link drops frames in bursts: one fresh picture per quarter second is plenty
            guard Date().timeIntervalSince(self.lastKeyRequest) > 0.25 else { return }
            self.lastKeyRequest = Date()
            if let pb = self.lastPB {      // the screen may be still, so re-send the last picture right away
                self.lastPTS = CMTimeAdd(self.lastPTS, CMTime(value: 1, timescale: 1000))
                e.encode(pb, pts: self.lastPTS)
            }
        }
    }

    private func stopAsync() async {
        setApp(nil)
        DispatchQueue.main.async { self.appTimer?.invalidate(); self.appTimer = nil }
        q.sync { encoder?.invalidate(); encoder = nil; lastPB = nil; rateTimer?.cancel(); rateTimer = nil; config = nil }
        guard let s = stream else { return }
        stream = nil
        running = false
        try? await s.stopCapture()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        running = false
        self.stream = nil
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let pb = sb.imageBuffer,
              let info = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = info.first?[.status] as? Int, raw == SCFrameStatus.complete.rawValue else { return }
        if let e = encoder {
            lastPB = pb
            lastPTS = sb.presentationTimeStamp
            e.encode(pb, pts: lastPTS)
            return
        }
        let img = CIImage(cvPixelBuffer: pb)
        guard let cg = ci.createCGImage(img, from: img.extent) else { return }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return }
        var header = Data([0x46])                       // "F"
        var w = UInt16(cg.width).bigEndian, h = UInt16(cg.height).bigEndian
        header.append(Data(bytes: &w, count: 2)); header.append(Data(bytes: &h, count: 2))
        onFrame?(header + (out as Data))
    }

    func screenshot() async throws -> Data {
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            throw RemoteError(message: "Allow Triage under Screen Recording on the Mac first.")
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let d = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else { throw RemoteError(message: "No display") }
        let cfg = SCStreamConfiguration()
        cfg.width = d.width * 2; cfg.height = d.height * 2; cfg.showsCursor = false
        let cg = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: d, excludingWindows: []), configuration: cfg)
        let rep = NSBitmapImageRep(cgImage: cg)
        return rep.representation(using: .png, properties: [:]) ?? Data()
    }
}

// MARK: - Hardware video encoder

/// VideoToolbox in low-latency real-time mode: no B-frames, no lookahead, every frame out as soon as it's encoded.
/// Wire format per frame: "V", codec (1 = HEVC, 0 = H.264), keyframe flag, [parameter sets on keyframes], length-prefixed NAL units.
final class VideoEncoder {
    private var session: VTCompressionSession?
    let isHEVC: Bool
    var forceKey = true
    var output: ((Data) -> Void)?

    init?(width: Int32, height: Int32, fps: Int, bitrate: Int, preferHEVC: Bool) {
        var made: VTCompressionSession?
        var hevc = false
        for codec in (preferHEVC ? [kCMVideoCodecType_HEVC, kCMVideoCodecType_H264] : [kCMVideoCodecType_H264]) {
            let spec = [kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true,
                        kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true] as CFDictionary
            var s: VTCompressionSession?
            if VTCompressionSessionCreate(allocator: nil, width: width, height: height, codecType: codec, encoderSpecification: spec,
                                          imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
                                          compressionSessionOut: &s) == noErr, let s {
                made = s; hevc = codec == kCMVideoCodecType_HEVC; break
            }
        }
        guard let s = made else { return nil }
        session = s
        isHEVC = hevc
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ProfileLevel,
                             value: hevc ? kVTProfileLevel_HEVC_Main_AutoLevel : kVTProfileLevel_H264_High_AutoLevel)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: fps as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: (fps * 5) as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: 5 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(s)
    }

    /// A new target bitrate mid-stream (the busy-link step-down), with a cap so a busy moment can't burst past it.
    func setBitrate(_ bitrate: Int) {
        guard let s = session else { return }
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_DataRateLimits, value: [bitrate * 3 / 2 / 8, 1] as CFArray)
    }

    func invalidate() {
        if let s = session { VTCompressionSessionInvalidate(s) }
        session = nil
    }

    func encode(_ pb: CVPixelBuffer, pts: CMTime) {
        guard let s = session else { return }
        let props: CFDictionary? = forceKey ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        forceKey = false
        VTCompressionSessionEncodeFrame(s, imageBuffer: pb, presentationTimeStamp: pts, duration: .invalid,
                                        frameProperties: props, infoFlagsOut: nil) { [weak self] status, _, sb in
            guard status == noErr, let sb, let self else { return }
            self.package(sb)
        }
    }

    private func package(_ sb: CMSampleBuffer) {
        let att = (CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[CFString: Any]])?.first
        let key = !((att?[kCMSampleAttachmentKey_NotSync] as? Bool) ?? false)
        var out = Data([0x56, isHEVC ? 1 : 0, key ? 1 : 0])
        if key, let fmt = CMSampleBufferGetFormatDescription(sb) {
            var count = 0
            if isHEVC {
                CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(fmt, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
                                                                   parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)
            } else {
                CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
                                                                   parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)
            }
            out.append(UInt8(count))
            for i in 0..<count {
                var ptr: UnsafePointer<UInt8>?
                var size = 0
                if isHEVC {
                    CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(fmt, parameterSetIndex: i, parameterSetPointerOut: &ptr, parameterSetSizeOut: &size,
                                                                       parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
                } else {
                    CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt, parameterSetIndex: i, parameterSetPointerOut: &ptr, parameterSetSizeOut: &size,
                                                                       parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
                }
                guard let ptr else { continue }
                out.append(UInt8(size >> 8)); out.append(UInt8(size & 0xFF))
                out.append(ptr, count: size)
            }
        }
        guard let bb = CMSampleBufferGetDataBuffer(sb) else { return }
        let len = CMBlockBufferGetDataLength(bb)
        var body = Data(count: len)
        body.withUnsafeMutableBytes { raw in
            _ = CMBlockBufferCopyDataBytes(bb, atOffset: 0, dataLength: len, destination: raw.baseAddress!)
        }
        output?(out + body)
    }
}

// MARK: - Mouse and keyboard from the phone

enum RemoteInput {
    private static let q = DispatchQueue(label: "triage.input", qos: .userInteractive)
    private static var leftDown = false
    private static var rightDown = false
    private static var lastClick = Date.distantPast
    private static var clickCount: Int64 = 1

    static var trusted: Bool { AXIsProcessTrusted() }

    static func askForAccess() {
        let opt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opt)
    }

    static func handle(_ events: [[String: Any]]) {
        q.async { events.forEach(one) }
    }

    /// The phone went away (or the stream stopped) mid-drag: let go of any button it was holding.
    static func releaseHeld() {
        q.async {
            if leftDown { leftDown = false; post(.leftMouseUp, at: cursor, button: .left) }
            if rightDown { rightDown = false; post(.rightMouseUp, at: cursor, button: .right) }
        }
    }

    private static var display: CGRect { CGDisplayBounds(ScreenShare.shared.displayID) }

    private static var cursor: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    private static func clamp(_ p: CGPoint) -> CGPoint {
        // keep the pointer on the screen the phone is showing, so it never wanders off where you can't see it
        let d = display
        return CGPoint(x: min(max(p.x, d.minX), d.maxX - 1), y: min(max(p.y, d.minY), d.maxY - 1))
    }

    /// Bring the pointer onto the screen being shown (middle of it) if it's on another one.
    static func bringPointerHome() {
        q.async {
            let d = display
            guard !d.contains(cursor) else { return }
            CGWarpMouseCursorPosition(CGPoint(x: d.midX, y: d.midY))
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    private static func flags(_ e: [String: Any]) -> CGEventFlags {
        var f: CGEventFlags = []
        for m in (e["mods"] as? [String]) ?? [] {
            switch m {
            case "cmd": f.insert(.maskCommand)
            case "opt": f.insert(.maskAlternate)
            case "ctrl": f.insert(.maskControl)
            case "shift": f.insert(.maskShift)
            case "fn": f.insert(.maskSecondaryFn)
            default: break
            }
        }
        return f
    }

    private static func post(_ type: CGEventType, at p: CGPoint, button: CGMouseButton = .left, clicks: Int64 = 1, flags f: CGEventFlags = []) {
        guard let ev = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return }
        ev.setIntegerValueField(.mouseEventClickState, value: clicks)
        if !f.isEmpty { ev.flags = f }
        ev.post(tap: .cghidEventTap)
    }

    private static func moveTo(_ p: CGPoint) {
        let p = clamp(p)
        post(leftDown ? .leftMouseDragged : rightDown ? .rightMouseDragged : .mouseMoved, at: p, button: rightDown ? .right : .left)
    }

    private static func one(_ e: [String: Any]) {
        let k = e["k"] as? String ?? ""
        switch k {
        case "move":       // absolute, 0…1 across the shown display (App mode: across the window)
            let x = e["x"] as? Double ?? 0, y = e["y"] as? Double ?? 0
            if let a = ScreenShare.shared.app { moveTo(AppFit.map(CGPoint(x: x, y: y), crop: a.crop, out: a.out)); return }
            let d = display
            moveTo(CGPoint(x: d.minX + d.width * x, y: d.minY + d.height * y))
        case "moveBy":     // relative, in points (trackpad)
            let c = cursor
            moveTo(CGPoint(x: c.x + (e["dx"] as? Double ?? 0), y: c.y + (e["dy"] as? Double ?? 0)))
        case "down", "up":
            let right = (e["b"] as? String) == "right"
            if k == "down" {
                let now = Date()
                clickCount = now.timeIntervalSince(lastClick) < NSEvent.doubleClickInterval ? min(clickCount + 1, 3) : 1
                lastClick = now
                if right { rightDown = true } else { leftDown = true }
            } else {
                if right { rightDown = false } else { leftDown = false }
            }
            let type: CGEventType = right ? (k == "down" ? .rightMouseDown : .rightMouseUp) : (k == "down" ? .leftMouseDown : .leftMouseUp)
            post(type, at: cursor, button: right ? .right : .left, clicks: right ? 1 : clickCount, flags: flags(e))
        case "click":
            let right = (e["b"] as? String) == "right"
            one(["k": "down", "b": right ? "right" : "left", "mods": e["mods"] ?? []])
            one(["k": "up", "b": right ? "right" : "left", "mods": e["mods"] ?? []])
        case "scroll":
            scroll(e)
        case "key":
            guard let name = e["key"] as? String, let code = keyCodes[name.lowercased()] else { return }
            let f = flags(e)
            for down in [true, false] {
                guard let ev = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { continue }
                ev.flags = f
                ev.post(tap: .cghidEventTap)
            }
        case "media":      // the Mac's F-row specials, like pressing them on a MacBook
            media(e["key"] as? String ?? "")
        case "text":
            for ch in (e["s"] as? String) ?? "" {
                if ch == "\n" { one(["k": "key", "key": "return"]); continue }
                // Real key presses first: the lock screen's password field (and any secure field) ignores
                // Unicode text and only sees the key, which would turn every letter into "a".
                if let (code, f) = KeyLayout.stroke(for: ch) {
                    for down in [true, false] {
                        guard let ev = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { continue }
                        ev.flags = f
                        ev.post(tap: .cghidEventTap)
                    }
                    continue
                }
                let u = Array(String(ch).utf16)
                for down in [true, false] {
                    guard let ev = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { continue }
                    ev.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
                    ev.post(tap: .cghidEventTap)
                }
            }
        default: break
        }
    }

    /// NX_KEYTYPE_* system keys (volume, brightness, playback) go out as "system defined" events, the way a real keyboard sends them.
    private static var scrollRest = (x: 0.0, y: 0.0)     // fractions of a pixel not posted yet

    /// A phone scroll as a trackpad scroll: pixel deltas with nothing lost to rounding, and (from newer phones)
    /// the gesture and momentum phases, so browsers scroll smoothly, glide and rubber-band like on a MacBook.
    private static func scroll(_ e: [String: Any]) {
        let ph = e["ph"] as? String, mph = e["mph"] as? String
        if ph == "began" || mph == "begin" { scrollRest = (0, 0) }
        let (iy, ry) = ScrollCarry.split(scrollRest.y + (e["dy"] as? Double ?? 0))
        let (ix, rx) = ScrollCarry.split(scrollRest.x + (e["dx"] as? Double ?? 0))
        scrollRest = (rx, ry)
        guard let ev = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: iy, wheel2: ix, wheel3: 0) else { return }
        if ph != nil || mph != nil {
            ev.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            ev.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(iy))
            ev.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(ix))
            ev.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(iy))
            ev.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Double(ix))
            ev.setIntegerValueField(.scrollWheelEventScrollPhase, value: mph == nil ? ScrollCarry.phase(ph) : 0)
            ev.setIntegerValueField(.scrollWheelEventMomentumPhase, value: ScrollCarry.momentum(mph))
        }
        ev.post(tap: .cghidEventTap)
    }

    private static func systemKey(_ code: Int32) {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((code << 16) | ((down ? 0xa : 0xb) << 8))
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                               context: nil, subtype: 8, data1: data1, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private static func rawKey(_ code: CGKeyCode) {
        for down in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)?.post(tap: .cghidEventTap) }
    }

    private static func media(_ key: String) {
        switch key {
        case "f1": systemKey(3)              // brightness down
        case "f2": systemKey(2)              // brightness up
        case "f3": DispatchQueue.main.async { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app")) }
        case "f4": one(["k": "key", "key": "space", "mods": ["cmd"]])      // Spotlight
        case "f5": rawKey(176)               // Dictation key
        case "f6": rawKey(178)               // Do Not Disturb key
        case "f7": systemKey(18)             // previous track
        case "f8": systemKey(16)             // play / pause
        case "f9": systemKey(17)             // next track
        case "f10": systemKey(7)             // mute
        case "f11": systemKey(1)             // volume down
        case "f12": systemKey(0)             // volume up
        default: break
        }
    }

    /// US keyboard layout virtual key codes.
    static let keyCodes: [String: CGKeyCode] = {
        var m: [String: CGKeyCode] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14,
            "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27,
            "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39,
            "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
            "delete": 51, "escape": 53, "esc": 53, "volumeup": 72, "volumedown": 73, "mute": 74,
            "home": 115, "pageup": 116, "forwarddelete": 117, "end": 119, "pagedown": 121,
            "left": 123, "right": 124, "down": 125, "up": 126,
        ]
        let f: [CGKeyCode] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        for (i, c) in f.enumerated() { m["f\(i + 1)"] = c }
        return m
    }()
}

// MARK: - Ops

extension RemoteAPI {
    static let desktopOps: Set<String> = ["screenStart", "screenStop", "keyframe", "displays", "screenshot", "runningApps", "activate",
                                          "launchables", "launch", "clipSync", "pasteOnMac", "appWindows", "screenSound"]

    static func desktop(_ op: String, _ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) -> Bool {
        guard desktopOps.contains(op) else { return false }
        guard RemoteServer.shared.access(for: s.deviceID) == .full else {
            done(.failure(RemoteError(message: RemoteServer.shared.mode == .full
                ? "This phone is set to View only. Change it in Triage › Settings › iPhone on the Mac, under Paired phones."
                : "Remote desktop needs Full control. Turn it on in Triage › Settings › iPhone on the Mac.")))
            return true
        }
        switch op {
        case "displays": done(.success(["displays": ScreenShare.displays, "current": Int(ScreenShare.shared.displayID)]))
        case "screenStart":
            if let other = RemoteServer.shared.screenBusy(for: s) {
                done(.failure(RemoteError(message: "Another phone (\(other)) is using the screen. Stop it there, or in Triage › Settings on the Mac.")))
                return true
            }
            if !RemoteInput.trusted { RemoteInput.askForAccess() }
            var id = (a["display"] as? Int).flatMap { CGDirectDisplayID(exactly: $0) }     // a phone number never crashes the Mac
            // App mode: one window, brought forward (and fitted to the phone), streamed at the phone's size
            var app: (id: CGWindowID, frame: CGRect, out: CGSize)?
            var fitted = false
            if let wid = (a["app"] as? Int).map({ CGWindowID(truncatingIfNeeded: $0) }) {
                let view = CGSize(width: a["viewW"] as? Double ?? 390, height: a["viewH"] as? Double ?? 844)
                guard let f = AppFocus.shared.focus(wid, view: view, fit: a["fit"] as? Bool ?? true) else {
                    done(.failure(RemoteError(message: "That window closed"))); return true
                }
                fitted = f.fitted
                id = AppFocus.display(for: f.frame) ?? id
                app = (wid, f.frame, AppFit.output(view: view, scale: CGFloat(min(max(a["viewScale"] as? Double ?? 3, 1), 4)), maxLong: min(max(a["maxWidth"] as? Int ?? 1600, 320), 7680)))
            } else {
                AppFocus.shared.restore()
            }
            let shown = id, app0 = app, fitted0 = fitted       // the Task gets constants
            Task {
                let id = shown, app = app0, fitted = fitted0
                do {
                    try await ScreenShare.shared.start(owner: s.id, display: id, fps: min(max(a["fps"] as? Int ?? 30, 1), 60), maxWidth: min(max(a["maxWidth"] as? Int ?? 1600, 320), 7680),
                                                       quality: CGFloat(a["quality"] as? Double ?? 0.55),
                                                       codec: a["codec"] as? String ?? "jpeg", bitrate: min(max(a["bitrate"] as? Int ?? 6_000_000, 250_000), 50_000_000),
                                                       app: app)
                    RemoteServer.shared.startWatching(s)
                    if app == nil { RemoteInput.bringPointerHome() }
                    let b = CGDisplayBounds(ScreenShare.shared.displayID)
                    var reply: [String: Any] = ["display": Int(ScreenShare.shared.displayID), "w": b.width, "h": b.height,
                                                "codec": ScreenShare.shared.codecName, "input": RemoteInput.trusted, "sound": true]
                    if let app { reply["app"] = Int(app.id); reply["fitted"] = fitted }
                    done(.success(reply))
                } catch {
                    done(.failure((error as? RemoteError) ?? RemoteError(message: error.localizedDescription)))
                }
            }
        case "appWindows":     // App mode's switcher; "watch" pushes "windows" when one opens or closes
            s.appWatch = (a["watch"] as? Bool) ?? false
            let wins = AppWindows.list()
            RemoteServer.shared.appWatchChanged(AppWindows.signature(wins))
            done(.success(AppWindows.wire(wins)))
        case "screenSound":      // the Mac's sound, for the phone that has the screen; "quiet" turns the Mac's own speakers off meanwhile
            guard a["on"] as? Bool == true else { SoundShare.shared.stop(owner: s.id); done(.success(["on": false])); break }
            guard RemoteServer.shared.isWatching(s) else { done(.failure(RemoteError(message: "Start the remote screen first"))); break }
            let quiet = a["quiet"] as? Bool == true
            Task {
                do {
                    if SoundShare.shared.owner != s.id { try await SoundShare.shared.start(owner: s.id) { RemoteServer.shared.sendSound($0, to: s.id) } }
                    let still = await MainActor.run { RemoteServer.shared.isWatching(s) }
                    guard still else { SoundShare.shared.stop(owner: s.id); throw RemoteError(message: "The screen closed") }
                    let hushed = SoundShare.shared.quiet(quiet)
                    done(.success(["on": true, "quiet": quiet && hushed, "why": ""]))
                } catch {
                    SoundShare.shared.stop(owner: s.id)
                    done(.success(["on": false, "quiet": false, "why": error.localizedDescription]))
                }
            }
        case "keyframe":
            ScreenShare.shared.requestKeyframe()
            done(.success([:]))
        case "screenStop":
            RemoteServer.shared.stopWatching(s)
            done(.success([:]))
        case "screenshot":
            Task {
                do { done(.success(["png": try await ScreenShare.shared.screenshot().base64EncodedString()])) }
                catch { done(.failure((error as? RemoteError) ?? RemoteError(message: error.localizedDescription))) }
            }
        case "runningApps":
            let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.map {
                ["name": $0.localizedName ?? "App", "bundle": $0.bundleIdentifier ?? "", "active": $0.isActive, "pid": Int($0.processIdentifier)] as [String: Any]
            }
            done(.success(["apps": apps]))
        case "activate":
            if let pid = (a["pid"] as? Int).flatMap({ pid_t(exactly: $0) }), let app = NSRunningApplication(processIdentifier: pid) {
                app.activate()
                done(.success([:]))
            } else { done(.failure(RemoteError(message: "That app quit"))) }
        case "launchables":
            DispatchQueue.global(qos: .userInitiated).async {
                var out: [[String: Any]] = []
                let dirs = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
                for d in dirs {
                    for n in (try? FileManager.default.contentsOfDirectory(atPath: d)) ?? [] where n.hasSuffix(".app") {
                        out.append(["name": String(n.dropLast(4)), "path": d + "/" + n])
                    }
                }
                done(.success(["apps": out.sorted { ($0["name"] as! String).localizedCaseInsensitiveCompare($1["name"] as! String) == .orderedAscending }]))
            }
        case "launch":
            guard let p = a["path"] as? String, p.hasSuffix(".app") else { done(.failure(RemoteError(message: "Not an app"))); return true }
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: p), configuration: NSWorkspace.OpenConfiguration()) { _, err in
                if let err { done(.failure(RemoteError(message: err.localizedDescription))) } else { done(.success([:])) }
            }
            RemoteServer.shared.record(s.deviceName, "Opened \((p as NSString).lastPathComponent)")
        case "clipSync":
            s.clipSync = (a["on"] as? Bool) ?? true
            RemoteServer.shared.clipboardWatchChanged()
            done(.success(["text": NSPasteboard.general.string(forType: .string) ?? ""]))
        case "pasteOnMac":
            guard let t = a["text"] as? String, !t.isEmpty else { done(.failure(RemoteError(message: "Nothing to paste"))); return true }
            ClipboardStore.shared.copyText(t)
            RemoteServer.shared.noteOwnClipboardChange()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { RemoteInput.handle([["k": "key", "key": "v", "mods": ["cmd"]]]) }
            done(.success([:]))
        default: return false
        }
        return true
    }
}


/// Character → the key (and Shift/Option) that types it on the Mac's current keyboard layout.
/// The pure parts of turning phone scrolls into Mac scroll events.
enum ScrollCarry {
    /// Whole pixels to post now, and the fraction to carry into the next event.
    static func split(_ v: Double) -> (Int32, Double) {
        guard v.isFinite else { return (0, 0) }
        let whole = max(-100_000, min(100_000, v.rounded(.towardZero)))
        return (Int32(whole), v - whole)
    }

    /// NSEvent.Phase bits.
    static func phase(_ ph: String?) -> Int64 {
        switch ph {
        case "began": return 1
        case "changed": return 4
        case "ended": return 8
        case "cancelled": return 16
        case "mayBegin": return 128
        default: return 0
        }
    }

    /// CGMomentumScrollPhase.
    static func momentum(_ mph: String?) -> Int64 {
        switch mph {
        case "begin": return 1
        case "continue": return 2
        case "end": return 3
        default: return 0
        }
    }
}

enum KeyLayout {
    private static var map: [Character: (CGKeyCode, CGEventFlags)] = [:]
    private static var layoutID = ""

    static func stroke(for ch: Character) -> (CGKeyCode, CGEventFlags)? {
        // the keyboard-layout APIs must run on the main thread on current macOS
        if Thread.isMainThread { refresh(); return map[ch] }
        return DispatchQueue.main.sync { refresh(); return map[ch] }
    }

    private static func refresh() {
        guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return }
        let id = (TISGetInputSourceProperty(src, kTISPropertyInputSourceID)).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? ""
        if id == layoutID && !map.isEmpty { return }
        guard let raw = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var m: [Character: (CGKeyCode, CGEventFlags)] = [:]
        // plain first so it wins, then Shift, Option, Shift+Option
        let mods: [(UInt32, CGEventFlags)] = [(0, []), (UInt32(shiftKey >> 8), .maskShift),
                                              (UInt32(optionKey >> 8), .maskAlternate),
                                              (UInt32((shiftKey | optionKey) >> 8), [.maskShift, .maskAlternate])]
        data.withUnsafeBytes { buf in
            guard let layout = buf.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            for (mod, flags) in mods {
                for code in 0..<128 {
                    var dead: UInt32 = 0
                    var len = 0
                    var chars = [UniChar](repeating: 0, count: 4)
                    let st = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), mod, UInt32(LMGetKbdType()),
                                            OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
                    guard st == noErr, len == 1, let c = String(utf16CodeUnits: chars, count: len).first,
                          !c.isNewline, m[c] == nil else { continue }
                    if c.unicodeScalars.first.map({ $0.value < 32 || $0.value == 127 }) == true { continue }
                    m[c] = (CGKeyCode(code), flags)
                }
            }
        }
        map = m
        layoutID = id
    }
}


/// Runs async jobs one after another, in the order they were handed in.
actor SerialRunner {
    private var tail: Task<Void, Never>?
    func run(_ job: @escaping @Sendable () async throws -> Void) async throws {
        let prev = tail
        let t = Task { _ = await prev?.value; try await job() }
        tail = Task { _ = try? await t.value }
        try await t.value
    }
}
