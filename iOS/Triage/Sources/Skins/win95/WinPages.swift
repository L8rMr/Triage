import SwiftUI

// MARK: - What the three Windows looks share
//
// The same facts, arranged by each look's own pieces: Home's readings as rows, a list to clear, a list of apps, and a page that
// fills its window and scrolls inside.

/// One of Home's tiles as a row: its name, its number, and a second line. `chart` is the tile's own drawing, when it has one.
struct WinTile: Identifiable {
    let id: String, title: String, value: String, detail: String, icon: String, chart: AnyView?, go: () -> Void

    @MainActor static func all(_ m: HomeModel) -> [WinTile] {
        guard let g = m.glance else { return [] }
        return m.tiles.map { one($0, g) }
    }
    @MainActor private static func one(_ t: HomeModel.Tile, _ g: Glance) -> WinTile {
        switch t.id {
        case "screentime":
            return WinTile(id: t.id, title: t.title, value: Fmt.span(g.todayTotal), detail: g.today.first.map { "Mostly \($0.name)" } ?? "", icon: "forgotten", chart: t.content, go: t.go)
        case "heartday":
            return WinTile(id: t.id, title: t.title, value: "\(Int(g.heartAvg)) bpm", detail: "Highest \(Int(g.heartPeak)) bpm", icon: "history", chart: t.content, go: t.go)
        case "uptime":
            let now = Date().timeIntervalSince1970, up = now - (g.boot ?? now)
            var say = up > 14 * 86_400 ? "A restart would freshen things up." : "No restart needed."
            if let b = g.boot { say = "Since \(Date(timeIntervalSince1970: b).formatted(date: .abbreviated, time: .shortened)). " + say }
            if let n = g.beats { say += " About \(Int(n).formatted()) heartbeats." }
            return WinTile(id: t.id, title: t.title, value: Fmt.span(up), detail: say, icon: "startup", chart: nil, go: t.go)
        case "computer":
            var old = ""
            if let s = g.setup {
                let c = Calendar.current.dateComponents([.year, .month], from: Date(timeIntervalSince1970: s), to: Date())
                old = "\(c.year ?? 0)y \(c.month ?? 0)m old"
            }
            let parts: [String?] = [g.chip, g.memTotal.map { "\(Fmt.mem($0)) memory" }, g.os]
            return WinTile(id: t.id, title: t.title, value: old, detail: parts.compactMap { $0 }.joined(separator: ", "), icon: "computer", chart: nil, go: t.go)
        case "hungry":
            let apps = g.hungry.filter { $0.system != true }.prefix(4).map { "\($0.name) \(Int($0.share * 100))%" }
            return WinTile(id: t.id, title: t.title, value: "", detail: apps.joined(separator: ", "), icon: "apps", chart: nil, go: t.go)
        default:
            return WinTile(id: t.id, title: t.title, value: "", detail: "", icon: "info", chart: t.content, go: t.go)
        }
    }
}

/// A page exactly as tall as its window, for a look whose lists scroll inside a frame. It takes back the page's own margins.
struct WinFill: ViewModifier {
    func body(content: Content) -> some View {
        content.containerRelativeFrame(.vertical, alignment: .top).padding(.top, 0 - 6 - Skins.tokens.gap).padding(.bottom, -28)
    }
}

/// What can go: a tick, the name, its size, and its files when opened. Then what's in the Trash.
struct WinSpaceList: View {
    let m: SpaceModel
    @State private var open: Set<String> = []
    var body: some View {
        VStack(alignment: .leading, spacing: Skins.tokens.gap) {
            if !m.groups.isEmpty {
                VStack(spacing: 0) {
                    ForEach(m.groups) { g in row(g).modifier(Placed(first: g.id == m.groups.first?.id, last: g.id == m.groups.last?.id)) }
                }
                .modifier(Carded())
            }
            if m.trash > 0 { trash.modifier(Placed(first: true, last: true)).modifier(Carded()) }
        }
    }
    private var trash: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Icon("trash").type(.title3.weight(.regular)).foregroundStyle(Color.phosphor).frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("In the \(W.trash)").type(.body)
                    Text("Emptying it can't be undone").type(.footnote).foregroundStyle(Color.quiet)
                }
                Spacer(minLength: 4)
                Text(Fmt.bytes(m.trash)).type(.body.monospacedDigit())
            }
            if m.canEdit { Button("Empty \(W.trash)…", role: .destructive, action: m.empty).buttonStyle(.small) }
        }
    }
    private func row(_ g: SpaceModel.Group) -> some View {
        let shown = open.contains(g.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button(action: g.toggle) { Worn { $0.check(g.state, enabled: true) }.padding(10).contentShape(Rectangle()) }.buttonStyle(PlainPress()).padding(-10)
                    .accessibilityLabel(g.title).accessibilityValue(g.state == .on ? "Ticked" : g.state == .some ? "Some ticked" : "Not ticked")
                Button { if shown { open.remove(g.id) } else { open.insert(g.id) } } label: { words(g, shown) }
                    .buttonStyle(RowPress()).accessibilityHint(shown ? "Hides its files" : "Shows its files")
            }
            if shown {
                ForEach(g.parts) { p in part(p) }
                if g.hidden > 0 { Text("And \(g.hidden) smaller things").type(.footnote).foregroundStyle(Color.quiet).padding(.leading, 6) }
            }
        }
    }
    private func part(_ p: SpaceTarget.Part) -> some View {
        TickRow(m.isPicked(p.path)) { m.toggle(p.path) } label: {
            HStack { Text(p.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 4); Text(Fmt.bytes(p.size)).foregroundStyle(Color.quiet) }.type(.subheadline)
        }
        .padding(.leading, 6).frame(minHeight: 40)
    }
    private func words(_ g: SpaceModel.Group, _ shown: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(g.title).type(.body)
                Text(g.detail).type(.footnote).foregroundStyle(Color.quiet)
                Text(g.safe ? "Safe to clear" : "Your call").type(.footnote).foregroundStyle(Color.quiet)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Text(Fmt.bytes(g.size)).type(.body.monospacedDigit())
            Icon("down").type(.footnote).foregroundStyle(Color.quiet).rotationEffect(.degrees(shown ? 180 : 0))
        }
    }
}

