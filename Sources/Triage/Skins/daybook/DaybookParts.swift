import SwiftUI
import AppKit

private struct DBLabelKey: EnvironmentKey { static let defaultValue = false }
/// The search field on the cover is a paper label, not a line to write on.
extension EnvironmentValues { var dbLabel: Bool { get { self[DBLabelKey.self] } set { self[DBLabelKey.self] = newValue } } }

enum DB {
    static let kit = Kit.of("daybook")
    static func c(_ k: String) -> Color { kit.color(k) }
    static let paper = c("bg"), slip = c("surface"), ink = c("ink"), soft = c("dim"), rule = c("line"), edge = c("edge"), yours = c("yours"), need = c("accent"), onNeed = c("accentInk"), plum = c("pulse")
    static let hi = c("selection"), hover = c("highlightHover"), onCover = c("onCover"), under = c("under"), shade = c("shadow"), dot = c("dot"), done = c("switchOn")

    // MARK: The cover you picked

    static let covers: [(name: String, day: String, evening: String)] = [("Plum", "#5B3148", "#402235"), ("Moss", "#4F5A36", "#38402A"), ("Ink blue", "#2D4666", "#22354E"), ("Persimmon", "#A9502B", "#6E3720"), ("Walnut", "#6B5A48", "#4B3F33")]
    static var coverName: String {
        get { UserDefaults.standard.string(forKey: "daybook.cover") ?? "Plum" }
        set { UserDefaults.standard.set(newValue, forKey: "daybook.cover"); ThemeStore.shared.looks += 1 }
    }
    static func cover(_ name: String) -> Color {
        let v = covers.first { $0.name == name } ?? covers[0]
        return .modes(NSColor(kit: v.day) ?? .brown, NSColor(kit: v.evening) ?? .brown)
    }

    // MARK: Type

