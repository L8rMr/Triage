import SwiftUI
import AppKit

/// The cover with its label and the small pulse, the open pages, the tabs that stick out at their edge, and the ribbon that hangs
/// down to the tab you're on.
struct DBShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { g in
            let low = g.size.height < 660, side = max(0, (g.size.width - 138 - 1400) / 2)
            VStack(spacing: 0) {
                DBCover(width: g.size.width).frame(height: 46)
                HStack(alignment: .top, spacing: 0) {
                    book.zIndex(1)
                    DBTabs(low: low).frame(width: 128)
                }
                .overlay(alignment: .topTrailing) { DBRibbon(length: DBTabs.reach(model.route, low, g.size.height - 56)).padding(.trailing, 128 + 12).offset(y: -5) }
                .padding(.leading, 10 + side).padding(.trailing, side).padding(.bottom, 10)
            }
        }
        .background(DBCloth().ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
    }

    private var book: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 10)
        return parts.page.background { DBPaper(); WallpaperView() }.clipShape(shape)
            .background {
                shape.fill(DB.under).padding(.trailing, -2).offset(y: 3).shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                shape.fill(DB.rule).padding(.trailing, -1).offset(y: 1.5)
            }
    }
}

private struct DBCover: View {
    let width: CGFloat
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @State private var open = false
    var body: some View {
        ZStack {
            DragArea()
            HStack(spacing: 4) {
                key(.back, "Back (⌘[)", model.canGoBack) { model.goBack() }
                key(.forward, "Forward (⌘])", model.canGoForward) { model.goForward() }
                ComputerMenu {
                    HStack(spacing: 7) {
                        Circle().fill(Color(kit: "#B9CC86")).frame(width: 8, height: 8)
                        Text(Clock.computer).font(DB.round(14, true)).lineLimit(1).frame(maxWidth: 200)
                        DBChevron(color: DB.onCover).rotationEffect(.degrees(90))
                    }
                    .foregroundStyle(DB.onCover).padding(.horizontal, 8).frame(height: 30).contentShape(Rectangle())
                }
                .fixedSize()
                Spacer(minLength: 6)
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: model.searchFocus) { model.route = .search }.environment(\.dbLabel, true).frame(maxWidth: 400)
                Spacer(minLength: 6)
                Button { model.route = .heart } label: {
                    HStack(spacing: 8) {
                        PulseLine(bpm: monitor.bpm, color: Color(kit: "#EFB6CC"), place: .strip).frame(width: width < 1000 ? 60 : 84, height: 26)
                        (Text("\(Int(monitor.bpm.rounded()))").font(DB.round(14, true)) + Text(" bpm, \(Beats.word(monitor.bpm))").font(DB.round(14))).fixedSize()
                    }
                    .foregroundStyle(DB.onCover).padding(.horizontal, 6).frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
                key(.bell, needs.list.isEmpty ? "Alerts" : "Alerts, \(needs.list.count) waiting", true) { open.toggle() }
                    .overlay(alignment: .topTrailing) {
                        if !needs.list.isEmpty { Text(needs.list.count > 9 ? "9+" : "\(needs.list.count)").font(DB.round(11, true)).foregroundStyle(Color(kit: "#2B1408")).padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16).background(Color(kit: "#F3A07A"), in: Capsule()).offset(x: 1, y: -1).allowsHitTesting(false) }
                    }
                    .popover(isPresented: $open, arrowEdge: .bottom) { AlertsList { open = false }.themedPanel() }
                key(.help, "How to use Triage (⌘?)", true) { model.showHelp = true }
            }
            .padding(.leading, 86).padding(.trailing, 12)
        }
    }
    private func key(_ g: DBGlyph.Kind, _ help: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { DBGlyph(kind: g).frame(width: 30, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.4).iconHelp(help)
    }
}
/// The few marks drawn on the cover, in its own cream.
private struct DBGlyph: View {
    enum Kind { case back, forward, bell, help }
    let kind: Kind
    var body: some View {
        Canvas { g, s in
            let k = 18 / 24.0
            var p = Path()
            func to(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: Double(s.width) / 2 + (x - 12) * k, y: Double(s.height) / 2 + (y - 12) * k) }
            switch kind {
            case .back: p.move(to: to(14.5, 5.5)); p.addLine(to: to(8, 12)); p.addLine(to: to(14.5, 18.5))
            case .forward: p.move(to: to(9.5, 5.5)); p.addLine(to: to(16, 12)); p.addLine(to: to(9.5, 18.5))
            case .bell:
                p.move(to: to(6, 9.5)); p.addCurve(to: to(12, 3.5), control1: to(6, 6.2), control2: to(8.7, 3.5)); p.addCurve(to: to(18, 9.5), control1: to(15.3, 3.5), control2: to(18, 6.2))
                p.addLine(to: to(18, 13.5)); p.addLine(to: to(19.8, 17)); p.addLine(to: to(4.2, 17)); p.addLine(to: to(6, 13.5)); p.closeSubpath()
                p.move(to: to(10, 20)); p.addQuadCurve(to: to(14, 20), control: to(12, 22.6))
            case .help:
                p.addEllipse(in: CGRect(origin: to(2.5, 2.5), size: CGSize(width: 19 * k, height: 19 * k)))
                p.move(to: to(9.3, 9.4)); p.addCurve(to: to(13.3, 12.1), control1: to(9.6, 5.6), control2: to(16.8, 7.2)); p.addQuadCurve(to: to(12, 14.1), control: to(12, 12.8))
                p.move(to: to(12, 16.8)); p.addLine(to: to(12, 16.9))
            }
            g.stroke(p, with: .color(DB.onCover), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
    }
}

/// A satin ribbon, cut in a V.
private struct DBRibbon: View {
    var length: CGFloat
    var body: some View { DBSlide(length: length).animation(ThemeStore.shared.reduceMotion || Shots.active ? nil : .easeOut(duration: 0.22), value: length) }
}
private struct DBSlide: View {
    let length: CGFloat
    var body: some View {
        let a = DB.c("ribbonEdge"), b = DB.c("ribbon")
        ZStack(alignment: .topLeading) {
            DBCutEnd().fill(DB.shade.opacity(0.22)).frame(width: 12, height: length).offset(x: 2, y: 3)
            DBCutEnd().fill(LinearGradient(stops: [.init(color: a, location: 0), .init(color: b, location: 0.25), .init(color: b.opacity(0.82), location: 0.55), .init(color: b, location: 0.8), .init(color: a, location: 1)], startPoint: .leading, endPoint: .trailing)).background { DBCutEnd().fill(.white) }.frame(width: 12, height: length)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct DBCutEnd: Shape {
    func path(in r: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: r.minX, y: r.minY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY - 7)); $0.addLine(to: CGPoint(x: r.minX, y: r.maxY)); $0.closeSubpath() }
    }
}

private struct DBTabs: View {
    let low: Bool
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared

