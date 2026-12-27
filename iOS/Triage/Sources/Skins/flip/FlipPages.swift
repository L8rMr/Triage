import SwiftUI

/// The number, its word, and the line, in the dark.
struct FlipWell: View {
    let p: PulseReading
    let line: (CGFloat) -> AnyView
    var height: CGFloat = 92, digits: CGFloat = 46
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.number).font(Clam.font(digits, .heavy)).foregroundStyle(Clam.onWell).lineLimit(1).fixedSize().frame(height: digits * 0.92)
                HStack(spacing: 4) { Text(p.live ? "bpm," : "No reading").foregroundStyle(Clam.onWellDim); if p.live { Text(p.word).foregroundStyle(Clam.onWell).fontWeight(.bold) } }.font(Clam.font(14, .medium)).lineLimit(1).fixedSize()
            }
            .padding(.leading, 13).accessibilityHidden(true)
            line(height - 12)
        }
        .frame(height: height).background { Well() }.clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct FlipHome: View {
    let m: HomeModel
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(m.greeting).type(.footnote).foregroundStyle(Clam.soft)
                    Text(m.sentence).type(.largeTitle).foregroundStyle(Clam.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                }
                ForEach(m.needs) { n in Worn { $0.need(n) } }
                NewsIfAny(news: m.news, pad: 0)
                if ThemeModel.shared.shown("home.heart") { FlipWell(p: m.pulse, line: m.line) }
                if !m.levels.isEmpty { levels }
            }
            .padding(.horizontal, 28).padding(.bottom, 6)
            ScreenEnd(top: false).padding(.top, -10)
            keys
            if !m.tiles.isEmpty {
                ScreenEnd(top: true)
                VStack(alignment: .leading, spacing: 0) {
                    FlipHeading("More about this computer").padding(.bottom, 4)
                    PairedRows(data: m.tiles, columns: m.width > 720 ? 2 : 1, gap: 24) { x in tile(x) }
                }
                .padding(.horizontal, 28).padding(.top, -8)
                ScreenEnd(top: false)
            }
            Color.clear.frame(height: 34).background { Plastic() }.padding(.bottom, -28)
        }
    }

    private var levels: some View {
        VStack(spacing: 0) {
            ForEach(m.levels) { l in
                Button(action: l.go) { FlipLevel(title: l.title, icon: l.icon, value: short(l), meter: l.meter, fill: l.id == "storage" ? Clam.lemon : l.id == "memory" ? Clam.lilac : Clam.leaf) }.buttonStyle(PlainPress())
                    .accessibilityValue(l.value).overlay(alignment: .top) { if l.id != m.levels.first?.id { Dots() } }
            }
        }
        .redacted(reason: m.vitals == nil ? .placeholder : [])
    }
    /// "82%": plugged in or not is on Heart.
    private func short(_ l: HomeModel.Level) -> String { l.id == "battery" ? l.value.components(separatedBy: ",")[0] : l.value }

    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 6) { Text(x.title).type(.body.weight(.bold)); x.content; Spacer(minLength: 0) }
                .foregroundStyle(Clam.ink).multilineTextAlignment(.leading).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Dots() }.contentShape(Rectangle())
        }
        .buttonStyle(PlainPress())
    }

    /// Below the hinge: the ring, or plain keys when the text is very large.
    private var keys: some View {
        VStack(spacing: 0) {
            Hinge().padding(.top, 5)
            if type >= .accessibility1 || m.actions.count != 4 {
                FourAcross(data: m.actions, gap: 10) { a in
                    Button(action: a.go) { Text(a.title).type(.body.weight(.bold)).foregroundStyle(Clam.ink).multilineTextAlignment(.center).padding(10).frame(maxWidth: .infinity, minHeight: 60).background { LitKey(off: !a.enabled) } }.buttonStyle(PlainPress()).disabled(!a.enabled)
                }
                .padding(.horizontal, 14).padding(.vertical, 18)
            } else {
                Ring(m: m).padding(.vertical, 14).frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) { if m.width < 500 { Charm().padding(.leading, 13) } }
            }
        }
        .background { Plastic() }
    }
}

