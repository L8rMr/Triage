import SwiftUI
import AppKit
import QuickLookThumbnailing

/// Colors come from the skin that's on (Settings › Appearance). The view tree is rebuilt when the theme changes.
enum Theme {
    private static var p: Palette { Skins.current.palette }
    static var bg: Color { p.bg }
    static var sidebar: Color { p.side }
    static var panel: Color { p.raised }
    static var stroke: Color { p.rule }
    static var ink: Color { p.ink }
    static var ink2: Color { p.ink2 }
    static var ink3: Color { p.ink3 }
    static var accent: Color { ThemeStore.shared.accent }
    /// What a main button is filled with, and the words on it. A color you picked gets black or white, whichever reads.
    static var button: Color { ThemeStore.shared.ownButtons ? p.fill ?? p.accent : ThemeStore.shared.buttonTint }
    static var onButton: Color { ThemeStore.shared.ownButtons ? p.onAccent : readable(on: ThemeStore.shared.buttonTint) }
    static var good: Color { p.good }
    static var heart: Color { p.good }
    static var hot: Color { p.heat }
    static var cpu: Color { p.series[0] }
    static var mem: Color { p.series[1 % p.series.count] }
    static var net: Color { p.heat }
    static var heat: Color { p.heat }
    static var warn: Color { p.strain }
    static func series(_ i: Int) -> Color { p.series[i % p.series.count] }
    static var selection: Color { p.pick }
    static var selectionText: Color { p.pickInk }
    /// A color for words in a line that may be the chosen one.
    static func on(_ picked: Bool, _ c: Color) -> Color { picked && Skins.current.solidPick ? p.pickInk : c }

    /// A color of Home's own (the purple of screen time, say), except in looks with a strict palette.
    static func own(_ c: Color, _ themed: Color) -> Color {
        let s = Skins.current
        return s.native && !["mac1bit", "phosphor", "win95", "braun"].contains(s.id) ? c : themed
    }

    static func load(_ pct: Double) -> Color {
        pct > 85 ? warn : pct > 60 ? net : good
    }
    static func readable(on c: Color) -> Color {
        guard let n = NSColor(c).usingColorSpace(.sRGB) else { return .white }
        func l(_ v: CGFloat) -> Double { let x = Double(v); return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        let y = 0.2126 * l(n.redComponent) + 0.7152 * l(n.greenComponent) + 0.0722 * l(n.blueComponent)
        return (y + 0.05) / 0.05 > 1.05 / (y + 0.05) ? .black : .white
    }
}

extension View {
    /// Padding that follows the Layout density setting.
    func dpad(_ v: CGFloat) -> some View { padding(v.d) }
}

enum Fmt {
    static func bytes(_ v: Int64) -> String { ByteCountFormatter.string(fromByteCount: max(v, 0), countStyle: .file) }
    static func bytes(_ v: UInt64) -> String { bytes(Int64(clamping: v)) }
    /// Memory, counted like Apple and Activity Monitor do (1 GB = 1024 MB): a 16 GB Mac says 16 GB, not 17.18.
    static func mem(_ v: UInt64) -> String { ByteCountFormatter.string(fromByteCount: Int64(clamping: v), countStyle: .memory) }
    static func rate(_ bps: Double) -> String { bytes(Int64(max(bps, 0))) + "/s" }
    static func pct(_ v: Double) -> String { String(format: v < 10 && v > 0 ? "%.1f%%" : "%.0f%%", v) }

    static func duration(_ seconds: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.day, .hour, .minute]
        f.unitsStyle = .abbreviated
        f.maximumUnitCount = 2
        return f.string(from: seconds) ?? "—"
    }
}

struct Sparkline: View {
    var values: [Double]
    var maxValue: Double? = nil
    var color: Color

    var body: some View {
        GeometryReader { g in
            let top = max(maxValue ?? (values.max() ?? 1), 0.0001)
            let n = values.count
            let pts: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(x: n < 2 ? 0 : g.size.width * CGFloat(i) / CGFloat(n - 1),
                        y: g.size.height * (1 - CGFloat(min(v / top, 1))))
            }
            ZStack {
                Path { p in
                    guard let f = pts.first, let l = pts.last else { return }
                    p.move(to: CGPoint(x: f.x, y: g.size.height))
                    pts.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: l.x, y: g.size.height))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f)
                    pts.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct Ring: View {
    var value: Double
    var color: Color
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(value, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.easeOut(duration: 0.4), value: value)
    }
}

/// The sidebar heartbeat. Beats faster as the CPU works harder.
final class PhaseClock {
    private var phase = 0.0
    private var last: TimeInterval?

    func advance(to t: TimeInterval, bpm: Double) -> Double {
        if let l = last { phase += min(max(t - l, 0), 0.25) * max(bpm, 30) / 60 }
        last = t
        if phase > 10_000 { phase = phase.truncatingRemainder(dividingBy: 1) }
        return phase
    }
}

struct PageTitle: View {
    let title: String
    let subtitle: String
    var body: some View { PageHead(title: title, note: subtitle) }
}

struct StatCard: View {
    let title: String
    let value: String
    let detail: String
    let history: [Double]
    var maxValue: Double? = 100
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Heading(title)
            Text(value).font(.ui(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(detail).font(.ui(size: 11)).foregroundStyle(Theme.ink2).lineLimit(1)
            Sparkline(values: history, maxValue: maxValue, color: color).frame(height: 36)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }
}

enum ThumbCache {
    static let store: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.totalCostLimit = 50 * 1024 * 1024; return c }()
    static func key(_ u: URL, _ s: CGFloat) -> NSString {
        let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
        return "\(u.path)|\(Int(s))|\(Int(m))" as NSString
    }
}

struct Thumb: View {
    let url: URL
    let size: CGFloat
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit()
            }
        }
        .natural()
        .task(id: url) {
            let key = ThumbCache.key(url, size)
            if let hit = ThumbCache.store.object(forKey: key) { image = hit; return }
            let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size),
                                                   scale: 2, representationTypes: .thumbnail)
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
                image = rep.nsImage
                let px = rep.cgImage.width * rep.cgImage.height * 4
                ThumbCache.store.setObject(rep.nsImage, forKey: key, cost: px)
            }
        }
    }
}

struct FolderGlyph: View {
    var tint: Color = Theme.cpu
    var body: some View {
        ZStack {
            Image(systemName: "folder.fill")
                .resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.45)], startPoint: .top, endPoint: .bottom))
            Image(systemName: "folder")
                .resizable().scaledToFit()
                .foregroundStyle(Theme.ink.opacity(0.25))
        }
        .shadow(color: tint.opacity(0.35), radius: 10, y: 4)
    }
}

struct ToastView: View {
    let toast: UndoCenter.Toast
    @ObservedObject var center: UndoCenter

    var body: some View {
        Skins.current.undo(UndoParts(text: toast.message, undo: toast.undo.map { _ in { center.undoLast() } }, close: { center.toast = nil }))
            .onHover { center.hold = $0 }
            .accessibilityElement(children: .contain)
    }
}

extension View {
    /// For buttons that show only an icon: the tooltip and the VoiceOver name in one.
    func iconHelp<S: StringProtocol>(_ text: S) -> some View {
        help(Text(text)).accessibilityLabel(Text(text))
    }
}
