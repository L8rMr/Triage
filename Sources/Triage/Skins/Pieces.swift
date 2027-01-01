import SwiftUI
import AppKit

// The shared pieces: what pages are written in. Each hands its parts to the skin that's on (Skin.swift).

private var skin: any Skin { Skins.current }

// MARK: - Icons

/// An icon by its SF Symbol name. The theme's own drawing when the kit has one, sized by the font like a symbol is.
struct Icon: View {
    let symbol: String
    var kit: String? = nil
    var on = false
    /// Points. nil: as big as the text around it.
    var size: CGFloat? = nil

    init(_ symbol: String, on: Bool = false, size: CGFloat? = nil) { self.symbol = symbol; self.on = on; self.size = size }
    /// By its name in the kit, with a symbol for the looks that have no kit.
    init(kit: String, _ symbol: String, on: Bool = false, size: CGFloat? = nil) { self.kit = kit; self.symbol = symbol; self.on = on; self.size = size }

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let name = skin.asBefore ? nil : (kit ?? KitNames.of(symbol)), let img = Kit.of(skin.id).icon(name, on: on, small: (size ?? 16) < 28, dark: scheme == .dark) {
            if Kit.of(skin.id).pixel > 0 {
                let px: CGFloat = (size ?? 16) < 28 ? 16 : size == skin.metrics.drawn ? size ?? 32 : 32
                Image(nsImage: img).resizable().interpolation(.none).frame(width: px, height: px)
            } else if let size {
                Image(nsImage: img).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size)
            } else {
                // an unseen symbol takes the room, so the drawing grows and shrinks with the font
                Image(systemName: "square").hidden().overlay {
                    Image(nsImage: img).resizable().interpolation(.high).scaledToFit().scaleEffect(skin.metrics.iconScale)
                }
            }
        } else if let size {
            Image(systemName: symbol).symbolRenderingMode(skin.native ? nil : .monochrome).font(.system(size: size * 0.8)).frame(width: size, height: size)
        } else {
            Image(systemName: symbol).symbolRenderingMode(skin.native ? nil : .monochrome)
        }
    }
}

extension Label where Title == Text, Icon == Triage.Icon {
    init(_ title: String, icon: String) { self.init { Text(title) } icon: { Triage.Icon(icon) } }
}

// MARK: - Buttons

/// `.buttonStyle(.main)` once on a page or in a dialog, `.normal` for the rest, `.quiet` for words you can press.
struct SkinButton: PrimitiveButtonStyle {
    var kind: ButtonKind = .normal
    func makeBody(configuration c: Configuration) -> some View {
        if skin.native {
            switch kind {
            case .main: Button(c).buttonStyle(.borderedProminent)
            case .quiet: Button(c).buttonStyle(.borderless)
            default: Button(c).buttonStyle(.bordered)
            }
        } else {
            Button(c).buttonStyle(DrawnButton(kind: c.role == .destructive && kind == .normal ? .danger : kind))
        }
    }
}
extension PrimitiveButtonStyle where Self == SkinButton {
    static var main: SkinButton { SkinButton(kind: .main) }
    static var normal: SkinButton { SkinButton(kind: .normal) }
    static var quiet: SkinButton { SkinButton(kind: .quiet) }
}

struct DrawnButton: ButtonStyle {
    let kind: ButtonKind
    func makeBody(configuration c: Configuration) -> some View { Face(kind: kind, c: c) }
    private struct Face: View {
        let kind: ButtonKind, c: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var on
        @Environment(\.isFocused) private var focused
        @Environment(\.controlSize) private var size
        @State private var hover = false
        var body: some View {
            skin.button(ButtonParts(label: AnyView(c.label), kind: kind, pressed: c.isPressed, hover: hover && on, on: on, focused: focused,
                                    small: size == .small || size == .mini, large: size == .large))
                .contentShape(Rectangle())
                .onHover { hover = $0 }
        }
    }
}

/// What a plain Button looks like with nothing said about it: set once, at the root of every window.
extension View {
    /// Every right-click menu. It's macOS's own menu, so its lines get macOS's own button: a theme's button in there made every line
    /// read "[" (Phosphor) or stand behind a giant arrow (Ulm).
    func rightClick<Items: View>(@ViewBuilder _ items: () -> Items) -> some View {
        let lines = items()
        return contextMenu { Group { lines }.buttonStyle(.automatic).toggleStyle(.automatic) }
    }
}

