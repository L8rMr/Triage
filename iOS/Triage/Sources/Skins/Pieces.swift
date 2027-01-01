import SwiftUI
import UIKit

// MARK: - The pieces screens are made of
//
// A screen uses these and SwiftUI's own Section, Toggle, Button, and LabeledContent. The look draws them (Skin.swift).

// MARK: Pages

/// A page: the top bar, its title or finding with the pulse, then its Sections.
///
///     Page("Disk Map", help: "Bigger boxes are bigger folders.") {
///         Section { … }
///     } items: {
///         Button { … } label: { Icon("arrow.clockwise", label: "Refresh") }
///     }
struct Page: View {
    let title: String
    let sentence: String?, over: String?, note: String?, help: String?
    let pulse: Bool, home: Bool, header: Bool
    let content: AnyView, items: AnyView?, foot: AnyView?

    /// `plain`: the content isn't Sections; it's laid out as it comes, edge to edge.
    init<C: View>(_ title: String, sentence: String? = nil, over: String? = nil, note: String? = nil, help: String? = nil, pulse: Bool = true, home: Bool = false, header: Bool = true, plain: Bool = false,
                  @ViewBuilder content: () -> C) {
        self.init(title, sentence, over, note, help, pulse, home, header, plain ? AnyView(content()) : AnyView(Flow(content: content)), nil, nil)
    }
    init<C: View, I: View>(_ title: String, sentence: String? = nil, note: String? = nil, help: String? = nil, pulse: Bool = true, head: Bool = true, plain: Bool = false,
                           @ViewBuilder content: () -> C, @ViewBuilder items: () -> I) {
        self.init(title, sentence, nil, note, help, pulse, false, head, plain ? AnyView(content()) : AnyView(Flow(content: content)), AnyView(items()), nil)
    }
    init<C: View, F: View>(_ title: String, sentence: String? = nil, note: String? = nil, help: String? = nil, pulse: Bool = true, plain: Bool = false,
                           @ViewBuilder content: () -> C, @ViewBuilder foot: () -> F) {
        self.init(title, sentence, nil, note, help, pulse, false, true, plain ? AnyView(content()) : AnyView(Flow(content: content)), nil, AnyView(foot()))
    }
    init<C: View, I: View, F: View>(_ title: String, sentence: String? = nil, note: String? = nil, help: String? = nil, pulse: Bool = true, plain: Bool = false,
                                    @ViewBuilder content: () -> C, @ViewBuilder items: () -> I, @ViewBuilder foot: () -> F) {
        self.init(title, sentence, nil, note, help, pulse, false, true, plain ? AnyView(content()) : AnyView(Flow(content: content)), AnyView(items()), AnyView(foot()))
    }
    private init(_ title: String, _ sentence: String?, _ over: String?, _ note: String?, _ help: String?, _ pulse: Bool, _ home: Bool, _ header: Bool, _ content: AnyView, _ items: AnyView?, _ foot: AnyView?) {
        self.title = title; self.sentence = sentence; self.over = over; self.note = note; self.help = help
        self.pulse = pulse; self.home = home; self.header = header; self.content = content; self.items = items; self.foot = foot
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Skins.tokens.gap) {
                if header { PageHead(title: title, sentence: sentence, over: over, note: note, home: home, pulse: pulse) }
                content
            }
            .padding(.top, 6).padding(.bottom, 28)
            .frame(maxWidth: 1120).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "shot.end") ? .bottom : nil)          // pictures of a page's end
        .modifier(Railed())
        .modifier(PageFrame(title: title, help: help, items: items, foot: foot, pulse: pulse && header))
    }
}

