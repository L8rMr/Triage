import SwiftUI
import UIKit
import AVFoundation
import CoreMedia
import GameController

// MARK: - Frames from the Mac

/// Two kinds of picture arrive: hardware video ("V", HEVC/H.264) decoded by the phone's media engine straight onto a
/// display layer, or JPEGs ("F") from older Macs. Video frames never touch the main thread.
final class RemoteFrames: ObservableObject {
    static let shared = RemoteFrames()
    @Published private(set) var image: UIImage?
    @Published private(set) var videoSize: CGSize?
    @Published var note: String?
    @Published var ended = false
    /// Where the Mac's pointer is on the shown screen (0…1), sent while streaming.
    @Published var cursor: CGPoint?
    /// What's under the computer's pointer: a page or list that scrolls, and in which app. Nil from older computers.
    @Published var scrollCtx: ScrollCtx?
    private var lastChip = (app: "", at: Date.distantPast)
    /// App mode: the computer's open windows (front to back) and each app's icon, by process id.
    @Published private(set) var windows: [AppWin] = []
    @Published private(set) var appIcons: [Int: UIImage] = [:]
    /// The window App mode shows closed on the computer.
    @Published var appGone: Int?
    /// The computer has an approval or sign-in prompt up: what to tell the person, and whether the phone can answer it.
    @Published var prompt: String? { didSet { regate(); if prompt != oldValue { promptRead = false } } }
    /// Swiped away: it comes back only for the next one.
    @Published var promptRead = false
    @Published var promptControl = false { didSet { regate() } }
    /// The PC has Triage's prompt helper; what the prompt is; and the PC's id (to find this phone's key for it).
    @Published var promptHelper = false
    @Published var promptWhat: String?
    @Published var promptPC: String?
    /// Fires when the decoder lost its place and needs a fresh full picture from the Mac.
    var needKeyframe: () -> Void = {}

    let layer: AVSampleBufferDisplayLayer = {
        let l = AVSampleBufferDisplayLayer()
        l.videoGravity = .resizeAspect
        l.backgroundColor = UIColor.black.cgColor
        return l
    }()
    private let q = DispatchQueue(label: "triage.frames", qos: .userInteractive)
    private var busy = false
    private let lock = NSLock()
    private var format: CMVideoFormatDescription?
    private var waitingForKey = true
    private var lastAsk = Date.distantPast

    /// While a Windows prompt is up on a PC this phone answers: only the helper's sealed pictures are shown, so what
    /// you tap on is what the helper really saw.
    private var sealedOnly: Bool { lock.lock(); defer { lock.unlock() }; return gateSealed }
    private var gateSealed = false
    /// A Windows prompt this phone answers is up: only the helper's sealed pictures are shown.
    var sealedMode: Bool { prompt != nil && promptControl }
    private func regate() {
        let v = sealedMode
        lock.lock(); let was = gateSealed; gateSealed = v; lock.unlock()
        if v && !was {
            // whatever was on screen came from the PC's ordinary Triage: blank it until the helper's own picture
            image = nil; videoSize = nil; cursor = nil
            q.async { self.layer.sampleBufferRenderer.flush(removingDisplayedImage: true) {} }
            sealedAt = 0; sealedFreshAt = .distantPast
        }
    }
    /// When the sealed picture on screen was taken (the PC's clock, ms) and when it arrived (this phone's clock).
    private(set) var sealedAt: Int64 = 0
    @Published private(set) var sealedFreshAt = Date.distantPast
    func sealedSeen(at: Int64) { sealedAt = at; sealedFreshAt = Date() }
    /// The helper's picture is current: only then do taps count.
    var sealedLive: Bool { sealedMode && Date().timeIntervalSince(sealedFreshAt) < 1.5 }

    func receive(_ data: Data, sealed: Bool = false) {
        if !sealed && sealedOnly { return }
        if data.first == 0x56 { q.async { if sealed || !self.sealedOnly { self.video(data) } }; return }
        lock.lock(); if busy { lock.unlock(); return }; busy = true; lock.unlock()
        q.async {
            defer { self.lock.lock(); self.busy = false; self.lock.unlock() }
            guard data.count > 5, let img = UIImage(data: data.subdata(in: 5..<data.count))?.preparingForDisplay() else { return }
            // a picture decoded just as a prompt came up must not land on top of it
            DispatchQueue.main.async { if sealed || !self.sealedOnly { self.image = img; self.videoSize = nil } }
        }
    }

    private func video(_ d: Data) {          // on q
        guard d.count > 4 else { return }
        let hevc = d[d.startIndex + 1] == 1, key = d[d.startIndex + 2] == 1
        var i = d.startIndex + 3
        if key {
            let n = Int(d[i]); i += 1
            var sets: [Data] = []
            for _ in 0..<n {
                guard i + 2 <= d.endIndex else { return }
                let len = Int(d[i]) << 8 | Int(d[i + 1]); i += 2
                guard i + len <= d.endIndex else { return }
                sets.append(d.subdata(in: i..<(i + len))); i += len
            }
            if let f = Self.makeFormat(sets, hevc: hevc) {
                format = f
                let dims = CMVideoFormatDescriptionGetDimensions(f)
                let size = CGSize(width: Int(dims.width), height: Int(dims.height))
                DispatchQueue.main.async { if self.videoSize != size { self.videoSize = size }; if self.image != nil { self.image = nil } }
            }
            waitingForKey = false
        }
        guard !waitingForKey, let format else {
            // the first picture got lost on the way: ask again (twice a second at most) instead of staying blank
            if Date().timeIntervalSince(lastAsk) > 0.5 { lastAsk = Date(); needKeyframe() }
            return
        }
        let body = d.subdata(in: i..<d.endIndex)
        guard let sb = Self.makeSample(body, format: format) else { return }
        let r = layer.sampleBufferRenderer
        if r.status == .failed {
            r.flush()
            waitingForKey = true
            needKeyframe()
            return
        }
        r.enqueue(sb)
    }

    static func makeFormat(_ sets: [Data], hevc: Bool) -> CMVideoFormatDescription? {
        guard !sets.isEmpty else { return nil }
        let ptrs = sets.map { s -> UnsafeMutablePointer<UInt8> in
            let p = UnsafeMutablePointer<UInt8>.allocate(capacity: s.count)
            s.copyBytes(to: p, count: s.count)
            return p
        }
        defer { ptrs.forEach { $0.deallocate() } }
        let cptrs = ptrs.map { UnsafePointer($0) }
        let sizes = sets.map(\.count)
        var f: CMVideoFormatDescription?
        let st = cptrs.withUnsafeBufferPointer { pp in
            sizes.withUnsafeBufferPointer { ss in
                hevc
                    ? CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: kCFAllocatorDefault, parameterSetCount: sets.count,
                                                                          parameterSetPointers: pp.baseAddress!, parameterSetSizes: ss.baseAddress!,
                                                                          nalUnitHeaderLength: 4, extensions: nil, formatDescriptionOut: &f)
                    : CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: kCFAllocatorDefault, parameterSetCount: sets.count,
                                                                          parameterSetPointers: pp.baseAddress!, parameterSetSizes: ss.baseAddress!,
                                                                          nalUnitHeaderLength: 4, formatDescriptionOut: &f)
            }
        }
        return st == noErr ? f : nil
    }

    static func makeSample(_ body: Data, format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var bb: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: body.count,
                                                 blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: body.count, flags: 0, blockBufferOut: &bb) == noErr, let bb else { return nil }
        body.withUnsafeBytes { raw in _ = CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: bb, offsetIntoDestination: 0, dataLength: body.count) }
        var sb: CMSampleBuffer?
        var size = body.count
        guard CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: bb, formatDescription: format, sampleCount: 1,
                                        sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
                                        sampleSizeArray: &size, sampleBufferOut: &sb) == noErr, let sb else { return nil }
        if let att = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true), CFArrayGetCount(att) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(att, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sb
    }

    /// The helper's picture went stale: show nothing rather than an old picture you might tap on.
    func blank() { image = nil; q.async { self.layer.sampleBufferRenderer.flush(removingDisplayedImage: true) {} } }

    func flash(_ s: String, for seconds: Double = 1.8) {
        DispatchQueue.main.async {
            self.note = s
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if self.note == s { self.note = nil } }
        }
    }

    /// A newer computer says what's under its pointer. Only a change shows the chip, and not more than every few seconds.
    func context(_ c: ScrollCtx) {
        guard c != scrollCtx else { return }
        scrollCtx = c
        guard c.scrollable, ScrollCtx.smart, !c.app.isEmpty else { return }
        if c.app == lastChip.app && Date().timeIntervalSince(lastChip.at) < 30 { return }
        guard Date().timeIntervalSince(lastChip.at) > 3 else { return }
        lastChip = (c.app, Date())
        flash("Scrolling · \(c.app)", for: 1.1)
    }

    /// A window list from the computer (the reply to appWindows, or its "windows" push).
    func takeWindows(_ b: [String: Any]) {
        let ws = (b["windows"] as? [[String: Any]] ?? []).compactMap(AppWin.init)
        var icons = appIcons
        for (k, v) in b["icons"] as? [String: String] ?? [:] {
            if let pid = Int(k), icons[pid] == nil, let d = Data(base64Encoded: v), let img = UIImage(data: d) { icons[pid] = img }
        }
        if icons.count != appIcons.count { appIcons = icons }
        if ws != windows { windows = ws }
    }

    func reset() {
        image = nil; videoSize = nil; ended = false; scrollCtx = nil
        prompt = nil; promptControl = false; promptHelper = false; promptWhat = nil; promptPC = nil
        q.async { self.format = nil; self.waitingForKey = true; self.layer.sampleBufferRenderer.flush(removingDisplayedImage: true) {} }
    }
}

/// Hosts the shared display layer.
struct VideoLayerView: UIViewRepresentable {
    final class Host: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            RemoteFrames.shared.layer.frame = bounds
            CATransaction.commit()
        }
    }
    func makeUIView(context: Context) -> Host {
        let v = Host()
        v.backgroundColor = .black
        RemoteFrames.shared.layer.removeFromSuperlayer()
        v.layer.addSublayer(RemoteFrames.shared.layer)
        return v
    }
    func updateUIView(_ v: Host, context: Context) {
        if RemoteFrames.shared.layer.superlayer !== v.layer { v.layer.addSublayer(RemoteFrames.shared.layer) }
    }
}

// MARK: - Settings shared with the Settings screen

enum RemotePrefs {
    /// Hardware video bitrates: Fastest fits a so-so connection, Sharpest wants good Wi-Fi.
    static var stream: (fps: Int, quality: Double, maxWidth: Int, bitrate: Int) {
        switch UserDefaults.standard.string(forKey: "remote.quality") ?? "balanced" {
        case "fast": return (60, 0.4, 1600, 4_000_000)
        case "sharp": return (60, 0.72, 2940, 16_000_000)
        default: return (60, 0.55, 2200, 8_000_000)
        }
    }
}

// MARK: - The screen

struct RemoteScreen: View {
    var exit: () -> Void
    @EnvironmentObject var link: MacLink
    @ObservedObject private var frames = RemoteFrames.shared
    @Environment(\.horizontalSizeClass) private var hsc
    /// What a finger on the screen picture does. "trackpad" (Cursor): moves the pointer, tap clicks where it is.
    /// "touch" (Finger): tap clicks right there, drag drags. The trackpad under the screen is a trackpad either way.
    @AppStorage("remote.mode") private var mode = "trackpad"
    /// Which keyboard comes up: "mac" (the full computer keyboard drawn by the app) or "iphone" (the system one, swipe typing).
    /// An iPhone starts on its own keyboard (bigger keys, swipe typing); the full one is a tap away.
    @AppStorage("remote.keyboard") private var keyboard = UIDevice.current.userInterfaceIdiom == .phone ? "iphone" : "mac"
    @AppStorage("remote.sensitivity") private var sensitivity = 1.6
    @State private var scanningPrompt = false
    /// A code from a different prompt helper than this phone knows for the PC: only taken if you say so.
    @State private var replaceCode: String?
    @AppStorage("remote.deck") private var deckTab = "both"
    @AppStorage("remote.clipAuto") private var clipAuto = true
    @AppStorage("remote.compactFull") private var compactFull = false
    /// The computer's sound: on, but not on cellular unless asked for, and the computer's own speakers left alone.
    @AppStorage("sound.on") private var soundOn = true
    @AppStorage("sound.cellular") private var soundCellular = false
    @AppStorage("sound.quiet") private var soundQuiet = false
    @State private var soundOK = false          // this computer can send it
    @State private var soundTold = ""           // why not, said once
    @State private var onWiFi = PathWatch.shared.onWiFi
    @Environment(\.verticalSizeClass) private var vsc

