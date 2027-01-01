import Foundation
import CryptoKit

// Agent Guard: what the agents on this Mac may do. Your rules, checked before each action.
//
// Two things keep this honest. A rule can only stop something or have it ask you: nothing here ever says yes for an agent,
// so its own permission prompts still come. And the rules carry a seal (like the connector's): changed by another program,
// they go back to asking about everything, never to allowing it. Windows has the same (Triage.Core/Guard/GuardRules.cs).

/// Level: off, ask, never. A rule Triage knows by what an action would do.
struct GuardKind: Identifiable {
    let id: String, title: String, hint: String, start: String, verb: String
    static let all: [GuardKind] = [
        .init(id: "wipe", title: "Delete a lot, or for good", hint: "Whole folders, uncommitted work, databases, disks. Not folders a build makes again, like node_modules", start: "ask", verb: "delete a lot at once"),
        .init(id: "secret", title: "Open passwords and keys", hint: ".env files, SSH keys, cloud credentials, and saved logins", start: "ask", verb: "open passwords or keys"),
        .init(id: "settings", title: "Change its own settings", hint: "An agent's permissions, hooks, and connectors, and Triage's own files", start: "ask", verb: "change what agents may do here"),
        .init(id: "history", title: "Rewrite shared history", hint: "Force pushing, or deleting a branch others can see", start: "ask", verb: "rewrite history others have"),
        .init(id: "online", title: "Put work online", hint: "Pushing, publishing, deploying, uploading, and opening pull requests", start: "off", verb: "put work online"),
        .init(id: "install", title: "Install software", hint: "New packages and apps, and scripts straight from the internet", start: "off", verb: "install software"),
        .init(id: "admin", title: "Use administrator power", hint: "sudo, and running as administrator", start: "off", verb: "use administrator power"),
        .init(id: "outside", title: "Change things outside the project", hint: "Files in other folders, and how this Mac is set up", start: "off", verb: "change something outside the project"),
    ]
}

struct GuardSet: Codable, Equatable {
    /// "never" (not even opened) or "look" (opened, never changed).
    struct Folder: Codable, Equatable { var path: String, level = "never" }
    /// Any command or address with these words in it.
    struct Words: Codable, Equatable { var text: String, level = "ask" }
    var on = false
    /// Agents it leaves alone.
    var skip: [String] = []
    var levels: [String: String] = [:], folders: [Folder] = [], words: [Words] = []

    func level(_ id: String) -> String {
        if let l = levels[id], ["off", "ask", "never"].contains(l) { return l }
        return GuardKind.all.first { $0.id == id }?.start ?? "off"
    }
    /// Which tools have to stop and check. Reading is by far the most common thing agents do, so it's only checked when a rule is about it.
    var reads: Bool { level("secret") != "off" || folders.contains { $0.level == "never" } }
    var anything: Bool { reads || !folders.isEmpty || !words.isEmpty || GuardKind.all.contains { level($0.id) != "off" } }
}

/// level: go, ask, never. why: "delete a lot at once", for a sentence that starts "Claude Code wants to".
struct GuardVerdict { var level = "go", rule = "", why = "" }

