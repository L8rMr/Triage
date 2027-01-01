import SwiftUI
import Charts

// MARK: - Parts of pages

/// Name, value, and the reading as lip gloss. Who's behind it goes underneath.
struct SlumberLevel: View {
    let title: String, value: String, meter: Meter, gloss: String
    var who = ""
    var arrow = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { name.fixedSize(); Spacer(minLength: 6); amount.lineLimit(1).fixedSize(); if arrow { chevron } }
                VStack(alignment: .leading, spacing: 0) { name; amount }.frame(maxWidth: .infinity, alignment: .leading)
            }
            SlumberGloss(part: meter.fraction, mark: meter.mark, colors: Vanity.gloss(gloss))
            if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(Color.ink).multilineTextAlignment(.leading).contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
        .accessibilityValue([value, who, meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? ""].filter { !$0.isEmpty }.joined(separator: ". "))
    }
    private var name: some View { Text(title).type(.body.weight(.heavy)) }
    private var amount: some View { Text(value).type(.body) }
    private var chevron: some View { SlumberIcon(name: "chevron", side: 14).foregroundStyle(Color.phosphor) }
}

/// A plain flat bar in a pan's color, for lists of apps.
private struct SlumberBar9: View {
    let part: Double, color: Color
    var body: some View {
        Capsule().fill(Vanity.empty).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(color).frame(width: max(9, g.size.width * CGFloat(min(max(part, 0), 1)))) } }.frame(height: 9).accessibilityHidden(true)
    }
}

/// The four colors a list of apps goes round.
@MainActor private enum Round { static let four = ["heart", "files", "apps", "hardware"].map { Vanity.pan($0) } }

// MARK: - Home

struct SlumberHome: View {
    let m: HomeModel
    @Environment(\.wideShell) private var wide
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var custom = ThemeModel.shared
    private var large: Bool { type >= .xxLarge }

    var body: some View { if wide { page } else { compact } }

    // MARK: The compact: a lid with the mirror, a hinge, and four pans over the gloss

    private var compact: some View {
        VStack(spacing: 0) {
            lid
            hinge
            base
            if !m.tiles.isEmpty { more.padding(.top, 12) }
        }
        .padding(.horizontal, 10).padding(.top, -4)
    }

