import Foundation
import Combine
#if canImport(Sentry)
import Sentry
#endif

/// Opt-in crash reports, shared by the Mac and the iPhone. Nothing is sent unless the person says yes: after a crash the
/// next launch asks once, and Settings has Ask me / Always / Never.
///
/// Sentry's kit is used only to catch the crash. It is given a dead address and every event is dropped in `beforeSend`,
/// so it can't send anything itself. What does go out is built by `CrashReport` below from a short list of fields: the
/// kind of error, where in the code it happened, and the app and system versions. Error messages are left out because
/// they can hold file names.
///
/// Off entirely (no kit started, nothing in Settings) in builds without TriageCrashDSN in Info.plist: every developer
/// build, and anyone's own build. See Tools/CRASH_REPORTS.md.
final class CrashReports: ObservableObject {
    static let shared = CrashReports()

    enum Choice: String, CaseIterable {
        case ask, always, never
        var label: String { switch self { case .ask: return "Ask me"; case .always: return "Always"; case .never: return "Never" } }
    }

    #if os(macOS)
    static let app = "triage-mac", system = "macOS"
    #else
    static let app = "triage-iphone", system = "iOS"
    #endif
    static let askTitle = "Triage hit a problem last time"
    static let askText = "Send a crash report to help fix it? It says what kind of error it was, where in Triage's code it happened, and your Triage and \(system) versions. No file names, screenshots, or anything you typed."

    /// A crash is waiting for an answer (the iPhone's alert follows this; the Mac uses `onAsk`).
    @Published var asking = false
    var onAsk: (() -> Void)?

    var choice: Choice {
        get { Choice(rawValue: UserDefaults.standard.string(forKey: "crash.send") ?? "") ?? .ask }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue.rawValue, forKey: "crash.send")
            if newValue == .never { answer(send: false) }
        }
    }

    private static let address = CrashAddress(Bundle.main.object(forInfoDictionaryKey: "TriageCrashDSN") as? String ?? "")
    static var available: Bool {
        #if canImport(Sentry)
        return address != nil
        #else
        return false
        #endif
    }

    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Triage", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("crash-pending.json")
    }

    /// Call once at launch, on the main thread.
    func start() {
        guard Self.available, choice != .never else { return }
        if FileManager.default.fileExists(atPath: Self.file.path) { settle() }     // asked last time, never answered
        #if canImport(Sentry)
        SentrySDK.start { o in
            o.dsn = "https://off@127.0.0.1:9/1"        // nowhere: the kit only catches, CrashReport is what gets sent
            o.releaseName = CrashReport.currentRelease
            o.sendDefaultPii = false
            o.sendClientReports = false
            o.enableAutoSessionTracking = false
            o.enableAutoPerformanceTracing = false
            o.enableAutoBreadcrumbTracking = false
            o.maxBreadcrumbs = 0
            o.enableSwizzling = false
            o.enableNetworkTracking = false
            o.enableNetworkBreadcrumbs = false
            o.enableCaptureFailedRequests = false
            o.enableFileIOTracing = false
            o.enableCoreDataTracing = false
            o.enableAppHangTracking = false
            o.enableWatchdogTerminationTracking = false
            o.enableMetrics = false
            o.beforeSend = { event in
                CrashReports.shared.caught(event)
                return nil
            }
        }
        #endif
    }

    #if canImport(Sentry)
    private func caught(_ event: Event) {
        guard event.level == .fatal, let e = event.exceptions?.first else { return }
        let frames = (e.stacktrace?.frames ?? []).map {
            CrashReport.Frame(address: $0.instructionAddress, image: $0.imageAddress, package: $0.package, function: $0.function, inApp: $0.inApp?.boolValue ?? false)
        }
        let images = (event.debugMeta ?? []).map {
            CrashReport.Image(id: $0.debugID, address: $0.imageAddress, vmAddress: $0.imageVmAddress, size: $0.imageSize?.uint64Value, file: $0.codeFile)
        }
        let r = CrashReport.event(kind: e.type ?? "Crash", frames: frames, images: images, release: event.releaseName, when: event.timestamp ?? Date())
        guard let d = try? JSONSerialization.data(withJSONObject: r) else { return }
        try? d.write(to: Self.file, options: .atomic)
        DispatchQueue.main.async { self.settle() }
    }
    #endif

    private func settle() {
        switch choice {
        case .always: answer(send: true)
        case .never: answer(send: false)
        case .ask: asking = true; onAsk?()
        }
    }

    /// The person's answer (or their standing choice). Either way the report on disk is gone afterwards, unless sending
    /// failed: then it waits for the next launch.
    func answer(send: Bool) {
        asking = false
        let f = Self.file
        guard let d = try? Data(contentsOf: f) else { return }
        try? FileManager.default.removeItem(at: f)
        guard send, let to = Self.address, let r = to.request(event: d) else { return }
        URLSession(configuration: .ephemeral).dataTask(with: r) { _, resp, _ in
            // no answer at all (offline): keep it. Refused by the server: let it go.
            if resp == nil, !FileManager.default.fileExists(atPath: f.path) { try? d.write(to: f, options: .atomic) }
        }.resume()
    }
}

/// Where reports go, from a Sentry DSN (https://key@host/project). nil when the build has none.
struct CrashAddress {
    let url: URL
    let key: String

