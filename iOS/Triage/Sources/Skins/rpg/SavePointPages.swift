import SwiftUI

private struct Heading: View {
    let text: String
    var body: some View { Text(text).type(.headline).foregroundStyle(SP.gold).lettered().accessibilityAddTraits(.isHeader) }
}

struct SPHome: View {
    let m: HomeModel
    var body: some View {
        VStack(spacing: 0) {
            leader
            ForEach(m.needs) { n in Worn { $0.need(n) } }
            NewsIfAny(news: m.news, pad: 0)
            if ThemeModel.shared.shown("home.heart") { heart }
            PairedRows(data: m.actions, gap: 4, line: 4) { a in
                Button(action: a.go) { SPKey(title: a.title, icon: a.icon) }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
            }
            .inWindow()
            if !m.levels.isEmpty {
                VStack(spacing: 6) {
                    ForEach(m.levels) { l in Button(action: l.go) { SPLevel(title: l.title, icon: l.icon, value: l.value, meter: l.meter, gauge: l.id) }.buttonStyle(PlainPress()) }
                }
                .inWindow().redacted(reason: m.vitals == nil ? .placeholder : [])
            }
            if m.width > 720 { PairedRows(data: m.tiles) { x in tile(x) } } else { ForEach(m.tiles) { x in tile(x) } }
        }
        .padding(.horizontal, 3)
    }

    private var leader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) { SPPortrait(name: "cast-leader", side: 96); words.frame(minWidth: 190, alignment: .leading) }
            words
        }
        .inWindow()
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(m.greeting + ".").type(.body).foregroundStyle(SP.gold)
            Text(m.sentence).type(.title).foregroundStyle(SP.ivory).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        }
        .lettered().frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heart: some View {
        VStack(alignment: .leading, spacing: 4) {
            SPPulse(line: m.line, height: 80)
            Button(action: m.openHeart) { SPReading(p: m.pulse, facts: facts) }.buttonStyle(PlainPress())
        }
        .inWindow()
    }
    private var facts: [String] {
        var all: [String] = []
        if let h = m.vitals?.health { all.append("Health \(h) of 100") }
        if let h = m.vitals?.factors?.first(where: { $0.id == "thermal" })?.reading { all.append("Heat \(h)") }
        else if let u = m.vitals?.uptime { all.append("On for \(Fmt.span(u))") }
        return all
    }

    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 6) { Heading(text: x.title); x.content }.multilineTextAlignment(.leading).frame(maxHeight: m.width > 720 ? .infinity : nil, alignment: .top).inWindow()
        }
        .buttonStyle(PlainPress())
    }
}

/// The number, its word, and a fact or two beside them.
struct SPReading: View {
    let p: PulseReading
    let facts: [String]
    var body: some View {
        let tone = !p.live || p.bpm < 100 ? SP.teal : p.bpm < 140 ? SP.gold : SP.rose
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { number(tone); Spacer(minLength: 0); side }
            VStack(alignment: .leading, spacing: 4) { number(tone); side }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(p.live ? "Heart, \(p.number) beats per minute, \(p.word.lowercased()). \(facts.joined(separator: ". "))" : "Heart, no reading")
    }
    private func number(_ tone: Color) -> some View {
        HStack(spacing: 10) {
            SPNumber(text: p.number)
            VStack(alignment: .leading, spacing: -8) { Text("bpm").foregroundStyle(SP.blue); Text(p.live ? p.word : "No reading").foregroundStyle(tone) }.font(p.live && p.bpm >= 140 || !p.live ? SP.small() : SP.main(32)).lettered().fixedSize()
        }
    }
    private var side: some View {
        VStack(alignment: .leading, spacing: 0) { ForEach(facts, id: \.self) { Text($0) } }.type(.body).foregroundStyle(SP.blue).lettered()
    }
}

struct SPKey: View {
    let title: String, icon: String
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        HStack(spacing: 6) {
            Icon(icon).type(.body).frame(width: 32, height: 32).opacity(enabled ? 1 : 0.5)
            Text(title).type(.body).foregroundStyle(enabled ? SP.ivory : SP.mist).lettered().lineLimit(2).multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 6).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 48, maxHeight: .infinity).background { SPPlate(kind: enabled ? .blue : .off) }.contentShape(Rectangle())
    }
}

