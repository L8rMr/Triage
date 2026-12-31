import SwiftUI

// MARK: - Windows 95's own pages: Home, Heart, Free Up Space with its drive map, Apps, and Tools

/// The four buttons in a row, or two by two for big letters.
struct WinFour<Item: Identifiable, C: View>: View {
    let data: [Item], gap: CGFloat
    @ViewBuilder let cell: (Item) -> C
    init(_ data: [Item], gap: CGFloat, @ViewBuilder cell: @escaping (Item) -> C) { self.data = data; self.gap = gap; self.cell = cell }
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let n = size >= .xxLarge ? 2 : 4
        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(Array(stride(from: 0, to: data.count, by: n)), id: \.self) { i in
                GridRow { ForEach(Array(data[i..<min(i + n, data.count)])) { cell($0) } }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Name, value, blocks, and the arrow.
private struct W95Level: View {
    let title: String, value: String, who: String, meter: Meter, go: () -> Void
    var body: some View {
        Button(action: go) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { name; Spacer(minLength: 4); Text(value).type(.body).lineLimit(1) }
                        VStack(alignment: .leading, spacing: 0) { name; Text(value).type(.body) }
                    }
                    MeterBar(meter)
                    if !who.isEmpty { Text(who).type(.footnote) }
                }
                W95Glyph(.right)
            }
            .foregroundStyle(Color.black).multilineTextAlignment(.leading).padding(.vertical, 5)
        }
        .buttonStyle(RowPress()).accessibilityElement(children: .combine)
        .accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
    private var name: some View {
        HStack(spacing: 6) { if meter.tone == .warn || meter.tone == .busy { W95Pix("warning", 16) }; Text(title).type(.body) }
    }
}

struct W95Home: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    var body: some View {
        let wide = m.width > 640
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(m.greeting).").type(.body)
                Text(m.sentence).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 10) { m.news }
            ForEach(m.needs) { n in Worn { $0.need(n) } }
            if wide {
                HStack(alignment: .top, spacing: 14) { VStack(spacing: 10) { scope; four }; levels }
            } else { scope; four; levels }
            Worn { s in if let x = s.homeExtra(m) { x } }
            more(wide)
        }
        .foregroundStyle(Color.black).padding(.horizontal, Skins.tokens.pad)
    }
    @ViewBuilder private var scope: some View { if custom.shown("home.heart") { W95Scope(pulse: m.pulse, line: m.line(106)) } }
    private var four: some View {
        WinFour(m.actions, gap: 4) { a in
            Button(action: a.go) { W95RoundLabel(title: a.title, icon: a.icon) }.buttonStyle(W95Press()).disabled(!a.enabled).accessibilityElement(children: .combine)
        }
    }
    @ViewBuilder private var levels: some View {
        if !m.levels.isEmpty {
            W95Group(name: "This computer") {
                VStack(spacing: 0) { ForEach(m.levels) { l in W95Level(title: l.title, value: l.value, who: "", meter: l.meter, go: l.go) } }.redacted(reason: m.vitals == nil ? .placeholder : [])
            }
        }
    }
    @ViewBuilder private func more(_ wide: Bool) -> some View {
        let all = WinTile.all(m)
        if !all.isEmpty {
            W95Group(name: "More about this computer") { VStack(spacing: 0) { ForEach(all) { x in fact(x) } } }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: wide ? 2 : 1), spacing: 12) {
                ForEach(all.filter { $0.chart != nil }) { x in
                    Button(action: x.go) { W95Group(name: x.title) { VStack(alignment: .leading, spacing: 8) { x.chart }.multilineTextAlignment(.leading).padding(.top, 4) } }.buttonStyle(PlainPress())
                }
            }
        }
    }
    private func fact(_ x: WinTile) -> some View {
        Button(action: x.go) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    // a long value takes a second line on its own side; the title keeps its words whole
                    HStack(spacing: 8) { Text(x.title).type(.body).layoutPriority(1); Spacer(minLength: 4); Text(x.value).type(.body).lineLimit(2).multilineTextAlignment(.trailing) }
                    if !x.detail.isEmpty && x.chart == nil { Text(x.detail).type(.footnote).fixedSize(horizontal: false, vertical: true) }
                }
                W95Glyph(.right)
            }
            .foregroundStyle(Color.black).multilineTextAlignment(.leading).padding(.vertical, 6).frame(minHeight: 44)
        }
        .buttonStyle(RowPress()).accessibilityElement(children: .combine)
    }
}

