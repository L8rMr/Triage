import SwiftUI
import AppKit

private struct SPShadeKey: EnvironmentKey { static let defaultValue = false }
/// Letters here already have their shadow.
extension EnvironmentValues { var spShaded: Bool { get { self[SPShadeKey.self] } set { self[SPShadeKey.self] = newValue } } }

/// Save Point's colors and pictures. One art pixel is 2 points, and every edge sits on that grid.
enum SP {
    static let kit = Kit.of("rpg")
    static func c(_ hex: String) -> Color { Color(kit: hex) }
    static let ink = c("#100829"), night = c("#080418"), ivory = c("#FFF7D6"), gold = c("#FFCE52"), blue = c("#94D6FF"), teal = c("#73FFCE"), rose = c("#FFBDCE"), mist = c("#ADADD6")
    static let well = c("#0C0C34"), goldInk = c("#291042"), line = c("#6B63BD"), edge = c("#7B84DE"), body = c("#3B3298"), brass = c("#D69429"), badge = c("#AD2139")

    /// Letters are drawn on the art's own grid: whole steps of their size only.
    static var step: CGFloat { Face.scale >= 1.75 ? 2 : Face.scale >= 1.25 ? 1.5 : 1 }
    static func small() -> Font { KitFont.font("TriageSmall-Regular", 20 * step) }
    static func main() -> Font { KitFont.font("TriageMain-Regular", 32 * step) }
    static func big() -> Font { KitFont.font("TriageBig-Regular", 48) }
    static var line1: CGFloat { 24 * step }

    /// A picture with every art pixel already as big as it will be, so nothing is ever smoothed.
    private static var blown: [String: NSImage] = [:]
    static func sharp(_ name: String, _ times: CGFloat = 2) -> NSImage? {
        let key = "\(name) \(times)"
        if let i = blown[key] { return i }
        guard let from = kit.art(name + ".png"), let px = from.representations.first else { return nil }
        let w = CGFloat(px.pixelsWide) * times, h = CGFloat(px.pixelsHigh) * times
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(h * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0), let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .none
        from.draw(in: NSRect(x: 0, y: 0, width: w * 2, height: h * 2), from: .zero, operation: .copy, fraction: 1, respectFlipped: false, hints: [.interpolation: NSNumber(value: NSImageInterpolation.none.rawValue)])
        NSGraphicsContext.restoreGraphicsState()
        rep.size = NSSize(width: w, height: h)
        let out = NSImage(size: rep.size); out.addRepresentation(rep)
        blown[key] = out
        return out
    }
    /// The frame in its nine pieces, 16 points each: corners as they are, edges drawn out.
    static let nine: [Image]? = {
        guard let whole = sharp("frame")?.representations.first as? NSBitmapImageRep, let cg = whole.cgImage else { return nil }
        let side = cg.width / 3
        let cut = (0..<9).compactMap { i in cg.cropping(to: CGRect(x: i % 3 * side, y: i / 3 * side, width: side, height: side)) }
        return cut.count == 9 ? cut.map { Image(decorative: $0, scale: 2).interpolation(.none) } : nil
    }()
    static func gauge(_ id: String) -> [Color] {
        switch id {
        case "storage": return [c("#94D6FF"), c("#4A84EF"), c("#294AA5")]
        case "memory": return [c("#FFA5BD"), c("#A573F7"), c("#6339B5")]
        case "battery": return [c("#FFEF7B"), c("#8CE74A"), c("#399442")]
        case "heat": return [c("#FFF79C"), c("#FFB531"), c("#B56B21")]
        case "past": return [c("#FFA5BD"), c("#FF5A52"), c("#AD2139")]
        default: return [c("#D6FFF0"), c("#4AD6AD"), c("#29846F")]
        }
    }
    static func tone(_ bpm: Double) -> Color { bpm < 100 ? teal : bpm < 140 ? gold : rose }

    // MARK: Who an app is: by its kind, never by its brand