/// Speed Up, Free Space, Volume, and Sleep around the heart.
private struct Ring: View {
    let m: HomeModel
    var body: some View {
        ZStack {
            Circle().fill(Clam.deep.opacity(0.28)).frame(width: 258, height: 258)
            Pearl(shape: Circle()).frame(width: 248, height: 248)
            Spokes().stroke(Clam.deep.opacity(0.34), lineWidth: 1.5).frame(width: 248, height: 248)
            key(0).offset(y: -87); key(1).offset(x: -83); key(2).offset(x: 83); key(3).offset(y: 87)
            Button(action: m.openHeart) {
                VStack(spacing: 1) { PearlIcon(name: "heart", side: 38); Text("Heart").font(Clam.font(14)).foregroundStyle(Clam.ink) }
                    .frame(width: 80, height: 80).background { ZStack { Circle().fill(Clam.lights[0].opacity(0.45)).padding(-5); Circle().fill(Clam.lcd); Circle().strokeBorder(Clam.thin, lineWidth: 5); Circle().strokeBorder(Clam.deep.opacity(0.7), lineWidth: 1) } }
                    .contentShape(Circle())
            }
            .buttonStyle(PlainPress()).accessibilityLabel("Heart")
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Quick actions")
    }
    private func key(_ i: Int) -> some View {
        let a = m.actions[i]
        return Button(action: a.go) {
            VStack(spacing: 2) { PearlIcon(name: a.icon, side: 30); Text(a.title).font(Clam.font(14)).foregroundStyle(Clam.print).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(width: 84, height: 70).opacity(a.enabled ? 1 : 0.45).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
        .accessibilityShowsLargeContentViewer { Label { Text(a.title) } icon: { Image(systemName: IconNames.find(a.icon).symbol) } }
    }
    private struct Spokes: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            for a in [45.0, 135, 225, 315] { let x = cos(a * .pi / 180), y = sin(a * .pi / 180); p.move(to: CGPoint(x: r.midX + x * 49, y: r.midY + y * 49)); p.addLine(to: CGPoint(x: r.midX + x * 119, y: r.midY + y * 119)) }
            return p
        }
    }
}
/// The little charm on its strap. It hangs still.
private struct Charm: View {
    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Clam.thin).overlay(Capsule().strokeBorder(Clam.deep, lineWidth: 1.5)).frame(width: 18, height: 6)
            Rectangle().fill(Clam.deep).frame(width: 1.5, height: 46)
            ForEach(0..<5, id: \.self) { i in
                Circle().fill([Clam.aqua, Clam.lilac, Clam.peach, Clam.lemon, Clam.leaf][i]).overlay(Circle().strokeBorder(Clam.print, lineWidth: 1.5)).frame(width: 14, height: 14)
            }
            Rectangle().fill(Clam.print).frame(width: 1.5, height: 6)
            RoundedRectangle(cornerRadius: 9).fill(Color(hex6: 0x9B7BE8)).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Clam.print, lineWidth: 1.5)).frame(width: 32, height: 29)
                .overlay { RoundedRectangle(cornerRadius: 5).fill(Clam.glass).frame(width: 23, height: 18).overlay { Smile().stroke(Clam.lights[0], style: StrokeStyle(lineWidth: 2, lineCap: .round)).frame(width: 13, height: 8) } }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct Smile: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.minY + 1)); p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 1))
            p.move(to: CGPoint(x: r.midX - 3, y: r.maxY - 2)); p.addQuadCurve(to: CGPoint(x: r.midX + 3, y: r.maxY - 2), control: CGPoint(x: r.midX, y: r.maxY + 1))
            return p
        }
    }
}

