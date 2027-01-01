import Foundation
import CryptoKit

/// `--sweep-check`: telling a real key from an example, and where they're found. Every key here is made up, and it only looks in a
/// folder of its own. Exit code = failures. The PC's smoke test has the same cases (SweepTests.cs).
enum SweepCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0
        func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }
        // put together here, so nothing that searches this code for keys finds one
        func r(_ n: Int, _ from: String = "aB3dE5gH7jK9mN2pQ4rS6tU8vW0xYz1") -> String { let f = Array(from); return String((0..<n).map { f[($0 * 7 + $0 / f.count) % f.count] }) }
        func has(_ what: String, _ text: String, loose: Bool = false) { let h = SecretRead.text(text, loose: loose); ok(h.count == 1 && h[0].what == what && !h[0].shown.contains(h[0].secret), "\(what): \(h.isEmpty ? "nothing" : h.map { $0.what + " " + $0.shown }.joined(separator: ", "))") }
        func no(_ text: String, loose: Bool = false) { let h = SecretRead.text(text, loose: loose); ok(h.isEmpty, "not one: \(text.prefix(70).replacingOccurrences(of: "\n", with: " ⏎ "))\(h.first.map { " → " + $0.what + " " + $0.shown } ?? "")") }
        has("Anthropic key", "key = \"sk-" + "ant-api03-" + r(90) + "\"")
        has("OpenAI key", "OPENAI_API_KEY=sk-" + "proj-" + r(100), loose: true)
        has("GitHub token", "git clone https://x:ghp" + "_" + r(36) + "@github.com/a/b")
        has("AWS key", "aws_access_key_id = AK" + "IA" + r(16, "ABCDEFGHJKLMNPQRSTUVWXYZ234567"), loose: true)
        has("Google API key", "const k='AI" + "za" + r(35) + "'")
        has("Stripe key", "sk_" + "live_" + r(24))
        has("Slack token", "xox" + "b-" + r(40))
        has("Slack webhook", "https://hooks.sl" + "ack.com/services/" + r(40))
        has("npm token", "//registry.npmjs.org/:_authToken=np" + "m_" + r(36), loose: true)
        has("Private key", "-----BEGIN OPENSSH PRIV" + "ATE KEY-----\n" + r(70) + "\n")
        has("Private key", "{\"private_key\": \"-----BEGIN PRIV" + "ATE KEY-----\\n" + r(64) + "\\n\"}")
        no("Paste it in, from -----BEGIN PRIV" + "ATE KEY----- to the end.\nThen press Save.\n")
        has("Password in a web address", "DATABASE_URL=postgres://app:hunter22x@db.internal/shop", loose: true)
        has("Telegram bot token", "83927465" + ":AA" + r(33))
        has("Password", "password: \"Tr0ub4dor&3\"")
        has("Password", "DB_PASSWORD=correct7horse", loose: true)
        has("Key or token", "client_secret = '" + r(32) + "'")
        has("Key or token", "curl -H 'Authorization: Bearer " + r(40) + "' https://x", loose: true)
        has("Key or token", "{\"apiKey\": \"" + r(32, "0123456789abcdef") + "\"}")
        no("password: \"\"")
        no("password = getenv('PASSWORD')")
        no("const password = passwordField.value;")
        no("API_KEY=your-api-key-here", loose: true)
        no("api_key: \"${API_KEY}\"")
        no("SECRET=changeme123", loose: true)
        no("token: { type: string }", loose: true)
        no("\"password\": \"password\"")
        no("passwordPlaceholder: \"Enter 8 letters or more\"")
        no("api_key = \"xxxxxxxxxxxxxxxxxxxxxxxx1\"")
        no("tokenUrl: 'https://auth.example.com/v2/token'")
        no("postgres://user:password@localhost/db")
        no("postgres://$USER:$PASS@host/db")
        no("AK" + "IAIOSFODNN7EXAMPLE")
        no("secretName: \"my-app-tls-2024-certificate\"")
        no("integrity sha512-" + r(80) + "==")
        no("access_token: String,")
        no("resetPasswordToken = models.CharField(max_length=128)")
        no("PASSWORD=op://vault/item/password", loose: true)
        no("sk-learn is a library, task-runner too")
        no("commit " + r(40, "0123456789abcdef"))
        no("password = config.database.password1", loose: true)
        no("eventKey: \"ArrowLeft-and-ArrowRight-2\"")
        let two = SecretRead.text("a\nb\nTOKEN_A='x'\nmy_secret = \"\(r(30))\"\nmy_secret = \"\(r(30))\"\n", loose: false); ok(two.count == 1 && two[0].line == 4, "the line it's on, and once each")
        let s = SecretRead.hide("ghp" + "_" + r(36)); ok(s.hasPrefix("ghp_••••") && s.count == 12 && SecretRead.hide("hunter22") == "••••••••", "what's shown can't be used: \(s)")
        let big = String(repeating: "const token = require('./token'); let key = map.get(id); // password rules\n", count: 14000), began = Date(); _ = SecretRead.text(big, loose: false); let took = Date().timeIntervalSince(began); ok(took < 6, "a megabyte of code in \(Int(took * 1000)) ms")

        // where: a made-up home, with a real Git project in it when git is here
        let fm = FileManager.default, den = URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath().path + "/triage-sweep-\(UUID().uuidString.prefix(8))", shop = den + "/shop", key = SymmetricKey(data: Data(repeating: 0, count: 32)); defer { try? fm.removeItem(atPath: den) }
        func put(_ p: String, _ t: String) { let f = den + "/" + p; try? fm.createDirectory(atPath: (f as NSString).deletingLastPathComponent, withIntermediateDirectories: true); try? t.write(toFile: f, atomically: true, encoding: .utf8) }
        let gh = "ghp" + "_" + r(36), oa = "sk-" + "proj-" + r(60), an = "sk-" + "ant-api03-" + r(70), st = "sk_" + "live_" + r(30)
        put("shop/src/pay.ts", "const k = \"\(st)\"\n"); put("shop/.env", "OPENAI_API_KEY=\(oa)\nDB_PASSWORD=hunter22x\n"); put("shop/tests/a.test.ts", "password: \"Tr0ub4dor&3\""); put("shop/node_modules/x/i.js", "'\(an)'"); put("shop/logo.png", gh); put("shop/.env.example", "A_SECRET=\(r(30))")
        put(".zsh_history", "ls\n: 1:0;export OPENAI_API_KEY=\(oa)\ncd shop\n"); put("Downloads/note.txt", "password: Tr0ub4dor&3"); put("Downloads/config.json", "{\"k\":\"\(an)\"}")
        put(".claude/projects/-shop/11.jsonl", "{\"type\":\"user\",\"timestamp\":\"2026-12-28T10:00:00Z\",\"cwd\":\"/shop\",\"message\":{\"role\":\"user\",\"content\":\"use \(st)\"}}\n{\"type\":\"assistant\",\"cwd\":\"/shop\",\"message\":{\"content\":[]}}\n")
        // only the tests run git, and only where it's really there: on a new Mac, /usr/bin/git asks to install something
        func git(_ a: String...) -> Bool { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["-C", shop] + a; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; guard (try? p.run()) != nil else { return false }; p.waitUntilExit(); return p.terminationStatus == 0 }
        let real = fm.fileExists(atPath: "/Library/Developer/CommandLineTools/usr/bin/git") || fm.fileExists(atPath: "/Applications/Xcode.app"), g = real && git("init", "-q") && git("add", "src/pay.ts", "tests")
        if g { _ = git("remote", "add", "origin", "https://me:\(gh)@github.com/me/shop"); let a = SecretSweep.tracked(shop); ok(a?.count == 2 && a?.contains("src/pay.ts") == true, "what Git keeps"); _ = git("update-index", "--index-version", "4"); let b = SecretSweep.tracked(shop); ok(b?.count == 2 && b?.contains("tests/a.test.ts") == true, "and in its shorter kind of list") }
        let sw = SecretSweep(den, key: key); sw.project(shop); sw.yours(); sw.agents(since: 0); var all = sw.finds; func f(_ v: String) -> SecretFind? { all.first { $0.print == sw.print(v) } }
        ok(f(st)?.level == (g ? "high" : "mid") && f(st)?.places.contains { $0.place == "agent" } == true && f(st)?.fix?.contains("stripe") == true, "a key in the code, which an agent was given too: \(f(st)?.places.map(\.place) ?? [])")
        ok(f(oa)?.level == "mid" && f(oa)?.places.count == 2 && f(oa)?.places.contains { $0.place == "history" && $0.line == 2 } == true, "one key in two places is one find"); ok(!g || f(gh)?.level == "high" && f(gh)?.places[0].place == "remote", "a key in the project's Git address")
        ok(f(an)?.places.map(\.place) == ["download"], "Downloads, and never node_modules"); ok(f("Tr0ub4dor&3") == nil && f("hunter22x")?.level == "low" && f(r(30)) == nil, "made-up ones in tests and examples don't count")
        let kept = (try? JSONEncoder().encode(all)).map { String(decoding: $0, as: UTF8.self) } ?? ""; ok(all.first?.level == (g ? "high" : "mid") && !kept.isEmpty && !kept.contains(oa.dropFirst(12).prefix(28)), "the worst first, and never the secret itself")
        let hist = den + "/.zsh_history"; let n = sw.clear(hist, sw.print(oa)); all = sw.finds; ok(n == 1 && (try? String(contentsOfFile: hist, encoding: .utf8)) == "ls\ncd shop\n" && sw.clear(shop + "/.env", sw.print(oa)) == nil && f(oa)?.places.count == 1, "taken out of the history, and only from a history")
        ok(SecretSweep(den, key: SymmetricKey(size: .bits256)).print(oa) != sw.print(oa), "a print means nothing on another Mac")
        let store = SweepStore(den + "/kept.json", den, key: { key }); store.folder(shop, true); ok(store.folders(store.last.folders) == [shop], "the folders it looks in")
        store.look(); let until = Date().addingTimeInterval(60); while store.busy && Date() < until { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
        let first = store.shown.count; store.leave(sw.print(st)); let onDisk = (try? String(contentsOfFile: den + "/kept.json", encoding: .utf8)) ?? "", again = SweepStore(den + "/kept.json", den, key: { key })
        ok(!store.busy && first >= 3 && store.last.files > 3 && store.shown.count == first - 1 && !onDisk.isEmpty && !onDisk.contains(st.dropFirst(8).prefix(20)) && again.shown.count == first - 1, "start to finish: \(first) found, one left, and remembered without the secrets")
        print(bad == 0 ? "all good" : "\(bad) bad"); return bad
    }
}
