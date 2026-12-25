import SwiftUI

/// The pulse as ink on ruled paper.
private struct MacInk: View {
    let line: AnyView, tall: CGFloat
    var framed = true
    var body: some View {
        ZStack { MacPaper(); line }.frame(height: tall).clipped().padding(framed ? dots(1) : 0).background { if framed { MacFrame() } }
            .overlay(alignment: .top) { if !framed { MacLine() } }.overlay(alignment: .bottom) { if !framed { MacLine() } }
    }
}

/// A bold name and what it says, on one line when they fit.
private struct MacFact: View {
    let name: String, value: String
    var arrow = false
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: dots(8)) { Text(name).type(.headline); Spacer(minLength: dots(4)); Text(value).type(.body); if arrow { MacArrow() } }.lineLimit(1)
            VStack(alignment: .leading, spacing: 0) { Text(name).type(.headline); Text(value).type(.body) }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.black).multilineTextAlignment(.leading)
    }
}

private struct MacLevel: View {
    let title: String, value: String
    var who = ""
    let meter: Meter
    let go: () -> Void
    var body: some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: dots(3)) {
                MacFact(name: title, value: value, arrow: true)
                MeterBar(meter)
                if !who.isEmpty { Text(who).type(.footnote).multilineTextAlignment(.leading) }
            }
            .foregroundStyle(Color.black).padding(.horizontal, dots(10)).padding(.vertical, dots(4)).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).accessibilityElement(children: .combine).accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}

private func macSpan(_ s: Double) -> String {
    let d = Int(s / 86_400), h = Int(s.truncatingRemainder(dividingBy: 86_400) / 3600), m = Int(s.truncatingRemainder(dividingBy: 3600) / 60)
    func n(_ k: Int, _ w: String) -> String { "\(k) \(w)\(k == 1 ? "" : "s")" }
    return d > 0 ? n(d, "day") + (h > 0 ? ", " + n(h, "hour") : "") : h > 0 ? n(h, "hour") + (m > 0 ? ", " + n(m, "minute") : "") : n(m, "minute")
}

// MARK: - Home