enum GuardRules {
    /// The strictest rule that fits wins.
    static func decide(_ a: GuardAct, _ s: GuardSet) -> GuardVerdict {
        var best = GuardVerdict()
        func take(_ level: String, _ rule: String, _ why: String) { if level == "never" && best.level != "never" || level == "ask" && best.level == "go" { best = GuardVerdict(level: level, rule: rule, why: why) } }
        for k in GuardKind.all where a.has(k.id) { take(s.level(k.id), k.title, k.verb) }
        for f in s.folders {
            let name = GuardPaths.tilde(f.path)
            // a command that names a folder above it, and wipes, takes this one with it
            let hit = a.paths.filter { GuardPaths.within($0.path, f.path) || $0.change && a.has("wipe") && GuardPaths.within(f.path, $0.path) }
            if hit.isEmpty { continue }
            if f.level == "never" { take("never", "Never touch \(name)", "touch \(name)") }
            else if hit.contains(where: { $0.change && !$0.maybe }) { take("never", "Look, don't change \(name)", "change something in \(name)") }
            else if hit.contains(where: \.maybe) { take("ask", "Look, don't change \(name)", "run something that could change \(name)") }
        }
        if ["run", "web", "tool"].contains(a.kind) {
            for w in s.words { let t = w.text.trimmingCharacters(in: .whitespaces); if !t.isEmpty, contains(a.kind == "tool" ? a.tool + " " + a.what : a.what, t) { take(w.level, "“\(t)”", "use “\(t)”") } }
        }
        return best
    }
    /// Words match whole words, with any amount of space between them. "*" stands for anything.
    private static func contains(_ text: String, _ words: String) -> Bool {
        let re = words.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)).replacingOccurrences(of: "\\*", with: "\\S*") }.joined(separator: "\\s+")
        return Rx.has(text, "(?<![\\w-])\(re)(?![\\w-])")
    }

    /// What the agent is told, so it stops instead of finding another way round.
    static func told(_ v: GuardVerdict, person: Bool, why: String = "") -> String {
        person ? "The person said no\(why.isEmpty ? "." : ": “\(why)”") Don't do this another way. Carry on without it, or tell them why you need it."
            : "Blocked by the person's rule in Triage: \(v.rule). Don't do this another way, and don't change the rule. If it's really needed, tell them, and they can do it or change it in Triage, under Agent Guard."
    }
}

/// Your rules, where they're kept, and which agents they're on for.
final class GuardStore: ObservableObject {
    static let shared = SystemMonitor.demo ? GuardDemo.store : GuardStore()
    static let dataKey = "guard.rules", sealKey = "guard.seal"
    @Published private(set) var rules = GuardSet()
    /// The rules weren't the ones Triage wrote, so everything they're about asks.
    @Published private(set) var tampered = false
    private let d: UserDefaults, key: SymmetricKey?

    /// The tests bring their own settings and key. writes: false for `triage guard`, which only reads what the running Triage wrote.
    init(_ d: UserDefaults = .standard, key: SymmetricKey? = GuardStore.keychain(), writes: Bool = true) {
        self.d = d; self.key = key
        guard let raw = d.data(forKey: Self.dataKey) else { return }
        let s = try? JSONDecoder().decode(GuardSet.self, from: raw)
        guard let key else { rules = s ?? GuardSet(); return }
        if let s, let seal = d.data(forKey: Self.sealKey), HMAC<SHA256>.isValidAuthenticationCode(seal, authenticating: raw, using: key) { rules = s; return }
        tampered = true; rules = Self.strict(s ?? GuardSet()); if writes { save() }
    }
    private static func strict(_ s: GuardSet) -> GuardSet { var s = s; for k in GuardKind.all where s.level(k.id) == "off" { s.levels[k.id] = "ask" }; for i in s.words.indices where !["ask", "never"].contains(s.words[i].level) { s.words[i].level = "ask" }; return s }

    static func keychain() -> SymmetricKey? {
        if let k = RemoteKeychain.get("guard-seal"), k.count == 32 { return SymmetricKey(data: k) }
        let k = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        return RemoteKeychain.set(k, for: "guard-seal") ? SymmetricKey(data: k) : nil
    }
    static func reading() -> GuardStore { GuardStore(key: RemoteKeychain.get("guard-seal").map { SymmetricKey(data: $0) }, writes: false) }
    private func save() {
        guard let raw = try? JSONEncoder().encode(rules) else { return }
        d.set(raw, forKey: Self.dataKey)
        if let key { d.set(Data(HMAC<SHA256>.authenticationCode(for: raw, using: key)), forKey: Self.sealKey) }
    }
    /// Main thread.
    func change(_ f: (inout GuardSet) -> Void) { f(&rules); tampered = false; save() }
}