    @State private var starting = true
    @State private var startGen = 0
    @State private var error: String?
    @State private var noInput = false
    @State private var displays: [[String: Any]] = []
    @State private var display: Int?
    @Environment(\.scenePhase) private var scenePhase
    @State private var mods: Set<String> = []
    @State private var locked: Set<String> = []
    @State private var typing = false
    @State private var barKeys = false                // full screen: a keyboard is up
    @State private var hardwareKeys = false            // a hardware keyboard is attached
    @State private var showApps = false
    @State private var showShortcuts = false
    @State private var showControls = false             // the computer's volume, sleep, and display
    @State private var showHelp = false
    @State private var chrome = Demo.shot != "remotebare"
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var shareShot: [UIImage] = []
    @State private var sharing = false
    @State private var streamLink: MacLink?          // the computer whose screen is streaming (to stop the right one)
    // App mode: one window of the computer's, filling the phone
    @AppStorage("remote.appFit") private var appFit = true      // "Fit app to phone": the computer sizes the window to the phone
    @Environment(\.displayScale) private var displayScale
    @State private var appsOK = false                 // the computer answers appWindows (older ones don't: no App mode)
    @State private var appID: Int?                    // the window shown; nil = the whole screen
    @State private var appRing: [Int] = []            // windows in the order the bottom bar swaps through, latest pick first
    @State private var showSwitcher = false
    @State private var modeBeforeApp: String?         // App mode is Finger mode; this comes back after
    @State private var viewSize: CGSize = .zero
    @State private var laptop = false                 // half folded like a laptop
    @State private var heart = false
    @State private var sentSize: CGSize?              // the phone size the computer last fitted the window to
    @State private var fitTask: Task<Void, Never>?

