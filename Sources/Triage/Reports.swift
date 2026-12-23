import SwiftUI
import AppKit
import IOKit
import CoreAudio
import CoreMediaIO

// MARK: - Tools that are a report
//
// GPU, fans, and sensors; the camera and mic; crashes; and browsers each boil down to the same shape: a headline, then
// sections of rows, some with a button. The Mac draws it here, and the phones draw the very same rows from the wire
// (toolReport), so a new one of these needs nothing new on the phone. Windows: Triage.Core/Tools/Reports.cs.

struct Report {
    enum Tone: String { case ok, warn, bad, plain }
    struct Act { var id: String, label: String, ask: String, danger = false }
    /// A choice on a row: "Over 90%". Picking an option runs it like a button.
    struct Choice { var id: String, label: String }
    struct Pick { var label: String, value: String, options: [Choice] }
    struct Row: Identifiable {
        var id: String, title: String
        var sub = "", value = ""
        var bar: Double? = nil
        var tone = Tone.plain
        var act: Act? = nil
        var on: Bool? = nil, flip = ""          // a switch, and what flipping it runs
        var picks: [Pick] = []
    }
    struct Section: Identifiable { var id: String { title }; var title: String, note = "", rows: [Row] = [] }

    var headline = "", tone = Tone.ok
    var live = 0.0                       // seconds between readings; 0: only when asked
    var sections: [Section] = []

    var wire: [String: Any] {
        ["headline": headline, "tone": tone.rawValue, "live": live, "sections": sections.map { s -> [String: Any] in
            ["title": s.title, "note": s.note, "rows": s.rows.prefix(200).map { r -> [String: Any] in
                var d: [String: Any] = ["id": r.id, "title": r.title, "sub": r.sub, "value": r.value, "tone": r.tone.rawValue]
                if let b = r.bar, b.isFinite { d["bar"] = min(max(b, 0), 1) }
                if let a = r.act { d["act"] = ["id": a.id, "label": a.label, "ask": a.ask, "danger": a.danger] as [String: Any] }
                if let on = r.on { d["on"] = on; d["flip"] = r.flip }
                if !r.picks.isEmpty { d["picks"] = r.picks.map { p -> [String: Any] in ["label": p.label, "value": p.value, "options": p.options.map { ["id": $0.id, "label": $0.label] }] } }
                return d
            }]
        }]
    }
}

struct ReportError: LocalizedError { var errorDescription: String? }

/// Main thread only; the readings themselves happen on `queue`.
final class ReportHub: ObservableObject {
    static let shared = ReportHub()
    static let ids: Set<String> = ["sensors", "privacy", "crashes", "browsers", "alerts"]
    @Published private(set) var reports: [String: Report] = [:]
    @Published private(set) var busy: Set<String> = []
    private var waiting: [String: [(Report) -> Void]] = [:]
    // readings and scans apart, so a long browser scan never holds up a temperature
    private let quick = DispatchQueue(label: "triage.reports", qos: .userInitiated)
    private let slow = DispatchQueue(label: "triage.reports.slow", qos: .utility)

    func load(_ id: String, then: ((Report) -> Void)? = nil) {
        guard Self.ids.contains(id) else { return }
        if id == "alerts" { let r = Watch.shared.report(); reports[id] = r; then?(r); return }      // nothing to go and read
        if let then { waiting[id, default: []].append(then) }
        guard busy.insert(id).inserted else { return }
        (id == "browsers" || id == "crashes" ? slow : quick).async {
            let r = Self.build(id)
            DispatchQueue.main.async { [self] in
                reports[id] = r
                busy.remove(id)
                let w = waiting.removeValue(forKey: id) ?? []
                w.forEach { $0(r) }
            }
        }
    }

    /// Runs a row's button. The id is looked up in what the report itself offers: it never names a path to touch.
    func act(_ tool: String, _ id: String, then: @escaping (Result<String, Error>) -> Void) {
        if tool == "alerts" { let r = Result { try Watch.shared.act(id) }; load(tool); then(r); return }
        slow.async {
            let r = Result { () throws -> String in
                guard tool == "browsers" else { throw ReportError(errorDescription: "That isn't something Triage can do") }
                return try Browsers.act(id)
            }
            DispatchQueue.main.async { self.load(tool); then(r) }
        }
    }

    private static func build(_ id: String) -> Report {
        switch id {
        case "sensors": return Sensors.shared.report()
        case "privacy": return PrivacyWatch.shared.report()
        case "crashes": return Crashes.report()
        default: return Browsers.report()
        }
    }
}

// MARK: - GPU, fans, and sensors

final class Sensors {
    static let shared = Sensors()
    private var gpuBefore: [String: (at: Double, ns: Double)] = [:]
    private let smc = SMC()
    private let hid = HIDTemps()

    struct GPU { var name: String, load: Double?, memory: Double?, cores: Int?, apps: [(name: String, share: Double)] }