struct FlipHeart: View {
    let m: HeartModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(m.sentence).type(.title).foregroundStyle(Clam.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(m.pulse.number).font(Clam.font(72, .heavy)).foregroundStyle(Clam.onWell)
                    Text("bpm").font(Clam.font(16, .medium)).foregroundStyle(Clam.onWellDim)
                    Spacer(minLength: 4)
                    if m.pulse.live { Text(m.pulse.word).font(Clam.font(20, .heavy)).foregroundStyle(Clam.onWell) }
                }
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 14).frame(height: 78)
                .accessibilityElement(children: .ignore).accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
                m.line(118).padding(.bottom, 10).accessibilityHidden(true)
            }
            .background { Well() }.clipShape(RoundedRectangle(cornerRadius: 12))
            if !facts.isEmpty { Text(facts).type(.footnote).foregroundStyle(Clam.soft) }
            if !m.lines.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    FlipHeading("What's driving it").padding(.bottom, 4)
                    ForEach(m.lines) { l in
                        Button(action: l.go) { FlipLevel(title: l.title, icon: HeartIcon.of(l.id), value: l.value, meter: l.meter, fill: fill(l.id), who: l.who) }.buttonStyle(PlainPress()).overlay(alignment: .top) { Dots() }
                    }
                }
            }
            lately
            AwakeSwitch(m: m).overlay(alignment: .top) { Dots().offset(y: -7) }
            ViewThatFits(in: .horizontal) { HStack(spacing: 10) { more }; VStack(spacing: 10) { more } }.buttonStyle(MainButton(kind: .soft)).lineLimit(1).frame(maxWidth: 560)
        }
        .padding(.horizontal, 28)
    }
    private var facts: String { [m.health.map { "Health \($0) of 100." }, m.uptime.map { "On for \(Fmt.long($0))." }].compactMap { $0 }.joined(separator: " ") }
    private func fill(_ id: String) -> Color { ["disk": Clam.lemon, "mem": Clam.lilac, "battery": Clam.leaf, "thermal": Clam.peach][id] ?? Clam.aqua }
    @ViewBuilder private var more: some View {
        Button("Health History", action: m.openHistory)
        Button("Temperatures", action: m.openHeat)
    }
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            VStack(alignment: .leading, spacing: 8) {
                HStack { FlipHeading("Just now"); Spacer(); Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.footnote).foregroundStyle(Clam.soft) }
                SparkLine(values: h).stroke(Clam.lights[0], style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(height: 40).padding(10).background { Well() }.accessibilityHidden(true)
            }
        }
    }
}

struct FlipTools: View {
    let m: ToolsModel
    @Environment(\.horizontalSizeClass) private var wide
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Search tools", text: m.query).padding(.horizontal, 28)
            if let found = m.found {
                VStack(spacing: 0) {
                    if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(.top, 14) }
                    ForEach(found) { t in ToolOpen(t) { GoRow(icon: t.icon, title: t.title, detail: t.what) }.modifier(Placed(first: t.id == found.first?.id, last: t.id == found.last?.id)) }
                }
                .padding(.horizontal, 28).padding(.top, 8)
            } else {
                HStack { FlipHeading("Pinned"); Spacer(); Button("Edit", action: m.editPins).buttonStyle(.word) }.padding(.horizontal, 28).padding(.top, 4)
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.footnote).foregroundStyle(Clam.soft).padding(.horizontal, 28) } else { grid(m.pinned) }
                ForEach(m.groups) { g in FlipHeading(g.name).padding(.horizontal, 28).padding(.top, 12).padding(.bottom, 6); grid(g.items) }
                if let n = m.note { Text(n).type(.footnote).foregroundStyle(Clam.soft).padding(.horizontal, 28).padding(.top, 14) }
            }
        }
    }
    private func grid(_ l: [ToolsModel.Item]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: type >= .accessibility1 ? 2 : type >= .xLarge ? 3 : wide == .regular ? 7 : 4), spacing: 6) {
            ForEach(l) { t in ToolOpen(t, plain: true) { Worn { $0.toolTile(ToolTile(title: t.title, brief: t.id == "awake" ? t.brief : "", icon: t.icon, on: t.on)) } } }
        }
        .padding(.horizontal, 18)
    }
}