struct W95Heart: View {
    let m: HeartModel
    var body: some View {
        let wide = m.width > 720
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) { W95Pix("heart"); Text(m.sentence).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
            W95Group(name: "Right now") { now(wide).padding(.top, 4) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
                .accessibilityValue([m.health.map { "Health \($0) of 100" }, m.uptime.map { "On for \(Fmt.long($0))" }].compactMap { $0 }.joined(separator: ", "))
            if wide { HStack(alignment: .top, spacing: 14) { driving; VStack(alignment: .leading, spacing: 12) { rest } } } else { driving; rest }
        }
        .foregroundStyle(Color.black).padding(.horizontal, Skins.tokens.pad)
    }
    private func now(_ wide: Bool) -> some View {
        VStack(spacing: 3) {
            W95Scope(pulse: m.pulse, line: m.line(wide ? 180 : 150))
            if m.health != nil || m.uptime != nil {
                HStack(spacing: 3) {
                    if let h = m.health { W95Panel(text: "Health \(h) of 100", small: true) }
                    if let u = m.uptime { W95Panel(text: "On for \(Fmt.span(u))", small: true) }
                }
            }
        }
    }
    @ViewBuilder private var driving: some View {
        if !m.lines.isEmpty {
            W95Group(name: "What is driving it") { VStack(spacing: 0) { ForEach(m.lines) { l in W95Level(title: l.title, value: l.value, who: l.who, meter: l.meter, go: l.go) } } }
        }
    }
    @ViewBuilder private var rest: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            W95Group(name: h.count >= 55 ? "Last 90 seconds" : "Just now") {
                VStack(alignment: .leading, spacing: 4) {
                    SparkLine(values: h).stroke(W95.green, lineWidth: 1.5).padding(4).frame(height: 64).background { W95Bevel(.field, fill: .white) }.accessibilityHidden(true)
                    Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.footnote)
                }
                .padding(.top, 4)
            }
        }
        Toggle(isOn: m.awake) {
            VStack(alignment: .leading, spacing: 0) { Text("Keep Awake").type(.body); Text("So you can reach it from anywhere").type(.footnote) }
        }
        .disabled(!m.canAwake).padding(.horizontal, 4)
        Worn { s in if let x = s.heartExtra(m) { x } }
        ViewThatFits(in: .horizontal) { HStack(spacing: 6) { more }; VStack(spacing: 6) { more } }.buttonStyle(MainButton(kind: .soft)).frame(maxWidth: 480)
    }
    @ViewBuilder private var more: some View { Button("Health History", action: m.openHistory); Button("Temperatures", action: m.openHeat) }
}

// MARK: Free Up Space

struct W95Space: View {
    let m: SpaceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if m.loading && m.groups.isEmpty { Waiting("This takes a moment on a full disk.") } else { W95Drive(picked: m.picked) }
            if !m.groups.isEmpty { Text("Choose what to remove:").type(.body).foregroundStyle(Color.black).padding(.bottom, -7).accessibilityAddTraits(.isHeader) }
            WinSpaceList(m: m)
        }
        .padding(.horizontal, Skins.tokens.pad)
    }
}

private enum W95Kind { case used, ticked, free }
/// One square of the map, 13 points, with a point between it and the next.
private func w95Square(_ g: GraphicsContext, _ k: W95Kind, _ x: CGFloat, _ y: CGFloat) {
    let r = CGRect(x: x, y: y, width: 13, height: 13)
    switch k {
    case .used: g.fill(Path(r), with: .color(Palette.hex(0x008080)))
    case .free: g.fill(Path(r), with: .color(W95.shadow)); g.fill(Path(r.insetBy(dx: 1, dy: 1)), with: .color(.white))
    case .ticked:
        g.fill(Path(r), with: .color(W95.maroon))
        var p = Path()
        for i in 2..<11 { p.addRect(CGRect(x: x + CGFloat(i), y: y + CGFloat(12 - i), width: i < 10 ? 2 : 1, height: 1)) }
        g.fill(p, with: .color(Palette.hex(0xFFFF00)))
    }
}

/// The whole drive in squares: in use, ticked, and free. It shows how much, not where.
private struct W95Drive: View {
    let picked: Double
    @EnvironmentObject private var link: MacLink
    @State private var width: CGFloat = 0

    var body: some View { if let v = link.vitals, v.diskTotal > 0 { map(v) } }