/// The title and the pulse, for a page that lays itself out.
struct PageHead: View {
    let title: String
    var sentence: String? = nil, over: String? = nil, note: String? = nil
    var home = false, pulse = true
    @Environment(\.ownHeadline) private var quiet
    @EnvironmentObject private var link: MacLink
    @Environment(\.tabRoot) private var root
    @Environment(\.openHeart) private var openHeart
    var body: some View {
        // the phone's own files have no heartbeat, but the computer you're on still does
        let l = link.local ? Links.shared.active : link
        Worn { s in
            PulseOf(l) { r in
                s.header(Header(title: title, sentence: sentence, over: over, note: note, home: home, root: root, pulse: pulse ? r : nil, line: { h in
                    AnyView(PulseLine(reading: r, size: h >= 90 ? .home : .small, height: h, open: openHeart))
                }, quiet: quiet))
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The pulse for a look that keeps it in its top bar, wired like the one under a page's title: `BarPulse { r, line in … line(30) }`.
struct BarPulse<V: View>: View {
    let draw: (PulseReading, @escaping (CGFloat) -> AnyView) -> V
    init(@ViewBuilder _ draw: @escaping (PulseReading, @escaping (CGFloat) -> AnyView) -> V) { self.draw = draw }
    @EnvironmentObject private var link: MacLink
    @Environment(\.openHeart) private var openHeart
    var body: some View {
        PulseOf(link.local ? Links.shared.active : link) { r in
            draw(r) { h in AnyView(PulseLine(reading: r, size: .small, height: h, open: openHeart)) }
        }
    }
}

/// The look's own scroll bar beside a long page (`rail`). Looks without one keep the phone's.
struct Railed: ViewModifier {
    final class Place: ObservableObject { @Published var at = RailLook(from: 0, part: 1) }
    @State private var place = Place()
    @State private var long = false
    func body(content: Content) -> some View {
        Worn { s in
            if let wide = s.railWidth {
                content
                    .scrollIndicators(.hidden)
                    .contentMargins(.trailing, long ? wide : 0, for: .scrollContent)
                    .onScrollGeometryChange(for: RailLook.self) { g in
                        let seen = g.containerSize.height - g.contentInsets.top - g.contentInsets.bottom, all = max(g.contentSize.height, 1)
                        return RailLook(from: Double(min(max((g.contentOffset.y + g.contentInsets.top) / all, 0), 1)), part: Double(min(max(seen / all, 0), 1)))
                    } action: { _, now in
                        place.at = now
                        if long != (now.part < 0.995) { long = now.part < 0.995 }
                    }
                    .overlay(alignment: .trailing) { if long { RailView(place: place).frame(width: wide).allowsHitTesting(false).accessibilityHidden(true) } }
            } else { content }
        }
    }
    private struct RailView: View {
        @ObservedObject var place: Place
        var body: some View { Worn { $0.rail(place.at) } }
    }
}

/// The bar at the top, the room for the tabs at the bottom, and real navigation with the system's bar put away.
struct PageFrame: ViewModifier {
    let title: String
    var help: String? = nil
    var items: AnyView? = nil
    var foot: AnyView? = nil
    /// The computer's pulse goes with this page, for a look that keeps it in a bar.
    var pulse = false
    /// Instead of going back: an editor asks first.
    var leave: BarButton? = nil
    var done: BarButton? = nil
    @EnvironmentObject private var link: MacLink
    @ObservedObject private var asks = AskCenter.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.stackRoot) private var stackRoot
    @Environment(\.tabRoot) private var tabRoot
    @Environment(\.sheetClose) private var sheetClose
    @Environment(\.wideShell) private var wide
    @Environment(\.under) private var under
    @Environment(\.dialogs) private var dialogs
    @State private var alerts = false
    @State private var heart = false
    @State private var pushed = false
    @State private var across: CGFloat = 0
    @State private var sides: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.pageWidth, across)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { across = $0 }
            .buttonStyle(SkinButton(kind: .text))
            .safeAreaInset(edge: .top, spacing: 0) { bar }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if let foot {
                        Group(subviews: foot) { f in
                            if !f.isEmpty { Worn { $0.foot(AnyView(VStack(spacing: 8) { f }), answer: f.first?.containerValues.answers == true) } }
                        }
                    }
                    if pulse { Worn { s in if let b = s.beatBar() { b } } }
                    Color.clear.frame(height: under)
                }
            }
            .environment(\.openHeart, { heart = true })              // the top bar too: some looks keep the pulse there
            .onGeometryChange(for: CGFloat.self) { max($0.safeAreaInsets.leading, $0.safeAreaInsets.trailing) } action: { sides = $0 }
            .background { PageBack().environment(\.pageSides, sides).ignoresSafeArea() }
            .background { SwipeBack(pushed: $pushed).frame(width: 0, height: 0).accessibilityHidden(true) }
            .environment(\.pageTitle, title)
            .navigationTitle(title)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $alerts) { AlertsScreen() }
            .navigationDestination(isPresented: $heart) { HeartScreen().environmentObject(link.local ? Links.shared.active : link) }      // the phone has no heartbeat of its own
    }

    private var bar: some View {
        let first = stackRoot && !pushed
        let sheet = first ? sheetClose : nil
        let name = Computers.display(link.macName)
        return Worn { s in
            s.topBar(TopBar(
                title: title, whose: tabRoot || title == name ? nil : link.local ? "This \(UIDevice.current.model)" : name.isEmpty ? nil : name,
                root: tabRoot && first,
                computer: tabRoot && first && !wide ? AnyView(ComputerMenu()) : nil,
                back: first || leave != nil ? nil : { dismiss() },
                close: leave ?? sheet.map { c in BarButton(title: c.title) { c.go(); dismiss() } }, done: done,
                alerts: tabRoot && first ? { alerts = true } : nil, waiting: asks.everything.count,
                help: help.map { h in { dialogs.tell(title, h) } },
                items: items.map { AnyView($0.buttonStyle(PlainPress())) }, pulse: pulse))
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

private struct OwnHeadlineKey: EnvironmentKey { static let defaultValue = false }
private struct OpenHeartKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
struct SheetClose { var title = "Done"; var go: () -> Void = {} }
private struct SheetCloseKey: EnvironmentKey { static let defaultValue: SheetClose? = nil }
extension EnvironmentValues {
    var openHeart: () -> Void { get { self[OpenHeartKey.self] } set { self[OpenHeartKey.self] = newValue } }
    /// The page opens with a headline of its own.
    var ownHeadline: Bool { get { self[OwnHeadlineKey.self] } set { self[OwnHeadlineKey.self] = newValue } }
    /// The way out of the sheet this page is the first page of.
    var sheetClose: SheetClose? { get { self[SheetCloseKey.self] } set { self[SheetCloseKey.self] = newValue } }
}

/// iOS turns the swipe from the left edge off along with its own bar; this keeps it, and says whether there's a way back.
struct SwipeBack: UIViewControllerRepresentable {
    @Binding var pushed: Bool
    func makeUIViewController(context: Context) -> Finder { let f = Finder(); f.found = { p in if p != pushed { pushed = p } }; return f }
    func updateUIViewController(_ f: Finder, context: Context) {}

    final class Finder: UIViewController {
        var found: (Bool) -> Void = { _ in }
        override func didMove(toParent parent: UIViewController?) { super.didMove(toParent: parent); look() }
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); look() }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); look() }
        private func look() {
            guard let nav = navigationController else { return }
            nav.interactivePopGestureRecognizer?.delegate = SwipeGate.shared
            nav.interactivePopGestureRecognizer?.isEnabled = true
            var top: UIViewController = self
            while let p = top.parent, p !== nav { top = p }
            let deep = (nav.viewControllers.firstIndex(of: top) ?? 0) > 0
            DispatchQueue.main.async { [weak self] in self?.found(deep) }
        }
    }
    private final class SwipeGate: NSObject, UIGestureRecognizerDelegate {
        static let shared = SwipeGate()
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            var r: UIResponder? = g.view
            while let n = r { if let nav = n as? UINavigationController { return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil }; r = n.next }
            return false
        }
    }
}

