import SwiftUI

// Words begin 15 in; lines and keys reach 8 from the edge.

/// The keys over the page keys: they stay at the bottom of the screen while the page moves under them.
private struct Docked: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 8).padding(.vertical, 8).background(Phos.glass)
            .visualEffect { c, p in
                let seen = p.bounds(of: .scrollView(axis: .vertical))
                return c.offset(y: seen.map { $0.maxY - p.size.height } ?? 0)
            }
            .zIndex(1)
    }
}
/// At least as tall as the screen's own part of the page, so the keys at the bottom are always inside it.
private struct Tall: ViewModifier {
    @State private var room: CGFloat = 0
    func body(content: Content) -> some View {
        content.frame(minHeight: max(room - 34, 0), alignment: .top)
            .background(alignment: .top) {
                Color.clear.containerRelativeFrame(.vertical).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }.allowsHitTesting(false)
            }
    }
}

/// A reading: a name at the left, a value at the right, the arrow, and a bar. On more lines when large letters need them.
private struct Reading: View {
    let title: String, value: String, meter: Meter
    var who = ""
    let go: () -> Void
    var body: some View {
        let hot = meter.tone == .busy || meter.tone == .warn, says = Phos.reading(value, hot: hot)
        Button(action: go) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { Text(title); Spacer(minLength: 0); says }.lineLimit(1)
                        VStack(alignment: .leading, spacing: 0) { Text(title); says }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    PhosArrow().foregroundStyle(Phos.half)
                }
                .foregroundStyle(Phos.normal)
                PhosBar(fraction: meter.fraction, ink: hot ? Phos.bold : Phos.normal, mark: meter.mark)
                if !who.isEmpty { Text(who).foregroundStyle(Phos.half).multilineTextAlignment(.leading) }
            }
            .type(.body)
        }
        .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}

// MARK: - Home

struct PhosHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    /// The rest is the next page, as a terminal would do it.
    @State private var more = false
    var body: some View {
        let wide = m.width > 720
        VStack(alignment: .leading, spacing: 0) {
            if more && !wide { rest } else { first(wide) }
            Spacer(minLength: 8)
            PhosKeys(weights: m.actions.map { _ in 1 }) {
                ForEach(m.actions) { a in
                    Button(action: a.go) { PhosKey(enabled: a.enabled, edge: Phos.normal, least: 60) { PhosWords(a.title) } }.buttonStyle(PlainPress()).disabled(!a.enabled)
                }
            }
            .modifier(Docked()).padding(.bottom, -28)
        }
        .type(.body).modifier(Tall())
    }

    @ViewBuilder private func first(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(m.greeting).foregroundStyle(Phos.half)
            Text(m.sentence).type(.largeTitle).foregroundStyle(Phos.bold).fixedSize(horizontal: false, vertical: true).phosGlow().accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) { m.news }
        }
        .padding(.horizontal, 15)
        if !m.needs.isEmpty {
            VStack(spacing: 4) { ForEach(m.needs) { n in Worn { $0.need(n) } } }.padding(.horizontal, 8).padding(.top, 10)
        }
        if custom.shown("home.heart") {
            m.line(112).padding(.top, 8)
            Button(action: m.openHeart) { heart }.buttonStyle(PlainPress()).accessibilityHidden(true)
        }
        VStack(spacing: 12) { ForEach(m.levels) { l in Reading(title: l.title, value: l.value, meter: l.meter, go: l.go) } }
            .redacted(reason: m.vitals == nil ? .placeholder : []).padding(.horizontal, 15).padding(.top, 10)
        if wide {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 14) { ForEach(m.tiles) { tile($0) } }.padding(.horizontal, 12).padding(.top, 18)
        } else if !m.tiles.isEmpty {
            VStack(spacing: 0) {
                PhosRule()
                Button { more = true } label: {
                    HStack { Text("More about this computer"); Spacer(minLength: 0); PhosArrow() }.foregroundStyle(Phos.normal).frame(minHeight: 50)
                }
                .buttonStyle(RowPress()).padding(.horizontal, 7)
                PhosRule()
            }
            .padding(.horizontal, 8).padding(.top, 14)
        }
    }

    /// "78" twice the size, "bpm" dim, and the word bright.
    private var heart: some View {
        HStack(alignment: .lastTextBaseline, spacing: 10) {
            Text(m.pulse.number).type(.largeTitle).foregroundStyle(Phos.bold)
            if m.pulse.live { Text("bpm").foregroundStyle(Phos.half) }
            Text(m.pulse.word).foregroundStyle(Phos.bold)
            Spacer(minLength: 0)
            Text("Open Heart").foregroundStyle(Phos.normal)
            PhosArrow().foregroundStyle(Phos.normal)
        }
        .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 15).contentShape(Rectangle())
    }

    private var rest: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { more = false } label: {
                HStack(spacing: 10) { Text("<").foregroundStyle(Phos.half); Text("More about this computer").foregroundStyle(Phos.bold); Spacer(minLength: 0) }.frame(minHeight: 44)
            }
            .buttonStyle(RowPress()).padding(.horizontal, 3).accessibilityLabel("Back to Home")
            ForEach(m.tiles) { tile($0) }
        }
        .padding(.horizontal, 12)
    }
    private func tile(_ x: HomeModel.Tile) -> some View {
        let inside = VStack(alignment: .leading, spacing: 4) { x.content }.multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 13).padding(.bottom, 4)
        return Button(action: x.go) { PhosGroup(title: AnyView(Text(x.title)), content: AnyView(inside)) }.buttonStyle(PlainPress())
    }
}