    private static var faces: [String: String] = [:]
    static func face(_ a: AppUsage) -> String? {
        if let f = faces[a.id] { return f.isEmpty ? nil : f }
        let n = a.name.lowercased()
        func has(_ l: String...) -> Bool { l.contains { n.contains($0) } }
        let category = a.bundlePath.flatMap { Bundle(path: $0)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String } ?? ""
        let f: String
        if has("claude", "chatgpt", "cursor", "copilot", "codex") { f = "cast-helper" }
        else if has("safari", "chrome", "firefox", "arc", "edge", "brave", "opera") { f = "cast-scout" }
        else if has("mail", "message", "slack", "discord", "teams", "whatsapp", "telegram", "zoom", "signal", "outlook", "facetime") || category.hasSuffix("social-networking") { f = "cast-courier" }
        else if has("xcode", "terminal", "studio", "docker", "iterm", "simulator") || category.hasSuffix("developer-tools") { f = "cast-smith" }
        else if has("photo", "preview", "figma", "sketch", "pixelmator", "lightroom", "illustrator") || category.hasSuffix("photography") || category.hasSuffix("graphics-design") { f = "cast-painter" }
        else if has("music", "spotify", "podcast", "quicktime", "vlc", "garage", "logic") || a.name == "TV" || category.hasSuffix("music") || category.hasSuffix("video") || category.hasSuffix("entertainment") { f = "cast-bard" }
        else if has("password", "keychain", "vpn", "security", "defender") { f = "cast-guard" }
        else if has("notes", "pages", "word", "textedit", "excel", "numbers", "keynote", "calendar", "reminders", "acrobat", "books") || category.hasSuffix("productivity") || category.hasSuffix("business") { f = "cast-scribe" }
        else { f = "" }
        faces[a.id] = f
        return f.isEmpty ? nil : f
    }
    static func kind(_ a: AppUsage) -> String {
        if a.isSystem { return "The Mac itself" }
        switch face(a) {
        case "cast-helper": return "AI helper"
        case "cast-scout": return "Web browser"
        case "cast-courier": return "Messages"
        case "cast-smith": return "Developer tools"
        case "cast-painter": return "Photos and design"
        case "cast-bard": return "Music and video"
        case "cast-guard": return "Security"
        case "cast-scribe": return "Documents"
        default: return a.bundlePath == nil ? "Works in the background" : "App"
        }
    }
}

/// Each letter's own shadow: one art pixel, right and down. Put on once by whatever sets the words down.
private struct SPLettered: ViewModifier {
    @Environment(\.spShaded) private var done
    func body(content: Content) -> some View {
        if done { content } else { content.environment(\.spShaded, true).shadow(color: SP.ink, radius: 0, x: 2, y: 2) }
    }
}
extension View {
    func lettered() -> some View { modifier(SPLettered()) }
    /// Inside a window: the frame, and the sky behind it.
    func spWindow() -> some View { background { SPFrame() } }
    /// Words inside a window: past the frame, with air.
    func inWindow(_ align: Alignment = .topLeading) -> some View { padding(.horizontal, 22).padding(.vertical, 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align).spWindow() }
    /// The hand points at it from the left.
    func hand(_ on: Bool, _ dx: CGFloat = -34) -> some View { overlay(alignment: .leading) { if on { SPArt("hand").offset(x: dx, y: 2).allowsHitTesting(false) } } }
}

struct SPText: View {
    let text: String, color: Color, big: Bool
    init(_ text: String, _ color: Color = SP.ivory, big: Bool = false) { self.text = text; self.color = color; self.big = big }
    var body: some View { Text(text).font(big ? SP.main() : SP.small()).foregroundStyle(color).lettered() }
}

