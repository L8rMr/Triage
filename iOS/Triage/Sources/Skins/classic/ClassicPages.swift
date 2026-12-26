import SwiftUI
import Charts

// MARK: - Parts

/// Flat, with a hairline. Tiles have 16-point corners; lists are rounder, as iOS drew them.
struct ClassicCard: ViewModifier {
    var radius: CGFloat = 16
    var clips = false
    private static let rim = Palette.duo(0xDDE2E8, 0x1A2D52)
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let c = content.background(Skins.tokens.surface, in: shape)
        if clips { c.clipShape(shape).overlay(shape.strokeBorder(Self.rim, lineWidth: 1).allowsHitTesting(false)) }
        else { c.overlay(shape.strokeBorder(Self.rim, lineWidth: 1).allowsHitTesting(false)) }
    }
}

struct ClassicRule: View { var body: some View { Rectangle().fill(Skins.tokens.line).frame(height: 1).accessibilityHidden(true) } }

/// A small heading in spaced capitals.
private struct ClassicCaps: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).type(.caption.weight(.bold)).kerning(1).foregroundStyle(Color.quiet).accessibilityLabel(text).accessibilityAddTraits(.isHeader)
    }
}

/// A thick capsule in the reading's color, with a small cut where Triage speaks up.
struct ClassicLevel: View {
    let part: Double
    let color: Color
    var mark: Double? = nil
    var tall: CGFloat = 7
    var body: some View {
        let t = Skins.tokens
        GeometryReader { g in
            let w = g.size.width, f = CGFloat(min(max(part, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(t.track)
                Capsule().fill(color).frame(width: max(tall, w * f))
                if let k = mark {
                    Rectangle().fill(t.surface).frame(width: 4).overlay { Rectangle().fill(t.dim).frame(width: 1) }.offset(x: w * CGFloat(min(max(k, 0), 1)) - 2)
                }
            }
        }
        .frame(height: tall).accessibilityHidden(true)
    }
}

/// iOS's switch, in the middle of its row whatever's beside it.
struct ClassicSwitch: View {
    let on: Bool, enabled: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Capsule().fill(on ? Skins.tokens.action : Palette.duo(0xC3CAD3, 0x43547F)).frame(width: 62, height: 28)
            .overlay(alignment: on ? .trailing : .leading) { Capsule().fill(Color.white).frame(width: 38, height: 24).padding(2) }
            .opacity(enabled ? 1 : 0.45).animation(still ? nil : .snappy(duration: 0.2), value: on)
    }
}

/// One file: its picture, name, when, and how big. The biggest text puts the size under the name.
struct ClassicFile: View {
    let f: FileLook
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let t = Skins.tokens, tall = type >= .accessibility1
        HStack(spacing: 12) {
            if f.picking { Worn { $0.check(f.picked ? .on : .off, enabled: true) } }
            Group { if let x = f.thumb { x } else { Icon(f.icon).font(.system(size: 22)).foregroundStyle(f.folder ? Color.folder : t.dim) } }.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.name).type(.body).lineLimit(tall ? 3 : 1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.caption).foregroundStyle(t.dim).lineLimit(tall ? 3 : 1) }
                if tall && !f.size.isEmpty { size }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if !tall && !f.size.isEmpty { size }
        }
        .foregroundStyle(t.ink).contentShape(Rectangle())
    }
    private var size: some View { Text(f.size).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet).lineLimit(1) }
}

/// A small card with an icon and a word: Home's four, and pinned tools.
struct ClassicQuick: View {
    let look: RoundLook
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: ClassicSkin.symbol(look.icon)).type(.title3.weight(.regular)).foregroundStyle(look.on ? Skins.tokens.selectionInk : Color.phosphor).frame(minHeight: 26)
            Text(look.title).type(.caption.weight(.semibold)).foregroundStyle(look.on ? Skins.tokens.selectionInk : Color.ink).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity)
        .modifier(ClassicCard()).overlay { if look.on { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.phosphor, lineWidth: 1) } }
        .opacity(enabled ? 1 : 0.45).contentShape(Rectangle())
    }
}

