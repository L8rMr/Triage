import Foundation
import AppKit

// MARK: - "Connect your AI"
//
// A new user shouldn't have to know that their agent can run `triage notify`. This finds the AI tools on this Mac and,
// with one OK, tells each of them: a short marked block in the tool's own instruction file (the same file the person
// would edit by hand), and for Claude Code also its built-in Notification hook, which fires on permission prompts and
// questions without the model having to remember anything. Disconnect takes exactly that back out, nothing else.

struct AITool: Identifiable, Equatable {
    enum Kind { case instructions, manual }
    let id: String
    let name: String
    /// Folder whose presence means the tool is installed here.
    let home: String
    /// The instruction file the block goes into (nil: the tool keeps its rules somewhere we can't write; copy instead).
    let file: String?
    let hint: String
}

final class AIConnect: ObservableObject {
    static let shared = AIConnect()

    @Published private(set) var tools: [AITool] = []
    @Published private(set) var connected: Set<String> = []
    @Published private(set) var note: String?

    static let begin = "<!-- triage:ai-alerts -->"
    static let end = "<!-- /triage:ai-alerts -->"
    private static let askedKey = "ai.connectAsked"

    private static var h: String { NSHomeDirectory() }

    static let all: [AITool] = [
        AITool(id: "claude", name: "Claude Code", home: h + "/.claude", file: h + "/.claude/CLAUDE.md",
               hint: "Its permission prompts and questions alert your iPhone on their own, and it knows to call you for sign-ins and payments."),
        AITool(id: "codex", name: "Codex", home: h + "/.codex", file: h + "/.codex/AGENTS.md",
               hint: "Added to its global AGENTS.md."),
        AITool(id: "gemini", name: "Gemini CLI", home: h + "/.gemini", file: h + "/.gemini/GEMINI.md",
               hint: "Added to its global GEMINI.md."),
        AITool(id: "windsurf", name: "Windsurf", home: h + "/.codeium/windsurf", file: h + "/.codeium/windsurf/memories/global_rules.md",
               hint: "Added to its global rules."),
        AITool(id: "cursor", name: "Cursor", home: h + "/.cursor", file: nil,
               hint: "Cursor keeps its rules inside the app: copy the line below into Cursor Settings › Rules › User Rules."),
    ]

    private init() { refresh() }

    // MARK: What's here, and what's already connected

    func refresh() {
        let fm = FileManager.default
        tools = Self.all.filter { fm.fileExists(atPath: $0.home) }
        connected = Set(tools.filter(isConnected).map(\.id))
    }

    var connectable: [AITool] { tools.filter { $0.file != nil } }

    private func isConnected(_ t: AITool) -> Bool {
        guard let f = t.file else { return false }
        if let s = try? String(contentsOfFile: f, encoding: .utf8), s.contains(Self.begin) { return true }
        return false
    }

    // MARK: What the agent is told

    static var block: String {
        let cmd = AIAlerts.shared.hookCommand
        return """
        \(begin)
        ## Reaching me on my iPhone (Triage)
        When you can't go on without me (a password or sign-in, a 2FA code, a payment, an Allow or permission button, or a question only I can answer), run:

            "\(cmd)" notify "<one short line saying what you need>"

        It buzzes my iPhone, and tapping it opens this computer's screen so I can do my part. Send it once per stop, then wait; don't repeat it while you wait.
        \(end)
        """
    }

    /// The same instruction as one line, for tools we can't write to.
    static var line: String {
        "When you need me (a password, a 2FA code, a payment, an Allow button, a question), run: \"\(AIAlerts.shared.hookCommand)\" notify \"<what you need>\""
    }

    // MARK: Connect and disconnect

    @discardableResult
    func connectAll() -> String {
        if AIAlerts.shared.installedAt == nil { _ = AIAlerts.shared.install() }
        var done: [String] = [], failed: [String] = []
        for t in connectable {
            if connect(t) { done.append(t.name) } else { failed.append(t.name) }
        }
        refresh()
        let s = done.isEmpty && failed.isEmpty ? "No AI tools found on this Mac yet. Copy the line below into any agent's instructions."
            : (done.isEmpty ? "" : "Connected \(Self.list(done)).") + (failed.isEmpty ? "" : " Couldn't write to \(Self.list(failed)); copy the line below instead.")
        note = s.trimmingCharacters(in: .whitespaces)
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        return note ?? ""
    }

