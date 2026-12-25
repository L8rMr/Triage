import SwiftUI

struct MacInfo: Decodable {
    var name: String
    var model: String?
    var chip: String?
    var os: String?
    var boot: Double?
    var setup: Double?
    var memTotal: Double?
    var home: String?
    var user: String?
}

struct Factor: Decodable, Identifiable {
    var id: String
    var channel: String
    var label: String
    var stress: Double
    var reading: String
    var cause: String?
}

struct Battery: Decodable {
    var percent: Double
    var charging: Bool
    var onAC: Bool
    var minutesLeft: Int?
    var cycles: Int?
    var health: Double?
}

struct AppInfo: Decodable, Identifiable, Hashable {
    var id: String
    var name: String
    var cpu: Double
    var memory: Double
    var processes: Int?
    var system: Bool?
    var bundle: String?
}

struct Vitals: Decodable {
    var t: Double
    var bpm: Double
    var bpmHistory: [Double]?
    var cpu: Double
    var cpuHistory: [Double]?
    var memUsed: Double
    var memTotal: Double
    var swap: Double?
    var pressure: Int?
    var netIn: Double?
    var netOut: Double?
    var diskFree: Double
    var diskTotal: Double
    var thermal: Int?
    var uptime: Double?
    var keepAwake: Bool?
    var top: [AppInfo]?
    var health: Int?
    var status: String?
    var factors: [Factor]?
    var battery: Battery?

    var memFraction: Double { memTotal > 0 ? memUsed / memTotal : 0 }
    var diskFreeFraction: Double { diskTotal > 0 ? diskFree / diskTotal : 0 }
}

struct FileEntry: Decodable, Identifiable, Hashable {
    var name: String
    var path: String
    var dir: Bool?
    var size: Double?
    var modified: Double?
    var used: Double?
    var type: String?
    var trashable: Bool?
    var id: String { path }
    var isDir: Bool { dir ?? (type == "public.folder") }
    /// The name as Windows' own File Explorer shows it: shortcuts (.lnk) and web links (.url) without the ending.
    var shown: String {
        let ext = (name as NSString).pathExtension.lowercased()
        return !isDir && (ext == "lnk" || ext == "url") ? (name as NSString).deletingPathExtension : name
    }

    var symbol: String {
        if isDir { return "folder.fill" }
        let t = type ?? ""
        let ext = (name as NSString).pathExtension.lowercased()
        if t.contains("image") || ["png", "jpg", "jpeg", "heic", "gif", "webp"].contains(ext) { return "photo" }
        if t.contains("movie") || t.contains("video") || ["mov", "mp4", "mkv", "avi"].contains(ext) { return "film" }
        if t.contains("audio") || ["mp3", "m4a", "wav", "flac"].contains(ext) { return "waveform" }
        if t.contains("pdf") || ext == "pdf" { return "doc.richtext" }
        if ext == "lnk" { return "arrow.up.forward.app" }       // a Windows shortcut, usually to a program
        if ext == "url" { return "link" }                        // a Windows web link
        if t.contains("application") || ["app", "exe", "msi"].contains(ext) { return "app.dashed" }
        if ["zip", "dmg", "pkg", "gz", "tar"].contains(ext) { return "shippingbox" }
        if ["swift", "js", "ts", "py", "json", "sh"].contains(ext) { return "chevron.left.forwardslash.chevron.right" }
        return "doc"
    }
}

// MARK: - Look (follows the active theme)

extension Color {
    static var phosphor: Color { ThemeModel.current.accent }
    /// The second voice: captions and values. Dark enough to read on the page and on a card, and never a button's tint.
    static var quiet: Color { ThemeModel.current.id == "vitalos" ? Palette.duo(0x54635D, 0x9FB0A9) : Color(uiColor: .secondaryLabel) }
    static var folder: Color { ThemeModel.current.folder ?? ThemeModel.current.accent }
    static var healthy: Color { ThemeModel.current.good }
    static var amber: Color { ThemeModel.current.heat }
    static var coral: Color { ThemeModel.current.warn }
    static var glass900: Color { ThemeModel.current.bg }
    static var glass700: Color { ThemeModel.current.card }
    static var stroke: Color { ThemeModel.current.stroke }

    /// Same three states as the Mac: normal, elevated, critical.
    static func vital(_ stress: Double) -> Color {
        stress < 0.45 ? .healthy : stress < 0.75 ? .amber : .coral
    }
    static func pulse(_ bpm: Double) -> Color {
        bpm < 100 ? .healthy : bpm < 140 ? .amber : .coral
    }
}