// MARK: Groups

/// Sections, each drawn by the look as a group. Anything outside a Section is a group of its own.
struct Flow<C: View>: View {
    @ViewBuilder let content: C
    init(@ViewBuilder content: () -> C) { self.content = content() }
    var body: some View {
        ForEach(sections: content) { s in
            Worn { skin in
                let clear = s.containerValues.clearSection || (s.content.count == 1 && s.content.first?.containerValues.clearRow == true)
                if !s.content.isEmpty {
                    skin.panel(Panel(title: s.header.isEmpty ? nil : AnyView(VStack(alignment: .leading, spacing: 0) { s.header }),
                                     note: s.footer.isEmpty ? nil : AnyView(VStack(alignment: .leading, spacing: 4) { s.footer }),
                                     content: AnyView(Rows(rows: s.content, clear: clear)), clear: clear))
                }
            }
        }
    }
}
private struct Rows: View {
    let rows: SubviewsCollection
    let clear: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { r in
                if clear { r.frame(maxWidth: .infinity, alignment: .leading) }
                else { Worn { $0.row(AnyView(r), RowPlace(first: r.id == rows.first?.id, last: r.id == rows.last?.id, flush: r.containerValues.flushRow, bare: r.containerValues.bareRow)) } }
            }
        }
    }
}
extension ContainerValues {
    @Entry var clearRow = false
    @Entry var clearSection = false
    @Entry var flushRow = false
    @Entry var bareRow = false
    @Entry var answers = false
}
extension View {
    /// On a row alone in its Section: no surface behind it.
    func clearRow() -> some View { containerValue(\.clearRow, true) }
    /// The row fills its space, with none of the look's padding.
    func flushRow() -> some View { containerValue(\.flushRow, true) }
    /// No line under this row.
    func bareRow() -> some View { containerValue(\.bareRow, true) }
}

/// Rows by the thousand, made only as they scroll in. Put it straight in a `plain` Page.
struct LongList<D: RandomAccessCollection, R: View>: View where D.Element: Identifiable {
    let data: D
    @ViewBuilder let row: (D.Element) -> R
    init(_ data: D, @ViewBuilder row: @escaping (D.Element) -> R) { self.data = data; self.row = row }
    var body: some View {
        let first = data.first?.id, last = data.last?.id
        LazyVStack(spacing: 0) {
            ForEach(data) { e in
                Worn { $0.row(AnyView(row(e)), RowPlace(first: e.id == first, last: e.id == last)) }
                    .background { LongPlace(first: e.id == first, last: e.id == last) }
            }
        }
        .padding(.horizontal, Skins.tokens.pad)
    }
}
/// A slice of the group's surface: rounded only where the group ends.
private struct LongPlace: View {
    let first: Bool, last: Bool
    var body: some View {
        Worn { s in s.card(AnyView(Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity))) }
            .padding(.top, first ? 0 : -40).padding(.bottom, last ? 0 : -40).clipped()
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var fill = false
    @ViewBuilder var content: Content
    var body: some View {
        let inside = AnyView(content.padding(padding).frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading))
        Worn { s in if padding > 0 { s.box(inside) } else { s.card(inside) } }
    }
}

// MARK: Buttons

