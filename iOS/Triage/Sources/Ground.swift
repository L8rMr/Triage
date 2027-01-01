import SwiftUI
import UIKit
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

/// What's under everything: your own background color, a wallpaper, and inverted colors (Settings, Appearance). This phone only.
/// The rules are GroundMath's. The Mac: Ground.swift.
enum Ground {
    struct Paper: Identifiable { let id: String, title: String, what: String }
    static let papers: [Paper] = [
        .init(id: "longline", title: "Long Line", what: "One line that's a pulse, then the city, then a pulse again"),
        .init(id: "waiting", title: "Waiting Room", what: "Everybody here is a little unwell"),
        .init(id: "platter", title: "Platter", what: "A hard disk with its lid off"),
        .init(id: "night", title: "Night Shift", what: "The servers are on, and somebody's keeping them company"),
        .init(id: "hot", title: "Hot Spots", what: "A circuit board, mapped like mountains"),
    ]
    // colors are asked for while drawing, and that isn't always on the main thread
    private static let lock = NSLock()
    private static func safely<T>(_ f: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return f() }
    private static var picked: RGB?
    /// The one color you picked, if you did.
    static var pick: RGB? { safely { picked } }
    static func set(_ hex: String) { let c = hex.isEmpty ? nil : RGB(hex); safely { picked = c } }

    // MARK: Colors

    private static var words: [String: GroundMath.Words] = [:]
    static func words(_ k: Kit, dark: Bool) -> GroundMath.Words? {
        let key = k.id + (dark ? "-d" : "-l")
        if let w = safely({ words[key] }) { return w }
        func h(_ n: String) -> RGB? { k.plain(n, dark: dark).map { RGB(Int($0 >> 24 & 0xFF), Int($0 >> 16 & 0xFF), Int($0 >> 8 & 0xFF)) } }
        guard let bg = h("bg"), let ink = h("ink"), let dim = h("dim") else { return nil }
        // an ink that's partly see-through is as strong as it looks on the page
        func solid(_ n: String, _ c: RGB) -> RGB {
            guard let v = k.plain(n, dark: dark), v & 0xFF != 0xFF else { return c }
            let a = Int(v & 0xFF)
            func m(_ x: Int, _ y: Int) -> Int { y + (x - y) * a / 255 }
            return RGB(m(c.r, bg.r), m(c.g, bg.g), m(c.b, bg.b))
        }
        let w = GroundMath.Words(ink: solid("ink", ink), dim: solid("dim", dim), bg: bg); safely { words[key] = w }
        return w
    }
    private static var grounds: [String: RGB] = [:]
    /// Your color, in the nearest shade this theme's words can be read on; the theme's own page without one.
    static func color(_ k: Kit, dark: Bool) -> RGB? {
        guard let w = words(k, dark: dark) else { return nil }
        guard let pick else { return w.bg }
        let key = "\(k.id)\(dark)\(pick.hex)"
        if let g = safely({ grounds[key] }) { return g }
        let g = GroundMath.readable(pick, ink: w.ink, dim: w.dim, bg: w.bg)
        safely { if grounds.count > 200 { grounds = [:] }; grounds[key] = g }
        return g
    }
    /// In a theme with both, your color says whether it's light or dark.
    static func scheme(_ id: String) -> ColorScheme? {
        guard let pick, case let k = Kit.of(id), k.both, let l = words(k, dark: false), let d = words(k, dark: true) else { return nil }
        return GroundMath.darker(pick, light: l, dark: d) ? .dark : .light
    }