    func gpus() -> [GPU] {
        var out: [GPU] = []
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        let now = ProcessInfo.processInfo.systemUptime
        var seen: [String: (at: Double, ns: Double)] = [:]
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            guard let p = Self.props(s) else { continue }
            let perf = p["PerformanceStatistics"] as? [String: Any] ?? [:]
            func num(_ k: String...) -> Double? { k.lazy.compactMap { (perf[$0] as? NSNumber)?.doubleValue }.first }
            var name = p["model"] as? String ?? (p["model"] as? Data).flatMap { String(data: $0, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters) } ?? ""
            if name.isEmpty { name = "Graphics" }
            // each app's time on the graphics chip, from the connections it holds to it
            var apps: [String: Double] = [:]
            var kids: io_iterator_t = 0
            if IORegistryEntryGetChildIterator(s, kIOServicePlane, &kids) == KERN_SUCCESS {
                while case let c = IOIteratorNext(kids), c != 0 {
                    defer { IOObjectRelease(c) }
                    guard let q = Self.props(c), let who = q["IOUserClientCreator"] as? String, let use = q["AppUsage"] as? [[String: Any]] else { continue }
                    let ns = use.reduce(0.0) { $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.doubleValue ?? 0) }
                    var entry: UInt64 = 0
                    IORegistryEntryGetRegistryEntryID(c, &entry)
                    let key = "\(entry)"
                    seen[key] = (now, ns)
                    guard let b = gpuBefore[key], now > b.at, ns > b.ns else { continue }
                    apps[Self.appName(who), default: 0] += (ns - b.ns) / 1e9 / (now - b.at)
                }
                IOObjectRelease(kids)
            }
            out.append(GPU(name: name, load: num("Device Utilization %", "GPU Activity(%)").map { $0 / 100 },
                           memory: num("In use system memory", "vramUsedBytes"), cores: (p["gpu-core-count"] as? NSNumber)?.intValue,
                           apps: apps.map { (name: $0.key, share: min($0.value, 1)) }.filter { $0.share >= 0.005 }.sorted { $0.share > $1.share }))
        }
        gpuBefore = seen
        return out
    }

    /// "pid 512, Google Chrome He" → the app people know (the system cuts the name short, so ask by number first).
    private static func appName(_ who: String) -> String {
        let parts = who.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let short = parts.count > 1 ? parts[1] : who
        if let pid = Int32(parts[0].replacingOccurrences(of: "pid ", with: "")), let n = NSRunningApplication(processIdentifier: pid)?.localizedName { return n }
        return short == "WindowServer" ? "Drawing the screen" : short
    }

    private static func props(_ s: io_registry_entry_t) -> [String: Any]? {
        var d: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(s, &d, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return nil }
        return d?.takeRetainedValue() as? [String: Any]
    }

    func report() -> Report {
        var r = Report(live: 2)
        let g = gpus()
        for (i, x) in g.enumerated() {
            var rows: [Report.Row] = []
            if let l = x.load { rows.append(.init(id: "load\(i)", title: "Usage", value: Fmt.pct(l * 100), bar: l, tone: l > 0.9 ? .warn : .plain)) }
            if let m = x.memory { rows.append(.init(id: "mem\(i)", title: "Memory in use", sub: "Shared with the rest of the Mac", value: Fmt.mem(UInt64(max(m, 0))))) }
            for a in x.apps.prefix(6) { rows.append(.init(id: "app\(i)\(a.name)", title: a.name, sub: "Graphics time", value: Fmt.pct(a.share * 100), bar: a.share)) }
            r.sections.append(.init(title: x.name + (x.cores.map { " · \($0) cores" } ?? ""), rows: rows))
        }
        let fans = smc.fans()
        r.sections.append(.init(title: "Fans", note: fans.isEmpty ? "This Mac has no fans, or doesn't report them." : "Read only. macOS decides how fast they spin.",
                                rows: fans.enumerated().map { i, f in
            let span = f.max > f.min ? (f.now - f.min) / (f.max - f.min) : 0
            return .init(id: "fan\(i)", title: fans.count > 1 ? (i == 0 ? "Left fan" : i == 1 ? "Right fan" : "Fan \(i + 1)") : "Fan",
                         sub: f.now < 1 ? "Off: the Mac is cool enough without it" : "\(Int(f.min)) to \(Int(f.max)) rpm", value: "\(Int(f.now)) rpm", bar: span, tone: span > 0.85 ? .warn : .plain)
        }))
        let temps = temperatures()
        r.sections.append(.init(title: "Temperatures", note: temps.isEmpty ? "This Mac didn't report any temperatures." : "Chips slow themselves down around 100 °C, so brief peaks in the 90s are normal under load.",
                                rows: temps.map { t in
            .init(id: "t" + t.name, title: t.name, value: "\(Int(t.c.rounded())) °C", bar: t.c / 110, tone: t.c >= t.hot ? .bad : t.c >= t.warm ? .warn : .plain)
        }))
        if let hot = temps.first(where: { $0.c >= $0.hot }) { r.tone = .bad; r.headline = "\(hot.name) is running hot at \(Int(hot.c.rounded())) °C" }
        else if let l = g.compactMap(\.load).max(), l > 0.9 { r.tone = .warn; r.headline = "The graphics chip is flat out" }
        else if let t = temps.first { r.headline = "Running fine. \(t.name) is at \(Int(t.c.rounded())) °C" }
        else { r.headline = "Running fine" }
        return r
    }

    struct Temp { var name: String, c: Double, warm: Double, hot: Double }

    func temperatures() -> [Temp] {
        let all = hid.read()
        func top(_ match: (String) -> Bool) -> Double? { all.filter { match($0.name.lowercased()) && $0.c > 5 && $0.c < 130 }.map(\.c).max() }
        var out: [Temp] = []
        if let c = top({ $0.contains("acc mtr") || $0.contains("tdie") || $0.contains("soc mtr") }) ?? smc.temp(["TC0P", "TC0D", "TC0E", "TC0F"]) { out.append(.init(name: "Processor", c: c, warm: 90, hot: 103)) }
        if let c = top({ $0.contains("gpu mtr") }) ?? smc.temp(["TG0P", "TG0D"]) { out.append(.init(name: "Graphics", c: c, warm: 90, hot: 103)) }
        if let c = top({ $0.contains("nand") }) { out.append(.init(name: "Drive", c: c, warm: 65, hot: 80)) }
        if let c = top({ $0.contains("gas gauge") || $0.contains("battery") }) ?? smc.temp(["TB0T"]) { out.append(.init(name: "Battery", c: c, warm: 40, hot: 48)) }
        return out
    }
}

/// Temperatures on Apple silicon. macOS has no public way to read them, so this asks IOKit for the same calls its own
/// tools use, by name: if a future macOS drops one, there's simply nothing to show.
private final class HIDTemps {
    private typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias Match = @convention(c) (AnyObject, CFDictionary) -> Int32
    private typealias Services = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
    private typealias Prop = @convention(c) (AnyObject, CFString) -> Unmanaged<AnyObject>?
    private typealias Event = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias Value = @convention(c) (AnyObject, Int32) -> Double
    private let client: AnyObject?, services: Services?, prop: Prop?, event: Event?, value: Value?

    init() {
        func f<T>(_ n: String, _: T.Type) -> T? { dlsym(UnsafeMutableRawPointer(bitPattern: -2), n).map { unsafeBitCast($0, to: T.self) } }
        services = f("IOHIDEventSystemClientCopyServices", Services.self)
        prop = f("IOHIDServiceClientCopyProperty", Prop.self)
        event = f("IOHIDServiceClientCopyEvent", Event.self)
        value = f("IOHIDEventGetFloatValue", Value.self)
        let c = f("IOHIDEventSystemClientCreate", Create.self)?(kCFAllocatorDefault)?.takeRetainedValue()
        if let c, let m = f("IOHIDEventSystemClientSetMatching", Match.self) { _ = m(c, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary) }
        client = c
    }