struct SkinButton: ButtonStyle {
    var kind: ButtonKind = .main
    var wide = true
    var answer: Bool? = nil
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        let label = AnyView(c.label), look = ButtonLook(label: label, kind: kind, wide: wide && (kind == .main || kind == .soft || kind == .danger), pressed: c.isPressed, enabled: enabled, destructive: c.role == .destructive, answer: answer)
        Worn { $0.button(look) }
    }
}
/// The main button on a page, and its quieter and louder kinds.
struct MainButton: ButtonStyle {
    enum Kind { case main, soft, danger }
    var kind: Kind = .main
    var wide = true
    /// Approve (true) or Deny (false), where an AI asks.
    var answer: Bool? = nil
    func makeBody(configuration c: Configuration) -> some View { SkinButton(kind: kind == .main ? .main : kind == .soft ? .soft : .danger, wide: wide, answer: answer).makeBody(configuration: c) }
}
/// A whole row you can press: it lights up from edge to edge.
struct RowPress: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle().inset(by: -10))
            .background { if c.isPressed { Worn { $0.pressedRow() }.padding(.horizontal, -10).padding(.vertical, -6) } }
            .opacity(enabled ? 1 : 0.45)
    }
}
extension ButtonStyle where Self == RowPress { static var rowPress: RowPress { RowPress() } }
extension ButtonStyle where Self == SkinButton {
    static var small: SkinButton { SkinButton(kind: .small) }
    static var word: SkinButton { SkinButton(kind: .text) }
}

/// A row that opens something: icon, title, detail, value, and the arrow.
struct GoRow: View {
    var icon: String? = nil
    let title: String
    var detail: String? = nil, value: String? = nil
    var arrow = true
    var body: some View {
        HStack(spacing: 14) {
            if let icon { Icon(icon).type(.title3.weight(.regular)).foregroundStyle(Color.phosphor).frame(width: 24) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).type(Skins.current.rowTitle).foregroundStyle(Color.ink)
                if let detail, !detail.isEmpty { Text(detail).type(.footnote).foregroundStyle(Color.quiet) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if let value { Text(value).type(.body.monospacedDigit()).foregroundStyle(Color.quiet).multilineTextAlignment(.trailing) }
            if arrow { Icon("forward").type(.footnote).foregroundStyle(Color.hint) }
        }
        .contentShape(Rectangle())
    }
}
/// A row with a tick at its left.
struct TickRow<L: View>: View {
    let state: CheckState
    let tap: () -> Void
    @ViewBuilder let label: L
    init(_ on: Bool, tap: @escaping () -> Void, @ViewBuilder label: () -> L) { self.init(on ? .on : .off, tap: tap, label: label) }
    init(_ state: CheckState, tap: @escaping () -> Void, @ViewBuilder label: () -> L) { self.state = state; self.tap = tap; self.label = label() }
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: tap) { HStack(spacing: 14) { Worn { $0.check(state, enabled: enabled) }; label.frame(maxWidth: .infinity, alignment: .leading) } }
            .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityValue(state == .on ? "Ticked" : state == .some ? "Some ticked" : "Not ticked").accessibilityAddTraits(state == .on ? .isSelected : [])
    }
}

// MARK: Switches, choices, sliders, and fields

private struct BareKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var bareSwitch: Bool { get { self[BareKey.self] } set { self[BareKey.self] = newValue } } }
extension View {
    /// Only the switch: the words are already beside it. VoiceOver still says them.
    func bareToggle() -> some View { labelsHidden().environment(\.bareSwitch, true) }
}
struct SkinToggle: ToggleStyle {
    @Environment(\.bareSwitch) private var bare
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        Worn { s in
            if let own = s.toggle(c.isOn, enabled: enabled) {
                Button { UISelectionFeedbackGenerator().selectionChanged(); c.isOn.toggle() } label: {
                    HStack(spacing: 12) {
                        if s.toggleLeads { own }
                        if !bare { c.label.frame(maxWidth: .infinity, alignment: .leading) }
                        if !s.toggleLeads { own }
                    }
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(PlainPress()).accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch) }
            } else {
                Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch).tint(Skins.tokens.action)
            }
        }
    }
}
struct SkinLabeled: LabeledContentStyle {
    func makeBody(configuration c: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { c.label; Spacer(minLength: 8); c.content.foregroundStyle(Color.quiet).lineLimit(1) }
            VStack(alignment: .leading, spacing: 2) { c.label; c.content.foregroundStyle(Color.quiet) }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
struct SkinDisclosure: DisclosureGroupStyle {
    func makeBody(configuration c: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.easeOut(duration: 0.2)) { c.isExpanded.toggle() } } label: {
                HStack(spacing: 12) { c.label.frame(maxWidth: .infinity, alignment: .leading); Icon("down").type(.footnote).foregroundStyle(Color.hint).rotationEffect(.degrees(c.isExpanded ? 180 : 0)) }
            }
            .buttonStyle(RowPress()).accessibilityValue(c.isExpanded ? "Open" : "Closed")
            if c.isExpanded { c.content }
        }
    }
}
struct SkinProgress: ProgressViewStyle {
    func makeBody(configuration c: Configuration) -> some View { Worn { $0.progress(c.fractionCompleted) } }
}

