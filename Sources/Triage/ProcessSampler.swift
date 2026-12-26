import Foundation
import Darwin

struct ProcUsage: Identifiable {
    let pid: pid_t
    let name: String
    let cpu: Double
    let memory: UInt64
    var id: pid_t { pid }
}

/// Every helper rolled up under the app that owns it.
struct AppUsage: Identifiable {
    let id: String
    let name: String
    let bundlePath: String?
    var cpu: Double
    var memory: UInt64
    var processes: [ProcUsage]
    var history: [Double] = []
    var isSystem: Bool { id == "macos" }
    /// Everything in it belongs to another account (a security or backup service, say): macOS won't let Triage quit it.
    var locked = false
    var canQuit: Bool { !isSystem && !locked }
    /// Apple's simulated iPhones and iPads, all of what they run in one row.
    static let simulator = "simulator"
    var isSimulator: Bool { id == Self.simulator }
}

final class ProcessSampler {
    private var lastCPU: [pid_t: UInt64] = [:]
    private var lastWall: UInt64 = 0
    private var lastHost: (busy: UInt64, all: UInt64)?
    private var names: [String: String] = [:]
    private let numer: Double
    private let denom: Double
    private let cores = Double(max(ProcessInfo.processInfo.activeProcessorCount, 1))

    init() {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        numer = Double(tb.numer)
        denom = Double(max(tb.denom, 1))
    }