struct MacHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared

    var body: some View {
        let across = (m.width > 0 ? m.width : 390) / MacDot.u, wide = across >= 480
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: dots(1)) {
                Text(m.greeting).type(.body)
                Text(m.sentence).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            .padding(.leading, dots(10)).padding(.trailing, dots(4))
            VStack(alignment: .leading, spacing: dots(8)) { ForEach(m.needs) { n in Worn { $0.need(n) } }; m.news }.padding(.horizontal, dots(10)).padding(.top, dots(m.needs.isEmpty ? 0 : 5))
            if custom.shown("home.heart") { heart(dots(wide ? 90 : 66)).padding(.top, dots(m.needs.isEmpty ? 2 : 8)) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: dots(4), alignment: .top), count: across >= 236 ? 4 : 2), spacing: dots(9)) {
                ForEach(m.actions) { a in
                    Button(action: a.go) { Worn { $0.round(RoundLook(title: a.title, icon: a.icon)) } }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: dots(380)).padding(.horizontal, dots(6)).padding(.bottom, dots(8))
            MacLine()
            VStack(spacing: 0) {
                ForEach(m.levels) { l in
                    if l.id != m.levels.first?.id { MacDotted().padding(.horizontal, dots(10)) }
                    MacLevel(title: l.title, value: l.value, meter: l.meter, go: l.go)
                }
            }
            .padding(.vertical, dots(2)).redacted(reason: m.vitals == nil ? .placeholder : [])
            if let g = m.glance, !m.tiles.isEmpty { more(g, across) }
        }
        .foregroundStyle(Color.black)
    }

    private func heart(_ tall: CGFloat) -> some View {
        VStack(spacing: dots(4)) {
            MacInk(line: m.line(tall), tall: tall)
            HStack { Text(m.pulse.live ? m.pulse.word : "Not connected"); Spacer(minLength: dots(8)); if m.pulse.live { Text("\(m.pulse.number) bpm") } }
                .type(.headline).contentShape(Rectangle()).onTapGesture(perform: m.openHeart).accessibilityHidden(true)
        }
        .padding(.horizontal, dots(10)).padding(.bottom, dots(5))
    }

    /// The day, and the computer itself, in a drawer.
    private func more(_ g: Glance, _ across: CGFloat) -> some View {
        MacDrawer("More about this computer", id: "more") {
            VStack(spacing: 0) {
                ForEach(m.tiles) { x in
                    if x.id != m.tiles.first?.id { MacDotted().padding(.horizontal, dots(10)) }
                    Button(action: x.go) { part(x, g, across).padding(.horizontal, dots(10)).padding(.vertical, dots(7)).frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PlainPress()).accessibilityElement(children: .combine)
                }
                MacLine()
            }
        }
    }

    @ViewBuilder private func part(_ x: HomeModel.Tile, _ g: Glance, _ across: CGFloat) -> some View {
        switch x.id {
        case "screentime": MacTime(g: g)
        case "heartday": MacDay(g: g, step: min(max(((across - 50) / 24).rounded(.down), 4), 12))
        case "uptime": MacFact(name: "On for", value: g.boot.map { macSpan(Date().timeIntervalSince1970 - $0) } ?? "Not known", arrow: true)
        case "computer":
            VStack(spacing: dots(4)) {
                if let c = g.chip { MacFact(name: "Processor", value: c) }
                if let t = g.memTotal { MacFact(name: "Memory", value: Fmt.mem(t)) }
                if let o = g.os { MacFact(name: "System", value: o) }
                if let s = g.setup { MacFact(name: "Set up", value: Date(timeIntervalSince1970: s).formatted(.dateTime.month(.abbreviated).year())) }
            }
        case "hungry":
            VStack(alignment: .leading, spacing: dots(3)) {
                Text("Busiest this week").type(.headline)
                ForEach(g.hungry.filter { $0.system != true }.prefix(3)) { a in HStack { Text(a.name).lineLimit(1); Spacer(minLength: dots(4)); Text("\(Int(a.share * 100))%") }.type(.body) }
            }
        default: VStack(alignment: .leading, spacing: dots(4)) { Text(x.title).type(.headline); x.content }
        }
    }
}

private struct MacTime: View {
    let g: Glance
    var body: some View {
        let top = max(g.today.map(\.secs).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: dots(4)) {
            MacFact(name: "Screen time today", value: macSpan(g.todayTotal))
            ForEach(g.today.prefix(4)) { a in
                HStack(spacing: dots(6)) {
                    Text(a.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    GeometryReader { r in MacFill(.dark).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u)).frame(width: max(dots(2), (r.size.width * CGFloat(a.secs / top) / MacDot.u).rounded() * MacDot.u)) }.frame(height: dots(8))
                    Text(Fmt.span(a.secs)).lineLimit(1).frame(minWidth: dots(48), alignment: .trailing)
                }
                .type(.footnote)
            }
        }
    }
}