    func read() -> [(name: String, c: Double)] {
        guard let client, let services, let prop, let event, let value, let list = services(client)?.takeRetainedValue() as? [AnyObject] else { return [] }
        return list.compactMap { s in
            guard let n = prop(s, "Product" as CFString)?.takeRetainedValue() as? String, let e = event(s, 15, 0, 0)?.takeRetainedValue() else { return nil }
            return (n, value(e, 15 << 16))
        }
    }
}

/// The Mac's fan and power controller. Reads only.
private final class SMC {
    private var conn: io_connect_t = 0
    init() {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard s != 0 else { return }
        if IOServiceOpen(s, mach_task_self_, 0, &conn) != KERN_SUCCESS { conn = 0 }
        IOObjectRelease(s)
    }

    /// One 80-byte question and answer (SMCParamStruct): key at 0, size at 28, type at 32, result at 40, command at 42, bytes at 48.
    private func ask(_ i: [UInt8]) -> [UInt8]? {
        guard conn != 0 else { return nil }
        var o = [UInt8](repeating: 0, count: 80), n = 80
        guard IOConnectCallStructMethod(conn, 2, i, 80, &o, &n) == KERN_SUCCESS, o[40] == 0 else { return nil }
        return o
    }
    private static func put(_ v: UInt32, _ b: inout [UInt8], _ at: Int) { withUnsafeBytes(of: v) { for (k, x) in $0.enumerated() { b[at + k] = x } } }
    private static func get(_ b: [UInt8], _ at: Int) -> UInt32 { (0..<4).reduce(0) { $0 | UInt32(b[at + $1]) << (8 * UInt32($1)) } }

    func number(_ key: String) -> Double? {
        let k = key.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        var i = [UInt8](repeating: 0, count: 80)
        Self.put(k, &i, 0); i[42] = 9
        guard let info = ask(i) else { return nil }
        let size = Int(Self.get(info, 28)), type = Self.get(info, 32)
        guard size > 0, size <= 32 else { return nil }
        i = [UInt8](repeating: 0, count: 80)
        Self.put(k, &i, 0); Self.put(UInt32(size), &i, 28); i[42] = 5
        guard let o = ask(i) else { return nil }
        let b = Array(o[48..<48 + size])
        let t = String(decoding: [UInt8(type >> 24 & 255), UInt8(type >> 16 & 255), UInt8(type >> 8 & 255), UInt8(type & 255)], as: UTF8.self)
        switch t {
        case "flt " where size == 4: return Double(Float(bitPattern: Self.get(b, 0)))
        case "fpe2" where size == 2: return Double(UInt16(b[0]) << 8 | UInt16(b[1])) / 4
        case "sp78" where size == 2: return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
        case "ui8 ": return Double(b[0])
        default: return nil
        }
    }

    func fans() -> [(now: Double, min: Double, max: Double)] {
        guard let n = number("FNum"), n >= 1 else { return [] }
        return (0..<min(Int(n), 8)).compactMap { i in number("F\(i)Ac").map { ($0, number("F\(i)Mn") ?? 0, number("F\(i)Mx") ?? 0) } }
    }
    func temp(_ keys: [String]) -> Double? { keys.lazy.compactMap { self.number($0) }.first { $0 > 5 && $0 < 130 } }
}

// MARK: - The camera and mic