    private var lid: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(m.greeting).type(.body).foregroundStyle(Color.quiet)
                Text(m.sentence).type(.largeTitle).foregroundStyle(Color.phosphor).fixedSize(horizontal: false, vertical: true).dynamicTypeSize(...DynamicTypeSize.accessibility2).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 7)
            ForEach(m.needs) { n in Worn { $0.need(n) } }
            NewsIfAny(news: m.news, pad: 7)
            if custom.shown("home.heart") {
                SlumberMirror(bulbs: 5, reading: m.pulse) {
                    ZStack(alignment: .topLeading) {
                        m.line(106).padding(.horizontal, 6).padding(.top, 52)
                        SlumberCount(p: m.pulse, size: 52).padding(.leading, 18).padding(.top, 12).allowsHitTesting(false)
                    }
                    .padding(.bottom, 6).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 15)
        .background { SlumberLeaf(top: 34, foot: 14) }
    }

    private var hinge: some View {
        HStack {
            knuckle
            Spacer(minLength: 20)
            knuckle
        }
        .padding(.horizontal, 50).frame(height: 14).zIndex(1)
        .overlay(alignment: .trailing) { Worn { s in if s.extraOn("clips") { SlumberClip(size: 56).offset(x: 6, y: -3) } } }
        .overlay(alignment: .leading) { SlumberTwinkle(size: 18).offset(x: 7, y: 6) }
    }
    private var knuckle: some View {
        Capsule().fill(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex6: 0xC9CFDA), location: 0.4), .init(color: Color(hex6: 0x9AA3B2), location: 0.75), .init(color: Color(hex6: 0xE9EDF2), location: 1)], startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().strokeBorder(Vanity.metalEdge, lineWidth: 1)).frame(maxWidth: 80).frame(height: 18).accessibilityHidden(true)
    }

    private var base: some View {
        VStack(alignment: .leading, spacing: 8) {
            FourAcross(data: m.actions, gap: 2) { a in act(a) }.padding(.horizontal, -6)
            levels(1)
        }
        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 16)
        .background { SlumberLeaf(top: 14, foot: 30) }
    }
    private func act(_ a: HomeModel.Action) -> some View {
        Button(action: a.go) { SlumberRound(title: a.title, icon: a.icon, color: Vanity.pan(icon: a.icon)) }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func levels(_ across: Int) -> some View {
        if !m.levels.isEmpty {
            PairedRows(data: m.levels, columns: across, gap: 24, line: 7) { l in
                Button(action: l.go) { SlumberLevel(title: l.title, value: l.value, meter: l.meter, gloss: l.id) }.buttonStyle(PlainPress())
            }
            .redacted(reason: m.vitals == nil ? .placeholder : [])
        }
    }

    // MARK: The wide page

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) { hello; Spacer(minLength: 0); today.multilineTextAlignment(.trailing) }
                hello
            }
            ForEach(m.needs) { n in Worn { $0.need(n) } }
            NewsIfAny(news: m.news, pad: 0)
            if custom.shown("home.heart") {
                SlumberMirror(bulbs: 7, reading: m.pulse) {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) { SlumberCount(p: m.pulse, size: 84, stacked: true) }.padding(.leading, 24).allowsHitTesting(false)
                        m.line(176)
                    }
                    .padding(.vertical, 9).padding(.trailing, 14)
                }
                .padding(.top, 10)
            }
            levels(m.levels.count == 2 || m.width < 560 ? 2 : 3)
            if m.width > 760 && !large {
                HStack(spacing: 10) { ForEach(m.actions) { a in Button(action: a.go) { SlumberTile(title: a.title, icon: a.icon, color: Vanity.pan(icon: a.icon)) }.buttonStyle(PlainPress()).disabled(!a.enabled).opacity(a.enabled ? 1 : 0.45) } }
                    .fixedSize(horizontal: false, vertical: true)
            } else { FourAcross(data: m.actions, gap: 2) { a in act(a) } }
            if !m.tiles.isEmpty { more }
        }
        .padding(.horizontal, Skins.tokens.pad).padding(.top, 8)
    }
    private var hello: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(m.greeting).type(.largeTitle).foregroundStyle(Color.phosphor).accessibilityAddTraits(.isHeader)
            Text(m.sentence).type(.body).foregroundStyle(Color.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    private var today: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
            Text(Date(), style: .time)
        }
        .type(.body).foregroundStyle(Color.quiet).fixedSize()
    }

    // MARK: The palette: what's nice to know

    private var more: some View {
        PairedRows(data: m.tiles, columns: m.width > 560 ? 2 : 1, gap: 8, line: 8) { x in tile(x) }
            .padding(8)
            .background {
                let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
                ZStack {
                    shape.fill(LinearGradient(colors: [Palette.duo(0xFFC2DF, 0x5E1B45), Palette.duo(0xFF9CCB, 0x481635)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    shape.strokeBorder(Vanity.rim, lineWidth: 1.5)
                }
            }
    }
    private func tile(_ x: HomeModel.Tile) -> some View {
        Button(action: x.go) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    SlumberHeading(x.id == "screentime" ? "Screen time" : x.title); Spacer(minLength: 0)
                    if x.id == "screentime", let g = m.glance { Text(Fmt.span(g.todayTotal)).type(.body.weight(.heavy)) }
                }
                inside(x)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.ink).multilineTextAlignment(.leading).padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { let shape = RoundedRectangle(cornerRadius: 19, style: .continuous); ZStack { shape.fill(Vanity.paper); SlumberShade(shape: shape) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func inside(_ x: HomeModel.Tile) -> some View {
        if x.id == "screentime", let g = m.glance { screenTime(g) }
        else if x.id == "heartday", let g = m.glance { heartDay(g) }
        else { x.content }
    }

    private func screenTime(_ g: Glance) -> some View {
        let most = max(g.today.first?.secs ?? 1, 1), top = Array(g.today.prefix(4).enumerated())
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(top, id: \.element.id) { i, a in
                let color = Round.four[i % 4]
                if large {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text(a.name).type(.body); Spacer(minLength: 8); Text(Fmt.span(a.secs)).type(.body.weight(.heavy)) }
                        SlumberBar9(part: a.secs / most, color: color)
                    }
                } else {
                    HStack(spacing: 10) {
                        SlumberGem(colors: [color, color])
                        Text(a.name).type(.subheadline).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                        SlumberBar9(part: a.secs / most, color: color).frame(width: wide && m.width < 800 ? 34 : 84)
                        Text(Fmt.span(a.secs)).type(.subheadline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.8).frame(width: 62, alignment: .trailing)
                    }
                }
            }
            Chart(g.week) { d in
                BarMark(x: .value("Day", d.label), y: .value("Hours", d.secs / 3600)).foregroundStyle(d.label == "Today" ? Color.phosphor : Vanity.empty).cornerRadius(5)
            }
            .chartYAxis(.hidden).chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Color.quiet) } }.frame(height: 74)
        }
    }

    private func heartDay(_ g: Glance) -> some View {
        let high = g.heart.max { $0.bpm < $1.bpm }
        let when = high.map { ", \(Int($0.bpm)) at \(Date(timeIntervalSince1970: $0.t).formatted(date: .omitted, time: .shortened))" } ?? ""
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(Int(g.heartAvg)) average\(when)").type(.footnote).foregroundStyle(Color.quiet)
            Chart {
                ForEach(g.heart) { p in
                    AreaMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), yStart: .value("Low", 50.0), yEnd: .value("bpm", max(p.bpm, 50))).foregroundStyle(Palette.duo(0xFFC9E3, 0x6A1F4C)).interpolationMethod(.monotone)
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), y: .value("bpm", p.bpm)).foregroundStyle(Color.phosphor).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.4))
                }
                if let h = high {
                    PointMark(x: .value("Time", Date(timeIntervalSince1970: h.t)), y: .value("bpm", h.bpm)).symbol { Circle().fill(Color(hex6: 0xFFD36B)).overlay(Circle().strokeBorder(Vanity.plum, lineWidth: 2)).frame(width: 12, height: 12) }
                }
            }
            .chartYScale(domain: 50...max(120, g.heartPeak + 10)).chartYAxis(.hidden)
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()).foregroundStyle(Color.quiet) } }
            .frame(height: 104)
        }
    }
}