/// 24 bars, from the last full hour yesterday to now. Medium is Calm, black is Busy, slanted is Working hard; only what appears is in the key.
private struct MacDay: View {
    let g: Glance, step: CGFloat
    private struct Hour: Identifiable { let id: Int; let bpm: Double? }
    private var hours: [Hour] {
        let end = g.heart.last?.t ?? 0, first = end - 86_400
        return (0..<24).map { h in Hour(id: h, bpm: g.heart.filter { $0.t >= first + Double(h) * 3600 && $0.t <= first + Double(h + 1) * 3600 }.map(\.bpm).max()) }
    }
    var body: some View {
        let all = hours, seen = Set(all.compactMap(\.bpm).map(HomeWords.pulse))
        VStack(alignment: .leading, spacing: dots(5)) {
            HStack { Text("Heart, last 24 hours").type(.headline); Spacer(minLength: 0); MacArrow() }
            HStack(alignment: .bottom, spacing: dots(5)) {
                // 120 and 60, beside their lines
                VStack(alignment: .trailing, spacing: 0) { Text("120").frame(height: dots(12)); Spacer(minLength: 0); Text("60").frame(height: dots(12)); Spacer(minLength: 0) }.type(.caption2).frame(height: dots(66))
                bars(all)
            }
            HStack(spacing: dots(10)) { ForEach(["Calm", "Busy", "Working hard"].filter { seen.contains($0) }, id: \.self) { w in
                HStack(spacing: dots(5)) { fill(w).frame(width: dots(12), height: dots(12)).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u)); Text(w).type(.caption2) }
            } }
            Text("Average \(Int(g.heartAvg)), highest \(Int(g.heartPeak)).").type(.body)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Heart, last 24 hours. Average \(Int(g.heartAvg)), highest \(Int(g.heartPeak)) beats per minute")
    }
    private func bars(_ all: [Hour]) -> some View {
        ZStack(alignment: .bottomLeading) {
            VStack(spacing: 0) { MacDotted(); Spacer(minLength: 0); MacDotted(); Spacer(minLength: 0) }.frame(height: dots(60))
            HStack(alignment: .bottom, spacing: dots(2)) {
                ForEach(all) { h in
                    let b = h.bpm ?? 0, tall = min(max((CGFloat(b) / 120 * 60).rounded(), 2), 70)
                    fill(HomeWords.pulse(b)).overlay(Rectangle().strokeBorder(Color.black, lineWidth: MacDot.u)).frame(width: dots(step - 2), height: dots(tall)).opacity(h.bpm == nil ? 0 : 1)
                }
            }
            MacLine()
        }
        .frame(width: dots(step * 24 - 2), height: dots(70), alignment: .bottomLeading)
    }
    @ViewBuilder private func fill(_ word: String) -> some View { if word == "Calm" { MacFill(.medium) } else if word == "Busy" { Color.black } else { MacFill(.slanted) } }
}

// MARK: - Heart

struct MacHeart: View {
    let m: HeartModel
    var body: some View {
        let h = m.history.filter { $0 > 0 }, tall = dots(m.width > 720 ? 140 : 104)
        VStack(alignment: .leading, spacing: 0) {
            Text(m.sentence).type(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.horizontal, dots(10))
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .lastTextBaseline) { number; Spacer(minLength: dots(6)); VStack(alignment: .trailing, spacing: 0) { extra }.type(.body) }
                VStack(alignment: .leading, spacing: 0) { number; extra.type(.body) }
            }
            .padding(.horizontal, dots(10)).padding(.bottom, dots(4))
            MacInk(line: m.line(tall), tall: tall, framed: false).accessibilityHidden(true)
            if h.count > 5 { MacLately(beats: h).padding(.horizontal, dots(10)).padding(.vertical, dots(7)) }
            if !m.lines.isEmpty {
                MacDrawer("What's driving it", id: "driving") {
                    VStack(spacing: 0) {
                        ForEach(m.lines) { l in
                            if l.id != m.lines.first?.id { MacDotted().padding(.horizontal, dots(10)) }
                            MacLevel(title: l.title, value: l.value, who: l.who, meter: l.meter, go: l.go)
                        }
                    }
                    .padding(.vertical, dots(3))
                }
            }
            MacDrawer("Keep it going", id: "keep") {
                VStack(alignment: .leading, spacing: dots(8)) {
                    Toggle(isOn: m.awake) { VStack(alignment: .leading, spacing: 0) { Text("Keep Awake").type(.headline); Text("So you can reach it from anywhere").type(.footnote) } }.disabled(!m.canAwake)
                    HStack(spacing: dots(10)) { Button("Health History", action: m.openHistory); Button("Temperatures", action: m.openHeat) }.buttonStyle(.small)
                }
                .padding(.horizontal, dots(10)).padding(.vertical, dots(8))
            }
            Worn { s in if let x = s.heartExtra(m) { x } }
            MacLine()
        }
        .foregroundStyle(Color.black)
    }
    private var number: some View {
        Worn { $0.bigNumber(m.pulse.number, unit: "bpm", word: m.pulse.live ? m.pulse.word : nil) }
            .accessibilityElement(children: .ignore).accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
    }
    @ViewBuilder private var extra: some View {
        if let s = m.health { Text("Health \(s) of 100").lineLimit(1) }
        if let u = m.uptime { Text("On for \(Fmt.span(u))").lineLimit(1) }
    }
}