    /// `everything` also asks for the processes macOS keeps private (its window drawing, background services, other
    /// accounts). That takes starting a tool each time, so only while someone's looking at the list.
    func sample(everything: Bool = false) -> [AppUsage] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 128)
        let got = pids.withUnsafeMutableBufferPointer { buf in
            proc_listallpids(buf.baseAddress, Int32(buf.count * MemoryLayout<pid_t>.size))
        }
        guard got > 0 else { return [] }

        let now = DispatchTime.now().uptimeNanoseconds
        let host = Self.host()
        let wall = lastWall > 0 && now > lastWall ? Double(now - lastWall) : 0
        var newCPU: [pid_t: UInt64] = [:]
        var groups: [String: AppUsage] = [:]
        let taskSize = Int32(MemoryLayout<proc_taskinfo>.size)
        let pathCap: UInt32 = 4096
        let nameCap: UInt32 = 256
        var pathBuf = [CChar](repeating: 0, count: Int(pathCap))
        var nameBuf = [CChar](repeating: 0, count: Int(nameCap))

        // macOS says no to a plain app asking about its own protected processes, but `ps` may read them all
        let hidden = everything ? Self.parsePS(Shell.run("/bin/ps", ["-Axo", "pid=,rss=,time="], timeout: 4)) : [:]
        var sum = 0.0
        phones = []

        for pid in pids.prefix(Int(got)) where pid > 0 {
            var info = proc_taskinfo()
            let mine = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, taskSize) == taskSize
            let cpuNs: UInt64, resident: UInt64
            if mine {
                cpuNs = UInt64((Double(info.pti_total_user) + Double(info.pti_total_system)) * numer / denom)
                resident = info.pti_resident_size
            } else if let h = hidden[pid] {
                cpuNs = h.ns
                resident = h.rss
            } else { continue }
            newCPU[pid] = cpuNs
            var cpu = 0.0
            if wall > 0, let prev = lastCPU[pid], cpuNs >= prev {
                // Share of the whole Mac: 100% means every core is busy, matching the overall CPU number.
                cpu = Double(cpuNs - prev) / wall * 100 / cores
            }
            sum += cpu

            let plen = proc_pidpath(pid, &pathBuf, pathCap)
            let path = plen > 0 ? String(cString: pathBuf) : ""
            var pname = path.isEmpty ? "" : (path as NSString).lastPathComponent
            if pname.isEmpty {
                pname = proc_name(pid, &nameBuf, nameCap) > 0 ? String(cString: nameBuf) : "pid \(pid)"
            }

            let g = group(for: path, name: pname, pid: pid)
            let proc = ProcUsage(pid: pid, name: pname, cpu: cpu, memory: resident)
            var app = groups[g.key] ?? AppUsage(id: g.key, name: g.display, bundlePath: g.bundle, cpu: 0, memory: 0, processes: [], locked: true)
            if mine { app.locked = false }
            app.cpu += cpu
            app.memory += resident
            app.processes.append(proc)
            groups[g.key] = app
        }
        lastCPU = newCPU
        lastWall = now
        if let s = groups[AppUsage.simulator] {
            let who = phones.sorted().map(phoneName)
            groups[AppUsage.simulator] = AppUsage(id: s.id, name: who.isEmpty ? "Simulator" : who.count > 2 ? "\(who.count) simulators" : who.joined(separator: " and ") + " (simulator)",
                                                  bundlePath: nil, cpu: s.cpu, memory: s.memory, processes: s.processes, locked: s.locked)
        }

        // What's left between the processes and the whole Mac: the kernel, anything macOS wouldn't show, and jobs that
        // came and went between two readings. Without it the list never adds up to the number at the top.
        if wall > 0, let h = host, let l = lastHost, h.all > l.all, h.busy >= l.busy {
            let rest = Double(h.busy - l.busy) / Double(h.all - l.all) * 100 - sum
            if rest > 0 {
                var m = groups["macos"] ?? AppUsage(id: "macos", name: "macOS", bundlePath: nil, cpu: 0, memory: 0, processes: [])
                m.cpu += rest
                m.processes.append(ProcUsage(pid: 0, name: hidden.isEmpty ? "macOS's own protected parts" : "Kernel and short jobs", cpu: rest, memory: 0))
                groups["macos"] = m
            }
        }
        lastHost = host

        return groups.values.map { a in
            var a = a
            a.processes.sort { $0.cpu == $1.cpu ? $0.memory > $1.memory : $0.cpu > $1.cpu }
            return a
        }
    }

    /// Ticks the whole Mac has spent working, and in all.
    private static func host() -> (busy: UInt64, all: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks      // user, system, idle, nice
        let busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3)
        return (busy, busy + UInt64(t.2))
    }

    /// "  345  10240  12:03.45": the process, its memory in KB, and the processor time it has had (minutes:seconds).
    static func parsePS(_ s: String) -> [pid_t: (ns: UInt64, rss: UInt64)] {
        var out: [pid_t: (ns: UInt64, rss: UInt64)] = [:]
        for line in s.split(separator: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true)
            guard f.count == 3, let pid = pid_t(f[0]), let kb = UInt64(f[1]) else { continue }
            var secs = 0.0, good = true
            for p in f[2].replacingOccurrences(of: ",", with: ".").split(separator: ":") {
                guard let v = Double(p) else { good = false; break }
                secs = secs * 60 + v
            }
            if good, secs >= 0 { out[pid] = (UInt64(secs * 1e9), kb * 1024) }
        }
        return out
    }

    /// `--apps-check`: a busy moment's list has to add up to the whole Mac's number.
    static func selfCheck() -> Int32 {
        var bad: Int32 = 0
        func ok(_ c: Bool, _ w: String) { print("\(c ? "ok  " : "FAIL") \(w)"); if !c { bad += 1 } }
        let p = parsePS("    1  10240   0:01.50\n  345    512 123:03,25\n junk\n")
        ok(p[1]?.ns == 1_500_000_000 && p[1]?.rss == 10_485_760 && p[345]?.ns == 7_383_250_000_000 && p.count == 2, "ps times read right, commas too")
        let s = ProcessSampler()
        _ = s.sample(everything: true)
        let before = host()
        let end = Date().addingTimeInterval(2)
        var x = 1.0
        while Date() < end { x = (x * 1.0000001).truncatingRemainder(dividingBy: 1e6) }
        let list = s.sample(everything: true)
        guard let b = before, let a = host(), a.all > b.all else { ok(false, "the whole Mac's number"); return 1 }
        let whole = Double(a.busy - b.busy) / Double(a.all - b.all) * 100, sum = list.reduce(0) { $0 + $1.cpu }
        let mac = list.first { $0.id == "macos" }, rest = mac?.processes.first { $0.pid == 0 }?.cpu ?? 0
        ok(abs(whole - sum) < 5, "apps add up to the Mac: \(Fmt.pct(sum)) of \(Fmt.pct(whole)) (macOS \(Fmt.pct(mac?.cpu ?? 0)), of it no process's \(Fmt.pct(rest)))\(x > 0 ? "" : " ")")
        ok(mac?.processes.contains { $0.name == "WindowServer" || $0.name == "launchd" } == true, "including the parts macOS keeps private")
        // whose work it is
        ok(ask != nil, "macOS says which app a process works for")
        ok(simulated("/Users/a/Library/Developer/CoreSimulator/Devices/47E8/data/Containers/Bundle/Application/7B/Triage.app/Triage") == "47E8"
            && simulated("/Library/Developer/CoreSimulator/Volumes/iOS_26/Library/x.simruntime/Contents/Resources/RuntimeRoot/usr/libexec/backboardd") == ""
            && simulated("/Applications/Triage.app/Contents/MacOS/Triage") == nil, "a simulator's programs are told apart")
        ok(isMacOS("/usr/libexec/logd") && isMacOS("") && !isMacOS("/usr/local/bin/node") && !isMacOS("/opt/homebrew/bin/node") && !isMacOS("/Applications/A.app/Contents/MacOS/A"), "what's macOS's own")
        let stray = (mac?.processes ?? []).filter { $0.pid > 0 && (owner(of: $0.pid)?.contains(".app/") ?? false) }
        ok(stray.isEmpty, "nothing working for an app hides under macOS\(stray.isEmpty ? "" : ": " + stray.prefix(8).map(\.name).joined(separator: ", "))")
        print("     all: " + list.sorted { $0.memory > $1.memory }.prefix(40).map { "\($0.name) \($0.processes.count)" }.joined(separator: ", "))
        return bad
    }

    /// The simulated devices seen in this reading, by the id their folder has.
    private var phones: Set<String> = []
    private var phoneNames: [String: String] = [:]

    private func phoneName(_ id: String) -> String {
        if let n = phoneNames[id] { return n }
        let f = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Developer/CoreSimulator/Devices/\(id)/device.plist")
        let n = (NSDictionary(contentsOf: f)?["name"] as? String) ?? "iPhone"
        phoneNames[id] = n
        return n
    }

    /// Whose work a process is doing, as macOS itself keeps track of it (Activity Monitor goes by the same): a web page's process
    /// belongs to Safari or the app showing it, a virtual machine to Docker, a script to Terminal.
    private static let ask: (@convention(c) (pid_t) -> pid_t)? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }

    static func owner(of pid: pid_t) -> String? {
        guard let ask else { return nil }
        let r = ask(pid)
        guard r > 1, r != pid else { return nil }
        var b = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(r, &b, 4096) > 0 ? String(cString: b) : nil
    }

    /// The simulated device a path belongs to: its id, or "" for a part they all share. Nil: not a simulator's.
    static func simulated(_ path: String) -> String? {
        if let r = path.range(of: "/CoreSimulator/Devices/") { return String(path[r.upperBound...].prefix { $0 != "/" }) }
        return path.contains("/CoreSimulator/Volumes/") || path.contains("/CoreSimulator/Profiles/Runtimes/") || path.contains("/CoreSimulator.framework/") || path.contains(".simruntime/") ? "" : nil
    }

    private static let systemPrefixes = ["/System/", "/usr/", "/sbin/", "/bin/", "/Library/Apple/", "/private/"]
    static func isMacOS(_ path: String) -> Bool { path.isEmpty || (systemPrefixes.contains { path.hasPrefix($0) } && !path.hasPrefix("/usr/local/")) }

    private func group(for path: String, name: String, pid: pid_t) -> (key: String, display: String, bundle: String?) {
        if let phone = Self.simulated(path) {
            if !phone.isEmpty { phones.insert(phone) }
            return (AppUsage.simulator, "Simulator", nil)
        }
        // macOS's own programs working for an app: that app's, not macOS's
        if Self.isMacOS(path), !path.contains(".app/"), let o = Self.owner(of: pid), o.contains(".app/") || Self.simulated(o) != nil { return group(for: o, name: name, pid: 0) }
        // The first ".app/" in the path is the outermost bundle: Chrome's helpers live inside Google Chrome.app.
        if let r = path.range(of: ".app/") {
            let bundle = String(path[..<r.lowerBound]) + ".app"
            if let n = names[bundle] { return (bundle, n, bundle) }
            var n = FileManager.default.displayName(atPath: bundle)
            if n.hasSuffix(".app") { n = String(n.dropLast(4)) }
            names[bundle] = n
            return (bundle, n, bundle)
        }
        if Self.isMacOS(path) {
            return ("macos", "macOS", nil)
        }
        return ("proc:" + name, name, nil)
    }
}
