import SwiftUI
import Darwin

/// How quick the router and the internet answer, refreshed every few seconds while anyone is looking.
final class NetProbe: ObservableObject {
    static let shared = NetProbe()
    @Published private(set) var routerMs: Double?
    @Published private(set) var netMs: Double?
    @Published private(set) var gateway: String?
    @Published private(set) var iface: String?
    @Published private(set) var dns: [String] = []
    @Published private(set) var measured = false
    private var timer: Timer?
    private var busy = false

    var summary: String {
        Shots.active ? "Router 3 ms, internet 14 ms" : measured ? "Router \(Self.ms(routerMs)), internet \(Self.ms(netMs))" : "Measuring how fast it answers"
    }

    static func ms(_ v: Double?) -> String { v.map { "\(Int($0.rounded())) ms" } ?? "no answer" }

    func start() {
        guard timer == nil else { return }
        probe()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.probe() }
    }

    private func probe() {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .utility).async {
            let route = Shell.run("/sbin/route", ["-n", "get", "default"], timeout: 3)
            func field(_ k: String) -> String? {
                route.split(separator: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix(k + ":") }
                    .map { $0.split(separator: ":", maxSplits: 1)[1].trimmingCharacters(in: .whitespaces) }
            }
            let gw = field("gateway"), ifc = field("interface")
            let r = gw.flatMap { Self.ping($0) }
            let n = Self.ping("1.1.1.1")
            let resolv = (try? String(contentsOfFile: "/etc/resolv.conf", encoding: .utf8)) ?? ""
            let dns = resolv.split(separator: "\n").filter { $0.hasPrefix("nameserver") }
                .compactMap { $0.split(separator: " ").last.map(String.init) }
            DispatchQueue.main.async {
                self.gateway = gw; self.iface = ifc; self.routerMs = r; self.netMs = n; self.dns = dns
                self.measured = true; self.busy = false
            }
        }
    }

    /// One ping, its round trip in ms ("time=3.21 ms"), or nil when nothing answers in 1.5 s.
    private static func ping(_ host: String) -> Double? {
        let out = Shell.run("/sbin/ping", ["-c", "1", "-t", "2", "-W", "1500", host], timeout: 3)
        guard let r = out.range(of: "time=") else { return nil }
        return Double(out[r.upperBound...].prefix { $0.isNumber || $0 == "." })
    }

    var verdict: String {
        if netMs == nil && routerMs != nil { return "Your router answers but the internet doesn't. The problem is past your router: your provider, or the modem." }
        if routerMs == nil && netMs == nil { return measured ? "Nothing answers right now, not even your router. Check Wi-Fi or the cable." : "Measuring…" }
        if let r = routerMs, r > 30 { return "Your router is slow to answer. On Wi-Fi that usually means a weak signal or a crowded channel." }
        if let n = netMs, n > 120 { return "The internet is slow to answer right now. Something may be using all the bandwidth, or your provider is busy." }
        return "The connection looks healthy."
    }
}

/// More about the network than two numbers: the connection itself, response times, the busiest moment lately,
/// and a plain verdict.
struct NetworkDetailSheet: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var probe = NetProbe.shared
    @ObservedObject private var wifi = WiFiModel.shared
    @Environment(\.dismiss) private var dismiss

    private func peak(_ h: [Double]) -> Double { h.max() ?? 0 }
    private func avg(_ h: [Double]) -> Double { h.isEmpty ? 0 : h.reduce(0, +) / Double(h.count) }
    private func signal(_ dbm: Int) -> String { dbm >= -55 ? "excellent" : dbm >= -67 ? "good" : dbm >= -75 ? "fair" : "weak" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Network").font(.ui(size: 22, weight: .bold, design: .rounded))
            Text(probe.verdict).font(.ui(size: 13)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                        tile("DOWNLOAD", Fmt.rate(monitor.snap.netIn), "peak \(Fmt.rate(peak(monitor.netInHistory))) · avg \(Fmt.rate(avg(monitor.netInHistory)))")
                        tile("UPLOAD", Fmt.rate(monitor.snap.netOut), "peak \(Fmt.rate(peak(monitor.netOutHistory))) · avg \(Fmt.rate(avg(monitor.netOutHistory)))")
                        tile("ROUTER", NetProbe.ms(probe.routerMs), "time to answer")
                        tile("INTERNET", NetProbe.ms(probe.netMs), "time to answer (1.1.1.1)")
                    }
                    caps("DOWNLOAD, LAST 90 S"); Sparkline(values: monitor.netInHistory, color: Theme.net).frame(height: 50)
                    caps("UPLOAD, LAST 90 S"); Sparkline(values: monitor.netOutHistory, color: Theme.accent).frame(height: 50)
                    VStack(alignment: .leading, spacing: 8) {
                        caps("CONNECTION")
                        if let s = wifi.ssid { row("Wi-Fi", s) }
                        if wifi.ssid != nil, wifi.rssi != 0 { row("Signal", "\(wifi.rssi) dBm, \(signal(wifi.rssi))") }
                        if wifi.ssid != nil, wifi.txRate > 0 { row("Link speed", "\(Int(wifi.txRate)) Mbps") }
                        if let i = probe.iface { row("Interface", i) }
                        if let ip = probe.iface.flatMap({ WiFiModel.address(for: $0) }) { row("This Mac", ip) }
                        if let g = probe.gateway { row("Router", g) }
                        if !probe.dns.isEmpty { row("DNS", probe.dns.prefix(3).joined(separator: ", ")) }
                        if probe.gateway == nil && probe.measured { row("Connection", "No route to the internet") }
                    }
                    .padding(14).glass()
                }
            }
            HStack {
                Button("Network settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")!) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 580, height: 640)
        .background(Theme.bg)
        .onAppear { probe.start(); wifi.refresh() }
    }

    private func caps(_ t: String) -> some View {
        Text(t).font(.ui(size: 10, weight: .semibold)).kerning(0.8).foregroundStyle(Theme.ink2)
    }

    private func tile(_ t: String, _ v: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            caps(t)
            Text(v).font(.ui(size: 18, weight: .semibold, design: .rounded))
            Text(note).font(.ui(size: 10)).foregroundStyle(Theme.ink2).lineLimit(2)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).glass()
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            Spacer()
            Text(v).font(.ui(size: 12, weight: .semibold, design: .monospaced)).textSelection(.enabled)
        }
    }
}
