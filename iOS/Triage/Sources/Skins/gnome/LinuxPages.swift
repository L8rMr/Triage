import SwiftUI

/// A vital in a boxed list: its icon and bar in its own color, its value, and the arrow.
private struct VitalRow: View {
    let id: String, title: String, value: String, meter: Meter
    var who = ""
    let first: Bool, last: Bool
    let go: () -> Void
    var body: some View {
        let t = Skins.tokens, color = Gnome.vital(id), hot = meter.tone == .busy || meter.tone == .warn
        let says = Text(value).type(.body.monospacedDigit()).foregroundStyle(meter.tone == .warn ? Color.coral : hot ? Color.amber : t.dim)
        Button(action: go) {
            HStack(spacing: 12) {
                Icon(Gnome.icon(id)).foregroundStyle(color).frame(width: 22)
                VStack(alignment: .leading, spacing: 5) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { Text(title); Spacer(minLength: 0); if hot { Icon("warning").type(.footnote).foregroundStyle(Color.amber) }; says }.lineLimit(1)
                        VStack(alignment: .leading, spacing: 1) { Text(title); says }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    GnomeBar(fraction: meter.fraction, color: color, mark: meter.mark)
                    if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(t.dim).multilineTextAlignment(.leading) }
                }
                Icon("forward").type(.footnote).opacity(0.75)
            }
            .type(.body).foregroundStyle(t.ink)
        }
        .buttonStyle(RowPress()).modifier(Placed(first: first, last: last))
        .accessibilityElement(children: .combine).accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}

/// The number, then the word: always that order.
private struct Beat: View {
    let r: PulseReading
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(r.live ? "\(r.number) bpm" : "No reading").type(.headline.monospacedDigit()).foregroundStyle(Skins.tokens.ink)
            if r.live { Text(r.word).type(.body).foregroundStyle(r.bpm >= 140 ? Color.amber : Skins.tokens.dim) }
        }
    }
}

struct LinuxHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let t = Skins.tokens, wide = m.width > 720
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(m.greeting).type(.body).foregroundStyle(t.dim)
                Text(m.sentence).type(.largeTitle).foregroundStyle(t.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 10) { m.news }
            }
            .padding(.horizontal, 16)
            if !m.needs.isEmpty { VStack(spacing: 12) { ForEach(m.needs) { n in Worn { $0.need(n) } } }.padding(.horizontal, 16).padding(.top, 14) }
            if custom.shown("home.heart") {
                m.line(112).padding(.top, 6)
                Beat(r: m.pulse).padding(.horizontal, 16).padding(.top, 2).contentShape(Rectangle()).onTapGesture(perform: m.openHeart).accessibilityHidden(true)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: size >= .accessibility1 ? 2 : 4), spacing: 14) {
                ForEach(m.actions) { a in Button(action: a.go) { GnomeRound(title: a.title, icon: a.icon) }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine) }
            }
            .frame(maxWidth: 560).padding(.horizontal, 16).padding(.top, 16)
            if !m.levels.isEmpty {
                VStack(spacing: 0) {
                    ForEach(m.levels) { l in VitalRow(id: l.id, title: l.title, value: l.value, meter: l.meter, first: l.id == m.levels.first?.id, last: l.id == m.levels.last?.id, go: l.go) }
                }
                .gnomeCard().redacted(reason: m.vitals == nil ? .placeholder : []).padding(.horizontal, 16).padding(.top, 18)
            }
            Worn { s in if let x = s.homeExtra(m) { x } }
            if !m.tiles.isEmpty {
                Worn { $0.heading("More about this computer") }.accessibilityAddTraits(.isHeader).padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 10)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: wide ? 2 : 1), spacing: 12) { ForEach(m.tiles) { tile($0) } }.padding(.horizontal, 16)
            }
        }
    }
    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text(Gnome.caps(x.title)).type(.headline); Spacer(minLength: 0); Icon("forward").type(.footnote).opacity(0.75) }
                x.content
            }
            .foregroundStyle(Skins.tokens.ink).multilineTextAlignment(.leading).padding(14).frame(maxWidth: .infinity, alignment: .leading).gnomeCard()
        }
        .buttonStyle(PlainPress())
    }
}

