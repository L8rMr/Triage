import SwiftUI

// MARK: - Windows XP's own pages

/// Name, value, blocks, and the arrow, with the part's picture.
private struct XPLevel: View {
    let icon: String, title: String, value: String, who: String, meter: Meter, go: () -> Void
    private var hot: Bool { meter.tone == .busy || meter.tone == .warn }
    var body: some View {
        Button(action: go) {
            HStack(spacing: 12) {
                XPix(hot ? "warning" : icon, 34)
                VStack(alignment: .leading, spacing: 4) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) { Text(title).type(.headline).layoutPriority(1); Spacer(minLength: 4); Text(value).type(.subheadline).lineLimit(1) }
                        VStack(alignment: .leading, spacing: 0) { Text(title).type(.headline); Text(value).type(.subheadline) }
                    }
                    MeterBar(meter)
                    if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(XP.c(0x444444)) }
                }
                XPArrow()
            }
            .foregroundStyle(Color.black).multilineTextAlignment(.leading).padding(.leading, 12).padding(.trailing, 14).padding(.vertical, 7).frame(minHeight: 58)
            .overlay(alignment: .bottom) { XP.line.frame(height: 1) }
        }
        .buttonStyle(XPRowPress()).accessibilityElement(children: .combine)
        .accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}

/// The big screen, with the word and the number under it.
private struct XPScreen<Tail: View>: View {
    let pulse: PulseReading, line: AnyView
    @ViewBuilder let tail: Tail
    var body: some View {
        VStack(spacing: 0) {
            line
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(pulse.word).type(.title3).lineLimit(1)
                if pulse.live { Text("\(pulse.number) bpm").type(.body) }
                Spacer(minLength: 4)
                tail
            }
            .foregroundStyle(XP.ink(pulse)).padding(.horizontal, 14).frame(minHeight: 36)
            .overlay(alignment: .top) { XP.grid.frame(height: 1) }
        }
        .background(XP.screen).overlay(alignment: .top) { XP.c(0x5B7391).frame(height: 1) }.overlay(alignment: .bottom) { XP.c(0xC3D2E2).frame(height: 1) }
    }
}

struct XPHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    @State private var shut = false
    var body: some View {
        let wide = m.width > 720
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(m.greeting).type(.subheadline)
                Text(m.sentence).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            .foregroundStyle(Color.white).padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 11).frame(maxWidth: .infinity, alignment: .leading).background { XP.greeting.ignoresSafeArea(edges: .horizontal) }
            if !m.needs.isEmpty { VStack(spacing: 10) { ForEach(m.needs) { n in Worn { $0.need(n) } } }.padding(10) }
            if custom.shown("home.heart") {
                XPScreen(pulse: m.pulse, line: m.line(94)) {
                    Button(action: m.openHeart) { HStack(spacing: 10) { Text("Open Heart").type(.footnote); XPArrow(color: XP.words) }.foregroundStyle(XP.words).frame(minHeight: 36).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(PlainPress()).accessibilityHidden(true)
                }
            }
            WinFour(m.actions, gap: 7) { a in
                Button(action: a.go) { XPRound(title: a.title, icon: a.icon) }.buttonStyle(XPPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
            }
            .padding(10).frame(maxWidth: .infinity).background(XP.c(0xEEF3FF)).overlay(alignment: .bottom) { XP.line.frame(height: 1) }
            VStack(alignment: .leading, spacing: 10) { m.news }.padding(.horizontal, 12)
            VStack(spacing: 0) { ForEach(m.levels) { l in XPLevel(icon: l.icon, title: l.title, value: l.value, who: "", meter: l.meter, go: l.go) } }.redacted(reason: m.vitals == nil ? .placeholder : [])
            Worn { s in if let x = s.homeExtra(m) { x } }
            more(wide)
        }
        // from right under the title bar
        .padding(.top, -6)
    }
    @ViewBuilder private func more(_ wide: Bool) -> some View {
        let all = WinTile.all(m)
        if !all.isEmpty {
            Button { shut.toggle() } label: {
                XPHead(AnyView(Text("More about this computer"))) {
                    VStack(spacing: -3) { chevron; chevron }.frame(width: 18, height: 18).background(Color.white, in: Circle()).overlay(Circle().strokeBorder(XP.c(0xA9BEEB), lineWidth: 1)).rotationEffect(.degrees(shut ? 180 : 0))
                }
            }
            .buttonStyle(PlainPress()).accessibilityValue(shut ? "Closed" : "Open")
            if !shut {
                ForEach(all) { x in
                    Button(action: x.go) { XPLine(icon: x.icon, title: x.title, line: [x.value, x.detail].filter { !$0.isEmpty }.joined(separator: ". ")).overlay(alignment: .bottom) { XP.line.frame(height: 1) } }
                        .buttonStyle(XPRowPress()).accessibilityElement(children: .combine)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: wide ? 2 : 1), spacing: 12) {
                    ForEach(all.filter { $0.chart != nil }) { x in
                        Button(action: x.go) {
                            VStack(alignment: .leading, spacing: 0) {
                                XPHead(x.title)
                                VStack(alignment: .leading, spacing: 8) { x.chart }.multilineTextAlignment(.leading).foregroundStyle(Color.black).padding(12)
                            }
                            .overlay(Rectangle().strokeBorder(XP.c(0xA9BEEB), lineWidth: 1))
                        }
                        .buttonStyle(PlainPress())
                    }
                }
                .padding(12)
            }
        }
    }
    private var chevron: some View {
        Path { p in p.move(to: CGPoint(x: 0, y: 4)); p.addLine(to: CGPoint(x: 4, y: 0)); p.addLine(to: CGPoint(x: 8, y: 4)) }.stroke(XP.group, lineWidth: 1.6).frame(width: 8, height: 6)
    }
}

