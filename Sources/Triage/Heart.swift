import SwiftUI
import AppKit

/// Turns every vital sign into one stress level, then a heart rate and a health score.
struct HeartReading {
    struct Factor: Identifiable {
        let id: String
        let channel: String      // bedside-monitor label: HR, BP, TEMP, SpO₂, PWR
        let label: String
        let stress: Double       // 0 = relaxed, 1 = maxed out
        let reading: String
        let cause: String?
        let color: Color
    }

    let factors: [Factor]
    let stress: Double

    /// Pictures only: the sample story's own numbers.
    var told: (bpm: Double, health: Int)?

    var bpm: Double { told?.bpm ?? 54 + 126 * stress }
    var health: Int { told?.health ?? Int(((1 - stress) * 100).rounded()) }

    /// Calm, Busy, or Working hard: one rule for every page, phone, and theme (Beats).
    var status: String { Beats.word(bpm) }
    var color: Color { Beats.color(bpm) }

    /// The vital doing the most damage, if any of them is actually elevated.
    var driver: Factor? {
        guard let top = factors.max(by: { $0.stress < $1.stress }), top.stress > 0.3 else { return nil }
        return top
    }

    var diagnosis: String {
        guard let d = driver else { return "Nothing is working hard." }
        switch d.id {
        case "cpu": return "\(d.cause ?? "Something") is working the processor hard."
        case "mem": return "Memory is tight" + (d.cause.map { ", and \($0) is using the most." } ?? ".")
        case "thermal": return "Your Mac is running \(d.reading.lowercased()). It may slow itself down to cool off."
        case "disk": return "The disk is nearly full, which slows macOS and blocks updates."
        case "battery": return "The battery is low. Plug in soon."
        default: return d.label
        }
    }
}

enum Cardiologist {
    private static func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }

    static func read(_ s: SystemSnapshot, apps: [AppUsage]) -> HeartReading {
        let topCPU = apps.filter { $0.canQuit }.max { $0.cpu < $1.cpu }
        let topMem = apps.filter { $0.canQuit }.max { $0.memory < $1.memory }

        // CPU: straight load.
        let cpu = clamp(s.cpu / 100)

        // Memory: macOS's own pressure level wins; otherwise fullness past 60% plus swap.
        let pressure: Double = s.pressureLevel >= 4 ? 1 : (s.pressureLevel >= 2 ? 0.7 : 0)
        let fullness = clamp((s.memFraction - 0.6) / 0.4) * 0.6
        let swap = clamp(Double(s.swapUsed) / 8_589_934_592) * 0.5
        let mem = max(pressure, min(fullness + swap, 1))
        let pressureWord = s.pressureLevel >= 4 ? "critical" : (s.pressureLevel >= 2 ? "warning" : "normal")

        // Heat: macOS thermal state.
        let thermal: Double
        let thermalWord: String
        switch s.thermal {
        case .nominal: thermal = 0; thermalWord = "Cool"
        case .fair: thermal = 0.4; thermalWord = "Warm"
        case .serious: thermal = 0.8; thermalWord = "Hot"
        case .critical: thermal = 1; thermalWord = "Very hot"
        @unknown default: thermal = 0; thermalWord = "Unknown"
        }

        // Disk: nothing until 80% full, maxed at 97%.
        let disk = clamp((s.diskUsedFraction - 0.80) / 0.17)
        let freePct = (1 - s.diskUsedFraction) * 100

        // Battery: low charge off the charger, or a worn-out cell.
        var batt = 0.0
        var battReading = "On power"
        if let b = s.battery {
            if !b.onAC && b.percent < 25 { batt = clamp((25 - b.percent) / 20) }
            if let h = b.health, h < 80 { batt = max(batt, clamp((80 - h) / 30) * 0.6) }
            battReading = "\(Int(b.percent))%, \(b.charging ? "charging" : b.onAC ? "plugged in" : "not plugged in")"
        }

        let factors = [
            HeartReading.Factor(id: "cpu", channel: "HR", label: "Processor", stress: cpu,
                                reading: Fmt.pct(s.cpu), cause: topCPU?.name, color: Theme.good),
            HeartReading.Factor(id: "mem", channel: "BP", label: "Memory", stress: mem,
                                reading: "\(Fmt.gb(s.memUsed)) used of \(Fmt.gb(s.memTotal))",
                                cause: topMem?.name, color: Theme.warn),
            HeartReading.Factor(id: "thermal", channel: "TEMP", label: "Heat", stress: thermal,
                                reading: thermalWord, cause: nil, color: Theme.heat),
            HeartReading.Factor(id: "disk", channel: "SpO₂", label: "Disk space", stress: disk,
                                reading: "\(Fmt.gb(s.diskFree)) free of \(Fmt.gb(s.diskTotal))", cause: nil, color: Theme.cpu),
            HeartReading.Factor(id: "battery", channel: "PWR", label: "Battery", stress: batt,
                                reading: battReading, cause: nil, color: Theme.mem),
        ]

        // The worst vital sets most of the pace; the rest nudge it.
        let peak = factors.map(\.stress).max() ?? 0
        let weighted = cpu * 0.35 + mem * 0.25 + thermal * 0.2 + disk * 0.1 + batt * 0.1
        return HeartReading(factors: factors, stress: clamp(peak * 0.65 + weighted * 0.35))
    }
}

