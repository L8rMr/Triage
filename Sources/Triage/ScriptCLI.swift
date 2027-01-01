import Foundation
import Darwin

// MARK: - `triage overview`, `triage quit-app Safari`: Triage from a script
//
// The same list of things the connector gives an AI app, through the same local door, with switches of its own
// (Settings › AI › Scripts). Nothing is decided here: this only reads what was typed, and prints the answer. The PC has
// the same (Windows/Triage.Core/Remote/ScriptCli.cs): change both together.

enum ScriptCLI {
    struct Asked: Equatable { var tool = "", args: [String: String] = [:], json = false, every: Int?, help = false }
    struct Wrong: Error { let words: String }

    /// list_apps, typed as list-apps (or list_apps).
    static func tool(_ word: String) -> ConnectorTool? { ConnectorTool.named(word.lowercased().replacingOccurrences(of: "-", with: "_")).flatMap { $0.cat == "always" ? nil : $0 } }
    static func typed(_ name: String) -> String { name.replacingOccurrences(of: "_", with: "-") }

    // MARK: Reading what was typed

    static func read(_ t: ConnectorTool, _ words: [String], here: String) throws -> (args: [String: Any], json: Bool, every: Int?, help: Bool) {
        let props = t.schema["properties"] as? [String: [String: Any]] ?? [:], need = t.schema["required"] as? [String] ?? []
        var a: [String: Any] = [:], loose: [String] = [], json = false, every: Int?, help = false, i = 0, plain = false
        func type(_ k: String) -> String { props[k]?["type"] as? String ?? "string" }
        func put(_ k: String, _ v: String) throws {
            switch type(k) {
            case "integer":
                guard let n = Int(v) else { throw Wrong(words: "--\(typed(k)) has to be a whole number.") }
                a[k] = n
            case "boolean":
                guard let b = ["true": true, "yes": true, "false": false, "no": false][v.lowercased()] else { throw Wrong(words: "--\(typed(k)) has to be true or false.") }
                a[k] = b
            case "array": a[k] = (a[k] as? [String] ?? []) + [place(k, v, here)]
            default: a[k] = place(k, v, here)
            }
        }
        while i < words.count {
            let w = words[i]; i += 1
            if plain || !w.hasPrefix("-") || w == "-" || Int(w) != nil { loose.append(w); continue }
            if w == "--" { plain = true; continue }
            if w == "-h" || w == "--help" { help = true; continue }
            let bare = String(w.drop { $0 == "-" }), cut = bare.firstIndex(of: "=")
            let name = (cut.map { String(bare[..<$0]) } ?? bare).lowercased().replacingOccurrences(of: "-", with: "_"), given = cut.map { String(bare[bare.index(after: $0)...]) }
            if name == "json", given == nil { json = true; continue }
            func value() throws -> String {
                if let given { return given }
                guard i < words.count else { throw Wrong(words: "--\(typed(name)) needs something after it.") }
                i += 1; return words[i - 1]
            }
            if name == "every" {
                guard let n = Int(try value()), n >= 1, n <= 86_400 else { throw Wrong(words: "--every takes a number of seconds.") }
                every = n; continue
            }
            guard props[name] != nil else { throw Wrong(words: "\(typed(t.name)) has no --\(typed(name)).") }
            if type(name) == "boolean", given == nil { a[name] = true } else { try put(name, try value()) }
        }
        // what came without a name goes where something is still needed, in order; a list leaves room for what comes after it
        var open = need.filter { a[$0] == nil }
        while !loose.isEmpty {
            guard !open.isEmpty else { throw Wrong(words: "\(typed(t.name)) doesn't take “\(loose[0])”.") }
            let k = open.removeFirst()
            let n = type(k) == "array" ? max(1, loose.count - open.count) : 1
            for v in loose.prefix(n) { try put(k, v) }
            loose.removeFirst(min(n, loose.count))
        }
        if !help {
            if let k = need.first(where: { a[$0] == nil }) { throw Wrong(words: "\(typed(t.name)) needs \(k.replacingOccurrences(of: "_", with: " ")).\n\n\(how(t))") }
            if let p = t.problem(a) { throw Wrong(words: p.replacingOccurrences(of: t.name, with: typed(t.name))) }
        }
        return (a, json, every, help)
    }
    /// A place typed from where you are, in full.
    private static func place(_ k: String, _ v: String, _ here: String) -> String {
        guard ["path", "paths", "to", "in", "folder"].contains(k), !v.isEmpty else { return v }
        let p = (v as NSString).expandingTildeInPath
        return p.hasPrefix("/") ? (p as NSString).standardizingPath : ((here as NSString).appendingPathComponent(p) as NSString).standardizingPath
    }

