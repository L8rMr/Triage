import SwiftUI

/// The display set into the page: the trace on top, its word and number below a line.
private struct AquaDisplay: View {
    let pulse: PulseReading, line: AnyView, tall: CGFloat
    var body: some View {
        VStack(spacing: 0) {
            ZStack { AquaEtched(); line }.frame(height: tall).padding(.horizontal, 1).clipped()
            Rectangle().fill(Aq.ink.opacity(0.3)).frame(height: 1)
            HStack {
                Text(pulse.word).type(.headline); Spacer(minLength: 8)
                if pulse.live { HStack(spacing: 0) { Text(pulse.number).type(.headline); Text(" bpm").type(.body) } }
            }
            .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 34).accessibilityHidden(true)
        }
        .foregroundStyle(Aq.ink).background { AquaGlass(round: true) }
    }
}

/// Its picture, its name, what it says in blue, and a tube.
private struct AquaLevel: View {
    let id: String, title: String, value: String
    var who = ""
    let meter: Meter
    private var art: String { switch id { case "storage", "disk": "storage"; case "memory", "mem": "memory"; case "battery": "battery"; case "cpu": "processor"; default: "sensors" } }
    var body: some View {
        let blue = art == "storage" || art == "processor", high = meter.tone == .busy || meter.tone == .warn
        HStack(spacing: 11) {
            if let i = Kit.of("aqua").icon(art) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: 36, height: 36).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { Text(title).type(.headline).layoutPriority(1); Spacer(minLength: 4); Text(value).type(.body).foregroundStyle(Aq.value) }.lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) { Text(title).type(.headline); Text(value).type(.body).foregroundStyle(Aq.value) }
                }
                AquaTube(part: meter.fraction, fill: high ? Aq.fillAmber : blue ? Aq.fillBlue : Aq.fillGreen, mark: meter.mark)
                if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(high ? Color.amber : Aq.detail) }
            }
            .multilineTextAlignment(.leading)
            AquaChev()
        }
        .foregroundStyle(Color.black).accessibilityElement(children: .combine)
        .accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}

/// A row of a table: its name in bold, what it says in blue, and an arrow.
private struct AquaLine: View {
    let title: String, value: String
    var open = false
    var body: some View {
        HStack(spacing: 9) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { Text(title).type(.headline).layoutPriority(1); Spacer(minLength: 4); Text(value).type(.body).foregroundStyle(Aq.value) }.lineLimit(1)
                VStack(alignment: .leading, spacing: 0) { Text(title).type(.headline); Text(value).type(.body).foregroundStyle(Aq.value) }.frame(maxWidth: .infinity, alignment: .leading)
            }
            AquaChev(down: open)
        }
        .foregroundStyle(Color.black).multilineTextAlignment(.leading).frame(minHeight: 28)
    }
}

// MARK: - Home