/// Tiles that share a row's height, so their edges line up.
private struct ClassicGrid: View {
    let all: [AnyView]
    let across: Int
    var gap: CGFloat = 14
    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(Array(stride(from: 0, to: all.count, by: max(across, 1))), id: \.self) { start in
                GridRow {
                    ForEach(0..<max(across, 1), id: \.self) { i in
                        if start + i < all.count { all[start + i].frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) }
                        else { Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                    }
                }
            }
        }
    }
}

// MARK: - Home

struct ClassicHome: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 30
    @ScaledMetric(relativeTo: .largeTitle) private var heartBig: CGFloat = 38

    private var across: Int { m.width > 1000 ? 3 : m.width > 640 ? 2 : 1 }
    /// The numbers you check most sit two by two on a phone, so they're all on the first screen. Large text keeps one to a row.
    private var pairs: Bool { across == 1 && m.width >= 350 && type < .xxLarge }
    private var lost: Bool { !m.connected && m.vitals != nil }
    private var waiting: RedactionReasons { m.vitals == nil ? .placeholder : [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            top
            if !m.needs.isEmpty { VStack(spacing: 12) { ForEach(m.needs) { n in Worn { $0.need(n) } } } }
            readings
            VStack(alignment: .leading, spacing: 10) { ClassicCaps("Quick actions"); quick }
            Worn { s in if let x = s.homeExtra(m) { x } }
            if !m.tiles.isEmpty {
                VStack(alignment: .leading, spacing: 10) { ClassicCaps("At a glance"); ClassicGrid(all: m.tiles.map(glance), across: across) }
            }
        }
        .padding(.horizontal, Skins.tokens.pad)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day())).type(.caption).foregroundStyle(Color.quiet)
            Text(m.greeting).type(.largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(line).type(.subheadline).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) { m.news }.padding(.top, 2)
        }
    }

    /// "MacBook Pro is running easy. Nothing needs you right now."
    private var line: String {
        guard m.connected, m.pulse.live, m.needs.isEmpty, m.pulse.bpm < 100 else { return m.sentence }
        return m.pulse.bpm < 80 ? "\(m.computer) is running easy. Nothing needs you right now." : "\(m.computer) is working, but nothing's urgent."
    }

    private var quick: some View {
        ClassicGrid(all: m.actions.map { a in
            AnyView(Button(action: a.go) { ClassicQuick(look: RoundLook(title: a.title, icon: a.icon)) }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine))
        }, across: type >= .accessibility1 ? 2 : 4, gap: 10)
    }

    // MARK: The readings

    @ViewBuilder private var readings: some View {
        let all = now
        if pairs {
            VStack(spacing: 14) {
                // an odd one out (a desktop computer has no battery) goes first, full width
                let odd = all.count % 2
                if odd == 1 { all[0] }
                if all.count > 1 { ClassicGrid(all: Array(all.dropFirst(odd)), across: 2) }
            }
        } else { ClassicGrid(all: all, across: across) }
    }

    private var now: [AnyView] {
        var out: [AnyView] = []
        if custom.shown("home.heart") { out.append(AnyView(heart)) }
        for l in m.levels {
            switch l.id {
            case "storage": out.append(AnyView(storage(l)))
            case "memory": out.append(AnyView(memory(l)))
            default: out.append(AnyView(battery(l)))
            }
        }
        return out
    }

    private var heart: some View {
        let c: Color = lost ? Color.amber : m.pulse.live ? m.pulse.color : Color.phosphor, word = ClassicWords.status(m.pulse)
        return tile("Heart", "heart.fill", tint: c, go: m.openHeart) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(lost ? "---" : m.pulse.live ? m.pulse.number : "72").font(.hero(heartBig)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6).redacted(reason: waiting)
                Text("bpm").type(.caption.monospaced()).foregroundStyle(Color.quiet)
                Spacer(minLength: 0)
                if !pairs || lost { Text(word).type(.subheadline.weight(.semibold)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.5) }
            }
            m.line(60).allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(word.lowercased())" : lost ? "Heart, no signal" : "Heart, waiting for the first reading")
        .accessibilityHint("Opens Heart").accessibilityAddTraits(.isButton)
    }

    private func storage(_ l: HomeModel.Level) -> some View {
        let v = m.vitals, used = l.meter.fraction, c = Color.vital(max(0, used - 0.3) / 0.65)
        return tile("Storage", "internaldrive.fill", tint: c, arrow: true, go: l.go) {
            figure(Fmt.bytes(v?.diskFree ?? 240e9), "free of \(Fmt.bytes(v?.diskTotal ?? 500e9))", l, c)
        }
        .accessibilityHint("Opens Free Up Space")
    }

    private func memory(_ l: HomeModel.Level) -> some View {
        let v = m.vitals, c = Color.vital(max(0, l.meter.fraction - 0.4) / 0.55), swap = v?.swap ?? 0
        return tile("Memory", "memorychip.fill", tint: c, go: l.go) {
            figure(Fmt.mem(v?.memUsed ?? 9e9), "of \(Fmt.mem(v?.memTotal ?? 16e9))" + (swap > 0 ? ", swap \(Fmt.mem(swap))" : ""), l, c)
        }
        .accessibilityHint("Shows which apps use the most memory")
    }

    @ViewBuilder private func battery(_ l: HomeModel.Level) -> some View {
        if let b = m.vitals?.battery {
            let low = b.percent < 20 && !b.onAC, c = low ? Color.coral : Color.phosphor
            let bits: [String?] = [b.charging ? "Charging" : b.onAC ? "Plugged in" : "Not plugged in", b.health.flatMap { $0 > 0 ? "health \(Int($0))%" : nil }, b.cycles.flatMap { $0 > 0 ? "\($0) cycles" : nil }]
            tile(l.title, "battery.100percent", tint: c, go: l.go) { figure("\(Int(b.percent))%", bits.compactMap { $0 }.joined(separator: ", "), l, c) }
        }
    }

    @ViewBuilder private func figure(_ value: String, _ words: String, _ l: HomeModel.Level, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(value).font(.hero(big)).lineLimit(1).minimumScaleFactor(0.5)
            Text(words).type(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .redacted(reason: waiting)
        ClassicLevel(part: m.vitals == nil ? 0.5 : l.meter.fraction, color: c, mark: l.meter.mark)
            .accessibilityElement().accessibilityHidden(l.meter.mark == nil).accessibilityLabel(l.meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }

    private func tile<C: View>(_ title: String, _ symbol: String, tint: Color, arrow: Bool = false, go: @escaping () -> Void, @ViewBuilder _ content: () -> C) -> some View {
        let inside = content()
        return Button(action: go) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                    Text(title.uppercased()).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if arrow { Image(systemName: "arrow.up.right").foregroundStyle(Color.quiet) }
                }
                .type(.caption.weight(.bold)).foregroundStyle(tint)
                inside
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading).foregroundStyle(Color.ink)
            .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(ClassicCard()).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).accessibilityElement(children: .combine)
    }

    // MARK: At a glance

    private func glance(_ x: HomeModel.Tile) -> AnyView {
        guard let g = m.glance else { return AnyView(tile(x.title, "circle", tint: Color.phosphor, go: x.go) { x.content }) }
        switch x.id {
        case "screentime": return AnyView(tile(x.title, "hourglass", tint: Color.phosphor, go: x.go) { screenTime(g) })
        case "heartday": return AnyView(tile(x.title, "waveform.path.ecg", tint: Color.phosphor, go: x.go) { heartDay(g) })
        case "uptime": return AnyView(tile(x.title, "power", tint: Color.phosphor, go: x.go) { uptime(g) })
        case "computer": return AnyView(tile(x.title, W.symbol, tint: Color.phosphor, go: x.go) { computer(g) })
        case "hungry": return AnyView(tile(x.title, "flame.fill", tint: Color.amber, go: x.go) { hungry(g) })
        default: return AnyView(tile(x.title, "circle", tint: Color.phosphor, go: x.go) { x.content })
        }
    }

    @ViewBuilder private func screenTime(_ g: Glance) -> some View {
        Text(Fmt.span(g.todayTotal)).font(.hero(big))
        let most = max(g.today.first?.secs ?? 1, 1)
        ForEach(g.today.prefix(5)) { a in
            if type < .xxLarge {
                HStack(spacing: 8) {
                    Text(a.name).type(.caption).lineLimit(1).frame(width: 96, alignment: .leading)
                    ClassicLevel(part: a.secs / most, color: Color.phosphor)
                    Text(Fmt.span(a.secs)).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet).frame(width: 56, alignment: .trailing)
                }
            } else {
                // bigger text: name and time on one line, the bar under them, nothing cut off
                VStack(alignment: .leading, spacing: 3) {
                    HStack { Text(a.name).type(.caption); Spacer(minLength: 8); Text(Fmt.span(a.secs)).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet) }
                    ClassicLevel(part: a.secs / most, color: Color.phosphor)
                }
            }
        }
        Chart(g.week) { d in
            BarMark(x: .value("Day", d.label), y: .value("Hours", d.secs / 3600))
                .foregroundStyle(Color.phosphor.opacity(d.label == "Today" ? 1 : 0.35)).cornerRadius(3)
        }
        .chartYAxis(.hidden).chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Color.quiet) } }
        .frame(height: 74)
    }

    @ViewBuilder private func heartDay(_ g: Glance) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(Int(g.heartAvg))").font(.hero(big))
            Text("bpm average").type(.caption).foregroundStyle(Color.quiet)
            Spacer(minLength: 4)
            Text("peak \(Int(g.heartPeak))").type(.caption.monospacedDigit()).foregroundStyle(Color.pulse(g.heartPeak))
        }
        Chart(g.heart) { p in
            AreaMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), yStart: .value("low", 50.0), yEnd: .value("bpm", max(p.bpm, 50.0)))
                .foregroundStyle(LinearGradient(colors: [Color.phosphor.opacity(0.35), Color.phosphor.opacity(0)], startPoint: .top, endPoint: .bottom)).interpolationMethod(.monotone)
            LineMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), y: .value("bpm", p.bpm))
                .foregroundStyle(Color.phosphor).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2))
        }
        .chartYScale(domain: 50...max(120, g.heartPeak + 10))
        .chartYAxis { AxisMarks(values: [60.0, 100.0]) { _ in AxisGridLine().foregroundStyle(Color.stroke); AxisValueLabel().foregroundStyle(Color.quiet) } }
        .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()).foregroundStyle(Color.quiet) } }
        .frame(height: 96)
    }

    @ViewBuilder private func uptime(_ g: Glance) -> some View {
        let up = Date().timeIntervalSince1970 - (g.boot ?? Date().timeIntervalSince1970)
        Text(Fmt.span(up)).font(.hero(big))
        VStack(alignment: .leading, spacing: 4) {
            if let b = g.boot { Text("since \(Date(timeIntervalSince1970: b).formatted(date: .abbreviated, time: .shortened))") }
            if let beats = g.beats { Text("≈ \(Int(beats).formatted()) heartbeats since then").foregroundStyle(Color.phosphor) }
            Text(up > 14 * 86_400 ? "A restart would freshen things up." : "Fresh enough. No restart needed.")
        }
        .type(.caption).foregroundStyle(Color.quiet)
    }

    @ViewBuilder private func computer(_ g: Glance) -> some View {
        if let s = g.setup {
            let c = Calendar.current.dateComponents([.year, .month], from: Date(timeIntervalSince1970: s), to: Date())
            Text("\(c.year ?? 0)y \(c.month ?? 0)m old").font(.hero(big)).lineLimit(1).minimumScaleFactor(0.6)
        } else if let n = g.model { Text(n).type(.title3.weight(.bold)) }
        VStack(alignment: .leading, spacing: 5) {
            if let c = g.chip { fact("cpu", c) }
            if let r = g.memTotal { fact("memorychip", "\(Fmt.mem(r)) memory") }
            if let o = g.os { fact(W.pc ? "pc" : "apple.logo", o) }
        }
        .type(.caption).foregroundStyle(Color.quiet)
    }
    private func fact(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) { Image(systemName: symbol).frame(width: 18); Text(text) }
    }

    @ViewBuilder private func hungry(_ g: Glance) -> some View {
        let apps = g.hungry.filter { $0.system != true }
        if let first = apps.first {
            VStack(alignment: .leading, spacing: 2) {
                Text(first.name).type(.title3.weight(.bold))
                Text("busiest app \(Int(first.share * 100))% of the time").type(.caption).foregroundStyle(Color.quiet)
            }
        }
        ForEach(apps.dropFirst().prefix(3)) { a in
            HStack { Text(a.name); Spacer(minLength: 8); Text("\(Int(a.share * 100))%").monospacedDigit().foregroundStyle(Color.quiet) }.type(.caption)
        }
        if let sys = g.hungry.first(where: { $0.system == true }) {
            Text("\(W.os) itself (indexing, updates, and backups) led \(Int(sys.share * 100))% of the time.").type(.caption2).foregroundStyle(Color.quiet)
        }
    }
}