struct RootControls: ViewModifier {
    func body(content: Content) -> some View {
        let t = ThemeStore.shared.current
        if skin.native { content.modifier(ThemeButtons(chrome: t.chrome)) }
        else {
            content.buttonStyle(DrawnButton(kind: .normal)).menuStyle(.button).toggleStyle(SkinSwitch())
                .foregroundStyle(Theme.ink, Theme.ink2, Theme.ink3)
                .font(skin.font(13, .regular, .default)).environment(\.minimumScaleFactor, skin.leastScale)
        }
    }
}

// MARK: - Switches and checkboxes

struct SkinSwitch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        if skin.native { Toggle(c).toggleStyle(.switch) } else { Face(c: c) }
    }
    private struct Face: View {
        let c: ToggleStyleConfiguration
        @Environment(\.isEnabled) private var on
        @Environment(\.controlSize) private var size
        @Environment(\.skinLabels) private var labels
        var body: some View {
            Button { c.isOn.toggle() } label: {
                skin.toggle(SwitchParts(on: c.isOn, enabled: on, small: size == .small || size == .mini, label: labels == .hidden ? nil : AnyView(c.label)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label } }
        }
    }
}

struct SkinCheck: ToggleStyle {
    var some = false
    func makeBody(configuration c: Configuration) -> some View {
        if skin.native { Toggle(c).toggleStyle(.checkbox) } else { Face(c: c, some: some) }
    }
    private struct Face: View {
        let c: ToggleStyleConfiguration, some: Bool
        @Environment(\.isEnabled) private var on
        @Environment(\.skinLabels) private var labels
        @State private var hover = false
        var body: some View {
            Button { c.isOn.toggle() } label: {
                skin.check(CheckParts(on: c.isOn, some: self.some, enabled: on, hover: hover, label: labels == .hidden ? nil : AnyView(c.label)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { hover = $0 }
            .accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label } }
        }
    }
}
extension ToggleStyle where Self == SkinSwitch { static var skinSwitch: SkinSwitch { SkinSwitch() } }
extension ToggleStyle where Self == SkinCheck {
    static var skinCheck: SkinCheck { SkinCheck() }
    /// Some of what's inside is ticked.
    static var skinSome: SkinCheck { SkinCheck(some: true) }
}

/// Whether `.labelsHidden()` was asked for: our own toggles have to know, and macOS doesn't tell a style.
private struct LabelsKey: EnvironmentKey { static let defaultValue: Visibility = .automatic }
extension EnvironmentValues { var skinLabels: Visibility { get { self[LabelsKey.self] } set { self[LabelsKey.self] = newValue } } }
extension View {
    func noLabel() -> some View { labelsHidden().environment(\.skinLabels, .hidden) }
}

// MARK: - Sliders, meters, choices, fields

struct Slide<V: BinaryFloatingPoint>: View where V.Stride: BinaryFloatingPoint {
    @Binding var value: V
    let range: ClosedRange<V>
    var step: V?
    init(value: Binding<V>, in range: ClosedRange<V>, step: V? = nil) { _value = value; self.range = range; self.step = step }
    @Environment(\.isEnabled) private var on
    @Environment(\.controlSize) private var size

    private var part: Double { range.upperBound > range.lowerBound ? Double((value - range.lowerBound) / (range.upperBound - range.lowerBound)) : 0 }
    private func set(_ p: Double) {
        var v = range.lowerBound + V(min(max(p, 0), 1)) * (range.upperBound - range.lowerBound)
        if let step { v = range.lowerBound + ((v - range.lowerBound) / step).rounded() * step }
        value = min(max(v, range.lowerBound), range.upperBound)
    }
    private func nudge(_ by: Double) { set(part + (step.map { Double($0 / (range.upperBound - range.lowerBound)) } ?? 0.01) * by) }

