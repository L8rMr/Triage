import SwiftUI

/// A group starts with a line of ink and its name.
private struct Named: View {
    let title: String
    init(_ t: String) { title = t }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            UlmLine()
            Text(Ulm.small(title)).type(.headline).foregroundStyle(Skins.tokens.ink).accessibilityLabel(title).accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
/// A reading: its name, its value, the arrow, and a row of holes.
private struct Reading: View {
    let key: String
    let title: String, value: String, meter: Meter
    var who = ""
    let go: () -> Void
    var body: some View {
        let t = Skins.tokens, hot = meter.tone == .busy || meter.tone == .warn, name = Text(Ulm.small(title)).type(.headline), says = Text(value).type(.subheadline.weight(hot ? .bold : .regular).monospacedDigit())
        Button(action: go) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { name; Spacer(minLength: 0); says }.lineLimit(1)
                        VStack(alignment: .leading, spacing: 2) { name; says }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    UlmGlyph("forward", 15)
                }
                UlmHoleRow(fraction: meter.fraction, mark: meter.mark)
                if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(t.dim).multilineTextAlignment(.leading) }
            }
            .foregroundStyle(t.ink).padding(.vertical, 11)
        }
        .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}
private struct Readings: View {
    let lines: [Reading]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(lines, id: \.key) { l in
                l
                if l.key != lines.last?.key { Rectangle().fill(Skins.tokens.line).frame(height: 1).accessibilityHidden(true) }
            }
        }
    }
}

// MARK: - Home

struct UlmHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let t = Skins.tokens, wide = m.width > 720
        VStack(alignment: .leading, spacing: 0) {
            if custom.shown("home.heart") {
                UlmGlass(r: m.pulse) { m.line(wide ? 110 : 80).ulmPaper() }.contentShape(Rectangle()).onTapGesture(perform: m.openHeart).padding(.bottom, 14)
            }
            Text(m.greeting).type(.subheadline).foregroundStyle(t.dim)
            Text(m.sentence).type(.largeTitle).tracking(-0.2).foregroundStyle(t.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 2).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10) { m.news }
            ForEach(m.needs) { n in Worn { $0.need(n) }.padding(.top, 14) }
            keys.padding(.top, 18)
            levels.padding(.top, 18).redacted(reason: m.vitals == nil ? .placeholder : [])
            Worn { s in if let x = s.homeExtra(m) { x } }
            if !m.tiles.isEmpty {
                Named("More about this computer").padding(.top, 22)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24, alignment: .top), count: wide ? 2 : 1), spacing: 20) { ForEach(m.tiles) { tile($0) } }.padding(.top, 14)
            }
        }
        .padding(.horizontal, 16)
    }

    private var keys: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: size >= .accessibility1 ? 2 : 4), spacing: 12) {
            ForEach(m.actions) { a in Button(action: a.go) { UlmTool(id: a.icon, title: a.title) }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine) }
        }
        .frame(maxWidth: 560)
    }

    @ViewBuilder private var levels: some View {
        if size >= .xxLarge {
            VStack(spacing: 0) { UlmLine(); Readings(lines: m.levels.map { l in Reading(key: l.id, title: l.title, value: l.value, meter: l.meter, go: l.go) }) }
        } else if !m.levels.isEmpty {
            HStack(alignment: .top, spacing: 17) {
                ForEach(m.levels) { l in Button(action: l.go) { square(l) }.buttonStyle(PlainPress()).accessibilityElement(children: .ignore).accessibilityLabel("\(l.title), \(l.value)").accessibilityAddTraits(.isButton) }
                ForEach(m.levels.count..<max(3, m.levels.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
            .frame(maxWidth: 640)
        }
    }

    /// A square of holes: a hundredth each, and for memory one for every gigabyte while they can still be counted.
    private func square(_ l: HomeModel.Level) -> some View {
        let t = Skins.tokens, g = 1_073_741_824.0, v = m.vitals
        let gigs = l.id == "memory" ? Int(((v?.memTotal ?? 0) / g).rounded()) : 0
        let shapes: [Int: (Int, Int)] = [8: (4, 2), 16: (4, 4), 18: (6, 3), 24: (6, 4), 32: (8, 4), 36: (6, 6), 48: (8, 6), 64: (8, 8)]
        let grid = shapes[gigs] ?? (10, 10)
        var a = l.value, b = ""
        if let v, l.id == "storage" { a = "\(Fmt.bytes(v.diskFree)) free"; b = "of \(Fmt.bytes(v.diskTotal))" }
        else if let v, gigs > 0 { a = "\(Int((v.memUsed / g).rounded())) GB used"; b = "of \(gigs) GB" }
        else if let c = l.value.range(of: ", ") { a = "\(l.value[..<c.lowerBound]) left"; b = String(l.value[c.upperBound...]) }
        return VStack(alignment: .leading, spacing: 0) {
            UlmLine()
            Text(Ulm.small(l.title)).type(.headline).padding(.top, 11).padding(.bottom, 8)
            UlmHoles(across: grid.0, rows: grid.1, filled: l.meter.fraction * Double(grid.0 * grid.1))
            Text(a).type(.footnote).padding(.top, 9)
            if !b.isEmpty { Text(b).type(.footnote).foregroundStyle(t.dim) }
        }
        .lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(t.ink).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }

    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text(Ulm.small(x.title)).type(.headline); Spacer(minLength: 0); UlmGlyph("forward", 15) }
                x.content
                Rectangle().fill(Skins.tokens.line).frame(height: 1).padding(.top, 10).accessibilityHidden(true)
            }
            .foregroundStyle(Skins.tokens.ink).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress())
    }
}