    private static let inks: Set<String> = ["dim", "heading", "title", "hint", "disabled", "onCase", "onCover", "onPlastic", "onWell", "onWellDim", "bold", "strong", "yours", "screenText", "glowText",
                                            "orangeText", "flippedDim", "litDim", "pen", "phoneDetail", "phoneValue", "shade", "shadow", "veil", "windowEdge"]
    private static let accents: Set<String> = ["accent", "good", "busy", "warn", "link", "heart", "heat", "phoneLink"]
    /// One of the kit's colors, moved to suit your background.
    static func dress(_ v: UInt32, _ name: String, _ k: Kit, dark: Bool) -> UInt32 {
        guard pick != nil, !inks.contains(name), !name.lowercased().contains("ink"), let w = words(k, dark: dark), let g = color(k, dark: dark) else { return v }
        let was = RGB(Int(v >> 24 & 0xFF), Int(v >> 16 & 0xFF), Int(v >> 8 & 0xFF))
        let now = name == "bg" ? g : accents.contains(name) ? GroundMath.legible(was, bg: w.bg, ground: g) : GroundMath.shift(was, w, ground: g)
        return UInt32(now.r) << 24 | UInt32(now.g) << 16 | UInt32(now.b) << 8 | v & 0xFF
    }

    // MARK: Wallpaper

    static let own: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("wallpaper.jpg")
    private static var thumbs: [String: CGImage] = [:]
    private static var made: (key: String, image: CGImage)?