/// One of a few, side by side.
struct Choose<V: Hashable>: View {
    let name: String
    @Binding var pick: V
    let options: [(title: String, icon: String?, value: V, spoken: String?)]
    init(_ name: String, _ pick: Binding<V>, _ options: [(String, V)]) { self.name = name; _pick = pick; self.options = options.map { ($0.0, nil, $0.1, nil) } }
    init(_ name: String, _ pick: Binding<V>, icons: [(String, String, V)]) { self.name = name; _pick = pick; options = icons.map { ("", $0.1, $0.2, $0.0) } }
    var body: some View {
        let l = ChoiceLook(options: options.indices.map { i in
            ChoiceLook.Option(id: i, title: options[i].title, icon: options[i].icon, on: options[i].value == pick, spoken: options[i].spoken) { pick = options[i].value }
        })
        Worn { $0.choice(l) }.accessibilityElement(children: .contain).accessibilityLabel(name)
    }
}
/// One of several, from a menu at the end of the row.
struct Pick<V: Hashable>: View {
    let name: String
    @Binding var pick: V
    let options: [(String, V)]
    init(_ name: String, _ pick: Binding<V>, _ options: [(String, V)]) { self.name = name; _pick = pick; self.options = options }
    var body: some View {
        let now = options.first { $0.1 == pick }?.0 ?? ""
        let menu = Menu {
            Picker(name, selection: $pick) { ForEach(options.indices, id: \.self) { i in Text(options[i].0).tag(options[i].1) } }
        } label: { Worn { $0.menuLabel(now) } }
        .accessibilityLabel(name).accessibilityValue(now)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { Text(name).accessibilityHidden(true); Spacer(minLength: 8); menu }
            VStack(alignment: .leading, spacing: 0) { Text(name).accessibilityHidden(true); menu }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, -8)
    }
}
struct Slide: View {
    let name: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var spoken: (Double) -> String = { "\(Int(($0 * 100).rounded())) percent" }
    var editing: (Bool) -> Void = { _ in }
    @Environment(\.isEnabled) private var enabled
    @State private var sliding = false
    var body: some View {
        GeometryReader { g in
            let span = range.upperBound - range.lowerBound
            Worn { $0.slider(SliderLook(fraction: (value - range.lowerBound) / span, enabled: enabled, width: g.size.width)) }
                .contentShape(Rectangle())
                .gesture(SidePan(changed: { _, x in
                    guard enabled else { return }
                    if !sliding { sliding = true; editing(true) }
                    set(x, g.size.width)
                }, ended: { _ in if sliding { sliding = false; editing(false) } }))
                .onTapGesture { p in guard enabled else { return }; editing(true); set(p.x, g.size.width); editing(false) }
        }
        .frame(height: 44)
        .accessibilityRepresentation { SwiftUI.Slider(value: $value, in: range) { Text(name) } onEditingChanged: { editing($0) }.accessibilityValue(spoken(value)) }
    }
    private func set(_ x: CGFloat, _ w: CGFloat) { value = range.lowerBound + (range.upperBound - range.lowerBound) * Double(min(max((x - 10) / max(w - 20, 1), 0), 1)) }
}
struct Steps: View {
    let name: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    init(_ name: String, _ value: Binding<Int>, in range: ClosedRange<Int>) { self.name = name; _value = value; self.range = range }
    var body: some View {
        HStack(spacing: 8) {
            Text(name).frame(maxWidth: .infinity, alignment: .leading)
            Button("−") { value -= 1 }.disabled(value <= range.lowerBound)
            Button("+") { value += 1 }.disabled(value >= range.upperBound)
        }
        .buttonStyle(.small).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue("\(value)")
        .accessibilityAdjustableAction { d in value = min(max(value + (d == .increment ? 1 : -1), range.lowerBound), range.upperBound) }
    }
}
/// Puts a TextField in the look's own field.
struct Fielded: ViewModifier {
    var icon: String? = nil, trouble = false
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        let c = AnyView(content.textFieldStyle(.plain).focused($focused))
        Worn { $0.field(FieldLook(content: c, icon: icon, focused: focused, trouble: trouble)) }.onTapGesture { focused = true }
    }
}
extension View { func fielded(icon: String? = nil, trouble: Bool = false) -> some View { modifier(Fielded(icon: icon, trouble: trouble)) } }

/// A bar with the page's name in the middle of it. When the buttons on one side leave too little room there, the name moves over, and then gets shorter; it never goes under them.
/// Give it three things: what's on the left, the name, and what's on the right.
struct MiddleBar: Layout {
    var gap: CGFloat = 8
    private func sizes(_ s: Subviews, _ width: CGFloat?) -> (CGSize, CGSize, CGSize) {
        let a = s[0].sizeThatFits(.unspecified), c = s[2].sizeThatFits(.unspecified), room = width.map { max(0, $0 - a.width - c.width - (a.width > 0 ? gap : 0) - (c.width > 0 ? gap : 0)) }
        let b = s[1].sizeThatFits(ProposedViewSize(width: room, height: nil)); return (a, CGSize(width: min(b.width, room ?? b.width), height: b.height), c)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (a, b, c) = sizes(subviews, proposal.width); return CGSize(width: proposal.width ?? a.width + b.width + c.width + 2 * gap, height: max(a.height, b.height, c.height))
    }
    func placeSubviews(in r: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (a, b, c) = sizes(subviews, r.width), first = r.minX + (a.width > 0 ? a.width + gap : 0), last = r.maxX - (c.width > 0 ? c.width + gap : 0) - b.width
        subviews[0].place(at: CGPoint(x: r.minX, y: r.midY), anchor: .leading, proposal: ProposedViewSize(a))
        subviews[1].place(at: CGPoint(x: max(first, min(r.midX - b.width / 2, last)), y: r.midY), anchor: .leading, proposal: ProposedViewSize(b))
        subviews[2].place(at: CGPoint(x: r.maxX, y: r.midY), anchor: .trailing, proposal: ProposedViewSize(c))
    }
}