struct LinuxHeart: View {
    let m: HeartModel
    var body: some View {
        let t = Skins.tokens, wide = m.width > 720
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text(m.sentence).type(.title).foregroundStyle(t.ink).accessibilityAddTraits(.isHeader)
                if !facts.isEmpty { Text(facts).type(.body).foregroundStyle(t.dim) }
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                Worn { $0.bigNumber(m.pulse.number, unit: "bpm", word: m.pulse.live ? m.pulse.word : nil) }.padding(.horizontal, 14).padding(.top, 12)
                    .accessibilityElement(children: .ignore).accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
                m.line(wide ? 150 : 128).accessibilityHidden(true)
            }
            .gnomeCard()
            if wide { HStack(alignment: .top, spacing: 16) { driving; VStack(spacing: 16) { rest } } } else { driving; rest }
            Worn { s in if let x = s.heartExtra(m) { x } }
        }
        .padding(.horizontal, 16)
    }
    private var facts: String { [m.health.map { "Health \($0) of 100." }, m.uptime.map { "On for \(Fmt.long($0))." }].compactMap { $0 }.joined(separator: " ") }

    @ViewBuilder private var driving: some View {
        if !m.lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Worn { $0.heading("What's driving it") }.accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(m.lines) { l in VitalRow(id: l.id, title: l.title, value: l.value, meter: l.meter, who: l.who, first: l.id == m.lines.first?.id, last: l.id == m.lines.last?.id, go: l.go) }
                }
                .gnomeCard()
            }
        }
    }
    @ViewBuilder private var rest: some View {
        let h = m.history.filter { $0 > 0 }, t = Skins.tokens
        if h.count > 5, let low = h.min(), let high = h.max() {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text(h.count >= 55 ? "Last 90 Seconds" : "Just Now").type(.headline); Spacer(); Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.footnote.monospacedDigit()).foregroundStyle(t.dim) }
                SparkLine(values: h).stroke(Gnome.orange, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(height: 44).accessibilityHidden(true)
            }
            .foregroundStyle(t.ink).padding(14).gnomeCard()
        }
        VStack(spacing: 0) {
            Toggle(isOn: m.awake) {
                VStack(alignment: .leading, spacing: 1) { Text("Keep Awake").type(.body); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(t.dim) }
            }
            .disabled(!m.canAwake).modifier(Placed(first: true, last: false))
            Button(action: m.openHistory) { GnomeRow(icon: "history", title: "Health History", line: "") }.buttonStyle(RowPress()).modifier(Placed(first: false, last: false))
            Button(action: m.openHeat) { GnomeRow(icon: "sensors", title: "Temperatures", line: "") }.buttonStyle(RowPress()).modifier(Placed(first: false, last: true))
        }
        .gnomeCard()
    }
}

struct LinuxTools: View {
    let m: ToolsModel
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.pageWidth) private var across
    var body: some View {
        let t = Skins.tokens
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Search tools", text: m.query)
            if let found = m.found {
                if found.isEmpty { EmptyNote("search", "No Tool Called That", "Try what you want to do, like “sign” or “slow”") } else { list(found, whole: true).padding(.top, 16) }
            } else {
                HStack { Worn { $0.heading("Pinned") }.accessibilityAddTraits(.isHeader); Button("Edit", action: m.editPins).buttonStyle(.word) }.padding(.top, 14)
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here").type(.body).foregroundStyle(t.dim) } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: size >= .accessibility1 ? 2 : 4), spacing: 14) {
                        ForEach(m.pinned) { x in ToolOpen(x, plain: true) { GnomeRound(title: x.title, icon: x.icon, on: x.on) } }
                    }
                    .frame(maxWidth: 560).padding(.top, 4)
                }
                if across.columns(of: 270, 1, 2) == 2 {
                    HStack(alignment: .top, spacing: 18) { ForEach(0..<2, id: \.self) { side in VStack(spacing: 0) { ForEach(m.groups.indices.filter { $0 % 2 == side }, id: \.self) { i in group(m.groups[i]) } } } }
                } else { ForEach(m.groups) { g in group(g) } }
                if let n = m.note { Text(n).type(.footnote).foregroundStyle(t.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
            }
        }
        .padding(.horizontal, 16)
    }
    private func group(_ g: ToolsModel.Shelf) -> some View {
        VStack(alignment: .leading, spacing: 10) { Worn { $0.heading(g.name) }.accessibilityAddTraits(.isHeader); list(g.items) }.padding(.top, 22)
    }
    private func list(_ items: [ToolsModel.Item], whole: Bool = false) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { x in
                ToolOpen(x) { GnomeRow(icon: x.icon, title: x.title, line: whole ? x.what : x.brief) }.modifier(Placed(first: x.id == items.first?.id, last: x.id == items.last?.id))
            }
        }
        .gnomeCard()
    }
}