struct XPHeart: View {
    let m: HeartModel
    private func icon(_ id: String) -> String {
        switch id { case "cpu": return "processor"; case "mem": return "memory"; case "disk": return "storage"; case "thermal": return "sensors"; case "battery": return "battery"; default: return "network" }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(m.sentence).type(.largeTitle).foregroundStyle(XP.title).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 14).padding(.vertical, 10).accessibilityAddTraits(.isHeader)
            XPScreen(pulse: m.pulse, line: m.line(200)) { if let h = m.health { Text("Health \(h) of 100").type(.footnote) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading").accessibilityValue(m.health.map { "Health \($0) of 100" } ?? "")
            if !m.lines.isEmpty {
                XPHead("What is driving it")
                ForEach(m.lines) { l in XPLevel(icon: icon(l.id), title: l.title, value: l.value, who: l.who, meter: l.meter, go: l.go) }
            }
            lately
            Toggle(isOn: m.awake) {
                VStack(alignment: .leading, spacing: 0) { Text("Keep Awake").type(.body); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(XP.c(0x444444)) }
            }
            .disabled(!m.canAwake).padding(.horizontal, 14).padding(.vertical, 8)
            Worn { s in if let x = s.heartExtra(m) { x } }
            ViewThatFits(in: .horizontal) { HStack(spacing: 10) { more }; VStack(spacing: 10) { more } }.buttonStyle(MainButton(kind: .soft)).padding(.horizontal, 12).padding(.top, 4).frame(maxWidth: 520)
        }
    }
    @ViewBuilder private var more: some View { Button("Health History", action: m.openHistory); Button("Temperatures", action: m.openHeat) }
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5 || m.uptime != nil {
            XPHead(h.count >= 55 ? "Last 90 seconds" : "Just now")
            VStack(alignment: .leading, spacing: 8) {
                if h.count > 5, let low = h.min(), let high = h.max() {
                    SparkLine(values: h).stroke(XP.beam, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)).padding(8).frame(height: 64).background(XP.screen).overlay { XPWell() }.accessibilityHidden(true)
                    Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.subheadline)
                }
                if let u = m.uptime { Text("On for \(Fmt.long(u))").type(.subheadline) }
            }
            .foregroundStyle(Color.black).padding(12).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { XP.line.frame(height: 1) }
        }
    }
}

