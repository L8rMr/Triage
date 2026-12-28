import Foundation
import Darwin

// MARK: - The connector: other AI apps asking Triage about this Mac (MCP over stdin and stdout)
//
// Claude, Codex, Cursor, and the rest start `triage mcp` and talk JSON-RPC to it, a line at a time. This file is only the
// talking: every call goes over Triage's own local door (the same one as `triage notify`) to the running app, which
// decides (Connector.swift). Nothing is decided here, so changing this process changes nothing about what's allowed.
// The PC has the same (Windows/Triage.Core/Remote/ConnectorWire.cs): change both together.

struct ConnectorTool {
    let name: String, cat: String, title: String
    let schema: [String: Any], shown: [String: Any]
    static let file: [String: Any] = (try? JSONSerialization.jsonObject(with: Data(ConnectorTools.json
        .replacingOccurrences(of: "{C}", with: "Mac").replacingOccurrences(of: "{T}", with: "Trash").utf8))) as? [String: Any] ?? [:]
    static let all: [ConnectorTool] = (file["tools"] as? [[String: Any]] ?? []).map { t in
        var shown = t
        shown["cat"] = nil
        return ConnectorTool(name: t["name"] as? String ?? "", cat: t["cat"] as? String ?? "", title: t["title"] as? String ?? "",
                             schema: t["inputSchema"] as? [String: Any] ?? [:], shown: shown)
    }
    static func named(_ n: String) -> ConnectorTool? { all.first { $0.name == n } }

    /// What's wrong with these arguments, in words the AI can act on. nil: nothing.
    func problem(_ a: [String: Any]) -> String? {
        let props = schema["properties"] as? [String: [String: Any]] ?? [:]
        for k in schema["required"] as? [String] ?? [] where a[k] == nil || a[k] is NSNull { return "\(name) needs `\(k)`." }
        for (k, v) in a.sorted(by: { $0.key < $1.key }) {
            guard let p = props[k] else { return "\(name) has no `\(k)`. It takes: \(props.isEmpty ? "nothing" : props.keys.sorted().joined(separator: ", "))." }
            if v is NSNull { continue }
            switch p["type"] as? String {
            case "string":
                guard let s = v as? String, s.count <= 4000 else { return "`\(k)` has to be text." }
                if let e = p["enum"] as? [String], !e.contains(s) { return "`\(k)` has to be one of: \(e.joined(separator: ", "))." }
            case "integer":
                guard !Self.isBool(v), let n = (v as? NSNumber)?.doubleValue, n.isFinite, n == n.rounded(), abs(n) < 1e15 else { return "`\(k)` has to be a whole number." }
                if let m = p["minimum"] as? Double, n < m { return "`\(k)` can't be under \(Int(m))." }
                if let m = p["maximum"] as? Double, n > m { return "`\(k)` can't be over \(Int(m))." }
            case "boolean": guard Self.isBool(v) else { return "`\(k)` has to be true or false." }
            case "array":
                guard let l = v as? [String], l.allSatisfy({ $0.count <= 4000 }) else { return "`\(k)` has to be a list of texts." }
                if let m = p["minItems"] as? Int, l.count < m { return "`\(k)` can't be empty." }
                if let m = p["maxItems"] as? Int, l.count > m { return "`\(k)` can hold \(m) at most. Ask in smaller lots." }
            default: break
            }
        }
        return nil
    }
    private static func isBool(_ v: Any) -> Bool { (v as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false }
}

/// One conversation with one AI app. Speaks the version from July 2026 (every message says who's asking) and the ones
/// before it (a hello first). Pure: `call` is what a tool does, so every case is tested (`--connector-check`).
final class ConnectorWire {
    static let modern = "2026-07-28", older = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private let version: String
    private let call: (_ client: String, _ tool: String, _ args: [String: Any], _ request: String) -> [String: Any]
    private let lock = NSLock()
    private var hello = ""          // the older versions say who they are once