struct SearchBox: View {
    let prompt: String
    @Binding var text: String
    var go: () -> Void = {}
    /// Files: what to narrow it down to, from a button at the end.
    var filter: Binding<FileFilter>? = nil, phone = false
    init(_ prompt: String, text: Binding<String>, filter: Binding<FileFilter>? = nil, phone: Bool = false, go: @escaping () -> Void = {}) { self.prompt = prompt; _text = text; self.filter = filter; self.phone = phone; self.go = go }
    var body: some View {
        HStack(spacing: 4) {
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.quiet)).autocorrectionDisabled().submitLabel(.search).onSubmit(go)
            if !text.isEmpty { Button { text = "" } label: { Icon("close", label: "Clear").type(.footnote).foregroundStyle(Color.quiet).frame(width: 40, height: 40).contentShape(Rectangle()) }.buttonStyle(PlainPress()).padding(.trailing, filter == nil ? -10 : 0).padding(.vertical, -10) }
            if let filter { FilterButton(filter: filter, phone: phone).padding(.trailing, -10).padding(.vertical, -10) }
        }
        .fielded(icon: "search")
    }
}

struct MeterBar: View {
    let m: Meter
    init(_ fraction: Double, mark: Double? = nil, tone: Meter.Tone = .plain) { m = Meter(fraction: fraction, mark: mark, tone: tone) }
    init(_ m: Meter) { self.m = m }
    var body: some View { Worn { $0.meter(m) } }
}
struct EmptyNote: View {
    let look: EmptyLook
    init(_ icon: String, _ title: String, _ line: String = "") { look = EmptyLook(icon: icon, title: title, line: line) }
    var body: some View { Worn { $0.empty(look) } }
}
/// Something's being worked out: words, and a sign it hasn't stopped.
struct Waiting: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { HStack(spacing: 12) { ProgressView(); Text(text).foregroundStyle(Color.quiet) } }
}
struct Toast: View {
    let text: String?
    @Environment(\.under) private var under
    var body: some View {
        Group { if let text { Worn { $0.strip(Strip(text: text)) }.padding(.horizontal, 16).padding(.bottom, 16 + under).transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .animation(.snappy, value: text)
    }
}

// MARK: Swiping a row

struct SwipeAct { let title: String; let icon: String; var destructive = false; let go: () -> Void }
extension View {
    /// Buttons behind a row, uncovered by a sideways swipe. The same things are always in the row's menu too.
    func swipes(_ trailing: [SwipeAct], leading: [SwipeAct] = []) -> some View { modifier(Swipes(trailing: trailing, leading: leading)) }
}
private struct Swipes: ViewModifier {
    let trailing: [SwipeAct], leading: [SwipeAct]
    @State private var x: CGFloat = 0
    @State private var from: CGFloat = 0
    private static let each: CGFloat = 84
    private var most: CGFloat { Self.each * CGFloat(leading.count) }
    private var least: CGFloat { 0 - Self.each * CGFloat(trailing.count) }
    private var all: [SwipeAct] { trailing + leading }

    @ViewBuilder func body(content: Content) -> some View {
        if all.isEmpty { content } else {
            content.offset(x: x)
                .overlay(alignment: .trailing) { if x < 0 { side(trailing) } }
                .overlay(alignment: .leading) { if x > 0 { side(leading) } }
                .gesture(SidePan(changed: { d, _ in drag(d) }, ended: { d in settle(d) }))
                .accessibilityActions { ForEach(all.indices, id: \.self) { i in Button(all[i].title) { all[i].go() } } }
        }
    }
    private func drag(_ d: CGFloat) {
        let low = trailing.isEmpty ? 0 : least - 20, high = leading.isEmpty ? 0 : most + 20
        x = min(max(from + d, low), high)
    }
    private func settle(_ d: CGFloat) {
        let at = from + d, half = Self.each * 0.5
        var to: CGFloat = 0
        if at < (0 - half) { to = least } else if at > half { to = most }
        withAnimation(.snappy(duration: 0.2)) { x = to }
        from = to
    }
    private func side(_ acts: [SwipeAct]) -> some View {
        HStack(spacing: 6) {
            ForEach(acts.indices, id: \.self) { i in
                Button(role: acts[i].destructive ? .destructive : nil) {
                    withAnimation(.snappy(duration: 0.2)) { x = 0 }
                    from = 0
                    acts[i].go()
                } label: { Text(acts[i].title).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) }
                .buttonStyle(.small).frame(width: Self.each - 6)
            }
        }
    }
}
/// A drag that's more sideways than not, so it never fights the page's own scrolling. Gives how far, and where.
struct SidePan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat, CGFloat) -> Void
    var ended: (CGFloat) -> Void = { _ in }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Only { Only() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let p = UIPanGestureRecognizer()
        p.delegate = context.coordinator
        return p
    }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let d = g.translation(in: g.view).x
        switch g.state {
        case .changed: changed(d, context.converter.localLocation.x)
        case .ended, .cancelled, .failed: ended(d)
        default: break
        }
    }
    final class Only: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer, let v = p.view else { return false }
            let s = p.velocity(in: v)
            return abs(s.x) > abs(s.y) * 1.4 && p.location(in: nil).x > 30          // the screen's edge is for going back
        }
    }
}