struct SPArt: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View { if let i = SP.sharp(name) { Image(nsImage: i).interpolation(.none).accessibilityHidden(true) } }
}
/// A 32-point drawing from the kit.
struct SPIcon: View {
    let kit: String, symbol: String
    init(_ kit: String, _ symbol: String = "app") { self.kit = kit; self.symbol = symbol }
    var body: some View { Icon(kit: kit, symbol, size: 32) }
}

/// One sky behind every window: each is a view of its own part of it.
struct SPSky: View {
    var body: some View {
        GeometryReader { g in
            if PageGround.any {
                let f = g.frame(in: .global), w = NSApp.mainWindow?.contentView?.bounds.size ?? CGSize(width: 1200, height: 760)
                PageGround(own: .black, all: CGRect(x: f.minX, y: f.minY, width: max(w.width, f.maxX), height: max(w.height, f.maxY)))
            } else if let i = SP.sharp("sky") {
                Image(nsImage: i).resizable().interpolation(.none).frame(width: g.size.width, height: 848).offset(y: -(g.frame(in: .global).minY / 4).rounded() * 4)
            }
        }
        .background(SP.c("#104263")).clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}
struct SPFrame: View {
    var body: some View {
        ZStack {
            SP.ink
            SPSky().padding(6)
            Canvas { g, s in
                guard let nine = SP.nine, s.width > 32, s.height > 32 else { return }
                let xs: [(CGFloat, CGFloat)] = [(0, 16), (16, s.width - 32), (s.width - 16, 16)], ys: [(CGFloat, CGFloat)] = [(0, 16), (16, s.height - 32), (s.height - 16, 16)]
                for i in 0..<9 where i != 4 {
                    let x = xs[i % 3], y = ys[i / 3]
                    g.draw(nine[i], in: CGRect(x: x.0, y: y.0, width: x.1, height: y.1))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A plate: anything you can press that isn't a line in a menu.
struct SPPlate: View {
    enum Kind { case blue, light, gold, red, down, off }
    var kind = Kind.blue
    private struct Look { let top: Color, bottom: Color, light: Color, dark: Color; var crown: Color? = nil, foot: Color? = nil }
    private var look: Look {
        let c = SP.c
        switch kind {
        case .blue: return Look(top: c("#4252B5"), bottom: c("#39429C"), light: c("#94A5F7"), dark: c("#211C52"), crown: c("#5A6BD6"), foot: c("#29296B"))
        case .light: return Look(top: c("#5A6BD6"), bottom: c("#4A5AC6"), light: c("#B5C6FF"), dark: c("#211C52"), crown: c("#7B8CEF"), foot: c("#39429C"))
        case .gold: return Look(top: c("#FFD663"), bottom: c("#F7B542"), light: c("#FFF7D6"), dark: c("#8C5221"), crown: c("#FFF79C"), foot: c("#B56B21"))
        case .red: return Look(top: c("#AD2139"), bottom: c("#941C31"), light: c("#FF5A52"), dark: c("#4A1021"))
        case .down: return Look(top: c("#211C52"), bottom: c("#211C52"), light: SP.ink, dark: c("#5A6BD6"))
        case .off: return Look(top: c("#29295A"), bottom: c("#29295A"), light: c("#42427B"), dark: c("#1C1C42"))
        }
    }
    var body: some View {
        let k = look
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            r(0, 0, s.width, s.height, SP.ink)
            let w = s.width - 4, h = s.height - 4, half = (h / 4).rounded() * 2
            r(2, 2, w, half, k.top); r(2, 2 + half, w, h - half, k.bottom)
            if let c = k.crown { r(2, 2, w, 4, c) }
            if let c = k.foot { r(2, s.height - 6, w, 4, c) }
            r(2, 2, w, 2, k.light); r(2, 2, 2, h, k.light)
            r(2, s.height - 4, w, 2, k.dark); r(s.width - 4, 2, 2, h, k.dark)
        }
        .accessibilityHidden(true)
    }
}

/// The band behind the line the hand is on.
struct SPBand: View {
    var body: some View {
        Canvas { g, s in
            let a = SP.c("#4A4AA5"), b = SP.c("#39398C")
            var y: CGFloat = 0
            while y < s.height {
                g.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 2)), with: .color(a)); g.fill(Path(CGRect(x: 0, y: y + 2, width: s.width, height: 2)), with: .color(b))
                y += 4
            }
            g.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: 2)), with: .color(SP.c("#8C9CF7"))); g.fill(Path(CGRect(x: 0, y: s.height - 2, width: s.width, height: 2)), with: .color(SP.c("#211C52")))
        }
        .accessibilityHidden(true)
    }
}
/// A sunken well: fields, charts, and the pulse.
struct SPWell: View {
    var lit = false
    var body: some View {
        let light = lit ? SP.gold : SP.c("#5A52A5")
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            r(0, 0, s.width, s.height, SP.well)
            r(0, 0, s.width, 2, lit ? light : SP.night); r(0, 0, 2, s.height, lit ? light : SP.night)
            r(0, s.height - 2, s.width, 2, light); r(s.width - 2, 0, 2, s.height, light)
        }
        .accessibilityHidden(true)
    }
}
struct SPLine: View { var body: some View { VStack(spacing: 0) { SP.night.frame(height: 2); SP.line.frame(height: 2) }.accessibilityHidden(true) } }