    init?(_ dsn: String) {
        guard let c = URLComponents(string: dsn.trimmingCharacters(in: .whitespaces)), c.scheme == "https",
              let key = c.user, !key.isEmpty, let host = c.host, !host.isEmpty else { return nil }
        let project = c.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !project.isEmpty, project.allSatisfy(\.isNumber), let u = URL(string: "https://\(host)/api/\(project)/envelope/") else { return nil }
        self.url = u; self.key = key
    }

    func request(event: Data) -> URLRequest? {
        guard let o = try? JSONSerialization.jsonObject(with: event) as? [String: Any], let id = o["event_id"] as? String else { return nil }
        var body = Data("{\"event_id\":\"\(id)\"}\n{\"type\":\"event\",\"length\":\(event.count)}\n".utf8)
        body.append(event); body.append(0x0A)
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/x-sentry-envelope", forHTTPHeaderField: "Content-Type")
        r.setValue("Sentry sentry_version=7, sentry_client=triage/1, sentry_key=\(key)", forHTTPHeaderField: "X-Sentry-Auth")
        r.httpBody = body
        return r
    }
}

/// The whole report. If it isn't written here, it isn't sent.
enum CrashReport {
    struct Frame { var address: String?, image: String?, package: String?, function: String?, inApp = false }
    struct Image { var id: String?, address: String?, vmAddress: String?, size: UInt64?, file: String? }

    static var currentRelease: String {
        let i = Bundle.main.infoDictionary
        return "\(CrashReports.app)@\(i?["CFBundleShortVersionString"] as? String ?? "0")+\(i?["CFBundleVersion"] as? String ?? "0")"
    }

    /// Last part of a path: "/Users/sam/Applications/Triage.app/…/Triage" → "Triage"
    static func base(_ path: String?) -> String? { path.map { ($0 as NSString).lastPathComponent } }

    static func event(kind: String, frames: [Frame], images: [Image], release: String?, when: Date) -> [String: Any] {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let used = Set(frames.compactMap(\.image))
        let fs: [[String: Any]] = frames.suffix(100).map { f in
            var o: [String: Any] = ["in_app": f.inApp]
            o["instruction_addr"] = f.address
            o["image_addr"] = f.image
            o["package"] = base(f.package)
            o["function"] = f.function
            return o
        }
        let ims: [[String: Any]] = images.filter { $0.address.map(used.contains) ?? false }.map { i in
            var o: [String: Any] = ["type": "macho"]
            o["debug_id"] = i.id
            o["image_addr"] = i.address
            o["image_vmaddr"] = i.vmAddress
            o["image_size"] = i.size
            o["code_file"] = base(i.file)
            return o
        }
        return [
            "event_id": UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(),
            "timestamp": when.timeIntervalSince1970,
            "platform": "cocoa",
            "level": "fatal",
            "release": release ?? currentRelease,
            "sdk": ["name": "triage", "version": "1", "settings": ["infer_ip": "never"]] as [String: Any],
            "contexts": ["os": ["name": CrashReports.system, "version": "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"]],
            "exception": ["values": [["type": String(kind.prefix(120)), "stacktrace": ["frames": fs]] as [String: Any]]],
            "debug_meta": ["images": ims],
        ]
    }

    /// `Triage --crash-check` (CI): the address is read right, and a report holds no path, only what's promised.
    static func selfCheck() -> Int32 {
        var bad = 0
        func expect(_ ok: Bool, _ what: String) { print("\(ok ? "ok  " : "FAIL") \(what)"); if !ok { bad += 1 } }
        let a = CrashAddress("https://abc123@o42.ingest.us.sentry.io/99")
        expect(a?.url.absoluteString == "https://o42.ingest.us.sentry.io/api/99/envelope/" && a?.key == "abc123", "address")
        expect(CrashAddress("") == nil && CrashAddress("$(TRIAGE_CRASH_DSN)") == nil && CrashAddress("http://k@h/1") == nil, "no address, no reports")
        let e = event(kind: "EXC_BREAKPOINT",
                      frames: [Frame(address: "0x1", image: "0x10", package: "/Users/sam/Secret/Triage.app/Contents/MacOS/Triage", function: nil, inApp: true)],
                      images: [Image(id: "ID", address: "0x10", vmAddress: "0x0", size: 5, file: "/Users/sam/Secret/Triage.app/Contents/MacOS/Triage"),
                               Image(id: "OTHER", address: "0x20", vmAddress: nil, size: 5, file: "/Users/sam/Other")],
                      release: nil, when: Date())
        let d = (try? JSONSerialization.data(withJSONObject: e)) ?? Data()
        let s = String(decoding: d, as: UTF8.self)
        expect(!s.contains("sam") && !s.contains("Secret") && !s.contains("OTHER"), "no paths, and only the code involved")
        expect(Set(e.keys) == ["event_id", "timestamp", "platform", "level", "release", "sdk", "contexts", "exception", "debug_meta"], "only the promised fields")
        let r = a?.request(event: d)
        let lines = (r?.httpBody ?? Data()).split(separator: 0x0A)
        expect(lines.count == 3 && lines[2].count == d.count, "envelope")
        return bad == 0 ? 0 : 1
    }
}
