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
    /// Folder for the full triage-notify skill, for tools that load skills.
    var skillDir: String? = nil
}

final class AIConnect: ObservableObject {
    static let shared = AIConnect()

    @Published private(set) var tools: [AITool] = []
    @Published private(set) var connected: Set<String> = []
    @Published private(set) var note: String?
    /// Set when Codex already runs a notify program of its own, which Triage leaves alone.
    @Published private(set) var codexNote: String?

    /// Agent Guard watches these files: it's told when it's Triage itself that's changing one.
    static var before: (String) -> Void = { _ in }, after: (String) -> Void = { _ in }

    static let begin = "<!-- triage:ai-alerts -->"
    static let end = "<!-- /triage:ai-alerts -->"
    private static let askedKey = "ai.connectAsked"

    private static var h: String { NSHomeDirectory() }

    static let all: [AITool] = [
        AITool(id: "claude", name: "Claude Code", home: h + "/.claude", file: h + "/.claude/CLAUDE.md",
               hint: "Gets the full triage-notify skill, and its permission prompts and questions alert your iPhone on their own.",
               skillDir: h + "/.claude/skills/triage-notify"),
        AITool(id: "codex", name: "Codex", home: h + "/.codex", file: h + "/.codex/AGENTS.md",
               hint: "Gets the full triage-notify skill, plus the short version in its global AGENTS.md.",
               skillDir: h + "/.codex/skills/triage-notify"),
        AITool(id: "gemini", name: "Gemini CLI", home: h + "/.gemini", file: h + "/.gemini/GEMINI.md",
               hint: "The rules for when and how to reach you, in its global GEMINI.md."),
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

    /// The same text ships in the Windows app (Windows/Triage.Core/Remote/AiConnect.cs): change both together.
    static let skillTemplate = #"""
---
name: triage-notify
description: Ping the user's iPhone through Triage when they ask you to ("ping me", "notify me", "text my phone when done", "test the alert"), or when you are blocked on something only they can do (a sign-in, a 2FA code, a CAPTCHA, a payment, an Allow or admin prompt, a decision that is theirs to make) or when they asked to be told when a long task finishes. Use it whenever you would otherwise stop and wait for the user while they may be away from this {COMPUTER}.
---

# Reaching the user on their iPhone (Triage)
{CUSTOM}
The user may have stepped away from this {COMPUTER}. Triage, running here, sends a notification to their paired iPhone. Tapping it opens this {COMPUTER}'s screen on the phone, so they can do their part (type a password, click Allow, approve a payment) from wherever they are.

## The command

    "{PATH}" notify "<what you need, one line>" --from "<your name>"

- `--from`: your tool's name ("Claude Code", "Codex", "Gemini CLI"). The alert's title becomes "<name> needs you".
- `--title "<short heading>"`: only when a different heading helps.
- Keep the message to one line, under about 100 characters, so it reads in full on the lock screen.
- Always use the full path above: your shell may not have Triage on its PATH.

What it answers, and what to do:

| Exit | Output | Meaning | Then |
|---|---|---|---|
| 0 | `Sent…` | On its way to the iPhone | Wait (see below) |
| 0 | `Queued…` | Triage isn't open; sent as soon as it is | Wait, and mention it in chat |
| 0 | `Held…` | It's the user's quiet hours; sent when they end | Wait. Don't resend |
| 75 | `triage: <reason>` | Not delivered (no iPhone reachable, or a limit below) | Say so in chat with the reason. Don't retry in a loop |
| 69 | `triage: Triage isn't running…` | Triage couldn't be started | Say so in chat |
| 64 | usage text | Empty message | Fix the command |

{QUIET}Limits: the same message is dropped if sent again within 60 seconds, and at most 20 alerts go out per 10 minutes.

If your sandbox refuses to run it (permission or network error), ask once to run it outside the sandbox. Triage also accepts the alert through this user's temp folder, which most sandboxes allow, so this is rarely needed.

## When the user asks you to, always

If the user asks you to ping them, to test this, or to remind them about something later, send it right away, even while they're at the keyboard. Their request comes before every rule below (quiet hours still apply; Triage handles those).

## Otherwise, ping when you're blocked on the person, and only then

{WHEN}

## Don't ping

- For progress updates, or questions you can settle with a sensible default.{DONT}
- For anything you can fix yourself: retry, read the docs, try another way first.
- While they're plainly at the keyboard and answering you in chat, unless they asked you to ping them. Ask in chat instead.
- More than once for the same wait. After pinging, wait (see below).
- With secrets or private content in the message. Never include passwords, one-time codes, tokens, API keys, card numbers or the text of private messages. Say what's needed, never the secret itself.

## Writing the message

Lead with what you need from them, then where. Make it something they can act on from the lock screen.

Good:
- `Sign in to GitHub in Chrome: it wants your 2FA code`
- `Click Allow on the Screen Recording prompt for Terminal`
- `Confirm the $49 Figma renewal in Chrome. I stopped before paying`
- `OK to delete 12 GB of old Docker images? Answer in chat`
- `Build done: all 214 tests pass. PR #42 is ready to review`
- `Failed: deploy stopped at database migration 0042. Details in chat`

Bad:
- `Need help`, `Error`, `Done`: too vague to act on.
- `Your code is 482913`: a secret.
- Three pings for one sign-in screen.

## After pinging

- Wait. Every minute or so, check whether they've acted: look at the screen or the state, or retry the step that was blocked.
- When the blocker clears, carry on without another ping. Don't ping to say you've resumed.
- If nothing changes for 15 minutes, you may send one reminder starting with `Still waiting:`. After that, keep waiting quietly and leave a clear note in chat.
- If they answer in chat instead, follow what they said.
"""#

    static let blockTemplate = #"""
## Reaching me on my iPhone (Triage)
{CUSTOM_SHORT}When you're blocked on me and I may be away from this {COMPUTER}, run:

    "{PATH}" notify "<what you need, one line>" --from "<your name>"

Tapping the alert opens this {COMPUTER}'s screen on my phone so I can do my part.
- Always ping when I ask you to (including to test it or to remind me later).
- Otherwise ping only for: {WHEN_SHORT}.
- Never for progress updates, things you can fix yourself, or while I'm answering you in chat (unless I asked).{DONT_SHORT}
- One ping per wait. Then check every minute or so and carry on when it clears. At most one "Still waiting:" reminder after 15 minutes.
- Lead with what you need and where, e.g. "Click Allow on the Screen Recording prompt for Terminal". Never put passwords, codes, tokens or card numbers in it.
- Exit code 0 means sent (or queued until Triage opens). Anything else: tell me in chat, don't retry in a loop.
"""#

    private static func render(_ t: String) -> String {
        AIPrefs.fill(t).replacingOccurrences(of: "{PATH}", with: AIAlerts.shared.hookCommand).replacingOccurrences(of: "{COMPUTER}", with: "Mac")
    }

    static func block(for t: AITool?) -> String {
        var b = render(blockTemplate)
        if t?.skillDir != nil { b += "\n\nFull guidance: the triage-notify skill." }
        return "\(begin)\n\(b)\n\(end)"
    }
    static var skill: String { render(skillTemplate) }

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
        guard Self.writeBlock(f, Self.block(for: t)) else { return false }
        if let d = t.skillDir { Self.writeSkill(d) }
        if t.id == "claude" { _ = Self.setClaudeHook(on: true) }
        if t.id == "codex" { codexNote = Self.setCodexNotify(on: true); Self.setCodexHooks(on: true) }
        refresh()
        return true
    }

    func disconnect(_ t: AITool) {
        if let f = t.file { Self.removeBlock(f) }
        if let d = t.skillDir { Self.removeSkill(d) }
        if t.id == "claude" { _ = Self.setClaudeHook(on: false) }
        if t.id == "codex" { _ = Self.setCodexNotify(on: false); Self.setCodexHooks(on: false) }
        refresh()
    }

    private static func list(_ a: [String]) -> String {
        a.count <= 1 ? a.joined() : a.dropLast().joined(separator: ", ") + (a.count > 2 ? ", and " : " and ") + a.last!
    }

    // MARK: Instruction files: one marked block, replaced in place, never anything else touched

    static func writeBlock(_ path: String, _ text: String) -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        var s = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        s = stripped(s)
        while s.hasSuffix("\n") || s.hasSuffix("\r") { s.removeLast() }
        if !s.isEmpty { s += "\n\n" }
        s += text + "\n"
        before(path); defer { after(path) }
        do { try s.write(toFile: path, atomically: true, encoding: .utf8); return true } catch { return false }
    }

    // MARK: The skill: its own folder, so it's ours to replace and to take away

    static func writeSkill(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? skill.write(toFile: dir + "/SKILL.md", atomically: true, encoding: .utf8)
    }

    static func removeSkill(_ dir: String) {
        let fm = FileManager.default
        try? fm.removeItem(atPath: dir + "/SKILL.md")
        if (try? fm.contentsOfDirectory(atPath: dir))?.isEmpty == true { try? fm.removeItem(atPath: dir) }
    }

    /// Tools connected by an older Triage (or before the command moved) get the current text and skill.
    func upgrade() {
        refresh()
        for t in tools where connected.contains(t.id) {
            guard let f = t.file else { continue }
            let want = Self.block(for: t)
            if (try? String(contentsOfFile: f, encoding: .utf8))?.contains(want) != true { _ = Self.writeBlock(f, want) }
            if let d = t.skillDir, (try? String(contentsOfFile: d + "/SKILL.md", encoding: .utf8)) != Self.skill { Self.writeSkill(d) }
            if t.id == "claude" { _ = Self.setClaudeHook(on: true) }
            if t.id == "codex" { codexNote = Self.setCodexNotify(on: true); Self.setCodexHooks(on: true) }
        }
    }

    static func removeBlock(_ path: String) {
        guard let s = try? String(contentsOfFile: path, encoding: .utf8), s.contains(begin) else { return }
        var out = stripped(s)
        while out.hasSuffix("\n\n") { out.removeLast() }
        before(path); defer { after(path) }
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
        putHook(&hooks, "Notification", on ? AIPrefs.claudeMatcher.map { m in
            ["matcher": m, "hooks": [["type": "command", "command": "\"\(AIAlerts.shared.hookCommand)\" notify --auto --from \"Claude Code\""]]] } : nil)
        putHook(&hooks, "PermissionRequest", on && AIPrefs.answer ? askHook("Claude Code") : nil)
        putHook(&hooks, "Stop", on && AIPrefs.answer && AIPrefs.reply ? askHook("Claude Code") : nil)
        if hooks.isEmpty { root["hooks"] = nil } else { root["hooks"] = hooks }
        guard let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return false }
        try? FileManager.default.createDirectory(atPath: h + "/.claude", withIntermediateDirectories: true)
        if FileManager.default.contents(atPath: path) == out { return true }
        before(path); defer { after(path) }
        return FileManager.default.createFile(atPath: path, contents: out)
    }

    /// Waits for the phone: an hour at most, and it's always free to be answered at the computer meanwhile.
    private static func askHook(_ from: String) -> [String: Any] {
        ["hooks": [["type": "command", "command": "\"\(AIAlerts.shared.hookCommand)\" ask --from \"\(from)\"", "timeout": 3600] as [String: Any]]]
    }

    /// Ours goes last (or away); everything else in the list stays exactly where it was.
    private static func putHook(_ hooks: inout [String: Any], _ name: String, _ ours: [String: Any]?) {
        var list = (hooks[name] as? [[String: Any]] ?? []).filter { !isOurs($0) }
        if let ours { list.append(ours) }
        hooks[name] = list.isEmpty ? nil : list
    }

    /// Codex keeps its hooks in ~/.codex/hooks.json, and asks you to look at new ones once before they run.
    @discardableResult static func setCodexHooks(on: Bool) -> Bool {
        let path = h + "/.codex/hooks.json"
        var root: [String: Any] = [:]
        let old = FileManager.default.contents(atPath: path)
        if let old, !old.isEmpty {
            guard let o = (try? JSONSerialization.jsonObject(with: old)) as? [String: Any] else { return false }
            root = o
        } else if !on { return true }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        putHook(&hooks, "PermissionRequest", on && AIPrefs.answer ? askHook("Codex") : nil)
        putHook(&hooks, "Stop", on && AIPrefs.answer && AIPrefs.reply ? askHook("Codex") : nil)
        root["hooks"] = hooks.isEmpty ? nil : hooks
        if root.isEmpty { before(path); try? FileManager.default.removeItem(atPath: path); after(path); return true }
        guard let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return false }
        if old == out { return true }
        before(path); defer { after(path) }
        return FileManager.default.createFile(atPath: path, contents: out)
    }

    private static func isOurs(_ entry: [String: Any]) -> Bool {
        let hs = entry["hooks"] as? [[String: Any]] ?? []
        return hs.contains { h in
            let c = h["command"] as? String ?? ""
            return (c.contains(" notify") || c.contains(" ask --from")) && (c.contains("/MacOS/Triage") || c.contains("/triage\"") || c.contains("/triage "))
        }
    }

    // MARK: Codex's own hook: `notify` in ~/.codex/config.toml, run every time it finishes a turn and hands back to you

    static let tomlMark = "# triage:ai-alerts"

    /// nil when done; a sentence when Codex already has a notify program of its own (left alone).
    static func setCodexNotify(on: Bool) -> String? {
        let path = h + "/.codex/config.toml"
        let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        var lines = text.isEmpty ? [] : text.components(separatedBy: "\n")
        let ours = lines.firstIndex { $0.contains(tomlMark) }
        // only top-level keys count: everything before the first [table]
        let top = lines.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix("[") } ?? lines.count
        let theirs = lines[..<top].firstIndex { $0.range(of: #"^\s*notify\s*="#, options: .regularExpression) != nil && !$0.contains(tomlMark) }
        if let o = ours { lines.remove(at: o) }
        if on {
            if theirs != nil { writeToml(path, lines, changed: ours != nil); return "Codex already runs its own notify program, so Triage left it alone. Codex still has the skill." }
            let exe = AIAlerts.shared.hookCommand.replacingOccurrences(of: "'", with: "")
            lines.insert("notify = ['\(exe)', 'notify', '--auto', '--from', 'Codex']  \(tomlMark)", at: 0)
            writeToml(path, lines, changed: true)
        } else if ours != nil {
            writeToml(path, lines, changed: true)
        }
        return nil
    }

    private static func writeToml(_ path: String, _ lines: [String], changed: Bool) {
        guard changed else { return }
        try? FileManager.default.createDirectory(atPath: h + "/.codex", withIntermediateDirectories: true)
        before(path); defer { after(path) }
        try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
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
        a.informativeText = "Triage found \(Self.list(connectable.map(\.name))) on this Mac. When an agent gets stuck at a sign-in, a payment, or an Allow button, it can buzz your iPhone, and tapping the alert opens this Mac's screen.\n\nTriage adds a short, marked note to each tool's own instructions. You can take it back out any time in Settings › Phone."
        a.addButton(withTitle: "Connect")
        a.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { connectAll() }
    }
}