    // in pieces: one expression this long is more than the compiler will check
    private var stage: some View {
        Group {
            if fullScreen || laptop { core.background(Color.black) }
            else { core.modifier(PageFrame(title: "Remote", help: remoteHelp)) }
        }
        .ignoresSafeArea(.container, edges: fullScreen ? .all : [])
        .onAppear { ThemeModel.shared.upright = true }.onDisappear { ThemeModel.shared.upright = false }       // the computer's own colors
        .statusBarHidden(fullScreen)
        .toolbar(.hidden, for: .tabBar)
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .top) { if fullScreen && !laptop { topBar(laptop: false) } }
        .onChange(of: fullScreen || laptop, initial: true) { _, f in RemoteRoom.shared.full = f }
        .overlay { if fullScreen || laptop { status.foregroundStyle(.white) } }
        .overlay(alignment: .top) {
            if let n = frames.note {
                Worn { $0.strip(Strip(text: n)) }.padding(.horizontal, 16).padding(.top, 56).transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if let p = frames.prompt, !frames.promptRead {
                let what = "Windows is asking for approval or a sign-in"
                HStack(alignment: .top, spacing: 10) {
                    Icon(frames.sealedLive ? "lock.open.fill" : "lock.shield.fill")
                        .foregroundStyle(frames.sealedLive ? Color.phosphor : Color.amber)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(frames.promptControl ? (frames.sealedLive ? "\(what). You can answer it from here. This picture comes straight from Windows' approval screen."
                                                                         : "\(what). Waiting for the PC's own picture of it…")
                             : frames.promptHelper ? "\(what). Answer it at the PC for now. To answer prompts from this phone next time, set it up once: on the PC, open Triage → Settings → Windows prompts → Set up, then on this phone tap the controls button → Answer Windows prompts and scan the code."
                             : p)
                            .type(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button { frames.promptRead = true } label: { Icon("xmark").font(.system(size: 13, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(PlainPress()).foregroundStyle(Color.quiet).accessibilityLabel("Dismiss").padding(.vertical, -12).padding(.trailing, -12)
                }
                .padding(12)
                .modifier(Floating())
                .modifier(SwipeAway { frames.promptRead = true })
                .padding(.horizontal, 14).padding(.bottom, 120)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityElement(children: .combine).accessibilityAction(named: "Dismiss") { frames.promptRead = true }
            }
        }
        .animation(.snappy, value: frames.prompt)
        .animation(.snappy, value: frames.promptRead)
        .animation(.snappy, value: frames.note)
        .animation(.easeInOut(duration: 0.25), value: chrome)
        .skinSheet(isPresented: $scanningPrompt) { PairScanner { tookPromptCode($0) } }
        .task {
            // while a prompt this phone answers is up: check in (keeps the chain unbroken, and the pictures coming)
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(800))
                guard frames.sealedMode, let pc = frames.promptPC, let sealed = PromptKeys.seal([], for: pc) else { continue }
                link.send("secureInput", ["b": sealed])
                if !frames.sealedLive && frames.image != nil { frames.blank() }
            }
        }
        .ask("This code is from a different setup", isPresented: Binding(get: { replaceCode != nil }, set: { if !$0 { replaceCode = nil } })) {
            Button("Use the New Code", role: .destructive) { if let c = replaceCode { tookPromptCode(c, force: true) }; replaceCode = nil }
            Button("Cancel", role: .cancel) { replaceCode = nil }.askCancel()
        } message: {
            Text("This phone already answers prompts on this PC with a different code. Only use the new one if you reinstalled Triage or Windows on the PC. A program on the PC could show a fake setup screen to get your passwords.")
        }
    }

    private var core: some View {
        GeometryReader { proxy in
            let fold = Self.fold(proxy)
            Group {
                if let fold, fold.width > fold.height {
                    // Half folded like a laptop: the Mac on the top half, keyboard and trackpad on the bottom. The
                    // controls get their own strip beside the clock, so nothing covers the picture.
                    let half = max(fold.minY, 0), strip = Self.strip(half: half, width: proxy.size.width, picture: frames.videoSize ?? frames.image?.size)
                    VStack(spacing: 0) {
                        topBar(laptop: true).frame(height: strip, alignment: .bottom)
                        screen.frame(height: max(half - strip, 0))
                        Color.black.frame(height: fold.height)
                        deck(compact: true).frame(maxHeight: .infinity)
                    }
                } else if fullScreen {
                    // Fully open: the whole inner display is the Mac. Controls float and fade away.
                    ZStack(alignment: .bottom) {
                        screen
                        if chrome {
                            floatingBar.padding(.bottom, 12).transition(.move(edge: .bottom).combined(with: .opacity))
                        } else if appID != nil {
                            appEdgeBar
                        } else {
                            Button { chrome = true } label: {
                                Capsule().fill(.white.opacity(0.35)).frame(width: 64, height: 6).padding(.horizontal, 14).frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Show controls")
                        }
                    }
                } else {
                    // Closed (or a regular iPhone): screen up top, controls below.
                    VStack(spacing: 0) {
                        screen.frame(height: min(proxy.size.width * 0.6, proxy.size.height * 0.42)).overlay { status.foregroundStyle(.white) }.clipped()
                        deck(compact: false).frame(maxHeight: .infinity)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onAppear { viewSize = proxy.size }
            .onChange(of: fold.map { $0.width > $0.height } ?? false, initial: true) { _, l in laptop = l }
            .onChange(of: proxy.size) { _, s in viewSize = s }
        }
    }

    private var controlsSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Headline(Computers.display(link.macName), small: true)
                Spacer()
                BarIcon("close", "Close") { showControls = false }
            }
            ComputerControls(l: link) { showControls = false }
            Spacer(minLength: 0)
        }
        .padding(20).presentationDetents([.height(340), .medium])
    }

    private var panels: some View {
        stage
        .skinSheet(isPresented: $showApps) { AppSwitcher().environmentObject(link).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $sharing) { ShareSheet(items: shareShot) }
        .skinSheet(isPresented: $showControls) { controlsSheet }
        .ask("Remote", isPresented: $showHelp, cancel: "OK") {} message: { Text(remoteHelp) }
        .skinSheet(isPresented: $showSwitcher) {
            WindowSwitcher(current: appID, computer: link.macName, pick: { pickApp($0) },
                           launch: { showSwitcher = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showApps = true } })
                .presentationDetents([.medium, .large])
        }
        // the computer's window list stays fresh while the switcher is open or an app is shown
        .onChange(of: showSwitcher || appID != nil) { _, on in watchApps(on) }
        .onChange(of: frames.appGone) { _, gone in
            guard let gone else { return }
            frames.appGone = nil
            guard gone == appID else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            frames.flash("That window closed")
            leaveApp()
            showSwitcher = true
        }
        // turned the phone (or opened the Duo): the window is fitted again to the new shape
        .onChange(of: viewSize) { _, s in if appID != nil, s != sentSize, s.width > 0 { fitSoon() } }
        .onChange(of: appFit) { _, _ in if appID != nil { fitSoon() } }
        .task { await start() }
        .onDisappear {
            stop()
            if let m = modeBeforeApp { mode = m; modeBeforeApp = nil }
        }
    }

    private var living: some View {
        panels
        // Back from the background, or the link came back on a new road: the Mac's stream ended with the old
        // connection, so start a fresh one instead of showing a black screen.
        .onChange(of: scenePhase) { _, p in
            // in the background nothing is on screen: stop the stream (and clipboard sync) instead of spending up
            // to 16 Mbps of cellular data on pictures nobody sees
            if p == .background { startGen += 1; stop() }
            if p == .active { Task { try? await Task.sleep(for: .milliseconds(700)); if link.phase == .ready { await start() } } }
        }
        .onChange(of: link.session) { _, _ in Task { await start() } }
        // switched to another connected computer: its screen, right away
        .onChange(of: ObjectIdentifier(link)) { _, _ in Task { await start() } }
        .onChange(of: frames.ended) { _, e in if e { exit() } }
        .onChange(of: [soundPlays, soundQuiet]) { _, _ in Task { await syncSound() } }
        .onReceive(Timer.publish(every: 3, on: .main, in: .common).autoconnect()) { _ in if onWiFi != PathWatch.shared.onWiFi { onWiFi = PathWatch.shared.onWiFi } }
    }

    var body: some View {
        living
        .persistentSystemOverlays(.hidden)
        // App mode's bottom bar swipes: the system's home swipe waits for a second swipe
        .defersSystemGestures(on: appID != nil ? .bottom : [])
        // the iPhone keyboard was put away by hand: in full screen that means the keys are down
        .onChange(of: typing) { _, t in if !t && keyboard == "iphone" && fullScreen { barKeys = false } }
        .onChange(of: deckTab) { _, tab in
            if tab == "trackpad" { typing = false } else if keyboard == "iphone" && !fullScreen { typing = true }
        }
        // a hardware keyboard (Magic Keyboard, the Duo's keyboard case) types into the computer whichever keyboard is picked
        .background {
            KeyCapture(active: .constant(hardwareKeys && !typing && !showApps), send: send, mods: { takeMods() })
                .frame(width: 1, height: 1).accessibilityHidden(true)
        }
        .onAppear { hardwareKeys = GCKeyboard.coalesced != nil }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidConnect)) { _ in hardwareKeys = true }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidDisconnect)) { _ in hardwareKeys = false }
    }

    /// Open Duo, a phone held sideways, or the closed phone with Full screen picked: the Mac edge to edge.
    private var fullScreen: Bool { hsc == .regular || vsc == .compact || compactFull || appID != nil }

    /// How tall the controls' strip is, half folded: level with the clock when the picture leaves that much room, and
    /// never taller than that takes, so a wide picture isn't made any smaller.
    static func strip(half: CGFloat, width: CGFloat, picture: CGSize?) -> CGFloat {
        let p = picture ?? CGSize(width: 16, height: 9)
        return min(72, max(54, half - width * p.height / max(p.width, 1)))
    }
    /// The clock and signal sit in the top corner of the open Duo.
    static let clock: CGFloat = 136

    static func fold(_ proxy: GeometryProxy) -> CGRect? {
        if Shots.laptop { return CGRect(x: 0, y: proxy.size.height * 0.478, width: proxy.size.width, height: 41) }
        if #available(iOS 27.1, *) {
            return proxy.reservedRegions(kind: .division).first?.frame
        }
        return nil
    }

    // MARK: Screen + gestures

    private var screen: some View {
        GeometryReader { g in
            let img = frames.image
            let fitted = Self.fit(frames.videoSize ?? img?.size ?? CGSize(width: 16, height: 10), in: g.size)
            ZStack {
                Color.black
                if frames.videoSize != nil {
                    VideoLayerView()
                        .frame(width: fitted.width, height: fitted.height)
                        .position(x: fitted.midX, y: fitted.midY)
                        .scaleEffect(zoom, anchor: .center)
                        .offset(pan)
                } else if let img {
                    Image(uiImage: img)
                        .resizable()
                        .interpolation(.medium)
                        .frame(width: fitted.width, height: fitted.height)
                        .position(x: fitted.midX, y: fitted.midY)
                        .scaleEffect(zoom, anchor: .center)
                        .offset(pan)
                }
                // Finger mode taps right where you touch, so there's no pointer to steer: don't draw one
                if localCursor, mode != "touch", let c = frames.cursor {
                    // the pointer, drawn on the phone: tip at the exact spot, the same size at any zoom
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        // about the size a real pointer would be on the shrunken screen, never a giant arrow
                        Icon("cursorarrow")
                            .font(.system(size: max(9, min(14, fitted.height * 0.024)), weight: .regular))
                            .foregroundStyle(.white)
                            .shadow(color: .black, radius: 0.4).shadow(color: .black.opacity(0.45), radius: 1)
                            .scaleEffect(1 / zoom, anchor: .topLeading)
                            .offset(x: c.x * fitted.width - 2 / zoom, y: c.y * fitted.height - 1.5 / zoom)
                    }
                    .frame(width: fitted.width, height: fitted.height)
                    .position(x: fitted.midX, y: fitted.midY)
                    .scaleEffect(zoom, anchor: .center)
                    .offset(pan)
                    .allowsHitTesting(false)
                    .animation(nil, value: c)
                }
                InputSurfaceView(mode: mode == "touch" ? .touch : .trackpad, sensitivity: sensitivity,
                                 mods: { takeMods() }, send: send,
                                 normalize: { p in
                                     // undo zoom and pan, then map into the picture
                                     let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
                                     let q = CGPoint(x: (p.x - pan.width - c.x) / zoom + c.x, y: (p.y - pan.height - c.y) / zoom + c.y)
                                     guard fitted.contains(q) else { return nil }
                                     return CGPoint(x: (q.x - fitted.minX) / fitted.width, y: (q.y - fitted.minY) / fitted.height)
                                 },
                                 pinch: { scale, translation, ended in
                                     zoom = min(max(zoom * scale, 1), 5)
                                     pan = zoom <= 1.01 ? .zero : CGSize(width: pan.width + translation.x, height: pan.height + translation.y)
                                 },
                                 tapChrome: { if fullScreen { chrome.toggle() } },
                                 displaySwipe: { step in nextDisplay(step) })
            }
            .clipped()
            // Zoomed in? The view follows the pointer: nudge it toward an edge and the picture scrolls to keep it
            // in sight, like a strategy game's camera.
            .onChange(of: frames.cursor) { _, c in
                guard let c, zoom > 1.01, edgePan else { return }
                follow(c, fitted: fitted, box: g.size)
            }
        }
    }

    @State private var localCursor = false
    @AppStorage("remote.edgePan") private var edgePan = true

    private func follow(_ c: CGPoint, fitted: CGRect, box: CGSize) {
        let mid = CGPoint(x: box.width / 2, y: box.height / 2)
        // where the pointer is on the phone right now
        let p = CGPoint(x: fitted.minX + c.x * fitted.width, y: fitted.minY + c.y * fitted.height)
        let v = CGPoint(x: (p.x - mid.x) * zoom + mid.x + pan.width, y: (p.y - mid.y) * zoom + mid.y + pan.height)
        let mx = box.width * 0.18, my = box.height * 0.18          // the edge band that starts the scroll
        var dx: CGFloat = 0, dy: CGFloat = 0
        if v.x < mx { dx = mx - v.x } else if v.x > box.width - mx { dx = (box.width - mx) - v.x }
        if v.y < my { dy = my - v.y } else if v.y > box.height - my { dy = (box.height - my) - v.y }
        guard dx != 0 || dy != 0 else { return }
        // never scroll past the picture's edges
        let limX = max(0, (fitted.width * zoom - box.width) / 2 + abs(mid.x - fitted.midX) * zoom)
        let limY = max(0, (fitted.height * zoom - box.height) / 2 + abs(mid.y - fitted.midY) * zoom)
        withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.9)) {
            pan = CGSize(width: min(max(pan.width + dx, -limX), limX), height: min(max(pan.height + dy, -limY), limY))
        }
    }

    static func fit(_ img: CGSize, in box: CGSize) -> CGRect {
        let s = min(box.width / max(img.width, 1), box.height / max(img.height, 1))
        let w = img.width * s, h = img.height * s
        return CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
    }

    // MARK: Controls

    private func topBar(laptop: Bool) -> some View {
        HStack(spacing: 10) {
            Button { exit() } label: { Icon("xmark").type(.headline).frame(width: 44, height: 44).accessibilityLabel("Close remote screen") }
                .modifier(OverPicture())
                .accessibilityLabel("Close remote")
            // more than one computer connected: flip the screen between them
            ComputerStrip(compact: true, fill: true, tight: laptop).frame(maxWidth: .infinity)
            if appsOK && !laptop {        // half folded, the row over the keys has it
                Button { showSwitcher = true } label: {
                    Icon(appID == nil ? "square.stack.3d.up" : "square.stack.3d.up.fill").type(.headline).frame(width: 44, height: 44)
                }
                .modifier(OverPicture())
                .accessibilityLabel("Open apps")
                .accessibilityHint("Pick one app to fill the phone, or the whole screen")
            }
            if hsc != .regular && vsc != .compact && appID == nil {
                Button { withAnimation(.snappy) { compactFull.toggle(); chrome = true } } label: {
                    Icon(compactFull ? "rectangle.bottomhalf.inset.filled" : "arrow.up.left.and.arrow.down.right")
                        .type(.headline).frame(width: 44, height: 44)
                }
                .modifier(OverPicture())
                .accessibilityLabel(compactFull ? "Keyboard and trackpad" : "Full screen")
            }
            if soundOK {
                Button {
                    flipSound()
                } label: {
                    Icon(soundPlays ? "speaker.wave.2.fill" : "speaker.slash.fill").type(.headline).frame(width: 44, height: 44)
                }
                .modifier(OverPicture())
                .accessibilityLabel(soundPlays ? "Mute the \(W.mac)'s sound on this phone" : "Hear the \(W.mac)")
            }
            Menu {
                options
            } label: { Icon("slider.horizontal.3").type(.headline).frame(width: 44, height: 44).accessibilityLabel("Screen options") }
                .modifier(OverPicture())
                .accessibilityLabel("Remote options")
        }
        .buttonStyle(PlainPress()).foregroundStyle(Color.ink)
        .padding(.leading, 12).padding(.trailing, laptop ? Self.clock : 12)
        .padding(.top, laptop ? 0 : fullScreen ? 14 : 6).padding(.bottom, laptop ? 2 : 0)
        .opacity(chrome || !fullScreen || laptop ? 1 : 0)
        .allowsHitTesting(chrome || !fullScreen || laptop)      // hidden, it mustn't eat taps meant for the app underneath
    }

    /// Fully open: a slim dock you can hide by tapping the screen with three fingers… or the chevron.
    private var floatingBar: some View {
        VStack(spacing: 10) {
            if barKeys && keyboard == "mac" {
                macKeyboard.frame(maxWidth: 620).frame(height: hsc == .regular ? 250 : 210)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { switches(titles: true); barActions }
                HStack(spacing: 6) { switches(titles: false); barActions }
                VStack(spacing: 8) { switches(titles: true); barActions }
                VStack(spacing: 8) { switches(titles: false); ScrollView(.horizontal, showsIndicators: false) { barActions } }
            }
            SwipeTyper(active: $typing, send: send, mods: { takeMods() }, fullKeyboard: { keyboard = "mac"; typing = false; if fullScreen { barKeys = true } else if deckTab == "trackpad" { deckTab = "both" } })
        }
        .padding(10)
        .modifier(Floating())
    }

    private var barActions: some View {
        HStack(spacing: 4) {
            barButton(barKeys ? "keyboard.chevron.compact.down" : keyboardSymbol, barKeys ? "Hide keys" : "Keys",
                      spoken: barKeys ? "Hide keyboard" : keyboard == "iphone" ? "Show iPhone keyboard" : "Show \(W.mac) keyboard") {
                barKeys.toggle()
                typing = barKeys && keyboard == "iphone"
            }
            barButton("cursorarrow.click", "Click") { send([["k": "click", "b": "left", "mods": takeMods()]]) }
            barButton("cursorarrow.click.2", "Right", spoken: "Right-click") { send([["k": "click", "b": "right", "mods": takeMods()]]) }
            barButton(appsOK ? "square.stack.3d.up" : "square.grid.2x2", "Apps") { if appsOK { showSwitcher = true } else { showApps = true } }
            PasteButton(payloadType: String.self) { s in pasteOnMac(s.first ?? "") }
                .labelStyle(.iconOnly).buttonBorderShape(.circle).tint(Skins.tokens.action).controlSize(.large)
            barButton("chevron.down", "Hide", spoken: "Hide controls") { chrome = false }
        }
    }

    private func barButton(_ symbol: String, _ label: String, spoken: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Icon(symbol).font(.system(size: 17, weight: .semibold))
                Text(label).type(.caption2).lineLimit(1)
            }
            .frame(minWidth: 54, minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).foregroundStyle(Color.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? label)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: The two switches (Cursor or Finger · Mac or iPhone keyboard)

    private var keyboardSymbol: String { keyboard == "iphone" ? "character.cursor.ibeam" : "keyboard" }

    private func switches(titles: Bool) -> some View {
        HStack(spacing: 8) { pointerSwitch(titles: titles); keyboardSwitch(titles: titles) }
    }

    private func pointerSwitch(titles: Bool) -> some View {
        Segments(name: "Pointer", options: [
            .init(id: "trackpad", symbol: "cursorarrow", title: "Cursor", hint: "Your finger moves the pointer; a tap clicks where the pointer is"),
            .init(id: "touch", symbol: "hand.point.up.left", title: "Finger", hint: "Tap right where you want to click; drag to drag"),
        ], selection: $mode, titles: titles) { pointerChanged($0) }
    }
    private func pointerChanged(_ m: String) {
        frames.flash(m == "touch" ? "Finger: tap where you want to click" : "Cursor: slide to move the pointer, tap to click", for: 1)
    }

    private func keyboardSwitch(titles: Bool) -> some View {
        Segments(name: "Keyboard", options: [
            .init(id: "mac", symbol: "keyboard", title: W.mac, spoken: "\(W.mac) keyboard", hint: "Every key, with the F-row, and modifiers"),
            .init(id: "iphone", symbol: "character.cursor.ibeam", title: "iPhone", spoken: "iPhone keyboard", hint: "Swipe typing and autocorrect"),
        ], selection: $keyboard, titles: titles) { keyboardChanged($0) }
    }
    private func keyboardChanged(_ k: String) {
        frames.flash(k == "iphone" ? "iPhone keyboard: swipe typing and autocorrect" : "\(W.mac) keyboard: every key, F-row, and modifiers", for: 1)
        // the one that was up goes away and the other comes up right now
        if fullScreen { barKeys = true } else if deckTab == "trackpad" { deckTab = "both" }
        typing = k == "iphone"
    }

    private var macKeyboard: some View {
        MacKeyboard(mods: $mods, locked: $locked, showFRow: true, press: { k, m in sendKey(k, m) }, type: { t in send([["k": "text", "s": t]]) })
    }

    /// Where the keyboard goes when the iPhone keyboard is picked but put away: one tap brings it back.
    private var phoneKeyboardButton: some View {
        Button { typing = true } label: { Label("Type with the iPhone Keyboard", symbol: "keyboard").frame(maxWidth: .infinity) }.buttonStyle(MainButton(kind: .soft))
    }

    private var deckTabs: some View {
        Segments(name: "Layout", options: [
            .init(id: "both", symbol: "laptopcomputer", title: "Both", spoken: "Keyboard and trackpad"),
            .init(id: "trackpad", symbol: "rectangle.and.hand.point.up.left", title: "Trackpad"),
            .init(id: "keys", symbol: "rectangle.grid.3x2", title: "Keys", spoken: "Keyboard only"),
        ], selection: $deckTab, titles: true, under: true)
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Icon(symbol).font(.system(size: 16, weight: .medium)).frame(height: 18)
                Text(label).font(.system(size: 11, weight: .semibold)).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 5).frame(minWidth: 40, minHeight: 50).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).foregroundStyle(Color.ink)
        .accessibilityLabel(label)
    }

    private var appsButton: some View {
        iconButton(appsOK ? "square.stack.3d.up" : "square.grid.2x2", "Apps") { if appsOK { showSwitcher = true } else { showApps = true } }
    }

    // iOS's own paste button: it doesn't ask "Allow Paste?" every time
    private var pasteButton: some View {
        VStack(spacing: 2) {
            PasteButton(payloadType: String.self) { s in pasteOnMac(s.first ?? "") }
                .labelStyle(.iconOnly).buttonBorderShape(.capsule).controlSize(.small).tint(Skins.tokens.action).frame(height: 24)
            Text("Paste").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
        }
        .frame(minWidth: 40, minHeight: 50)
    }

    /// Everything you set once, or use now and then.
    private var moreMenu: some View {
        Menu {
            Section {
                Button { withAnimation(.snappy) { compactFull = true; chrome = true } } label: { Label("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") }
                Button { showShortcuts = true } label: { Label("Shortcuts", systemImage: "bolt") }
                Button { showControls = true } label: { Label("Volume and Sleep", systemImage: "speaker.wave.2") }
            }
            Picker("Pointer", selection: Binding(get: { mode }, set: { mode = $0; pointerChanged($0) })) {
                Label("Cursor: slide to move it", systemImage: "cursorarrow").tag("trackpad")
                Label("Finger: tap where you want", systemImage: "hand.point.up.left").tag("touch")
            }.pickerStyle(.inline)
            Picker("Keyboard", selection: Binding(get: { keyboard }, set: { keyboard = $0; keyboardChanged($0) })) {
                Label("\(W.mac) keyboard", systemImage: "keyboard").tag("mac")
                Label("iPhone keyboard", systemImage: "character.cursor.ibeam").tag("iphone")
            }.pickerStyle(.inline)
            if soundOK {
                Toggle(isOn: Binding(get: { soundPlays }, set: { _ in flipSound() })) { Label("Hear the \(W.mac)", systemImage: "speaker.wave.2") }.toggleStyle(.automatic)
            }
            Menu("Screen Options") { options }
        } label: { Text("More").frame(maxWidth: .infinity) }
        .menuStyle(.button).buttonStyle(.small)
        .accessibilityLabel("More controls")
    }

    private func flipSound() {
        if !soundPlays { soundOn = true; if !onWiFi { soundCellular = true } } else { soundOn = false }
        frames.flash(soundPlays ? "Sound on" : "Sound off", for: 0.9)
    }

    /// Set once, or used now and then: the same list in full screen and out of it.
    @ViewBuilder private var options: some View {
        if soundOK {
            Toggle(isOn: $soundQuiet) { Label("Turn off the \(W.mac)'s speakers while I listen", systemImage: "speaker.slash") }.toggleStyle(.automatic)
            Toggle(isOn: $soundCellular) { Label("Sound on cellular too", systemImage: "antenna.radiowaves.left.and.right") }.toggleStyle(.automatic)
            Divider()
        }
        if displays.count > 1 {
            Picker("Display", selection: Binding(get: { display ?? 0 }, set: { switchDisplay($0) })) {
                ForEach(displays.indices, id: \.self) { i in
                    Text(displays[i]["name"] as? String ?? "Display").tag(displays[i]["id"] as? Int ?? 0)
                }
            }
        }
        if appID != nil {
            Button { leaveApp() } label: { Label("All screen", systemImage: "rectangle.on.rectangle") }
        }
        if appsOK {
            Toggle(isOn: $appFit) { Label("Fit app to phone", systemImage: "iphone.gen3") }.toggleStyle(.automatic)
        }
        if W.pc {
            Button { scanningPrompt = true } label: { Label("Answer Windows prompts from this phone…", systemImage: "lock.shield") }
        }
        Button { showHelp = true } label: { Label("How this screen works", systemImage: "questionmark.circle") }
        Button { zoom = 1; pan = .zero } label: { Label("Reset Zoom", systemImage: "arrow.down.right.and.arrow.up.left") }
        Button { screenshot() } label: { Label("Screenshot to iPhone", systemImage: "camera.viewfinder") }
        Toggle(isOn: $clipAuto) { Label("Copy from \(W.mac) to iPhone automatically", systemImage: "doc.on.clipboard") }.toggleStyle(.automatic)
    }

    private var tools: some View {
        HStack(spacing: 0) {
            iconButton("bolt", "Shortcuts") { showShortcuts = true }
            appsButton
            pasteButton
            iconButton("speaker.wave.2", "Volume") { showControls = true }
        }
    }

    private var remoteHelp: String {
        "Cursor or Finger: with Cursor, sliding on the screen picture moves the pointer and a tap clicks where it is. With Finger, tap right where you want to click, and drag to drag. "
        + "The trackpad below always works like a trackpad: tap clicks, two-finger tap right-clicks, two fingers scroll, three (or four) fingers swipe for Mission Control and Spaces. "
        + "\(W.mac) or iPhone keyboard: the \(W.mac) keyboard has every key, the F-row, and modifiers (tap a modifier once for the next key, twice to lock). The iPhone keyboard has swipe typing and autocorrect. A hardware keyboard works with either. "
        + "Shortcuts, Apps, and Paste (your iPhone clipboard, pasted on the \(W.mac)) sit next to them."
    }

    /// One row. A closed phone keeps the two switches, Shortcuts, and Volume under More.
    private var deckHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { deckTabs; switches(titles: true); Spacer(minLength: 0); tools }
            HStack(spacing: 6) { deckTabs; switches(titles: false); Spacer(minLength: 0); tools }
        }
        .handed()
        .popover(isPresented: $showShortcuts) {
            shortcutGrid
                .padding(12)
                .frame(width: 340)
                .presentationBackground { Worn { $0.backdrop() } }
                .presentationCompactAdaptation(.popover)
        }
    }

    /// The bottom half, MacBook-style: keyboard over trackpad, or either one on its own.
    private func deck(compact: Bool) -> some View {
        VStack(spacing: 10) {
            if compact { deckHeader } else {
                PulseOf(link) { r in
                    HStack(alignment: .bottom, spacing: 12) { PulseLine(reading: r, height: 40) { heart = true }.padding(.leading, 0 - (Skins.tokens.bleed ?? Skins.tokens.pad)); PulseWords(r) }
                }
                deckTabs
            }
            switch deckTab {
            case "keys":
                if keyboard == "iphone" {
                    if typing {
                        Text("Type or swipe below. It goes straight to the \(W.mac).")
                            .type(.footnote).foregroundStyle(Color.quiet)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        phoneKeyboardButton.frame(maxHeight: .infinity)
                    }
                } else {
                    macKeyboard
                }
            case "trackpad":
                trackpad
                HStack(spacing: 8) { clickButton("Click", "left"); clickButton("Right-click", "right") }
            default:
                if keyboard == "iphone" {
                    // the iPhone keyboard slides up from the bottom: the trackpad gets the room above it
                    trackpad
                    if !typing { quickKeys }
                } else {
                    GeometryReader { g in
                        VStack(spacing: 8) {
                            macKeyboard.frame(height: g.size.height * 0.62)
                            trackpad.padding(.horizontal, g.size.width * 0.18)    // centered, like a MacBook's
                        }
                    }
                }
            }
            SwipeTyper(active: $typing, send: send, mods: { takeMods() }, fullKeyboard: { keyboard = "mac"; typing = false; if fullScreen { barKeys = true } else if deckTab == "trackpad" { deckTab = "both" } })
            if !compact && !typing { deckButtons }
        }
        .padding(.horizontal, compact ? 10 : Skins.tokens.pad).padding(.vertical, compact ? 10 : 8)
        .background { Worn { $0.backdrop() } }
        .navigationDestination(isPresented: $heart) { HeartScreen() }
    }

    /// The keys a phone's keyboard hasn't got, in one row under the trackpad. The last brings the keyboard up.
    private var quickKeys: some View {
        let pc = W.pc, cmd = pc ? "win" : "cmd"
        return HStack(spacing: 6) {
            quickKey("esc", "Escape") { key("escape") }
            quickKey("tab", "Tab") { key("tab") }
            quickKey("ctrl", "Control", mod: "ctrl") { flip("ctrl") }
            quickKey(pc ? "alt" : "opt", pc ? "Alt" : "Option", mod: "opt") { flip("opt") }
            quickKey(pc ? "win" : "cmd", pc ? "Windows key" : "Command", mod: cmd) { flip(cmd) }
            quickKey("←", "Left arrow") { key("left") }
            quickKey("→", "Right arrow") { key("right") }
            Button { typing = true } label: { Worn { $0.key(AnyView(Icon("keyboard").type(.subheadline)), on: false, locked: false) } }.buttonStyle(PlainPress()).accessibilityLabel("Show the iPhone keyboard")
        }
        .frame(height: 44)
    }
    private func flip(_ m: String) { UIImpactFeedbackGenerator(style: .light).impactOccurred(); if mods.contains(m) { mods.remove(m) } else { mods.insert(m) } }
    private func quickKey(_ t: String, _ spoken: String, mod: String? = nil, _ go: @escaping () -> Void) -> some View {
        let on = mod.map { mods.contains($0) } ?? false
        return Button(action: go) { Worn { $0.key(AnyView(Text(t).type(.subheadline).lineLimit(1).minimumScaleFactor(0.7)), on: on, locked: false) } }
            .buttonStyle(PlainPress()).accessibilityLabel(spoken).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Apps, Paste, and More, along the bottom.
    private var deckButtons: some View {
        HStack(spacing: 8) {
            Button { if appsOK { showSwitcher = true } else { showApps = true } } label: { Text("Apps").frame(maxWidth: .infinity) }.buttonStyle(.small)
            // iOS's own paste button: it doesn't ask "Allow Paste?" every time
            PasteButton(payloadType: String.self) { s in pasteOnMac(s.first ?? "") }
                .labelStyle(.titleOnly).buttonBorderShape(.capsule).tint(Skins.tokens.action).frame(maxWidth: .infinity)
            moreMenu
        }
        .handed()
        .popover(isPresented: $showShortcuts) {
            shortcutGrid.padding(12).frame(width: 340).presentationBackground { Worn { $0.backdrop() } }.presentationCompactAdaptation(.popover)
        }
    }

    /// Drag to move · tap to click · two-finger tap = right-click · two-finger drag = scroll · hold then drag = drag ·
    /// pinch = zoom · three-finger swipe up = Mission Control, down = App Exposé, sideways = switch Spaces ·
    /// three-finger tap = Look Up · four-finger swipe down = show desktop
    private var trackpad: some View {
        InputSurfaceView(mode: .trackpad, sensitivity: sensitivity, mods: { takeMods() }, send: send,
                         normalize: { _ in nil }, pinch: nil, tapChrome: { send([["k": "key", "key": "d", "mods": ["ctrl", "cmd"]]]) })
            .background { Worn { $0.pad("Slide to move. Tap to click.\nTwo fingers scroll.") }.accessibilityHidden(true) }
    }

    private func clickButton(_ title: String, _ b: String) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            send([["k": "click", "b": b, "mods": takeMods()]])
        } label: {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.small)
    }

    private struct Shortcut: Identifiable { let id: String; let symbol: String; let key: String; let mods: [String] }
    private let shortcuts: [Shortcut] = [
        Shortcut(id: "Copy", symbol: "doc.on.doc", key: "c", mods: ["cmd"]),
        Shortcut(id: "Paste", symbol: "doc.on.clipboard", key: "v", mods: ["cmd"]),
        Shortcut(id: "Undo", symbol: "arrow.uturn.backward", key: "z", mods: ["cmd"]),
        Shortcut(id: "Spotlight", symbol: "magnifyingglass", key: "space", mods: ["cmd"]),
        Shortcut(id: "Switch", symbol: "rectangle.2.swap", key: "tab", mods: ["cmd"]),
        Shortcut(id: "Mission", symbol: "rectangle.3.group", key: "up", mods: ["ctrl"]),
        Shortcut(id: "Desktop", symbol: "menubar.dock.rectangle", key: "f11", mods: []),
        Shortcut(id: "Close", symbol: "xmark.square", key: "w", mods: ["cmd"]),
        Shortcut(id: "Quit", symbol: "power", key: "q", mods: ["cmd"]),
        Shortcut(id: "Snip", symbol: "camera.viewfinder", key: "4", mods: ["cmd", "shift"]),
        Shortcut(id: "Select all", symbol: "selection.pin.in.out", key: "a", mods: ["cmd"]),
        Shortcut(id: "Lock", symbol: "lock.fill", key: "q", mods: ["ctrl", "cmd"]),
    ]

    private var shortcutGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(shortcuts) { s in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    send([["k": "key", "key": s.key, "mods": s.mods]])
                    showShortcuts = false
                } label: {
                    let label = AnyView(VStack(spacing: 3) {
                        Icon(s.symbol).font(.system(size: 15, weight: .semibold))
                        Text(s.id).type(.caption2)
                    })
                    Worn { $0.key(label, on: false, locked: false) }.frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(PlainPress())
            }
        }
    }

    @ViewBuilder private var status: some View {
        if link.isDemo && frames.image == nil && UserDefaults.standard.string(forKey: "remoteFrame") == nil { SampleDesk(small: !fullScreen && !laptop) { exit() }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.07, green: 0.08, blue: 0.075)) } else if let error {
            VStack(spacing: 12) {
                Icon("display.trianglebadge.exclamationmark").type(.largeTitle)
                Text(error).multilineTextAlignment(.center)
                HStack {
                    Button("Try again") { Task { await start() } }.buttonStyle(MainButton(wide: false))
                    Button("Close") { exit() }.buttonStyle(MainButton(kind: .soft, wide: false))
                }
            }
            .foregroundStyle(Color.ink).padding(16)
            .modifier(Floating())
            .padding(12)
        } else if starting && frames.image == nil && frames.videoSize == nil {
            VStack(spacing: 10) {
                ProgressView().tint(.white)
                Text(appName.map { "Bringing up \($0)…" } ?? "Connecting to \(link.macName)'s screen…")
                    .type(.footnote).foregroundStyle(.white.opacity(0.8))
            }
        } else if noInput {
            Text("Viewing only: allow Triage under Accessibility on the \(W.mac) to control it.")
                .type(.caption.weight(.semibold)).padding(10)
                .modifier(Floating())
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 90)
        }
    }

    // MARK: Talking to the Mac

    private func takeMods() -> [String] {
        let m = Array(mods.union(locked))
        if !mods.isEmpty { DispatchQueue.main.async { mods = [] } }
        return m
    }

    private func send(_ events: [[String: Any]]) {
        // a Windows prompt is up and this phone holds the PC's prompt key: sealed for the PC's helper instead
        if frames.sealedMode {
            // only while the helper's own picture is current; nothing goes out the ordinary way during the prompt
            guard frames.sealedLive, let pc = frames.promptPC, let sealed = PromptKeys.seal(events, for: pc, seen: frames.sealedAt) else {
                frames.flash("Waiting for the PC's picture of the prompt")
                return
            }
            link.send("secureInput", ["b": sealed])
            return
        }
        // while a stream is starting (a new display, App mode) a touch would land on the old picture's spot: held back
        let pointer: Set<String> = ["move", "moveBy", "down", "up", "click", "scroll"]
        let out = starting ? events.filter { !pointer.contains($0["k"] as? String ?? "") } : events
        if !out.isEmpty { link.send("input", ["events": out]) }
    }

    /// Scanned the PC's prompt-helper code: keep the key, and check in so the PC's setup screen closes.
    private func tookPromptCode(_ code: String) { tookPromptCode(code, force: false) }

    private func tookPromptCode(_ code: String, force: Bool) {
        guard let pcID = link.macID else { frames.flash("Connect to the PC first"); return }
        switch PromptKeys.take(code, pc: pcID, force: force) {
        case .notACode: frames.flash("That's not a Triage prompt code")
        case .otherHelper: replaceCode = code
        case .added(let pc), .replaced(let pc):
            if pc == frames.promptPC { frames.promptControl = true }
            if let sealed = PromptKeys.seal([], for: pc) { link.send("secureInput", ["b": sealed]) }
            frames.flash("Scanned. The PC's setup screen closes once it hears from this phone.", for: 3)
        }
    }

    /// F1–F12 do what the icons say (brightness, Mission Control, volume…) unless fn is held, like a MacBook.
    private func sendKey(_ k: String, _ m: [String]) {
        let isF = k.count <= 3 && k.hasPrefix("f") && Int(k.dropFirst()) != nil
        if isF && !m.contains("fn") {
            send([["k": "media", "key": k]])
        } else {
            send([["k": "key", "key": k, "mods": m.filter { $0 != "fn" }]])
        }
    }

    private func key(_ k: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        send([["k": "key", "key": k, "mods": takeMods()]])
    }

    private func start() async {
        if Shots.laptop { starting = false; return }
        // eight things can ask for a fresh stream (rotation, App mode, coming back, a new route…): only the newest
        // one's answer counts, so an older reply can't undo it
        startGen += 1
        let my = startGen
        error = nil
        starting = true
        frames.reset()
        if streamLink !== link {          // another computer: its own windows
            appsOK = false; appID = nil; appRing = []; sentSize = nil
            if let m = modeBeforeApp { mode = m; modeBeforeApp = nil }
        }
        streamLink = link
        var p = RemotePrefs.stream
        // Away from home the path is thinner and longer: a lighter stream stays smooth instead of stalling.
        if link.viaInternet { p = (30, min(p.quality, 0.45), min(p.maxWidth, 1600), min(p.bitrate, 2_500_000)) }
        frames.needKeyframe = { [link] in link.send("keyframe", [:]) }
        var args: [String: Any] = ["fps": p.fps, "quality": p.quality, "maxWidth": p.maxWidth, "codec": "hevc", "bitrate": p.bitrate]
        // A PC's video is slower than a Mac's: draw the pointer here, from its 60 Hz position updates, so it never lags the finger.
        if link.isPC { args["localCursor"] = true }
        if let display { args["display"] = display }
        let app = appID, size = viewSize
        if let app, size.width > 0 {
            // App mode: the computer fits the window to this shape and streams it at the phone's own pixels
            args["app"] = app; args["fit"] = appFit
            args["viewW"] = Double(size.width); args["viewH"] = Double(size.height); args["viewScale"] = Double(displayScale)
        }
        do {
            let d = try await link.call("screenStart", args)
            guard my == startGen else { return }
            if app != nil { sentSize = size }
            localCursor = (d["localCursor"] as? Bool) == true
            display = d["display"] as? Int
            noInput = (d["input"] as? Bool) == false
            soundOK = (d["sound"] as? Bool) == true
            await syncSound()
            if let ds = try? await link.call("displays") { displays = ds["displays"] as? [[String: Any]] ?? [] }
            _ = try? await link.call("clipSync", ["on": true])
            // a computer that lists its windows gets App mode (older ones answer "Unknown request")
            if !appsOK, let w = try? await link.call("appWindows", ["watch": showSwitcher || appID != nil]) {
                frames.takeWindows(w)
                appsOK = true
            }
        } catch {
            guard my == startGen else { return }
            if app != nil {
                // the window closed on the way: back to the whole screen, and the switcher to pick another
                appID = nil; sentSize = nil
                if let m = modeBeforeApp { mode = m; modeBeforeApp = nil }
                frames.flash(error.localizedDescription)
                starting = false
                showSwitcher = true
                await start()
                return
            }
            self.error = error.localizedDescription
        }
        starting = false
    }

    // MARK: Sound

    private var soundPlays: Bool { soundOn && (onWiFi || soundCellular) }

    /// Tells the computer whether to send its sound, and plays it. Safe to call as often as anything changes.
    private func syncSound() async {
        guard soundOK else { SoundPlayer.shared.stop(); return }
        guard soundPlays else {
            SoundPlayer.shared.stop()
            _ = try? await link.call("screenSound", ["on": false])
            return
        }
        guard let d = try? await link.call("screenSound", ["on": true, "quiet": soundQuiet]) else { return }
        guard soundPlays, soundOK else { return }
        if d["on"] as? Bool == true {
            soundTold = ""
            SoundPlayer.shared.start()
            if soundQuiet, d["quiet"] as? Bool != true { frames.flash("This \(W.mac)'s speakers can't be muted from here") }
        } else if let why = d["why"] as? String, !why.isEmpty, why != soundTold {
            soundTold = why
            frames.flash(why)
        }
    }

    // MARK: App mode

    private var appName: String? {
        guard let appID else { return nil }
        return frames.windows.first { $0.id == appID }?.app
    }

    /// From the switcher: a window (nil = the whole screen).
    private func pickApp(_ w: AppWin?) {
        guard let w else { leaveApp(); return }
        appRing.removeAll { $0 == w.id }
        appRing.insert(w.id, at: 0)
        enterApp(w.id)
    }

    private func enterApp(_ id: Int) {
        // the input mode stays as it was: switching Cursor to Finger here surprised people mid-task
        appID = id
        zoom = 1; pan = .zero
        chrome = false; barKeys = false; typing = false
        UISelectionFeedbackGenerator().selectionChanged()
        if let n = appName { frames.flash(n, for: 0.9) }
        fitSoon()
    }

    private func leaveApp() {
        guard appID != nil else { return }
        fitTask?.cancel()
        appID = nil; sentSize = nil
        if let m = modeBeforeApp { mode = m; modeBeforeApp = nil }
        zoom = 1; pan = .zero
        chrome = true
        Task { await start() }
    }

    /// Once the layout has settled (going full screen, turning the phone), ask the computer for the window at this size.
    private func fitSoon() {
        fitTask?.cancel()
        fitTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, appID != nil else { return }
            await start()
        }
    }

    /// The bottom bar's swipe: the next (1) or previous (-1) open window, iOS-style.
    private func swapApp(_ step: Int) {
        let open = frames.windows.map(\.id)
        var ring = appRing.filter { open.contains($0) }
        ring += open.filter { !ring.contains($0) }
        guard let cur = appID, ring.count > 1, let i = ring.firstIndex(of: cur) else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            frames.flash("No other app open")
            return
        }
        appRing = ring
        enterApp(ring[(i + step + ring.count) % ring.count])
    }

    private func watchApps(_ on: Bool) {
        guard appsOK else { return }
        Task { if let w = try? await link.call("appWindows", ["watch": on]) { frames.takeWindows(w) } }
    }

    /// App mode's home bar: swipe up for the open apps, sideways to swap between them, tap for the controls.
    private var appEdgeBar: some View {
        Capsule().fill(.white.opacity(0.6)).frame(width: 134, height: 5)
            .shadow(color: .black.opacity(0.5), radius: 2)
            .frame(maxWidth: .infinity).frame(height: 34)
            .contentShape(Rectangle())
            .padding(.bottom, 4)
            .gesture(DragGesture(minimumDistance: 10).onEnded { v in
                let dx = v.translation.width, dy = v.translation.height
                if dy < -24 && abs(dy) > abs(dx) { showSwitcher = true }
                else if abs(dx) > 40 { swapApp(dx > 0 ? 1 : -1) }
            })
            .onTapGesture { chrome = true }
            .accessibilityElement()
            .accessibilityLabel("App bar")
            .accessibilityHint("Swipe up for open apps, sideways to swap apps, tap for controls")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "Open apps") { showSwitcher = true }
            .accessibilityAction(named: "Next app") { swapApp(1) }
            .accessibilityAction(named: "Previous app") { swapApp(-1) }
            .accessibilityAction(named: "All screen") { leaveApp() }
    }

    private func stop() {
        SoundPlayer.shared.stop()
        let l = streamLink ?? link
        Task {
            _ = try? await l.call("screenStop")
            _ = try? await l.call("clipSync", ["on": false])
        }
    }

    /// Four-finger swipe on the picture: next or previous screen, with its name flashed so you know where you are.
    private func nextDisplay(_ step: Int) {
        let ids = displays.compactMap { $0["id"] as? Int }
        guard ids.count > 1 else { frames.flash("Only one display"); return }
        let i = ids.firstIndex(of: display ?? ids[0]) ?? 0
        let next = ids[(i + step + ids.count) % ids.count]
        frames.flash(displays.first { $0["id"] as? Int == next }?["name"] as? String ?? "Display")
        switchDisplay(next)
    }

    private func switchDisplay(_ id: Int) {
        display = id
        Task { await start() }
    }

    private func pasteOnMac(_ s: String) {
        guard !s.isEmpty else { return }
        // a Windows prompt is up: typed in, sealed for the PC's helper (never through the PC's clipboard)
        if frames.sealedMode { send([["k": "text", "s": s]]); return }
        Task {
            do { _ = try await link.call("pasteOnMac", ["text": s]); frames.flash("Pasted on \(link.macName)") }
            catch { frames.flash(error.localizedDescription) }
        }
    }

    private func screenshot() {
        Task {
            do {
                let d = try await link.call("screenshot")
                if let b = (d["png"] as? String).flatMap({ Data(base64Encoded: $0) }), let img = UIImage(data: b) {
                    shareShot = [img]; sharing = true
                }
            } catch { frames.flash(error.localizedDescription) }
        }
    }
}