/// Who has the camera or mic on, and who had it. Looks every few seconds while Triage runs and keeps the last 300 times.
/// Only the app and the times: never any sound or picture.
final class PrivacyWatch {
    static let shared = PrivacyWatch()
    struct Use: Codable { var kind: String, app: String, start: Double, end: Double? }
    private let q = DispatchQueue(label: "triage.privacy", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var log: [Use] = []
    private var cameraApp: String?
    private static let file = Shell.supportDir.appendingPathComponent("camera-mic.json")

    func start() {
        q.async { [self] in
            guard timer == nil else { return }
            log = (try? JSONDecoder().decode([Use].self, from: Data(contentsOf: Self.file))) ?? []
            // anything still "on" from before Triage last quit: nobody saw it end
            for i in log.indices where log[i].end == nil { log[i].end = log[i].start }
            let t = DispatchSource.makeTimerSource(queue: q)
            t.schedule(deadline: .now() + 2, repeating: 5, leeway: .seconds(1))
            t.setEventHandler { [weak self] in self?.look() }
            t.resume()
            timer = t
        }
    }

    private func look() {
        var on: [(String, String)] = Self.micApps().map { ("mic", $0) }
        if Self.cameraOn() {
            if cameraApp == nil { cameraApp = Self.lastCameraApp() ?? "An app" }
            on.append(("camera", cameraApp!))
        } else { cameraApp = nil }
        let now = Date().timeIntervalSince1970
        var changed = false
        for i in log.indices where log[i].end == nil && !on.contains(where: { $0.0 == log[i].kind && $0.1 == log[i].app }) { log[i].end = now; changed = true }
        for (k, a) in on where !log.contains(where: { $0.end == nil && $0.kind == k && $0.app == a }) { log.append(Use(kind: k, app: a, start: now, end: nil)); changed = true }
        guard changed else { return }
        if log.count > 300 { log.removeFirst(log.count - 300) }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(log) { try? d.write(to: Self.file, options: .atomic) }
    }

    private static func cc(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }

    /// Every app recording sound right now (macOS 14.2 and later say which).
    private static func micApps() -> [String] {
        var a = AudioObjectPropertyAddress(mSelector: cc("prs#"), mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / 4)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &ids) == noErr else { return [] }
        var out = Set<String>()
        for id in ids {
            guard u32(id, "piri") == 1 else { continue }
            var b = AudioObjectPropertyAddress(mSelector: cc("pbid"), mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
            var s: Unmanaged<CFString>?; var n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            let ok = AudioObjectGetPropertyData(id, &b, 0, nil, &n, &s) == noErr
            let bundle = ok ? (s?.takeRetainedValue() as String? ?? "") : ""
            // macOS itself listening for "Siri" isn't news
            if ["corespeech", "com.apple.siri", "assistantd", "coreaudiod"].contains(where: { bundle.lowercased().contains($0) }) { continue }
            let pid = u32(id, "ppid").map { pid_t(bitPattern: $0) } ?? 0
            out.insert(name(bundle: bundle, pid: pid))
        }
        return out.sorted()
    }
    private static func u32(_ id: AudioObjectID, _ sel: String) -> UInt32? {
        var a = AudioObjectPropertyAddress(mSelector: cc(sel), mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var v: UInt32 = 0, n: UInt32 = 4
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &v) == noErr ? v : nil
    }
    private static func name(bundle: String, pid: pid_t) -> String {
        if pid > 0, let n = NSRunningApplication(processIdentifier: pid)?.localizedName { return n }
        // a helper ("com.google.Chrome.helper") belongs to its app
        var b = bundle
        while b.contains(".") {
            if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) { return FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "") }
            b = b.split(separator: ".").dropLast().joined(separator: ".")
        }
        return bundle.isEmpty ? "An app" : bundle
    }

    private static func cameraOn() -> Bool {
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0, used: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &a, 0, nil, &size) == 0, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / 4)
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &a, 0, nil, size, &used, &ids) == 0 else { return false }
        return ids.contains { id in
            var p = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
            var v: UInt32 = 0, n: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &p, 0, nil, 4, &n, &v) == 0 && v != 0
        }
    }

    /// macOS doesn't tell apps who turned the camera on, but Control Center writes it down for its green dot.
    private static func lastCameraApp() -> String? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["show", "--last", "2m", "--style", "compact", "--predicate", "subsystem == \"com.apple.controlcenter\" AND eventMessage CONTAINS \"cam:\""]
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { if p.isRunning { p.terminate() } }
        let t = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return cameraBundle(in: t).map { name(bundle: $0, pid: 0) }
    }
    static func cameraBundle(in log: String) -> String? {
        // the newest line wins, and it names every app: the last one there is the last to turn it on
        guard let last = log.components(separatedBy: "cam:").dropFirst().last else { return nil }
        let id = last.prefix { $0.isLetter || $0.isNumber || ".-_".contains($0) }
        return id.isEmpty ? nil : String(id)
    }

    func report() -> Report {
        q.sync {
            var r = Report(live: 4)
            let now = log.filter { $0.end == nil }
            func icon(_ k: String) -> String { k == "camera" ? "Camera" : "Microphone" }
            r.tone = now.isEmpty ? .ok : .warn
            r.headline = now.isEmpty ? "Nothing is using your camera or mic" : now.map { "\($0.app) has the \($0.kind == "camera" ? "camera" : "mic") on" }.joined(separator: ". ")
            if !now.isEmpty {
                r.sections.append(.init(title: "On right now", rows: now.map { .init(id: "now\($0.kind)\($0.app)", title: $0.app, sub: icon($0.kind), value: "since " + Self.time($0.start), tone: .warn) }))
            }
            let past = log.filter { $0.end != nil }.reversed().prefix(100)
            r.sections.append(.init(title: "Before", note: past.isEmpty ? "Triage started watching just now. Apps that use the camera or mic will show up here, with when and for how long."
                                    : "Triage notes the app and the time while it's running. It never records sound or pictures.",
                                    rows: past.enumerated().map { i, u in
                .init(id: "p\(i)\(u.start)", title: u.app, sub: "\(icon(u.kind)) · \(Self.day(u.start))", value: Self.span(u.end! - u.start)) }))
            return r
        }
    }
    static func time(_ t: Double) -> String { Date(timeIntervalSince1970: t).formatted(date: .omitted, time: .shortened) }
    static func day(_ t: Double) -> String { Date(timeIntervalSince1970: t).formatted(date: .abbreviated, time: .shortened) }
    static func span(_ s: Double) -> String { s < 10 ? "a moment" : s < 90 ? "\(Int(s)) s" : s < 5400 ? "\(Int((s / 60).rounded())) min" : String(format: "%.1f h", s / 3600) }
}

// MARK: - Crash history

enum Crashes {
    struct Crash { var app: String, when: Date, kind: String, why: String, bad: Bool }