/// One half of the compact, on the case.
private struct SlumberLeaf: View {
    let top: CGFloat, foot: CGFloat
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: foot, bottomTrailingRadius: foot, topTrailingRadius: top, style: .continuous)
        ZStack { shape.fill(Vanity.rim).padding(-2); shape.fill(Vanity.page); WallpaperView().clipShape(shape); SlumberShade(shape: shape, strong: 1.3) }.accessibilityHidden(true)
    }
}
/// "78 bpm, Calm", on the glass.
struct SlumberCount: View {
    let p: PulseReading
    let size: CGFloat
    var stacked = false
    var body: some View {
        let lay = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        lay {
            Text(p.number).font(Vanity.big(size)).foregroundStyle(p.color).contentTransition(.numericText())
            HStack(alignment: .firstTextBaseline, spacing: 5) { Text(p.live ? "bpm," : "No").type(.body); Text(p.live ? p.word : "reading").type(.body.weight(.heavy)) }.foregroundStyle(Color.ink)
        }
        .lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityHidden(true)
    }
}
/// A tool as a card: its pan, then its name.
struct SlumberTile: View {
    let title: String, icon: String, color: Color
    var brief = ""
    var body: some View {
        HStack(spacing: 8) {
            SlumberPan(icon: icon, color: color, side: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).type(.subheadline.weight(.heavy)).foregroundStyle(Color.ink)
                if !brief.isEmpty { Text(brief).type(.caption2.weight(.heavy)).foregroundStyle(Color.phosphor) }
            }
            .multilineTextAlignment(.leading).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).padding(.vertical, 7).frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity, alignment: .leading).modifier(SlumberCard()).contentShape(Rectangle())
    }
}