// MARK: - A one-tap switch

/// Two or three ways of doing one thing, side by side: tap the one you want. Each part is at least 44 pt, speaks its
/// name, and says which one is on.
private struct Segments: View {
    struct Option {
        let id: String
        let symbol: String
        let title: String
        var spoken: String? = nil
        var hint: String? = nil
    }
    let name: String
    let options: [Option]
    @Binding var selection: String
    var titles = true
    /// The word under the picture instead of beside it.
    var under = false
    var changed: (String) -> Void = { _ in }

    var body: some View {
        let l = ChoiceLook(options: options.indices.map { i in
            let o = options[i]
            return ChoiceLook.Option(id: i, title: titles || under ? o.title : "", icon: under ? nil : o.symbol, on: selection == o.id, spoken: o.spoken ?? o.title) { selection = o.id; changed(o.id) }
        })
        Worn { $0.choice(l) }.accessibilityElement(children: .contain).accessibilityLabel(name)
    }
}

// MARK: - App mode's switcher: the computer's open windows

/// One open window on the computer.
struct AppWin: Identifiable, Equatable {
    let id: Int
    let pid: Int
    let app: String
    let title: String
    let front: Bool

    init?(_ d: [String: Any]) {
        guard let id = d["id"] as? Int else { return nil }
        self.id = id
        pid = d["pid"] as? Int ?? 0
        app = String((d["app"] as? String ?? "App").prefix(60))
        title = String((d["title"] as? String ?? "").prefix(120))
        front = d["front"] as? Bool ?? false
    }
}