struct AquaHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    @Environment(\.dynamicTypeSize) private var type
    @State private var open: Set<String> = []

    var body: some View {
        let wide = m.width > 720
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(m.greeting).type(.footnote).foregroundStyle(Aq.head)
                Text(m.sentence).type(.largeTitle).foregroundStyle(Aq.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            .aqPressed().padding(.horizontal, 16).padding(.bottom, 9)
            VStack(alignment: .leading, spacing: 10) { ForEach(m.needs) { n in Worn { $0.need(n) } }; m.news }.padding(.horizontal, 10)
            if custom.shown("home.heart") { AquaDisplay(pulse: m.pulse, line: m.line(wide ? 122 : 82), tall: wide ? 122 : 82).padding(.horizontal, 10).padding(.top, m.needs.isEmpty ? 0 : 10) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: type >= .accessibility1 ? 2 : 4), spacing: 14) {
                ForEach(m.actions) { a in
                    Button(action: a.go) { Worn { $0.round(RoundLook(title: a.title, icon: a.icon)) } }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: 560).padding(.horizontal, 8).padding(.vertical, 12)
            if !m.levels.isEmpty {
                VStack(spacing: 0) {
                    ForEach(m.levels) { l in
                        Button(action: l.go) { AquaLevel(id: l.id, title: l.title, value: l.value, meter: l.meter) }.buttonStyle(RowPress())
                            .modifier(Placed(first: l.id == m.levels.first?.id, last: l.id == m.levels.last?.id))
                    }
                }
                .modifier(Carded()).redacted(reason: m.vitals == nil ? .placeholder : []).padding(.horizontal, 10)
            }
            if !m.tiles.isEmpty { more }
        }
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 7) {
            GroupLabel("More about this computer")
            VStack(spacing: 0) { ForEach(m.tiles) { t in row(t).modifier(Placed(first: t.id == m.tiles.first?.id, last: t.id == m.tiles.last?.id)) } }.modifier(Carded())
        }
        .padding(.horizontal, 10).padding(.top, 16)
    }

    /// The short answer on the row; a tap unfolds the rest, with the way in at its foot.
    private func row(_ t: HomeModel.Tile) -> some View {
        let on = open.contains(t.id)
        return VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.2)) { if on { open.remove(t.id) } else { open.insert(t.id) } } } label: { AquaLine(title: eraCapitals(t.title), value: short(t.id), open: on) }
                .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityValue(on ? "Open" : "Closed")
            if on {
                VStack(alignment: .leading, spacing: 8) { t.content }.multilineTextAlignment(.leading)
                Button(way(t.id), action: t.go).buttonStyle(.small)
            }
        }
    }
    private func short(_ id: String) -> String {
        guard let g = m.glance else { return "" }
        switch id {
        case "screentime": return Fmt.span(g.todayTotal)
        case "heartday": return "Average \(Int(g.heartAvg))"
        case "uptime": return g.boot.map { Fmt.span(Date().timeIntervalSince1970 - $0) } ?? ""
        case "computer": return g.chip ?? ""
        case "hungry": return g.hungry.first { $0.system != true }?.name ?? ""
        default: return ""
        }
    }
    private func way(_ id: String) -> String { switch id { case "heartday": "Health History"; case "uptime": "Startup Items"; case "computer": "Drive Health"; default: "Apps" } }
}

// MARK: - Heart

struct AquaHeart: View {
    let m: HeartModel
    var body: some View {
        let wide = m.width > 720, h = m.history.filter { $0 > 0 }
        VStack(alignment: .leading, spacing: 14) {
            Text(m.sentence).type(.title).foregroundStyle(Aq.title).aqPressed().fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.horizontal, 6)
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    Worn { $0.bigNumber(m.pulse.number, unit: "bpm", word: m.pulse.live ? m.pulse.word : nil) }
                        .accessibilityElement(children: .ignore).accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        if let s = m.health { Text("Health \(s) of 100") }
                        if let u = m.uptime { Text("On for \(Fmt.span(u))") }
                    }
                    .type(.footnote)
                }
                .padding(.horizontal, 12)
                rule
                ZStack { AquaEtched(); m.line(wide ? 180 : 128) }.frame(height: wide ? 180 : 128).padding(.horizontal, 1).clipped().accessibilityHidden(true)
                if h.count > 5, let low = h.min(), let high = h.max() {
                    rule
                    HStack(spacing: 10) {
                        Text(h.count >= 55 ? "90 seconds" : "Just now")
                        SparkLine(values: h).stroke(Aq.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(height: 30).padding(.vertical, 6).accessibilityHidden(true)
                        Text("\(Int(low.rounded())) to \(Int(high.rounded()))")
                    }
                    .type(.footnote).padding(.horizontal, 12)
                }
            }
            .foregroundStyle(Aq.ink).background { AquaGlass(round: true) }
            if !m.lines.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    GroupLabel("What's driving it")
                    VStack(spacing: 0) {
                        ForEach(m.lines) { l in
                            Button(action: l.go) { AquaLevel(id: l.id, title: l.title, value: l.value, who: l.who, meter: l.meter) }.buttonStyle(RowPress())
                                .modifier(Placed(first: l.id == m.lines.first?.id, last: l.id == m.lines.last?.id))
                        }
                    }
                    .modifier(Carded())
                }
            }
            Toggle(isOn: m.awake) { VStack(alignment: .leading, spacing: 1) { Text("Keep Awake").type(.headline); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(Aq.detail) } }
                .disabled(!m.canAwake).modifier(Placed(first: true, last: true)).modifier(Carded())
            VStack(spacing: 0) {
                Button(action: m.openHistory) { AquaLine(title: "Health History", value: "") }.buttonStyle(RowPress()).modifier(Placed(first: true, last: false))
                Button(action: m.openHeat) { AquaLine(title: "Temperatures", value: "") }.buttonStyle(RowPress()).modifier(Placed(first: false, last: true))
            }
            .modifier(Carded())
            Worn { s in if let x = s.heartExtra(m) { x } }
        }
        .padding(.horizontal, 10)
    }
    private var rule: some View { Rectangle().fill(Aq.ink.opacity(0.3)).frame(height: 1) }
}