struct HeartView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @Environment(\.narrow) private var narrow
    @State private var detail: VitalID?

    var body: some View {
        let m = Skins.current.metrics
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Skins.current.hero(HeroParts(kicker: "Heart", title: sentence, place: .heart, height: 162, between: nil))
                VStack(alignment: .leading, spacing: m.gap) {
                    Text("One square is a fifth of a second. Read every \(rate) seconds from the processor, memory, heat, disk, and battery.")
                        .font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    lately
                    VStack(alignment: .leading, spacing: 0) {
                        Heading("What's driving it").padding(.bottom, 6)
                        ReadingList(readings: Readings.heart(monitor, home, heat.celsius)) { detail = Readings.detail($0.id) }
                    }
                    if let h = monitor.heart { SuggestionsCard(reading: h) }
                    HStack(spacing: 8) {
                        if let e = Skins.current.extra(.heart) { e }
                        Spacer()
                        Button("Health History") { model.route = .tool(.history) }
                        Button("Temperatures and Fans") { model.route = .tool(.sensors) }
                    }
                }
                .padding(.horizontal, m.pad).padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
    }

    private var rate: String { (UserDefaults.standard.object(forKey: "heart.rate") as? Double ?? 1.5).formatted() }
    private var sentence: String {
        guard let h = monitor.heart, let d = h.driver, h.bpm >= 100 || d.stress >= 0.65 else { return "Nothing is working hard." }
        return h.diagnosis
    }

    /// The last minute and a half, the score, and how long it's been on.
    private var lately: some View {
        let past = monitor.bpmHistory, lo = Int((past.min() ?? 0).rounded()), hi = Int((past.max() ?? 0).rounded()), mid = ((past.min() ?? 60) + (past.max() ?? 80)) / 2
        return HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("Last 90 seconds").font(.ui(size: 14, weight: .semibold)); Spacer(); Text("\(lo) to \(hi) bpm").font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2) }
                Trend(values: past, range: min((past.min() ?? 60) - 1, mid - 5)...max((past.max() ?? 80) + 1, mid + 5), color: Beats.color(monitor.bpm), width: 2, tip: false).frame(height: 32)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 14) {
                Text("Health \(monitor.heart?.health ?? 100) of 100").font(.ui(size: 14, weight: .semibold))
                Meter(value: Double(monitor.heart?.health ?? 100) / 100)
            }
            .frame(width: narrow ? 150 : 190)
            .help("100 is a Mac with nothing straining it.")
            VStack(alignment: .leading, spacing: 2) {
                Text("On for \(Clock.upFor)").font(.ui(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text("Since \(Clock.upSince.formatted(.dateTime.weekday(.wide))), \(Clock.upSince.formatted(date: .omitted, time: .shortened))").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            }
            .frame(width: narrow ? 170 : 206, alignment: .leading)
        }
    }
}

/// Lines of readings, one under the other. The whole line is the button.
struct ReadingList: View {
    let readings: [Reading]
    let open: (Reading) -> Void
    var body: some View {
        VStack(spacing: 0) {
            ForEach(readings) { r in
                Button { open(r) } label: { Skins.current.reading(r).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { open(r) }
                    .help(r.mark == nil ? r.who : r.who + (r.who.isEmpty ? "" : ". ") + "The small mark is where Triage will speak up. Change it in Settings, Alerts.")
            }
        }
        .glass(12, .table, inset: 0)
    }
}