/// Big icons for the apps (tap one for its front window), each app's windows under it, and "All screen" first.
private struct WindowSwitcher: View {
    @ObservedObject private var frames = RemoteFrames.shared
    let current: Int?
    let computer: String
    let pick: (AppWin?) -> Void
    let launch: () -> Void
    @Environment(\.dismiss) private var dismiss

    private struct AppGroup: Identifiable { let id: Int; let app: String; var windows: [AppWin] }

    /// Apps in the computer's front-to-back order, windows grouped under them.
    private var groups: [AppGroup] {
        var out: [AppGroup] = []
        for w in frames.windows {
            if let i = out.firstIndex(where: { $0.id == w.pid }) { out[i].windows.append(w) }
            else { out.append(AppGroup(id: w.pid, app: w.app, windows: [w])) }
        }
        return out
    }

    var body: some View {
        SheetStack("Done") {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 14) {
                            tile(nil, label: "All screen")
                            ForEach(groups) { g in tile(g.windows.first, label: g.app) }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 4)
                    }
                    ForEach(groups) { g in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(g.app).type(.caption.weight(.semibold)).foregroundStyle(Color.quiet).padding(.horizontal, 20)
                            ForEach(g.windows) { w in row(w) }
                        }
                    }
                    if frames.windows.isEmpty {
                        Text("No app windows are open on the \(W.mac).").type(.footnote).foregroundStyle(Color.quiet)
                            .frame(maxWidth: .infinity).padding(.top, 20)
                    }
                }
                .padding(.vertical, 12)
            }
            .modifier(PageFrame(title: "Open on \(Computers.display(computer))", items: AnyView(BarIcon("add", "Open an app") { launch() })))
        }
    }

    @ViewBuilder private func icon(_ pid: Int?, size: CGFloat) -> some View {
        if let pid, let img = frames.appIcons[pid] {
            Image(uiImage: img).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Icon(pid == nil ? "rectangle.on.rectangle" : "app.dashed")
                .font(.system(size: size * 0.5, weight: .semibold))
                .frame(width: size, height: size)
                .background(Skins.tokens.surface, in: RoundedRectangle(cornerRadius: min(size * 0.22, Skins.tokens.radius), style: .continuous))
        }
    }

    private func tile(_ w: AppWin?, label: String) -> some View {
        let on = w == nil ? current == nil : frames.windows.contains { $0.id == current && $0.pid == w?.pid }
        return Button { pick(w); dismiss() } label: {
            VStack(spacing: 6) {
                icon(w?.pid, size: 56)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.phosphor, lineWidth: on ? 3 : 0).padding(-4))
                Text(label).type(.caption2).lineLimit(1).frame(width: 72)
            }
        }
        .buttonStyle(PlainPress())
        .accessibilityLabel(w == nil ? "All screen, the whole \(W.mac) desktop" : label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ w: AppWin) -> some View {
        Button { pick(w); dismiss() } label: {
            HStack(spacing: 12) {
                icon(w.pid, size: 28)
                Text(w.title.isEmpty ? w.app : w.title).lineLimit(1)
                Spacer(minLength: 0)
                if w.id == current { Icon("check").foregroundStyle(Color.phosphor) }
            }
            .padding(.horizontal, 14).frame(minHeight: 48)
            .background(w.id == current ? Skins.tokens.selection : Skins.tokens.surface, in: RoundedRectangle(cornerRadius: min(12, Skins.tokens.radius), style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainPress())
        .padding(.horizontal, 16)
        .accessibilityAddTraits(w.id == current ? .isSelected : [])
    }
}

// MARK: - App switcher + launcher

private struct AppSwitcher: View {
    @EnvironmentObject var link: MacLink
    @Environment(\.dismiss) private var dismiss
    @State private var running: [[String: Any]] = []
    @State private var all: [[String: Any]] = []
    @State private var query = ""

    var body: some View {
        SheetStack("Done") {
            Page("Apps", pulse: false) {
                Section { SearchBox("Open an app on the \(W.mac)", text: $query).clearRow() }
                if query.isEmpty {
                    Section(header: Text("Open on \(link.macName)")) {
                        ForEach(running.indices, id: \.self) { i in
                            let a = running[i]
                            Button {
                                Task { _ = try? await link.call("activate", ["pid": a["pid"] as? Int ?? 0]); dismiss() }
                            } label: { GoRow(title: a["name"] as? String ?? "App", value: a["active"] as? Bool == true ? "In front" : nil, arrow: false) }.buttonStyle(.rowPress)
                        }
                    }
                }
                Section(header: Text(query.isEmpty ? "All apps" : "Matches")) {
                    ForEach(all.indices.filter { query.isEmpty || (all[$0]["name"] as? String ?? "").localizedCaseInsensitiveContains(query) }, id: \.self) { i in
                        Button {
                            Task { _ = try? await link.call("launch", ["path": all[i]["path"] as? String ?? ""]); dismiss() }
                        } label: { GoRow(title: all[i]["name"] as? String ?? "", arrow: false) }.buttonStyle(.rowPress)
                    }
                }
            }
            .task {
                if let d = try? await link.call("runningApps") { running = d["apps"] as? [[String: Any]] ?? [] }
                if let d = try? await link.call("launchables") { all = d["apps"] as? [[String: Any]] ?? [] }
            }
        }
    }
}

/// A control floating over the computer's picture.
private struct OverPicture: ViewModifier {
    func body(content: Content) -> some View {
        let t = Skins.tokens, r = min(22, t.radius)
        content.background(t.surface.opacity(0.94), in: RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(t.line, lineWidth: max(1, t.border)))
    }
}

// MARK: - Multi-touch input surface (UIKit for precise, immediate gestures)

struct InputSurfaceView: UIViewRepresentable {
    enum Mode { case trackpad, touch }
    let mode: Mode
    let sensitivity: Double
    let mods: () -> [String]
    let send: ([[String: Any]]) -> Void
    let normalize: (CGPoint) -> CGPoint?
    let pinch: ((CGFloat, CGPoint, Bool) -> Void)?
    let tapChrome: () -> Void
    var displaySwipe: ((Int) -> Void)? = nil

    func makeUIView(context: Context) -> InputSurface { InputSurface() }
    func updateUIView(_ v: InputSurface, context: Context) {
        v.mode = mode
        v.sensitivity = CGFloat(sensitivity)
        v.mods = mods
        v.send = send
        v.normalize = normalize
        v.onPinch = pinch
        v.onThreeTap = tapChrome
        v.onDisplaySwipe = displaySwipe
    }
}

/// The computer's "ctx" push: whether the pointer is over something that scrolls (a web page, a list).
struct ScrollCtx: Equatable {
    var scrollable: Bool
    var app: String
    var browser: Bool

    init?(_ b: [String: Any]) {
        guard let s = b["scrollable"] as? Bool else { return nil }
        scrollable = s
        app = String((b["app"] as? String ?? "").prefix(40))
        browser = b["browser"] as? Bool ?? false
    }

    /// Settings › Smart scrolling (on unless turned off).
    static var smart: Bool { UserDefaults.standard.object(forKey: "remote.smartScroll") as? Bool ?? true }
}

/// A fling's glide after the fingers lift: the speed eases out by `decay` every 60th of a second.
struct ScrollGlide {
    static let decay = 0.95
    static let minFling = 150.0      // px/s: a slower lift doesn't drift
    static let stopBelow = 20.0      // px/s: slower than this, the glide is over
    static let maxSpeed = 9000.0
    private(set) var vx = 0.0, vy = 0.0
    var active: Bool { hypot(vx, vy) >= Self.stopBelow }

    /// Starts a glide at the lift speed (px/s); false when too slow to bother.
    mutating func start(vx: Double, vy: Double) -> Bool {
        let s = hypot(vx, vy)
        guard s >= Self.minFling, s.isFinite else { stop(); return false }
        let k = min(1, Self.maxSpeed / s)
        self.vx = vx * k; self.vy = vy * k
        return true
    }

    /// Moves on by dt seconds and returns how far it went.
    mutating func step(_ dt: Double) -> (dx: Double, dy: Double) {
        let d = (dx: vx * dt, dy: vy * dt)
        let f = pow(Self.decay, dt * 60)
        vx *= f; vy *= f
        return d
    }

    mutating func stop() { vx = 0; vy = 0 }
}

final class InputSurface: UIView, UIGestureRecognizerDelegate {
    var mode: InputSurfaceView.Mode = .trackpad
    var sensitivity: CGFloat = 1.6
    var mods: () -> [String] = { [] }
    var send: ([[String: Any]]) -> Void = { _ in }
    var normalize: (CGPoint) -> CGPoint? = { _ in nil }
    var onPinch: ((CGFloat, CGPoint, Bool) -> Void)?
    var onThreeTap: () -> Void = {}

    private let tick = UIImpactFeedbackGenerator(style: .light)
    private let thunk = UIImpactFeedbackGenerator(style: .medium)
    private var holdLast: CGPoint = .zero
    private var fingerScrolls = false, holdDrags = false
    /// Finger mode over something the computer says scrolls, with Smart scrolling on.
    private var smartScroll: Bool { mode == .touch && ScrollCtx.smart && RemoteFrames.shared.scrollCtx?.scrollable == true }
    private var pinchLast: CGPoint = .zero
    /// Two fingers either scroll or zoom, never both: whichever the fingers clearly start doing (a 14-point slide or a
    /// 10% pinch) wins until they lift. Both at once zoomed the page while scrolling it.
    private enum TwoFinger { case scroll, zoom }
    private var twoLock: TwoFinger?
    private var twoSlide: CGFloat = 0, twoPinch: CGFloat = 1
    private weak var pan2G: UIPanGestureRecognizer?, pinchG: UIPinchGestureRecognizer?
    private func twoDone() {
        let idle: (UIGestureRecognizer?) -> Bool = { g in [.possible, .ended, .cancelled, .failed].contains(g?.state ?? .possible) }
        if idle(pan2G) && idle(pinchG) { twoLock = nil; twoSlide = 0; twoPinch = 1 }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true

        let pan1 = UIPanGestureRecognizer(target: self, action: #selector(pan1(_:)))
        pan1.maximumNumberOfTouches = 1
        let pan2 = UIPanGestureRecognizer(target: self, action: #selector(pan2(_:)))
        pan2.minimumNumberOfTouches = 2; pan2.maximumNumberOfTouches = 2
        let tap1 = UITapGestureRecognizer(target: self, action: #selector(tap1(_:)))
        let tap2 = UITapGestureRecognizer(target: self, action: #selector(tap2(_:)))
        tap2.numberOfTouchesRequired = 2
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(hold(_:)))
        hold.minimumPressDuration = 0.28
        hold.allowableMovement = 12
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
        pan1.require(toFail: hold)
        tap1.require(toFail: tap2)
        var swipes: [UIGestureRecognizer] = []
        for (fingers, dirs) in [(3, [UISwipeGestureRecognizer.Direction.up, .down, .left, .right]), (4, [.down, .up, .left, .right])] {
            for d in dirs {
                let sw = UISwipeGestureRecognizer(target: self, action: #selector(swipe(_:)))
                sw.numberOfTouchesRequired = fingers
                sw.direction = d
                swipes.append(sw)
            }
        }
        pan2G = pan2; pinchG = pinch
        for g in [pan1, pan2, tap1, tap2, hold, pinch] + swipes { g.delegate = self; addGestureRecognizer(g) }
        tick.prepare()
    }

    required init?(coder: NSCoder) { fatalError() }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        (g is UIPinchGestureRecognizer && other is UIPanGestureRecognizer) || (other is UIPinchGestureRecognizer && g is UIPanGestureRecognizer)
    }

    private func absMove(_ p: CGPoint) -> [String: Any]? {
        guard let n = normalize(p) else { return nil }
        return ["k": "move", "x": Double(n.x), "y": Double(n.y)]
    }

    /// Trackpad acceleration: slow moves are precise, fast flicks cross the screen.
    private func accel(_ v: CGPoint) -> CGFloat {
        let speed = hypot(v.x, v.y)
        return sensitivity * (0.6 + min(speed / 700, 2.4))
    }

    @objc private func pan1(_ g: UIPanGestureRecognizer) {
        switch mode {
        case .trackpad:
            let t = g.translation(in: self)
            g.setTranslation(.zero, in: self)
            let a = accel(g.velocity(in: self))
            if t != .zero { send([["k": "moveBy", "dx": Double(t.x * a), "dy": Double(t.y * a)]]) }
        case .touch:
            // over a page that scrolls, one finger scrolls it (hold, then drag still selects)
            if g.state == .began { fingerScrolls = smartScroll }
            if fingerScrolls { scroll(g); return }
            let p = g.location(in: self)
            switch g.state {
            case .began:
                if let m = absMove(p) { send([m, ["k": "down", "b": "left", "mods": mods()]]) }
            case .changed:
                if let m = absMove(p) { send([m]) }
            default:
                send([["k": "up", "b": "left"]])
            }
        }
    }

    @objc private func pan2(_ g: UIPanGestureRecognizer) {
        defer { if [.ended, .cancelled, .failed].contains(g.state) { twoDone() } }
        switch twoLock {
        case .zoom: return
        case .scroll: scroll(g)
        case nil:
            guard g.state == .changed else { return }
            let t = g.translation(in: self)            // not reset yet: it builds up until one side wins
            twoSlide = hypot(t.x, t.y)
            guard twoSlide > 14 else { return }
            twoLock = .scroll
            scroll(g, as: .began)
        }
    }

    // MARK: Scrolling like a trackpad: one send per frame with phases, then a glide after a fling

    private var scrollLink: CADisplayLink?
    private var scrollPending = CGPoint.zero
    private var scrollPhase: String?          // "began" until the first frame goes out, then "changed"; nil when no fingers
    private var glide = ScrollGlide()
    private var gliding = false, glideBegun = false
    private var lastFrame: CFTimeInterval = 0

    private func scroll(_ g: UIPanGestureRecognizer, as state: UIGestureRecognizer.State? = nil) {
        let t = g.translation(in: self)
        g.setTranslation(.zero, in: self)
        switch state ?? g.state {
        case .began:
            endGlide()
            scrollPending = CGPoint(x: t.x * 2, y: t.y * 2)
            scrollPhase = "began"
            startScrollLink()
        case .changed:
            scrollPending.x += t.x * 2; scrollPending.y += t.y * 2
        default:
            guard scrollPhase != nil else { return }
            scrollPending.x += t.x * 2; scrollPending.y += t.y * 2
            flushScroll()
            let done = g.state == .ended
            send([["k": "scroll", "dx": 0.0, "dy": 0.0, "ph": done ? "ended" : "cancelled"]])
            scrollPhase = nil
            let v = g.velocity(in: self)
            if done, !UIAccessibility.isReduceMotionEnabled, glide.start(vx: Double(v.x * 2), vy: Double(v.y * 2)) {
                gliding = true; glideBegun = false
                startScrollLink()
            } else { stopScrollLink() }
        }
    }

    private func flushScroll() {
        guard let ph = scrollPhase, ph == "began" || scrollPending != .zero else { return }
        send([["k": "scroll", "dx": Double(scrollPending.x), "dy": Double(scrollPending.y), "ph": ph]])
        scrollPending = .zero
        scrollPhase = "changed"
    }

    fileprivate func scrollFrame(_ l: CADisplayLink) {
        let dt = lastFrame > 0 ? min(l.timestamp - lastFrame, 0.05) : 1.0 / 60
        lastFrame = l.timestamp
        if scrollPhase != nil { flushScroll(); return }
        guard gliding else { stopScrollLink(); return }
        let d = glide.step(dt)
        guard glide.active else { endGlide(); return }
        send([["k": "scroll", "dx": d.dx, "dy": d.dy, "mph": glideBegun ? "continue" : "begin"]])
        glideBegun = true
    }

    /// Stops a glide where it is (a new touch catches it, like a trackpad).
    private func endGlide() {
        if gliding && glideBegun { send([["k": "scroll", "dx": 0.0, "dy": 0.0, "mph": "end"]]) }
        gliding = false; glideBegun = false
        glide.stop()
        if scrollPhase == nil { stopScrollLink() }
    }

    private final class LinkTarget: NSObject {
        weak var owner: InputSurface?
        init(_ o: InputSurface) { owner = o }
        @objc func tick(_ l: CADisplayLink) { owner?.scrollFrame(l) }
    }

    private func startScrollLink() {
        guard scrollLink == nil else { return }
        let l = CADisplayLink(target: LinkTarget(self), selector: #selector(LinkTarget.tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        scrollLink = l
        lastFrame = 0
    }

    private func stopScrollLink() { scrollLink?.invalidate(); scrollLink = nil }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if gliding { endGlide() }
        super.touchesBegan(touches, with: event)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { endGlide(); scrollPhase = nil; stopScrollLink() }
    }

    deinit { scrollLink?.invalidate() }

    @objc private func tap1(_ g: UITapGestureRecognizer) {
        tick.impactOccurred()
        var ev: [[String: Any]] = []
        if mode == .touch, let m = absMove(g.location(in: self)) { ev.append(m) }
        ev.append(["k": "click", "b": "left", "mods": mods()])
        send(ev)
    }

    @objc private func tap2(_ g: UITapGestureRecognizer) {
        thunk.impactOccurred()
        var ev: [[String: Any]] = []
        if mode == .touch, let m = absMove(g.location(in: self)) { ev.append(m) }
        ev.append(["k": "click", "b": "right", "mods": mods()])
        send(ev)
    }


    /// macOS trackpad gestures, sent as the shortcuts macOS maps them to.
    var onDisplaySwipe: ((Int) -> Void)?

    /// 3 = like a Mac trackpad. 4 = for phones with iOS Zoom on, which keeps three-finger gestures for itself.
    private var fingers: Int { UserDefaults.standard.object(forKey: "remote.fingers") as? Int ?? 3 }

    @objc private func swipe(_ g: UISwipeGestureRecognizer) {
        let n = g.numberOfTouchesRequired, sideways = g.direction == .left || g.direction == .right
        // the "other" count: with 3-finger gestures, four fingers sideways switches displays / down shows desktop
        if n != fingers {
            guard n == 4, fingers == 3 else { return }
            thunk.impactOccurred()
            if sideways { onDisplaySwipe?(g.direction == .left ? 1 : -1) }
            else if g.direction == .down { send([["k": "key", "key": "f11", "mods": []]]) }
            return
        }
        guard mode == .trackpad else { return }
        thunk.impactOccurred()
        let key: (String, [String])
        switch g.direction {
        case .up: key = ("up", ["ctrl"])                 // Mission Control
        case .down: key = ("down", ["ctrl"])             // App Exposé
        case .left: key = ("right", ["ctrl"])            // next Space
        default: key = ("left", ["ctrl"])                // previous Space
        }
        send([["k": "key", "key": key.0, "mods": key.1]])
    }

    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }   // no iOS undo HUD on 3-finger swipes
    private var zoomAcc: CGFloat = 1

    @objc private func hold(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: self)
        switch g.state {
        case .began:
            thunk.impactOccurred()
            holdLast = p
            holdDrags = smartScroll
            if holdDrags {
                // one finger scrolls here, so hold-then-drag is how you select or drag
                var ev: [[String: Any]] = []
                if let m = absMove(p) { ev.append(m) }
                ev.append(["k": "down", "b": "left", "mods": mods()])
                send(ev)
            } else if mode == .touch {
                // long press in touch mode = right click where you are
                var ev: [[String: Any]] = []
                if let m = absMove(p) { ev.append(m) }
                ev.append(["k": "click", "b": "right", "mods": mods()])
                send(ev)
            } else {
                send([["k": "down", "b": "left", "mods": mods()]])      // hold, then drag
            }
        case .changed:
            if holdDrags { if let m = absMove(p) { send([m]) }; return }
            guard mode == .trackpad else { return }
            let d = CGPoint(x: p.x - holdLast.x, y: p.y - holdLast.y)
            holdLast = p
            send([["k": "moveBy", "dx": Double(d.x * sensitivity * 1.2), "dy": Double(d.y * sensitivity * 1.2)]])
        default:
            if mode == .trackpad || holdDrags { send([["k": "up", "b": "left"]]) }
            holdDrags = false
        }
    }

    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        defer { if [.ended, .cancelled, .failed].contains(g.state) { twoDone() } }
        switch twoLock {
        case .scroll: g.scale = 1; return
        case .zoom: break
        case nil:
            guard g.state == .changed else { g.scale = 1; return }
            twoPinch *= g.scale; g.scale = 1
            guard abs(log(twoPinch)) > 0.1 else { return }
            twoLock = .zoom
            g.scale = twoPinch                         // the pinch so far still counts
            pinchLast = g.location(in: self)
        }
        guard let onPinch else {
            // on the trackpad: pinch zooms the Mac's front window (⌘+ / ⌘−), one step per 25% of pinch
            zoomAcc *= g.scale
            g.scale = 1
            if zoomAcc > 1.25 { send([["k": "key", "key": "=", "mods": ["cmd"]]]); zoomAcc = 1; tick.impactOccurred() }
            if zoomAcc < 0.8 { send([["k": "key", "key": "-", "mods": ["cmd"]]]); zoomAcc = 1; tick.impactOccurred() }
            if g.state == .ended { zoomAcc = 1 }
            return
        }
        guard g.numberOfTouches >= 2 || g.state == .ended else { return }
        let p = g.location(in: self)
        if g.state == .began { pinchLast = p }
        let t = CGPoint(x: p.x - pinchLast.x, y: p.y - pinchLast.y)
        pinchLast = p
        onPinch(g.scale, t, g.state == .ended)
        g.scale = 1
    }
}

// MARK: - Keyboard: the iPhone keyboard (and any hardware keyboard) typing straight into the Mac

struct KeyCapture: UIViewRepresentable {
    @Binding var active: Bool
    let send: ([[String: Any]]) -> Void
    let mods: () -> [String]

    func makeUIView(context: Context) -> KeyCaptureView {
        let v = KeyCaptureView()
        v.onResign = { DispatchQueue.main.async { active = false } }
        return v
    }

    func updateUIView(_ v: KeyCaptureView, context: Context) {
        v.send = send
        v.mods = mods
        if active && !v.isFirstResponder { DispatchQueue.main.async { v.becomeFirstResponder() } }
        if !active && v.isFirstResponder { DispatchQueue.main.async { _ = v.resignFirstResponder() } }
    }
}

final class KeyCaptureView: UIView, UIKeyInput {
    var send: ([[String: Any]]) -> Void = { _ in }
    var mods: () -> [String] = { [] }
    var onResign: () -> Void = {}

    /// Only for hardware keyboards: an empty input view, so no on-screen keyboard ever pops up for it.
    private let blank = UIView(frame: .zero)
    override var inputView: UIView? { blank }

    override init(frame: CGRect) {
        super.init(frame: frame)
        inputAssistantItem.leadingBarButtonGroups = []
        inputAssistantItem.trailingBarButtonGroups = []
    }
    required init?(coder: NSCoder) { fatalError() }

    override var canBecomeFirstResponder: Bool { true }
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }
    var hasText: Bool { true }

    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var keyboardAppearance: UIKeyboardAppearance = .dark
    var returnKeyType: UIReturnKeyType = .default

    private let tap = UIImpactFeedbackGenerator(style: .light)

    func insertText(_ text: String) {
        tap.impactOccurred(intensity: 0.6); tap.prepare()
        let m = mods()
        if !m.isEmpty, text.count == 1, text != "\n" {
            // a modifier is armed: ⌘ + "c" is a shortcut, not the letter c
            send([["k": "key", "key": text.lowercased(), "mods": m]])
        } else if text == "\n" {
            send([["k": "key", "key": "return", "mods": m]])
        } else {
            send([["k": "text", "s": text]])
        }
    }

    func deleteBackward() { tap.impactOccurred(intensity: 0.45); tap.prepare(); send([["k": "key", "key": "delete", "mods": mods()]]) }

    override func resignFirstResponder() -> Bool {
        let r = super.resignFirstResponder()
        onResign()
        return r
    }

    /// Hardware keyboards (Magic Keyboard, Duo keyboard case): arrows, escape and ⌘-shortcuts go straight through.
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var handled = false
        for p in presses {
            guard let k = p.key else { continue }
            var m: [String] = []
            if k.modifierFlags.contains(.command) { m.append("cmd") }
            if k.modifierFlags.contains(.alternate) { m.append("opt") }
            if k.modifierFlags.contains(.control) { m.append("ctrl") }
            if k.modifierFlags.contains(.shift) { m.append("shift") }
            let special: [UIKeyboardHIDUsage: String] = [
                .keyboardLeftArrow: "left", .keyboardRightArrow: "right", .keyboardUpArrow: "up", .keyboardDownArrow: "down",
                .keyboardEscape: "escape", .keyboardTab: "tab", .keyboardDeleteForward: "forwarddelete",
                .keyboardHome: "home", .keyboardEnd: "end", .keyboardPageUp: "pageup", .keyboardPageDown: "pagedown",
            ]
            if let name = special[k.keyCode] {
                send([["k": "key", "key": name, "mods": m]]); handled = true
            } else if m.contains("cmd") || m.contains("ctrl") || m.contains("opt") {
                let c = k.charactersIgnoringModifiers.lowercased()
                if !c.isEmpty { send([["k": "key", "key": c == " " ? "space" : c, "mods": m]]); handled = true }
            }
        }
        if !handled { super.pressesBegan(presses, with: event) }
    }
}


