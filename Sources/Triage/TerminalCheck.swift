import Foundation
import CryptoKit
import Network

/// `--terminal-check`: Pocket Terminal: the switch, the key, and a real shell on a real terminal. Exit code = failures.
/// The PC's smoke test has the same cases (TerminalTests.cs).
enum TerminalCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0; func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }
        let kept = TermAccess.all, me = "check-phone", s = RemoteSession(conn: NWConnection(host: "127.0.0.1", port: 9, using: .tcp), server: RemoteServer.shared); defer { TermAccess.all = kept }
        s.deviceID = me
        func ask(_ a: [String: Any], _ who: RemoteSession? = nil) -> (d: [String: Any], no: String?) {
            var out: ([String: Any], String?)?
            PocketTerminal.shared.handle(a, who ?? s) { r in DispatchQueue.main.async { switch r { case .success(let d): out = (d, nil); case .failure(let e): out = ([:], e.message) } } }
            let until = Date().addingTimeInterval(25); while out == nil, Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            return out ?? ([:], "no answer")
        }
        // the switch, and the key
        let key = P256.Signing.PrivateKey(), pub = key.publicKey.x963Representation.base64EncodedString(), other = P256.Signing.PrivateKey()
        TermAccess.set(me, false)
        ok(ask(["do": "state"]).d["on"] as? Bool == false && ask(["do": "open"]).no?.contains("off for this phone") == true && ask(["do": "ask", "key": pub]).no != nil, "off until it's turned on here")
        TermAccess.set(me, true)
        ok(ask(["do": "state"]).d["on"] as? Bool == true && TermAccess.waiting(me) && ask(["do": "open"]).no == "Terminal is locked" && ask(["do": "home"]).no == "Terminal is locked", "on, and locked")
        ok(ask(["do": "ask", "key": "AAAA"]).no != nil && TermAccess.waiting(me), "a key that isn't one")
        func answer(_ k: P256.Signing.PrivateKey, _ q: [String: Any], phone: String? = nil) -> [String: Any] {
            ["do": "unlock", "sig": (try! k.signature(for: TermAccess.says(phone ?? me, q["nonce"] as? String ?? ""))).derRepresentation.base64EncodedString()] }
        var q = ask(["do": "ask", "key": pub]).d; ok(q["nonce"] != nil && !TermAccess.waiting(me), "the first key is the phone's")
        ok(ask(["do": "ask", "key": other.publicKey.x963Representation.base64EncodedString()]).no?.contains("changed") == true, "another key isn't")
        ok(ask(answer(other, q)).no != nil && !s.term.open, "signed with the wrong key")
        ok(ask(answer(key, q)).no == "Try again", "one question, one try")
        q = ask(["do": "ask", "key": pub]).d; ok(ask(answer(key, q, phone: "another")).no != nil, "signed for another phone")
        q = ask(["do": "ask", "key": pub]).d; let right = answer(key, q), home = ask(right); ok(home.no == nil && s.term.open && (home.d["shells"] as? [Any])?.count == 1, "and the right one")
        ok(ask(right).no != nil, "an old answer is no good again")
        let two = RemoteSession(conn: NWConnection(host: "127.0.0.1", port: 9, using: .tcp), server: RemoteServer.shared); two.deviceID = me; ok(ask(["do": "home"], two).no == "Terminal is locked", "each connection asks for itself")
        s.term.good = Date().addingTimeInterval(-601); ok(ask(["do": "home"]).no == "Terminal is locked", "ten quiet minutes lock it"); s.term.good = Date()

        // a real shell
        let t = ask(["do": "open", "kind": "shell", "cols": 100, "rows": 30]), id = t.d["id"] as? String ?? ""; ok(!id.isEmpty, "a shell opens: \(t.no ?? "")")
        var at = 0, all = ""
        func hear(_ want: String, _ secs: Double = 15, _ x: String? = nil) -> Bool {
            let until = Date().addingTimeInterval(secs)
            while Date() < until { let r = ask(["do": "read", "id": x ?? id, "from": at, "wait": 1.0]); if r.no != nil { return false }; at = r.d["to"] as? Int ?? at; all += String(decoding: Data(base64Encoded: r.d["data"] as? String ?? "") ?? Data(), as: UTF8.self); if all.contains(want) { return true }; if r.d["code"] != nil { return false } }
            return false
        }
        func type(_ w: String, _ x: String? = nil) { _ = ask(["do": "write", "id": x ?? id, "data": Data(w.utf8).base64EncodedString()]) }
        type("PS1='$ '; echo a$((40+2))b\n"); ok(hear("a42b"), "it answers")
        all = ""; type("tty; stty size; echo $TERM; pwd; echo end$((1))\n"); ok(hear("end1") && all.contains("/dev/ttys") && all.contains("30 100") && all.contains("xterm-256color") && all.contains(NSHomeDirectory()), "a real terminal, the right size, at home")
        all = ""; _ = ask(["do": "size", "id": id, "cols": 44, "rows": 20]); type("stty size; echo end$((2))\n"); ok(hear("end2") && all.contains("20 44"), "it turns with the phone")
        all = ""; type("sleep 30\n"); _ = hear("sleep 30"); usleep(500_000); let then = Date(); type("\u{3}"); type("echo back$((3))\n"); ok(hear("back3", 8) && Date().timeIntervalSince(then) < 8, "Control-C reaches what's running")
        ok(!all.contains("no job control"), "job control works")
        all = ""; type("printf '日本語 é 🚀\\n'; echo end$((4))\n"); ok(hear("end4") && all.contains("日本語 é 🚀"), "letters from everywhere")
        // more than fits: the shell waits for the phone, and nothing is lost while it reads
        all = ""; type("seq 1 400000 | tail -c 2700000; echo end$((5))\n"); ok(hear("end5", 60), "a flood ends"); let n = all.split(whereSeparator: \.isNewline).compactMap { Int($0) }; ok(n.count > 300_000 && zip(n, n.dropFirst()).allSatisfy { $1 == $0 + 1 }, "and every line of it came, in order (\(n.count))")
        // away and back: from the start of what's kept, and from the middle
        let again = ask(["do": "read", "id": id, "from": 0]).d; ok((again["from"] as? Int ?? 0) > 0 && (again["end"] as? Int ?? 0) == at, "picking up later")
        ok(ask(["do": "read", "id": id, "from": 0], two).no != nil, "not without unlocking"); let someone = RemoteSession(conn: NWConnection(host: "127.0.0.1", port: 9, using: .tcp), server: RemoteServer.shared); someone.deviceID = "other"
        TermAccess.set("other", true); someone.term.good = Date(); ok(ask(["do": "read", "id": id, "from": 0], someone).no != nil && (ask(["do": "home"], someone).d["terminals"] as? [Any])?.isEmpty == true, "one phone can't see another's"); TermAccess.set("other", false)
        type("exit 7\n"); var code: Int?; for _ in 0..<20 { let r = ask(["do": "read", "id": id, "from": at, "wait": 1.0]).d; at = r["to"] as? Int ?? at; if let c = r["code"] as? Int { code = c; break } }; ok(code == 7, "how it ended: \(code.map(String.init) ?? "nothing")")
        // closing takes what runs in it along
        at = 0; all = ""; let u = ask(["do": "open", "kind": "shell"]).d["id"] as? String ?? ""; type("sh -c 'echo pid $$ end; exec sleep 300'\n", u); _ = hear("end\r", 15, u); let pid = all.components(separatedBy: "pid ").compactMap { Int32($0.prefix { $0.isNumber }) }.last ?? 0
        ok(pid > 0 && kill(pid, 0) == 0, "something runs in it"); TermAccess.set(me, false); var gone = false; for _ in 0..<50 where !gone { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); gone = kill(pid, 0) != 0 }; ok(gone, "turning it off ends that too")

        // Docker's words
        let c = PocketTerminal.containers(from: "ab12\tweb\tnginx:1\tUp 2 hours\tshop\ncd34\told job\tbusybox\tExited (0) 3 days ago\t\n")
        ok(c.count == 2 && c[0]["running"] as? Bool == true && c[0]["project"] as? String == "shop" && c[1]["running"] as? Bool == false && c[1]["name"] as? String == "old job", "containers")
        let p = PocketTerminal.projects(from: "WARN something\n[{\"Name\":\"shop\",\"Status\":\"running(2)\",\"ConfigFiles\":\"/a/docker-compose.yml,/a/more.yml\"}]"); ok(p.count == 1 && p[0]["files"] as? [String] == ["/a/docker-compose.yml", "/a/more.yml"], "Compose projects"); ok(PocketTerminal.projects(from: "oops").isEmpty, "and no Compose")
        ok((try? PocketTerminal.shared.plan(["kind": "compose", "project": "shop", "verb": "rm -rf"])) == nil && (try? PocketTerminal.shared.plan(["kind": "logs", "container": "nope; ls"])) == nil, "nothing made up is run")
        print(bad == 0 ? "Terminal: all good" : "Terminal: \(bad) bad"); return bad
    }
}