    static func round(_ size: CGFloat, _ bold: Bool = false) -> Font { KitFont.font(bold ? "ZenMaruGothic-Bold" : "ZenMaruGothic-Medium", size * Face.scale) }
    static func serif(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { KitFont.font(w == .light ? "Newsreader-Light" : w == .medium ? "Newsreader-Medium" : "Newsreader-Regular", size * Face.scale) }
    static func hand(_ size: CGFloat) -> Font { KitFont.font("Mynerve-Regular", size * Face.scale) }
    /// The round face has no narrow degree sign, so that one comes from the other.
    static func words(_ s: String, _ size: CGFloat, _ bold: Bool = false) -> Text {
        let parts = s.components(separatedBy: "°")
        var t = Text(parts[0]).font(round(size, bold))
        for p in parts.dropFirst() { t = t + Text("°").font(serif(size + 1, .medium)) + Text(p).font(round(size, bold)) }
        return t
    }

    // MARK: Small pictures, repeated

    private static func tile(_ n: CGFloat, _ draw: @escaping (CGContext) -> Void) -> NSImage {
        NSImage(size: NSSize(width: n, height: n), flipped: true) { _ in if let c = NSGraphicsContext.current?.cgContext { draw(c) }; return true }
    }
    static let dots: NSImage = {
        let i = tile(20) { c in c.setFillColor(NSColor.black.cgColor); c.fillEllipse(in: CGRect(x: 9.1, y: 9.1, width: 1.8, height: 1.8)) }
        i.isTemplate = true
        return i
    }()
    static let cloth: NSImage = tile(6) { c in
        c.setFillColor(NSColor.white.withAlphaComponent(0.05).cgColor); for y in [0, 2, 4] { c.fill(CGRect(x: 0, y: y, width: 6, height: 1)) }
        c.setFillColor(NSColor.black.withAlphaComponent(0.09).cgColor); for x in [0, 3] { c.fill(CGRect(x: x, y: 0, width: 1, height: 6)) }
    }
    static func art(_ n: String) -> NSImage? { kit.art(n + ".png") }
}

struct DBPaper: View {
    var body: some View { DB.paper.overlay { Image(nsImage: DB.dots).resizable(resizingMode: .tile).foregroundStyle(DB.dot) }.accessibilityHidden(true) }
}
struct DBCloth: View {
    var body: some View { DB.cover(DB.coverName).overlay { Image(nsImage: DB.cloth).resizable(resizingMode: .tile) }.accessibilityHidden(true) }
}

/// Where one page ends and the next begins: the paper falls into the fold.
struct DBFold: View {
    var body: some View {
        let c = DB.shade
        LinearGradient(stops: [.init(color: c.opacity(0), location: 0), .init(color: c.opacity(0.06), location: 0.34), .init(color: c.opacity(0.2), location: 0.494), .init(color: c.opacity(0.36), location: 0.5),
                               .init(color: c.opacity(0.12), location: 0.508), .init(color: c.opacity(0.045), location: 0.64), .init(color: c.opacity(0), location: 1)], startPoint: .leading, endPoint: .trailing)
            .frame(width: 80).frame(maxHeight: .infinity).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Two pages side by side, each scrolling by itself, or one under the other when there's no room for both.
struct DBBook<L: View, R: View>: View {
    static var foldsAt: CGFloat { 960 }
    @ViewBuilder let left: L
    @ViewBuilder let right: R
    var body: some View {
        GeometryReader { g in
            if g.size.width >= DBBook.foldsAt {
                HStack(spacing: 0) { page(left, g.size.height); page(right, g.size.height) }.background { DBFold() }
            } else {
                ScrollView { VStack(alignment: .leading, spacing: 24) { left; right }.padding(.horizontal, 40).padding(.top, 28).padding(.bottom, 20).frame(maxWidth: .infinity, alignment: .topLeading) }
            }
        }
    }
    private func page<V: View>(_ v: V, _ h: CGFloat) -> some View {
        ScrollView { v.padding(.horizontal, 40).padding(.top, 28).padding(.bottom, 20).frame(maxWidth: .infinity, minHeight: h, alignment: .topLeading) }.frame(maxWidth: .infinity)
    }
}

// MARK: - Tape

struct DBTapeShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let n = max(4, Int(r.height / 3) / 2 * 2), step = r.height / CGFloat(n)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        for i in 1...n { p.addLine(to: CGPoint(x: r.minX + (i % 2 == 1 ? 3 : 0), y: r.minY + step * CGFloat(i))) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        for i in 1...n { p.addLine(to: CGPoint(x: r.maxX - (i % 2 == 1 ? 3 : 0), y: r.maxY - step * CGFloat(i))) }
        p.closeSubpath()
        return p
    }
}
/// A strip of washi. Each name keeps its own color and pattern.
struct DBTape: View {
    enum Pattern: CaseIterable { case stripe, dots, grid, plain }
    let color: String, pattern: Pattern, tilt: Double
    init(_ color: String, _ pattern: Pattern, tilt: Double = -0.5) { self.color = color; self.pattern = pattern; self.tilt = tilt }
    init(for name: String) {
        let known: [String: (String, Pattern)] = [
            "Make room": ("tapeSpace", .dots), "Speed up": ("tapeApps", .grid), "Files and PDFs": ("tapeFiles", .stripe), "This computer": ("tapeTools", .stripe), "At a glance": ("tapeSpace", .dots),
            "Quick actions": ("tapeApps", .grid), "Recent files": ("tapeFiles", .dots), "What's driving it": ("tapeHeart", .stripe), "Places": ("tapeFiles", .dots), "This Mac": ("tapeSettings", .grid),
            "Heart, last 24 hours": ("tapeHeart", .stripe), "Last 24 hours": ("tapeHeart", .dots), "Using the most right now": ("tapeApps", .grid),
        ]
        if let k = known[name] { self.init(k.0, k.1, tilt: name.count % 2 == 0 ? 0.4 : -0.5); return }
        let colors = ["tapeHome", "tapeApps", "tapeFiles", "tapeSpace", "tapeTools", "tapePinned"], n = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        self.init(colors[n % colors.count], Pattern.allCases[n / 7 % 4], tilt: n % 2 == 0 ? -0.5 : 0.4)
    }
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark, light = Color.white.opacity(dark ? 0.07 : pattern == .dots ? 0.55 : pattern == .grid ? 0.42 : 0.34), fill = DB.c(color)
        Canvas { g, s in
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(fill.opacity(0.95)))
            switch pattern {
            case .plain: g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: [.white.opacity(dark ? 0.04 : 0.2), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
            case .dots:
                var p = Path(), y: CGFloat = 5
                while y < s.height + 2 { var x: CGFloat = 5; while x < s.width { p.addEllipse(in: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)); x += 10 }; y += 10 }
                g.fill(p, with: .color(light))
            case .grid:
                var p = Path(), x: CGFloat = 0.5, y: CGFloat = 0.5
                while x < s.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height)); x += 8 }
                while y < s.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y)); y += 8 }
                g.stroke(p, with: .color(light), lineWidth: 1)
            case .stripe:
                var p = Path(), x: CGFloat = -s.height
                while x < s.width + 10 { p.move(to: CGPoint(x: x, y: s.height)); p.addLine(to: CGPoint(x: x + s.height * 0.47, y: 0)); x += 10 }
                g.stroke(p, with: .color(light), lineWidth: 3.3)
            }
        }
        .clipShape(DBTapeShape()).rotationEffect(.degrees(tilt)).accessibilityHidden(true)
    }
}
/// A section's name, on its strip of tape.
struct DBTaped: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(DB.round(13, true)).foregroundStyle(DB.ink).lineLimit(1).padding(.leading, 14).padding(.trailing, 16).frame(minHeight: 25 * Face.scale).background { DBTape(for: text) }.accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Levels, ticks, and buttons