// MARK: - Heart

struct SlumberHeart: View {
    let m: HeartModel
    private static let gloss = ["cpu": "processor", "mem": "memory", "disk": "storage", "thermal": "heat", "battery": "battery", "net": "network", "gpu": "network"]

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 3) {
                Text(m.sentence).type(m.sentence.count > 60 ? .title2 : .title).foregroundStyle(Color.phosphor).fixedSize(horizontal: false, vertical: true).dynamicTypeSize(...DynamicTypeSize.accessibility2).accessibilityAddTraits(.isHeader)
                if !facts.isEmpty { Text(facts).type(.subheadline).foregroundStyle(Color.quiet) }
            }
            mirror.padding(.top, 9)
            driving
            if m.width > 720 { HStack(alignment: .top, spacing: 14) { lately; awake } } else { lately; awake }
            Worn { s in if let x = s.heartExtra(m) { x } }
            ViewThatFits(in: .horizontal) { HStack(spacing: 10) { more.lineLimit(1) }; VStack(spacing: 10) { more } }.buttonStyle(MainButton(kind: .soft)).frame(maxWidth: 560)
        }
        .padding(.horizontal, Skins.tokens.pad).padding(.top, 8)
    }
    private var facts: String { [m.health.map { "Health \($0) of 100." }, m.uptime.map { "On for \(Fmt.long($0))." }].compactMap { $0 }.joined(separator: " ") }
    private var spoken: String { m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading" }

    @ViewBuilder private var mirror: some View {
        if m.width > 560 {
            SlumberMirror(bulbs: 7, reading: m.pulse) {
                HStack(spacing: 14) { SlumberCount(p: m.pulse, size: 104, stacked: true).padding(.leading, 24); m.line(196) }.padding(.vertical, 10).padding(.trailing, 14)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
        } else {
            SlumberMirror(bulbs: 5, reading: m.pulse) {
                VStack(alignment: .leading, spacing: 0) { SlumberCount(p: m.pulse, size: 72).padding(.leading, 18).padding(.top, 14); m.line(132).padding(.horizontal, 6).padding(.bottom, 8) }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
        }
    }

    @ViewBuilder private var driving: some View {
        if !m.lines.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                SlumberHeading("What's driving it")
                VStack(spacing: 0) {
                    ForEach(m.lines) { l in
                        Button(action: l.go) { SlumberLevel(title: l.title, value: l.value, meter: l.meter, gloss: Self.gloss[l.id] ?? "network", who: l.who, arrow: true) }.buttonStyle(RowPress())
                            .modifier(Placed(first: l.id == m.lines.first?.id, last: l.id == m.lines.last?.id))
                    }
                }
                .modifier(SlumberCard(clips: true))
            }
        }
    }

    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) { SlumberHeading(h.count >= 55 ? "Last 90 seconds" : "Just now"); Spacer(minLength: 8); Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.footnote).foregroundStyle(Color.quiet) }
                SparkLine(values: h).stroke(Color.phosphor, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)).frame(height: 44).accessibilityHidden(true)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).modifier(SlumberCard())
        }
    }
    private var awake: some View { AwakeSwitch(m: m).padding(.horizontal, 14).padding(.vertical, 8).modifier(SlumberCard()) }
    @ViewBuilder private var more: some View {
        Button("Health History", action: m.openHistory)
        Button("Temperatures", action: m.openHeat)
    }
}

// MARK: - Free Up Space