    private func map(_ v: Vitals) -> some View {
        let gb = v.diskTotal / 1e9, used = v.diskTotal - v.diskFree, ticked = min(picked, used), step = Self.step(gb)
        let all = Int((gb / step).rounded(.up)), full = min(all, Int((used / 1e9 / step).rounded()))
        let red = ticked <= 0 ? 0 : min(max(1, Int((ticked / 1e9 / step).rounded())), max(1, full))
        let across = max(1, Int((width - 5) / 14)), down = (all + across - 1) / across, marks = Self.marks(full, red)
        return W95Group(name: "Storage, \(Fmt.bytes(v.diskTotal))") {
            VStack(alignment: .leading, spacing: 6) {
                Canvas { g, _ in
                    for i in 0..<all { w95Square(g, marks.contains(i) ? .ticked : i < full ? .used : .free, CGFloat(i % across * 14 + 3), CGFloat(i / across * 14 + 3)) }
                }
                .frame(height: width < 20 ? 100 : CGFloat(down) * 14 + 5)
                .background { W95Bevel(.field, fill: .white) }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .accessibilityElement().accessibilityLabel("Storage: \(Fmt.bytes(used - ticked)) in use, \(Fmt.bytes(ticked)) ticked, \(Fmt.bytes(v.diskFree)) free")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { keys(used - ticked, ticked, v.diskFree) }
                    VStack(alignment: .leading, spacing: 4) { keys(used - ticked, ticked, v.diskFree) }
                }
                Text("Each square is \(Int(step)) GB.").type(.footnote)
            }
            .padding(.top, 5)
        }
        .foregroundStyle(Color.black)
    }
    /// As many gigabytes a square as keeps the map in about ten rows.
    private static func step(_ gb: Double) -> Double { var n = 1.0; while gb / n > 260 { n *= 2 }; return n }
    /// Short runs spread over what's in use, always in the same places.
    private static func marks(_ full: Int, _ red: Int) -> Set<Int> {
        var out = Set<Int>(), k = 0
        while out.count < red && k < 5000 {
            let x = (Double(k / 3) * 0.61803 + 0.17).truncatingRemainder(dividingBy: 1), at = Int(x * Double(full)) + k % 3
            if at < full { out.insert(at) }
            k += 1
        }
        return out
    }
    @ViewBuilder private func keys(_ used: Double, _ ticked: Double, _ free: Double) -> some View {
        key(.used, "In use, \(Fmt.bytes(used))"); key(.ticked, "Ticked, \(Fmt.bytes(ticked))"); key(.free, "Free, \(Fmt.bytes(free))")
    }
    private func key(_ k: W95Kind, _ text: String) -> some View {
        HStack(spacing: 5) { Canvas { g, _ in w95Square(g, k, 0, 0) }.frame(width: 13, height: 13).accessibilityHidden(true); Text(text).type(.footnote).lineLimit(1).fixedSize() }
    }
}

// MARK: Apps

struct W95Apps: View {
    let m: AppsModel
    var body: some View {
        WinApps(m: m) { byMemory, sort in
            HStack(spacing: 0) {
                name("App", sorted: false, trailing: false).background { W95Bevel(.button) }
                head("Processor", !byMemory) { sort(false) }
                head("Memory", byMemory) { sort(true) }
            }
        } cell: { a, on in
            HStack(spacing: 6) {
                W95Pix(a.system == true ? "computer" : "apps", 16)
                Text(a.name).type(.body).lineLimit(1).foregroundStyle(on ? Color.white : Color.black).padding(.horizontal, 3).padding(.vertical, 1).background { if on { W95Chosen() } }
                Spacer(minLength: 4)
                Text(Fmt.pct(a.cpu)).type(.body).lineLimit(1).fixedSize().frame(width: 70, alignment: .trailing)
                Text(Fmt.mem(a.memory)).type(.body).lineLimit(1).fixedSize().frame(width: 82, alignment: .trailing)
            }
            .foregroundStyle(Color.black).padding(.horizontal, 8).frame(minHeight: 44)
        }
    }
    /// A column's name is a button: press it to sort by it.
    private func head(_ t: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { name(t, sorted: on, trailing: true) }.buttonStyle(W95Press()).frame(width: 92).accessibilityLabel("Sort by \(t)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func name(_ t: String, sorted: Bool, trailing: Bool) -> some View {
        HStack(spacing: 4) { Text(t).type(.footnote).lineLimit(1); if sorted { W95Glyph(.down, dot: 1).foregroundStyle(W95.shadow) } }
            .foregroundStyle(Color.black).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading).frame(height: 34)
    }
}

// MARK: Tools

/// One long list with a gray heading for each group. The tabs are places in it, and the raised one follows you down.
struct W95Tools: View {
    let m: ToolsModel
    @State private var here = ""
    @State private var jump: String?
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var tall

