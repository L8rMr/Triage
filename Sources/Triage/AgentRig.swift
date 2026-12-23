#if TRIAGE_RIG
import Foundation

/// Only in the agents test's own build (-DTRIAGE_RIG, .github/workflows/agents.yml), never in an app anyone gets: the
/// running Triage with the person and the phone made up. Its own socket, its own rules, and its own hooks in Claude
/// Code's and Codex's settings. Files stand in for how long the keyboard has been still (idle) and what the phone says.
enum AgentRig {
    static func run(_ root: String) -> Never {
        setvbuf(stdout, nil, _IONBF, 0)
        func read(_ n: String) -> String { ((try? String(contentsOfFile: root + "/" + n, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let gate = NSLock(), clock = DateFormatter(); clock.dateFormat = "HH:mm:ss.S"
        func log(_ s: String) {
            gate.withLock {
                guard let f = FileHandle(forWritingAtPath: root + "/app.log") else { return }
                f.seekToEndOfFile(); f.write(Data("\(clock.string(from: Date())) \(s)\n".utf8)); try? f.close()
            }
        }
        AIPrefs.answer = true; AIPrefs.reply = true
        for t in AIConnect.all where t.id == "claude" || t.id == "codex" { log("connect \(t.id): \(AIConnect.shared.connect(t))") }
        AIAlerts.shared.start()
        let s = Asks.shared
        s.on = { true }; s.awaySeconds = { 120 }; s.idle = { Double(read("idle")) ?? 999 }
        s.gone = { _ in log("gone") }
        s.plain = { log("plain \($0.title) | \($0.message)") }
        s.tell = { a in
            log("told \(a.kind) | \(a.title) | \(a.text.replacingOccurrences(of: "\n", with: "⏎"))")
            DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) {
                guard let d = try? JSONSerialization.jsonObject(with: Data(read("answer").utf8)) as? [String: Any] else { return }
                log(s.answer(a.id, d) != nil ? "answered" : "refused")
                log(s.answer(a.id, d) != nil ? "ANSWERED TWICE" : "second answer refused")
            }
            return true
        }
        log("up")
        RunLoop.main.run()
        exit(0)
    }
}
#endif