// MARK: - Heart

struct PhosHeart: View {
    let m: HeartModel
    var body: some View {
        let wide = m.width > 720, tall: CGFloat = wide ? 150 : 124
        VStack(alignment: .leading, spacing: 14) {
            // the trace, a line, and the number three times the size, as on the ward
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    m.line(tall).accessibilityHidden(true)
                    Rectangle().fill(Phos.half).frame(width: 2)
                    number
                }
                .frame(height: tall)
                PhosRule(strong: true)
            }
            .padding(.horizontal, 8)
            VStack(alignment: .leading, spacing: 0) {
                Text(m.pulse.word).type(.largeTitle).foregroundStyle(Phos.bold).phosGlow().accessibilityAddTraits(.isHeader)
                Text(m.sentence).foregroundStyle(Phos.normal)
                if !facts.isEmpty { Text(facts).foregroundStyle(Phos.half) }
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 15)
            Group {
                if wide { HStack(alignment: .top, spacing: 10) { driving; VStack(spacing: 14) { lately; awake } } } else { driving; lately; awake }
                PhosKeys(weights: [1, 1]) {
                    Button(action: m.openHistory) { PhosKey(edge: Phos.normal, least: 60) { PhosWords("Health History") } }
                    Button(action: m.openHeat) { PhosKey(edge: Phos.normal, least: 60) { Text("Temperatures").lineLimit(1).minimumScaleFactor(0.6) } }
                }
                .buttonStyle(PlainPress())
            }
            .padding(.horizontal, 12)
            Worn { s in if let x = s.heartExtra(m) { x } }
        }
        .type(.body)
    }

    private var number: some View {
        VStack(spacing: -6) {
            Text(m.pulse.number).modifier(BigFigure(size: 75)).foregroundStyle(Phos.bold).lineLimit(1)
            Text("bpm").foregroundStyle(Phos.half)
        }
        .frame(minWidth: 62).fixedSize().accessibilityElement(children: .ignore)
        .accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
    }
    private var facts: String { [m.health.map { "Health \($0) of 100." }, m.uptime.map { "On for \(Fmt.long($0))." }].compactMap { $0 }.joined(separator: " ") }

    @ViewBuilder private var driving: some View {
        if !m.lines.isEmpty {
            PhosGroup(title: AnyView(Text("What's driving it")), content: AnyView(VStack(spacing: 12) {
                ForEach(m.lines) { l in Reading(title: l.title, value: l.value, meter: l.meter, who: l.who, go: l.go) }
            }
            .padding(.horizontal, 13).padding(.vertical, 5)))
        }
    }
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            PhosGroup(title: AnyView(Text(h.count >= 55 ? "Last 90 seconds" : "Just now")), content: AnyView(VStack(alignment: .leading, spacing: 4) {
                Columns(values: h).frame(height: 66)
                PhosRule()
                Text("Between \(Int(low.rounded())) and \(Int(high.rounded())) bpm").foregroundStyle(Phos.half)
            }
            .padding(.horizontal, 13).padding(.top, 4)))
        }
    }
    private var awake: some View {
        PhosGroup(content: AnyView(Toggle(isOn: m.awake) {
            VStack(alignment: .leading, spacing: 0) { Text("Keep Awake").foregroundStyle(Phos.normal); Text("Reach it from anywhere").foregroundStyle(Phos.half) }
        }
        .disabled(!m.canAwake).padding(.horizontal, 13).padding(.vertical, 2)))
    }
}

