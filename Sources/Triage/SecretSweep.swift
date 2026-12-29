import Foundation
import CryptoKit

// Secrets Sweep: where it looks, and how much each find matters.
//
// It never runs anything (not even git: a project's own settings can make git run a program), never changes a file unless you
// press the button for it, never tries a key to see if it works, and never keeps one: what's remembered is a print of it that
// can't be turned back. Windows has the same (Triage.Core/Sweep/SecretSweep.cs): change both together.

/// place: "git" (tracked: it goes wherever the project goes), "remote" (in the project's own Git address), "synced" (a folder that's
/// copied online), "history", "agent" (in an agent's record: it was sent to the company that runs it), "download", "disk".
struct SecretPlace: Codable, Equatable { var path: String, line: Int, place: String, project: String }
/// One secret, everywhere it was found.
struct SecretFind: Codable, Identifiable {
    var print: String, what: String, shown: String, sure: Bool, places: [SecretPlace]
    var id: String { print }
    var level: String { let p = Set(places.map(\.place)); return !p.isDisjoint(with: ["git", "remote", "synced"]) ? "high" : !p.isDisjoint(with: ["agent", "history", "download"]) ? "mid" : "low" }
    var worst: [SecretPlace] { let o = ["git", "remote", "synced", "agent", "history", "download", "disk"]; return places.enumerated().sorted { let a = o.firstIndex(of: $0.element.place) ?? 9, b = o.firstIndex(of: $1.element.place) ?? 9; return a == b ? $0.offset < $1.offset : a < b }.map(\.element) }
    /// Where to turn the old one off. nil when nobody can know.
    var fix: String? {
        ["Anthropic key": "https://console.anthropic.com/settings/keys", "OpenAI key": "https://platform.openai.com/api-keys", "GitHub token": "https://github.com/settings/tokens", "GitLab token": "https://gitlab.com/-/user_settings/personal_access_tokens", "AWS key": "https://console.aws.amazon.com/iam/home#/security_credentials",
         "Google API key": "https://console.cloud.google.com/apis/credentials", "Google sign-in secret": "https://console.cloud.google.com/apis/credentials", "Slack token": "https://api.slack.com/apps", "Slack webhook": "https://api.slack.com/apps", "Stripe key": "https://dashboard.stripe.com/apikeys", "SendGrid key": "https://app.sendgrid.com/settings/api_keys",
         "Twilio key": "https://console.twilio.com", "npm token": "https://www.npmjs.com/settings/~/tokens", "PyPI token": "https://pypi.org/manage/account/token/", "Hugging Face token": "https://huggingface.co/settings/tokens", "Cloudflare token": "https://dash.cloudflare.com/profile/api-tokens", "DigitalOcean token": "https://cloud.digitalocean.com/account/api/tokens",
         "Supabase key": "https://supabase.com/dashboard/account/tokens", "Groq key": "https://console.groq.com/keys", "xAI key": "https://console.x.ai"][what]
    }
}

final class SecretSweep {
    private let home: String, key: SymmetricKey; private var found: [String: SecretFind] = [:], order: [String] = []
    private(set) var files = 0
    /// The folder being looked in, for the page; and whether to stop.
    var now: (String) -> Void = { _ in }, stop: () -> Bool = { false }
    /// key: this Mac's own, so a print means nothing anywhere else.
    init(_ home: String, key: SymmetricKey) { self.home = home; self.key = key }
    func print(_ secret: String) -> String { HMAC<SHA256>.authenticationCode(for: Data(secret.utf8), using: key).prefix(12).map { String(format: "%02X", $0) }.joined() }
    /// The worst first.
    var finds: [SecretFind] {
        let r = ["high": 0, "mid": 1, "low": 2]
        return order.compactMap { found[$0] }.enumerated().sorted { a, b in
            let x = (r[a.element.level]!, a.element.sure ? 0 : 1, -a.element.places.count, a.offset), y = (r[b.element.level]!, b.element.sure ? 0 : 1, -b.element.places.count, b.offset); return x < y
        }.map(\.element)
    }

