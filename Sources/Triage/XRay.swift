import Foundation
import Security
import CryptoKit
import Darwin

// Process X-Ray: everything there is to know about one running process, from the Mac itself. Nothing is looked up online, and
// nothing is kept. Windows has the same (Triage.Core/XRay/XRay.cs): change both together.

/// Who made a file. kind: "system" (Apple), "signed", "local" (signed by the computer that built it, with no name), "unsigned",
/// "broken" (changed since it was signed), or "unknown" (couldn't be read).
struct Maker: Equatable {
    var kind: String, who = ""
    var say: String {
        switch kind {
        case "system": return "Apple, and the signature is intact"
        case "signed": return "\(who), and the signature is intact"
        case "local": return "Signed only by the computer that built it, so there's no name on it"
        case "unsigned": return "Nobody signed it, so there's no way to tell who made it"
        case "broken": return "Changed since \(who.isEmpty ? "its maker" : who) signed it"
        default: return "macOS wouldn't let Triage read it"
        }
    }
}
/// A process somewhere in the family. gone: it has finished, so only its number is left.
struct Kin: Equatable { var pid: Int32, name: String, started: Double, gone = false }
struct Talk: Hashable { var to: String, port: Int, state: String }
struct LoadedFile: Equatable { var path: String, by: Maker }

struct Scan {
    var pid: Int32 = 0, name = "", path = "", folder = "", command = "", user = "", version = "", hash = ""
    var started = 0.0, admin = false, locked = false, by = Maker(kind: "unknown")
    /// From the one that started it, up to the first.
    var from: [Kin] = [], kids: [Kin] = [], talks: [Talk] = [], ports: [(port: Int, everyone: Bool)] = []
    var startsBy: [String] = [], inside: [LoadedFile] = [], modules = 0, files: [String] = []
}

