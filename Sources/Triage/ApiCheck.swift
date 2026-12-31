import Foundation
import CryptoKit
import Network

/// `--api-check`: what's typed after `triage`, what's printed, and webhooks sent to a real server on this Mac. The PC's
/// smoke test has the same cases (Windows/Triage.Smoke/ApiTests.cs).
enum ApiCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0
        func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }

        // what's typed
        func read(_ s: String...) -> String {
            guard let t = ScriptCLI.tool(s[0]) else { return "none" }
            do { let r = try ScriptCLI.read(t, Array(s.dropFirst()), here: "/Users/me/work"); return ConnectorWire.text(r.args) + (r.json ? " json" : "") + (r.every.map { " every \($0)" } ?? "") }
            catch { return "wrong: " + (error as! ScriptCLI.Wrong).words.components(separatedBy: "\n")[0] }
        }
        for (got, want, what) in [
            (read("overview"), "{}", "nothing after it"),
            (read("list-apps", "--limit", "5", "--json"), #"{"limit":5} json"#, "a number, and json"),
            (read("list_apps", "--limit=5", "--every", "2"), #"{"limit":5} every 2"#, "with an equals sign, and again and again"),
            (read("quit-app", "Safari", "--force"), #"{"app":"Safari","force":true}"#, "what's needed comes without a name"),
            (read("quit-app", "--force=false", "Visual Studio Code"), #"{"app":"Visual Studio Code","force":false}"#, "a switch set to false"),
            (read("move-files", "a.txt", "../b.txt", "/tmp/x"), #"{"paths":["/Users/me/work/a.txt","/Users/me/b.txt"],"to":"/tmp/x"}"#, "a list leaves room for where it goes, and places are given in full"),
            (read("move-to-trash", "--", "-odd.txt"), #"{"paths":["/Users/me/work/-odd.txt"]}"#, "a name that starts with a dash"),
            (read("ask-person", "Ship it?", "Yes", "No"), #"{"options":["Yes","No"],"question":"Ship it?"}"#, "a question and its answers"),
            (read("control-computer", "volume", "--value", "30"), #"{"action":"volume","value":30}"#, "one of a few words"),
            (read("quit-app"), "wrong: quit-app needs app.", "something missing"),
            (read("overview", "now"), "wrong: overview doesn't take “now”.", "too much"),
            (read("overview", "--sudo"), "wrong: overview has no --sudo.", "a switch it doesn't have"),
            (read("list-apps", "--limit", "lots"), "wrong: --limit has to be a whole number.", "not a number"),
            (read("overview", "--every", "0"), "wrong: --every takes a number of seconds.", "again after no time at all"),
            (read("check-request"), "none", "the AI's own follow-up isn't a command"), (read("rm"), "none", "nor is anything else"),
        ] { ok(got == want, "typed: \(what)" + (got == want ? "" : " (got \(got))")) }

        // what's printed
        ok(ScriptCLI.show(["answer": "Yes"]) == "Yes" && ScriptCLI.show(["files": [Any]()]) == "Nothing", "one thing is just printed, and so is nothing")
        ok(ScriptCLI.show(["free_gb": 12.25, "ok": true, "apps": [["name": "Safari", "memory": "1.2 GB"], ["name": "Xcode", "memory": "8 GB", "pid": 7]], "disk": ["used": 5]])
            == "Free gb: 12.2\nOk: yes\n\nApps\n  NAME    MEMORY  PID\n  Safari  1.2 GB\n  Xcode   8 GB    7\n\nDisk\n  Used: 5", "a table and a part")

        // the whole command
        var out = "", err = "", asks: [[String: Any]] = [], answers: [[String: Any]] = []
        let lock = NSLock()
        func go(_ a: [String], _ r: [[String: Any]]) -> Int32? {
            out = ""; err = ""; asks = []; answers = r
            return ScriptCLI.run(a, ask: { asks.append($0["connector"] as? [String: Any] ?? [:]); return answers.removeFirst() }, out: { out += $0 + "\n" }, err: { s in lock.withLock { err += s + "\n" } })
        }
        ok(go(["overview", "--json"], [["ok": true, "data": ["a": 1]]]) == 0 && out == "{\"a\":1}\n" && asks[0]["as"] as? String == "script" && asks[0]["tool"] as? String == "overview", "asked as a script, answered as JSON")
        ok(go(["quit-app", "Safari"], [["ok": true, "data": ["status": "waiting", "request_id": "req-1"]], ["ok": false, "error": "They said no. Don't ask again unless they bring it up."]]) == 1
            && err == "Waiting for your answer, here or on your phone…\ntriage: You said no.\n" && out == "" && (asks.last?["args"] as? [String: Any])?["id"] as? String == "req-1", "waits for you, and a no is a no")
        ok(go(["quit-app"], []) == 64 && asks.isEmpty && go(["--background"], []) == nil && go(["tools"], []) == 0 && out.contains("triage quit-app <app>") && !out.contains("check"), "mistakes go nowhere, and the app's own switches aren't commands")
        ok(ConnectorTool.all.filter { $0.cat != "always" }.allSatisfy { go([ScriptCLI.typed($0.name), "--help"], []) == 0 && out.contains($0.title) }, "every one explains itself")

        // the switch
        let suite = "triage.api-check", u = UserDefaults(suiteName: suite)!, key = SymmetricKey(size: .bits256)
        u.removePersistentDomain(forName: suite)
        u.set(Data(#"{"on":true,"clients":[]}"#.utf8), forKey: ConnectorStore.dataKey)
        ok({ let s = ConnectorStore(u, key: nil); return s.on && !s.scripts }(), "settings from before keep what they had, and scripts start off")
        u.removePersistentDomain(forName: suite)
        let s = ConnectorStore(u, key: key)
        s.turnScripts(true)
        let c = ConnectorStore(u, key: key)
        ok(c.scripts && !c.on && c.lets("script") && !c.lets("codex") && c.clients.first?.level("look") == .allow && c.clients.first?.level("apps") == .off, "scripts have a switch of their own, and only look")
        ok(ConnectorStore.who(as: "script", client: "").id == "script" && ConnectorStore.who(as: "", client: "script").id != "script", "an AI app can't call itself a script")
        u.removePersistentDomain(forName: suite)

        // webhooks: addresses
        for a in ["https://example.com/x", "http://localhost:3000/a", "http://192.168.1.5/x", "http://100.100.1.2/x", "http://box.local/x", "https://hooks.slack.com/services/a/b/c"] { ok(Webhook.problem(a) == nil, "address: \(a)") }
        for a in ["", "example.com", "ftp://example.com", "http://example.com/x", "https://me:pw@example.com/", "http://172.32.0.1/", "http://192.168.1/", "http://localhost.example.com/", "file:///etc/hosts"] { ok(Webhook.problem(a) != nil, "not an address: \(a)") }
        ok(Webhook.kind("https://hooks.slack.com/services/x") == .slack && Webhook.kind("https://discord.com/api/webhooks/1/x") == .discord && Webhook.kind("https://discord.com/x") == .plain && Webhook.kind("https://hooks.slack.com.evil.example/") == .plain, "Slack, Discord, and the rest")
        let e = WebhookEvent(id: "i", kind: "cpu", title: "Busy <b>", message: "A & B @everyone", computer: "Mac", at: 1_800_000_000)
        ok(String(decoding: e.body(.slack), as: UTF8.self) == #"{"text":"*Busy &lt;b&gt;*\nA &amp; B @everyone\nMac"}"#, "for Slack")
        ok(String(decoding: e.body(.discord), as: UTF8.self) == #"{"allowed_mentions":{"parse":[]},"content":"**Busy <b>**\nA & B @everyone\nMac"}"#, "for Discord, and it can't ring everyone")
        ok(String(decoding: e.body(.plain), as: UTF8.self) == #"{"at":1800000000,"computer":"Mac","event":"alert","id":"i","kind":"cpu","message":"A & B @everyone","os":"mac","title":"Busy <b>","version":1}"#, "for anything else")
        ok(WebhookEvent.sign("whk_test", 1_800_000_000, Data(#"{"a":1}"#.utf8)) == "sha256=135171c04dc2b20c17a15b76f6df2d3a9a6cf8f67c6f5c5828c0b11b1f9f9cf3", "signed the way everyone checks it")
        ok(Webhooks.read(204) == .sent && Webhooks.read(503) == .again && Webhooks.read(429) == .again && { if case .no = Webhooks.read(404), case .no = Webhooks.read(302) { return true }; return false }(), "what an answer means")

        // webhooks: to a real server on this Mac: trouble first, then fine; then one that points somewhere else
        let q = DispatchQueue(label: "api-check"), server = try! NWListener(using: .tcp, on: .any)
        var got: [String] = [], codes = ["503 Busy", "200 OK", "302 Found\r\nLocation: /elsewhere"], port: UInt16 = 0
        server.newConnectionHandler = { n in
            n.start(queue: q); var all = Data()
            func more() { n.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { d, _, end, _ in
                all.append(d ?? Data()); let t = String(decoding: all, as: UTF8.self)
                if let cut = t.range(of: "\r\n\r\n"), let l = t[..<cut.lowerBound].components(separatedBy: "\r\n").first(where: { $0.lowercased().hasPrefix("content-length:") }), t[cut.upperBound...].utf8.count >= Int(l.dropFirst(15).trimmingCharacters(in: .whitespaces)) ?? 0 {
                    got.append(t); let c = codes.isEmpty ? "200 OK" : codes.removeFirst()
                    n.send(content: Data("HTTP/1.1 \(c)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in n.cancel() })
                } else if !end { more() }
            } }
            more()
        }
        server.stateUpdateHandler = { if case .ready = $0 { port = server.port?.rawValue ?? 0 } }
        server.start(queue: q)
        func until(_ secs: Double, _ f: () -> Bool) -> Bool { let end = Date().addingTimeInterval(secs); while Date() < end { if f() { return true }; RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }; return f() }
        ok(until(10) { q.sync { port } != 0 }, "a server to send to")
        var kept: Data?
        let w = Webhooks(load: { nil }, save: { kept = $0; return true }); w.waits = [0.3]
        ok(w.add("http://example.com") != nil && w.all.isEmpty && w.add(" http://127.0.0.1:\(port)/hook ") == nil && w.add("http://127.0.0.1:\(port)/hook") != nil && w.all.count == 1 && kept != nil, "added once, and kept")
        w.send(w.all[0].id, WebhookEvent(kind: "cpu", title: "T", message: "M", computer: "C", at: Int(Date().timeIntervalSince1970)))
        ok(until(10) { q.sync { got.count } == 2 && w.all[0].last?.hasPrefix("Sent") == true }, "trouble at first, then it gets there")
        let text = q.sync { got.last } ?? "", parts = text.components(separatedBy: "\r\n\r\n")
        func head(_ n: String) -> String { parts[0].components(separatedBy: "\r\n").first { $0.lowercased().hasPrefix(n + ":") }.map { String($0.dropFirst(n.count + 1)).trimmingCharacters(in: .whitespaces) } ?? "" }
        ok(parts.count == 2 && text.hasPrefix("POST /hook ") && head("x-triage-signature") == WebhookEvent.sign(w.all[0].secret, Int(head("x-triage-timestamp")) ?? 0, Data(parts.last!.utf8)), "and the other end can check it")
        var said = ""
        w.test(w.all[0].id) { said = $0 }
        ok(until(10) { !said.isEmpty } && said.contains("302") && q.sync { got.count } == 3, "never sent on to somewhere else (\(said))")
        w.turn(w.all[0].id, false); w.send(w.all[0].id, e)
        ok(!until(1) { q.sync { got.count } > 3 }, "nothing when it's off")
        w.remove(w.all[0].id)
        ok(w.all.isEmpty && kept == nil, "removed, and its key with it")
        server.cancel()

        print(bad == 0 ? "All good" : "\(bad) BAD")
        return bad
    }
}