// MARK: - Swipe typing: the iPhone keyboard with QuickPath, autocorrect and predictions, mirrored live onto the Mac

/// The iPhone keyboard types into a little strip you can see; every change (a swiped word, an autocorrection,
/// a prediction, a backspace) is sent to the Mac as the difference, so the Mac's text always matches the strip.
struct SwipeTyper: View {
    @Binding var active: Bool
    let send: ([[String: Any]]) -> Void
    let mods: () -> [String]
    /// Switch to the full computer keyboard.
    var fullKeyboard: (() -> Void)? = nil
    /// Modifiers tapped on the strip: they ride along with the next key or text, then let go.
    @State private var sticky: Set<String> = []

    private var allMods: () -> [String] { { Array(Set(mods()).union(sticky)) } }

    private func sendClearing(_ ev: [[String: Any]]) {
        send(ev)
        if !sticky.isEmpty { DispatchQueue.main.async { sticky = [] } }
    }

    private func chip(_ label: String, _ spoken: String, on: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(); tap() } label: {
            let text = AnyView(Text(label).type(.subheadline).padding(.horizontal, 12).frame(minWidth: 48))
            Worn { $0.key(text, on: on, locked: false) }.fixedSize(horizontal: true, vertical: false).frame(height: 40)
        }
        .buttonStyle(PlainPress())
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Keys the iPhone keyboard doesn't have: Esc, Tab, the modifiers, and the arrows.
    private var extraKeys: some View {
        let pc = W.pc
        func key(_ k: String) { sendClearing([["k": "key", "key": k, "mods": allMods()]]) }
        func toggle(_ m: String) { if sticky.contains(m) { sticky.remove(m) } else { sticky.insert(m) } }
        let cmd = pc ? "win" : "cmd"
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(pc ? "Esc" : "esc", "Escape") { key("escape") }
                chip(pc ? "Tab" : "tab", "Tab") { key("tab") }
                chip(pc ? "Ctrl" : "⌃", "Control", on: sticky.contains("ctrl")) { toggle("ctrl") }
                chip(pc ? "Alt" : "⌥", pc ? "Alt" : "Option", on: sticky.contains("opt")) { toggle("opt") }
                chip(pc ? "Win" : "⌘", pc ? "Windows key" : "Command", on: sticky.contains(cmd)) { toggle(cmd) }
                chip("←", "Left arrow") { key("left") }
                chip("↑", "Up arrow") { key("up") }
                chip("↓", "Down arrow") { key("down") }
                chip("→", "Right arrow") { key("right") }
                chip(pc ? "Del" : "⌦", "Forward delete") { key("forwarddelete") }
                if let fullKeyboard { chip("⌨ All keys", "Use the full \(W.mac) keyboard") { fullKeyboard() } }
            }
        }
    }

    var body: some View {
        if active {
          VStack(spacing: 6) {
            extraKeys
            HStack(spacing: 8) {
                Icon("hand.draw").foregroundStyle(Color.phosphor)
                SwipeField(active: $active, send: { sendClearing($0) }, mods: allMods)
                    .frame(height: 34)
                Button { active = false } label: {
                    Icon("keyboard.chevron.compact.down").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(PlainPress()).foregroundStyle(Color.ink)
                .accessibilityLabel("Hide iPhone keyboard")
            }
            .padding(.leading, 12).padding(.trailing, 2).padding(.vertical, 1)
            .background(Color.glass700, in: RoundedRectangle(cornerRadius: min(12, Skins.tokens.radius), style: .continuous))
          }
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

private struct SwipeField: UIViewRepresentable {
    @Binding var active: Bool
    let send: ([[String: Any]]) -> Void
    let mods: () -> [String]

    func makeUIView(context: Context) -> MirrorField {
        let f = MirrorField()
        f.placeholder = "Type or swipe… it appears on the \(W.mac) as you go"
        f.textColor = UIColor(Skins.tokens.ink)
        f.tintColor = UIColor(Color.phosphor)
        f.font = .systemFont(ofSize: 17)
        // as wide as the page leaves it, however much is typed: it scrolls inside
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let pad = UIView(frame: CGRect(x: 0, y: 0, width: 8, height: 1))
        f.leftView = pad; f.leftViewMode = .always
        f.keyboardAppearance = .dark
        f.autocorrectionType = .default
        f.autocapitalizationType = .sentences
        f.spellCheckingType = .default
        f.smartQuotesType = .no          // the Mac gets plain quotes and dashes, like a real keyboard
        f.smartDashesType = .no
        f.returnKeyType = .default
        f.addTarget(f, action: #selector(MirrorField.changed), for: .editingChanged)
        f.delegate = f
        f.onDone = { DispatchQueue.main.async { active = false } }
        return f
    }

    func updateUIView(_ f: MirrorField, context: Context) {
        f.send = send
        f.mods = mods
        if active && !f.isFirstResponder { DispatchQueue.main.async { f.becomeFirstResponder() } }
    }
}

final class MirrorField: UITextField, UITextFieldDelegate {
    var send: ([[String: Any]]) -> Void = { _ in }
    var mods: () -> [String] = { [] }
    var onDone: () -> Void = {}
    private var sent = ""      // what the Mac has from this strip so far
    private let tap = UIImpactFeedbackGenerator(style: .light)
    private let thud = UIImpactFeedbackGenerator(style: .rigid)

    /// Every keystroke that leaves for the computer: a light tap you feel, and the strip's edge glows green for a
    /// moment, so you know it went even before the picture catches up (the screen is a video, a beat behind).
    private func felt(_ events: [[String: Any]]) {
        let deleting = events.contains { ($0["key"] as? String) == "delete" }
        let ret = events.contains { ($0["key"] as? String) == "return" }
        if ret { thud.impactOccurred(intensity: 0.8) } else { tap.impactOccurred(intensity: deleting ? 0.45 : 0.6) }
        tap.prepare(); thud.prepare()
        layer.removeAnimation(forKey: "sent")
        let a = CABasicAnimation(keyPath: "borderColor")
        a.fromValue = UIColor(Color.phosphor).cgColor
        a.toValue = UIColor.clear.cgColor
        a.duration = ret ? 0.5 : 0.28
        layer.add(a, forKey: "sent")
        send(events)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        layer.borderWidth = 1.5
        layer.cornerRadius = 8
        layer.borderColor = UIColor.clear.cgColor
        tap.prepare(); thud.prepare()
    }

    @objc func changed() {
        let now = text ?? ""
        let m = mods()
        if !m.isEmpty, now.count == sent.count + 1, now.hasPrefix(sent), let c = now.last {
            // a modifier is armed: ⌘ + c is a shortcut, not the letter
            felt([["k": "key", "key": String(c).lowercased(), "mods": m]])
            text = sent
            return
        }
        // common start, then backspace what changed and type the new ending
        let a = Array(sent), b = Array(now)
        var i = 0
        while i < a.count && i < b.count && a[i] == b[i] { i += 1 }
        var events: [[String: Any]] = Array(repeating: ["k": "key", "key": "delete", "mods": [String]()], count: a.count - i)
        if i < b.count { events.append(["k": "text", "s": String(b[i...])]) }
        if !events.isEmpty { felt(events) }
        sent = now
        // keep the strip short: once a sentence is long, start fresh (the Mac keeps everything)
        if now.count > 160, now.hasSuffix(" ") { text = ""; sent = "" }
    }

    func textFieldShouldReturn(_ f: UITextField) -> Bool {
        felt([["k": "key", "key": "return", "mods": mods()]])
        text = ""; sent = ""
        return false
    }

    /// Backspace on an empty strip still deletes on the Mac.
    override func deleteBackward() {
        if (text ?? "").isEmpty { felt([["k": "key", "key": "delete", "mods": mods()]]); return }
        super.deleteBackward()
    }

    override func resignFirstResponder() -> Bool {
        let r = super.resignFirstResponder()
        text = ""; sent = ""
        onDone()
        return r
    }

    /// Hardware keyboards: arrows, escape, tab and shortcuts go straight to the Mac.
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var handled = false
        for p in presses {
            guard let k = p.key else { continue }
            var m: [String] = []
            if k.modifierFlags.contains(.command) { m.append("cmd") }
            if k.modifierFlags.contains(.alternate) { m.append("opt") }
            if k.modifierFlags.contains(.control) { m.append("ctrl") }
            if k.modifierFlags.contains(.shift) { m.append("shift") }
            let special: [UIKeyboardHIDUsage: String] = [
                .keyboardLeftArrow: "left", .keyboardRightArrow: "right", .keyboardUpArrow: "up", .keyboardDownArrow: "down",
                .keyboardEscape: "escape", .keyboardTab: "tab", .keyboardDeleteForward: "forwarddelete",
                .keyboardHome: "home", .keyboardEnd: "end", .keyboardPageUp: "pageup", .keyboardPageDown: "pagedown",
            ]
            if let name = special[k.keyCode] {
                send([["k": "key", "key": name, "mods": m]]); handled = true
            } else if m.contains("cmd") || m.contains("ctrl") || m.contains("opt") {
                let c = k.charactersIgnoringModifiers.lowercased()
                if !c.isEmpty { send([["k": "key", "key": c == " " ? "space" : c, "mods": m]]); handled = true }
            }
        }
        if !handled { super.pressesBegan(presses, with: event) }
    }
}

/// A message that goes away with a flick in any direction, and springs back when you change your mind.
struct SwipeAway: ViewModifier {
    let gone: () -> Void
    @State private var at: CGSize = .zero
    func body(content: Content) -> some View {
        content.offset(at).opacity(1 - min(0.6, hypot(at.width, at.height) / 300)).gesture(DragGesture(minimumDistance: 8).onChanged { at = $0.translation }.onEnded { d in
            if hypot(d.translation.width, d.translation.height) > 60 || hypot(d.predictedEndTranslation.width, d.predictedEndTranslation.height) > 160 { gone() } else { withAnimation(.snappy) { at = .zero } }
        })
    }
}

/// The sample has no screen to send: a still picture of one, and what you'd be looking at.
private struct SampleDesk: View {
    var small = false
    let close: () -> Void
    var body: some View {
        VStack(spacing: small ? 6 : 16) {
            Canvas { g, size in
                func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ c: Color, _ k: Double = 0.012) {
                    g.fill(Path(roundedRect: CGRect(x: x * size.width, y: y * size.height, width: w * size.width, height: h * size.height), cornerRadius: k * size.width), with: .color(c))
                }
                let green = Color(red: 0.17, green: 0.8, blue: 0.61), amber = Color(red: 0.95, green: 0.7, blue: 0.24), coral = Color(red: 0.73, green: 0.23, blue: 0.11)
                g.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 0.02 * size.width),
                       with: .linearGradient(Gradient(colors: [Color(red: 0.04, green: 0.45, blue: 0.34), Color(red: 0.07, green: 0.2, blue: 0.29)]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                r(0, 0, 1, 0.045, .black.opacity(0.33), 0)
                r(0.10, 0.13, 0.52, 0.60, Color(white: 0.97)); r(0.10, 0.13, 0.14, 0.60, Color(white: 0.89))
                for (i, c) in [coral, amber, green].enumerated() { r(0.113 + Double(i) * 0.022, 0.16, 0.014, 0.0215, c, 0.007) }
                for i in 0..<6 {
                    let y = 0.22 + Double(i) * 0.08
                    r(0.27, y, 0.03, 0.045, Color(red: 0.61, green: 0.77, blue: 0.72), 0.005)
                    r(0.315, y + 0.012, 0.16 + Double(i % 3) * 0.04, 0.02, Color(white: 0.74), 0.004)
                }
                for i in 0..<5 { r(0.12, 0.24 + Double(i) * 0.07, 0.09, 0.018, Color(white: 0.72), 0.004) }
                r(0.46, 0.32, 0.44, 0.48, Color(red: 0.08, green: 0.13, blue: 0.11))
                for i in 0..<7 { r(0.49, 0.39 + Double(i) * 0.05, 0.10 + Double((i * 5) % 7) * 0.035, 0.018, i % 3 == 0 ? green : Color(white: 0.38), 0.004) }
                r(0.27, 0.875, 0.46, 0.095, .white.opacity(0.4), 0.02)
                for i in 0..<8 { r(0.285 + Double(i) * 0.055, 0.892, 0.042, 0.06, [amber, Color.white, green, Color(red: 0.5, green: 0.71, blue: 0.84)][i % 4], 0.009) }
            }
            .aspectRatio(1.54, contentMode: .fit).frame(maxWidth: 640).accessibilityLabel("A picture of a computer's screen")
            Text(small ? "A sample picture. Your own computer's screen goes here." : "This is a sample picture. With your own computer, its real screen is here, and your finger is the mouse.").type(small ? .footnote : .body).multilineTextAlignment(.center)
            if !small { Button("Close", action: close).buttonStyle(MainButton(kind: .soft, wide: false)) }
        }
        .foregroundStyle(.white).padding(small ? 8 : 16)
    }
}