/// A row of circles colored in, twenty of them where there's room, the last one part filled.
struct DBCircles: View {
    let value: Double
    var mark: Double? = nil
    var loud = false
    var body: some View {
        let on = loud ? DB.need : DB.plum
        Canvas { g, s in
            let n = min(20, max(5, Int(s.width / 11))), step = min(11.5, s.width / CGFloat(n)), full = min(max(value, 0), 1) * Double(n), y = s.height / 2
            for i in 0..<n {
                let r = CGRect(x: step * CGFloat(i) + 0.5, y: y - 4.5, width: 9, height: 9), part = min(max(full - Double(i), 0), 1), dot = Path(ellipseIn: r)
                if part > 0.02 { g.drawLayer { l in l.clip(to: Path(CGRect(x: r.minX, y: r.minY, width: r.width * CGFloat(part), height: r.height))); l.fill(dot, with: .color(on)) } }
                g.stroke(dot, with: .color(part > 0.98 ? on : DB.edge), lineWidth: 1)
            }
            // where Triage speaks up: a small pen mark under the circles
            if let k = mark { let x = step * CGFloat(n) * CGFloat(min(max(k, 0), 1)); g.fill(Path(CGRect(x: x - 0.75, y: s.height - 3.5, width: 1.5, height: 3.5)), with: .color(DB.ink)) }
        }
        .frame(height: 18).accessibilityHidden(true)
    }
}
/// One stroke of a pen that runs past the corner.
struct DBPenTick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.2, y: r.minY + r.height * 0.48))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.42, y: r.minY + r.height * 0.76), control: CGPoint(x: r.minX + r.width * 0.34, y: r.minY + r.height * 0.6))
        p.addQuadCurve(to: CGPoint(x: r.maxX + r.width * 0.12, y: r.minY - r.height * 0.14), control: CGPoint(x: r.minX + r.width * 0.66, y: r.minY + r.height * 0.2))
        return p
    }
}