struct SlumberSpace: View {
    let m: SpaceModel
    @EnvironmentObject private var link: MacLink
    @Environment(\.dynamicTypeSize) private var type
    @State private var open: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let v = link.vitals, v.diskTotal > 0 {
                VStack(alignment: .leading, spacing: 3) {
                    SlumberGloss(part: 1 - v.diskFreeFraction, mark: 0.9)
                    ViewThatFits(in: .horizontal) {
                        HStack { used(v); Spacer(minLength: 8); free(v) }
                        VStack(alignment: .leading, spacing: 0) { used(v); free(v) }
                    }
                    .type(.footnote).foregroundStyle(Color.quiet)
                }
                .accessibilityElement(children: .combine)
            }
            if m.loading && m.groups.isEmpty { Waiting("This takes a moment on a full disk.") }
            if !m.groups.isEmpty {
                VStack(spacing: 0) { ForEach(m.groups) { g in row(g).modifier(Placed(first: g.id == m.groups.first?.id, last: g.id == m.groups.last?.id)) } }.modifier(SlumberCard(clips: true))
            }
            if m.trash > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 11) {
                        SlumberPan(icon: "trash", color: Vanity.pan("pinned"), side: 38).padding(-2)
                        VStack(alignment: .leading, spacing: 0) { Text("In the \(W.trash)").type(.body.weight(.heavy)); Text("Emptying it can't be undone").type(.footnote).foregroundStyle(Color.quiet) }
                        Spacer(minLength: 4)
                        Text(Fmt.bytes(m.trash)).type(.body.weight(.heavy)).lineLimit(1).fixedSize()
                    }
                    if m.canEdit { Button("Empty \(W.trash)…", role: .destructive, action: m.empty).buttonStyle(.word) }
                }
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, m.canEdit ? 2 : 12).frame(maxWidth: .infinity, alignment: .leading).modifier(SlumberCard())
            }
        }
        .padding(.horizontal, Skins.tokens.pad)
    }
    private func used(_ v: Vitals) -> some View { Text("\(Fmt.bytes(v.diskTotal - v.diskFree)) used") }
    private func free(_ v: Vitals) -> some View { Text("\(Fmt.bytes(v.diskFree)) free of \(Fmt.bytes(v.diskTotal))") }

    private func row(_ g: SpaceModel.Group) -> some View {
        let shown = open.contains(g.id), tall = type >= .accessibility1
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 11) {
                Button(action: g.toggle) { Worn { $0.check(g.state, enabled: true) }.padding(10).contentShape(Rectangle()) }.buttonStyle(PlainPress()).padding(-10)
                    .accessibilityLabel(g.title).accessibilityValue(g.state == .on ? "Ticked" : g.state == .some ? "Some ticked" : "Not ticked")
                Button { withAnimation(.easeOut(duration: 0.2)) { if shown { open.remove(g.id) } else { open.insert(g.id) } } } label: {
                    HStack(spacing: 9) {
                        if !tall { SlumberPan(icon: SlumberSpace.icon(g), color: Vanity.pan(g.state == .off ? "pinned" : "makeRoom"), side: 36).padding(-2) }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(g.title).type(.body.weight(.heavy))
                            Text(g.detail).type(.footnote).foregroundStyle(Color.quiet)
                            Text(g.safe ? "Safe to clear" : "Your call").type(.footnote).foregroundStyle(Color.quiet)
                            if tall { Text(Fmt.bytes(g.size)).type(.body.weight(.heavy)) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 2)
                        if !tall { Text(Fmt.bytes(g.size)).type(.body.weight(.heavy)).lineLimit(1).fixedSize() }
                        SlumberIcon(name: "chevron", side: 15).foregroundStyle(Color.phosphor).rotationEffect(.degrees(shown ? 90 : 0))
                    }
                }
                .buttonStyle(RowPress()).accessibilityHint(shown ? "Hides its files" : "Shows its files")
            }
            if shown {
                ForEach(g.parts) { p in
                    TickRow(m.isPicked(p.path)) { m.toggle(p.path) } label: {
                        HStack { Text(p.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 4); Text(Fmt.bytes(p.size)).foregroundStyle(Color.quiet) }.type(.subheadline)
                    }
                    .padding(.leading, 6).frame(minHeight: 40)
                }
                if g.hidden > 0 { Text("And \(g.hidden) smaller things").type(.footnote).foregroundStyle(Color.quiet).padding(.leading, 6) }
            }
        }
    }
    static func icon(_ g: SpaceModel.Group) -> String {
        switch g.id {
        case "olddl", "bigdl": return "download"
        case "logs": return "document"
        case "simcache": return "phone"
        default:
            let t = g.title.lowercased()
            return t.contains("backup") || t.contains("iphone") ? "phone" : t.contains("download") ? "download" : t.contains("browser") ? "browsers" : "storage"
        }
    }
}