enum Fmt {
    static func bytes(_ v: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .file)
    }
    /// Memory, counted like Apple does (1 GB = 1024 MB): a 16 GB Mac says 16 GB, not 17.18.
    static func mem(_ v: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .memory) }
    static func pct(_ v: Double) -> String { "\(Int(v.rounded()))%" }
    static func span(_ s: Double) -> String {
        let d = Int(s / 86_400), h = Int(s.truncatingRemainder(dividingBy: 86_400) / 3600), m = Int(s.truncatingRemainder(dividingBy: 3600) / 60)
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }
    static func date(_ t: Double?) -> String {
        guard let t else { return "" }
        return Date(timeIntervalSince1970: t).formatted(.relative(presentation: .named))
    }
    /// Date last modified as a real date: "Today 2:40 PM", "Yesterday 9:12 AM", "Dec 3, 2:40 PM", "Mar 3, 2025".
    static func stamp(_ t: Double?) -> String {
        guard let t else { return "" }
        let d = Date(timeIntervalSince1970: t), cal = Calendar.current
        let time = d.formatted(date: .omitted, time: .shortened)
        if cal.isDateInToday(d) { return "Today \(time)" }
        if cal.isDateInYesterday(d) { return "Yesterday \(time)" }
        if cal.isDate(d, equalTo: .now, toGranularity: .year) { return "\(d.formatted(.dateTime.month(.abbreviated).day())), \(time)" }
        return d.formatted(.dateTime.month(.abbreviated).day().year())
    }
    /// The short form for icon tiles: "2:40 PM" today, "Dec 3" this year, "3/3/25" before.
    static func shortStamp(_ t: Double?) -> String {
        guard let t else { return "" }
        let d = Date(timeIntervalSince1970: t), cal = Calendar.current
        if cal.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
        if cal.isDate(d, equalTo: .now, toGranularity: .year) { return d.formatted(.dateTime.month(.abbreviated).day()) }
        return d.formatted(date: .numeric, time: .omitted)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var fill = false
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
            .modifier(ThemedCard())
    }
}

/// The Mac's card styles (ThemeKit.swift's ThemedCard), on the phone: a Win95 bevel, System 7's frame and hard
/// shadow, Aqua's gloss, XP's blue rim, Phosphor's dashes. Corners are exactly the theme's radius.
struct ThemedCard: ViewModifier {
    func body(content: Content) -> some View {
        let p = ThemeModel.current
        let r = p.radius
        switch p.cardStyle {
        case .quiet:
            content.background(p.card, in: RoundedRectangle(cornerRadius: r, style: .continuous))
        case .glass:
            content
                .background(p.card, in: RoundedRectangle(cornerRadius: r, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(p.stroke.opacity(0.7), lineWidth: 0.5))
        case .flat:
            content
                .background(p.card, in: RoundedRectangle(cornerRadius: r, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(p.stroke.opacity(0.6), lineWidth: 1))
        case .bevel:
            // sunken, like a Windows 95 group box: dark on the top-left edge, white on the bottom-right
            content
                .background(p.card)
                .overlay(
                    ZStack {
                        Rectangle().strokeBorder(Palette.hex(0x808080), lineWidth: 1).padding(.trailing, 1).padding(.bottom, 1)
                        Rectangle().strokeBorder(Color.white, lineWidth: 1).padding(.leading, 1).padding(.top, 1)
                    }
                    .allowsHitTesting(false)
                )
        case .oneBit:
            content
                .background(Color.white)
                .overlay(Rectangle().strokeBorder(.black, lineWidth: 1).allowsHitTesting(false))
                .background(Rectangle().fill(.black).offset(x: 2, y: 2))
        case .aqua:
            content
                .background(LinearGradient(colors: [.white, Palette.hex(0xF2F2F2)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: r, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Palette.hex(0xA5A5A5), lineWidth: 1))
                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        case .xp:
            content
                .background(Color.white, in: RoundedRectangle(cornerRadius: r))
                .overlay(RoundedRectangle(cornerRadius: r).strokeBorder(Palette.hex(0x7F9DB9), lineWidth: 1))
        case .dashed:
            content
                .background(p.card)
                .overlay(Rectangle().strokeBorder(p.stroke, style: StrokeStyle(lineWidth: 1, dash: [4, 3])).allowsHitTesting(false))
        }
    }
}

/// Behind every screen: the theme's color, Aqua's pinstripes or Phosphor's scanlines.
struct ThemeBackdrop: View {
    var body: some View {
        let p = ThemeModel.current
        switch p.backdrop {
        case .pinstripe:
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(p.bg))
                var y: CGFloat = 0
                while y < size.height { ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 2)), with: .color(.white.opacity(0.45))); y += 4 }
            }
        case .scanlines:
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(p.bg))
                var y: CGFloat = 0
                while y < size.height { ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.28))); y += 3 }
            }
        case .plain:
            p.bg
        }
    }
}