    private static let skip: Set<String> = ["node_modules", ".git", "bin", "obj", "dist", "build", "out", "target", ".next", ".nuxt", ".venv", "venv", "__pycache__", "vendor", "pods", "deriveddata", ".build", ".gradle", ".cache", ".turbo", "coverage", "site-packages", ".tox", ".terraform", "bower_components", ".svn", ".hg", "library", "appdata"]
    private static let not: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "ico", "icns", "bmp", "tif", "tiff", "heic", "psd", "svg", "mp3", "mp4", "mov", "avi", "mkv", "wav", "flac", "m4a", "ogg", "zip", "gz", "tar", "7z", "rar", "xz", "bz2", "dmg", "iso", "exe", "dll", "so", "dylib", "pdb", "class", "jar", "wasm", "o", "a", "lib", "apk", "ipa", "aab", "msi", "pdf", "docx", "xlsx", "pptx", "ttf", "otf", "woff", "woff2", "eot", "sqlite", "db", "map", "lock", "sum", "pyc", "bin", "dat", "pack", "idx", "car", "nib", "pkg"]
    private static let locks: Set<String> = ["package-lock.json", "pnpm-lock.yaml", "yarn.lock", "composer.lock", "package.resolved", "packages.lock.json"]
    static let mostFiles = 60_000

    private func add(_ h: SecretHit, _ p: SecretPlace) {
        let id = print(h.secret)
        if found[id] == nil { found[id] = SecretFind(print: id, what: h.what, shown: h.shown, sure: h.sure, places: []); order.append(id) }
        if found[id]!.places.count < 50, !found[id]!.places.contains(where: { $0.path == p.path && $0.place == p.place }) { found[id]!.places.append(p) }
    }
    private static func text(_ f: String, most: Int = 2_000_000) -> String? {
        var s = stat(); guard lstat(f, &s) == 0, s.st_mode & S_IFMT == S_IFREG, s.st_size > 0, s.st_size <= most, s.st_flags & UInt32(0x4000_0000) == 0 else { return nil }      // SF_DATALESS, in the cloud only: reading it would download it
        guard let d = FileManager.default.contents(atPath: f) else { return nil }
        if d.count > 1, d[0] == 0xFF, d[1] == 0xFE { return String(data: d, encoding: .utf16) }
        return d.prefix(8000).contains(0) ? nil : String(decoding: d, as: UTF8.self)
    }
    /// Settings, where a value has no quotes.
    private static func loose(_ f: String) -> Bool {
        let n = (f as NSString).lastPathComponent.lowercased()
        return n.hasPrefix(".env") || [".npmrc", ".netrc", "_netrc", ".pypirc", ".git-credentials", "credentials", ".zshrc", ".bashrc"].contains(n) || ["env", "ini", "cfg", "conf", "properties", "toml", "yml", "yaml", "tfvars", "sh", "ps1", "bat", "cmd", "txt", "log"].contains((n as NSString).pathExtension)
    }

    // MARK: A project

    func project(_ folder: String) {
        now(folder); let fm = FileManager.default, name = (folder as NSString).lastPathComponent, git = Self.tracked(folder), synced = Self.synced(folder)
        if let c = Self.text(folder + "/.git/config") { for h in SecretRead.text(c, loose: true) { add(h, SecretPlace(path: folder + "/.git/config", line: h.line, place: "remote", project: name)) } }
        var todo = [""], n = 0
        while let d = todo.popLast(), !stop(), n < Self.mostFiles {
            for x in (try? fm.contentsOfDirectory(atPath: folder + "/" + d)) ?? [] {
                let rel = d.isEmpty ? x : d + "/" + x, f = folder + "/" + rel; var s = stat()
                guard lstat(f, &s) == 0 else { continue }
                if s.st_mode & S_IFMT == S_IFDIR { if !Self.skip.contains(x.lowercased()) { if fm.fileExists(atPath: f + "/.git") { project(f) } else { todo.append(rel) } }; continue }
                if s.st_mode & S_IFMT != S_IFREG || Self.not.contains((x as NSString).pathExtension.lowercased()) || Self.locks.contains(x.lowercased()) || x.contains(".min.") { continue }
                n += 1
                autoreleasepool {
                    guard let t = Self.text(f) else { return }
                    files += 1
                    // tests are full of made-up ones: only keys with a shape of their own count there
                    let pretend = Rx.has("/" + rel, #"/(tests?|__tests__|specs?|fixtures?|mocks?|examples?|testdata)/|[._-](test|spec)\.\w+$|\.(example|sample|template|dist)$|/test_[^/]+$"#)
                    for h in SecretRead.text(t, loose: Self.loose(f)) where h.sure || !pretend { add(h, SecretPlace(path: f, line: h.line, place: git?.contains(rel) == true ? "git" : synced ? "synced" : "disk", project: name)) }
                }
            }
        }
    }
    private static func synced(_ f: String) -> Bool { let p = f.lowercased(); return ["/onedrive", "/dropbox", "/google drive", "/my drive/", "/icloud drive", "/library/mobile documents", "/library/cloudstorage"].contains { p.contains($0) } }

    /// The files Git keeps, from its own list (.git/index). nil: not a Git project, or a kind of list Triage can't read.
    static func tracked(_ folder: String) -> Set<String>? {
        var g = folder + "/.git"; let fm = FileManager.default
        if let l = try? String(contentsOfFile: g, encoding: .utf8), l.hasPrefix("gitdir: ") { let p = l.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines); g = p.hasPrefix("/") ? p : folder + "/" + p }
        guard let d = fm.contents(atPath: g + "/index") else { return nil }
        let b = [UInt8](d); func i(_ at: Int) -> Int { Int(b[at]) << 24 | Int(b[at + 1]) << 16 | Int(b[at + 2]) << 8 | Int(b[at + 3]) }
        guard b.count > 12, i(0) == 0x4449_5243, (2...4).contains(i(4)) else { return nil }
        // ids are 20 letters long, or 32 in the newer kind
        let v = i(4), n = i(8), id = ((try? String(contentsOfFile: g + "/config", encoding: .utf8)) ?? "").lowercased().range(of: #"objectformat\s*=\s*sha256"#, options: .regularExpression) != nil ? 32 : 20
        var o = Set<String>(), at = 12, last: [UInt8] = []
        for _ in 0..<n {
            let start = at; at += 40 + id; guard at + 4 < b.count else { return nil }
            let flags = Int(b[at]) << 8 | Int(b[at + 1]); at += 2; if v >= 3, flags & 0x4000 != 0 { at += 2 }
            var cut = 0
            if v == 4 { cut = Int(b[at] & 127); while b[at] & 128 != 0 { at += 1; guard at < b.count else { return nil }; cut = (cut + 1) << 7 | Int(b[at] & 127) }; at += 1 }
            guard at < b.count, let e = b[at...].firstIndex(of: 0), cut <= last.count || v < 4 else { return nil }
            last = v == 4 ? Array(last.dropLast(cut)) + b[at..<e] : Array(b[at..<e]); at = v == 4 ? e + 1 : start + ((e - start + 8) & ~7)
            o.insert(String(decoding: last, as: UTF8.self))
        }
        return o
    }

    // MARK: Everywhere else

    static func histories(_ home: String) -> [String] { [".zsh_history", ".bash_history", ".python_history", ".node_repl_history", ".psql_history", ".mysql_history", ".local/share/fish/fish_history"].map { home + "/" + $0 } }
    /// The Mac asks you about Downloads the first time, so only when you press Look.
    func yours() {
        now("Command history"); for f in Self.histories(home) { if let t = Self.history(f) { files += 1; for h in SecretRead.text(t, loose: true) { add(h, SecretPlace(path: f, line: h.line, place: "history", project: "")) } } }
        for x in [".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile", ".git-credentials", ".npmrc", ".pypirc", ".netrc"] { let f = home + "/" + x; if let t = Self.text(f) { files += 1; for h in SecretRead.text(t, loose: true) { add(h, SecretPlace(path: f, line: h.line, place: "disk", project: "")) } } }
        now("Downloads"); let d = home + "/Downloads"
        for x in (try? FileManager.default.contentsOfDirectory(atPath: d)) ?? [] { if stop() { return }; if Self.not.contains((x as NSString).pathExtension.lowercased()) { continue }; if let t = Self.text(d + "/" + x, most: 300_000) { files += 1; for h in SecretRead.text(t, loose: Self.loose(x)) where h.sure { add(h, SecretPlace(path: d + "/" + x, line: h.line, place: "download", project: "")) } } }
    }
    private static func history(_ f: String) -> String? { FileManager.default.contents(atPath: f).flatMap { $0.count > 20_000_000 ? nil : String(decoding: $0, as: UTF8.self) } }

    /// What agents wrote down is what was sent to the company that runs them. Only keys with a shape of their own.
    func agents(since: Double) {
        for r in GuardTrail.runs(home, since: since, most: 400) {
            if stop() { return }; now(r.from + " sessions"); files += 1
            GuardTrail.lines(r.file) { l in
                let t = String(decoding: l.prefix(400_000), as: UTF8.self)
                for h in SecretRead.sure(t) where h.what != "Private key" && h.what != "Password in a web address" { add(h, SecretPlace(path: r.file, line: 0, place: "agent", project: "\(r.from) in \(r.project)")) }
                return !stop()
            }
        }
    }

    /// Takes the lines with this secret out of a command history, and leaves the rest. How many it took, or nil when it couldn't.
    func clear(_ file: String, _ print: String) -> Int? {
        guard Self.histories(home).contains(file), let d = FileManager.default.contents(atPath: file) else { return nil }
        // by line, in bytes: a history can hold letters in its own code, and those have to come out as they went in
        let l = d.split(separator: 0x0A, omittingEmptySubsequences: false), keep = l.filter { x in !SecretRead.text(String(decoding: x, as: UTF8.self), loose: true).contains { self.print($0.secret) == print } }
        if keep.count == l.count { return 0 }
        let real = URL(fileURLWithPath: file).resolvingSymlinksInPath(), mode = (try? FileManager.default.attributesOfItem(atPath: real.path))?[.posixPermissions] ?? 0o600
        guard (try? Data(keep.joined(separator: [0x0A])).write(to: real, options: .atomic)) != nil else { return nil }
        try? FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: real.path)
        found[print]?.places.removeAll { $0.path == file }; if found[print]?.places.isEmpty == true { found[print] = nil }
        return l.count - keep.count
    }
}