struct SPPortrait: View {
    let name: String
    var body: some View { SPArt(name).padding(2).background(SP.ink).padding(2).background(SP.brass).padding(2).background(SP.ink).accessibilityHidden(true) }
}
struct SPFace: View {
    let app: AppUsage
    var body: some View {
        if let f = SP.face(app) { SPPortrait(name: f) }
        else { AppIcon(app: app, size: 32).frame(width: 64, height: 64).background(SP.well).padding(2).background(SP.ink).padding(2).background(SP.brass).padding(2).background(SP.ink) }
    }
}

/// Three flat tones, a white mark where Triage speaks up, and its own color for what it measures.
struct SPGauge: View {
    let value: Double
    var mark: Double? = nil
    var id = "processor"
    var past = false
    var body: some View {
        let c = SP.gauge(past ? "past" : id)
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            r(0, 4, s.width, 14, SP.ink); r(0, 18, s.width, 2, SP.c("#5A52A5"))
            let part = CGFloat(min(max(value, 0), 1)), w = ((s.width - 4) * part / 2).rounded() * 2
            if w > 0 { r(2, 6, w, 2, c[0]); r(2, 8, w, 6, c[1]); r(2, 14, w, 2, c[2]) }
            if let k = mark {
                let x = 2 + ((s.width - 6) * CGFloat(min(max(k, 0), 1)) / 2).rounded() * 2
                r(x - 2, 2, 6, 18, SP.ink); r(x, 2, 2, 18, SP.ivory)
            }
        }
        .frame(height: 20).accessibilityHidden(true)
    }
}

/// The tick breaks out of its box, one art pixel at a time.
struct SPTick: View {
    let on: Bool, some: Bool
    var hover = false
    var body: some View {
        Canvas { g, _ in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x * 2, y: y * 2, width: w * 2, height: h * 2)), with: .color(c)) }
            r(0, 1, 13, 13, hover ? SP.ivory : SP.c("#8C94DE")); r(1, 2, 11, 11, SP.ink); r(2, 3, 9, 9, SP.well)
            if some { r(4, 7, 5, 2, SP.teal) }
            else if on {
                let dots: [(CGFloat, CGFloat)] = [(3, 6), (4, 7), (5, 8), (6, 7), (7, 6), (8, 5), (9, 4), (10, 3), (11, 2)]
                for (x, y) in dots { r(x + 0.5, y + 0.5, 1.5, 3, SP.ink); r(x, y, 1, 3, SP.teal) }
            }
        }
        .frame(width: 26, height: 28).accessibilityHidden(true)
    }
}