/// Columns eight wide on the cell, in steps of two. The highest and the latest are bright.
private struct Columns: View {
    let values: [Double]
    var body: some View {
        Canvas { g, box in
            let n = max(1, Int(box.width / 10)), top = max(120, values.max() ?? 120), step = box.width / CGFloat(n)
            let v = (0..<n).map { i -> Double in
                let a = min(i * values.count / n, values.count - 1), b = min(max(a + 1, (i + 1) * values.count / n), values.count)
                return values[a..<b].max() ?? 0
            }
            let peak = v.indices.max { v[$0] < v[$1] }
            for (i, x) in v.enumerated() {
                let part = CGFloat((x - 40) / (top - 40)), h = max(2, (box.height * part / 2).rounded() * 2)
                let r = CGRect(x: CGFloat(i) * step + 1, y: box.height - h, width: step - 2, height: h)
                g.fill(Path(r), with: .color(i == peak || i == n - 1 ? Phos.bold : Phos.normal))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Tools

struct PhosTools: View {
    let m: ToolsModel
    @AppStorage("phosphor.tools") private var at = 0
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.wideShell) private var wide
    @Environment(\.pageWidth) private var across
    var body: some View {
        let group = at >= 0 && at < m.groups.count ? m.groups[at] : m.groups.first, usual = size <= .large
        VStack(alignment: .leading, spacing: 0) {
            // the field sits on the title's own line, where the title is the usual size
            SearchBox("Find a tool", text: m.query).padding(.leading, usual ? 126 : 12).padding(.trailing, 8).padding(.top, usual ? -60 : 0)
            if let found = m.found {
                if found.isEmpty { EmptyNote("search", "No tool is called that.", "Try what you want to do, like “sign” or “slow”.").padding(.horizontal, 15).padding(.top, 14) }
                Rows(items: found, whole: true).padding(.top, 10)
            } else {
                pinned(usual)
                if wide { all(across.columns(of: 270, 1, 2)) } else if let group {
                    HStack { heading(group.name); Spacer(minLength: 0); Text(group.items.count == 1 ? "1 tool" : "\(group.items.count) tools") }.foregroundStyle(Phos.half).padding(.horizontal, 15).padding(.top, 12)
                    PhosRule(strong: true).padding(.horizontal, 8).padding(.top, 1)
                    Rows(items: group.items)
                }
                if let n = m.note { Text(n).foregroundStyle(Phos.half).fixedSize(horizontal: false, vertical: true).padding(15) }
                if !wide, m.groups.count > 1 {
                    Spacer(minLength: 8)
                    PhosKeys(weights: m.groups.map { PhosWords.weight($0.name) }) {
                        ForEach(m.groups.indices, id: \.self) { i in
                            let on = m.groups[i].id == group?.id
                            Button { at = i } label: { PhosKey(lit: on, edge: Phos.normal, least: 60) { PhosWords(m.groups[i].name) } }
                                .buttonStyle(PlainPress()).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .modifier(Docked()).padding(.bottom, -28)
                }
            }
        }
        .type(.body).modifier(Tall())
    }
    private func heading(_ t: String) -> some View { Text(t.uppercased()).accessibilityLabel(t).accessibilityAddTraits(.isHeader) }

    @ViewBuilder private func pinned(_ usual: Bool) -> some View {
        HStack(spacing: 6) {
            heading("Pinned")
            Spacer(minLength: 0)
            if usual { Text(m.pinned.isEmpty ? "Hold a tool to pin it" : "Hold a tool, or") }
            Button("Edit", action: m.editPins).buttonStyle(.word)
        }
        .foregroundStyle(Phos.half).padding(.leading, 15).padding(.trailing, 11).padding(.bottom, -6)
        if !m.pinned.isEmpty {
            PhosKeys(weights: m.pinned.map { PhosWords.weight($0.title) }) {
                ForEach(m.pinned) { x in ToolOpen(x, plain: true) { PhosKey(lit: x.on, edge: Phos.normal, least: 56) { PhosWords(x.title) } } }
            }
            .padding(.horizontal, 8)
        }
    }
    /// All four at once beside a sidebar: in two columns where there's room.
    private func all(_ columns: Int) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(0..<columns, id: \.self) { side in
                VStack(spacing: 14) {
                    ForEach(m.groups.indices.filter { $0 % columns == side }, id: \.self) { i in
                        PhosGroup(title: AnyView(Text(m.groups[i].name)), content: AnyView(Rows(items: m.groups[i].items)))
                    }
                }
            }
        }
        .padding(.horizontal, 12).padding(.top, 14)
    }
}

/// Numbered rows, with a rule between them that begins where the names do.
private struct Rows: View {
    let items: [ToolsModel.Item]
    var whole = false
    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                if i > 0 { PhosRule().padding(.leading, 45).padding(.trailing, 8) }
                ToolOpen(items[i]) { row(i, items[i]) }.padding(.leading, 15).padding(.trailing, 11)
            }
        }
    }
    private func row(_ i: Int, _ x: ToolsModel.Item) -> some View {
        let line = whole ? x.what : x.brief
        return HStack(alignment: .top, spacing: 0) {
            Text("\(i + 1)").foregroundStyle(Phos.bold).fixedSize().frame(width: 30, alignment: .leading).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: -2) {
                Text(x.title).foregroundStyle(Phos.normal)
                if !line.isEmpty { Text(line).foregroundStyle(x.on ? Phos.bold : Phos.half) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            PhosArrow().foregroundStyle(Phos.half).frame(maxHeight: .infinity)
        }
        .type(.body).fixedSize(horizontal: false, vertical: true).padding(.vertical, 2).frame(minHeight: 52)
    }
}