    private static func sizes(_ low: Bool) -> (top: CGFloat, main: CGFloat, pin: CGFloat, gap: CGFloat) { low ? (8, 36, 29, 3) : (12, 40, 32, 4) }
    /// How far down the ribbon hangs, to end beside the chosen tab.
    static func reach(_ route: Route?, _ low: Bool, _ height: CGFloat) -> CGFloat {
        let z = sizes(low), main = Nav.main, mine = Nav.pinned(UserDefaults.standard.string(forKey: "utilities.pinned") ?? "clean,tidy,clipboard,pdf")
        if Nav.settings.isOn(route) { return max(60, height - 6 - z.main / 2 + 16) }
        if let i = mine.firstIndex(where: { $0.isOn(route) }) { return z.top + CGFloat(main.count) * (z.main + z.gap) + 8 + CGFloat(i) * (z.pin + z.gap) + z.pin / 2 + 14 }
        let i = main.firstIndex { $0.isOn(route) } ?? max(0, main.count - 1)
        return z.top + CGFloat(i) * (z.main + z.gap) + z.main / 2 + 20
    }

    var body: some View {
        let z = Self.sizes(low), mine = Nav.pinned(pinned)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: z.gap) { ForEach(Nav.main) { tab($0, z.main, false) } }.padding(.top, z.top)
            ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: z.gap) { ForEach(mine) { tab($0, z.pin, true) } }.padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading) }.padding(.top, 8 + z.gap)
            tab(Nav.settings, z.main, false).padding(.bottom, 6)
        }
        .frame(maxHeight: .infinity, alignment: .top).takesTools()
    }
    private func tape(_ id: String) -> String {
        switch id {
        case "home": return "tapeHome"
        case "heart": return "tapeHeart"
        case "files": return "tapeFiles"
        case "space": return "tapeSpace"
        case "apps": return "tapeApps"
        case "hardware": return "tapeHardware"
        case "tools": return "tapeTools"
        case "settings": return "tapeSettings"
        default: return "tapePinned"
        }
    }
    private func tab(_ i: NavItem, _ h: CGFloat, _ pin: Bool) -> some View {
        NavButton(item: i) { on, hover in
            let shape = UnevenRoundedRectangle(bottomTrailingRadius: 9, topTrailingRadius: 9)
            HStack(spacing: pin ? 6 : 8) {
                Icon(kit: i.icon, i.symbol, on: on, size: pin ? 18 : 20)
                Text(i.title).font(DB.round(pin ? 12 : 13, on)).lineLimit(2).lineSpacing(-2).minimumScaleFactor(0.8).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: false)
                Spacer(minLength: 0)
            }
            .foregroundStyle(DB.ink).padding(.leading, on ? 14 : pin ? 9 : 11).padding(.trailing, 4)
            .frame(width: (pin ? 104 : 112) + (on ? 8 : 0), height: h)
            .background {
                shape.fill(Color.black.opacity(0.28)).offset(y: 1.5)
                shape.fill(on ? DB.paper : DB.c(tape(i.id)))
                if hover && !on { shape.fill(DB.paper.opacity(0.35)) }
                if !on { LinearGradient(colors: [DB.shade.opacity(0.4), DB.shade.opacity(0)], startPoint: .leading, endPoint: UnitPoint(x: 0.07, y: 0.5)) }
            }
        }
        .offset(x: -1)
    }
}