    var body: some View {
        if skin.native {
            if let step { Slider(value: $value, in: range, step: V.Stride(step)) } else { Slider(value: $value, in: range) }
        } else {
            skin.slide(SlideParts(value: part, enabled: on, small: size == .small || size == .mini, move: set))
                .focusable()
                .onMoveCommand { d in if d == .left || d == .down { nudge(-1) } else { nudge(1) } }
                .accessibilityElement()
                .accessibilityValue("\(Int((part * 100).rounded())) percent")
                .accessibilityAdjustableAction { nudge($0 == .increment ? 5 : -5) }
        }
    }
}

/// How full something is, with the mark where Triage speaks up.
struct Meter: View {
    let value: Double
    var mark: Double? = nil
    var tone: MeterParts.Tone = .reading
    var id: String? = nil
    @Environment(\.onRaised) private var raised
    var body: some View { skin.meter(MeterParts(value: value.isFinite ? min(max(value, 0), 1) : 0, mark: mark, tone: tone, raised: raised, id: id)) }
}

/// Something under way, by how much of it is done.
struct ProgressBar: View {
    let value: Double
    var body: some View { if skin.native { ProgressView(value: min(max(value, 0), 1)) } else { Meter(value: value, tone: .progress) } }
}

/// Under way, and nobody knows for how long.
struct Busy: View {
    var text: String? = nil
    init(_ text: String? = nil) { self.text = text }
    var body: some View {
        if skin.native { if let text { ProgressView(text) } else { ProgressView().controlSize(.small) } }
        else if let text { skin.note(NoteParts(kind: .waiting, icon: nil, title: text, text: "", action: nil)) }
        else { Text("…").font(.ui(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2).accessibilityLabel("Working") }
    }
}

/// A pop-up list of choices, one picked.
struct Choose<T: Hashable>: View {
    var title = ""
    @Binding var selection: T
    let options: [(T, String)]
    init(_ title: String = "", selection: Binding<T>, options: [(T, String)]) { self.title = title; _selection = selection; self.options = options }
    var body: some View {
        if skin.native {
            Picker(title, selection: $selection) { ForEach(options.indices, id: \.self) { Text(options[$0].1).tag(options[$0].0) } }.labelsHidden()
        } else {
            Menu {
                ForEach(options.indices, id: \.self) { i in
                    Button { selection = options[i].0 } label: { if options[i].0 == selection { Label(options[i].1, systemImage: "checkmark") } else { Text(options[i].1) } }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(options.first { $0.0 == selection }?.1 ?? "").lineLimit(1)
                    Icon("chevron.down").font(.system(size: 9))
                }
            }
            .menuIndicator(.hidden).fixedSize().environment(\.opensList, true)
            .accessibilityLabel(title)
        }
    }
}

/// Set around a button that opens a list of choices, for a skin that draws those another way.
private struct OpensListKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var opensList: Bool { get { self[OpensListKey.self] } set { self[OpensListKey.self] = newValue } } }

/// Around a text field or anything typed into. `focused` draws the ring.
struct FieldLook: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        if skin.native { content.textFieldStyle(.roundedBorder) }
        else { skin.field(AnyView(content.textFieldStyle(.plain).font(.ui(size: 13)).focused($focused)), focused: focused) }
    }
}
extension View {
    func fieldLook() -> some View { modifier(FieldLook()) }
    /// The words in an empty field, in the second ink (macOS colors its own, whatever it's told).
    func hint(_ words: String, _ on: Bool) -> some View {
        overlay(alignment: .leading) { if on { Text(words).font(.ui(size: 13)).foregroundStyle(Theme.ink2).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) } }
    }
}

/// A field that narrows a list down, with its own way to empty it.
struct FilterField: View {
    let hint: String
    @Binding var text: String
    var search = false
    @FocusState private var focused: Bool
    var body: some View {
        skin.field(AnyView(HStack(spacing: 8) {
            Icon(search ? "magnifyingglass" : "line.3.horizontal.decrease").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            TextField(hint, text: $text, prompt: Text("")).textFieldStyle(.plain).font(.ui(size: 13)).focused($focused).hint(hint, text.isEmpty)
            if !text.isEmpty {
                Button { text = "" } label: { Icon("xmark.circle.fill").font(.ui(size: 11)) }.buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Clear")
            }
        }), focused: focused)
    }
}

// MARK: - Surfaces and rows

private struct RaisedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var onRaised: Bool { get { self[RaisedKey.self] } set { self[RaisedKey.self] = newValue } } }