struct SPHeart: View {
    let m: HeartModel
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                SPPortrait(name: "cast-leader", side: 48)
                Text(m.sentence).type(.title).foregroundStyle(SP.ivory).lettered().fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            }
            .inWindow()
            VStack(alignment: .leading, spacing: 4) {
                SPPulse(line: m.line, height: 130).accessibilityHidden(true)
                SPReading(p: m.pulse, facts: [m.health.map { "Health \($0) of 100" }, m.uptime.map { "On for \(Fmt.span($0))" }].compactMap { $0 })
                lately
            }
            .inWindow()
            if !m.lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Heading(text: "What's driving it")
                    ForEach(m.lines) { l in Button(action: l.go) { SPLevel(title: l.title, icon: HeartIcon.of(l.id), value: l.value, meter: l.meter, gauge: gauge(l.id), who: l.who) }.buttonStyle(PlainPress()) }
                }
                .inWindow()
            }
            VStack(spacing: 8) {
                AwakeSwitch(m: m).lettered()
                Button("Health History", action: m.openHistory).buttonStyle(MainButton(kind: .soft))
                Button("Temperatures", action: m.openHeat).buttonStyle(MainButton(kind: .soft))
            }
            .inWindow()
        }
        .padding(.horizontal, 3)
    }
    private func gauge(_ id: String) -> String { ["mem": "memory", "disk": "storage", "battery": "battery", "thermal": "heat"][id] ?? "processor" }
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            HStack { Text("Just now"); Spacer(); Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm") }.type(.body).foregroundStyle(SP.blue).lettered().padding(.top, 6).accessibilityElement(children: .combine)
            SPBars(values: h).frame(height: 40).padding(4).background { SPWell() }.accessibilityHidden(true)
        }
    }
}
/// The last readings as bars, two art pixels wide.
private struct SPBars: View {
    let values: [Double]
    var body: some View {
        Canvas { g, s in
            guard let low = values.min(), let high = values.max() else { return }
            let n = max(1, Int(s.width / 6)), span = max(high - low, 8)
            for i in 0..<n {
                let v = values[min(values.count - 1, i * values.count / n)], h = max(2, (CGFloat((v - low) / span) * (s.height - 6) / 2).rounded() * 2 + 4)
                g.fill(Path(CGRect(x: CGFloat(i) * 6, y: s.height - h, width: 4, height: h)), with: .color(SP.teal))
            }
        }
    }
}

struct SPTools: View {
    let m: ToolsModel
    @Environment(\.pageWidth) private var across
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                SearchBox("Find a tool", text: m.query)
                if let found = m.found {
                    if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(.top, 8) }
                    ForEach(found) { t in ToolOpen(t, plain: true) { Worn { $0.toolTile(ToolTile(title: t.title, brief: t.what, icon: t.icon, on: t.on, wide: true)) } } }
                } else {
                    HStack { Heading(text: "Pinned"); Spacer(); Button("Change", action: m.editPins).buttonStyle(.word) }
                    if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").foregroundStyle(SP.blue).lettered() } else { rows(m.pinned) }
                }
            }
            .inWindow()
            if m.found == nil {
                ForEach(m.groups) { g in VStack(alignment: .leading, spacing: 4) { Heading(text: g.name); rows(g.items) }.inWindow() }
                if let n = m.note { Text(n).foregroundStyle(SP.blue).lettered().inWindow() }
            }
        }
        .padding(.horizontal, 3)
    }
    private func rows(_ l: [ToolsModel.Item]) -> some View {
        PairedRows(data: l, columns: across.columns(of: 185, 2, 3), gap: 4, line: 2, fill: false) { t in
            ToolOpen(t, plain: true) { Worn { $0.toolTile(ToolTile(title: t.title, brief: t.id == "awake" ? t.brief : "", icon: t.icon, on: t.on)) } }
        }
    }
}