    /// The wallpaper as this theme wears it, for a window that's wide or tall.
    static func image(_ which: String? = nil, wide: Bool, dark: Bool, small: Bool = false) -> CGImage? {
        let t = ThemeModel.shared, k = Kit.of(t.activeID), paper = which ?? t.paper
        guard !paper.isEmpty, let w = words(k, dark: dark), let g = color(k, dark: dark) else { return nil }
        let strength = (t.paperStrength * 10).rounded() / 10        // in steps, so dragging the slider draws it ten times at most
        let smart = t.invert == "smart", key = "\(paper)|\(small)|\(wide)|\(dark)|\(k.id)|\(g.hex)|\(strength)|\(t.colors["highlights"] ?? "")|\(t.colors["all"] ?? "")|\(smart)|\(t.ownStamp)"
        if !small, let m = made, m.key == key { return m.image }
        if small, let i = thumbs[key] { return i }
        let img: CGImage?
        if paper == "own" {
            // with light and dark swapped, the picture is for the page as it ends up
            let dim = smart ? GroundMath.swap(w.dim) : w.dim, page = smart ? GroundMath.swap(g) : g, light = (GroundMath.lum(w.ink) < GroundMath.lum(w.bg)) != smart
            let lut = GroundMath.photo(dim: dim, light: light, target: GroundMath.target(dim: dim, ground: page, strength: strength))
            img = load(own).flatMap { redraw($0, small) { p in p[0] = lut[Int(p[0])]; p[1] = lut[Int(p[1])]; p[2] = lut[Int(p[2])] } }
        } else {
            let custom = RGB(t.colors["highlights"] ?? "") ?? RGB(t.colors["all"] ?? "")
            let acc = custom ?? k.plain("accent", dark: dark).map { RGB(Int($0 >> 24 & 0xFF), Int($0 >> 16 & 0xFF), Int($0 >> 8 & 0xFF)) } ?? w.ink
            let go = GroundMath.target(dim: w.dim, ground: g, strength: strength)
            let a = GroundMath.reach(w.ink, ground: g, dim: w.dim, target: go), b = GroundMath.reach(acc, ground: g, dim: w.dim, target: go)
            func mix(_ x: Int, _ y: Int, _ z: Int) -> ([Double], Int) { ((0...255).map { Double(x) + Double(y - x) * a * Double($0) / 255 }, z) }
            let r = mix(g.r, w.ink.r, acc.r), gr = mix(g.g, w.ink.g, acc.g), bl = mix(g.b, w.ink.b, acc.b)
            img = Kit.folder.flatMap { load($0.appendingPathComponent("wallpapers/\(paper)-\(wide ? "wide" : "tall").png")) }.flatMap { redraw($0, small) { p in
                let i = Int(p[0]), c = Double(p[1]) / 255 * b
                p[0] = UInt8(r.0[i] + (Double(r.1) - r.0[i]) * c); p[1] = UInt8(gr.0[i] + (Double(gr.1) - gr.0[i]) * c); p[2] = UInt8(bl.0[i] + (Double(bl.1) - bl.0[i]) * c)
            } }
        }
        if let img { if small { if thumbs.count > 30 { thumbs = [:] }; thumbs[key] = img } else { made = (key, img) } }
        return img
    }
    private static func load(_ u: URL) -> CGImage? {
        CGImageSourceCreateWithURL(u as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
    private static func redraw(_ img: CGImage, _ small: Bool, _ each: (UnsafeMutablePointer<UInt8>) -> Void) -> CGImage? {
        let k = small ? min(1, 380 / CGFloat(max(img.width, 1))) : 1, w = max(1, Int(CGFloat(img.width) * k)), h = max(1, Int(CGFloat(img.height) * k))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let d = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for i in 0..<(w * h) { each(d + i * 4) }
        return c.makeImage()
    }

    /// Your own picture: a copy is kept with Triage, no bigger than it needs to be and without where it was taken.
    static func keep(_ from: Data) -> String? {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 2400]
        guard let s = CGImageSourceCreateWithData(from as CFData, nil), let i = CGImageSourceCreateThumbnailAtIndex(s, 0, opts as CFDictionary) else { return "That isn't a picture Triage can open." }
        try? FileManager.default.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let d = CGImageDestinationCreateWithURL(own as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return "Triage couldn't save a copy of that picture." }
        CGImageDestinationAddImage(d, i, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(d) ? nil : "Triage couldn't save a copy of that picture."
    }
}

/// Laid over a theme's own page, under everything on it. Nothing at all without a wallpaper.
struct WallpaperView: View {
    @ObservedObject private var theme = ThemeModel.shared
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if !theme.paper.isEmpty {
            GeometryReader { g in
                if g.size.width > 1, let i = Ground.image(wide: g.size.width > g.size.height * 0.85, dark: scheme == .dark) {
                    Image(decorative: i, scale: 1).resizable().interpolation(.high).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped().modifier(Kept(on: theme.paper == "own"))
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
/// A theme's page and the wallpaper on it.
struct PageBack: View {
    /// These put it inside their own page: a screen in a case, and windows that look out on one picture.
    static let own: Set = ["flip", "slumber", "rpg"]
    @ObservedObject private var theme = ThemeModel.shared
    var body: some View { ZStack { Worn { $0.backdrop() }; if !Self.own.contains(theme.activeID) { WallpaperView() } } }
}
extension Ground {
    static var any: Bool { let t = ThemeModel.shared; return !t.backHex.isEmpty || !t.paper.isEmpty }
    /// The page's color as a view paints it.
    static func plain(dark: Bool) -> Color { color(Kit.of(ThemeModel.shared.activeID), dark: dark).map { Color(.sRGB, red: Double($0.r) / 255, green: Double($0.g) / 255, blue: Double($0.b) / 255) } ?? .clear }
}

/// The whole app, turned over. Not while the computer's own screen is up: that's shown as it is.
struct Inverted: ViewModifier {
    /// The phone's own clock isn't turned over, so the app's own window says which ink it needs.
    var clock = false
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var theme = ThemeModel.shared
    func body(content: Content) -> some View {
        let how = theme.upright ? "" : theme.invert
        // the same view either way once it's been used: a different one would start the page over, and Remote, which turns this off while it's up, with it
        if theme.turnedOnce || !theme.invert.isEmpty {
            content.contrast(how.isEmpty ? 1 : -1).hueRotation(.degrees(how == "smart" ? 180 : 0)).background {
                if clock, !how.isEmpty { TurnedClock(white: !(theme.activeID == "xp" || scheme == .dark)).frame(width: 0, height: 0).accessibilityHidden(true) }
            }
        } else { content }
    }
}
/// An empty window over the app, for iOS to take the clock's color from (as XPClock does).
struct TurnedClock: UIViewRepresentable {
    let white: Bool
    func makeUIView(context: Context) -> Holder { let v = Holder(); v.isUserInteractionEnabled = false; v.ink.white = white; return v }
    func updateUIView(_ v: Holder, context: Context) { if v.ink.white != white { v.ink.white = white; v.ink.setNeedsStatusBarAppearanceUpdate() } }
    static func dismantleUIView(_ v: Holder, coordinator: ()) { v.over?.isHidden = true; v.over = nil }
    final class Holder: UIView {
        let ink = Ink(); var over: UIWindow?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            over?.isHidden = true; over = nil
            guard let s = window?.windowScene else { return }
            let w = UIWindow(windowScene: s)
            w.windowLevel = .normal + 2; w.backgroundColor = .clear; w.isUserInteractionEnabled = false; w.accessibilityElementsHidden = true
            w.rootViewController = ink; w.isHidden = false
            over = w
        }
    }
    final class Ink: UIViewController {
        var white = false
        override var preferredStatusBarStyle: UIStatusBarStyle { white ? .lightContent : .darkContent }
        override func viewDidLoad() { super.viewDidLoad(); view.backgroundColor = .clear; view.isUserInteractionEnabled = false }
    }
}
/// A picture stays as it is when light and dark are swapped: turned over twice.
struct Kept: ViewModifier {
    var on = true
    @ObservedObject private var theme = ThemeModel.shared
    func body(content: Content) -> some View { if on, theme.invert == "smart", !theme.upright { content.colorInvert().hueRotation(.degrees(180)) } else { content } }
}

// MARK: - Settings

/// A wheel in a sheet of its own, so dragging on it never scrolls the page.
struct WheelAsk: Identifiable { let id: String, title: String, hex: String, set: (String?) -> Void }
struct WheelSheet: View {
    let ask: WheelAsk
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 18) {
            Text(ask.title).type(.title3.weight(.semibold)).frame(maxWidth: .infinity)
            ColorWheel(ask.hex, size: 264, ink: .ink, edge: .edge) { ask.set($0) }
            Button("Done") { dismiss() }.buttonStyle(MainButton())
            Button("Use the Theme's Own") { ask.set(nil); dismiss() }.buttonStyle(.word)
        }
        .padding(.horizontal, 20).padding(.vertical, 24).frame(maxWidth: 420).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(560), .large]).interactiveDismissDisabled()
    }
}

/// Settings, Appearance: the background, inverted colors, and the wallpaper.
struct GroundSection: View {
    @ObservedObject private var theme = ThemeModel.shared
    @Binding var wheel: WheelAsk?
    @State private var photo: PhotosPickerItem?
    @State private var why: String?
    static let hexes = ["FFFFFF", "F4E8CF", "DCE9DF", "CFE0F4", "F8D3DF", "4A2C2A", "0F3B3A", "12264F", "2D1B45", "3A3A3C", "000000"]