// MARK: - Heart

struct UlmHeart: View {
    let m: HeartModel
    var body: some View {
        let t = Skins.tokens, wide = m.width > 720
        VStack(alignment: .leading, spacing: 0) {
            UlmGlass(r: m.pulse) { EmptyView() }.accessibilityElement(children: .ignore)
                .accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
            Text(m.sentence).type(.largeTitle).tracking(-0.2).foregroundStyle(t.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 16).padding(.bottom, 12).accessibilityAddTraits(.isHeader)
            m.line(wide ? 200 : 176).ulmPaper().accessibilityHidden(true)
            Text("One wide square is a fifth of a second.").type(.footnote).foregroundStyle(t.dim).padding(.top, 8)
            if !facts.isEmpty { Text(facts).type(.footnote).foregroundStyle(t.dim).fixedSize(horizontal: false, vertical: true) }
            Group {
                if wide { HStack(alignment: .top, spacing: 24) { driving; VStack(alignment: .leading, spacing: 22) { lately; awake } } }
                else { VStack(alignment: .leading, spacing: 22) { driving; lately; awake } }
            }
            .padding(.top, 22)
            Worn { s in if let x = s.heartExtra(m) { x } }
            VStack(alignment: .leading, spacing: 4) {
                Button(action: m.openHistory) { UlmBeside(dome: .black, glyph: "history") { Text("Health History").type(.body) } }
                Button(action: m.openHeat) { UlmBeside(dome: .black, glyph: "sensors") { Text("Temperatures").type(.body) } }
            }
            .buttonStyle(PlainPress()).padding(.top, 16)
        }
        .padding(.horizontal, 16)
    }

    private var facts: String { [m.health.map { "Health \($0) of 100." }, m.uptime.map { "On for \(Fmt.long($0))." }].compactMap { $0 }.joined(separator: " ") }

    @ViewBuilder private var driving: some View {
        if !m.lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Named("What's driving it")
                Readings(lines: m.lines.map { l in Reading(key: l.id, title: l.title, value: l.value, meter: l.meter, who: l.who, go: l.go) })
            }
        }
    }
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            VStack(alignment: .leading, spacing: 10) {
                Named(h.count >= 55 ? "Last 90 seconds" : "Just now")
                SparkLine(values: h).stroke(Ulm.pen, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)).padding(.vertical, 10).padding(.horizontal, 6).frame(height: 64).ulmPaper().accessibilityHidden(true)
                Text("Between \(Int(low.rounded())) and \(Int(high.rounded())) bpm").type(.footnote).foregroundStyle(Skins.tokens.dim)
            }
        }
    }
    private var awake: some View {
        VStack(spacing: 0) {
            UlmLine()
            Toggle(isOn: m.awake) {
                VStack(alignment: .leading, spacing: 1) { Text("Keep Awake"); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(Skins.tokens.dim) }
            }
            .disabled(!m.canAwake).padding(.vertical, 8)
        }
    }
}

// MARK: - Tools

struct UlmTools: View {
    let m: ToolsModel
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.horizontalSizeClass) private var hsc
    var body: some View {
        let t = Skins.tokens
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Find a tool", text: m.query).frame(maxWidth: 560)
            if let found = m.found {
                VStack(spacing: 0) {
                    UlmLine()
                    if found.isEmpty { EmptyNote("search", "No tool is called that.", "Try what you want to do, like “sign” or “slow”.") }
                    ForEach(found) { x in ToolOpen(x) { GoRow(icon: x.icon, title: x.title, detail: x.what) }.modifier(Placed(first: x.id == found.first?.id, last: x.id == found.last?.id)) }
                }
                .padding(.top, 16)
            } else {
                UlmLine().padding(.top, 14)
                HStack {
                    Text("pinned").type(.headline).accessibilityLabel("Pinned").accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: m.editPins) { Text("edit").type(.subheadline).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle()) }.buttonStyle(PlainPress()).accessibilityLabel("Edit the pinned tools")
                }
                .foregroundStyle(t.ink).padding(.vertical, -4)
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.subheadline).foregroundStyle(t.dim) } else { keys(m.pinned) }
                ForEach(m.groups) { g in
                    Named(g.name).padding(.top, 16).padding(.bottom, 10)
                    keys(g.items)
                }
                if let n = m.note { Text(n).type(.footnote).foregroundStyle(t.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
            }
        }
        .padding(.horizontal, 16)
    }
    private func keys(_ items: [ToolsModel.Item]) -> some View {
        let across = hsc == .regular ? 8 : size >= .accessibility1 ? 2 : size >= .xxLarge ? 3 : 4
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: across), spacing: 12) {
            ForEach(items) { x in ToolOpen(x, plain: true) { UlmTool(id: x.icon, title: x.id == "awake" ? "\(x.title), \(x.brief.lowercased())" : x.title) } }
        }
    }
}