/// The last sweep, the folders you added, and the finds you said to leave. Prints, places, and "ghp_••••4f2a": never a secret.
final class SweepStore: ObservableObject {
    struct Kept: Codable { var at = 0.0, files = 0, stopped = false, finds: [SecretFind] = [], folders: [String] = [], left: [String] = [] }
    static let shared = SystemMonitor.demo ? SweepDemo.store : SweepStore(GuardLog.folder + "/secrets-sweep.json", NSHomeDirectory(), key: SweepStore.keychain)
    @Published var last = Kept()
    @Published private(set) var busy = false
    @Published private(set) var place = ""
    private let file: String, home: String, key: () -> SymmetricKey; private let lock = NSLock(); private var halt = false
    init(_ file: String, _ home: String, key: @escaping () -> SymmetricKey) { self.file = file; self.home = home; self.key = key; if let d = FileManager.default.contents(atPath: file), let k = try? JSONDecoder().decode(Kept.self, from: d) { last = k } }
    static func keychain() -> SymmetricKey { if let k = RemoteKeychain.get("sweep-print"), k.count == 32 { return SymmetricKey(data: k) }; let k = Data((0..<32).map { _ in UInt8.random(in: 0...255) }); _ = RemoteKeychain.set(k, for: "sweep-print"); return SymmetricKey(data: k) }
    private func save() { if let d = try? JSONEncoder().encode(last) { FileManager.default.createFile(atPath: file, contents: d, attributes: [.posixPermissions: 0o600]) } }
    var shown: [SecretFind] { last.finds.filter { !last.left.contains($0.print) } }