    @discardableResult
    func connect(_ t: AITool) -> Bool {
        guard let f = t.file else { return false }
        if AIAlerts.shared.installedAt == nil { _ = AIAlerts.shared.install() }
        guard Self.writeBlock(f) else { return false }
        if t.id == "claude" { _ = Self.setClaudeHook(on: true) }
        refresh()
        return true
    }

    func disconnect(_ t: AITool) {
        if let f = t.file { Self.removeBlock(f) }
        if t.id == "claude" { _ = Self.setClaudeHook(on: false) }
        refresh()
    }

    private static func list(_ a: [String]) -> String {
        a.count <= 1 ? a.joined() : a.dropLast().joined(separator: ", ") + " and " + a.last!
    }

    // MARK: Instruction files: one marked block, replaced in place, never anything else touched

    static func writeBlock(_ path: String) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        var s = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        s = stripped(s)
        while s.hasSuffix("\n") || s.hasSuffix("\r") { s.removeLast() }
        if !s.isEmpty { s += "\n\n" }
        s += block + "\n"
        do { try s.write(toFile: path, atomically: true, encoding: .utf8); return true } catch { return false }
    }

    static func removeBlock(_ path: String) {
        guard let s = try? String(contentsOfFile: path, encoding: .utf8), s.contains(begin) else { return }
        var out = stripped(s)
        while out.hasSuffix("\n\n") { out.removeLast() }
        if out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { try? FileManager.default.removeItem(atPath: path) }
        else { try? out.write(toFile: path, atomically: true, encoding: .utf8) }
    }

    private static func stripped(_ s: String) -> String {
        guard let a = s.range(of: begin), let b = s.range(of: end, range: a.upperBound..<s.endIndex) else { return s }
        var out = s
        var upper = b.upperBound
        if upper < out.endIndex, out[upper] == "\n" { upper = out.index(after: upper) }
        out.removeSubrange(a.lowerBound..<upper)
        return out
    }

    // MARK: Claude Code's Notification hook, merged into ~/.claude/settings.json

    private static var claudeSettings: String { h + "/.claude/settings.json" }

    /// Adds (or removes) only our own hook entry. A settings file we can't read as plain JSON is left alone.
    static func setClaudeHook(on: Bool) -> Bool {
        let path = claudeSettings
        var root: [String: Any] = [:]
        if let d = FileManager.default.contents(atPath: path), !d.isEmpty {
            guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return false }
            root = o
            let backup = path + ".before-triage"
            if !FileManager.default.fileExists(atPath: backup) { try? d.write(to: URL(fileURLWithPath: backup)) }
        } else if !on { return true }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        var list = (hooks["Notification"] as? [[String: Any]] ?? []).filter { !isOurs($0) }
        if on {
            list.append([
                "matcher": "permission_prompt|idle_prompt|elicitation_dialog",
                "hooks": [["type": "command", "command": "\"\(AIAlerts.shared.hookCommand)\" notify --from \"Claude Code\""]],
            ])
        }
        if list.isEmpty { hooks["Notification"] = nil } else { hooks["Notification"] = list }
        if hooks.isEmpty { root["hooks"] = nil } else { root["hooks"] = hooks }
        guard let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return false }
        try? FileManager.default.createDirectory(atPath: h + "/.claude", withIntermediateDirectories: true)
        return FileManager.default.createFile(atPath: path, contents: out)
    }

    private static func isOurs(_ entry: [String: Any]) -> Bool {
        let hs = entry["hooks"] as? [[String: Any]] ?? []
        return hs.contains { h in
            let c = h["command"] as? String ?? ""
            return c.contains(" notify") && (c.contains("/MacOS/Triage") || c.contains("/triage\"") || c.contains("/triage "))
        }
    }

    // MARK: The one-time ask

    /// Once a phone is paired and there's at least one AI tool here, ask a single time. Never again after any answer.
    func askIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: Self.askedKey), !RemoteServer.shared.devices.isEmpty else { return }
        refresh()
        guard !connectable.isEmpty, connected.isEmpty else { return }
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        let a = NSAlert()
        a.messageText = "Let your AI reach your iPhone?"
        a.informativeText = "Triage found \(Self.list(connectable.map(\.name))) on this Mac. When an agent gets stuck at a sign-in, a payment or an Allow button, it can buzz your iPhone, and tapping the alert opens this Mac's screen.\n\nTriage adds a short, marked note to each tool's own instructions. You can take it back out any time in Settings › iPhone."
        a.addButton(withTitle: "Connect")
        a.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { connectAll() }
    }
}