/// Every `.glass()` in the app comes through here. `inset`: the padding inside, so a skin without boxes can line the words up.
struct SkinCard: ViewModifier {
    let kind: CardKind, radius: CGFloat, inset: CGFloat
    func body(content: Content) -> some View { skin.card(AnyView(content), CardParts(kind: kind, radius: radius, inset: inset)) }
}
extension View {
    func glass(_ radius: CGFloat = 16, _ kind: CardKind = .group, inset: CGFloat = 14) -> some View { modifier(SkinCard(kind: kind, radius: radius, inset: inset)) }
    /// A page's own margins, and the width it stops at.
    func pagePad() -> some View {
        let m = skin.metrics
        return padding(.horizontal, m.pad).padding(.top, m.top).padding(.bottom, m.pad)
            .frame(maxWidth: m.widest == .infinity ? .infinity : m.widest + m.pad * 2, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    /// A line in a list you can choose.
    func rowLook(_ selected: Bool = false, odd: Bool = false, inset: CGFloat = 10) -> some View { modifier(RowLook(selected: selected, odd: odd, inset: inset)) }
}
extension View {
    /// The name in a row that can be chosen.
    func nameLook(_ on: Bool) -> some View { skin.picked(AnyView(self), on) }
}
private struct RowLook: ViewModifier {
    let selected: Bool, odd: Bool, inset: CGFloat
    @State private var hover = false
    func body(content: Content) -> some View {
        skin.row(AnyView(content), RowParts(selected: selected, hover: hover, odd: odd, inset: inset)).onHover { hover = $0 }
    }
}

/// Around a list that scrolls, `row` high each, with `above` over the first: no row is cut at the foot, in a theme that asks for it.
struct WholeRows: ViewModifier {
    let row: CGFloat, above: CGFloat
    func body(content: Content) -> some View {
        if skin.metrics.wholeRows {
            GeometryReader { g in content.frame(height: max(row, ((g.size.height - above) / row).rounded(.down) * row + above), alignment: .top) }
        } else { content }
    }
}

struct Hairline: View {
    /// The room a box's content leaves at its sides: without the box, the line stops there too.
    var inset: CGFloat = 0
    @Environment(\.onRaised) private var raised
    var body: some View { Rectangle().fill(raised ? skin.palette.ruleRaised : skin.palette.rule).frame(height: 1).padding(.horizontal, skin.metrics.boxed ? 0 : inset).accessibilityHidden(true) }
}

struct Heading: View {
    let text: String
    var note: String? = nil
    init(_ text: String, note: String? = nil) { self.text = text; self.note = note }
    var body: some View { skin.heading(text, note: note).accessibilityAddTraits(.isHeader) }
}

struct PageHead<Trailing: View>: View {
    var kicker: String? = nil
    let title: String
    var note: String? = nil
    var big = false
    var icon: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        skin.head(HeadParts(kicker: kicker, title: title, note: note, big: big, icon: icon, trailing: Trailing.self == EmptyView.self ? nil : AnyView(trailing)))
    }
}
extension PageHead where Trailing == EmptyView {
    init(kicker: String? = nil, title: String, note: String? = nil, big: Bool = false, icon: String? = nil) {
        self.init(kicker: kicker, title: title, note: note, big: big, icon: icon) { EmptyView() }
    }
}

/// Nothing here, something went wrong, or a word of explanation, in place and never a pop-up.
struct Note<Action: View>: View {
    let kind: NoteParts.Kind
    var icon: String? = nil
    let title: String
    var text = ""
    @ViewBuilder var action: Action
    var body: some View {
        skin.note(NoteParts(kind: kind, icon: icon, title: title, text: text, action: Action.self == EmptyView.self ? nil : AnyView(action)))
    }
}
extension Note where Action == EmptyView {
    init(_ kind: NoteParts.Kind, icon: String? = nil, _ title: String, text: String = "") { self.init(kind: kind, icon: icon, title: title, text: text) { EmptyView() } }
}

/// A word or two about a row: "Your call", "Saved", "Healthy".
struct Tag: View {
    let text: String
    var tone: TagParts.Tone = .plain
    init(_ text: String, _ tone: TagParts.Tone = .plain) { self.text = text; self.tone = tone }
    var body: some View { skin.tag(TagParts(text: text, tone: tone)) }
}

// MARK: - Questions

/// One per window: whatever asks, the answer comes up in the middle of that window.
final class DialogCenter: ObservableObject {
    struct Open: Identifiable { let id = UUID(); let question: Question; let close: () -> Void }
    @Published var open: Open?
    func ask(_ q: Question, close: @escaping () -> Void) -> UUID { let o = Open(question: q, close: close); open = o; return o.id }
    func drop(_ id: UUID) { if open?.id == id { open = nil } }
}
private struct DialogKey: EnvironmentKey { static let defaultValue: DialogCenter? = nil }
extension EnvironmentValues { var dialogs: DialogCenter? { get { self[DialogKey.self] } set { self[DialogKey.self] = newValue } } }

/// At the root of every window and sheet.
struct DialogHost: ViewModifier {
    @StateObject private var center = DialogCenter()
    func body(content: Content) -> some View {
        content.environment(\.dialogs, center).accessibilityHidden(center.open != nil).overlay {
            if let o = center.open {
                ZStack {
                    skin.palette.shade.ignoresSafeArea().contentShape(Rectangle()).onTapGesture {}
                    skin.dialog(Question(title: o.question.title, rows: o.question.rows, text: o.question.text, list: o.question.list, answers: o.question.answers.map { a in
                        Question.Answer(label: a.label, danger: a.danger) { center.open = nil; o.close(); a.run() }
                    }, cancel: o.question.cancel)) { center.open = nil; o.close() }
                    .environment(\.onRaised, true)
                    .accessibilityAddTraits(.isModal)
                }
                .transition(.opacity)
            }
        }
        .animation(ThemeStore.shared.reduceMotion ? nil : .easeOut(duration: 0.12), value: center.open?.id)
    }
}

private struct Asking: ViewModifier {
    let on: Bool
    let make: () -> Question
    let close: () -> Void
    @Environment(\.dialogs) private var dialogs
    @State private var id: UUID?
    func body(content: Content) -> some View {
        if skin.native || dialogs == nil {
            let q = on ? make() : Question(title: "", answers: [])
            content.confirmationDialog(q.title, isPresented: Binding(get: { on }, set: { if !$0 { close() } }), titleVisibility: .visible) {
                ForEach(q.answers.indices, id: \.self) { i in Button(q.answers[i].label, role: q.answers[i].danger ? .destructive : nil) { let run = q.answers[i].run; close(); run() } }
                Button(q.cancel, role: .cancel) { close() }
            } message: { Text([q.text, q.list].filter { !$0.isEmpty }.joined(separator: "\n\n")) }
        } else {
            content
                .onChange(of: on, initial: true) { _, now in
                    if now, id == nil { id = dialogs?.ask(make()) { id = nil; close() } }
                    else if !now, let i = id { dialogs?.drop(i); id = nil }
                }
                .onDisappear { if let i = id { dialogs?.drop(i); id = nil } }
        }
    }
}
extension View {
    func question(_ on: Binding<Bool>, _ make: @escaping () -> Question) -> some View {
        modifier(Asking(on: on.wrappedValue, make: make) { on.wrappedValue = false })
    }
    /// Asks about one thing; it's gone again once there's an answer.
    func question<T>(_ item: Binding<T?>, _ make: @escaping (T) -> Question) -> some View {
        modifier(Asking(on: item.wrappedValue != nil, make: { item.wrappedValue.map(make) ?? Question(title: "", answers: []) }) { item.wrappedValue = nil })
    }
}

// MARK: - Getting around

/// One place in a sidebar, menu, or dock. The skin draws it; this gives it its click, its right-click menu, its tooltip, and, for a
/// pinned tool, dragging off to take it away.
struct NavButton<Look: View>: View {
    let item: NavItem
    @ViewBuilder let look: (_ on: Bool, _ hover: Bool) -> Look
    @EnvironmentObject var model: AppModel
    @State private var hover = false