// MARK: - Heart

/// The bedside monitor in a card, the vitals behind it, the battery, and what's working hardest.
struct ClassicHeart: View {
    let m: HeartModel
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .largeTitle) private var hero: CGFloat = 64
    private var lost: Bool { m.vitals != nil && !m.pulse.live }
    private var tint: Color { lost ? Color.amber : m.pulse.live ? m.pulse.color : Color.phosphor }
    private var rows: [HeartModel.Line] { m.lines.filter { $0.id != "battery" } }

    var body: some View {
        VStack(spacing: 16) {
            if m.vitals == nil { listening }
            else if m.width > 720 {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) { monitor; battery; more }
                    VStack(spacing: 16) { vitals; hardest }
                }
            } else { monitor; vitals; battery; hardest; more }
            Worn { s in if let x = s.heartExtra(m) { x } }
        }
        .padding(.horizontal, Skins.tokens.pad)
    }

    /// The same flat trace a monitor shows before the leads are on.
    private var listening: some View {
        VStack(spacing: 12) { m.line(120); Text(m.sentence).type(.callout).foregroundStyle(Color.quiet) }.padding(.top, 60).frame(maxWidth: .infinity)
    }

    private var monitor: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 8) { number; Spacer(minLength: 4); state(.trailing).padding(.top, 2) }
                VStack(alignment: .leading, spacing: 8) { number; state(.leading) }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            m.line(type >= .accessibility1 ? 110 : 150).padding(.bottom, 10).accessibilityHidden(true)
            lately
            Text(m.sentence).type(.callout).foregroundStyle(lost ? Color.amber : Color.ink).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 16)
            ClassicRule()
            Toggle(isOn: m.awake) {
                HStack(spacing: 12) {
                    Image(systemName: "antenna.radiowaves.left.and.right").foregroundStyle(Color.quiet)
                    VStack(alignment: .leading, spacing: 1) { Text("Keep Awake"); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(Color.quiet) }
                }
            }
            .disabled(!m.canAwake).padding(16)
        }
        .modifier(ClassicCard(clips: true))
    }

    private var number: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("HR").type(.caption2.weight(.bold).monospaced()).foregroundStyle(tint.opacity(0.85))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(lost ? "---" : m.pulse.number).font(.hero(hero)).contentTransition(.numericText(value: m.pulse.bpm)).foregroundStyle(tint)
                    .shadow(color: scheme == .dark && !lost ? tint.opacity(0.5) : Color.clear, radius: 12).lineLimit(1)
                Text("bpm").type(.subheadline.monospaced()).foregroundStyle(Color.quiet)
            }
        }
        .fixedSize().accessibilityElement(children: .ignore)
        .accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(ClassicWords.status(m.pulse).lowercased())" : "Heart, no signal")
    }

    private func state(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 4) {
            Text(ClassicWords.status(m.pulse)).type(.headline).foregroundStyle(tint)
            Group {
                if let h = m.health { Text("Health \(h) of 100") }
                if let u = m.uptime { Text("Up \(Fmt.span(u))") }
            }
            .type(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
        }
        .fixedSize()
    }

    /// The last minute and a half, under the trace.
    @ViewBuilder private var lately: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5, let low = h.min(), let high = h.max() {
            VStack(spacing: 6) {
                HStack { Text(h.count >= 55 ? "HR, last 90 s" : "HR, just now"); Spacer(minLength: 8); Text("\(Int(low.rounded())) to \(Int(high.rounded()))") }
                    .lineLimit(1).minimumScaleFactor(0.6).type(.caption2.monospaced()).foregroundStyle(Color.quiet)
                ZStack {
                    ClassicHills(values: h).fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    SparkLine(values: h).stroke(tint, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                }
                .frame(height: 34).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.bottom, 14)
        }
    }

    private var vitals: some View {
        VStack(alignment: .leading, spacing: 16) {
            ClassicCaps("Vitals")
            ForEach(rows) { l in
                let f = m.vitals?.factors?.first { $0.id == l.id }, stress = f?.stress ?? 0
                Button(action: l.go) { vital(l, f?.channel ?? "", Color.vital(stress)) }.buttonStyle(PlainPress())
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).modifier(ClassicCard())
    }

    private func vital(_ l: HeartModel.Line, _ channel: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    if !channel.isEmpty { Text(channel).type(.caption2.weight(.bold).monospaced()).foregroundStyle(c).frame(minWidth: 42, alignment: .leading) }
                    Text(l.title).type(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Text(l.value).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                    Image(systemName: "chevron.right").type(.caption2.weight(.semibold)).foregroundStyle(Color.hint)
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(channel.isEmpty ? l.title : "\(channel), \(l.title)").type(.subheadline.weight(.semibold))
                    Text(l.value).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ClassicLevel(part: l.meter.fraction, color: c, mark: l.meter.mark, tall: 5)
            if !l.who.isEmpty { Text(l.who).type(.caption).foregroundStyle(Color.quiet) }
        }
        .foregroundStyle(Color.ink).multilineTextAlignment(.leading).contentShape(Rectangle().inset(by: -6)).accessibilityElement(children: .combine)
        .accessibilityValue(l.meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }

    @ViewBuilder private var battery: some View {
        if let l = m.lines.first(where: { $0.id == "battery" }), let b = m.vitals?.battery {
            let low = b.percent < 20 && !b.onAC, c = low ? Color.coral : Color.phosphor
            Button(action: l.go) {
                HStack(spacing: 14) {
                    Image(systemName: b.charging ? "battery.100percent.bolt" : b.percent < 20 ? "battery.25percent" : "battery.75percent").type(.title2.weight(.regular)).foregroundStyle(c)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(l.title) \(l.value)").type(.subheadline.weight(.semibold))
                        ClassicLevel(part: l.meter.fraction, color: c, mark: l.meter.mark, tall: 5)
                        Text(l.who).type(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .foregroundStyle(Color.ink).multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity, alignment: .leading).modifier(ClassicCard()).contentShape(Rectangle())
            }
            .buttonStyle(PlainPress()).accessibilityElement(children: .combine)
        }
    }

    /// Tapping it opens Apps, where each one can be quit.
    @ViewBuilder private var hardest: some View {
        let top = Array((m.vitals?.top ?? []).prefix(5))
        if !top.isEmpty {
            Button(action: m.lines.first(where: { $0.id == "cpu" })?.go ?? {}) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack { ClassicCaps("Working hardest"); Spacer(minLength: 8); Image(systemName: "arrow.up.right").type(.caption.weight(.bold)).foregroundStyle(Color.quiet) }
                    ForEach(top) { a in app(a) }
                }
                .foregroundStyle(Color.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading).modifier(ClassicCard()).contentShape(Rectangle())
            }
            .buttonStyle(PlainPress()).accessibilityElement(children: .combine).accessibilityHint("Opens Apps, where you can quit one")
        }
    }
    private func app(_ a: AppInfo) -> some View {
        let c = Color.vital(min(a.cpu / 100, 1))
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text(a.name).type(.subheadline).lineLimit(1)
                Spacer(minLength: 8)
                Text(Fmt.pct(a.cpu)).type(.subheadline.monospacedDigit()).foregroundStyle(c)
                Text(Fmt.mem(a.memory)).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet).frame(minWidth: 72, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(a.name).type(.subheadline)
                Text("\(Fmt.pct(a.cpu)), \(Fmt.mem(a.memory))").type(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
    }

    private var more: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { buttons.lineLimit(1).fixedSize(horizontal: false, vertical: true) }
            VStack(spacing: 10) { buttons }
        }
        .buttonStyle(MainButton(kind: .soft))
    }
    @ViewBuilder private var buttons: some View {
        Button("Health History", action: m.openHistory)
        Button("Temperatures", action: m.openHeat)
    }
}