// MARK: - Apps

/// What's running, biggest first: a letter in a pan, and how much of the biggest it is, in gloss. Tap one to quit it.
struct SlumberApps: View {
    let m: AppsModel
    @Environment(\.wideShell) private var wide
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if let a = m.worst, m.canEdit { Button("Quit \(a.name)") { m.quit(a) }.buttonStyle(MainButton()).frame(maxWidth: 420) }
            Choose("Sort by", m.byMemory, [("Processor", false), ("Memory", true)]).frame(maxWidth: 420)
            VStack(spacing: 0) { ForEach(m.apps) { a in row(a).modifier(Placed(first: a.id == m.apps.first?.id, last: a.id == m.apps.last?.id)) } }.modifier(SlumberCard(clips: true))
            Text(m.canEdit ? "Tap an app to quit it. \(W.os) itself stays open." : "View only. Turn on Full control in Triage › \(W.phonePage) on your \(W.mac) to quit apps from here.").type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, 4)
        }
        .padding(.horizontal, Skins.tokens.pad)
    }

    private var most: Double { max(m.apps.map { m.byMemory.wrappedValue ? $0.memory : $0.cpu }.max() ?? 1, 0.001) }
    private func color(_ a: AppInfo) -> Color {
        if a.system == true { return Vanity.pan("settings") }
        let all = ["hardware", "files", "apps", "tools", "makeRoom", "heart"], n = a.name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Vanity.pan(all[n % all.count])
    }

    private func row(_ a: AppInfo) -> some View {
        let can = m.canEdit && a.system != true, mem = m.byMemory.wrappedValue, tall = type >= .accessibility1
        // the number you sorted by is the big one
        let first = Text(mem ? Fmt.mem(a.memory) : Fmt.pct(a.cpu)).type(.body.weight(.heavy))
        let second = Text(mem ? "\(Fmt.pct(a.cpu)) processor" : Fmt.mem(a.memory)).type(.caption).foregroundStyle(Color.quiet)
        let name = Text(a.name).type(.body.weight(.heavy)).lineLimit(tall ? 3 : 1)
        let what = Text(a.system == true ? "\(W.os) itself" : "\(a.processes ?? 1) process\((a.processes ?? 1) == 1 ? "" : "es")").type(.caption).foregroundStyle(Color.quiet).lineLimit(tall ? 2 : 1)
        let tube = SlumberGloss(part: (mem ? a.memory : a.cpu) / most, colors: Vanity.gloss(mem ? "memory" : "processor"), tall: wide ? 24 : 16, cap: wide)
        return HStack(spacing: 10) {
            Button { if can { m.quit(a) } } label: {
                HStack(spacing: 11) {
                    if !tall { SlumberPan(letter: String(a.name.prefix(1)).uppercased(), color: color(a), side: 34).padding(-2) }
                    if tall { VStack(alignment: .leading, spacing: 2) { name; what; first; second; tube }.multilineTextAlignment(.leading) }
                    else if wide {
                        VStack(alignment: .leading, spacing: 0) { name; what }.frame(maxWidth: .infinity, alignment: .leading)
                        tube.frame(width: 150)
                        VStack(alignment: .trailing, spacing: 0) { first; second }.lineLimit(1).fixedSize().frame(minWidth: 88, alignment: .trailing)
                    } else {
                        // a phone hasn't the width for a tube beside a name, so it lies between them
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) { name; Spacer(minLength: 4); first.lineLimit(1).fixedSize() }
                            tube
                            HStack(spacing: 8) { what; Spacer(minLength: 4); second.lineLimit(1).fixedSize() }
                        }
                    }
                }
                .foregroundStyle(Color.ink)
            }
            .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityHint(can ? "Quits it, after asking" : "")
            if wide && !tall { Button("Quit") { m.quit(a) }.buttonStyle(.small).opacity(can ? 1 : 0).disabled(!can).accessibilityHidden(true) }
        }
        .swipes(can ? [SwipeAct(title: "Quit", icon: "close") { m.quit(a) }, SwipeAct(title: "Force", icon: "close", destructive: true) { m.force(a) }] : [])
        .contextMenu {
            if can {
                Button { m.quit(a) } label: { Label("Quit \(a.name)", systemImage: "xmark.circle") }
                Button(role: .destructive) { m.force(a) } label: { Label("Force Quit", systemImage: "bolt.slash") }
            }
        }
    }
}