    init(version: String, call: @escaping (String, String, [String: Any], String) -> [String: Any]) { self.version = version; self.call = call }

    private var me: [String: Any] { ["name": "triage", "title": "Triage", "version": version] }

    /// nil: nothing to say back (it was a notification, or an answer to something we never asked).
    func answer(_ line: String) -> String? {
        guard let any = try? JSONSerialization.jsonObject(with: Data(line.utf8), options: [.fragmentsAllowed]) else { return Self.text(Self.error(nil, -32700, "That isn't JSON")) }
        guard let m = any as? [String: Any] else { return Self.text(Self.error(nil, -32600, "One message at a time, please")) }
        guard let method = m["method"] as? String else { return m["result"] != nil || m["error"] != nil ? nil : Self.text(Self.error(m["id"], -32600, "No method")) }
        guard let id = m["id"], id is String || id is NSNumber else { return nil }
        return Self.text(reply(id, method, m["params"] as? [String: Any] ?? [:]))
    }

    private func reply(_ id: Any, _ method: String, _ p: [String: Any]) -> [String: Any] {
        let k = "io.modelcontextprotocol/", meta = p["_meta"] as? [String: Any] ?? [:]
        let asked = meta[k + "protocolVersion"] as? String, new = asked != nil
        if let asked, asked != Self.modern {
            return Self.error(id, -32022, "Unsupported protocol version", ["supported": [Self.modern] + Self.older, "requested": asked])
        }
        if new, meta[k + "clientCapabilities"] as? [String: Any] == nil { return Self.error(id, -32602, "Missing \(k)clientCapabilities") }
        func ok(_ r: [String: Any]) -> [String: Any] {
            var r = r
            if new { r["resultType"] = "complete"; r["_meta"] = [k + "serverInfo": me] }
            return ["jsonrpc": "2.0", "id": id, "result": r]
        }
        func who(_ i: Any?) -> String { let i = i as? [String: Any]; return i?["name"] as? String ?? i?["title"] as? String ?? "" }
        switch method {
        case "initialize":
            let v = p["protocolVersion"] as? String ?? ""
            lock.withLock { hello = who(p["clientInfo"]) }
            return ok(["protocolVersion": Self.older.contains(v) ? v : Self.older[0], "capabilities": ["tools": [:] as [String: Any]], "serverInfo": me,
                       "instructions": ConnectorTool.file["instructions"] as? String ?? ""])
        case "server/discover":
            guard new else { return Self.error(id, -32602, "Missing \(k)protocolVersion") }
            return ok(["supportedVersions": [Self.modern] + Self.older, "capabilities": ["tools": [:] as [String: Any]],
                       "instructions": ConnectorTool.file["instructions"] as? String ?? "", "ttlMs": 300_000, "cacheScope": "public"])
        case "ping": return ok([:])
        case "tools/list":
            var r: [String: Any] = ["tools": ConnectorTool.all.map(\.shown)]
            if new { r["ttlMs"] = 300_000; r["cacheScope"] = "public" }
            return ok(r)
        case "tools/call":
            guard let name = p["name"] as? String, let t = ConnectorTool.named(name) else { return Self.error(id, -32602, "Unknown tool: \(p["name"] as? String ?? "")") }
            let a = p["arguments"] as? [String: Any] ?? [:]
            let said = new ? who(meta[k + "clientInfo"]) : lock.withLock { hello }
            let r: [String: Any] = t.problem(a).map { ["ok": false, "error": $0] } ?? call(said, name, a, Self.key(id))
            let good = r["ok"] as? Bool == true
            let words = good ? Self.text(r["data"] as? [String: Any] ?? [:]) : r["error"] as? String ?? "Triage couldn't do that"
            return ok(["content": [["type": "text", "text": words]], "isError": !good])
        default: return Self.error(id, -32601, "Triage doesn't do \(method)")
        }
    }