    var body: some View {
        let on = item.isOn(model.route), tool = Nav.all.contains { $0.id == item.id } || item.id == "settings" ? nil : ToolID(rawValue: item.id)
        Group {
            if let tool {
                look(on, hover).contentShape(Rectangle()).onTapGesture { model.route = item.route }      // a tap: Buttons swallow the mouse, so drags never start
                    .draggable(FavoriteDrag.fav(tool)) { Text(item.title).padding(8) }
                    .accessibilityElement(children: .ignore).accessibilityLabel(item.title).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityAction { model.route = item.route }
            } else {
                Button { model.route = item.route } label: { look(on, hover).contentShape(Rectangle()) }.buttonStyle(.plain)
                    .accessibilityLabel(item.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .onHover { hover = $0 }
        .rightClick {
            Button("Open \(item.title)") { model.route = item.route }
            if item.id == "files" { Button("Open in Two Panes") { model.route = .files; if model.panes.count < 2 { model.toggleSplit() } } }
            if let tool { Button("Take Off the Sidebar") { Favorites.remove(tool.rawValue) } }
        }
    }
}

/// Around a sidebar: tools dropped here stay.
private struct TakesTools: ViewModifier {
    @State private var over = false
    func body(content: Content) -> some View {
        content
            .overlay { if over { RoundedRectangle(cornerRadius: skin.metrics.radius).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).padding(4).allowsHitTesting(false) } }
            .dropDestination(for: String.self) { items, _ in
                let tools = items.compactMap(FavoriteDrag.tool(from:))
                tools.forEach(Favorites.add)
                return !tools.isEmpty
            } isTargeted: { over = $0 }
    }
}
extension View { func takesTools() -> some View { modifier(TakesTools()) } }

// MARK: - Charts

/// A small line of recent values. `bar` marks where it stops being calm.
struct Trend: View {
    let values: [Double]
    var range: ClosedRange<Double>? = nil
    var color: Color = Theme.ink2
    var width: CGFloat = 1.5
    var tip = true
    var floor = false
    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let lo = range?.lowerBound ?? values.min() ?? 0, hi = max(range?.upperBound ?? values.max() ?? 1, lo + 0.0001)
            let r = tip ? width * 1.6 : 0, w = size.width - r * 2, h = size.height - r * 2
            func at(_ i: Int) -> CGPoint {
                CGPoint(x: r + w * CGFloat(i) / CGFloat(values.count - 1), y: r + h * (1 - CGFloat((min(max(values[i], lo), hi) - lo) / (hi - lo))))
            }
            var p = Path(); p.move(to: at(0))
            for i in 1..<values.count { p.addLine(to: at(i)) }
            if floor { ctx.fill(Path(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1)), with: .color(Theme.stroke)) }
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            if tip { let e = at(values.count - 1); ctx.fill(Path(ellipseIn: CGRect(x: e.x - r, y: e.y - r, width: r * 2, height: r * 2)), with: .color(Theme.ink)) }
        }
        .accessibilityHidden(true)
    }
}

