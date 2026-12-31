import Foundation
import CryptoKit

// MARK: - What each AI app may see and do through the connector (Settings › AI)
//
// Everything starts at looking only. The choices are kept with a seal made from a key in this Mac's Keychain, so a
// program that edits Triage's settings file behind its back gets looking only, not whatever it wrote. The PC has the same
// rules (Windows/Triage.Core/Remote/ConnectorStore.cs): change both together.

enum ConnectorLevel: String, Codable { case off, ask, allow }

struct ConnectorClient: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var seen: Date?
    var blocked = false
    var levels: [String: ConnectorLevel] = [:]
    /// Folders whose text files it may read.
    var folders: [String] = []

    func level(_ cat: String) -> ConnectorLevel {
        guard let k = ConnectorKind.all.first(where: { $0.id == cat }) else { return .off }
        let l = levels[cat] ?? k.start
        return k.choices.contains(l) ? l : k.choices.contains(.ask) && l == .allow ? .ask : .off
    }
}

/// One thing to decide about an AI app.
struct ConnectorKind: Identifiable {
    let id: String, title: String, hint: String, start: ConnectorLevel, choices: [ConnectorLevel]
    static let all: [ConnectorKind] = [
        .init(id: "look", title: "See how this Mac is doing", hint: "Processor, memory, disk, apps, network, servers, containers, crashes, and what happened earlier", start: .allow, choices: [.off, .allow]),
        .init(id: "names", title: "Find files", hint: "Names, places, sizes, and dates in your own folders. Never hidden or system files", start: .off, choices: [.off, .allow]),
        .init(id: "apps", title: "Quit apps", hint: "And end a stuck process. Force quitting always asks", start: .off, choices: [.off, .ask, .allow]),
        .init(id: "servers", title: "Run servers and containers", hint: "Start, stop, and restart containers, and stop what's on a port", start: .off, choices: [.off, .ask, .allow]),
        .init(id: "tidy", title: "Move and clear files", hint: "To the Trash, or into another folder. Always asks, and shows you exactly which", start: .off, choices: [.off, .ask]),
        .init(id: "computer", title: "Sound, screen, and sleep", hint: "Volume, screen off, sleep, and keeping this Mac awake", start: .off, choices: [.off, .ask, .allow]),
        .init(id: "phone", title: "Reach you", hint: "Send your phone an alert, or ask you a question. Quiet hours still count", start: .allow, choices: [.off, .allow]),
    ]
    static func title(_ id: String) -> String { id == "contents" ? "Folders it can read" : all.first { $0.id == id }?.title ?? id }
}

final class ConnectorStore: ObservableObject {
    static let shared = SystemMonitor.demo ? sample : ConnectorStore()
    /// For pictures: made-up choices, kept nowhere.
    private static var sample: ConnectorStore {
        let name = "triage.connector-sample", d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        let s = ConnectorStore(d, key: nil)
        s.turn(true); s.turnScripts(true); s.met("claude-desktop", "Claude"); s.met("claude", "Claude Code")
        s.set("claude") { $0.levels = ["names": .allow, "apps": .ask, "servers": .ask, "tidy": .ask]; $0.folders = [NSHomeDirectory() + "/Projects/website"] }
        return s
    }
    private struct Saved: Codable { var on = false; var clients: [ConnectorClient] = []; var scripts: Bool? }
    static let dataKey = "connector.settings", sealKey = "connector.seal"

    @Published private(set) var on = false
    /// The `triage` command in scripts: a switch of its own.
    @Published private(set) var scripts = false
    static let script = "script"
    /// Whether this one may ask for anything at all.
    func lets(_ id: String) -> Bool { id == Self.script ? scripts : on }
    @Published private(set) var clients: [ConnectorClient] = []
    /// The settings weren't the ones Triage wrote.
    private(set) var tampered = false
    private let d: UserDefaults, key: SymmetricKey?

    /// The tests bring their own settings and key.
    init(_ d: UserDefaults = .standard, key: SymmetricKey? = ConnectorStore.keychain()) {
        self.d = d; self.key = key
        guard let raw = d.data(forKey: Self.dataKey), let s = try? JSONDecoder().decode(Saved.self, from: raw) else { return }
        guard let key else { on = s.on; scripts = s.scripts ?? false; clients = s.clients; return }        // a build that can't use the Keychain has no seal to check
        if let seal = d.data(forKey: Self.sealKey), HMAC<SHA256>.isValidAuthenticationCode(seal, authenticating: raw, using: key) { on = s.on; scripts = s.scripts ?? false; clients = s.clients; return }
        tampered = true
        on = s.on
        clients = s.clients.map { ConnectorClient(id: $0.id, name: $0.name, seen: $0.seen, blocked: $0.blocked) }
        save()
    }

    private static func keychain() -> SymmetricKey? {
        if let k = RemoteKeychain.get("connector-seal"), k.count == 32 { return SymmetricKey(data: k) }
        let k = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        return RemoteKeychain.set(k, for: "connector-seal") ? SymmetricKey(data: k) : nil
    }

    private func save() {
        guard let raw = try? JSONEncoder().encode(Saved(on: on, clients: clients, scripts: scripts)) else { return }
        d.set(raw, forKey: Self.dataKey)
        if let key { d.set(Data(HMAC<SHA256>.authenticationCode(for: raw, using: key)), forKey: Self.sealKey) }
    }

