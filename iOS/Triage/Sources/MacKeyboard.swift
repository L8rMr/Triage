import SwiftUI
import UIKit
import AudioToolbox

/// A MacBook keyboard, drawn key for key: esc + F-row, number row, ⇥ QWERTY, ⇪ ASDF, ⇧ ZXCV, fn ⌃ ⌥ ⌘ space ⌘ ⌥ and the inverted-T arrows.
/// Modifiers work like the Mac's Sticky Keys: tap once for the next key, tap twice to lock.
struct MacKeyboard: View {
    @Binding var mods: Set<String>
    @Binding var locked: Set<String>
    var showFRow = true
    let press: (_ key: String, _ mods: [String]) -> Void

    private struct K: Identifiable {
        let id = UUID()
        let label: String
        var shifted: String? = nil
        let key: String          // name the Mac understands
        var width: CGFloat = 1
        var mod: String? = nil
        var small = false
        var symbol: String? = nil
    }

    /// The MacBook top row: what each F-key does by default (hold fn for plain F1–F12).
    static let fSymbols = ["sun.min", "sun.max", "rectangle.3.group", "magnifyingglass", "mic", "moon",
                           "backward.fill", "playpause.fill", "forward.fill", "speaker.slash", "speaker.wave.1", "speaker.wave.3"]

    private var rows: [[K]] { W.pc ? pcRows : macRows }

    /// A PC laptop keyboard: Esc, plain F-keys, Delete · Backspace, Tab, Caps Lock, Enter, Shift.
    private var pcRows: [[K]] {
        var r: [[K]] = []
        if showFRow {
            r.append([K(label: "Esc", key: "escape", width: 1.2, small: true)] +
                     (1...12).map { K(label: "F\($0)", key: "f\($0)", small: true) } +
                     [K(label: "Del", key: "forwarddelete", width: 1.2, small: true)])
        }
        let num: [(String, String)] = [("`", "~"), ("1", "!"), ("2", "@"), ("3", "#"), ("4", "$"), ("5", "%"), ("6", "^"), ("7", "&"), ("8", "*"), ("9", "("), ("0", ")"), ("-", "_"), ("=", "+")]
        r.append(num.map { K(label: $0.0, shifted: $0.1, key: $0.0) } + [K(label: "Backspace", key: "delete", width: 1.9, small: true)])
        r.append([K(label: "Tab", key: "tab", width: 1.5, small: true)] + "qwertyuiop".map { K(label: String($0), key: String($0)) } +
                 [K(label: "[", shifted: "{", key: "["), K(label: "]", shifted: "}", key: "]"), K(label: "\\", shifted: "|", key: "\\")])
        r.append([K(label: "Caps Lock", key: "caps", width: 1.8, small: true)] + "asdfghjkl".map { K(label: String($0), key: String($0)) } +
                 [K(label: ";", shifted: ":", key: ";"), K(label: "'", shifted: "\"", key: "'"), K(label: "Enter", key: "return", width: 1.8, small: true)])
        r.append([K(label: "Shift", key: "", width: 2.3, mod: "shift", small: true)] + "zxcvbnm".map { K(label: String($0), key: String($0)) } +
                 [K(label: ",", shifted: "<", key: ","), K(label: ".", shifted: ">", key: "."), K(label: "/", shifted: "?", key: "/"),
                  K(label: "Shift", key: "", width: 2.3, mod: "shift", small: true)])
        return r
    }

    private var macRows: [[K]] {
        var r: [[K]] = []
        if showFRow {
            r.append([K(label: "esc", key: "escape", width: 1.4, small: true)] +
                     (1...12).map { K(label: "F\($0)", key: "f\($0)", small: true, symbol: Self.fSymbols[$0 - 1]) })
        }
        let num: [(String, String)] = [("`", "~"), ("1", "!"), ("2", "@"), ("3", "#"), ("4", "$"), ("5", "%"), ("6", "^"), ("7", "&"), ("8", "*"), ("9", "("), ("0", ")"), ("-", "_"), ("=", "+")]
        r.append(num.map { K(label: $0.0, shifted: $0.1, key: $0.0) } + [K(label: "delete", key: "delete", width: 1.5, small: true)])
        r.append([K(label: "tab", key: "tab", width: 1.5, small: true)] + "qwertyuiop".map { K(label: String($0), key: String($0)) } +
                 [K(label: "[", shifted: "{", key: "["), K(label: "]", shifted: "}", key: "]"), K(label: "\\", shifted: "|", key: "\\")])
        r.append([K(label: "caps lock", key: "caps", width: 1.8, small: true)] + "asdfghjkl".map { K(label: String($0), key: String($0)) } +
                 [K(label: ";", shifted: ":", key: ";"), K(label: "'", shifted: "\"", key: "'"), K(label: "return", key: "return", width: 1.8, small: true)])
        r.append([K(label: "shift", key: "", width: 2.3, mod: "shift", small: true)] + "zxcvbnm".map { K(label: String($0), key: String($0)) } +
                 [K(label: ",", shifted: "<", key: ","), K(label: ".", shifted: ">", key: "."), K(label: "/", shifted: "?", key: "/"),
                  K(label: "shift", key: "", width: 2.3, mod: "shift", small: true)])
        return r
    }

