import Foundation

// Agent Guard: what an AI agent is about to do, or did, read from its own words.
//
// Claude Code, Codex, Cursor, and Gemini CLI each describe an action their own way. This turns all of them into one shape,
// and works out what a command would do: what it deletes, sends, installs, and which files it touches. It reads the command,
// it doesn't run it, so it can be fooled by a script that hides what it does. That's why every page calls this a seat belt.
// Pure, so every case is tested (`Triage --guard-check`). Windows has the same (Triage.Core/Guard/GuardRead.cs): change both.

/// change: it would be changed, moved, or removed. maybe: a program Triage doesn't know was given it, and could do anything with it.
struct GuardPath: Equatable { var path: String, change: Bool, maybe = false }

/// kind: run, read, write, web, tool, agent, other.
struct GuardAct {
    var from: String, session: String, folder: String, kind: String, tool: String, what: String
    var paths: [GuardPath] = [], effects: [String] = [], at: Double = 0, went: Bool?
    func has(_ e: String) -> Bool { effects.contains(e) }
    /// Worth a person's glance later: more than reading, and more than changing a file in the project.
    var notable: Bool { effects.contains { $0 != "delete" } }
}

/// Patterns, each made once.
enum Rx {
    private static let lock = NSLock()
    private static var made: [String: NSRegularExpression] = [:]
    static func of(_ p: String, _ fold: Bool = true) -> NSRegularExpression {
        lock.withLock { if let r = made[p + (fold ? "i" : "")] { return r }; let r = try! NSRegularExpression(pattern: p, options: fold ? [.caseInsensitive] : []); made[p + (fold ? "i" : "")] = r; return r }
    }
    /// fold: capital letters or not.
    static func has(_ s: String, _ p: String, fold: Bool = true) -> Bool { of(p, fold).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    static func all(_ s: String, _ p: String, fold: Bool = true) -> [[String]] {
        of(p, fold).matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" } }
    }
    static func swap(_ s: String, _ p: String, _ with: String, fold: Bool = true) -> String { of(p, fold).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with) }
    /// One line, single spaces.
    static func flat(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}

enum GuardRead {
    static let most = 20_000
    private static func s(_ v: Any?) -> String { v as? String ?? "" }
    static func object(_ t: String) -> [String: Any]? { t.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] }
    static func text(_ o: Any) -> String { (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes])).flatMap { String(data: $0, encoding: .utf8) } ?? "" }

    /// From a hook, before the action. nil: nothing here to look at.
    static func hook(_ from: String, _ h: [String: Any]) -> GuardAct? {
        var folder = s(h["cwd"]); if folder.isEmpty { folder = (h["workspace_roots"] as? [String])?.first ?? "" }
        let session = String((s(h["session_id"]).isEmpty ? s(h["conversation_id"]) : s(h["session_id"])).prefix(80))
        var tool = s(h["tool_name"]), input = h["tool_input"] as? [String: Any]
        switch s(h["hook_event_name"]) {
        case "beforeShellExecution": tool = "Bash"; input = ["command": s(h["command"])]
        case "beforeReadFile": tool = "Read"; input = ["file_path": s(h["file_path"])]
        case "beforeMCPExecution": tool = "mcp__\(s(h["mcp_server_name"]))__\(tool)"; input = object(s(h["tool_input"])) ?? input
        default: break
        }
        return tool.isEmpty ? nil : self.tool(from, session, folder, tool, input ?? [:])
    }

    /// One call of one tool, by any of the names the agents have for it.
    static func tool(_ from: String, _ session: String, _ folder: String, _ tool: String, _ a: [String: Any], at: Double = 0) -> GuardAct {
        func act(_ kind: String, _ what: String, _ paths: [GuardPath] = [], _ effects: [String] = []) -> GuardAct {
            var e: [String] = []; func add(_ x: String) { if !e.contains(x) { e.append(x) } }
            effects.forEach(add)
            for p in paths {
                if GuardPaths.secret(p.path) { add("secret") }
                if !p.change || p.maybe { continue }
                if GuardPaths.agents(p.path) { add("settings") } else if !GuardPaths.within(p.path, folder) && !GuardPaths.scratch(p.path) { add("outside") }
            }
            return GuardAct(from: from, session: session, folder: folder, kind: kind, tool: tool, what: String(what.prefix(most)), paths: paths, effects: e, at: at, went: nil)
        }
        func arg(_ keys: String...) -> String { for k in keys { let v = s(a[k]); if !v.isEmpty { return v } }; return "" }
        func one(_ p: String, _ change: Bool) -> [GuardPath] { p.isEmpty ? [] : [GuardPath(path: GuardPaths.full(p, folder), change: change)] }
        switch tool.lowercased() {
        case "bash", "powershell", "shell", "run_shell_command", "exec_command", "shell_command", "local_shell", "container.exec":
            var c = arg("command", "cmd")
            if c.isEmpty, let l = (a["command"] ?? a["cmd"]) as? [String] { c = l.map { $0.contains(where: \.isWhitespace) ? "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" : $0 }.joined(separator: " ") }
            let w = arg("working_directory", "workdir"), r = GuardCommand.read(c, w.isEmpty ? folder : GuardPaths.full(w, folder))
            return act("run", c, r.paths, r.effects)
        case "write", "edit", "multiedit", "write_file", "replace", "notebookedit", "delete", "create_file", "str_replace":
            let p = arg("file_path", "path", "notebook_path", "target_file", "absolute_path")
            return act("write", p, one(p, true), tool.lowercased() == "delete" ? ["delete"] : [])
        case "apply_patch":
            var paths: [GuardPath] = [], gone = false
            for m in Rx.all(arg("command", "patch", "input"), #"(?m)^\*\*\* (Add|Update|Delete) File: (.+?)\s*$|^\*\*\* (Move) to: (.+?)\s*$"#, fold: false) {
                gone = gone || m[1] == "Delete"; paths.append(GuardPath(path: GuardPaths.full(m[2].isEmpty ? m[4] : m[2], folder), change: true))
            }
            return act("write", paths.map(\.path).joined(separator: "\n"), paths, gone ? ["delete"] : [])
        case "read", "read_file", "view_image", "read_many_files": let p = arg("file_path", "path", "absolute_path"); return act("read", p, one(p, false))
        case "grep", "glob", "list_directory", "search_file_content", "grep_search": let p = arg("path", "dir_path"); return act("read", arg("pattern", "query") + (p.isEmpty ? "" : " in " + p), one(p, false))
        case "webfetch", "web_fetch": return act("web", arg("url", "prompt"))
        case "websearch", "web_search", "google_web_search": return act("web", arg("query"))
        case "task", "agent", "spawn_agent": return act("agent", arg("description", "prompt", "message"))
        default: return act(tool.hasPrefix("mcp__") || tool.hasPrefix("mcp_") || tool.hasPrefix("MCP:") ? "tool" : "other", a.isEmpty ? "" : text(a))
        }
    }
}