    // MARK: Changing it (main thread)

    func turn(_ v: Bool) { on = v; save() }
    func turnScripts(_ v: Bool) { scripts = v; if v { met(Self.script, "A script", now: nil) }; save() }
    func set(_ id: String, _ change: (inout ConnectorClient) -> Void) {
        guard let i = clients.firstIndex(where: { $0.id == id }) else { return }
        change(&clients[i]); save()
    }
    func forget(_ id: String) { clients.removeAll { $0.id == id }; save() }

    /// This app just asked for something (or was just connected). A new one starts at looking only.
    @discardableResult func met(_ id: String, _ name: String, now: Date? = Date()) -> ConnectorClient {
        if let i = clients.firstIndex(where: { $0.id == id }) {
            // once a minute is often enough to write down
            if let now, clients[i].seen.map({ now.timeIntervalSince($0) > 60 }) ?? true { clients[i].seen = now; save() }
            return clients[i]
        }
        let c = ConnectorClient(id: id, name: name, seen: now)
        clients.append(c)
        if clients.count > 40, let old = clients.indices.dropLast().min(by: { (clients[$0].seen ?? .distantPast) < (clients[$1].seen ?? .distantPast) }) { clients.remove(at: old) }
        save()
        return c
    }

    // MARK: Who's asking

    static let known: [(id: String, name: String, aka: [String])] = [
        ("claude-desktop", "Claude", ["claude-ai", "claude-desktop", "claude"]), ("claude", "Claude Code", ["claude-code"]),
        ("codex", "Codex", ["codex-mcp-client", "codex"]), ("cursor", "Cursor", ["cursor-vscode", "cursor"]),
        ("gemini", "Gemini CLI", ["gemini-cli-mcp-client", "gemini-cli"]), ("windsurf", "Windsurf", ["windsurf", "windsurf-client"]),
        ("script", "A script", []), ("vscode", "VS Code", ["visual studio code", "visual-studio-code", "vscode"]),
    ]
    /// `as` is what Triage wrote in that app's settings; without it, what the app calls itself. A name is only a label: any
    /// program you run could use it, so nothing here counts as proof of who's asking.
    static func who(as given: String, client: String) -> (id: String, name: String) {
        if let k = known.first(where: { $0.id == given }) { return (k.id, k.name) }
        let said = plain(client.isEmpty ? given : client, 40)
        if let k = known.first(where: { $0.aka.contains(said.lowercased()) }) { return (k.id, k.name) }
        let slug = String(said.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" })
        return slug.contains(where: { $0 != "-" }) ? ("other:" + slug, said) : ("other", "Another AI app")
    }

    /// One line with nothing hidden in it: no line breaks, and none of the marks that make text read backwards.
    static func plain(_ s: String, _ most: Int = 200) -> String {
        let t = String(s.unicodeScalars.map { u -> Character in
            CharacterSet.controlCharacters.contains(u) || CharacterSet.newlines.contains(u) || [.format, .lineSeparator, .paragraphSeparator].contains(u.properties.generalCategory) ? " " : Character(u)
        }).trimmingCharacters(in: .whitespaces)
        return t.count > most ? String(t.prefix(most - 1)) + "…" : t
    }
}

/// Files the connector never opens, whatever folder they're in.
enum ConnectorFiles {
    static func secret(_ path: String) -> Bool {
        let n = (path as NSString).lastPathComponent.lowercased(), e = (n as NSString).pathExtension
        if n.hasPrefix(".") || n.hasPrefix("id_rsa") || n.hasPrefix("id_ed25519") || n.hasPrefix("id_ecdsa") || n.hasPrefix("id_dsa") { return true }
        if ["pem", "key", "p8", "p12", "pfx", "ppk", "jks", "keystore", "kdbx", "kdb", "keychain", "keychain-db", "ovpn", "gpg", "asc", "pgp", "agekey", "tfstate", "tfvars", "env", "mobileprovision", "rdp"].contains(e) { return true }
        return ["password", "passwd", "credential", "secret", "adminsdk", "service-account", "service_account", "serviceaccount", "private-key", "private_key", "privatekey",
                "authkey", "apikey", "api-key", "api_key", "wallet", "seed-phrase", "seed phrase", "recovery-code", "recovery code", "backup-code", "backup code"].contains { n.contains($0) } || n.contains("token") && !n.contains("tokeniz")
    }
    /// Inside one of these folders, once every shortcut along the way has been followed.
    static func inside(_ path: String, _ folders: [String]) -> Bool {
        let p = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        return folders.contains { f in let r = URL(fileURLWithPath: f).standardizedFileURL.resolvingSymlinksInPath().path; return p == r || p.hasPrefix(r.hasSuffix("/") ? r : r + "/") }
    }
    static let part = 60_000
    /// Text from `offset`, cut between letters. nil: it isn't text.
    static func text(_ d: Data) -> (String, Int)? {
        if d.contains(0) { return nil }
        for cut in 0..<4 where d.count >= cut { if let s = String(data: d.dropLast(cut), encoding: .utf8) { return (s, d.count - cut) } }
        return nil
    }
}
