import Foundation
import AppKit

// MARK: - Putting Triage in an AI app's own list of connectors, and taking it out again
//
// Each app keeps that list in its own settings file. Triage adds one entry called "triage" and removes just that one.
// The first time it changes a file it leaves a copy beside it. A file it can't read is left alone, and the page offers the
// same lines to paste. The PC has the same (Windows/Triage.Core/Remote/ConnectorSetup.cs): change both together.

struct ConnectorApp: Identifiable {
    enum Way { case json(String, key: String), toml(String), claudeCode }
    let id: String, name: String, home: [String], way: Way, after: String
}

final class ConnectorSetup: ObservableObject {
    static let shared = ConnectorSetup()
    @Published private(set) var apps: [ConnectorApp] = []
    @Published private(set) var connected: Set<String> = []
    @Published private(set) var busy: String?
    private static var h: String { NSHomeDirectory() }

    static func all(_ h: String) -> [ConnectorApp] { [
        .init(id: "claude-desktop", name: "Claude", home: [h + "/Library/Application Support/Claude", "/Applications/Claude.app"],
              way: .json(h + "/Library/Application Support/Claude/claude_desktop_config.json", key: "mcpServers"), after: "Quit Claude and open it again to start using it."),
        .init(id: "claude", name: "Claude Code", home: [h + "/.claude"], way: .claudeCode, after: "It's there the next time you start Claude Code."),
        .init(id: "codex", name: "Codex", home: [h + "/.codex"], way: .toml(h + "/.codex/config.toml"), after: "It's there the next time you start Codex."),
        .init(id: "cursor", name: "Cursor", home: [h + "/.cursor"], way: .json(h + "/.cursor/mcp.json", key: "mcpServers"), after: "If Cursor asks, turn on Triage in its settings, under MCP."),
        .init(id: "gemini", name: "Gemini CLI", home: [h + "/.gemini"], way: .json(h + "/.gemini/settings.json", key: "mcpServers"), after: "It's there the next time you start Gemini CLI."),
        .init(id: "windsurf", name: "Windsurf", home: [h + "/.codeium/windsurf"], way: .json(h + "/.codeium/windsurf/mcp_config.json", key: "mcpServers"), after: "Open Windsurf again to start using it."),
        .init(id: "vscode", name: "VS Code", home: [h + "/Library/Application Support/Code/User"], way: .json(h + "/Library/Application Support/Code/User/mcp.json", key: "servers"), after: "VS Code asks whether you trust it the first time."),
    ] }

    func refresh() {
        if SystemMonitor.demo { apps = Self.all(Self.h).filter { ["claude-desktop", "claude", "cursor"].contains($0.id) }; connected = ["claude-desktop", "claude"]; return }
        let found = Self.all(Self.h).filter { $0.home.contains(where: FileManager.default.fileExists(atPath:)) }
        DispatchQueue.global(qos: .userInitiated).async {
            let on = Set(found.filter { Self.has($0) }.map(\.id))
            DispatchQueue.main.async { self.apps = found; self.connected = on }
        }
    }

    static func entry(_ id: String?, _ cmd: String) -> [String: Any] { ["command": cmd, "args": ["mcp"] + (id.map { ["--as", $0] } ?? [])] }