/// Words for a scan. Pure, so every case is tested.
enum XRaySay {
    static func ago(_ secs: Double) -> String {
        func n(_ v: Double, _ w: String) -> String { "\(Int(v)) \(w)\(Int(v) == 1 ? "" : "s") ago" }
        let m = secs / 60; return secs < 60 ? "just now" : m < 60 ? n(m, "minute") : m < 1440 ? n(m / 60, "hour") : n(m / 1440, "day")
    }
    static func headline(_ s: Scan, _ now: Double) -> String {
        let when = s.started > 0 ? " " + ago(now - s.started) : ""
        if let by = s.from.first(where: { !$0.gone && $0.pid > 1 }) { return "\(by.name) started \(s.name)\(when)." }
        return s.started > 0 ? "\(s.name) started\(when)." : "\(s.name) is part of macOS."
    }
    /// Where programs don't usually live, and where a download or a script can write without asking.
    static func odd(_ path: String) -> Bool { let p = path.lowercased(); return ["/downloads/", "/.trash/", "/users/shared/"].contains { p.contains($0) } || ["/tmp/", "/private/tmp/", "/var/tmp/", "/private/var/tmp/", "/var/folders/", "/private/var/folders/"].contains { p.hasPrefix($0) } }
    private static let own: Set<String> = ["launchd", "kernel_task", "windowserver", "finder", "dock", "loginwindow", "systemuiserver", "mds", "mdworker", "cfprefsd", "securityd", "trustd", "syspolicyd", "coreaudiod", "opendirectoryd", "tccd"]
    /// Facts worth a second look, the most telling first. Not a verdict: plenty of good software does one of these.
    static func notes(_ s: Scan) -> [String] {
        var l: [String] = []; let file = (s.path as NSString).lastPathComponent, p = s.path.lowercased(), nobody = ["unsigned", "local"].contains(s.by.kind)
        if own.contains(file.lowercased()), !["/system/", "/usr/", "/sbin/", "/bin/"].contains(where: p.hasPrefix) { l.append("It's called \(file), like a part of macOS, but it isn't where macOS keeps that.") }
        if s.by.kind == "broken" { l.append("The file was changed after it was signed.") }
        if odd(s.path) { l.append("It runs from \(p.contains("/downloads/") ? "Downloads" : p.contains("/.trash/") ? "the Trash" : p.contains("/users/shared/") ? "a folder everyone can write in" : "a folder for temporary files"), where programs don't usually live.") }
        if nobody, s.admin || !s.startsBy.isEmpty { l.append("Nobody put their name on it, and it \(s.admin ? "runs as administrator" : "starts by itself").") }
        let strange = s.inside.filter { ["unsigned", "local", "broken"].contains($0.by.kind) && odd($0.path) }
        if !strange.isEmpty { l.append("\(strange.count == 1 ? "A file" : "\(strange.count) files") from a temporary folder \(strange.count == 1 ? "is" : "are") loaded inside it.") }
        if Rx.has(s.command, #"base64\s+(-d|-D|--decode)\b.*\|\s*(ba|z)?sh\b|(curl|wget)\b[^|;]*\|\s*(sudo\s+)?(ba|z)?sh\b"#) { l.append("Its command fetches or unscrambles something and runs it straight away.") }
        let open = Set(s.ports.filter(\.everyone).map(\.port)).sorted(); if !open.isEmpty { l.append("Other computers on your network can reach it, on port \(open.prefix(4).map(String.init).joined(separator: ", ")).") }
        return l
    }
    static func port(_ p: Int) -> String { [443: "secure web", 80: "web", 22: "SSH", 53: "names", 3389: "Remote Desktop", 5900: "Screen Sharing", 445: "file sharing", 25: "sending mail", 465: "sending mail", 587: "sending mail", 993: "mail", 143: "mail", 5432: "PostgreSQL", 3306: "MySQL", 6379: "Redis", 27017: "MongoDB", 5223: "Apple notifications", 5228: "Google notifications", 1883: "devices", 8883: "devices"][p] ?? "" }
    /// A number can be given to a new process after the old one ends: only an older one can be the parent.
    static func couldBe(_ parent: Double, _ child: Double) -> Bool { parent > 0 && child > 0 && parent <= child + 0.05 }
    /// Everything on the page as text, for pasting somewhere. The command is already masked.
    static func text(_ s: Scan, _ now: Double) -> String {
        var b = ["\(s.name) (\(s.pid))"]; func l(_ k: String, _ v: String) { if !v.isEmpty { b.append("\(k): \(v)") } }
        l("File", s.path); l("Made by", s.by.say); l("SHA-256", s.hash); l("Command", s.command); l("Folder", s.folder); l("Runs as", s.user); l("Started by", s.from.map { $0.gone ? "finished (\($0.pid))" : "\($0.name) (\($0.pid))" }.joined(separator: " < "))
        l("Starts by itself", s.startsBy.joined(separator: ", ")); l("Connected to", s.talks.map { "\($0.to):\($0.port)" }.joined(separator: ", ")); l("Listening on", s.ports.map { "\($0.port)" + ($0.everyone ? " (everyone)" : "") }.joined(separator: ", "))
        notes(s).forEach { b.append("Worth a look: " + $0) }; return b.joined(separator: "\n")
    }
}

enum XRayer {
    struct One { var pid: Int32, parent: Int32, started: Double, uid: uid_t, short: String }