    var body: some View {
        Section {
            ColorRow(title: "Background", hexes: Self.hexes, now: theme.backHex.isEmpty ? nil : theme.backHex, wheel: $wheel) { theme.backHex = $0 ?? "" }
            VStack(alignment: .leading, spacing: 8) {
                Text("Invert colors")
                Choose("Invert colors", $theme.invert, [("Off", ""), ("Light and dark", "smart"), ("Everything", "full")])
                Text(theme.invert == "full" ? "Everything, like a photo negative." : theme.invert == "smart" ? "Light and dark trade places. Pictures stay as they are." : "Trade light for dark, or turn every color over.")
                    .type(.footnote).foregroundStyle(Color.quiet)
            }
            .padding(.vertical, 4)
        } header: { Text("Background") } footer: { Text("If words would be hard to read on a color, Triage uses its nearest readable shade.") }
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10, alignment: .top)], spacing: 14) {
                tile("", "None") { theme.paper = "" }
                ForEach(Ground.papers) { p in tile(p.id, p.title, p.what) { theme.paper = p.id } }
                if FileManager.default.fileExists(atPath: Ground.own.path) { tile("own", "Yours") { theme.paper = "own" } }
            }
            .padding(.vertical, 6)
            PhotosPicker(selection: $photo, matching: .images) { GoRow(icon: "picture", title: theme.paper == "own" ? "Pick another picture" : "Use your own picture", arrow: false) }.buttonStyle(.rowPress)
            if !theme.paper.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("How strong").accessibilityHidden(true)
                    Slide(name: "How strong the wallpaper is", value: $theme.paperStrength, range: 0...1, spoken: { "\(Int($0 * 100)) percent" })
                }
            }
            if let why { Text(why).type(.footnote).foregroundStyle(Color.coral) }
        } header: { Text("Wallpaper") } footer: { Text("Ours are drawn in your theme's colors. All of them stay faint enough to read over.") }
        .onChange(of: photo) { _, p in
            guard let p else { return }
            Task {
                let d = try? await p.loadTransferable(type: Data.self)
                why = d.map { Ground.keep($0) } ?? "That picture couldn't be read from Photos."
                if why == nil { theme.ownStamp += 1; theme.paper = "own" }
                photo = nil
            }
        }
    }

    private func tile(_ id: String, _ title: String, _ what: String = "", _ go: @escaping () -> Void) -> some View {
        let on = theme.paper == id, edge = RoundedRectangle(cornerRadius: min(12, Skins.tokens.radius))
        return Button(action: go) {
            VStack(spacing: 5) {
                PaperTile(id: id).frame(height: 132).clipShape(edge).overlay(edge.strokeBorder(on ? Color.ink : Color.edge.opacity(0.6), lineWidth: on ? 3 : 1))
                Text(title).type(.footnote.weight(on ? .semibold : .regular)).multilineTextAlignment(.center)
            }
        }
        .buttonStyle(PlainPress()).accessibilityElement(children: .ignore).accessibilityLabel("\(title) wallpaper").accessibilityHint(what).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
private struct PaperTile: View {
    let id: String
    @ObservedObject private var theme = ThemeModel.shared
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Skins.tokens.bg.overlay {
            if id.isEmpty { Icon("close").foregroundStyle(Color.quiet) }
            else if let i = Ground.image(id, wide: false, dark: scheme == .dark, small: true) { Image(decorative: i, scale: 1).resizable().scaledToFill().modifier(Kept(on: id == "own")) }
        }
        .clipped()
    }
}