    private var shifted: Bool { mods.contains("shift") || locked.contains("shift") }
    @State private var echo: [String] = []          // the last keys that went to the Mac, so every press is confirmed
    @State private var echoAt = Date.distantPast

    private func sent(_ key: String, _ m: [String]) {
        let marks = (W.pc ? [("ctrl", "Ctrl+"), ("opt", "Alt+"), ("win", "⊞+"), ("shift", "⇧"), ("cmd", "Ctrl+")] : [("ctrl", "⌃"), ("opt", "⌥"), ("shift", "⇧"), ("cmd", "⌘")])
            .filter { m.contains($0.0) }.map(\.1).joined()
        let names = ["delete": "⌫", "return": "↩", "tab": "⇥", "space": "␣", "escape": "esc", "left": "←", "right": "→", "up": "↑", "down": "↓"]
        var face = names[key] ?? key
        if face.count == 1, m.contains("shift") { face = face.uppercased() }
        let tag = marks + face
        // a held key reads "⌫×14", not fourteen ⌫s
        if let last = echo.last, last == tag || last.hasPrefix(tag + "×") {
            let n = (Int(last.split(separator: "×").last.map(String.init) ?? "") ?? 1) + 1
            echo[echo.count - 1] = "\(tag)×\(n)"
        } else {
            echo = Array((echo + [tag]).suffix(14))
        }
        echoAt = Date()
        let at = echoAt
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if echoAt == at { withAnimation(.easeOut(duration: 0.3)) { echo = [] } } }
    }

    // MARK: Touch: one UIKit layer over the whole keyboard, like the iPhone's own

    /// The bottom row, as keys too (mods carry no key name: they arm or lock instead).
    private var bottomKeys: [K] {
        W.pc
        ? [K(label: "Ctrl", key: "", width: 1.25, mod: "ctrl", small: true, symbol: "control"),
           K(label: "Win", key: "", width: 1, mod: "win", small: true, symbol: "square.grid.2x2"),
           K(label: "Alt", key: "", width: 1.25, mod: "opt", small: true, symbol: "option"),
           K(label: "", key: "space", width: 5.5),
           K(label: "Alt", key: "", width: 1.25, mod: "opt", small: true, symbol: "option"),
           K(label: "Ctrl", key: "", width: 1.25, mod: "ctrl", small: true, symbol: "control")]
        : [K(label: "fn", key: "", width: 1, mod: "fn", small: true, symbol: "globe"),
           K(label: "control", key: "", width: 1, mod: "ctrl", small: true, symbol: "control"),
           K(label: "option", key: "", width: 1, mod: "opt", small: true, symbol: "option"),
           K(label: "command", key: "", width: 1.25, mod: "cmd", small: true, symbol: "command"),
           K(label: "", key: "space", width: 5),
           K(label: "command", key: "", width: 1.25, mod: "cmd", small: true, symbol: "command"),
           K(label: "option", key: "", width: 1, mod: "opt", small: true, symbol: "option")]
    }
    private static let arrows: [String: K] = ["up": K(label: "▲", key: "up", small: true), "left": K(label: "◀", key: "left", small: true),
                                              "down": K(label: "▼", key: "down", small: true), "right": K(label: "▶", key: "right", small: true)]

    /// Every key has a fixed id by where it sits ("3.5" is row 3, key 5; "b.2" the bottom row; "a.up" an arrow).
    private func key(_ id: String) -> K? {
        let p = id.split(separator: ".")
        guard p.count == 2 else { return nil }
        if p[0] == "b" { return Int(p[1]).flatMap { bottomKeys.indices.contains($0) ? bottomKeys[$0] : nil } }
        if p[0] == "a" { return Self.arrows[String(p[1])] }
        guard let r = Int(p[0]), let c = Int(p[1]), rows.indices.contains(r), rows[r].indices.contains(c) else { return nil }
        return rows[r][c]
    }
    private static let repeating: Set<String> = ["delete", "left", "right", "up", "down", "space"]

    @State private var pressed: Set<String> = []        // keys under a finger right now (or lit a moment after)
    @State private var balloon: String?                 // the key whose balloon shows
    @State private var hits: [KeyHit] = []
    @State private var repeater = Repeater()

    private func popText(_ k: K) -> String? {
        if k.symbol != nil || k.small || k.mod != nil || Self.repeating.contains(k.key) { return nil }
        if let s = k.shifted { return shifted ? s : k.label }
        return k.label.count == 1 && shifted ? k.label.uppercased() : k.label
    }

    private func fire(_ k: K) {
        let m = Array(mods.union(locked))
        press(k.key, m)
        sent(k.key, m)
        if !mods.isEmpty { mods = [] }
    }

    /// Touch down: everything happens now, in this order: the feel, the light and balloon, then the key goes out.
    private func down(_ id: String) {
        guard let k = key(id) else { return }
        pressed.insert(id)
        if let mod = k.mod {
            KeyFeel.modifier()
            if locked.contains(mod) { locked.remove(mod); mods.remove(mod) }
            else if mods.contains(mod) { mods.remove(mod); locked.insert(mod) }      // second tap locks it
            else { mods.insert(mod) }
            return
        }
        if k.key == "caps" {
            KeyFeel.modifier()
            if locked.contains("shift") { locked.remove("shift") } else { locked.insert("shift") }
            return
        }
        KeyFeel.down(sound: k.key == "delete" ? 1155 : (k.small ? 1156 : 1104))
        if popText(k) != nil { balloon = id }
        fire(k)
        if Self.repeating.contains(k.key) {
            repeater.start(id) { [k] in fire(k); KeyFeel.repeatTick() }
        }
    }

    private func up(_ id: String) {
        repeater.stop(id)
        if let k = key(id), k.mod == nil, k.key != "caps" { KeyFeel.up() }
        // keep the light on long enough to be seen, even after a lightning-fast tap
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
            pressed.remove(id)
            if balloon == id { balloon = nil }
        }
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let rowsCount = CGFloat(rows.count + 1)
            let h = min((g.size.height - 4 * rowsCount) / rowsCount, w / 15 * 1.05)
            ZStack(alignment: .bottom) {
                VStack(spacing: 4) {
                    ForEach(rows.indices, id: \.self) { i in
                        // every row fills exactly the width there is: no key ever hangs off an edge
                        let units = rows[i].reduce(0) { $0 + $1.width }
                        let unit = (w - 4 * CGFloat(rows[i].count - 1)) / units
                        HStack(spacing: 4) {
                            ForEach(Array(rows[i].enumerated()), id: \.offset) { j, k in
                                face(k, id: "\(i).\(j)", width: unit * k.width, h: i == 0 && showFRow ? h * 0.72 : h)
                            }
                        }
                    }
                    bottomRow(width: w, h: h)
                }
                .frame(width: w, height: g.size.height, alignment: .bottom)
                // the balloon, above every row so nothing covers it
                if let id = balloon, let k = key(id), let t = popText(k), let r = hits.first(where: { $0.id == id })?.rect {
                    KeyBalloon(text: t, key: r).frame(width: w, height: g.size.height, alignment: .topLeading)
                }
                KeyTouchLayer(hits: hits, down: down, up: up)
            }
            .coordinateSpace(name: "kb")
            .onPreferenceChange(KeyHitsKey.self) { hits = $0 }
        }
        .onAppear { KeyFeel.prepare() }
        .onDisappear { repeater.stopAll() }
        .overlay(alignment: .topTrailing) {
            if !echo.isEmpty {
                Text(echo.joined(separator: " "))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.phosphor)
                    .lineLimit(1).truncationMode(.head)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.black.opacity(0.65), in: Capsule())
                    .offset(y: -30)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
    }

    /// fn ⌃ ⌥ ⌘ [space] ⌘ ⌥ ◀▲▼▶ (or Ctrl Win Alt [space] Alt Ctrl), in laptop proportions, summing to the full width.
    private func bottomRow(width: CGFloat, h: CGFloat) -> some View {
        let keys = bottomKeys
        let units = keys.reduce(0) { $0 + $1.width } + 3          // + the arrows' 3 units
        let unit = (width - 4 * CGFloat(keys.count)) / units
        let arrow = (unit * 3 - 4) / 3
        return HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { j, k in face(k, id: "b.\(j)", width: unit * k.width, h: h) }
            // inverted T
            VStack(spacing: 2) {
                face(Self.arrows["up"]!, id: "a.up", width: arrow, h: h / 2 - 1)
                HStack(spacing: 2) {
                    face(Self.arrows["left"]!, id: "a.left", width: arrow, h: h / 2 - 1)
                    face(Self.arrows["down"]!, id: "a.down", width: arrow, h: h / 2 - 1)
                    face(Self.arrows["right"]!, id: "a.right", width: arrow, h: h / 2 - 1)
                }
            }
            .frame(width: unit * 3)
        }
        .frame(width: width)
    }

    /// How a key looks. It never handles touches itself: it just says where it is, and the touch layer does the rest.
    @ViewBuilder private func face(_ k: K, id: String, width: CGFloat, h: CGFloat) -> some View {
        let lit = pressed.contains(id)
        let on = k.mod.map { mods.contains($0) || locked.contains($0) } ?? false
        let lock = k.mod.map { locked.contains($0) } ?? (k.key == "caps" && locked.contains("shift"))
        Group {
            if k.mod != nil {
                if k.symbol != nil {
                    VStack(alignment: .leading, spacing: 1) {
                        Image(systemName: k.symbol!).font(.system(size: max(9, h * 0.28)))
                        Text(k.label).font(.system(size: max(7, h * 0.2)))
                    }
                    .padding(.leading, 4).padding(.bottom, 3)
                    .frame(width: width, height: h, alignment: .bottomLeading)
                } else {
                    Text("⇧ " + k.label).font(.system(size: max(8, h * 0.24))).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: width, height: h)
                }
            } else if k.key == "caps" {
                HStack {
                    Circle().fill(lock ? Color.phosphor : Color.white.opacity(0.25)).frame(width: 5, height: 5)
                    Text(k.label).font(.system(size: max(8, h * 0.22))).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(width: width, height: h)
            } else if let sym = k.symbol {
                VStack(spacing: 1) {
                    if !(mods.contains("fn") || locked.contains("fn")) {
                        Image(systemName: sym).font(.system(size: max(9, h * 0.36), weight: .medium))
                    }
                    Text(k.label).font(.system(size: max(6, h * 0.2))).opacity(mods.contains("fn") || locked.contains("fn") ? 1 : 0.5)
                }
                .frame(width: width, height: h)
            } else if let sh = k.shifted {
                VStack(spacing: 0) {
                    Text(sh).font(.system(size: max(8, h * 0.26))).opacity(shifted ? 1 : 0.55)
                    Text(k.label).font(.system(size: max(10, h * 0.32))).opacity(shifted ? 0.55 : 1)
                }
                .frame(width: width, height: h)
            } else {
                Text(k.label.count == 1 && shifted ? k.label.uppercased() : k.label)
                    .font(.system(size: k.small ? max(8, h * 0.24) : max(12, h * 0.42), weight: k.small ? .regular : .medium))
                    .frame(width: width, height: h)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(lit || on ? Color.black : .white)
        .background(lit ? Color.phosphor : on ? Color.phosphor.opacity(lock ? 1 : 0.75) : Color.white.opacity(0.11),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .scaleEffect(lit && balloon != id ? 0.94 : 1)
        .background(GeometryReader { gg in
            Color.clear.preference(key: KeyHitsKey.self, value: [KeyHit(id: id, rect: gg.frame(in: .named("kb")))])
        })
    }
}

/// Where each key sits, so the touch layer can tell which one a finger landed on.
struct KeyHit: Equatable { let id: String; let rect: CGRect }
struct KeyHitsKey: PreferenceKey {
    static var defaultValue: [KeyHit] = []
    static func reduce(value: inout [KeyHit], nextValue: () -> [KeyHit]) { value.append(contentsOf: nextValue()) }
}

/// Held delete, space and arrows: one press now, then repeats after a beat, like any keyboard.
final class Repeater {
    private var timers: [String: Timer] = [:]
    func start(_ id: String, _ act: @escaping () -> Void) {
        stop(id)
        let started = Date()
        timers[id] = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in
            self?.timers[id] = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { t in
                // belt and braces: never more than 8 seconds of repeating
                guard Date().timeIntervalSince(started) < 8 else { t.invalidate(); return }
                act()
            }
        }
    }
    func stop(_ id: String) { timers.removeValue(forKey: id)?.invalidate() }
    func stopAll() { timers.values.forEach { $0.invalidate() }; timers = [:] }
}

/// The iPhone keyboard's way of touching: raw UIKit touches over the whole keyboard, every finger on its own,
/// acting the instant it lands (no gesture recognizer waiting to decide). A touch that lands in a gap goes to the
/// nearest key; release always ends that touch's key, so nothing can stick.
private struct KeyTouchLayer: UIViewRepresentable {
    let hits: [KeyHit]
    let down: (String) -> Void
    let up: (String) -> Void

    func makeUIView(context: Context) -> KeyTouchView { KeyTouchView() }
    func updateUIView(_ v: KeyTouchView, context: Context) { v.hits = hits; v.down = down; v.up = up }
}

final class KeyTouchView: UIView {
    var hits: [KeyHit] = []
    var down: (String) -> Void = { _ in }
    var up: (String) -> Void = { _ in }
    private var active: [ObjectIdentifier: String] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        backgroundColor = .clear
    }
    required init?(coder: NSCoder) { fatalError() }

    private func key(at p: CGPoint) -> String? {
        if let h = hits.first(where: { $0.rect.contains(p) }) { return h.id }
        // in a gap between keys: the closest one, if it's really close
        let near = hits.min { a, b in Self.dist(p, a.rect) < Self.dist(p, b.rect) }
        return near.flatMap { Self.dist(p, $0.rect) < 10 ? $0.id : nil }
    }
    private static func dist(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX), dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let id = key(at: t.location(in: self)) else { continue }
            active[ObjectIdentifier(t)] = id
            down(id)
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    private func finish(_ touches: Set<UITouch>) {
        for t in touches { if let id = active.removeValue(forKey: ObjectIdentifier(t)) { up(id) } }
    }
}