// MARK: - Tools

struct AquaTools: View {
    let m: ToolsModel
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.pageWidth) private var across

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Search Tools", text: m.query).padding(.horizontal, 8)
                .background { aqShine((0, 0xD3DAE2), (1, 0xA9B6C4)).overlay(alignment: .bottom) { Palette.hex(0x7D8A98).frame(height: 1) } }.padding(.top, -6)
            VStack(alignment: .leading, spacing: 0) {
                if let found = m.found {
                    if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").modifier(Carded()).padding(.top, 12) } else { list(found, true).padding(.top, 12) }
                } else {
                    HStack { GroupLabel("Pinned"); AquaBarButton(title: "Edit", go: m.editPins) }.padding(.top, 2)
                    if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.subheadline).foregroundStyle(Aq.detail).aqPressed().padding(.horizontal, 10) } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: type >= .accessibility1 ? 2 : 4), spacing: 14) {
                            ForEach(m.pinned) { x in ToolOpen(x, plain: true) { Worn { $0.round(RoundLook(title: x.title, icon: x.icon, on: x.on, pinned: true)) } } }
                        }
                        .frame(maxWidth: 560).padding(.horizontal, -2)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: type < .accessibility1 ? across.columns(of: 270, 1, 2) : 1), spacing: 16) {
                        ForEach(m.groups) { g in VStack(alignment: .leading, spacing: 7) { GroupLabel(g.name); list(g.items, false) } }
                    }
                    .padding(.top, 14)
                    if let n = m.note { Text(n).type(.footnote).foregroundStyle(Aq.detail).aqPressed().padding(.horizontal, 10).padding(.top, 12) }
                }
            }
            .padding(.horizontal, 10)
        }
    }

    private func list(_ items: [ToolsModel.Item], _ whole: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { x in
                ToolOpen(x) { row(x, whole) }.modifier(Placed(first: x.id == items.first?.id, last: x.id == items.last?.id))
            }
        }
        .modifier(Carded())
    }
    private func row(_ x: ToolsModel.Item, _ whole: Bool) -> some View {
        HStack(spacing: 10) {
            AquaTile(name: x.icon, side: 29)
            if whole { stacked(x, x.what) } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { Text(x.title).type(.headline).layoutPriority(1); Spacer(minLength: 4); Text(x.brief).type(.footnote).foregroundStyle(x.on ? Aq.value : Aq.detail) }.lineLimit(1)
                    stacked(x, x.brief)
                }
            }
            AquaChev()
        }
        .foregroundStyle(Color.black)
    }
    private func stacked(_ x: ToolsModel.Item, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { Text(x.title).type(.headline); if !line.isEmpty { Text(line).type(.footnote).foregroundStyle(Aq.detail) } }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}
