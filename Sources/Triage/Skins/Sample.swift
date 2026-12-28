import AppKit

/// The one sample story in every picture of the app (`--shots`): Friday, December 25, 9:41 AM, a calm MacBook Pro, and an
/// AI helper with a question. Nothing of the machine that takes the pictures is in them.
enum Sample {
    static let now: Date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 9, minute: 41)) ?? Date()
    private static let gb = 1_073_741_824.0
    private static func at(_ month: Int, _ day: Int, _ h: Int = 14, _ m: Int = 20) -> Date { Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m)) ?? now }

    static func snapshot(_ i: Int) -> SystemSnapshot {
        var s = SystemSnapshot()
        let settled = i >= SystemMonitor.historyLength - 1, w = sin(Double(i) / 6)
        s.cpu = settled ? 18 : 18 + 4 * w + 2 * sin(Double(i) * 1.7)
        s.memTotal = 36 << 30; s.memUsed = UInt64((settled ? 23 : 23 + 0.6 * w) * gb)
        s.memApp = UInt64(15.4 * gb); s.memWired = UInt64(4.1 * gb); s.memCompressed = UInt64(3.5 * gb)
        s.netIn = 1_400_000 + 500_000 * w; s.netOut = 190_000 + 60_000 * w
        s.diskTotal = 994_000_000_000; s.diskFree = 268_000_000_000
        s.battery = BatteryInfo(percent: 82, charging: false, onAC: false, minutesLeft: nil, cycles: 143, health: 94)
        return s
    }
    /// The heart rate that goes with it: 74 to 81, and 78 when the picture is taken.
    static func bpm(_ i: Int) -> Double { i >= SystemMonitor.historyLength - 1 ? 78 : 77.5 + 2.4 * sin(Double(i) / 7) + 1.1 * sin(Double(i) / 2.3) }

    static func apps(_ i: Int) -> [AppUsage] {
        let list: [(String, String, String?, Double, Double)] = [
            ("xcode", "Xcode", "/Applications/Xcode.app", 9, 4.2), ("safari", "Safari", "/Applications/Safari.app", 4, 1.9),
            ("photos", "Photos", "/System/Applications/Photos.app", 2, 1.1), ("slack", "Slack", nil, 1, 890 / 1024), ("spotify", "Spotify", nil, 1, 412 / 1024),
            ("mail", "Mail", "/System/Applications/Mail.app", 0, 380 / 1024), ("messages", "Messages", "/System/Applications/Messages.app", 0, 240 / 1024),
            ("calendar", "Calendar", "/System/Applications/Calendar.app", 0, 160 / 1024), ("notes", "Notes", "/System/Applications/Notes.app", 0, 120 / 1024),
            ("preview", "Preview", "/System/Applications/Preview.app", 0, 88 / 1024),
        ]
        return list.enumerated().map { k, x in
            let settled = i >= SystemMonitor.historyLength - 1
            let cpu = settled ? x.3 : max(0, x.3 * (1 + 0.3 * sin(Double(i + k * 3) / 2.1)))
            return AppUsage(id: x.0, name: x.1, bundlePath: x.2.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }, cpu: cpu, memory: UInt64(x.4 * gb),
                            processes: [ProcUsage(pid: pid_t(4000 + k), name: x.1, cpu: cpu, memory: UInt64(x.4 * gb))])
        }
    }

    // MARK: Files

    /// Name, bytes, when it was changed. The big ones are sparse: the size shows and the disk isn't used.
    static let downloads: [(String, Int, Date)] = [
        ("Movie night edit.mov", 2_100_000_000, at(8, 2)), ("Screen recording.mov", 1_320_000_000, at(12, 24, 16, 5)), ("Map data 2025.zip", 1_100_000_000, at(7, 14)),
        ("Client photos.zip", 980_000_000, at(8, 14)), ("Printer setup.dmg", 639_600_000, at(7, 8)), ("Podcast ep 12.wav", 432_000_000, at(12, 24, 11, 30)),
        ("Conference talk.mp4", 388_000_000, at(5, 20)), ("Slides draft.key", 50_300_000, at(12, 23)), ("Lease signed.pdf", 1_500_000, at(12, 25, 9, 12)),
        ("Logo final.png", 820_000, at(12, 25, 8, 50)), ("Budget 2027.xlsx", 96_000, at(12, 24, 15, 10)),
    ]
    static let folders: [(String, Date)] = [("Taxes 2025", at(12, 2)), ("Invoices 2026", at(12, 19))]

    static var recent: [FileItem] {
        ["Lease signed.pdf", "Logo final.png", "Budget 2027.xlsx", "Podcast ep 12.wav"].compactMap { n in
            downloads.first { $0.0 == n }.map { d in
                FileItem(url: Places.downloads.appendingPathComponent(d.0), name: d.0, isDir: false, size: Int64(d.1), modified: d.2, added: d.2)
            }
        }
    }

    static var targets: [CleanTarget] {
        func part(_ n: String, _ g: Double) -> CleanPart { CleanPart(url: Places.home.appendingPathComponent("Library/\(n)"), size: Int64(g * 1e9)) }
        func t(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ safe: Bool, _ g: Double, _ count: Int, _ parts: [CleanPart], trash: Bool = false) -> CleanTarget {
            CleanTarget(id: id, title: title, detail: detail, symbol: symbol, safe: safe, source: trash ? .trash : .files(parts.map(\.url)), size: Int64(g * 1e9), count: count, parts: parts)
        }
        return [
            t("backups", "Old iPhone backups", "Backups from phones you may not have anymore", "iphone", false, 11.8, 2, [part("Alex's old iPhone, March 2023", 7.1), part("iPhone, June 2024", 4.7)]),
            t("olddl", "Old downloads", "31 files in Downloads you haven't opened in 90 days", "calendar.badge.clock", true, 6.4, 31, [part("Map data 2025.zip", 3.4), part("Movie night edit.mov", 3)]),
            t("caches", "App caches", "Copies apps keep to open faster. They make new ones when they need them", "square.grid.2x2", true, 3.1, 48, [part("Xcode", 1.9), part("Safari", 1.2)]),
            t("trash", "Trash", "Things you already threw away", "trash", false, 2.2, 31, [part("Old invoice.zip", 2.2)], trash: true),
        ]
    }

    // MARK: The day

    static var day: HomeModel.Day {
        let from = now.addingTimeInterval(-86_400)
        var d = HomeModel.Day(from: from, to: now)
        func h(_ hours: Double) -> Date { from.addingTimeInterval(hours * 3600) }
        d.used = [(h(0), h(0.9)), (h(1.5), h(2.7)), (h(4.9), h(6.8)), (h(7.6), h(8.1)), (h(10.2), h(11.3)), (h(23.1), h(24))]
        let peakAt = 6.4834      // 4:10 PM
        for i in 0...288 {
            let x = Double(i) / 12
            var b = 69.0 - (x > 12 && x < 23 ? 3 : 0) + 0.7 * sin(Double(i) * 1.9) + 0.5 * sin(Double(i) * 0.7)
            for u in d.used {
                let a = u.from.timeIntervalSince(from) / 3600, z = u.to.timeIntervalSince(from) / 3600
                b += 12 / (1 + exp(-(x - a - 0.1) * 12)) / (1 + exp((x - z + 0.1) * 12)) * (1 - 0.35 * sin((x - a) / max(z - a, 0.1) * .pi))
            }
            b += 33 * exp(-0.5 * pow((x - peakAt) / 0.17, 2))
            d.beats.append((h(x), i == 288 ? 78 : b))
        }
        d.average = 72; d.peak = 112; d.peakAt = h(peakAt)
        d.total = 6.5 * 3600
        d.top = [("com.apple.dt.Xcode", "Xcode", 190.0), ("com.apple.Safari", "Safari", 108), ("com.tinyspeck.slackmacgap", "Slack", 66), ("com.apple.Photos", "Photos", 26)]
            .map { AppTime.AppSpan(id: $0.0, name: $0.1, secs: $0.2 * 60) }
        return d
    }

    static let ask = Ask(from: "Claude Code", kind: "permission", title: "Claude Code wants to run", text: "git push origin main\nnpm run deploy", folder: "~/Projects/website",
                         cut: false, blocks: false, about: "Put the new website online")
    static let connectorAsk = Ask(from: "Claude", kind: "permission", title: "Claude wants to clear space", text: "Move to the Trash:\nDeveloper caches, 6.2 GB: npm, pip, and Homebrew downloads. They download again when a project needs them.\nOld downloads, 4.1 GB: Things in Downloads you haven't opened in 90 days.", folder: "", session: Connector.session, cut: false, blocks: false)
    static let connectorQuestion = Ask(from: "Claude Code", kind: "choice", title: "Claude Code has a question", text: "When should the new prices go live?", folder: "", session: Connector.session, choices: [AskChoice(question: "When should the new prices go live?", many: false, options: ["Today", "Friday", "After the weekend"])], cut: false, blocks: false)
    static var needs: [Need] {
        [Need(id: ask.id, title: ask.plain, text: "It sends work online, and it's waiting for your answer.", icon: "ai", symbol: "text.bubble", button: "Review", what: .ask(ask))]
    }
}