/// Apps the way Windows lists them: pick a row, and the buttons above act on it. The hungriest is picked already.
struct WinApps<Heads: View, Cell: View>: View {
    let m: AppsModel
    @ViewBuilder let heads: (_ byMemory: Bool, _ sort: @escaping (Bool) -> Void) -> Heads
    @ViewBuilder let cell: (_ a: AppInfo, _ on: Bool) -> Cell
    @State private var picked: String?
    private var now: AppInfo? { m.apps.first { $0.id == picked } ?? m.worst }

    var body: some View {
        VStack(alignment: .leading, spacing: Skins.tokens.gap) {
            if m.canEdit, let a = now { act(a) }
            VStack(spacing: 0) {
                heads(m.byMemory.wrappedValue) { m.byMemory.wrappedValue = $0 }
                ForEach(m.apps) { a in row(a) }
            }
            .modifier(Carded())
            Text(m.canEdit ? "\(W.os) itself stays open." : "View only. Turn on Full control in Triage › \(W.phonePage) on your \(W.mac) to quit apps from here.").type(.footnote).foregroundStyle(Color.quiet)
        }
        .padding(.horizontal, Skins.tokens.pad)
    }
    private func row(_ a: AppInfo) -> some View {
        let on = a.id == now?.id
        return Button { picked = a.id } label: { cell(a, on).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
            .buttonStyle(PlainPress()).accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func act(_ a: AppInfo) -> some View {
        let can = a.system != true
        return VStack(alignment: .leading, spacing: 8) {
            Text(can ? "\(a.name): \(Fmt.pct(a.cpu)) of the processor, \(Fmt.mem(a.memory))." : "\(a.name) is part of \(W.os), so it stays open.").type(.body)
            HStack(spacing: 8) {
                Button("Quit") { m.quit(a) }.buttonStyle(MainButton())
                Button("Force Quit") { m.force(a) }.buttonStyle(MainButton(kind: .soft))
            }
            .disabled(!can)
        }
        .frame(maxWidth: 480, alignment: .leading)
    }
}

/// The four groups of tools in one scrolling list, and which of them is at the top of it.
struct WinShelves<Top: View, Head: View, Line: View, Foot: View>: View {
    let m: ToolsModel
    @Binding var here: String
    /// Where to go next: set by a tab, taken back once the list is there.
    @Binding var jump: String?
    @ViewBuilder let top: () -> Top
    @ViewBuilder let head: (String) -> Head
    @ViewBuilder let line: (_ items: [ToolsModel.Item]) -> Line
    @ViewBuilder let foot: () -> Foot
    @State private var tops: [String: CGFloat] = [:]
    var body: some View {
        ScrollViewReader { to in
            ScrollView {
                VStack(spacing: 0) {
                    top()
                    ForEach(m.groups) { g in
                        head(g.name).id(g.name)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("shelves")).minY } action: { y in moved(g.name, y) }
                        line(g.items)
                    }
                    foot()
                }
            }
            .coordinateSpace(.named("shelves"))
            .modifier(Railed())
            .onChange(of: jump) { _, n in if let n { to.scrollTo(n, anchor: .top); jump = nil } }
        }
    }
    private func moved(_ name: String, _ y: CGFloat) {
        tops[name] = y
        let at = m.groups.last { (tops[$0.name] ?? .infinity) <= 24 }?.name ?? m.groups.first?.name ?? ""
        if at != here { here = at }
    }
}

/// Tabs side by side, each as wide as its words, with what's left shared out evenly.
struct WinSpread: Layout {
    /// Shorter tabs stand on the bottom, or hang from the top.
    var hang = false
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: proposal.width ?? s.map(\.width).reduce(0, +), height: s.map(\.height).max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let s = subviews.map { $0.sizeThatFits(.unspecified) }, sum = s.map(\.width).reduce(0, +), more = (b.width - sum) / CGFloat(max(1, s.count))
        var x = b.minX
        for (i, v) in subviews.enumerated() {
            let end = (x + s[i].width + more).rounded()
            v.place(at: CGPoint(x: x, y: hang ? b.minY : b.maxY), anchor: hang ? .topLeading : .bottomLeading, proposal: ProposedViewSize(width: end - x, height: s[i].height))
            x = end
        }
    }
}