/// What a key press feels like: a firm tap going down, a softer one coming up, and the iPhone keyboard's own click
/// (it follows the ring/silent switch; Settings › Remote › Key clicks turns it off).
enum KeyFeel {
    private static let downGen = UIImpactFeedbackGenerator(style: .rigid)
    private static let upGen = UIImpactFeedbackGenerator(style: .soft)
    private static let tickGen = UISelectionFeedbackGenerator()
    static var clicks: Bool { UserDefaults.standard.object(forKey: "remote.keyClicks") as? Bool ?? true }

    static func prepare() { downGen.prepare(); upGen.prepare(); tickGen.prepare() }
    static func down(sound: SystemSoundID = 1104) {
        downGen.impactOccurred(intensity: 0.9); downGen.prepare()
        if clicks { AudioServicesPlaySystemSound(sound) }
    }
    static func up() { upGen.impactOccurred(intensity: 0.45); upGen.prepare() }
    static func repeatTick() { tickGen.selectionChanged(); tickGen.prepare() }
    static func modifier() {
        downGen.impactOccurred(intensity: 0.7); downGen.prepare()
        if clicks { AudioServicesPlaySystemSound(1156) }
    }
}

/// The iPhone keyboard's balloon: the key grows up out of itself, wider than the key, with the letter big at the top,
/// so you see what you hit even under your thumb.
private struct KeyBalloon: View {
    let text: String
    let key: CGRect
    var body: some View {
        let bw = max(key.width * 1.55, key.width + 18), bh = key.height * 1.25
        let top = key.minY - bh + 6
        ZStack(alignment: .top) {
            // the neck: exactly the key, so the balloon grows out of it
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.phosphor)
                .frame(width: key.width, height: key.height)
                .position(x: key.midX, y: key.midY)
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.phosphor)
                .frame(width: bw, height: bh)
                .overlay(Text(text).font(.system(size: max(22, key.height * 0.62), weight: .regular)).foregroundStyle(.black).minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, 4))
                .position(x: key.midX, y: top + bh / 2)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
        }
        .allowsHitTesting(false)
        .transition(.asymmetric(insertion: .scale(scale: 0.7, anchor: .bottom).combined(with: .opacity), removal: .opacity))
    }
}