    // MARK: Printing

    /// For reading. (For a program: --json.)
    static func show(_ o: [String: Any]) -> String {
        if o.count == 1, let v = o.values.first, let s = word(v) { return s }
        let l = lines(o, 0)
        return l.isEmpty ? "Nothing" : l.joined(separator: "\n")
    }
    private static func word(_ v: Any) -> String? {
        if v is NSNull { return "" }
        if let s = v as? String { return s }
        guard let n = v as? NSNumber else { return nil }
        if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "yes" : "no" }
        let d = n.doubleValue
        return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), d)
    }
    private static func label(_ k: String) -> String { let s = k.replacingOccurrences(of: "_", with: " "); return s.prefix(1).uppercased() + s.dropFirst() }
    /// Names first, then the rest by letter: the same every time.
    private static func order(_ keys: [String]) -> [String] {
        let first = ["name", "title", "path", "port", "id"]
        return keys.sorted { a, b in let x = first.firstIndex(of: a) ?? 9, y = first.firstIndex(of: b) ?? 9; return x == y ? a < b : x < y }
    }
    private static func lines(_ o: [String: Any], _ by: Int) -> [String] {
        let pad = String(repeating: " ", count: by), keys = order(Array(o.keys))
        var out: [String] = []
        for k in keys { if let s = word(o[k]!), !s.isEmpty { out.append("\(pad)\(label(k)): \(s.replacingOccurrences(of: "\n", with: "\n\(pad)  "))") } }
        for k in keys where word(o[k]!) == nil {
            if let d = o[k] as? [String: Any] { if !d.isEmpty { out += ["", "\(pad)\(label(k))"] + lines(d, by + 2) } }
            else if let l = o[k] as? [Any], !l.isEmpty { out += ["", "\(pad)\(label(k))"] + list(l, by + 2) }
        }
        return out.first == "" ? Array(out.dropFirst()) : out
    }
    private static func list(_ l: [Any], _ by: Int) -> [String] {
        let pad = String(repeating: " ", count: by)
        guard let rows = l as? [[String: Any]] else { return l.map { pad + (word($0) ?? ConnectorWire.text(["": $0])) } }
        // a table when every row is flat; otherwise one after another
        guard rows.allSatisfy({ $0.values.allSatisfy { word($0) != nil } }) else { return rows.enumerated().flatMap { ($0.offset == 0 ? [] : [""]) + lines($0.element, by) } }
        let cols = order(Array(Set(rows.flatMap(\.keys))))
        let cells = rows.map { r in cols.map { c in r[c].flatMap(word)?.replacingOccurrences(of: "\n", with: " ") ?? "" } }
        let wide = cols.indices.map { i in max(cols[i].count, cells.map { $0[i].count }.max() ?? 0) }
        func row(_ c: [String]) -> String {
            var s = pad
            for (i, x) in c.enumerated() { s += i == c.count - 1 ? x : x + String(repeating: " ", count: wide[i] - x.count + 2) }
            while s.hasSuffix(" ") { s.removeLast() }
            return s
        }
        return [row(cols.map { $0.replacingOccurrences(of: "_", with: " ").uppercased() })] + cells.map(row)
    }

    // MARK: Help

    static var list_: String {
        ConnectorTool.all.filter { $0.cat != "always" }.map { t in "  triage " + usage(t).padding(toLength: max(40, usage(t).count + 1), withPad: " ", startingAt: 0) + t.title }.joined(separator: "\n")
    }
    private static func usage(_ t: ConnectorTool) -> String {
        let props = t.schema["properties"] as? [String: [String: Any]] ?? [:]
        return ([typed(t.name)] + (t.schema["required"] as? [String] ?? []).map { "<\($0)\(props[$0]?["type"] as? String == "array" ? "…" : "")>" }).joined(separator: " ")
    }
    static func how(_ t: ConnectorTool) -> String {
        let props = t.schema["properties"] as? [String: [String: Any]] ?? [:], need = t.schema["required"] as? [String] ?? []
        var s = "triage \(usage(t))\n  \(t.title)\n"
        for k in props.keys.sorted() where !need.contains(k) {
            let p = props[k]!, kind = (p["enum"] as? [String])?.joined(separator: "|") ?? (p["type"] as? String == "integer" ? "number" : p["type"] as? String == "boolean" ? "" : "text")
            s += "  --\(typed(k))\(kind.isEmpty ? "" : " " + kind)\n"
        }
        for k in need { if let e = props[k]?["enum"] as? [String] { s += "  <\(k)>: \(e.joined(separator: ", "))\n" } }
        return s + "  --json        for a program to read\n  --every 5     again every 5 seconds, until you stop it"
    }

    // MARK: Doing it

    /// What the app says is for an AI to read; you're the person.
    static func toYou(_ s: String) -> String {
        s.replacingOccurrences(of: " Don't ask again unless they bring it up.", with: "").replacingOccurrences(of: "They said no", with: "You said no")
            .replacingOccurrences(of: " Ask the person to open it.", with: "")
    }

    /// nil: not one of ours.
    static func run(_ args: [String], ask: ([String: Any]) -> [String: Any], out: (String) -> Void, err: @escaping (String) -> Void) -> Int32? {
        guard let first = args.first else { return nil }
        if first == "tools" || first == "commands" { out(list_); return 0 }
        guard let t = tool(first) else { return nil }
        let r: (args: [String: Any], json: Bool, every: Int?, help: Bool)
        do { r = try read(t, Array(args.dropFirst()), here: FileManager.default.currentDirectoryPath) }
        catch { err("triage: " + ((error as? Wrong)?.words ?? "I couldn't read that.")); return 64 }
        if r.help { out(how(t)); return 0 }
        func call(_ tool: String, _ a: [String: Any]) -> [String: Any] { ask(["connector": ["as": ConnectorStore.script, "client": "", "tool": tool, "args": a] as [String: Any]]) }
        while true {
            var told = false
            func wait() { if !told { told = true; err("Waiting for your answer, here or on your phone…") } }
            let slow = DispatchWorkItem { wait() }
            if !["look", "names", "contents"].contains(t.cat) { DispatchQueue.global().asyncAfter(deadline: .now() + 2, execute: slow) }
            var o = call(t.name, r.args); slow.cancel()
            while let d = o["data"] as? [String: Any], d["status"] as? String == "waiting", let id = d["request_id"] as? String { wait(); sleep(3); o = call("check_request", ["id": id]) }
            let good = o["ok"] as? Bool == true, d = o["data"] as? [String: Any] ?? [:], words = toYou(o["error"] as? String ?? "Triage couldn't do that")
            if r.json { out(ConnectorWire.text(good ? d : ["error": words])) } else if good { out(show(d)) } else { err("triage: " + words) }
            guard let n = r.every else { return good ? 0 : 1 }
            sleep(UInt32(n)); if !r.json { out("") }
        }
    }
}
