import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// What's under everything: your own background color, a wallpaper, and inverted colors (Settings, Appearance). The rules are GroundMath's.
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
        func h(_ n: String) -> RGB? { ((k.value(dark ? "dark" : "light", n) ?? k.value(dark ? "light" : "dark", n)) as? String).flatMap(RGB.init) }
        guard let bg = h("bg"), let ink = h("ink"), let dim = h("dim") else { return nil }
        // an ink that's partly see-through is as strong as it looks on the page
        func solid(_ n: String, _ c: RGB) -> RGB {
            guard let s = (k.value(dark ? "dark" : "light", n) ?? k.value(dark ? "light" : "dark", n)) as? String, s.count == 9, let a = Int(s.suffix(2), radix: 16) else { return c }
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
        guard let pick, case let k = Kit.of(id), k.json["light"] != nil, k.json["dark"] != nil, let l = words(k, dark: false), let d = words(k, dark: true) else { return nil }
        return GroundMath.darker(pick, light: l, dark: d) ? .dark : .light
    }

    private static let inks: Set<String> = ["dim", "heading", "title", "hint", "disabled", "onCase", "onCover", "onPlastic", "onWell", "onWellDim", "bold", "strong", "yours", "screenText", "glowText",
                                            "orangeText", "flippedDim", "litDim", "pen", "phoneDetail", "phoneValue", "shade", "shadow", "veil", "windowEdge"]
    private static let accents: Set<String> = ["accent", "good", "busy", "warn", "link", "heart", "heat", "phoneLink"]
    /// One of the kit's colors, moved to suit your background.
    static func dress(_ c: NSColor, _ name: String, _ k: Kit, dark: Bool) -> NSColor {
        guard pick != nil, !inks.contains(name), !name.lowercased().contains("ink"), let w = words(k, dark: dark), let g = color(k, dark: dark), let s = c.usingColorSpace(.sRGB) else { return c }
        let was = RGB(Int((s.redComponent * 255).rounded()), Int((s.greenComponent * 255).rounded()), Int((s.blueComponent * 255).rounded()))
        let now = name == "bg" ? g : accents.contains(name) ? GroundMath.legible(was, bg: w.bg, ground: g) : GroundMath.shift(was, w, ground: g)
        return now == was ? c : NSColor(now, alpha: s.alphaComponent)
    }

    // MARK: Wallpaper

    static let own: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Triage/wallpaper.jpg")
    private static var made: (key: String, image: CGImage)?

    /// The wallpaper as this theme wears it, for a window that's wide or tall.
    static func image(_ which: String? = nil, wide: Bool, dark: Bool, small: Bool = false) -> CGImage? {
        let t = ThemeStore.shared, k = Kit.of(t.current.id), paper = which ?? t.paper
        guard !paper.isEmpty, let w = words(k, dark: dark), let g = color(k, dark: dark) else { return nil }
        let smart = t.invert == "smart", key = "\(paper)|\(small)|\(wide)|\(dark)|\(k.id)|\(g.hex)|\(t.paperStrength)|\(t.accentHex)|\(t.highlightHex)|\(smart)|\(t.ownStamp)"
        if !small, let m = made, m.key == key { return m.image }
        let img: CGImage?
        if paper == "own" {
            // with light and dark swapped, the picture is for the page as it ends up
            let dim = smart ? GroundMath.swap(w.dim) : w.dim, page = smart ? GroundMath.swap(g) : g, light = (GroundMath.lum(w.ink) < GroundMath.lum(w.bg)) != smart
            let lut = GroundMath.photo(dim: dim, light: light, target: GroundMath.target(dim: dim, ground: page, strength: t.paperStrength))
            img = load(own).flatMap { redraw($0, small) { p in p[0] = lut[Int(p[0])]; p[1] = lut[Int(p[1])]; p[2] = lut[Int(p[2])] } }
        } else {
            let custom = RGB(t.highlightHex) ?? RGB(t.accentHex)
            let acc = custom ?? ((k.value(dark ? "dark" : "light", "accent") ?? k.value(dark ? "light" : "dark", "accent")) as? String).flatMap(RGB.init) ?? w.ink
            let go = GroundMath.target(dim: w.dim, ground: g, strength: t.paperStrength)
            let a = GroundMath.reach(w.ink, ground: g, dim: w.dim, target: go), b = GroundMath.reach(acc, ground: g, dim: w.dim, target: go)
            func mix(_ x: Int, _ y: Int, _ z: Int) -> ([Double], Int) { ((0...255).map { Double(x) + Double(y - x) * a * Double($0) / 255 }, z) }
            let r = mix(g.r, w.ink.r, acc.r), gr = mix(g.g, w.ink.g, acc.g), bl = mix(g.b, w.ink.b, acc.b)
            img = Kit.root.flatMap { load($0.appendingPathComponent("wallpapers/\(paper)-\(wide ? "wide" : "tall").png")) }.flatMap { redraw($0, small) { p in
                let i = Int(p[0]), c = Double(p[1]) / 255 * b
                p[0] = UInt8(r.0[i] + (Double(r.1) - r.0[i]) * c); p[1] = UInt8(gr.0[i] + (Double(gr.1) - gr.0[i]) * c); p[2] = UInt8(bl.0[i] + (Double(bl.1) - bl.0[i]) * c)
            } }
        }
        if let img, !small { made = (key, img) }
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
    static func keep(_ from: URL) -> String? {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 3000]
        guard let s = CGImageSourceCreateWithURL(from as CFURL, nil), let i = CGImageSourceCreateThumbnailAtIndex(s, 0, opts as CFDictionary) else { return "That file isn't a picture Triage can open." }
        try? FileManager.default.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let d = CGImageDestinationCreateWithURL(own as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return "Triage couldn't save a copy of that picture." }
        CGImageDestinationAddImage(d, i, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(d) ? nil : "Triage couldn't save a copy of that picture."
    }
    @MainActor static func choose() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.image]; p.allowsMultipleSelection = false; p.prompt = "Use as Wallpaper"
        guard p.runModal() == .OK, let u = p.url else { return }
        if let why = keep(u) { let a = NSAlert(); a.messageText = "That picture didn't work"; a.informativeText = why; a.runModal(); return }
        ThemeStore.shared.ownStamp += 1; ThemeStore.shared.paper = "own"
    }

    /// `--ground-check`: the color rules against Themes/ground.json (CI), then quit.
    static func check() -> Int32 {
        guard let u = Kit.root?.appendingPathComponent("ground.json"), let d = try? Data(contentsOf: u) else { print("ground.json is missing"); return 1 }
        let r = GroundMath.check(d); r.wrong.prefix(20).forEach { print("WRONG", $0) }
        var bad = r.wrong.count
        for p in papers { for s in ["wide", "tall"] where Kit.root.flatMap({ load($0.appendingPathComponent("wallpapers/\(p.id)-\(s).png")) }) == nil { print("MISSING", p.id, s); bad += 1 } }
        print("ground: \(r.ran) cases, \(bad) wrong"); return bad == 0 && r.ran > 100 ? 0 : 1
    }
}