/// A row of colors to press, the theme's own first, and a wheel for any other.
struct ColorRow: View {
    let title: String, hexes: [String], now: String?
    @Binding var wheel: WheelAsk?
    let set: (String?) -> Void
    var body: some View {
        let mine = now.map { !hexes.contains($0) } ?? false
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { set(nil) } label: {
                        Text("A").type(.caption2.weight(.semibold)).foregroundStyle(Color.quiet).frame(width: 32, height: 32)
                            .overlay(Circle().strokeBorder(now == nil ? Color.ink : Color.quiet.opacity(0.4), lineWidth: now == nil ? 2 : 1))
                    }
                    .accessibilityLabel("\(title): theme color").accessibilityAddTraits(now == nil ? .isSelected : [])
                    Button { wheel = WheelAsk(id: title, title: title, hex: now ?? "2F8FC8", set: set) } label: {
                        Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)).frame(width: 32, height: 32)
                            .overlay(Circle().fill(mine ? Palette.hex(UInt32(now ?? "", radix: 16) ?? 0xFFFFFF) : .white).frame(width: 15, height: 15))
                            .overlay(Circle().strokeBorder(mine ? Color.ink : .clear, lineWidth: 3))
                    }
                    .accessibilityLabel("\(title): any color, with a wheel").accessibilityAddTraits(mine ? .isSelected : [])
                    ForEach(hexes, id: \.self) { h in
                        Button { set(h) } label: {
                            Circle().fill(Palette.hex(UInt32(h, radix: 16) ?? 0)).frame(width: 32, height: 32)
                                .overlay(Circle().strokeBorder(now == h ? Color.ink : Color.quiet.opacity(0.4), lineWidth: now == h ? 3 : 1))
                        }
                        .accessibilityLabel("\(title): color \(h)").accessibilityAddTraits(now == h ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(PlainPress())
        }
        .padding(.vertical, 4)
    }
}