    var body: some View {
        // big letters or a phone on its side: no room for a window in a window, so the page itself scrolls
        if size >= .xxLarge || tall == .compact {
            VStack(alignment: .leading, spacing: 10) {
                top
                if let f = m.found { found(f) } else { VStack(spacing: 0) { ForEach(m.groups) { g in head(g.name); lines(g.items) }; foot }.modifier(Carded()) }
            }
            .padding(.horizontal, Skins.tokens.pad)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                top.padding(.bottom, 10)
                if let f = m.found { ScrollView { found(f) } } else { tabs.zIndex(1); sheet }
            }
            .padding(.horizontal, Skins.tokens.pad).padding(.top, 9).padding(.bottom, 5).modifier(WinFill())
        }
    }

    private var sheet: some View {
        WinShelves(m: m, here: $here, jump: $jump) { EmptyView() } head: { head($0) } line: { lines($0) } foot: { foot }
            .padding(2).background { W95Bevel(.field, fill: .white) }.padding(8).background { W95Bevel(.button) }.padding(.top, -2)
    }
    private var top: some View {
        VStack(spacing: 8) {
            SearchBox("Find a tool", text: m.query)
            if m.found == nil && !m.pinned.isEmpty {
                WinFour(m.pinned, gap: 4) { t in ToolOpen(t, plain: true) { W95RoundLabel(title: t.title, icon: t.icon).background { W95Face(on: t.on) } } }
            }
        }
    }
    private func found(_ f: [ToolsModel.Item]) -> some View {
        VStack(spacing: 0) {
            if f.isEmpty { Text("No tool called that. Try what you want to do, like “sign” or “slow”.").type(.body).multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity) }
            ForEach(f) { t in line(t, t.what) }
        }
        .foregroundStyle(Color.black).modifier(Carded())
    }
    private func line(_ t: ToolsModel.Item, _ words: String) -> some View {
        ToolOpen(t, plain: true) { W95ToolLine(title: t.title, line: words, icon: t.icon, on: t.on) }
            .background(Color.white).padding(.bottom, 1).background(W95.face)
    }
    private func lines(_ items: [ToolsModel.Item]) -> some View { ForEach(items) { t in line(t, t.brief) } }
    private func head(_ name: String) -> some View {
        Text(name).type(.headline).foregroundStyle(Color.black).padding(.horizontal, 8).padding(.vertical, 3).frame(maxWidth: .infinity, minHeight: 27, alignment: .leading)
            .background { W95Bevel(.button) }.accessibilityAddTraits(.isHeader)
    }
    private var foot: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let n = m.note { Text(n).type(.footnote).fixedSize(horizontal: false, vertical: true) }
            Button("Choose the Four Buttons...", action: m.editPins).buttonStyle(MainButton(kind: .soft))
        }
        .foregroundStyle(Color.black).padding(8).background(W95.face)
    }

    private var tabs: some View {
        let now = here.isEmpty ? m.groups.first?.name ?? "" : here
        return WinSpread { ForEach(m.groups) { g in tab(g.name, g.name == now) } }.frame(height: 47).padding(.horizontal, 2)
    }
    private func tab(_ name: String, _ on: Bool) -> some View {
        Button { jump = name } label: {
            Text(name).font(W95.font(13, bold: on)).foregroundStyle(Color.black).lineLimit(1).fixedSize().padding(.horizontal, 3)
                .frame(maxWidth: .infinity).frame(height: on ? 47 : 42).background { W95Tab() }.contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).zIndex(on ? 1 : 0).accessibilityAddTraits(on ? .isSelected : [])
    }
}
private struct W95Tab: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, tall = max(0, h - 2)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(W95.face).frame(width: max(0, w - 2), height: max(0, h - 1)).offset(x: 1, y: 1)
                Rectangle().fill(Color.white).frame(width: max(0, w - 4), height: 1).offset(x: 2)
                Rectangle().fill(Color.white).frame(width: 1, height: 1).offset(x: 1, y: 1)
                Rectangle().fill(Color.white).frame(width: 1, height: tall).offset(y: 2)
                Rectangle().fill(W95.shadow).frame(width: 1, height: tall).offset(x: w - 2, y: 2)
                Rectangle().fill(Color.black).frame(width: 1, height: 1).offset(x: w - 2, y: 1)
                Rectangle().fill(Color.black).frame(width: 1, height: tall).offset(x: w - 1, y: 2)
            }
        }
        .accessibilityHidden(true)
    }
}