// MARK: Asking

/// Questions, drawn by the look over whatever's on screen. One of these per window and per sheet.
@MainActor final class DialogHost: ObservableObject {
    struct Item: Identifiable { let id: UUID; let title: String; let message: AnyView?; let content: AnyView; let cancel: String?; let closed: () -> Void }
    @Published private(set) var items: [Item] = []
    static let window = DialogHost()
    func show(_ i: Item) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil); items.removeAll { $0.id == i.id }; items.append(i) }
    func drop(_ id: UUID) { items.removeAll { $0.id == id } }
    func tell(_ title: String, _ text: String) { show(Item(id: UUID(), title: title, message: AnyView(Text(text)), content: AnyView(EmptyView()), cancel: "OK", closed: {})) }
}
private struct DialogsKey: EnvironmentKey { static let defaultValue: DialogHost? = nil }
extension EnvironmentValues {
    var dialogs: DialogHost { get { self[DialogsKey.self] ?? MainActor.assumeIsolated { DialogHost.window } } set { self[DialogsKey.self] = newValue } }
}

struct DialogLayer: View {
    @ObservedObject var host: DialogHost
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack { if let i = host.items.last { one(i).id(i.id).transition(.opacity) } }
            .animation(still ? nil : .easeOut(duration: 0.12), value: host.items.last?.id)
    }
    private func one(_ i: DialogHost.Item) -> some View {
        let close = { host.drop(i.id); i.closed() }
        return Group(subviews: i.content) { subs in Worn { s in s.dialog(look(i, Array(subs), close)) } }
            .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape, close)
            .onAppear { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }
    private func look(_ i: DialogHost.Item, _ subs: [Subview], _ close: @escaping () -> Void) -> DialogLook {
        let fields = subs.filter { $0.containerValues.askField }
        // the way out comes first, and the main one last
        let cancels = subs.filter { $0.containerValues.askCancel }
        let rest = subs.filter { !$0.containerValues.askField && !$0.containerValues.askCancel }
        var buttons: [AnyView] = []
        func answer(_ x: Subview, main: Bool) -> AnyView {
            AnyView(Answer(content: i.content, at: subs.firstIndex(where: { $0.id == x.id }) ?? 0, press: DialogPress(close: close, main: main)))
        }
        if cancels.isEmpty, let c = i.cancel {
            buttons.append(AnyView(Button(c, role: .cancel) {}.keyboardShortcut(.cancelAction).buttonStyle(DialogPress(close: close, main: rest.isEmpty))))
        }
        for c in cancels { buttons.append(answer(c, main: rest.isEmpty)) }
        for r in rest { buttons.append(answer(r, main: r.id == rest.last?.id)) }
        return DialogLook(title: i.title, message: i.message, fields: fields.isEmpty ? nil : AnyView(VStack(spacing: 10) { ForEach(fields) { f in f.fielded() } }),
                          buttons: buttons, close: close)
    }
}
/// One answer, taken out of the question again with its style around it: a style put on a piece that's already been taken out
/// never reaches the button inside, so it was drawn bare.
private struct Answer: View {
    let content: AnyView, at: Int, press: DialogPress
    @State private var way = AnswerWay()
    var body: some View {
        var p = press; p.way = way
        // VoiceOver presses the button inside, past the style, so the answer ran and the question stayed: here it takes the same way as a tap
        return Group(subviews: content) { all in if at < all.count { all[at] } }.buttonStyle(p)
            .accessibilityElement(children: .combine).accessibilityAction { way.go?() }
    }
}
/// What pressing an answer does, for VoiceOver.
@MainActor private final class AnswerWay { var go: (() -> Void)? }
/// A dialog's button does its thing, then the dialog goes.
private struct DialogPress: PrimitiveButtonStyle {
    let close: () -> Void, main: Bool
    var way: AnswerWay? = nil
    func makeBody(configuration c: Configuration) -> some View {
        Button(role: c.role) { c.trigger(); close() } label: { c.label }
            .buttonStyle(SkinButton(kind: c.role == .destructive ? .danger : main ? .main : .soft))
            .background { Color.clear.onAppear { way?.go = { c.trigger(); close() } } }
    }
}
extension ContainerValues {
    @Entry var askField = false
    @Entry var askCancel = false
}
extension View {
    /// A text field inside `ask`.
    func askField() -> some View { containerValue(\.askField, true) }
    /// The button in `ask` that leaves things as they are.
    func askCancel() -> some View { containerValue(\.askCancel, true) }

