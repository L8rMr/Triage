import SwiftUI

private struct RigSentence: View {
    let text: String
    var body: some View { Text(text).type(.title).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).accessibilityAddTraits(.isHeader) }
}

struct RigHome: View {
    let m: HomeModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RigSentence(text: m.sentence)
            NewsIfAny(news: m.news, pad: 0)
            ForEach(m.needs) { n in Worn { $0.need(n) } }
            if ThemeModel.shared.shown("home.heart") { heart }
            FourAcross(data: m.actions) { a in
                Button(action: a.go) { Worn { $0.round(RoundLook(title: a.title, icon: a.icon)) } }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
            }
            .padding(.vertical, 2)
            if !m.levels.isEmpty {
                RigDeck { ForEach(m.levels) { l in Button(action: l.go) { RigLevel(title: l.title, icon: l.icon, value: l.value, meter: l.meter) }.buttonStyle(PlainPress()) } }
                    .redacted(reason: m.vitals == nil ? .placeholder : [])
            }
            if !m.tiles.isEmpty {
                GroupLabel("More about this computer").padding(.top, 8)
                RigDeck { PairedRows(data: m.tiles, columns: m.width > 720 ? 2 : 1, gap: 2, line: 2) { x in tile(x) } }
            }
        }
        .padding(.horizontal, 12)
    }

    private var heart: some View {
        RigDeck {
            Button(action: m.openHeart) { RigGiant(p: m.pulse, side: m.glance.flatMap { $0.heartPeak > 0 ? "\(Int($0.heartPeak)) highest in 24 hours" : nil }) }.buttonStyle(PlainPress())
            if let v = m.vitals { gauges(v) }
            RigPlate(flip: m.pulse.live && m.pulse.bpm >= 140) { m.line(64) }.fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            RigPlate(down: 13) { VStack(alignment: .leading, spacing: 8) { Text(x.title).type(.headline); x.content; Spacer(minLength: 0) }.multilineTextAlignment(.leading) }
        }
        .buttonStyle(PlainPress())
    }

    private struct Fact { let name: String, value: String, unit: String }
    /// Only what this computer really reports.
    private func facts(_ v: Vitals) -> [Fact] {
        var all = [Fact(name: "Processor", value: "\(Int(v.cpu.rounded()))", unit: "%")]
        if let h = v.factors?.first(where: { $0.id == "thermal" && $0.reading.first?.isNumber == true }) { let r = ReadingParts(h.reading); all.append(Fact(name: "Heat", value: r.number, unit: r.unit)) }
        if let h = v.health { all.append(Fact(name: "Health", value: "\(h)", unit: "of 100")) }
        if let u = v.uptime {
            let days = Int(u / 86_400), hours = Int(u / 3600)
            all.append(days > 0 ? Fact(name: "On for", value: "\(days)", unit: days == 1 ? "day" : "days") : Fact(name: "On for", value: "\(hours)", unit: hours == 1 ? "hour" : "hours"))
        }
        return Array(all.prefix(3))
    }
    private func gauges(_ v: Vitals) -> some View {
        let all = facts(v)
        return HStack(spacing: 2) { ForEach(all.indices, id: \.self) { i in gauge(all[i]) } }.fixedSize(horizontal: false, vertical: true)
    }
    private func gauge(_ f: Fact) -> some View {
        RigPlate {
            VStack(alignment: .leading, spacing: 9) {
                Text(f.name).type(.footnote).lineLimit(1).minimumScaleFactor(0.7)
                ViewThatFits(in: .horizontal) {
                    RigNumber(value: f.value, unit: f.unit, cap: 28)
                    VStack(alignment: .leading, spacing: 2) { RigNumber(value: f.value, unit: "", cap: 28); Text(f.unit).type(.caption).foregroundStyle(Color.quiet).minimumScaleFactor(0.6).lineLimit(1) }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct RigHeart: View {
    let m: HeartModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RigSentence(text: m.sentence)
            RigDeck {
                RigGiant(p: m.pulse, side: m.health.map { "Health \($0) of 100" })
                RigPlate(flip: m.pulse.live && m.pulse.bpm >= 140, across: 0, down: 10) { m.line(150) }.fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
                lately
            }
            Text("One square is a fifth of a second." + (m.uptime.map { " On for \(Fmt.long($0))." } ?? "")).type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, 4)
            if !m.lines.isEmpty {
                GroupLabel("What's driving it").padding(.top, 6)
                RigDeck { ForEach(m.lines) { l in Button(action: l.go) { RigLevel(title: l.title, icon: HeartIcon.of(l.id), value: l.value, meter: l.meter, who: l.who) }.buttonStyle(PlainPress()) } }
            }
            RigDeck { RigPlate { AwakeSwitch(m: m) } }
            HStack(spacing: 8) {
                Button("Health History", action: m.openHistory)
                Button("Temperatures", action: m.openHeat)
            }
            .lineLimit(1).minimumScaleFactor(0.7).buttonStyle(MainButton(kind: .soft))
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            RigPlate(down: 12) {
                HStack(spacing: 14) {
                    Text("Just now").type(.body.weight(.bold))
                    SparkLine(values: h).stroke(Skins.tokens.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(height: 32)
                    Text("\(Int(low.rounded())) to \(Int(high.rounded()))").type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet)
                }
                .lineLimit(1)
            }
            .fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
        }
    }
}

struct RigTools: View {
    let m: ToolsModel
    @Environment(\.horizontalSizeClass) private var wide
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SearchBox("Find a tool", text: m.query)
            if let found = m.found {
                if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(.top, 12) }
                RigDeck { ForEach(found) { t in tile(t, t.what) } }.padding(.top, 8)
            } else {
                HStack { GroupLabel("Pinned"); Button("Edit", action: m.editPins).buttonStyle(.word).padding(.trailing, 4) }
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").foregroundStyle(Color.quiet).padding(.horizontal, 4) }
                else { FourAcross(data: m.pinned, gap: 8) { t in ToolOpen(t, plain: true) { Worn { $0.round(RoundLook(title: t.title, icon: t.icon, on: t.on, pinned: true)) } } } }
                ForEach(m.groups) { g in
                    GroupLabel(g.name).padding(.top, 12)
                    RigDeck { PairedRows(data: g.items, columns: wide == .regular ? 3 : 2, gap: 2, line: 2) { t in tile(t, t.brief) } }
                }
                if let n = m.note { Text(n).type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, 4).padding(.top, 6) }
            }
        }
        .padding(.horizontal, 12)
    }
    private func tile(_ t: ToolsModel.Item, _ line: String) -> some View {
        ToolOpen(t, plain: true) { Worn { $0.toolTile(ToolTile(title: t.title, brief: line, icon: t.icon, on: t.on)) } }
    }
}