/// The last 90 seconds, one dot thick, with its lowest and highest at the left.
private struct MacLately: View {
    let beats: [Double]
    var body: some View {
        let lo = beats.min() ?? 0, hi = beats.max() ?? 1, u = MacDot.u
        HStack(spacing: dots(6)) {
            VStack(alignment: .trailing) { Text("\(Int(hi.rounded()))"); Spacer(minLength: 0); Text("\(Int(lo.rounded()))") }.type(.caption2)
            Canvas { g, s in
                let cols = Int(s.width / u) - 2, rows = s.height / u - 8, room = max(hi - lo, 8), low = (hi + lo) / 2 - room / 2
                guard cols > 2 else { return }
                var p = Path(), last: CGFloat? = nil
                for c in 0..<cols {
                    let at = Double(c) / Double(cols - 1) * Double(beats.count - 1), i = min(Int(at), beats.count - 2), b = beats[i] + (beats[i + 1] - beats[i]) * (at - Double(i))
                    let y = 4 + rows - (CGFloat((b - low) / room) * rows).rounded(), was = last ?? y
                    p.addRect(CGRect(x: CGFloat(c + 1) * u, y: min(y, was < y ? was + 1 : was) * u, width: u, height: max(abs(y - was), 1) * u))
                    last = y
                }
                g.fill(p, with: .color(.black))
            }
            .background { MacFrame() }
            Text(beats.count >= 55 ? "Last 90\nseconds" : "Just now").type(.caption2)
        }
        .frame(height: dots(40)).accessibilityElement(children: .ignore).accessibilityLabel("Lately, \(Int(lo.rounded())) to \(Int(hi.rounded())) beats per minute")
    }
}

// MARK: - Tools

struct MacTools: View {
    let m: ToolsModel
    @State private var width: CGFloat = 390

    var body: some View {
        let across = width / MacDot.u, columns = Int(min(max(across / 64, 2), 8))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: dots(11)) {
                Text("Tools").type(.largeTitle).fixedSize().accessibilityAddTraits(.isHeader)
                SearchBox("", text: m.query).accessibilityLabel("Find a tool")
            }
            .padding(.horizontal, dots(10)).padding(.top, -dots(1)).padding(.bottom, dots(3))
            if let found = m.found {
                MacLine()
                if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(dots(10)) }
                ForEach(found) { x in
                    ToolOpen(x, plain: true) {
                        HStack(alignment: .top, spacing: dots(10)) {
                            MacPicture(name: x.icon, big: true)
                            VStack(alignment: .leading, spacing: dots(1)) { Text(x.title).type(.headline); Text(x.what).type(.footnote) }.multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, dots(10)).padding(.vertical, dots(6)).contentShape(Rectangle())
                    }
                    MacDotted().padding(.horizontal, dots(10))
                }
            } else {
                MacDrawerFront(title: AnyView(Text("Pinned").type(.headline).accessibilityAddTraits(.isHeader)), right: AnyView(
                    Button(action: m.editPins) { Text("Edit").type(.headline).padding(.horizontal, dots(10)).frame(maxHeight: .infinity).background(Color.white).overlay(alignment: .leading) { Rectangle().fill(Color.black).frame(width: MacDot.u) }.contentShape(Rectangle()) }
                        .buttonStyle(PlainPress()).accessibilityLabel("Edit pinned tools")))
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.body).padding(dots(10)) } else { grid(m.pinned, columns) }
                ForEach(m.groups) { g in MacDrawer(g.name, id: g.name) { grid(g.items, columns) } }
                MacLine()
                if let n = m.note { Text(n).type(.footnote).padding(dots(10)) }
            }
        }
        .foregroundStyle(Color.black).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
    private func grid(_ items: [ToolsModel.Item], _ columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: dots(2), alignment: .top), count: columns), spacing: dots(2)) {
            ForEach(items) { x in ToolOpen(x, plain: true) { Worn { $0.toolTile(ToolTile(title: x.title, brief: "", icon: x.icon, on: x.on)) } } }
        }
        .padding(.horizontal, dots(8)).padding(.top, dots(5)).padding(.bottom, dots(3))
    }
}