    static func read(days: Int = 60) -> [Crash] {
        let dirs = [Places.home.appendingPathComponent("Library/Logs/DiagnosticReports"), URL(fileURLWithPath: "/Library/Logs/DiagnosticReports")]
        let since = Date().addingTimeInterval(-Double(days) * 86_400)
        var out: [Crash] = []
        for d in dirs + dirs.map({ $0.appendingPathComponent("Retired") }) {
            let files = (try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey])) ?? []
            for f in files where ["ips", "panic", "crash", "hang", "spin"].contains(f.pathExtension) {
                let v = try? f.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                guard let m = v?.contentModificationDate, m >= since, (v?.fileSize ?? 0) < 20_000_000, let t = try? String(contentsOf: f, encoding: .utf8) else { continue }
                if let c = parse(t, ext: f.pathExtension, name: f.lastPathComponent, modified: m) { out.append(c) }
            }
        }
        return out.sorted { $0.when > $1.when }
    }

    /// A report is one line of JSON about it, then the report itself as more JSON.
    static func parse(_ t: String, ext: String, name: String, modified: Date) -> Crash? {
        let nl = t.firstIndex(of: "\n") ?? t.endIndex
        let head = (try? JSONSerialization.jsonObject(with: Data(t[..<nl].utf8))) as? [String: Any] ?? [:]
        let type = head["bug_type"] as? String ?? "\(head["bug_type"] ?? "")"
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SS Z"
        let when = (head["timestamp"] as? String).flatMap { f.date(from: $0) } ?? modified
        if type == "210" || ext == "panic" || name.hasPrefix("panic") {
            let body = String(t[nl...])
            let watchdog = body.contains("watchdog timeout")
            return Crash(app: "The whole Mac", when: when, kind: "Restarted by itself",
                         why: watchdog ? "macOS stopped answering and had to restart. A stuck driver or a failing accessory is the usual cause." : "macOS hit an error it couldn't recover from (a kernel panic). If it happens again, unplug accessories and update macOS.", bad: true)
        }
        let app = head["app_name"] as? String ?? head["name"] as? String ?? name.components(separatedBy: CharacterSet(charactersIn: "-_")).first ?? name
        if ["hang", "spin"].contains(ext) || type == "288" { return Crash(app: app, when: when, kind: "Froze", why: "It stopped answering for a while.", bad: false) }
        guard type == "309" || type == "109" || ext == "crash" else { return nil }      // the rest are statistics, not crashes
        let body = nl < t.endIndex ? (try? JSONSerialization.jsonObject(with: Data(t[t.index(after: nl)...].utf8))) as? [String: Any] ?? [:] : [:]
        let ex = body["exception"] as? [String: Any] ?? [:], term = body["termination"] as? [String: Any] ?? [:]
        return Crash(app: app, when: when, kind: "Crashed", why: reason(ex["type"] as? String ?? "", ex["signal"] as? String ?? "", term["namespace"] as? String ?? "", term["indicator"] as? String ?? ""), bad: false)
    }

    static func reason(_ type: String, _ signal: String, _ ns: String, _ detail: String) -> String {
        if ns == "DYLD" { return "A piece it needs is missing. Reinstalling the app usually fixes it." }
        if ns == "CODESIGNING" { return "macOS stopped it because its files had been changed. Reinstall it." }
        if ns == "TCC" { return "It asked for something private without explaining why, so macOS stopped it." }
        if ns == "JETSAM" || type == "EXC_RESOURCE" { return "It used too much memory or processor time, so macOS stopped it." }
        switch type {
        case "EXC_BAD_ACCESS": return "It reached for memory that wasn't its own: a bug in the app."
        case "EXC_BREAKPOINT", "EXC_BAD_INSTRUCTION": return "It hit something it didn't expect and stopped itself: a bug in the app."
        case "EXC_CRASH" where signal == "SIGABRT": return "It noticed something was wrong and quit."
        case "EXC_CRASH" where signal == "SIGKILL": return "macOS or another app force quit it."
        default: return detail.isEmpty ? "It stopped without saying why." : "It stopped: \(detail.prefix(80))"
        }
    }

    static func report() -> Report {
        let all = read()
        var r = Report()
        let week = all.filter { $0.when > Date().addingTimeInterval(-7 * 86_400) }
        let mac = all.filter(\.bad)
        r.tone = !mac.isEmpty ? .bad : week.count >= 3 ? .warn : .ok
        r.headline = !mac.isEmpty ? "The whole Mac went down \(mac.count == 1 ? "once" : "\(mac.count) times") in 60 days"
            : all.isEmpty ? "No crashes in 60 days" : week.isEmpty ? "Nothing crashed this week" : "\(week.count) crash\(week.count == 1 ? "" : "es") this week"
        let by = Dictionary(grouping: all.filter { !$0.bad }, by: \.app).sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
        if let top = by.first, top.value.count > 1 {
            r.sections.append(.init(title: "Crashes the most", note: "An update usually fixes an app that keeps crashing.", rows: by.filter { $0.value.count > 1 }.prefix(5).map {
                .init(id: "top" + $0.key, title: $0.key, value: "\($0.value.count) times", bar: Double($0.value.count) / Double(top.value.count)) }))
        }
        r.sections.append(.init(title: "Last 60 days", note: all.isEmpty ? "macOS keeps a report when an app crashes or freezes. There are none." : "From the reports macOS keeps on this Mac.",
                                rows: all.prefix(150).enumerated().map { i, c in
            .init(id: "c\(i)", title: c.app, sub: "\(c.kind). \(c.why)", value: PrivacyWatch.day(c.when.timeIntervalSince1970), tone: c.bad ? .bad : .plain) }))
        return r
    }
}

// MARK: - Browsers

