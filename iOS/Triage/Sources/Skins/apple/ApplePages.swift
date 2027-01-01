import SwiftUI
import Charts

/// "Make room" is "Make Room" in a heading of this kind. Small words stay small.
func eraCapitals(_ s: String) -> String {
    let small: Set<String> = ["a", "an", "and", "at", "by", "for", "in", "of", "on", "or", "the", "to", "with"]
    let w = s.split(separator: " ").map(String.init)
    return w.indices.map { i in i > 0 && i < w.count - 1 && small.contains(w[i]) ? w[i] : w[i].prefix(1).uppercased() + w[i].dropFirst() }.joined(separator: " ")
}

// MARK: - Home

struct AppleHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let wide = m.width > 720, beside = m.width > 840       // beside: only on a big screen, or a tall tile leaves a hole under the levels
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(m.greeting).type(.subheadline).foregroundStyle(Color.quiet)
                Text(m.sentence).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 12) { ForEach(m.needs) { n in Worn { $0.need(n) } }; m.news }.padding(.horizontal, 16).padding(.top, m.needs.isEmpty ? 6 : 14)
            if custom.shown("home.heart") { heart }
            actions.padding(.horizontal, 16).padding(.top, 14)
            if beside { HStack(alignment: .top, spacing: 16) { levels; if let x = m.tiles.first { tile(x) } }.padding(16) } else { levels.padding(16) }
            more(wide)
        }
        .foregroundStyle(Color.ink)
    }

    private var heart: some View {
        VStack(alignment: .leading, spacing: 8) {
            m.line(84)
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(m.pulse.live ? m.pulse.word : "No signal").type(.headline)
                if m.pulse.live { Text("\(m.pulse.number) bpm").type(.body.monospacedDigit()).foregroundStyle(Color.quiet) }
            }
            .padding(.horizontal, 16).accessibilityHidden(true)
        }
        .modifier(AppleBig())
    }

    private var actions: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: type >= .accessibility1 ? 2 : 4), spacing: 8) {
            ForEach(m.actions) { a in
                Button(action: a.go) { Worn { $0.round(RoundLook(title: a.title, icon: a.icon)) } }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: 560)
    }

    @ViewBuilder private var levels: some View {
        if !m.levels.isEmpty {
            VStack(spacing: 0) {
                ForEach(m.levels) { l in
                    Button(action: l.go) { LevelRow(title: l.title, value: l.value, meter: l.meter) }.buttonStyle(RowPress())
                        .modifier(Placed(first: l.id == m.levels.first?.id, last: l.id == m.levels.last?.id))
                }
            }
            .modifier(Carded()).redacted(reason: m.vitals == nil ? .placeholder : [])
        }
    }

    @ViewBuilder private func more(_ wide: Bool) -> some View {
        let rest = m.width > 840 ? Array(m.tiles.dropFirst()) : m.tiles
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                GroupLabel("More about this computer")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: wide ? 2 : 1), spacing: 12) { ForEach(rest) { tile($0) } }
            }
            .padding(.horizontal, 16).padding(.top, 4)
        }
    }

    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(eraCapitals(x.title)).type(.headline).multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    if x.id == "screentime", let g = m.glance { Text(Fmt.span(g.todayTotal)).type(.body.monospacedDigit()).foregroundStyle(Color.quiet) }
                    Icon("forward").type(.footnote).foregroundStyle(Color.hint)
                }
                if x.id == "screentime", let g = m.glance { AppleTime(g: g) } else { x.content }
            }
            .multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity, alignment: .topLeading).modifier(Carded())
        }
        .buttonStyle(PlainPress())
    }
}

/// Screen time: a gray bar for each app, and the week under them.
private struct AppleTime: View {
    let g: Glance
    var body: some View {
        let t = Skins.tokens, gray = Kit.of("apple").color("meter") ?? t.dim, top = max(g.today.map(\.secs).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(g.today.prefix(4)) { a in
                    GridRow {
                        Text(a.name).lineLimit(1).frame(maxWidth: 120, alignment: .leading)
                        GeometryReader { r in RoundedRectangle(cornerRadius: 4, style: .continuous).fill(gray).frame(width: max(4, r.size.width * CGFloat(a.secs / top))) }.frame(height: 14)
                        Text(Fmt.span(a.secs)).monospacedDigit().foregroundStyle(t.dim).gridColumnAlignment(.trailing)
                    }
                }
            }
            .type(.subheadline)
            Chart(g.week) { d in
                BarMark(x: .value("Day", d.label), y: .value("Hours", d.secs / 3600), width: .ratio(0.55)).foregroundStyle(d.label == "Today" ? gray : t.track).cornerRadius(4)
            }
            .chartYAxis(.hidden).chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(t.dim) } }.frame(height: 74)
        }
    }
}

// MARK: - Tools

struct AppleTools: View {
    let m: ToolsModel
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.pageWidth) private var across

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Search tools", text: m.query)
            if let found = m.found {
                if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").modifier(Carded()).padding(.top, 18) }
                else { list(found, whole: true).padding(.top, 18) }
            } else {
                HStack { GroupLabel("Pinned"); Button("Edit", action: m.editPins).buttonStyle(.word).padding(.trailing, 16) }.padding(.top, 6)
                pins
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: type < .accessibility1 ? across.columns(of: 270, 1, 2) : 1), spacing: 22) {
                    ForEach(m.groups) { g in VStack(alignment: .leading, spacing: 8) { GroupLabel(g.name); list(g.items, whole: false) } }
                }
                .padding(.top, 20)
                if let n = m.note { Text(n).type(.caption).foregroundStyle(Color.quiet).padding(.horizontal, 16).padding(.top, 14) }
            }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var pins: some View {
        if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.subheadline).foregroundStyle(Color.quiet).padding(.horizontal, 16) } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: type >= .accessibility1 ? 2 : 4), spacing: 8) {
                ForEach(m.pinned) { x in ToolOpen(x, plain: true) { Worn { $0.round(RoundLook(title: x.title, icon: x.icon, on: x.on, pinned: true)) } } }
            }
            .frame(maxWidth: 560)
        }
    }
    private func list(_ items: [ToolsModel.Item], whole: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { x in
                ToolOpen(x, plain: true) { row(x, whole) }
                    .overlay(alignment: .bottom) { if x.id != items.last?.id { AppleRule().padding(.leading, 54).padding(.trailing, 16) } }
            }
        }
        .modifier(Carded())
    }
    private func row(_ x: ToolsModel.Item, _ whole: Bool) -> some View {
        let line = whole ? x.what : x.brief
        return HStack(spacing: 12) {
            Icon(x.icon, on: x.on).type(.title3.weight(.regular)).frame(width: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(x.title).type(.body).foregroundStyle(Color.ink)
                if !line.isEmpty { Text(line).type(.footnote).foregroundStyle(x.on ? Color.phosphor : Color.quiet) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Icon("forward").type(.footnote).foregroundStyle(Color.hint)
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 60).contentShape(Rectangle())
    }
}