struct DBButton: View {
    let p: ButtonParts
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous), main = p.kind == .main, h: CGFloat = (p.large ? 36 : p.small ? 26 : 30).d
        if p.kind == .quiet {
            p.label.font(DB.round(13, true)).lineLimit(1).foregroundStyle(p.on ? DB.yours : DB.soft).underline(p.hover)
        } else {
            p.label.font(DB.round(p.small ? 12 : 13, true)).lineLimit(1).foregroundStyle(!p.on ? DB.soft : main ? Theme.onButton : p.kind == .danger ? DB.need : DB.ink)
                .padding(.horizontal, p.small ? 11 : 14).frame(minHeight: h)
                .background {
                    if p.on {
                        shape.fill(DB.shade.opacity(p.pressed ? 0 : 0.22)).offset(y: 1)
                        shape.fill(main ? Theme.button : p.hover || p.pressed ? DB.hover : DB.slip)
                        if main && (p.pressed || p.hover) { shape.fill(Color.black.opacity(p.pressed ? 0.14 : 0.06)) }
                    }
                }
                .overlay { if !p.on { shape.strokeBorder(DB.edge, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])) } else if !main { shape.strokeBorder(DB.edge, lineWidth: 1.2) } }
                .overlay { if p.focused { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(DB.yours, style: StrokeStyle(lineWidth: 2, dash: [4, 3])).padding(-4) } }
                .offset(y: p.pressed ? 1 : 0)
        }
    }
}
/// "Health History ›": your ink, and where it goes.
struct DBGo: View {
    let text: String, go: () -> Void
    init(_ text: String, _ go: @escaping () -> Void) { self.text = text; self.go = go }
    @State private var hover = false
    var body: some View {
        Button(action: go) { HStack(spacing: 4) { Text(text).font(DB.round(13, true)).underline(hover); DBChevron(color: DB.yours) }.foregroundStyle(DB.yours).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 }.fixedSize()
    }
}
struct DBChevron: View {
    var color = DB.ink
    var body: some View { Path { $0.move(to: CGPoint(x: 1, y: 1)); $0.addLine(to: CGPoint(x: 5, y: 5)); $0.addLine(to: CGPoint(x: 1, y: 9)) }.stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)).frame(width: 7, height: 10).accessibilityHidden(true) }
}
struct DBField: View {
    let content: AnyView, focused: Bool
    @Environment(\.dbLabel) private var label
    var body: some View {
        if label {
            content.padding(.horizontal, 12).frame(height: 28).background(DB.paper, in: RoundedRectangle(cornerRadius: 5)).overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(focused ? DB.yours : DB.rule, lineWidth: focused ? 1.5 : 1).padding(3) }
        } else {
            content.padding(.horizontal, 4).frame(minHeight: 28.d).overlay(alignment: .bottom) { Rectangle().fill(focused ? DB.yours : DB.edge).frame(height: focused ? 2.5 : 1.2) }
        }
    }
}

/// The highlighter: past the words on both sides, its corners a little uneven.
struct DBMark: View {
    var faint = false
    var body: some View { UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 3, bottomTrailingRadius: 6, topTrailingRadius: 3).fill(faint ? DB.hover : DB.hi).accessibilityHidden(true) }
}
/// A row on the page: highlighted while it's the one, with a hairline under it.
struct DBRow<C: View>: View {
    var on = false, line = true
    let go: () -> Void
    @ViewBuilder let content: C
    @State private var hover = false
    var body: some View {
        Button(action: go) {
            content.frame(maxWidth: .infinity, alignment: .leading).background { if on || hover { DBMark(faint: !on).padding(.horizontal, -8) } }
                .overlay(alignment: .bottom) { if line { Rectangle().fill(DB.rule).frame(height: 1) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
    }
}

/// Picture, name, circles, what it says, and who's behind it.
struct DBLevel: View {
    let r: Reading
    @State private var hover = false
    var body: some View {
        let i = OpenReading.icon(r.id), all = r.rest.isEmpty ? r.amount : r.id == "memory" ? r.short : "\(r.amount) \(r.rest)"
        HStack(spacing: 12) {
            Icon(kit: i.kit, i.symbol, size: 22)
            DB.words(r.name, 14).lineLimit(1).frame(width: 74 * Face.scale, alignment: .leading)
            DBCircles(value: r.value, mark: r.mark, loud: r.past != nil).frame(minWidth: 110, maxWidth: 222)
            VStack(alignment: .leading, spacing: 0) {
                DB.words(all + (r.past.map { ", " + $0 } ?? ""), 13, true).foregroundStyle(r.past == nil ? DB.ink : DB.need).lineLimit(1).minimumScaleFactor(0.8)
                DB.words(r.who, 12).foregroundStyle(DB.soft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: 130, maxWidth: .infinity, alignment: .leading)
            DBChevron()
        }
        .foregroundStyle(DB.ink).frame(minHeight: 48.d).background { if hover { DBMark(faint: true).padding(.horizontal, -8) } }
        .overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) }.contentShape(Rectangle()).onHover { hover = $0 }
    }
}

/// The last 24 hours of the heart: a pen line over a wash of plum.
struct DBDayChart: View {
    let day: HomeModel.Day
    var words = true
    var body: some View {
        Canvas { g, s in
            let k = Face.scale, low = s.height - 20 * k, top = 22 * k, runs = day.runs(150), all = runs.flatMap { $0 }
            guard low > top + 10 else { return }
            let lo = min(50, all.map { $0.bpm }.min() ?? 50), hi = max(day.peak, lo + 30)
            func y(_ b: Double) -> CGFloat { low - CGFloat((b - lo) / (hi - lo)) * (low - top) }
            func x(_ v: Double) -> CGFloat { 1 + CGFloat(v) * (s.width - 2) }
            func text(_ t: String, _ c: Color, _ bold: Bool = false) -> GraphicsContext.ResolvedText { g.resolve(Text(t).font(DB.round(12, bold)).foregroundStyle(c)) }
            if all.count > 2 {
                var line = Path(), wash = Path()
                for run in runs where run.count > 1 {
                    for (i, q) in run.enumerated() {
                        let p = CGPoint(x: x(q.x), y: y(q.bpm))
                        if i == 0 { line.move(to: p); wash.move(to: CGPoint(x: p.x, y: low)) } else { line.addLine(to: p) }
                        wash.addLine(to: p)
                    }
                    wash.addLine(to: CGPoint(x: x(run[run.count - 1].x), y: low)); wash.closeSubpath()
                }
                g.fill(wash, with: .color(DB.c("tapeHeart").opacity(0.55)))
                let mid = y(day.average)
                g.stroke(Path { $0.move(to: CGPoint(x: 0, y: mid)); $0.addLine(to: CGPoint(x: s.width, y: mid)) }, with: .color(DB.edge), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [0.5, 4]))
                g.stroke(line, with: .color(DB.plum), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                if let m = all.max(by: { $0.bpm < $1.bpm }) {
                    let c = CGPoint(x: x(m.x), y: y(m.bpm)), dot = Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6))
                    g.fill(dot, with: .color(DB.paper)); g.stroke(dot, with: .color(DB.plum), lineWidth: 1.6)
                    if let at = day.peakAt {
                        let t = text("\(Int(day.peak.rounded())) at \(at.formatted(date: .omitted, time: .shortened))", DB.ink, true), w = t.measure(in: s).width
                        g.draw(t, at: CGPoint(x: c.x + 9 + w < s.width ? c.x + 9 : c.x - 9 - w, y: c.y - 7), anchor: .leading)
                    }
                }
                if words { let t = text("average \(Int(day.average.rounded()))", DB.soft), w = t.measure(in: s).width; g.draw(t, at: CGPoint(x: s.width - w - 10, y: mid - 9), anchor: .leading) }
            }
            g.stroke(Path { $0.move(to: CGPoint(x: 0, y: low)); $0.addLine(to: CGPoint(x: s.width, y: low)) }, with: .color(DB.edge), lineWidth: 1.2)
            g.draw(text(day.firstHour, DB.soft), at: CGPoint(x: 0, y: low + 11), anchor: .leading)
            g.draw(text("Now", DB.soft), at: CGPoint(x: s.width, y: low + 11), anchor: .trailing)
            for h in day.hours(0.28...0.78) { g.draw(text(h.name, DB.soft), at: CGPoint(x: x(h.x), y: low + 11)) }
        }
        .accessibilityHidden(true)
    }
}