enum Browsers {
    struct Browser { var id: String, name: String, bundle: String, data: String, cache: String, kind: Kind }
    enum Kind { case chromium, firefox, safari }
    static let all: [Browser] = [
        .init(id: "chrome", name: "Google Chrome", bundle: "com.google.Chrome", data: "Library/Application Support/Google/Chrome", cache: "Library/Caches/Google/Chrome", kind: .chromium),
        .init(id: "safari", name: "Safari", bundle: "com.apple.Safari", data: "Library/Containers/com.apple.Safari/Data/Library/Caches", cache: "Library/Caches/com.apple.Safari", kind: .safari),
        .init(id: "edge", name: "Microsoft Edge", bundle: "com.microsoft.edgemac", data: "Library/Application Support/Microsoft Edge", cache: "Library/Caches/Microsoft Edge", kind: .chromium),
        .init(id: "brave", name: "Brave", bundle: "com.brave.Browser", data: "Library/Application Support/BraveSoftware/Brave-Browser", cache: "Library/Caches/BraveSoftware/Brave-Browser", kind: .chromium),
        .init(id: "arc", name: "Arc", bundle: "company.thebrowser.Browser", data: "Library/Application Support/Arc/User Data", cache: "Library/Caches/Arc", kind: .chromium),
        .init(id: "vivaldi", name: "Vivaldi", bundle: "com.vivaldi.Vivaldi", data: "Library/Application Support/Vivaldi", cache: "Library/Caches/Vivaldi", kind: .chromium),
        .init(id: "firefox", name: "Firefox", bundle: "org.mozilla.firefox", data: "Library/Application Support/Firefox/Profiles", cache: "Library/Caches/Firefox/Profiles", kind: .firefox),
    ]
    private static let fm = FileManager.default
    static func at(_ p: String) -> URL { Places.home.appendingPathComponent(p) }
    static func isDir(_ u: URL) -> Bool { (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    static func kids(_ u: URL) -> [URL] { (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] }

    static func size(_ u: URL) -> Int64 {
        guard isDir(u) else { return Int64((try? u.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0) }
        guard let e = fm.enumerator(at: u, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var n: Int64 = 0
        for case let f as URL in e { if let v = try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]), v.isRegularFile == true { n += Int64(v.totalFileAllocatedSize ?? 0) } }
        return n
    }

    /// The people ("profiles") in a browser: their folder and the name they gave it.
    static func profiles(_ b: Browser) -> [(dir: URL, name: String)] {
        let root = at(b.data)
        switch b.kind {
        case .safari: return []
        case .firefox: return kids(root).filter { isDir($0) && fm.fileExists(atPath: $0.appendingPathComponent("prefs.js").path) }.map { ($0, $0.pathExtension.isEmpty ? $0.lastPathComponent : $0.pathExtension) }
        case .chromium:
            return kids(root).filter { fm.fileExists(atPath: $0.appendingPathComponent("Preferences").path) && !["System Profile", "Guest Profile"].contains($0.lastPathComponent) }.map { d in
                let j = (try? JSONSerialization.jsonObject(with: Data(contentsOf: d.appendingPathComponent("Preferences")))) as? [String: Any]
                return (d, (j?["profile"] as? [String: Any])?["name"] as? String ?? d.lastPathComponent)
            }.sorted { $0.name < $1.name }
        }
    }

    /// Only ever folders that hold copies of web pages: never bookmarks, passwords, history, or open tabs.
    static func caches(_ b: Browser) -> [URL] {
        var c = [at(b.cache)]
        switch b.kind {
        case .safari: c.append(at(b.data).appendingPathComponent("com.apple.Safari")); c.append(at(b.data).appendingPathComponent("WebKit"))
        case .firefox: break
        case .chromium:
            for p in profiles(b) { c += ["Cache", "Code Cache", "GPUCache", "Service Worker/CacheStorage", "Service Worker/ScriptCache"].map { p.dir.appendingPathComponent($0) } }
            c += ["ShaderCache", "GrShaderCache", "GraphiteDawnCache"].map { at(b.data).appendingPathComponent($0) }
        }
        return c.filter(isDir)
    }
    static func cookies(_ b: Browser, _ p: URL) -> [URL] {
        (b.kind == .firefox ? ["cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm"] : ["Cookies", "Cookies-journal", "Network/Cookies", "Network/Cookies-journal"])
            .map { p.appendingPathComponent($0) }.filter { fm.fileExists(atPath: $0.path) }
    }

    struct Ext { var name: String, reach: Bool }
    static func extensions(_ b: Browser, _ p: URL) -> [Ext] {
        if b.kind == .firefox {
            let j = (try? JSONSerialization.jsonObject(with: Data(contentsOf: p.appendingPathComponent("extensions.json")))) as? [String: Any]
            return (j?["addons"] as? [[String: Any]] ?? []).filter { $0["type"] as? String == "extension" && $0["location"] as? String == "app-profile" }.map { a in
                let o = (a["userPermissions"] as? [String: Any])?["origins"] as? [String] ?? []
                return Ext(name: (a["defaultLocale"] as? [String: Any])?["name"] as? String ?? a["id"] as? String ?? "Extension", reach: everySite(o))
            }
        }
        return kids(p.appendingPathComponent("Extensions")).filter(isDir).compactMap { e in
            guard let v = kids(e).filter(isDir).max(by: { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }),
                  let m = (try? JSONSerialization.jsonObject(with: Data(contentsOf: v.appendingPathComponent("manifest.json")))) as? [String: Any], m["theme"] == nil else { return nil }
            var n = m["name"] as? String ?? e.lastPathComponent
            if n.hasPrefix("__MSG_"), n.hasSuffix("__") {      // the name is in its translations
                let k = n.dropFirst(6).dropLast(2).lowercased(), l = m["default_locale"] as? String ?? "en"
                let t = (try? JSONSerialization.jsonObject(with: Data(contentsOf: v.appendingPathComponent("_locales/\(l)/messages.json")))) as? [String: Any]
                n = (t?.first { $0.key.lowercased() == k }?.value as? [String: Any])?["message"] as? String ?? e.lastPathComponent
            }
            let sites = (m["host_permissions"] as? [String] ?? []) + (m["permissions"] as? [Any] ?? []).compactMap { $0 as? String }
                + (m["content_scripts"] as? [[String: Any]] ?? []).flatMap { $0["matches"] as? [String] ?? [] }
            return Ext(name: n, reach: everySite(sites))
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    static func everySite(_ s: [String]) -> Bool { s.contains { ["<all_urls>", "*://*/*", "http://*/*", "https://*/*"].contains($0) } }

    static func running(_ b: Browser) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: b.bundle).isEmpty }

    static func report() -> Report {
        var r = Report(), total: Int64 = 0, nosy = 0
        for b in all where isDir(at(b.data)) || isDir(at(b.cache)) {
            let c = caches(b).reduce(Int64(0)) { $0 + size($1) }
            total += c
            var rows: [Report.Row] = [.init(id: "cache:\(b.id)", title: "Cache", sub: "Saved copies of pages and pictures. Sites load a little slower the first time after clearing.", value: Fmt.bytes(c),
                act: c > 1_000_000 ? .init(id: "cache:\(b.id)", label: "Clear", ask: "Clear \(b.name)'s cache? It frees \(Fmt.bytes(c)). Bookmarks, passwords, and history stay.") : nil)]
            let ps = profiles(b)
            for p in ps {
                let ck = cookies(b, p.dir), who = ps.count > 1 ? " · \(p.name)" : ""
                if !ck.isEmpty {
                    rows.append(.init(id: "cookies:\(b.id):\(p.dir.lastPathComponent)", title: "Cookies" + who, sub: "What keeps you signed in to sites.", value: Fmt.bytes(ck.reduce(0) { $0 + size($1) }),
                        act: .init(id: "cookies:\(b.id):\(p.dir.lastPathComponent)", label: "Clear", ask: "Clear \(b.name)'s cookies\(who)? You'll be signed out of every site there. They go to the Trash, so you can put them back.", danger: true)))
                }
                for (i, e) in extensions(b, p.dir).enumerated() {
                    if e.reach { nosy += 1 }
                    rows.append(.init(id: "ext\(b.id)\(p.dir.lastPathComponent)\(i)", title: e.name, sub: "Extension\(who)" + (e.reach ? " · can read every site you visit" : ""), tone: e.reach ? .warn : .plain))
                }
            }
            r.sections.append(.init(title: b.name, note: b.kind == .safari ? "Safari's cookies and extensions are managed in Safari › Settings."
                : (running(b) ? "Quit \(b.name) before clearing. " : "") + "Remove an extension from \(b.name)'s own Extensions page.", rows: rows))
        }
        r.headline = r.sections.isEmpty ? "No browsers found" : "\(Fmt.bytes(total)) of cache" + (nosy > 0 ? ". \(nosy) extension\(nosy == 1 ? "" : "s") can read every site" : "")
        r.tone = total > 5_000_000_000 ? .warn : .ok
        return r
    }

    static func act(_ id: String) throws -> String {
        let p = id.split(separator: ":", maxSplits: 2).map(String.init)
        guard p.count >= 2, let b = all.first(where: { $0.id == p[1] }) else { throw ReportError(errorDescription: "That browser isn't here anymore") }
        guard !running(b) else { throw ReportError(errorDescription: "Quit \(b.name) first, then try again.") }
        if p[0] == "cache" {
            var freed: Int64 = 0, stuck = 0
            for d in caches(b) { for k in kids(d) { let n = size(k); do { try fm.removeItem(at: k); freed += n } catch { stuck += 1 } } }
            if freed == 0, stuck > 0 { throw ReportError(errorDescription: "macOS wouldn't let Triage clear it. Turn on Full Disk Access for Triage in System Settings.") }
            return "Freed \(Fmt.bytes(freed))"
        }
        // the profile has to be one this browser really has: the phone can't point at another folder
        guard p[0] == "cookies", p.count == 3, let prof = profiles(b).first(where: { $0.dir.lastPathComponent == p[2] }) else { throw ReportError(errorDescription: "That profile isn't here anymore") }
        for f in cookies(b, prof.dir) { try fm.trashItem(at: f, resultingItemURL: nil) }
        return "Cookies moved to the Trash"
    }
}

// MARK: - Made-up reports for the website's pictures, and the checks CI runs

extension Report {
    static func sample(_ id: String) -> Report {
        switch id {
        case "sensors": return Report(headline: "Running fine. Processor is at 58 °C", live: 2, sections: [
            .init(title: "Apple M4 · 10 cores", rows: [.init(id: "l", title: "Usage", value: "34%", bar: 0.34), .init(id: "m", title: "Memory in use", sub: "Shared with the rest of the Mac", value: "2.1 GB"),
                .init(id: "a", title: "Final Cut Pro", sub: "Graphics time", value: "21%", bar: 0.21), .init(id: "b", title: "Google Chrome", sub: "Graphics time", value: "6.0%", bar: 0.06)]),
            .init(title: "Fans", note: "Read only. macOS decides how fast they spin.", rows: [.init(id: "f", title: "Fan", sub: "1000 to 4900 rpm", value: "1420 rpm", bar: 0.11)]),
            .init(title: "Temperatures", rows: [.init(id: "p", title: "Processor", value: "58 °C", bar: 0.53), .init(id: "g", title: "Graphics", value: "51 °C", bar: 0.46), .init(id: "d", title: "Drive", value: "38 °C", bar: 0.35)])])
        case "privacy": return Report(headline: "Zoom has the camera on. Zoom has the mic on", tone: .warn, live: 4, sections: [
            .init(title: "On right now", rows: [.init(id: "1", title: "Zoom", sub: "Camera", value: "since 9:41 AM", tone: .warn), .init(id: "2", title: "Zoom", sub: "Microphone", value: "since 9:41 AM", tone: .warn)]),
            .init(title: "Before", note: "Triage notes the app and the time while it's running. It never records sound or pictures.", rows: [
                .init(id: "3", title: "FaceTime", sub: "Camera · Dec 18, 2026 at 7:02 PM", value: "24 min"), .init(id: "4", title: "Voice Memos", sub: "Microphone · Dec 18, 2026 at 11:15 AM", value: "3 min")])])
        case "alerts":
            let now = ["cpu": "12% right now", "mem": "58% right now", "hot": "Cool right now", "heart": "64 bpm right now", "disk": "412 GB free right now", "battery": "Only when it isn't plugged in", "net": "It's up right now"]
            return Report(headline: "Watching 3 things", live: 5, sections: [
                .init(title: "Tell me when", note: "You hear about it once, then not again until it has calmed down, and never twice in half an hour.", rows: WatchKind.all.map { k in
                    let on = ["cpu", "disk", "net"].contains(k.id)
                    let picks = [k.limits.isEmpty ? nil : Pick(label: k.what, value: k.limitText(k.limit), options: []), k.minutes.isEmpty ? nil : Pick(label: "For", value: WatchKind.forText(k.mins), options: [])].compactMap { $0 }
                    return Row(id: k.id, title: k.title, sub: now[k.id] ?? "", on: on, picks: on ? picks : [])
                }),
                .init(title: "Where they go", note: "Quiet hours in Settings › AI alerts hold these for your phones too. If the internet is down, your phones hear about it once it's back.", rows: [
                    .init(id: "phones", title: "Send to my phones too", sub: "iPhone, iPad, and Android, even with Triage closed.", on: true),
                    .init(id: "test", title: "Try it", sub: "Shows an alert here and on every phone.", act: .init(id: "test", label: "Send a Test", ask: ""))])])
        case "crashes": return Report(headline: "2 crashes this week", sections: [
            .init(title: "Last 60 days", note: "From the reports macOS keeps on this Mac.", rows: [
                .init(id: "1", title: "Photoshop", sub: "Crashed. It reached for memory that wasn't its own: a bug in the app.", value: "Dec 17, 2026 at 4:20 PM"),
                .init(id: "2", title: "Spotify", sub: "Froze. It stopped answering for a while.", value: "Dec 15, 2026 at 8:11 PM")])])
        default: return Report(headline: "1.9 GB of cache. 1 extension can read every site", sections: [
            .init(title: "Google Chrome", note: "Remove an extension from Google Chrome's own Extensions page.", rows: [
                .init(id: "1", title: "Cache", sub: "Saved copies of pages and pictures. Sites load a little slower the first time after clearing.", value: "1.9 GB", act: .init(id: "", label: "Clear", ask: "")),
                .init(id: "2", title: "Cookies", sub: "What keeps you signed in to sites.", value: "4.2 MB", act: .init(id: "", label: "Clear", ask: "")),
                .init(id: "3", title: "Coupon Helper", sub: "Extension · can read every site you visit", tone: .warn), .init(id: "4", title: "Dark Reader", sub: "Extension")])])
        }
    }

    /// `Triage --report-check`: the parts that can be checked without a person at the Mac, then every report once for real.
    static func selfCheck() -> Int32 {
        var bad = 0
        func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
        let crash = #"{"app_name":"Photoshop","timestamp":"2026-12-17 16:20:01.00 -0500","bug_type":"309","os_version":"macOS 26.1"}"# + "\n" + #"{"exception":{"type":"EXC_BAD_ACCESS","signal":"SIGSEGV"},"termination":{"namespace":"SIGNAL"}}"#
        let c = Crashes.parse(crash, ext: "ips", name: "Photoshop-2026-12-17-162001.ips", modified: Date())
        ok(c?.app == "Photoshop" && c?.kind == "Crashed" && c?.why.contains("memory") == true && c?.bad == false, "a crash report reads as a crash")
        ok(abs((c?.when.timeIntervalSince1970 ?? 0) - 1_797_542_401) < 2, "with its own time")
        let p = Crashes.parse(#"{"bug_type":"210","timestamp":"2026-12-17 16:20:01.00 -0500"}"# + "\n" + #"{"panicString":"panic(cpu 0): watchdog timeout"}"#, ext: "ips", name: "panic-full-2026.ips", modified: Date())
        ok(p?.bad == true && p?.why.contains("stopped answering") == true, "a kernel panic is the whole Mac going down")
        ok(Crashes.parse(#"{"bug_type":"298"}"# + "\n{}", ext: "ips", name: "JetsamEvent.ips", modified: Date()) == nil, "memory statistics aren't crashes")
        ok(PrivacyWatch.cameraBundle(in: #"changed to ["mic:us.zoom.xos", "cam:us.zoom.xos"]"#) == "us.zoom.xos", "the camera's app is read from the log")
        ok(PrivacyWatch.cameraBundle(in: "changed to []") == nil, "and nothing when there's none")
        ok(Browsers.everySite(["https://*/*"]) && !Browsers.everySite(["https://*.google.com/*"]), "extensions that can read every site stand out")
        for b in ["cache:nope", "cookies:chrome:../../Documents", "cookies:chrome", "", "trash:chrome"] {
            ok((try? Browsers.act(b)) == nil, "a made-up button does nothing: \(b)")
        }
        for id in ReportHub.ids.subtracting(["alerts"]).sorted() {
            let r: Report = id == "sensors" ? Sensors.shared.report() : id == "privacy" ? PrivacyWatch.shared.report() : id == "crashes" ? Crashes.report() : Browsers.report()
            ok(!r.headline.isEmpty && JSONSerialization.isValidJSONObject(r.wire), "\(id): \(r.headline) · \(r.sections.map { "\($0.title) (\($0.rows.count))" }.joined(separator: ", "))")
            ok(!Set(r.sections.map(\.id)).isEmpty || id == "browsers", "\(id) has sections")
        }
        return bad == 0 ? 0 : 1
    }
}

// MARK: - The page

struct ReportView: View {
    let tool: ToolID
    @ObservedObject private var hub = ReportHub.shared
    @State private var asking: Report.Act?
    @State private var said: String?

    private var report: Report? { Shots.active ? Report.sample(tool.rawValue) : hub.reports[tool.rawValue] }

    var body: some View {
        ToolPage(tool: tool) {
            if (report?.live ?? 1) == 0 {
                Button(hub.busy.contains(tool.rawValue) ? "Checking…" : "Check Again") { hub.load(tool.rawValue) }.disabled(hub.busy.contains(tool.rawValue))
            }
        } content: {
            if let r = report {
                HStack(spacing: 10) {
                    Circle().fill(color(r.tone)).frame(width: 9, height: 9)
                    Text(r.headline).font(.ui(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    if let said { Spacer(); Text(said).font(.ui(size: 12)).foregroundStyle(.secondary) }
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) { ForEach(r.sections) { section($0) } }.padding(.bottom, 20)
                }
            } else {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Checking…").foregroundStyle(.secondary) }.font(.ui(size: 13))
            }
        }
        .task {
            if Shots.active { return }
            hub.load(tool.rawValue)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(report?.live ?? 2, 2)))
                if (report?.live ?? 0) > 0 { hub.load(tool.rawValue) }
            }
        }
        .confirmationDialog(asking?.ask ?? "", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { a in
            Button(a.label, role: a.danger ? .destructive : nil) { run(a.id) }
        }
    }

    private func run(_ id: String) {
        said = "Working…"
        hub.act(tool.rawValue, id) { r in
            switch r { case .success(let s): said = s; case .failure(let e): said = e.localizedDescription }
        }
    }

    private func color(_ t: Report.Tone) -> Color { switch t { case .ok: return Theme.good; case .warn: return Theme.net; case .bad: return Theme.warn; case .plain: return .secondary } }

    private func section(_ s: Report.Section) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s.title.uppercased()).font(.ui(size: 10, weight: .semibold)).kerning(0.6).foregroundStyle(.secondary)
            if !s.rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(s.rows.enumerated()), id: \.element.id) { i, r in
                        if i > 0 { Divider().opacity(0.5) }
                        row(r)
                    }
                }
                .glass(12)
            }
            if !s.note.isEmpty { Text(s.note).font(.ui(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func row(_ r: Report.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title).font(.ui(size: 13, weight: .medium)).lineLimit(1)
                    if !r.sub.isEmpty { Text(r.sub).font(.ui(size: 11)).foregroundStyle(r.tone == .warn && r.value.isEmpty ? Theme.net : .secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                if !r.value.isEmpty { Text(r.value).font(.ui(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(r.tone == .plain || r.tone == .ok ? Color.primary : color(r.tone)) }
                if let a = r.act { Button(a.label) { if a.ask.isEmpty { run(a.id) } else { asking = a } }.controlSize(.small) }
                if let on = r.on { Toggle(r.title, isOn: Binding(get: { on }, set: { _ in run(r.flip) })).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            }
            if !r.picks.isEmpty {
                HStack(spacing: 8) {
                    ForEach(r.picks, id: \.label) { p in
                        Menu("\(p.label) \(p.value)") {
                            ForEach(p.options, id: \.id) { o in Button { run(o.id) } label: { if o.label == p.value { Label(o.label, systemImage: "checkmark") } else { Text(o.label) } } }
                        }
                        .controlSize(.small).fixedSize()
                    }
                }
            }
            if let b = r.bar {
                GeometryReader { g in
                    Capsule().fill(Theme.accent.opacity(0.15)).overlay(alignment: .leading) {
                        Capsule().fill(r.tone == .plain ? Theme.accent : color(r.tone)).frame(width: max(3, g.size.width * min(max(b, 0), 1)))
                    }
                }
                .frame(height: 5)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .accessibilityElement(children: r.act == nil && r.on == nil ? .combine : .contain)
    }
}