extension NSColor {
    convenience init(_ c: RGB, alpha: CGFloat = 1) { self.init(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: alpha) }
}

/// Laid over a theme's own page, under everything on it. Nothing at all without a wallpaper.
struct WallpaperView: View {
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if !store.paper.isEmpty {
            GeometryReader { g in
                if let i = Ground.image(wide: g.size.width > g.size.height * 0.85, dark: scheme == .dark) {
                    let pic = Image(decorative: i, scale: 1).resizable().interpolation(.high).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped()
                    if store.paper == "own" { pic.natural() } else { pic }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// For a look that paints its own page: that color, or yours, and the wallpaper on it. `all`: the whole window's size and where this piece of
/// it starts, for a page made of windows that look out on one picture.
struct PageGround: View {
    let own: Color
    var all: CGRect? = nil
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack(alignment: .topLeading) {
            Self.plain(own, scheme == .dark)
            if let all { WallpaperView().frame(width: all.width, height: all.height).offset(x: -all.minX, y: -all.minY) } else { WallpaperView() }
        }
        .clipped()
    }
    static var any: Bool { let s = ThemeStore.shared; return !s.backHex.isEmpty || !s.paper.isEmpty }
    /// Only the color, for a word that covers a line behind it.
    static func plain(_ own: Color, _ dark: Bool) -> Color {
        let s = ThemeStore.shared
        guard !s.backHex.isEmpty, let c = Ground.color(Kit.of(s.current.id), dark: dark) else { return own }
        return Color(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255)
    }
}

/// The whole window, turned over. `smart`: light and dark change places and hues stay.
struct Inverted: ViewModifier {
    let how: String
    func body(content: Content) -> some View {
        switch how {
        case "smart": content.compositingGroup().colorInvert().hueRotation(.degrees(180))
        case "full": content.compositingGroup().colorInvert()
        default: content
        }
    }
}
extension View {
    /// A picture stays as it is when light and dark are swapped: turned over twice.
    @ViewBuilder func natural() -> some View { if ThemeStore.shared.invert == "smart" { colorInvert().hueRotation(.degrees(180)) } else { self } }
}