    static func everyone() -> [Int32: One] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0], n = 0; guard sysctl(&mib, 3, nil, &n, nil, 0) == 0, n > 0 else { return [:] }
        n += n / 5; var l = [kinfo_proc](repeating: kinfo_proc(), count: n / MemoryLayout<kinfo_proc>.stride); n = l.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 3, &l, &n, nil, 0) == 0 else { return [:] }
        var o: [Int32: One] = [:]
        for k in l.prefix(n / MemoryLayout<kinfo_proc>.stride) where k.kp_proc.p_pid >= 0 {
            let t = k.kp_proc.p_starttime; o[k.kp_proc.p_pid] = One(pid: k.kp_proc.p_pid, parent: k.kp_eproc.e_ppid, started: Double(t.tv_sec) + Double(t.tv_usec) / 1e6, uid: k.kp_eproc.e_ucred.cr_uid, short: text(k.kp_proc.p_comm))
        }
        return o
    }
    private static func text<T>(_ t: T) -> String { withUnsafeBytes(of: t) { b in String(decoding: b.prefix { $0 != 0 }, as: UTF8.self) } }
    static func path(_ pid: Int32) -> String { var b = [CChar](repeating: 0, count: 4096); return proc_pidpath(pid, &b, 4096) > 0 ? String(cString: b) : "" }
    static func name(_ o: One) -> String { let p = path(o.pid); return o.pid == 0 ? "kernel_task" : p.isEmpty ? o.short : (p as NSString).lastPathComponent }

    /// nil: it has finished. A moment the first time, so never on the main thread.
    static func read(_ pid: Int32) -> Scan? {
        let all = everyone(); guard let me = all[pid] else { return nil }
        var s = Scan(); s.pid = pid; s.name = name(me); s.started = me.started; s.path = path(pid); s.admin = me.uid == 0; s.locked = me.uid != getuid(); s.user = getpwuid(me.uid).map { String(cString: $0.pointee.pw_name) } ?? "\(me.uid)"
        s.command = GuardTrail.mask(Ancestry.args(pid).map { $0.contains(" ") || $0.isEmpty ? "\"\($0)\"" : $0 }.joined(separator: " "))
        var v = proc_vnodepathinfo(); if proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &v, Int32(MemoryLayout<proc_vnodepathinfo>.size)) > 0 { s.folder = text(v.pvi_cdir.vip_path) }
        if !s.path.isEmpty {
            s.by = made(s.path)
            if let r = s.path.range(of: ".app/"), let b = Bundle(path: String(s.path[..<r.lowerBound]) + ".app") { s.version = b.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
            if let f = FileHandle(forReadingAtPath: s.path) { var h = SHA256(); while let d = try? f.read(upToCount: 4 << 20), !d.isEmpty { h.update(data: d) }; try? f.close(); s.hash = h.finalize().map { String(format: "%02x", $0) }.joined() }
        }
        // the family
        var at = me, i = 0
        while i < 12, at.parent > 0, at.parent != at.pid {
            guard let p = all[at.parent], XRaySay.couldBe(p.started, at.started) || at.parent == 1 else { s.from.append(Kin(pid: at.parent, name: "", started: 0, gone: true)); break }
            s.from.append(Kin(pid: p.pid, name: name(p), started: p.started)); if p.pid == 1 { break }; at = p; i += 1
        }
        s.kids = all.values.filter { $0.parent == pid && $0.pid != pid }.map { Kin(pid: $0.pid, name: name($0), started: $0.started) }.sorted { $0.started > $1.started }
        opened(&s); inside(&s); s.startsBy = startup(s.path)
        return s
    }

    // MARK: Files and connections it has open (your own programs; macOS keeps the rest to itself)

    private static func opened(_ s: inout Scan) {
        let size = MemoryLayout<proc_fdinfo>.stride, room = proc_pidinfo(s.pid, PROC_PIDLISTFDS, 0, nil, 0); guard room > 0 else { return }
        var l = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(room) / size + 32); let got = proc_pidinfo(s.pid, PROC_PIDLISTFDS, 0, &l, Int32(l.count * size)); guard got > 0 else { return }
        var talks = Set<Talk>(), ports: [Int: Bool] = [:], files = Set<String>()
        for f in l.prefix(Int(got) / size) {
            if f.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
                var i = socket_fdinfo(); guard proc_pidfdinfo(s.pid, f.proc_fd, PROC_PIDFDSOCKETINFO, &i, Int32(MemoryLayout<socket_fdinfo>.size)) > 0, i.psi.soi_kind == Int32(SOCKINFO_TCP) else { continue }
                let t = i.psi.soi_proto.pri_tcp, n = t.tcpsi_ini, here = port(n.insi_lport), there = port(n.insi_fport), four = n.insi_vflag & UInt8(INI_IPV4) != 0
                if t.tcpsi_state == 1 { let a = address(n.insi_laddr, four); ports[here] = (ports[here] ?? false) || !loop(a); continue }       // listening
                let a = address(n.insi_faddr, four); guard there > 0, !loop(a), a != "0.0.0.0", a != "::" else { continue }
                talks.insert(Talk(to: a, port: there, state: t.tcpsi_state == 4 ? "connected" : t.tcpsi_state < 4 ? "connecting" : "closing"))
            } else if f.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
                var i = vnode_fdinfowithpath(); guard proc_pidfdinfo(s.pid, f.proc_fd, PROC_PIDFDVNODEPATHINFO, &i, Int32(MemoryLayout<vnode_fdinfowithpath>.size)) > 0 else { continue }
                let p = text(i.pvip.vip_path); if !p.isEmpty, !["/dev/", "/System/", "/usr/", "/Library/Caches/", "/private/var/db/"].contains(where: p.hasPrefix), p != "/", p != s.folder { files.insert(p) }
            }
        }
        s.talks = talks.sorted { ($0.state == "connected" ? 0 : 1, $0.to, $0.port) < ($1.state == "connected" ? 0 : 1, $1.to, $1.port) }; s.ports = ports.sorted { $0.key < $1.key }.map { (port: $0.key, everyone: $0.value) }; s.files = files.sorted()
    }
    private static func port(_ p: Int32) -> Int { Int(UInt16(truncatingIfNeeded: p).byteSwapped) }
    private static func loop(_ a: String) -> Bool { a == "::1" || a.hasPrefix("127.") || a.hasPrefix("::ffff:127.") }
    /// Sixteen bytes: an IPv6 address, or an IPv4 one in the last four.
    private static func address<T>(_ a: T, _ four: Bool) -> String {
        withUnsafeBytes(of: a) { b in four ? say4(b.loadUnaligned(fromByteOffset: 12, as: in_addr.self)) : say6(b.loadUnaligned(fromByteOffset: 0, as: in6_addr.self)) }
    }
    private static func say4(_ a: in_addr) -> String { var a = a, b = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN)); return inet_ntop(AF_INET, &a, &b, socklen_t(INET_ADDRSTRLEN)) == nil ? "" : String(cString: b) }
    private static func say6(_ a: in6_addr) -> String { var a = a, b = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN)); guard inet_ntop(AF_INET6, &a, &b, socklen_t(INET6_ADDRSTRLEN)) != nil else { return "" }; let s = String(cString: b); return s.hasPrefix("::ffff:") && s.contains(".") ? String(s.dropFirst(7)) : s }

    /// What's loaded inside it. macOS' own and the app's own say nothing, so only the rest.
    private static func inside(_ s: inout Scan) {
        var at: UInt64 = 0, seen = Set<String>(), n = 0; let home = s.path.range(of: ".app/").map { String(s.path[..<$0.lowerBound]) + ".app/" } ?? (s.path as NSString).deletingLastPathComponent + "/"
        while n < 60_000 {
            var r = proc_regionwithpathinfo(); guard proc_pidinfo(s.pid, PROC_PIDREGIONPATHINFO, at, &r, Int32(MemoryLayout<proc_regionwithpathinfo>.size)) > 0 else { break }
            n += 1; let i = r.prp_prinfo; if i.pri_protection & UInt32(VM_PROT_EXECUTE) != 0 { let p = text(r.prp_vip.vip_path); if !p.isEmpty { seen.insert(p) } }
            let next = i.pri_address &+ i.pri_size; if next <= at { break }; at = next
        }
        s.modules = seen.count
        let me = s.path; let rest = seen.filter { p in p != me && !p.hasPrefix(home) && !["/System/", "/usr/lib/", "/usr/libexec/", "/private/var/db/", "/Library/Apple/"].contains(where: p.hasPrefix) }.sorted().prefix(80).map { LoadedFile(path: $0, by: made($0)) }
        let order = ["broken": 0, "unsigned": 1, "local": 2, "unknown": 3, "signed": 4]; s.inside = rest.sorted { (order[$0.by.kind] ?? 5, $0.path) < (order[$1.by.kind] ?? 5, $1.path) }
    }

    // MARK: Who made a file

    private static let lock = NSLock()
    private static var makers: [String: (at: Date, by: Maker)] = [:]
    static func made(_ path: String) -> Maker {
        guard let at = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date else { return Maker(kind: "unknown") }
        lock.lock(); let kept = makers[path]; lock.unlock()
        if let kept, kept.at == at { return kept.by }
        let by = check(path); lock.lock(); makers[path] = (at, by); lock.unlock(); return by
    }
    private static func check(_ path: String) -> Maker {
        var c: SecStaticCode?; guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &c) == errSecSuccess, let c else { return Maker(kind: "unknown") }
        // the program itself, not every picture in its app: and nothing goes online for it
        let flags = SecCSFlags(rawValue: kSecCSDoNotValidateResources), r = SecStaticCodeCheckValidity(c, flags, nil)
        if r == errSecCSUnsigned { return Maker(kind: "unsigned") }
        var d: CFDictionary?; _ = SecCodeCopySigningInformation(c, SecCSFlags(rawValue: kSecCSSigningInformation), &d); let info = d as? [String: Any] ?? [:]
        let certs = info[kSecCodeInfoCertificates as String] as? [SecCertificate] ?? [], leaf = certs.first.flatMap { SecCertificateCopySubjectSummary($0) as String? } ?? ""
        // "Developer ID Application: Someone (TEAM123456)" is about how it was signed, not a name
        let who = leaf.hasPrefix("Apple Mac OS Application Signing") ? "Someone in the App Store" : leaf.components(separatedBy: ": ").last!.replacingOccurrences(of: #" \([A-Z0-9]{10}\)$"#, with: "", options: .regularExpression)
        if r != errSecSuccess { return Maker(kind: "broken", who: who) }
        var q: SecRequirement?; if SecRequirementCreateWithString("anchor apple" as CFString, [], &q) == errSecSuccess, let q, SecStaticCodeCheckValidity(c, flags, q) == errSecSuccess { return Maker(kind: "system", who: "Apple") }
        return certs.isEmpty ? Maker(kind: "local") : Maker(kind: "signed", who: who)
    }

    static func startup(_ path: String, _ dirs: [String] = [NSHomeDirectory() + "/Library/LaunchAgents", "/Library/LaunchAgents", "/Library/LaunchDaemons"]) -> [String] {
        guard !path.isEmpty else { return [] }; var o: [String] = []
        for d in dirs { for f in (try? FileManager.default.contentsOfDirectory(atPath: d)) ?? [] where f.hasSuffix(".plist") {
            guard let p = NSDictionary(contentsOfFile: d + "/" + f) as? [String: Any], (p["Disabled"] as? Bool) != true else { continue }
            let run = p["Program"] as? String ?? (p["ProgramArguments"] as? [String])?.first ?? ""
            if run == path || URL(fileURLWithPath: run).resolvingSymlinksInPath().path == path { o.append("\((f as NSString).deletingPathExtension), for \(d.hasSuffix("Daemons") ? "the whole Mac" : d.hasPrefix("/Library") ? "everyone on this Mac" : "you")") }
        } }
        return o.sorted()
    }
}
