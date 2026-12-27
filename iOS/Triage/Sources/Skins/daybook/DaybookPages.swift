import SwiftUI

private struct Sentence: View {
    let text: String
    var body: some View { Text(text).type(.largeTitle).foregroundStyle(Paper.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}

struct DaybookHome: View {
    let m: HomeModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(m.greeting).type(.subheadline).foregroundStyle(Paper.soft)
                Sentence(text: m.sentence)
            }
            .padding(.horizontal, 20)
            NewsIfAny(news: m.news, pad: 20).padding(.top, 12)
            if !m.needs.isEmpty {
                VStack(alignment: .leading, spacing: 14) { Taped("Needs you"); ForEach(m.needs) { n in Worn { $0.need(n) } } }.padding(.horizontal, 20).padding(.top, 16)
            }
            if ThemeModel.shared.shown("home.heart") {
                m.line(92).padding(.top, 6)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(m.pulse.word).font(Paper.serif(24, .medium))
                    if m.pulse.live { Text("\(m.pulse.number) bpm").type(.subheadline.monospacedDigit()).foregroundStyle(Paper.soft) }
                }
                .foregroundStyle(Paper.ink).padding(.horizontal, 20).padding(.top, 6).accessibilityHidden(true)
            }
            FourAcross(data: m.actions) { a in
                Button(action: a.go) { Worn { $0.round(RoundLook(title: a.title, icon: a.icon)) } }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 14).padding(.top, 14).frame(maxWidth: 560)
            if !m.levels.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Taped("At a glance")
                    ForEach(m.levels) { l in Button(action: l.go) { PaperLevel(title: l.title, value: l.value, meter: l.meter) }.buttonStyle(PlainPress()) }
                }
                .redacted(reason: m.vitals == nil ? .placeholder : []).padding(.horizontal, 20).padding(.top, 18)
            }
            if !m.tiles.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Taped("Last 24 hours")
                    PairedRows(data: m.tiles, columns: m.width > 720 ? 2 : 1, gap: 24) { x in tile(x) }
                }
                .padding(.horizontal, 20).padding(.top, 22)
            }
            Pressed(names: ["cosmos", "olive", "primrose"]).padding(.top, 30).padding(.bottom, -28)
        }
    }
    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 6) { Text(x.title).type(.body.weight(.bold)); x.content; Spacer(minLength: 0) }
                .foregroundStyle(Paper.ink).multilineTextAlignment(.leading).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Paper.rule.frame(height: 1) }.contentShape(Rectangle())
        }
        .buttonStyle(PlainPress())
    }
}

struct DaybookHeart: View {
    let m: HeartModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Sentence(text: m.sentence).padding(.horizontal, 20)
            Worn { $0.bigNumber(m.pulse.number, unit: "bpm", word: m.pulse.live ? m.pulse.word : nil) }.padding(.horizontal, 20).padding(.top, 6)
                .accessibilityElement(children: .ignore).accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
            m.line(140).accessibilityHidden(true)
            if !facts.isEmpty { Text(facts).type(.subheadline).foregroundStyle(Paper.soft).padding(.horizontal, 20).padding(.top, 8) }
            if !m.lines.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Taped("What's driving it")
                    ForEach(m.lines) { l in Button(action: l.go) { PaperLevel(title: l.title, value: l.value, meter: l.meter, who: l.who) }.buttonStyle(PlainPress()) }
                }
                .padding(.horizontal, 20).padding(.top, 20)
            }
            lately
            AwakeSwitch(m: m).padding(.vertical, 8).overlay(alignment: .bottom) { Paper.rule.frame(height: 1) }.padding(.horizontal, 20).padding(.top, 12)
            ViewThatFits(in: .horizontal) { HStack(spacing: 10) { more }; VStack(spacing: 10) { more } }.buttonStyle(MainButton(kind: .soft)).padding(.horizontal, 20).padding(.top, 20).frame(maxWidth: 560)
        }
    }
    private var facts: String { [m.health.map { "Health \($0) of 100." }, m.uptime.map { "On for \(Fmt.long($0))." }].compactMap { $0 }.joined(separator: " ") }
    @ViewBuilder private var more: some View {
        Button("Health History", action: m.openHistory)
        Button("Temperatures", action: m.openHeat)
    }
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Taped("Just now"); Spacer(); Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.subheadline.monospacedDigit()).foregroundStyle(Paper.soft) }
                SparkLine(values: h).stroke(Paper.pulse, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)).frame(height: 44).accessibilityHidden(true)
            }
            .padding(.horizontal, 20).padding(.top, 20)
        }
    }
}

struct DaybookTools: View {
    let m: ToolsModel
    @Environment(\.horizontalSizeClass) private var wide
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Find a tool", text: m.query)
            if let found = m.found {
                if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(.top, 20) }
                ForEach(found) { t in tile(t, t.what) }
            } else {
                HStack { Taped("Pinned"); Spacer(); Button("Edit", action: m.editPins).buttonStyle(.word) }.padding(.top, 8)
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").foregroundStyle(Paper.soft) } else { rows(m.pinned) }
                ForEach(m.groups) { g in Taped(g.name).padding(.top, 20); rows(g.items) }
                if let n = m.note { Text(n).type(.footnote).foregroundStyle(Paper.soft).padding(.top, 16) }
            }
        }
        .padding(.horizontal, 20)
    }
    private func rows(_ l: [ToolsModel.Item]) -> some View { PairedRows(data: l, columns: wide == .regular ? 3 : 2, gap: 14, fill: false) { t in tile(t, t.id == "awake" ? t.brief : "") } }
    private func tile(_ t: ToolsModel.Item, _ line: String) -> some View {
        ToolOpen(t, plain: true) { Worn { $0.toolTile(ToolTile(title: t.title, brief: line, icon: t.icon, on: t.on)) } }
    }
}