    static func has(_ a: ConnectorApp) -> Bool {
        switch a.way {
        case .json(let f, let k): return ((read(f)?[k] as? [String: Any])?["triage"] as? [String: Any]).map(isOurs) ?? false
        case .toml(let f): return (try? String(contentsOfFile: f, encoding: .utf8))?.contains(tomlBegin) ?? false
        case .claudeCode: return ((read(h + "/.claude.json")?["mcpServers"] as? [String: Any])?["triage"] as? [String: Any]).map(isOurs) ?? false
        }
    }
    private static func isOurs(_ e: [String: Any]) -> Bool { (e["args"] as? [String])?.first == "mcp" }
    private static func read(_ f: String) -> [String: Any]? { FileManager.default.contents(atPath: f).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } }

    /// nil when it worked, otherwise what to say.
    func connect(_ a: ConnectorApp, _ done: @escaping (String?) -> Void) { change(a, on: true, done) }
    func disconnect(_ a: ConnectorApp, _ done: @escaping (String?) -> Void) { change(a, on: false, done) }

    private func change(_ a: ConnectorApp, on: Bool, _ done: @escaping (String?) -> Void) {
        if on, AIAlerts.shared.installedAt == nil { _ = AIAlerts.shared.install() }
        let cmd = AIAlerts.shared.hookCommand
        busy = a.id
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = Self.apply(a, on, cmd)
            DispatchQueue.main.async {
                self.busy = nil
                self.refresh()
                if ok, on { ConnectorStore.shared.turn(true); ConnectorStore.shared.met(a.id, a.name, now: nil) }
                done(ok ? nil : "Triage couldn't change \(a.name)'s settings. You can add it yourself with the lines below.")
            }
        }
    }

    static func apply(_ a: ConnectorApp, _ on: Bool, _ cmd: String) -> Bool {
        switch a.way {
        case .json(let f, let k): return json(f, k, on ? entry(a.id, cmd).merging(k == "servers" ? ["type": "stdio"] : [:]) { x, _ in x } : nil)
        case .toml(let f): return toml(f, on ? cmd : nil, a.id)
        case .claudeCode:
            guard let exe = claude() else { return false }
            AIConnect.before(h + "/.claude.json"); defer { AIConnect.after(h + "/.claude.json") }
            _ = tool(exe, ["mcp", "remove", "--scope", "user", "triage"])
            if on { _ = tool(exe, ["mcp", "add", "--scope", "user", "triage", "--", cmd, "mcp", "--as", a.id]) }
            return has(a) == on
        }
    }

    /// Adds, replaces, or removes just our entry; everything else in the file stays.
    static func json(_ f: String, _ key: String, _ e: [String: Any]?) -> Bool {
        let fm = FileManager.default, old = fm.contents(atPath: f)
        var root: [String: Any] = [:]
        if let old, !old.allSatisfy({ [0x20, 0x09, 0x0A, 0x0D].contains($0) }) {
            guard let o = (try? JSONSerialization.jsonObject(with: old)) as? [String: Any] else { return false }      // comments, say: not ours to rewrite
            root = o
        } else if e == nil { return true }
        if let x = root[key], !(x is [String: Any]) { return false }
        var list = root[key] as? [String: Any] ?? [:]
        if e == nil, list["triage"] == nil { return true }
        list["triage"] = e
        root[key] = list.isEmpty && e == nil ? nil : list
        guard let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return false }
        return write(f, out, old)
    }

    static let tomlBegin = "# triage:connector", tomlEnd = "# /triage:connector"
    static func toml(_ f: String, _ cmd: String?, _ id: String) -> Bool {
        let old = FileManager.default.contents(atPath: f)
        guard var s = old.map({ String(data: $0, encoding: .utf8) }) ?? "" else { return false }
        if let a = s.range(of: tomlBegin + "\n"), let b = s.range(of: tomlEnd, range: a.upperBound..<s.endIndex) {
            var up = b.upperBound
            if up < s.endIndex, s[up] == "\n" { up = s.index(after: up) }
            s.removeSubrange(a.lowerBound..<up)
        }
        if let cmd {
            if s.range(of: #"(?m)^\s*\[mcp_servers\.("triage"|triage)\]"#, options: .regularExpression) != nil || cmd.contains("'") { return false }      // one of their own by that name
            while s.hasSuffix("\n\n") { s.removeLast() }
            if !s.isEmpty, !s.hasSuffix("\n") { s += "\n" }
            s += "\(s.isEmpty ? "" : "\n")\(tomlBegin)\n[mcp_servers.triage]\ncommand = '\(cmd)'\nargs = ['mcp', '--as', '\(id)']\ntool_timeout_sec = 90\n\(tomlEnd)\n"
        }
        let out = Data(s.utf8)
        return out == old || (out.isEmpty && old == nil) || write(f, out, old)
    }

    private static func write(_ f: String, _ out: Data, _ old: Data?) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: (f as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        if let old, !fm.fileExists(atPath: f + ".before-triage") { fm.createFile(atPath: f + ".before-triage", contents: old, attributes: [.posixPermissions: 0o600]) }
        // through a shortcut to the real file (dotfiles kept elsewhere), keeping who may read it
        let real = URL(fileURLWithPath: f).resolvingSymlinksInPath()
        let mode = (try? fm.attributesOfItem(atPath: real.path))?[.posixPermissions] ?? 0o600
        AIConnect.before(f); defer { AIConnect.after(f) }
        guard (try? out.write(to: real, options: .atomic)) != nil else { return false }
        try? fm.setAttributes([.posixPermissions: mode], ofItemAtPath: real.path)
        return true
    }

    private static func claude() -> String? {
        ([h + "/.local/bin/claude", h + "/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", h + "/.npm-global/bin/claude", h + "/.bun/bin/claude"]).first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    /// With the folders a terminal would have: some copies of Claude Code need `node`.
    private static func tool(_ exe: String, _ a: [String]) -> String {
        Shell.run("/usr/bin/env", ["PATH=\((exe as NSString).deletingLastPathComponent):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin", exe] + a)
    }

    /// For any app that isn't on the list.
    static var lines: String {
        "{\n  \"mcpServers\": {\n    \"triage\": {\n      \"command\": \"\(AIAlerts.shared.hookCommand)\",\n      \"args\": [\"mcp\"]\n    }\n  }\n}"
    }
}