    /// The folders agents worked in lately, and yours. Not on the main thread.
    func folders(_ yours: [String]) -> [String] {
        let isFolder = { (f: String) -> Bool in var d: ObjCBool = false; return FileManager.default.fileExists(atPath: f, isDirectory: &d) && d.boolValue }; var have = Set<String>()
        let l = (GuardTrail.runs(home, since: Date().timeIntervalSince1970 - 90 * 86400, most: 400).map(\.folder).filter { Tripwire.looked($0, home) } + yours).map { $0.count > 1 && $0.hasSuffix("/") ? String($0.dropLast()) : $0 }.filter { $0.count > 3 && $0 != home && have.insert($0).inserted && isFolder($0) }
        return l.filter { f in !l.contains { $0 != f && GuardPaths.within(f, $0) } }      // one inside another is looked in once
    }
    /// Main thread. A second press while it's looking does nothing.
    func look() {
        if busy { return }; busy = true; lock.withLock { halt = false }; let yours = last.folders
        Thread.detachNewThread { [self] in
            Thread.current.qualityOfService = .utility
            let s = SecretSweep(home, key: key()); var told = 0.0
            s.stop = { self.lock.withLock { self.halt } }; s.now = { w in let t = Date().timeIntervalSince1970; if t - told > 0.3 { told = t; DispatchQueue.main.async { self.place = w } } }
            for f in folders(yours) where !s.stop() { s.project(f) }
            if !s.stop() { s.yours() }; if !s.stop() { s.agents(since: Date().timeIntervalSince1970 - 90 * 86400) }
            let finds = s.finds, files = s.files, stopped = s.stop()
            DispatchQueue.main.async { self.last.at = Date().timeIntervalSince1970; self.last.files = files; self.last.stopped = stopped; self.last.finds = finds; self.busy = false; self.place = ""; self.save() }
        }
    }
    func halted() { lock.withLock { halt = true } }
    func leave(_ print: String, _ on: Bool = true) { last.left.removeAll { $0 == print }; if on { last.left.append(print) }; save() }
    func folder(_ f: String, _ on: Bool) { last.folders.removeAll { $0 == f }; if on { last.folders.append(f) }; save() }
    /// nil: it couldn't.
    func clear(_ history: String, _ print: String) -> Int? {
        guard let n = SecretSweep(home, key: key()).clear(history, print) else { return nil }
        for i in last.finds.indices where last.finds[i].print == print { last.finds[i].places.removeAll { $0.path == history } }
        last.finds.removeAll { $0.places.isEmpty }; save(); return n
    }

    // MARK: In words
    static func say(_ p: SecretPlace) -> String {
        switch p.place {
        case "git": return "Saved in Git with \(p.project), so everyone with the project has it"
        case "remote": return "In \(p.project)'s own Git address"
        case "synced": return "In a folder that's copied online"
        case "history": return "Typed into a command, and still in its history"
        case "agent": return "Seen by \(p.project), so it was sent to the company that runs it"
        case "download": return "In Downloads"
        default: return p.project.isEmpty ? "In your own settings, only on this Mac" : "In \(p.project), only on this Mac"
        }
    }
    /// What to do about it, the worst place first.
    static func act(_ f: SecretFind) -> String {
        switch f.level {
        case "high": return "Make a new one, then turn this one off. Deleting the line isn't enough: older copies keep it."
        case "mid": return f.places.contains { $0.place == "agent" } ? "If it matters, make a new one, and turn this one off." : "Take it out of there, or make a new one if someone else uses this Mac."
        default: return "Fine where it is, as long as the file stays out of Git and off shared folders."
        }
    }
}