/// One pressed flower an app: the middle of its bloom stands at the hours it was used.
struct DBGarden: View {
    let apps: [AppTime.AppSpan]
    private struct Plant { let art: String, bloom: Double, x: Double, y: Double }
    private static let plants = [Plant(art: "cosmos", bloom: 0.115, x: 0.448, y: 0.991), Plant(art: "cornflower", bloom: 0.14, x: 0.472, y: 0.989), Plant(art: "poppy", bloom: 0.15, x: 0.531, y: 0.988), Plant(art: "primrose", bloom: 0.24, x: 0.497, y: 0.969)]
    var body: some View {
        Canvas { g, s in
            let k = Face.scale, left = 26 * k, ground = s.height - 44 * k, most = max(600, apps.map(\.secs).max() ?? 0)
            guard s.width > 60, ground > 60 else { return }
            let per = Double(ground - 30) / most, steps: [Double] = [900, 1800, 3600, 7200, 14400], step = steps.first { most / $0 <= 3.9 } ?? 21600
            func text(_ t: String, _ c: Color, _ bold: Bool = false) -> GraphicsContext.ResolvedText { g.resolve(Text(t).font(DB.round(12, bold)).foregroundStyle(c)) }
            var at = step
            while at * per < Double(ground) - 8 {
                let y = (ground - CGFloat(at * per)).rounded() + 0.5
                g.stroke(Path { $0.move(to: CGPoint(x: left, y: y)); $0.addLine(to: CGPoint(x: s.width, y: y)) }, with: .color(DB.edge.opacity(0.75)), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [0.5, 5]))
                g.draw(text(step < 3600 ? "\(Int(at / 60))m" : "\((at / 3600).formatted())h", DB.soft), at: CGPoint(x: 0, y: y), anchor: .leading)
                at += step
            }
            let share = (s.width - left) / CGFloat(max(4, apps.count))
            for (i, a) in apps.prefix(4).enumerated() {
                let x = left + share * (CGFloat(i) + 0.5), p = Self.plants[i % 4]
                if let img = DB.art(p.art) {
                    let tall = CGFloat(max(26, a.secs * per / (p.y - p.bloom))), wide = tall * img.size.width / max(img.size.height, 1)
                    g.draw(g.resolve(Image(nsImage: img)), in: CGRect(x: x - wide * CGFloat(p.x), y: ground - tall * CGFloat(p.y), width: wide, height: tall))
                }
                let whole = text(a.name, DB.ink, true), room = whole.measure(in: CGSize(width: 400, height: 40)).width
                let short = text(String(a.name.prefix(8)) + "…", DB.ink, true)
                g.draw(room > share - 2 ? short : whole, at: CGPoint(x: x, y: ground + 14 * k)); g.draw(text(Fmt.hours(a.secs), DB.soft), at: CGPoint(x: x, y: ground + 31 * k))
            }
            g.stroke(Path { $0.move(to: CGPoint(x: left, y: ground)); $0.addLine(to: CGPoint(x: s.width, y: ground)) }, with: .color(DB.edge), lineWidth: 1.2)
        }
        .accessibilityElement().accessibilityLabel("Screen time: " + apps.map { "\($0.name) \(Fmt.hours($0.secs))" }.joined(separator: ", "))
    }
}