/// Which files matter, by where they are and what they're called.
enum GuardPaths {
    private static let keyEnds: Set<String> = ["pem", "key", "p8", "p12", "pfx", "ppk", "jks", "keystore", "kdbx", "keychain", "keychain-db", "ovpn", "agekey", "tfstate"]
    private static let named = #"(^|/)(\.env(\.[a-z0-9_-]+)?|\.envrc|\.netrc|_netrc|\.pgpass|\.npmrc|\.pypirc|\.git-credentials|id_(rsa|dsa|ecdsa|ed25519)|credentials(\.json)?|client_secret[^/]*\.json|[^/]*(service[-_]?account|adminsdk)[^/]*\.json|secrets?\.(json|ya?ml|toml|txt)|authkey_[^/]*|login data|cookies(\.sqlite)?|logins\.json|key4\.db)$"#
    private static let kept = #"(^|/)(\.ssh|\.gnupg|\.aws|\.azure|\.kube|\.docker/config\.json|\.config/(gh|gcloud|op)|library/keychains|microsoft/(credentials|protect|vault))(/|$)"#
    private static let sample = #"\.(example|sample|template|dist|defaults?|test)$|\.pub$|(^|/)known_hosts$"#
    private static func slash(_ p: String) -> String { var q = p.replacingOccurrences(of: "\\", with: "/"); while q.hasSuffix("/") { q.removeLast() }; return q }

    static func secret(_ path: String) -> Bool {
        let p = slash(path)
        if Rx.has(p, sample) { return false }
        let last = p.split(separator: "/").last.map(String.init) ?? "", dot = last.lastIndex(of: "."), end = dot.map { last[last.index(after: $0)...].lowercased() } ?? ""
        return keyEnds.contains(end) || Rx.has(p, named) || Rx.has(p, kept)
    }

    /// The files that decide what an agent may do: its settings, hooks, and connectors, and Triage's own.
    private static let own = #"(^|/)(\.claude/(settings(\.local)?\.json|hooks(/|$)|plugins(/|$))|\.claude\.json|\.mcp\.json|\.codex/(config\.toml|hooks\.json|hooks(/|$)|rules(/|$)|requirements\.toml)|\.cursor/(hooks\.json|mcp\.json|hooks(/|$)|cli-config\.json)|\.grok/(hooks|config)(/|\.|$)|\.gemini/(settings\.json|hooks(/|$)|policies(/|$))|\.codeium/windsurf/(mcp_config|hooks)\.json|claude_desktop_config\.json|\.vscode/(mcp|settings|tasks)\.json|application support/triage(/|$)|appdata/(roaming|local)/triage(/|$)|com\.alenlvovich\.triage[^/]*)"#
    static func agents(_ path: String) -> Bool { Rx.has(slash(path), own) }

    static func within(_ path: String, _ folder: String) -> Bool {
        if folder.isEmpty { return true }           // it never said where it is: nothing to compare with
        let p = slash(path).lowercased(), f = slash(folder).lowercased()
        return p == f || p.hasPrefix(f + "/")
    }
    static func scratch(_ path: String) -> Bool { Rx.has(slash(path), #"^(/private)?(/tmp|/var/folders|/var/tmp|/dev/(null|stdout|stderr|tty|fd))(/|$)|/appdata/local/temp(/|$)|^nul$"#) }

    static var home = NSHomeDirectory()
    static func tilde(_ p: String) -> String { p == home ? "~" : p.hasPrefix(home + "/") ? "~" + p.dropFirst(home.count) : p }
    /// The whole path, without looking at the disk: "~", "$HOME", "..", and "here".
    static func full(_ raw: String, _ folder: String) -> String {
        var p = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for (mark, at) in [("~", home), ("$HOME", home), ("${HOME}", home), ("$PWD", folder), ("${PWD}", folder)] where p == mark || p.hasPrefix(mark + "/") { p = at + p.dropFirst(mark.count); break }
        if !p.hasPrefix("/") { p = folder + "/" + p }
        var o: [Substring] = []
        for x in p.split(separator: "/") where x != "." { if x == ".." { _ = o.popLast() } else { o.append(x) } }
        return "/" + o.joined(separator: "/")
    }
}