    /// A question, with its answers as Buttons (the main one last). "Cancel" is added unless one is marked `.askCancel()`.
    func ask<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, cancel: String? = "Cancel", @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        modifier(Asking(title: title, on: isPresented, cancel: cancel, message: { AnyView(message()) }, content: { AnyView(actions()) }))
    }
    func ask<A: View>(_ title: String, isPresented: Binding<Bool>, cancel: String? = "Cancel", @ViewBuilder actions: @escaping () -> A) -> some View {
        modifier(Asking(title: title, on: isPresented, cancel: cancel, message: { nil }, content: { AnyView(actions()) }))
    }
    /// About one thing: `item` is what it's about, and nil when nobody's asking.
    func ask<I, A: View>(_ title: @escaping (I) -> String, about item: Binding<I?>, cancel: String? = "Cancel", message: @escaping (I) -> String = { _ in "" }, @ViewBuilder actions: @escaping (I) -> A) -> some View {
        modifier(Asking(title: item.wrappedValue.map(title) ?? "", on: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }), cancel: cancel,
                        message: { item.wrappedValue.map(message).flatMap { $0.isEmpty ? nil : AnyView(Text($0)) } }, content: { AnyView(Group { if let i = item.wrappedValue { actions(i) } }) }))
    }
    /// "Couldn't do that", and why.
    func trouble(_ error: Binding<String?>, _ title: String = "Couldn't do that") -> some View {
        ask(title, isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } }), cancel: "OK") {} message: { Text(error.wrappedValue ?? "") }
    }
}
private struct Asking: ViewModifier {
    let title: String
    @Binding var on: Bool
    let cancel: String?
    let message: () -> AnyView?, content: () -> AnyView
    @Environment(\.dialogs) private var host
    @State private var id = UUID()
    func body(content page: Content) -> some View {
        page.onChange(of: on, initial: true) { _, now in
            if now { host.show(.init(id: id, title: title, message: message(), content: content(), cancel: cancel) { on = false }) } else { host.drop(id) }
        }
        .onDisappear { host.drop(id) }
    }
}

// MARK: Sheets

/// Everything a sheet needs to look like the rest: its own questions, the look, and no tab bar underneath.
struct SheetDress: ViewModifier {
    @StateObject private var host = DialogHost()
    @ObservedObject private var theme = ThemeModel.shared
    func body(content: Content) -> some View {
        content.modifier(Dressed())
            .environment(\.dialogs, host).environment(\.under, 0).environment(\.tabRoot, false).environment(\.wideShell, false).environment(\.stackRoot, false).environment(\.sheetClose, nil).environment(\.pageTitle, nil)
            .overlay { Worn { s in if let o = s.sheetOverlay() { o } }.modifier(Dressed()) }
            .overlay { DialogLayer(host: host).modifier(Dressed()) }
            .modifier(Inverted())
            .presentationBackground { Skins.current.backdrop().environment(\.pageTitle, nil).modifier(Inverted()) }
            .presentationCornerRadius(Skins.tokens.radius >= 12 ? 28 : Skins.tokens.radius)
            .preferredColorScheme(theme.scheme)
    }
}
/// The look, on everything inside.
struct Dressed: ViewModifier {
    @ObservedObject private var theme = ThemeModel.shared
    func body(content: Content) -> some View {
        content
            .type(.body).foregroundStyle(Color.ink).tint(Skins.tokens.accent)
            .toggleStyle(SkinToggle()).labeledContentStyle(SkinLabeled()).disclosureGroupStyle(SkinDisclosure()).progressViewStyle(SkinProgress())
            .environment(\.worn, Skins.current)
    }
}
extension View {
    func skinSheet<C: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> C) -> some View { sheet(isPresented: isPresented) { content().modifier(SheetDress()) } }
    func skinSheet<I: Identifiable, C: View>(item: Binding<I?>, @ViewBuilder content: @escaping (I) -> C) -> some View { sheet(item: item) { content($0).modifier(SheetDress()) } }
    func skinCover<C: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> C) -> some View { fullScreenCover(isPresented: isPresented) { content().modifier(SheetDress()) } }
    func skinCover<I: Identifiable, C: View>(item: Binding<I?>, @ViewBuilder content: @escaping (I) -> C) -> some View { fullScreenCover(item: item) { content($0).modifier(SheetDress()) } }
}
/// Pages inside a sheet, with a way out on the first one.
struct SheetStack<C: View>: View {
    let close: SheetClose
    @ViewBuilder let content: C
    init(_ close: String = "Done", _ go: @escaping () -> Void = {}, @ViewBuilder content: () -> C) { self.close = SheetClose(title: close, go: go); self.content = content() }
    var body: some View { NavigationStack { content.environment(\.stackRoot, true).environment(\.sheetClose, close) } }
}