struct SPButton: View {
    let p: ButtonParts
    var body: some View {
        if p.kind == .quiet {
            p.label.font(SP.small()).foregroundStyle(!p.on ? SP.mist : p.hover ? SP.ivory : SP.gold).lineLimit(1).lettered().frame(minHeight: 24)
        } else {
            let gold = p.kind == .main && p.on
            p.label.font(p.large && p.kind == .main ? SP.main() : SP.small()).lineLimit(1).foregroundStyle(!p.on ? SP.mist : gold && !p.pressed ? SP.goldInk : SP.ivory)
                .environment(\.spShaded, true).shadow(color: gold && !p.pressed ? SP.c("#FFF79C").opacity(0.5) : SP.ink, radius: 0, x: 2, y: 2)
                .padding(.horizontal, p.small ? 8 : p.large ? 18 : 9).frame(minHeight: (p.small ? 28 : p.large ? 44 : 34) * SP.step)
                .background { SPPlate(kind: !p.on ? .off : p.pressed ? .down : gold ? .gold : p.kind == .danger ? .red : p.hover ? .light : .blue) }
                .compositingGroup()      // one picture: a card's shadow falls from the plate, not from the words on it
                .overlay { if p.focused { Rectangle().strokeBorder(SP.gold, lineWidth: 2).padding(-4) } }
        }
    }
}

/// Numbers in five flat steps of gold.
struct SPNumber: View {
    let text: String
    private static let steps: [Gradient.Stop] = {
        let c = ["#FFF7D6", "#FFF79C", "#FFE77B", "#FFCE52", "#F7AD31"].map { SP.c($0) }
        return c.indices.flatMap { i in [Gradient.Stop(color: c[i], location: Double(i) / 5), Gradient.Stop(color: c[i], location: Double(i + 1) / 5)] }
    }()
    var body: some View {
        Text(text).font(SP.big()).fixedSize().foregroundStyle(LinearGradient(stops: Self.steps, startPoint: .top, endPoint: .bottom)).lettered()
    }
}
/// The number, "bpm", and its word.
struct SPHeartRate: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let word = Beats.word(monitor.bpm)
        HStack(spacing: 10) {
            SPNumber(text: "\(Int(monitor.bpm.rounded()))")
            VStack(alignment: .leading, spacing: -8) { SPText("bpm", SP.blue, big: true); SPText(word, SP.tone(monitor.bpm), big: word.count < 6) }.fixedSize()
        }
        .frame(height: 52)
    }
}

/// The living line in its well.
struct SPPulse: View {
    let place: PulseStyle.Place
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View { PulseLine(bpm: monitor.bpm, color: SP.tone(monitor.bpm), place: place).padding(3).background { SPWell() } }
}

/// The day as a hill of whole pixels.
struct SPHill: View {
    let day: HomeModel.Day
    var body: some View {
        Canvas { g, s in
            let n = max(Int(s.width / 2) - 2, 1), points = day.runs(min(n, 160)).flatMap { $0 }
            guard points.count > 2 else { return }
            let lo = 50.0, hi = max(118, day.peak + 4), h = Double(s.height) - 6
            var k = 0
            for col in 0..<n {
                let x = (Double(col) + 0.5) / Double(n)
                while k + 1 < points.count, abs(points[k + 1].x - x) <= abs(points[k].x - x) { k += 1 }
                let near = points[k]
                guard abs(near.x - x) < 0.02 else { continue }
                let y = CGFloat(((1 - (near.bpm - lo) / (hi - lo)) * h / 2).rounded() * 2) + 2, left = CGFloat(col) * 2 + 2
                g.fill(Path(CGRect(x: left, y: y, width: 2, height: 2)), with: .color(SP.teal))
                g.fill(Path(CGRect(x: left, y: y + 2, width: 2, height: max(0, s.height - y - 6))), with: .color(SP.c(col % 2 == 0 ? "#1C5A6B" : "#1C4A5C")))
            }
        }
        .padding(1).background { SPWell() }.accessibilityHidden(true)
    }
}
struct SPTrend: View {
    let values: [Double]
    var body: some View {
        Canvas { g, s in
            guard values.count > 1 else { return }
            let hi = max(20, values.max() ?? 20), n = max(Int(s.width / 2) - 2, 1)
            for col in 0..<n {
                let v = values[min(values.count - 1, col * values.count / n)]
                let y = CGFloat(((1 - v / hi) * Double(s.height - 8) / 2).rounded() * 2) + 2, x = CGFloat(col) * 2 + 2
                g.fill(Path(CGRect(x: x, y: y, width: 2, height: 2)), with: .color(SP.teal))
                g.fill(Path(CGRect(x: x, y: y + 2, width: 2, height: max(0, s.height - y - 4))), with: .color(SP.c("#1C4A5C")))
            }
        }
        .background { SPWell() }.accessibilityHidden(true)
    }
}

