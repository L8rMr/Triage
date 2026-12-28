import Foundation
import CryptoKit

/// `--connector-check`: the words, the switches, the settings files, and a real conversation through the local door. No
/// phone, no windows. Exit code = failures. The PC's smoke test has the same cases.
enum ConnectorCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0
        func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }

        // the list
        ok(ConnectorTool.all.count >= 20 && ConnectorTool.all.allSatisfy { !$0.name.isEmpty && $0.shown["cat"] == nil && $0.shown["inputSchema"] != nil }, "every tool is there, and says nothing about switches")
        ok(ConnectorTool.all.allSatisfy { t in t.cat == "always" || t.cat == "contents" || ConnectorKind.all.contains { $0.id == t.cat } }, "every tool belongs to a switch")
        ok(!ConnectorTools.json.isEmpty && !ConnectorWire.text(["t": ConnectorTool.all.map(\.shown)]).contains("{C}") && !ConnectorWire.text(["t": ConnectorTool.all.map(\.shown)]).contains("{T}"), "nothing left to fill in")
        func p(_ t: String, _ a: [String: Any]) -> String? { ConnectorTool.named(t)?.problem(a) }
        ok(p("quit_app", [:]) != nil && p("quit_app", ["app": 3]) != nil && p("quit_app", ["app": "Chrome", "sudo": true]) != nil && p("quit_app", ["app": "Chrome", "force": 1]) != nil && p("quit_app", ["app": "Chrome", "force": true]) == nil, "arguments are checked")
        ok(p("end_process", ["pid": 1]) != nil && p("end_process", ["pid": 1.5]) != nil && p("end_process", ["pid": 40]) == nil && p("container", ["name": "x", "action": "rm"]) != nil, "numbers and choices are checked")
        ok(p("move_to_trash", ["paths": [String]()]) != nil && p("move_to_trash", ["paths": Array(repeating: "/a", count: 41)]) != nil && p("move_to_trash", ["paths": ["/a"]]) == nil, "lists are checked")

        // the conversation
        var got: [String] = []
        let w = ConnectorWire(version: "9") { c, t, a, _ in got.append("\(c)|\(t)|\(a.count)"); return t == "network" ? ["ok": false, "error": "off"] : ["ok": true, "data": ["x": 1]] }
        func say(_ o: [String: Any]) -> [String: Any] { (w.answer(ConnectorWire.text(o)).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }) as? [String: Any] ?? [:] }
        func res(_ o: [String: Any]) -> [String: Any] { o["result"] as? [String: Any] ?? [:] }
        func code(_ o: [String: Any]) -> Int { (o["error"] as? [String: Any])?["code"] as? Int ?? 0 }
        let hi = say(["jsonrpc": "2.0", "id": 0, "method": "initialize", "params": ["protocolVersion": "2025-06-18", "capabilities": [:] as [String: Any], "clientInfo": ["name": "claude-ai", "version": "1"]]])
        ok(res(hi)["protocolVersion"] as? String == "2025-06-18" && res(hi)["resultType"] == nil && hi["id"] as? Int == 0, "the older hello")
        ok(res(say(["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "1999-01-01"]]))["protocolVersion"] as? String == ConnectorWire.older[0], "a version nobody knows gets the newest of the older ones")
        _ = say(["jsonrpc": "2.0", "id": 0, "method": "initialize", "params": ["protocolVersion": "2025-06-18", "clientInfo": ["name": "claude-ai"]]])
        ok(w.answer(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil && w.answer(#"{"jsonrpc":"2.0","id":5,"result":{}}"#) == nil, "nothing is said back to a notification")
        ok((res(say(["jsonrpc": "2.0", "id": "a", "method": "tools/list"]))["tools"] as? [Any])?.count == ConnectorTool.all.count, "the list is given")
        let c1 = say(["jsonrpc": "2.0", "id": "b", "method": "tools/call", "params": ["name": "overview"]])
        ok(res(c1)["isError"] as? Bool == false && c1["id"] as? String == "b" && got.last == "claude-ai|overview|0", "a call, with who's asking")
        ok(res(say(["jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": "network"]]))["isError"] as? Bool == true, "a no is told as one")
        ok(code(say(["jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": "rm"]])) == -32602 && code(say(["jsonrpc": "2.0", "id": 2, "method": "resources/list"])) == -32601, "what isn't there")
        ok(w.answer("nonsense")?.contains("-32700") == true && w.answer("[]")?.contains("-32600") == true && w.answer(#"{"id":1}"#)?.contains("-32600") == true, "nonsense")
        let k = "io.modelcontextprotocol/"
        func meta(_ v: String, caps: Bool = true) -> [String: Any] { var m: [String: Any] = [k + "protocolVersion": v, k + "clientInfo": ["name": "cursor-vscode"]]; if caps { m[k + "clientCapabilities"] = [:] as [String: Any] }; return ["_meta": m] }
        let d = res(say(["jsonrpc": "2.0", "id": 1, "method": "server/discover", "params": meta(ConnectorWire.modern)]))
        ok(d["resultType"] as? String == "complete" && (d["supportedVersions"] as? [String])?.first == ConnectorWire.modern && ((d["_meta"] as? [String: Any])?[k + "serverInfo"] as? [String: Any])?["name"] as? String == "triage" && d["ttlMs"] != nil && d["cacheScope"] != nil, "the newer version introduces itself")
        ok(code(say(["jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": meta("2031-01-01")])) == -32022 && code(say(["jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": meta(ConnectorWire.modern, caps: false)])) == -32602, "the newer version's own refusals")
        _ = say(["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": meta(ConnectorWire.modern).merging(["name": "list_apps", "arguments": ["limit": 3]]) { a, _ in a }])
        ok(got.last == "cursor-vscode|list_apps|1", "each newer message says who's asking")

        // who, and the switches
        typealias S = ConnectorStore
        ok(S.who(as: "claude", client: "whatever").name == "Claude Code" && S.who(as: "", client: "claude-ai").id == "claude-desktop" && S.who(as: "", client: "Zed").id == "other:zed" && S.who(as: "", client: "").id == "other", "names")
        ok(S.who(as: "", client: "Claude\u{202E}\nCode").name.unicodeScalars.allSatisfy { $0.value != 0x202E && $0.value != 10 }, "a name can't hide anything")
        let suite = "triage.connector-check", u = UserDefaults(suiteName: suite)!, key = SymmetricKey(size: .bits256)
        u.removePersistentDomain(forName: suite)
        let s = S(u, key: key)
        let c = s.met("codex", "Codex")
        ok(!s.on && c.level("look") == .allow && c.level("phone") == .allow && ["names", "apps", "servers", "tidy", "computer", "nothing"].allSatisfy { c.level($0) == .off } && c.folders.isEmpty, "a new one only looks, and the connector starts off")
        s.turn(true); s.set("codex") { $0.levels = ["apps": .allow, "tidy": .allow, "names": .ask]; $0.folders = ["/x"] }
        let c2 = S(u, key: key).clients.first
        ok(c2?.level("apps") == .allow && c2?.level("tidy") == .ask && c2?.level("names") == .off && c2?.folders == ["/x"], "choices are kept, moving files always asks, and a choice that isn't offered counts as off")
        u.set(try? JSONSerialization.data(withJSONObject: ["on": true, "clients": [["id": "codex", "name": "Codex", "blocked": false, "levels": ["apps": "allow", "servers": "allow"], "folders": ["/"]]]]), forKey: S.dataKey)
        let t = S(u, key: key)
        ok(t.tampered && t.clients.first?.level("apps") == .off && t.clients.first?.folders == [] && S(u, key: key).tampered == false, "settings Triage didn't write give nothing but looking")
        u.removePersistentDomain(forName: suite)

        // files
        ok(["/a/.env", "/a/id_rsa", "/a/AuthKey_X.p8", "/a/my-passwords.txt", "/a/x.pem", "/a/api_token.txt", "/a/x-firebase-adminsdk-1.json", "/a/client_secret.json", "/a/prod.env"].allSatisfy(ConnectorFiles.secret), "keys and passwords are never opened")
        ok(["/a/README.md", "/a/tokenizer.py", "/a/keyboard.swift", "/a/notes.txt"].allSatisfy { !ConnectorFiles.secret($0) }, "ordinary files are")
        let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent("connector-check-\(UUID().uuidString)"), inn = dir.appendingPathComponent("in"), out = dir.appendingPathComponent("in-not")
        try? fm.createDirectory(at: inn, withIntermediateDirectories: true); try? fm.createDirectory(at: out, withIntermediateDirectories: true)
        fm.createFile(atPath: out.path + "/secret-plan.txt", contents: Data("x".utf8))
        try? fm.createSymbolicLink(atPath: inn.path + "/way-out", withDestinationPath: out.path)
        ok(ConnectorFiles.inside(inn.path + "/a.txt", [inn.path]) && !ConnectorFiles.inside(out.path + "/a.txt", [inn.path]) && !ConnectorFiles.inside(inn.path + "/../in-not/a.txt", [inn.path]) && !ConnectorFiles.inside(inn.path + "/way-out/secret-plan.txt", [inn.path]) && !ConnectorFiles.inside(inn.path, []), "a folder's edges hold, shortcuts and all")
        ok(ConnectorFiles.text(Data("héllo".utf8).prefix(2))?.0 == "h" && ConnectorFiles.text(Data([0, 1, 2])) == nil && ConnectorFiles.text(Data([0xFF, 0xFE, 0xFD, 0xFC, 0xFB])) == nil, "text is told from the rest, and never cut inside a letter")

        // the apps' settings files
        let f = dir.appendingPathComponent("config.json").path, e = ConnectorSetup.entry("claude-desktop", "/usr/local/bin/triage")
        func read() -> [String: Any] { fm.contents(atPath: f).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:] }
        ok(ConnectorSetup.json(f, "mcpServers", e) && ((read()["mcpServers"] as? [String: Any])?["triage"] as? [String: Any])?["args"] as? [String] == ["mcp", "--as", "claude-desktop"], "a new file")
        try? Data(#"{"theme":"dark","mcpServers":{"other":{"command":"x"}}}"#.utf8).write(to: URL(fileURLWithPath: f))
        ok(ConnectorSetup.json(f, "mcpServers", e) && read()["theme"] as? String == "dark" && (read()["mcpServers"] as? [String: Any])?.count == 2 && fm.fileExists(atPath: f + ".before-triage"), "the rest of a file stays, with a copy beside it")
        ok(ConnectorSetup.json(f, "mcpServers", nil) && (read()["mcpServers"] as? [String: Any])?.keys.sorted() == ["other"], "only our line is taken out")
        try? Data("{ // mine\n}".utf8).write(to: URL(fileURLWithPath: f))
        ok(!ConnectorSetup.json(f, "mcpServers", e) && fm.contents(atPath: f) == Data("{ // mine\n}".utf8), "a file it can't read is left alone")
        let m = dir.appendingPathComponent("config.toml").path
        let mine = "model = \"x\"\n\n[mcp_servers.docs]\ncommand = \"y\"\n"
        try? Data(mine.utf8).write(to: URL(fileURLWithPath: m))
        func toml() -> String { fm.contents(atPath: m).map { String(decoding: $0, as: UTF8.self) } ?? "" }
        let put = ConnectorSetup.toml(m, "/a b/triage", "codex"), once = toml(), again = ConnectorSetup.toml(m, "/a b/triage", "codex")
        ok(put && again && toml() == once && once.contains("command = '/a b/triage'") && once.hasPrefix(mine), "Codex's file, twice over, is the same as once")
        ok(ConnectorSetup.toml(m, nil, "codex") && toml().trimmingCharacters(in: .newlines) == mine.trimmingCharacters(in: .newlines), "and back out")
        try? Data("[mcp_servers.triage]\ncommand = \"mine\"\n".utf8).write(to: URL(fileURLWithPath: m))
        ok(!ConnectorSetup.toml(m, "/x", "codex"), "one of their own by that name is left alone")
        try? fm.removeItem(at: dir)

        // what's said
        typealias X = ConnectorShape
        let apps: [[String: Any]] = [["id": "a", "name": "Google Chrome", "cpu": 12.34, "memory": 3_221_225_472.0, "processes": 4], ["id": "b", "name": "Code", "cpu": 2.0, "memory": 9e9], ["id": "c", "name": "Codex", "cpu": 1.0, "memory": 1.0]]
        func pick(_ n: String) -> String? { if case .success(let d) = X.pick(n, apps) { return d["id"] as? String }; return nil }
        ok(pick("code") == "b" && pick("chrome") == "a" && pick("cod") == nil && pick("zzz") == nil && pick("o") == nil, "an app is only picked when there's no doubt")
        ok(X.size(1_500_000_000.0) == "1.5 GB" && X.mem(3_221_225_472.0) == "3.0 GB" && X.size(12) == "12 bytes" && X.size(250e9) == "250 GB", "sizes")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let l = (0..<600).map { i in (t0.addingTimeInterval(Double(i) * 60), i == 333 ? 97.0 : 5.0, 50.0, i < 400 ? "Safari" as String? : "Xcode") }
        let h = X.history(l, t0, t0.addingTimeInterval(36_000))
        ok((h["busiest_moment"] as? [String: Any])?["processor_percent"] as? Double == 97 && (h["timeline"] as? [[String: Any]] ?? []).contains { $0["processor_percent"] as? Double == 97 } && (h["timeline"] as? [Any] ?? []).count <= 48, "a spike is never averaged away")
        ok(X.history([], t0, t0)["note"] != nil && X.date("2026-12-28T03:00") != nil && X.date("3 AM") == nil, "times")

        // asking: a yes, a no, and nobody
        let asks = Asks()
        asks.idle = { 0 }; asks.awaySeconds = { 30 }; asks.on = { true }
        var shown: [String] = [], hidden: [String] = [], phone = 0
        let lk = NSLock()
        asks.show = { a in lk.withLock { shown.append(a.id) } }; asks.hide = { i in lk.withLock { hidden.append(i) } }; asks.tell = { _ in lk.withLock { phone += 1 }; return true }
        func q() -> Ask { Ask(from: "Claude", kind: "permission", title: "t", text: "Quit Chrome", folder: "", session: Connector.session, cut: false, blocks: false) }
        let q1 = q()
        Thread.detachNewThread { usleep(300_000); _ = asks.answer(q1.id, ["answer": "allow", "here": true]) }
        ok(asks.hold(q1, for: 5)?["answer"] as? String == "allow" && shown == [q1.id] && hidden == [q1.id] && phone == 0, "asked here at once, and not on the phone while you're here")
        asks.idle = { 100 }
        ok(asks.hold(q(), for: 1) == nil && phone == 1 && hidden.count == 2 && asks.waiting.isEmpty, "away: the phone too, and no answer is a no")
        ok(Ask(q().wire)?.session == "" && q().wire["connector"] as? Bool == true, "a request from anywhere else can't pass for one of these")
        ok(asks.answer(q1.id, ["answer": "allow"]) == nil, "an answer that comes late changes nothing")

        print(bad == 0 ? "The connector keeps to its rules" : "\(bad) wrong")
        return bad
    }
}
