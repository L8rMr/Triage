import Foundation

/// `--wires-check`: Live Connections: whose network, the words, what's new, and real connections. Exit code = failures.
/// The PC's smoke test has the same cases (WireTests.cs).
enum WiresCheck {
    static func run() -> Int32 {
        var bad: Int32 = 0; func ok(_ v: Bool, _ what: String) { if v { print("ok    " + what) } else { bad += 1; print("BAD   " + what) } }
        ok(Nets.count == 160, "every network in the list was read: \(Nets.count)")
        for (ip, who) in [("17.57.144.10", "Apple"), ("142.250.80.46", "Google"), ("20.189.173.1", "Microsoft"), ("52.20.1.1", "Amazon"), ("52.97.1.1", "Microsoft"), ("104.16.24.34", "Cloudflare"), ("104.64.1.1", "Akamai"), ("140.82.112.22", "GitHub"), ("160.79.104.10", "Anthropic"), ("2606:4700::1111", "Cloudflare"), ("::ffff:17.1.1.1", "Apple"), ("203.0.113.9", ""), ("nonsense", "")] { ok(Nets.who(ip) == who, "\(ip) is \(who.isEmpty ? "nobody Triage knows" : who)") }
        for ip in ["192.168.1.20", "10.1.2.3", "172.31.0.1", "100.101.1.1", "fe80::1%en0", "fd7a:115c:a1e0::1"] { ok(Nets.near(ip), ip + " is your own network") }; ok(!Nets.near("172.32.0.1") && !Nets.near("11.0.0.1") && !Nets.near("2606:4700::1"), "and these aren't")
        func w(_ app: String, _ to: String, _ port: Int = 443, _ path: String = "", into: Bool = false) -> Wire { Wire(pid: 5, app: app, path: path, to: to, port: port, state: "connected", into: into) }
        let names = ["140.82.112.22": "api.github.com", "203.0.113.9": "www.shop.co.uk", "192.168.1.20": "nas"]
        ok(WireSay.headline([]) == "Nothing is connected right now." && WireSay.headline(WireSay.apps([w("A", "1.1.1.1")])) == "1 app is connected to 1 place." && WireSay.headline(WireSay.apps([w("A", "1.1.1.1"), w("A", "1.1.1.1", 80), w("B", "8.8.8.8")])) == "2 apps are connected to 2 places.", "how much")
        ok(WireSay.about(w("A", "140.82.112.22"), names) == "140.82.112.22, GitHub's network, port 443 (secure web)" && WireSay.about(w("A", "17.1.1.1", 993), [:]) == "Apple's network, port 993 (mail)" && WireSay.about(w("A", "203.0.113.9", 9999), [:]) == "Port 9999", "about one")
        func notes(_ x: Wire, _ by: String = "signed") -> [String] { WireSay.notes(WireSay.apps([x]) { _ in Maker(kind: by, who: "Someone") }) }
        ok(notes(w("A", "17.1.1.1", 443, "/Applications/A.app")).isEmpty && notes(w("A", "203.0.113.9", 443, "/opt/homebrew/bin/node"), "local").isEmpty, "nothing to say about ordinary ones"); ok(notes(w("A", "203.0.113.9", 22, into: true)).first?.contains("outside your network, connected to A") == true, "somebody outside came in"); ok(notes(w("A", "192.168.1.9", 445, into: true)).isEmpty, "somebody at home didn't")
        ok(notes(w("A", "203.0.113.9", 443, "/a/a"), "unsigned").first?.hasPrefix("Nobody signed A") == true && notes(w("A", "192.168.1.9", 443, "/a/a"), "unsigned").isEmpty && notes(w("A", "203.0.113.9", 443, "/a/a"), "broken").first?.contains("changed after") == true, "nobody signed it")
        ok(notes(w("A", "203.0.113.9", 443, "/private/tmp/a")).first?.contains("don't usually live") == true, "from a temporary folder"); ok(notes(w("A", "203.0.113.9", 23)).first?.contains("no encryption") == true && notes(w("A", "203.0.113.9", 80)).first?.contains("port 80") == true && notes(w("A", "192.168.1.1", 80)).isEmpty, "without encryption")
        let p = WireSay.places(WireSay.apps([w("A", "140.82.112.22"), w("B", "140.82.112.22"), w("A", "203.0.113.9"), w("A", "17.1.1.1"), w("A", "192.168.1.20")]), names); ok(p[0].place == "github.com" && p[0].apps == ["A", "B"] && Set(p.map(\.place)) == ["github.com", "shop.co.uk", "Apple's network", "nas"], "by place: \(p.map(\.place))")
        var watch = WireWatch(); let one = w("A", "1.1.1.1"), two = w("A", "8.8.8.8"); watch.take([one], 100); ok(watch.new.isEmpty && watch.began(one) == 0, "what was there already isn't new"); watch.take([one, two], 110); ok(watch.new == [Arrival(at: 110, app: "A", to: "8.8.8.8", port: 443, into: false)] && watch.began(two) == 110, "a new one is")
        watch.take([one], 120); watch.take([one, two], 130); ok(watch.new.count == 1 && watch.began(two) == 130, "one that comes back isn't new again"); ok(WireSay.text(WireSay.apps([one]), [:]) == "A (5)\tto 1.1.1.1\t1.1.1.1:443\tconnected", "as text")
        // what nettop prints
        let out = ",state,bytes_in,bytes_out,\nlaunchd.1,,0,0,\ntcp4 *:22<->*:*,Listen,,,\nGoogle Chrome H.700,,9,9,\ntcp4 192.168.1.5:5000<->17.1.1.1:443,Established,10,20,\nudp4 192.168.1.5:5001<->142.250.80.46:443,,1,2,\nudp4 *:5353<->*:*,,1,2,\nsshd.88,,0,0,\ntcp4 192.168.1.5:22<->192.168.1.9:50000,Established,1,1,\ntcp6 fe80::1%en0.6000<->2606:4700::1111.443,SynSent,0,0,\ntcp4 127.0.0.1:5<->127.0.0.1:6,Established,1,1,\ntcp6 ::1.5<->::1.6,Established,1,1,\ntcp4 192.168.1.5:9<->17.1.1.1:443,TimeWait,1,1,\n"
        let got = WireReader.parse(out) { pid, short in (short, "") }; ok(got.count == 4, "four of these are connections: \(got.map(\.to))"); ok(got.first == Wire(pid: 700, app: "Google Chrome H", path: "", to: "17.1.1.1", port: 443, state: "connected", down: 10, up: 20), "one, all of it"); ok(got.contains { $0.udp && $0.to == "142.250.80.46" && $0.state == "connected" }, "UDP too")
        ok(got.contains { $0.into && $0.port == 22 && $0.to == "192.168.1.9" }, "somebody who came in"); ok(got.contains { $0.to == "2606:4700::1111" && $0.port == 443 && $0.state == "connecting" }, "a long address"); ok(WireReader.parse("", { _, s in (s, "") }).isEmpty && WireReader.parse("nettop: no", { _, s in (s, "") }).isEmpty, "nothing, or an error")

        // a real one
        let c = Process(); c.executableURL = URL(fileURLWithPath: "/usr/bin/nc"); c.arguments = ["140.82.112.3", "443"]; let hold = Pipe(); c.standardInput = hold; c.standardOutput = FileHandle.nullDevice; c.standardError = FileHandle.nullDevice; try? c.run(); defer { c.terminate() }; Thread.sleep(forTimeInterval: 2)
        let began = Date(), real = WireReader.read(); print("      \(real.count) in \(Int(Date().timeIntervalSince(began) * 1000)) ms: " + real.prefix(6).map { "\($0.app) \($0.to):\($0.port) \($0.state)" }.joined(separator: " | "))
        ok(real.contains { $0.pid == c.processIdentifier && $0.to == "140.82.112.3" && $0.port == 443 && !$0.into && $0.app == "nc" && $0.path == "/usr/bin/nc" }, "one to GitHub"); ok(real.allSatisfy { !Nets.loop($0.to) }, "nothing that stays inside this Mac")
        WireReader.ask(["8.8.8.8", "203.0.113.77"]); print("      8.8.8.8 is \(WireReader.known()["8.8.8.8"] ?? "?")"); ok(WireReader.known()["203.0.113.77"] == nil, "no name for one that has none")
        print(bad == 0 ? "all good" : "\(bad) bad"); return bad
    }
}