    static func key(_ id: Any?) -> String { id.map { "\($0 is String ? "s" : "n")\($0)" } ?? "" }
    private static func error(_ id: Any?, _ code: Int, _ message: String, _ data: [String: Any]? = nil) -> [String: Any] {
        var e: [String: Any] = ["code": code, "message": message]
        e["data"] = data
        var o: [String: Any] = ["jsonrpc": "2.0", "error": e]
        o["id"] = id
        return o
    }
    static func text(_ o: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(o), let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]) else { return "{}" }
        return String(decoding: d, as: UTF8.self)
    }
}

/// `triage mcp [--as claude]`, started by the AI app and ended by it (it closes our input).
enum ConnectorCLI {
    private static let lock = NSLock()
    private static var open: [String: Int32] = [:]           // calls on their way, by request, so one can be let go

    static func run(_ a: [String]) -> Int32 {
        let me = a.firstIndex(of: "--as").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } ?? ""
        signal(SIGPIPE, SIG_IGN)
        let wire = ConnectorWire(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1") { client, tool, args, request in
            ask(["connector": ["as": me, "client": client, "tool": tool, "args": args] as [String: Any]], request)
        }
        let out = NSLock(), busy = DispatchGroup()
        while let line = readLine(strippingNewline: true) {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if line.contains("notifications/cancelled"), let o = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], o["id"] == nil,
               o["method"] as? String == "notifications/cancelled" {
                let k = ConnectorWire.key((o["params"] as? [String: Any])?["requestId"])
                lock.withLock { if let s = open[k] { shutdown(s, SHUT_RDWR) } }
                continue
            }
            busy.enter()
            Thread.detachNewThread {            // a call can wait for a person; the next one mustn't wait for it
                defer { busy.leave() }
                guard let r = wire.answer(line) else { return }
                out.withLock {
                    let d = Data((r + "\n").utf8)
                    d.withUnsafeBytes { b in var at = 0; while at < b.count { let n = Darwin.write(1, b.baseAddress! + at, b.count - at); if n <= 0 { exit(0) }; at += n } }
                }
            }
        }
        // it stopped asking: finish what's nearly done, let go of anything that's waiting for a person
        if busy.wait(timeout: .now() + 2) == .timedOut { lock.withLock { open.values.forEach { shutdown($0, SHUT_RDWR) } } }
        return 0
    }

    private static func ask(_ o: [String: Any], _ request: String) -> [String: Any] {
        guard let s = connect() ?? launch() else { return ["ok": false, "error": "Triage isn't open on this Mac, and it couldn't be opened. Ask the person to open it."] }
        lock.withLock { open[request] = s }
        defer { lock.withLock { open[request] = nil }; close(s) }
        guard var d = try? JSONSerialization.data(withJSONObject: o) else { return ["ok": false, "error": "Triage couldn't read that"] }
        d.append(0x0A)
        guard d.withUnsafeBytes({ Darwin.write(s, $0.baseAddress, d.count) }) == d.count else { return ["ok": false, "error": "Triage closed while it was being asked. Try again."] }
        var out = Data(), buf = [UInt8](repeating: 0, count: 65_536)
        while true {
            let n = read(s, &buf, buf.count)
            if n <= 0 { break }
            out.append(buf, count: n)
        }
        return (try? JSONSerialization.jsonObject(with: out)) as? [String: Any] ?? ["ok": false, "error": "Triage didn't answer. Try again in a moment."]
    }

    private static func connect() -> Int32? {
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0, var addr = AIAlerts.address(AIAlerts.socketPath) else { return nil }
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } == 0
        guard ok else { close(s); return nil }
        var tv = timeval(tv_sec: 90, tv_usec: 0)
        setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        return s
    }

    static func openTriage() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-g", "-b", "com.alenlvovich.triage"]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        try? p.run(); p.waitUntilExit()
    }
    private static let opening = NSLock()
    private static func launch() -> Int32? {
        opening.withLock {
            if let s = connect() { return s }
            openTriage()
            for _ in 0..<40 { if let s = connect() { return s }; usleep(500_000) }
            return nil
        }
    }
}