extension View {
    /// The screen's background, edge to edge, in the theme's look.
    func themeBackdrop() -> some View { background { ThemeBackdrop().ignoresSafeArea() } }
}

/// A level bar's fill. Colors on every theme but System 7, which has only black and white: there a 50% checker
/// means normal, a 75% dither elevated and solid black critical, like MacPaint's patterns (and colorblind-safe).
struct VitalFill: View {
    let stress: Double
    var color: Color? = nil
    var body: some View {
        if ThemeModel.current.oneBit {
            if stress >= 0.75 {
                Color.black
            } else {
                let dense = stress >= 0.45
                Canvas { ctx, size in
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                    var y: CGFloat = 0, row = 0
                    while y < size.height {
                        var x: CGFloat = row % 2 == 0 ? 0 : 1
                        while x < size.width {
                            ctx.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.black))
                            x += dense ? (row % 2 == 0 ? 1 : 2) : 2
                        }
                        y += 1; row += 1
                    }
                }
                .overlay(Rectangle().strokeBorder(.black, lineWidth: 0.5))
            }
        } else {
            color ?? Color.vital(stress)
        }
    }
}

extension Font {
    /// The big numbers (heart rate, free space): the theme's face, at a size already scaled for Dynamic Type.
    static func hero(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        let p = ThemeModel.current
        if let f = p.font { return .custom(f, fixedSize: size * p.fontScale).weight(weight) }
        if p.condensed { return .system(size: size * p.fontScale, weight: weight).width(.condensed) }
        if p.cardStyle == .quiet { return .system(size: size, weight: weight).monospacedDigit() }
        return .system(size: size, weight: weight, design: .monospaced)
    }

    /// Body text for the whole app: the theme's face, still following the reader's text size.
    static var themeBody: Font? {
        let p = ThemeModel.current
        if let f = p.font { return .custom(f, size: 17 * p.fontScale, relativeTo: .body) }
        if p.condensed { return .body.width(.condensed) }
        return nil
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.quiet)
    }
}

// MARK: - More of the Mac

struct Glance: Decodable {
    struct Span: Decodable, Identifiable { var id: String; var name: String; var secs: Double }
    struct Day: Decodable, Identifiable { var label: String; var secs: Double; var id: String { label } }
    struct Beat: Decodable, Identifiable { var t: Double; var bpm: Double; var id: Double { t } }
    struct Hungry: Decodable, Identifiable {
        var name: String; var share: Double; var system: Bool?; var id: String { name }
        private enum CodingKeys: String, CodingKey { case name, share, system }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            let n = try c.decode(String.self, forKey: .name)
            name = n == "VitalOS" ? "Triage" : n          // a Mac still on the old build calls it by its old name
            share = try c.decode(Double.self, forKey: .share)
            system = try c.decodeIfPresent(Bool.self, forKey: .system)
        }
    }
    var todayTotal: Double
    var today: [Span]
    var week: [Day]
    var heart: [Beat]
    var heartAvg: Double
    var heartPeak: Double
    var beats: Double?
    var hungry: [Hungry]
    var boot: Double?
    var setup: Double?
    var model: String?
    var chip: String?
    var os: String?
    var memTotal: Double?
}

struct SpaceTarget: Decodable, Identifiable {
    struct Part: Decodable, Identifiable, Hashable { var path: String; var name: String; var size: Double; var id: String { path } }
    var id: String
    var title: String
    var detail: String
    var symbol: String
    var safe: Bool
    var size: Double
    var count: Int
    var parts: [Part]
}

struct Clip: Decodable, Identifiable {
    var id: String
    var kind: String
    var text: String
    var date: Double
    var source: String?
    var pinned: Bool?
}

struct Place: Decodable, Identifiable, Hashable {
    var name: String
    var path: String
    var symbol: String
    var id: String { path }
}