/// Picture, name, gauge, and what it says: a line about one thing. Pressing it opens what's behind it.
struct SPLevel: View {
    let r: Reading
    @State private var hover = false
    private var word: (String, Color) {
        if let p = r.past { return (p.prefix(1).uppercased() + String(p.dropFirst()), SP.rose) }
        switch r.id {
        case "heat": return ("Cool enough", SP.teal)
        case "storage": return ("Room left", SP.teal)
        case "battery": return (r.who, SP.blue)
        default: return ("Calm", SP.teal)
        }
    }
    var body: some View {
        let i = OpenReading.icon(r.id), say = r.id == "processor" || r.id == "heat" || r.id == "battery" ? r.amount : r.short
        HStack(spacing: 10) {
            SPIcon(i.kit, i.symbol)
            VStack(alignment: .leading, spacing: -4) {
                SPText(r.name, hover ? SP.gold : SP.ivory, big: true).lineLimit(1)
                SPGauge(value: r.value, mark: r.mark, id: r.id, past: r.past != nil)
            }
            VStack(alignment: .trailing, spacing: 0) { SPText(say).lineLimit(1); SPText(word.0, word.1).lineLimit(1) }.frame(width: 126 * SP.step, alignment: .trailing)
        }
        .frame(height: 50 * SP.step).padding(.horizontal, 8).background { if hover { SPBand() } }.hand(hover).padding(.horizontal, -8)
        .contentShape(Rectangle()).onHover { hover = $0 }
    }
}

/// A question, asked by the computer itself.
struct SPQuestion: View {
    let q: Question, close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                SPPortrait(name: "cast-leader")
                VStack(alignment: .leading, spacing: 4) {
                    SPText(q.title, SP.gold, big: true).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    ForEach(q.rows) { r in
                        VStack(alignment: .leading, spacing: 0) {
                            HStack { SPText(r.name); Spacer(minLength: 12); SPText(r.amount) }
                            if !r.note.isEmpty { SPText(r.note, SP.blue).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            SPLine()
            if !q.text.isEmpty { HStack(alignment: .top, spacing: 10) { SPArt("lantern"); SPText(q.text).fixedSize(horizontal: false, vertical: true) } }
            if !q.list.isEmpty { ScrollView { SPText(q.list, SP.blue).frame(maxWidth: .infinity, alignment: .leading).padding(10) }.frame(maxHeight: 120).background { SPWell() } }
            HStack(spacing: 12) {
                Spacer()
                ForEach(q.answers.indices.reversed(), id: \.self) { i in
                    if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction).hand(true, -36) }
                    else { Button(q.answers[i].label, action: q.answers[i].run) }
                }
                Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
            }
            .controlSize(.large).padding(.top, 6)
        }
        .padding(24).frame(width: 600).fixedSize(horizontal: false, vertical: true)
        .background { SPFrame() }.padding(2).background(SP.ink).background { SP.ink.opacity(0.6).offset(x: 8, y: 8) }
    }
}