/// The ground under a SparkLine.
private struct ClassicHills: Shape {
    let values: [Double]
    func path(in r: CGRect) -> Path {
        var p = SparkLine(values: values).path(in: r)
        guard !p.isEmpty else { return p }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

// MARK: - Apps

/// What's running, biggest first. Tap one to quit it; swipe, or touch and hold, to force it.
struct ClassicApps: View {
    let m: AppsModel
    @EnvironmentObject private var link: MacLink
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Choose("Sort by", m.byMemory, [("Processor", false), ("Memory", true)]).frame(maxWidth: 420)
            VStack(spacing: 0) {
                ForEach(m.apps) { a in row(a).modifier(Placed(first: a.id == m.apps.first?.id, last: a.id == m.apps.last?.id)) }
            }
            .modifier(Carded())
            Text(m.canEdit ? "Tap an app to quit it. \(W.os) itself stays open." : "View only. Turn on Full control in Triage › \(W.phonePage) on your \(W.mac) to quit apps from here.")
                .type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, 16)
        }
        .padding(.horizontal, Skins.tokens.pad)
    }

    /// A quarter of all memory reads as red.
    private func share(_ a: AppInfo) -> Double {
        let total = link.vitals?.memTotal ?? 0
        return total > 0 ? min(a.memory / total * 4, 1) : 0
    }

    private func row(_ a: AppInfo) -> some View {
        let can = m.canEdit && a.system != true, mem = m.byMemory.wrappedValue
        let work = Color.vital(min(a.cpu / 100, 1)), shown = mem ? Color.vital(share(a)) : work, tall = type >= .accessibility1
        let numbers = VStack(alignment: tall ? .leading : .trailing, spacing: 2) {
            // the number you sorted by is the big one
            Text(mem ? Fmt.mem(a.memory) : Fmt.pct(a.cpu)).type(.body.monospacedDigit()).foregroundStyle(shown)
            Text(mem ? "\(Fmt.pct(a.cpu)) processor" : Fmt.mem(a.memory)).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
        }
        return Button { if can { m.quit(a) } } label: {
            HStack(spacing: 12) {
                Text(String(a.name.prefix(1)).uppercased()).type(.headline).foregroundStyle(work).frame(width: 36, height: 36)
                    .background(work.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name).type(.body).lineLimit(2)
                    Text(a.system == true ? "\(W.os) itself" : "\(a.processes ?? 1) process\((a.processes ?? 1) == 1 ? "" : "es")").type(.caption).foregroundStyle(Color.quiet)
                    if tall { numbers }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if !tall { numbers.fixedSize() }
            }
        }
        .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityHint(can ? "Quits it, after asking" : "")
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

/// Lists of tools, each with what it's for, under gray headings.
struct ClassicTools: View {
    let m: ToolsModel
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SearchBox("Find a tool", text: m.query)
            if let found = m.found {
                if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(16).modifier(Carded()) } else { list(found) }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { GroupLabel("Pinned"); Button("Edit", action: m.editPins).buttonStyle(.word).padding(.trailing, 16).padding(.vertical, -10) }
                    if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.subheadline).foregroundStyle(Color.quiet).padding(.horizontal, 16) } else {
                        ClassicGrid(all: m.pinned.map { t in AnyView(ToolOpen(t, plain: true) { ClassicQuick(look: RoundLook(title: t.title, icon: t.icon, on: t.on, pinned: true)) }) }, across: type >= .accessibility1 ? 2 : 4, gap: 10)
                    }
                }
                ForEach(m.groups) { g in VStack(alignment: .leading, spacing: 8) { GroupLabel(g.name); list(g.items) } }
            }
            if let n = m.note { Text(n).type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, 16) }
        }
        .padding(.horizontal, Skins.tokens.pad)
    }

    private func list(_ all: [ToolsModel.Item]) -> some View {
        VStack(spacing: 0) {
            ForEach(all) { t in
                // a few do something right here instead of opening a page
                let here = ["emptytrash", "sleep", "displayoff", "awake"].contains(t.id)
                ToolOpen(t) { GoRow(icon: t.icon, title: t.title, detail: t.what, value: t.id == "awake" ? t.on ? "On" : "Off" : nil, arrow: !here) }
                    .modifier(Placed(first: t.id == all.first?.id, last: t.id == all.last?.id))
            }
        }
        .modifier(Carded())
    }
}