// MARK: - Tools

/// Pans by the row, one color for each group. On an iPad each tool is a card.
struct SlumberTools: View {
    let m: ToolsModel
    @Environment(\.wideShell) private var wide
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            SearchBox("Find a tool", text: m.query).frame(maxWidth: wide ? 420 : .infinity)
            if let found = m.found {
                VStack(spacing: 0) {
                    if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(14) }
                    ForEach(found) { t in ToolOpen(t) { result(t) }.modifier(Placed(first: t.id == found.first?.id, last: t.id == found.last?.id)) }
                }
                .modifier(SlumberCard(clips: true)).padding(.top, 5)
            } else {
                HStack { SlumberHeading("Pinned"); Spacer(minLength: 8); Button("Edit", action: m.editPins).buttonStyle(.word) }.padding(.bottom, -10)
                if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.footnote).foregroundStyle(Color.quiet) } else { grid(m.pinned, nil) }
                ForEach(m.groups) { g in
                    SlumberHeading(g.name).padding(.top, 6)
                    grid(g.items, Vanity.pan(group: g.name))
                }
            }
            if let n = m.note { Text(n).type(.footnote).foregroundStyle(Color.quiet).padding(.top, 8) }
        }
        .padding(.horizontal, Skins.tokens.pad)
    }

    private func result(_ t: ToolsModel.Item) -> some View {
        HStack(spacing: 11) {
            SlumberPan(icon: t.icon, color: Vanity.pan(icon: t.icon), side: 34).padding(-2)
            VStack(alignment: .leading, spacing: 0) { Text(t.title).type(.body.weight(.heavy)); Text(t.what).type(.footnote).foregroundStyle(Color.quiet) }.multilineTextAlignment(.leading)
            Spacer(minLength: 2)
        }
        .foregroundStyle(Color.ink)
    }
    private func brief(_ t: ToolsModel.Item) -> String { t.id == "awake" ? t.brief : "" }

    @ViewBuilder private func grid(_ l: [ToolsModel.Item], _ color: Color?) -> some View {
        let big = type >= .accessibility1, large = type >= .xLarge
        if wide {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: large ? 220 : 178), spacing: 9)], spacing: 9) {
                ForEach(l) { t in ToolOpen(t, plain: true) { SlumberTile(title: t.title, icon: t.icon, color: color ?? Vanity.pan(icon: t.icon), brief: brief(t)) } }
            }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3, alignment: .top), count: big ? 2 : large ? 3 : 4), spacing: 9) {
                ForEach(l) { t in ToolOpen(t, plain: true) { SlumberRound(title: t.title, icon: t.icon, color: color ?? Vanity.pan(icon: t.icon), side: 50, brief: brief(t)) } }
            }
            .padding(.horizontal, -6)
        }
    }
}