/// A pressed stem in the corner of a page.
struct DBStem: View {
    let names: [String], height: CGFloat
    var body: some View {
        if UserDefaults.standard.object(forKey: "extra.daybook.drawings") as? Bool ?? true {
            HStack(alignment: .bottom, spacing: -12) {
                ForEach(names, id: \.self) { n in if let i = DB.art(n) { Image(nsImage: i).resizable().scaledToFit().frame(height: n == names[0] ? height : height * 0.7).rotationEffect(.degrees(n == names[0] ? 8 : -18), anchor: .bottom) } }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// A slip of paper taped over the right page, so the left one can still be read.
struct DBQuestion: View {
    let q: Question, close: () -> Void
    var body: some View {
        GeometryReader { g in
            let book = g.size.width >= DBBook<EmptyView, EmptyView>.foldsAt + 138
            slip.position(x: book ? 10 + (g.size.width - 138) * 0.75 : g.size.width / 2, y: max(g.size.height / 2, 200))
        }
    }
    private var slip: some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return VStack(alignment: .leading, spacing: 0) {
            Text(q.title).font(DB.serif(28)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
            ForEach(q.rows) { r in
                HStack(alignment: .top, spacing: 12) {
                    DBPenTick().stroke(DB.yours, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).frame(width: 18, height: 18).overlay { RoundedRectangle(cornerRadius: 4.5).strokeBorder(DB.edge, lineWidth: 1.5) }.padding(.top, 1)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Text(r.name).font(DB.round(14, true)); Spacer(minLength: 10); Text(r.amount).font(DB.round(14, true)) }
                        if !r.note.isEmpty { Text(r.note).font(DB.round(12)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .padding(.vertical, 8).overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) }
            }
            if !q.text.isEmpty { Text(q.text).font(DB.round(14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
            if !q.list.isEmpty { ScrollView { Text(q.list).font(DB.round(13)).foregroundStyle(DB.soft).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 120).padding(.top, 12) }
            HStack(spacing: 10) {
                Spacer()
                Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                ForEach(q.answers.indices, id: \.self) { i in
                    if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                    else { Button(q.answers[i].label, action: q.answers[i].run) }
                }
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, 30).padding(.top, 34).padding(.bottom, 24).frame(width: 414).fixedSize(horizontal: false, vertical: true).foregroundStyle(DB.ink)
        .background { shape.fill(DB.slip).shadow(color: DB.shade.opacity(0.4), radius: 20, y: 14).shadow(color: DB.shade.opacity(0.3), radius: 1, y: 1) }
        .overlay(alignment: .top) { DBTape("tapeHome", .stripe, tilt: -1.5).frame(width: 96, height: 24).offset(y: -11) }
    }
}
