import Foundation
import Network

/// A connection that goes nowhere and is never started: the phone's requests come with one, the connector's don't.
enum NWConnectionStub { static func make() -> NWConnection { NWConnection(host: "127.0.0.1", port: 9, using: .tcp) } }

// MARK: - What an AI app is told: the phone's own answers, without what only a screen needs. Pure (`--connector-check`).
// The PC has the same shapes (Windows/Triage.Core/Remote/ConnectorShape.cs): change both together.

enum ConnectorShape {
    typealias D = [String: Any]
    static func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
    static func one(_ v: Any?) -> Double { (num(v) * 10).rounded() / 10 }
    static func size(_ v: Any?) -> String {
        let b = max(0, num(v)), u: [(Double, String)] = [(1e12, "TB"), (1e9, "GB"), (1e6, "MB"), (1e3, "KB")]
        guard let (d, n) = u.first(where: { b >= $0.0 }) else { return "\(Int(b)) bytes" }
        return b / d >= 100 ? "\(Int((b / d).rounded())) \(n)" : "\((b / d * 10).rounded() / 10) \(n)"
    }
    /// Memory is counted the way the computer itself counts it: 16 GB of memory is 16, not 17.2.
    static func mem(_ v: Any?) -> String { "\((num(v) / 1_073_741_824 * 10).rounded() / 10) GB" }
    static func time(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ssxxx"
        return f.string(from: d)
    }
    static func date(_ s: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        for p in ["yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd'T'HH:mmXXXXX", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm"] { f.dateFormat = p; if let d = f.date(from: s) { return d } }
        return nil
    }

    /// What the phone would be told, in words that fit an AI app.
    static func said(_ s: String) -> String { s.hasPrefix("With View only") ? "Triage shows AI apps this person's own folders only, never Library or anything hidden." : s.replacingOccurrences(of: " from the phone", with: " this way") }

    static func overview(_ v: D, _ i: D) -> D {
        var o: D = ["computer": i["name"] ?? "", "model": i["model"] ?? "", "chip": i["chip"] ?? "", "system": i["os"] ?? "",
                    "on_since": time(Date(timeIntervalSince1970: num(i["boot"]))), "now": time(Date()),
                    "processor_percent": one(v["cpu"]),
                    "memory": ["used": mem(v["memUsed"]), "total": mem(v["memTotal"]), "swap": mem(v["swap"])],
                    "disk": ["free": size(v["diskFree"]), "total": size(v["diskTotal"])],
                    "network": ["down": size(v["netIn"]) + "/s", "up": size(v["netOut"]) + "/s"],
                    "heat": ["normal", "warm", "hot", "very hot"][min(max(Int(num(v["thermal"])), 0), 3)],
                    "kept_awake": v["keepAwake"] ?? false,
                    "busiest": (v["top"] as? [D] ?? []).map { ["app": $0["name"] ?? "", "processor_percent": one($0["cpu"]), "memory": mem($0["memory"])] as D }]
        if let h = v["health"] { o["health_out_of_100"] = h; o["status"] = v["status"] }
        o["heart_rate_bpm"] = Int(num(v["bpm"]).rounded())
        o["strain"] = (v["factors"] as? [D] ?? []).filter { num($0["stress"]) >= 0.35 }.sorted { num($0["stress"]) > num($1["stress"]) }.map { f -> D in
            var x: D = ["what": f["label"] ?? "", "reading": f["reading"] ?? "", "strain_percent": Int((num(f["stress"]) * 100).rounded())]
            if let c = f["cause"] as? String, !c.isEmpty { x["mostly"] = c }
            return x
        }
        if let b = v["battery"] as? D { o["battery"] = ["percent": b["percent"] ?? 0, "charging": b["charging"] ?? false, "plugged_in": b["onAC"] ?? false] as D }
        return o
    }

    static func apps(_ l: [D], memory: Bool, _ most: Int) -> D {
        let k = memory ? "memory" : "cpu", s = l.sorted { num($0[k]) > num($1[k]) }
        return ["apps": s.prefix(most).map { ["app": $0["name"] ?? "", "processor_percent": one($0["cpu"]), "memory": mem($0["memory"]), "processes": $0["processes"] ?? 1, "part_of_system": $0["system"] ?? false] as D }, "running": l.count]
    }
    static func processes(_ d: D) -> D {
        ["app": d["name"] ?? "", "processes": (d["processes"] as? [D] ?? []).prefix(60).map { ["pid": $0["pid"] ?? 0, "name": $0["title"] ?? $0["name"] ?? "", "processor_percent": one($0["cpu"]), "memory": mem($0["memory"])] as D }]
    }
    /// The app with this name: exactly, or the only one it could mean.
    static func pick(_ name: String, _ apps: [D]) -> Result<D, RemoteError> {
        let w = name.trimmingCharacters(in: .whitespaces).lowercased()
        func n(_ d: D) -> String { (d["name"] as? String ?? "").lowercased() }
        if let x = apps.first(where: { n($0) == w }) { return .success(x) }
        let near = w.count < 3 ? [] : apps.filter { n($0).contains(w) }
        if near.count == 1 { return .success(near[0]) }
        return .failure(RemoteError(message: near.isEmpty ? "No app called \(ConnectorStore.plain(name, 80)) is running." : "Which one: \(near.prefix(8).compactMap { $0["name"] as? String }.joined(separator: ", "))?"))
    }

    static func history(_ l: [(Date, Double, Double, String?)], _ from: Date, _ to: Date) -> D {
        var o: D = ["from": time(from), "to": time(to), "readings": l.count]
        guard let peak = l.max(by: { $0.1 < $1.1 }), let full = l.max(by: { $0.2 < $1.2 }) else {
            o["note"] = "No readings then: the computer was off or asleep, or Triage wasn't open. Readings are kept for two weeks."
            return o
        }
        func row(_ x: (Date, Double, Double, String?)) -> D { ["time": time(x.0), "processor_percent": one(x.1), "memory_percent": one(x.2), "busiest": x.3 ?? ""] }
        o["busiest_moment"] = row(peak); o["fullest_memory"] = row(full)
        o["average_processor_percent"] = one(l.reduce(0) { $0 + $1.1 } / Double(l.count))
        var top: [String: Int] = [:]
        for x in l { if let t = x.3 { top[t, default: 0] += 1 } }
        o["most_often_busiest"] = top.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(6).map { ["app": $0.key, "percent_of_readings": Int((Double($0.value) / Double(l.count) * 100).rounded())] as D }
        // the busiest reading of each stretch, so a spike is never averaged away
        let step = max(1, Int((Double(l.count) / 48).rounded(.up)))
        o["timeline"] = stride(from: 0, to: l.count, by: step).compactMap { i in l[i..<min(i + step, l.count)].max { $0.1 < $1.1 }.map(row) }
        let gaps = zip(l, l.dropFirst()).filter { $1.0.timeIntervalSince($0.0) > 600 }.prefix(10).map { ["from": time($0.0), "to": time($1.0)] }
        if !gaps.isEmpty { o["no_readings"] = gaps }
        return o
    }

    static func network(_ d: D) -> D {
        let a = (d["apps"] as? [D] ?? []).filter { num($0["received"]) + num($0["sent"]) > 0 }.prefix(40)
        return ["apps": a.map { ["app": $0["name"] ?? "", "down": size($0["down"]) + "/s", "up": size($0["up"]) + "/s", "received": size($0["received"]), "sent": size($0["sent"])] as D }, "available": d["available"] ?? true]
    }
    static func servers(_ d: D) -> D {
        ["listening": (d["listeners"] as? [D] ?? []).prefix(100).map { ["port": $0["port"] ?? 0, "app": $0["app"] ?? "", "command": $0["command"] ?? "", "pid": $0["pid"] ?? 0, "reachable_from": $0["local"] as? Bool == true ? "this computer only" : "other computers too"] as D },
         "containers": (d["containers"] as? [D] ?? []).prefix(100).map { ["name": $0["name"] ?? "", "image": $0["image"] ?? "", "running": $0["running"] ?? false, "status": $0["status"] ?? "", "ports": $0["ports"] ?? ""] as D },
         "docker": d["docker"] ?? false]
    }
    static func storage(_ s: D, _ v: D) -> D {
        ["can_be_cleared": (s["targets"] as? [D] ?? []).filter { num($0["size"]) > 0 }.sorted { num($0["size"]) > num($1["size"]) }.map {
            ["id": $0["id"] ?? "", "what": $0["title"] ?? "", "about": $0["detail"] ?? "", "size": size($0["size"]), "safe": $0["safe"] ?? false, "how": $0["id"] as? String == "trash" ? "only the person can empty it" : "clear_space"] as D },
         "volumes": (v["volumes"] as? [D] ?? []).map { ["name": $0["name"] ?? "", "free": size($0["free"]), "total": size($0["total"])] as D },
         "drives": (v["drives"] as? [D] ?? []).map { ["name": $0["name"] ?? "", "size": size($0["size"]), "health": $0["summary"] ?? "", "notes": $0["notes"] ?? []] as D }]
    }
    static func startup(_ d: D) -> D {
        var o: D = ["items": (d["items"] as? [D] ?? []).prefix(150).map { ["name": $0["label"] ?? $0["name"] ?? "", "program": $0["program"] ?? "", "by": $0["vendor"] ?? "", "on": $0["enabled"] ?? true, "running": $0["running"] ?? false] as D }, "login_items": d["login"] ?? []]
        if d["loginKnown"] as? Bool == false { o["note"] = "Login items aren't known yet: they show once the person has opened Startup Items in Triage." }
        return o
    }
    static func report(_ d: D) -> D {
        ["summary": d["headline"] ?? "", "sections": (d["sections"] as? [D] ?? []).map { s -> D in
            ["title": s["title"] ?? "", "note": s["note"] ?? "", "rows": (s["rows"] as? [D] ?? []).prefix(60).map { ["what": $0["title"] ?? "", "about": $0["sub"] ?? "", "value": $0["value"] ?? ""] as D }]
        }]
    }
    static func file(_ d: D) -> D {
        var o: D = ["name": d["name"] ?? "", "path": d["path"] ?? ""]
        if d["dir"] as? Bool == true { o["folder"] = true } else if d["size"] != nil { o["size"] = size(d["size"]) }
        if d["modified"] != nil { o["changed"] = time(Date(timeIntervalSince1970: num(d["modified"]))) }
        return o
    }
}