/// A column's name over a list that doesn't sort.
struct TableTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Skins.current.column(ColumnParts(title: text, sorted: false, ascending: true, right: false)) }
}

/// A file's icon: the theme's drawing of its kind, or the file's own where macOS knows better (apps, and the looks from before skins).
struct FileIcon: View {
    let url: URL
    var folder: Bool? = nil
    var size: CGFloat = 18
    var body: some View {
        if Skins.current.asBefore || url.pathExtension == "app" {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: size, height: size).natural().accessibilityHidden(true)
        } else {
            let dir = folder ?? (url.pathExtension.isEmpty && FS.isFolder(url))
            if let own = Skins.current.fileIcon(dir ? "folder" : FileWords.icon(url.pathExtension), size: size) { own.accessibilityHidden(true) }
            else { Icon(kit: dir ? Skins.current.folderIcon : FileWords.icon(url.pathExtension), dir ? "folder.fill" : "doc", size: size + 2).foregroundStyle(dir ? Skins.current.palette.folder ?? Theme.accent : Theme.ink2).accessibilityHidden(true) }
        }
    }
}

enum FileWords {
    static func icon(_ ext: String) -> String {
        if ext.lowercased() == "pdf" { return "pdf" }
        if sheets.contains(ext.lowercased()) { return "sheet" }
        switch FileKind.of(ext) {
        case .images: return "picture"
        case .videos: return "video"
        case .audio: return "music"
        case .archives: return "archive"
        case .installers: return "installer"
        default: return "document"
        }
    }
    private static let sheets: Set<String> = ["xls", "xlsx", "csv", "numbers", "tsv"]
    /// One plain word for what a file is.
    static func kind(_ ext: String, folder: Bool) -> String {
        if folder { return "Folder" }
        let e = ext.lowercased()
        if e == "pdf" { return "PDF" }
        if e == "app" { return "App" }
        if sheets.contains(e) { return "Spreadsheet" }
        if ["key", "ppt", "pptx"].contains(e) { return "Presentation" }
        switch FileKind.of(e) {
        case .images: return "Picture"
        case .videos: return "Movie"
        case .audio: return "Sound"
        case .archives: return "Archive"
        case .installers: return "Installer"
        case .documents: return "Document"
        case .code: return "Code"
        case .other: return e.isEmpty ? "File" : e.uppercased() + " file"
        }
    }
}