struct XPSpace: View {
    let m: SpaceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if m.loading && m.groups.isEmpty { Waiting("This takes a moment on a full disk.") } else { XPDisk(picked: m.picked, total: m.total) }
            WinSpaceList(m: m)
        }
        .padding(.horizontal, Skins.tokens.pad)
    }
}
private struct XPDisk: View {
    let picked: Double, total: Double
    @EnvironmentObject private var link: MacLink
    var body: some View { if let v = link.vitals, v.diskTotal > 0 { pie(v) } }
    private func pie(_ v: Vitals) -> some View {
        let used = v.diskTotal - v.diskFree, could = max(0, min(total, used) - picked), stays = max(0, used - picked - could)
        let all: [(String, Double, Color)] = [("Staying", stays, XP.c(0x5C8FEA)), ("Ticked", picked, XP.c(0xF6A21E)), ("Could go", could, XP.c(0xFBE09A)), ("Free", v.diskFree, XP.c(0xF4F7FC))]
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { disk(all, v.diskTotal); key(all) }
            VStack(alignment: .leading, spacing: 10) { disk(all, v.diskTotal); key(all) }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color.white).overlay(Rectangle().strokeBorder(XP.field, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
    private func disk(_ all: [(String, Double, Color)], _ whole: Double) -> some View { XPPie(parts: all.map { (part: $0.1 / whole, color: $0.2) }).frame(width: 156, height: 104) }
    private func key(_ all: [(String, Double, Color)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(all.indices, id: \.self) { i in
                HStack(spacing: 7) {
                    Rectangle().fill(all[i].2).overlay(Rectangle().strokeBorder(XP.c(0x2A4F9A), lineWidth: 1)).frame(width: 13, height: 13)
                    Text(all[i].0).type(.footnote)
                    Spacer(minLength: 6)
                    Text(Fmt.bytes(all[i].1)).type(.footnote.weight(i == 1 ? .bold : .regular)).lineLimit(1).fixedSize()
                }
            }
        }
        .foregroundStyle(Color.black).frame(minWidth: 140)
    }
}

struct XPApps: View {
    let m: AppsModel
    var body: some View {
        WinApps(m: m) { byMemory, sort in
            HStack(spacing: 0) {
                name("App", on: false, right: false)
                head("Processor", !byMemory) { sort(false) }
                head("Memory", byMemory) { sort(true) }
            }
            .background { XP.down([(0, 0xF4F3EA), (0.8, 0xEBEADB), (1, 0xDEDBC8)]) }
        } cell: { a, on in
            HStack(spacing: 7) {
                XPix(a.system == true ? "computer" : "apps", 20)
                Text(a.name).type(.body).lineLimit(1).foregroundStyle(on ? Color.white : Color.black).padding(.horizontal, 4).padding(.vertical, 1).background { if on { Skins.tokens.accent } }
                Spacer(minLength: 4)
                Text(Fmt.pct(a.cpu)).type(.subheadline).lineLimit(1).fixedSize().frame(width: 66, alignment: .trailing)
                Text(Fmt.mem(a.memory)).type(.subheadline).lineLimit(1).fixedSize().frame(width: 78, alignment: .trailing)
            }
            .foregroundStyle(Color.black).padding(.horizontal, 9).frame(minHeight: 44)
        }
    }
    private func head(_ t: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { name(t, on: on, right: true) }.buttonStyle(PlainPress()).frame(width: 86).accessibilityLabel("Sort by \(t)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func name(_ t: String, on: Bool, right: Bool) -> some View {
        Text(t).type(.footnote).lineLimit(1).foregroundStyle(Color.black).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: right ? .trailing : .leading).frame(height: 36)
            .overlay(alignment: .bottom) { if on { XP.c(0xF7A21B).frame(height: 2) } else { XP.c(0xC7C3AC).frame(height: 1) } }
            .overlay(alignment: .trailing) { XP.c(0xC7C5B2).frame(width: 1, height: 20) }.contentShape(Rectangle())
    }
}

/// Search, what's pinned, one group at a time, and four tabs hanging over the bottom bar. Swipe sideways to change tabs.
struct XPTools: View {
    let m: ToolsModel
    @State private var here = 0
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var tall
    private var now: Int { min(here, max(0, m.groups.count - 1)) }

    var body: some View {
        if size >= .xxLarge || tall == .compact {
            VStack(alignment: .leading, spacing: 0) {
                search; if let f = m.found { lines(f, what: true) } else { pinned; ForEach(m.groups) { g in XPHead(g.name); lines(g.items, what: false) } }
                note
            }
            .padding(.top, 0 - 6 - Skins.tokens.gap)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                search
                if let f = m.found { ScrollView { lines(f, what: true) } } else {
                    pinned
                    if m.groups.indices.contains(now) {
                        XPHead(m.groups[now].name)
                        ScrollView { lines(m.groups[now].items, what: false); note }.id(now)
                            .gesture(SidePan(changed: { _, _ in }, ended: { d in
                                if d < -50, now < m.groups.count - 1 { here = now + 1 } else if d > 50, now > 0 { here = now - 1 }
                            }))
                        tabs
                    }
                }
            }
            .modifier(WinFill())
        }
    }
    private var search: some View {
        SearchBox("Search tools", text: m.query).padding(.horizontal, 10).padding(.vertical, 8).background(XP.face).overlay(alignment: .bottom) { XP.c(0xACA899).frame(height: 1) }
    }
    @ViewBuilder private var pinned: some View {
        XPHead(AnyView(Text("Pinned"))) { Button(action: m.editPins) { Text("Edit…").type(.subheadline).foregroundStyle(XP.link).contentShape(Rectangle().inset(by: -12)) }.buttonStyle(PlainPress()).accessibilityLabel("Edit pinned tools") }
        if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.body).foregroundStyle(XP.c(0x4B4B4B)).padding(12) } else {
            WinFour(m.pinned, gap: 0) { t in ToolOpen(t, plain: true) { XPRound(title: t.title, icon: t.icon, bare: true) } }.padding(.horizontal, 4).padding(.top, 5).padding(.bottom, 3)
        }
    }
    private func lines(_ items: [ToolsModel.Item], what: Bool) -> some View {
        VStack(spacing: 0) {
            if items.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.") }
            ForEach(items) { t in
                ToolOpen(t, plain: true) { XPLine(icon: t.icon, title: t.title, line: what ? t.what : t.brief, on: t.on) }.overlay(alignment: .bottom) { XP.line.frame(height: 1) }
            }
        }
    }
    @ViewBuilder private var note: some View { if let n = m.note { Text(n).type(.footnote).foregroundStyle(XP.c(0x4B4B4B)).fixedSize(horizontal: false, vertical: true).padding(12) } }
    private var tabs: some View {
        WinSpread(hang: true) { ForEach(m.groups.indices, id: \.self) { i in tab(m.groups[i].name, i) } }
            .padding(.horizontal, 2).frame(height: 46, alignment: .top).background(alignment: .top) { XP.c(0x6E7FA8).frame(height: 1) }.background(Color.white)
    }
    private func tab(_ name: String, _ i: Int) -> some View {
        let on = i == now, shape = UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4)
        return Button { here = i } label: {
            Text(name).font(XP.font(13, bold: on)).foregroundStyle(Color.black).lineLimit(1).fixedSize().padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: on ? 45 : 41)
                .background {
                    ZStack(alignment: .bottom) {
                        if on { Color.white; XP.c(0xF7A21B).frame(height: 4) } else { XP.down([(0, 0xDAD6C3), (1, 0xECE9D8)]) }
                    }
                    .clipShape(shape).overlay(shape.strokeBorder(XP.c(0x6E7FA8), lineWidth: 1))
                    .overlay(alignment: .top) { if on { Color.white.frame(height: 1).padding(.horizontal, 1) } }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).zIndex(on ? 1 : 0).accessibilityAddTraits(on ? .isSelected : [])
    }
}
