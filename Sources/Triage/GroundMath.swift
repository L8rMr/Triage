import Foundation

/// The color rules behind "your own background". Tools/wallpapers/ground.py is the original, and Themes/ground.json holds the cases
/// every app's copy is tested with. Shared by the Mac and iPhone apps.
struct RGB: Equatable, Hashable {
    var r: Int, g: Int, b: Int
    init(_ r: Int, _ g: Int, _ b: Int) { self.r = r; self.g = g; self.b = b }
    init?(_ hex: String) {
        let t = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard t.count == 6 || t.count == 8, let v = UInt32(t.prefix(6), radix: 16) else { return nil }
        self.init(Int(v >> 16 & 0xFF), Int(v >> 8 & 0xFF), Int(v & 0xFF))
    }
    var hex: String { String(format: "%02X%02X%02X", r, g, b) }
}

enum GroundMath {
    private static let table: [Double] = (0...255).map { let v = Double($0) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    static func lin(_ v: Int) -> Double { table[min(255, max(0, v))] }
    static func enc(_ x: Double) -> Int { let v = min(1, max(0, x)); return Int(((v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055) * 255 + 0.5).rounded(.down)) }
    static func lum(_ c: RGB) -> Double { 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b) }
    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
    static func contrast(_ a: RGB, _ b: RGB) -> Double { contrast(lum(a), lum(b)) }

    typealias Lab = (l: Double, a: Double, b: Double)
    static func lab(_ c: RGB) -> Lab {
        let r = lin(c.r), g = lin(c.g), b = lin(c.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }
    static func rgb(_ p: Lab) -> RGB {
        func cube(_ v: Double) -> Double { v * v * v }
        let l = cube(p.l + 0.3963377774 * p.a + 0.2158037573 * p.b), m = cube(p.l - 0.1055613458 * p.a - 0.0638541728 * p.b), s = cube(p.l - 0.0894841775 * p.a - 1.2914855480 * p.b)
        return RGB(enc(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), enc(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s), enc(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }

    /// c, made lighter (or darker) a hundredth at a time until it's ok.
    static func walk(_ c: RGB, up: Bool, _ ok: (RGB) -> Bool) -> RGB {
        if ok(c) { return c }
        let p = lab(c)
        for i in 1...100 {
            let n = p.l + (up ? 0.01 : -0.01) * Double(i)
            if n >= 1 || n <= 0 { break }
            let k = min(1, up && p.l < 1 ? (1 - n) / (1 - p.l) : p.l > 0 ? n / p.l : 1), d = rgb((n, p.a * k, p.b * k))
            if ok(d) { return d }
        }
        return up ? RGB(255, 255, 255) : RGB(0, 0, 0)
    }
    /// The nearest shade of `c` that this theme's words can be read on.
    static func readable(_ c: RGB, ink: RGB, dim: RGB, bg: RGB) -> RGB {
        let i = min(7, contrast(ink, bg)), d = min(4.5, contrast(dim, bg)), li = lum(ink), ld = lum(dim)
        return walk(c, up: li < lum(bg)) { let l = lum($0); return contrast(l, li) >= i - 0.005 && contrast(l, ld) >= d - 0.005 }
    }
    struct Words { let ink: RGB, dim: RGB, bg: RGB }
    /// In a theme that comes in both: does this color suit the dark one better? The one that changes it least wins.
    static func darker(_ c: RGB, light: Words, dark: Words) -> Bool {
        func moved(_ w: Words) -> Double { abs(lab(c).l - lab(readable(c, ink: w.ink, dim: w.dim, bg: w.bg)).l) }
        return moved(dark) < moved(light)
    }
    /// A surface near the page's own color keeps its distance from it, as far as words on it can still be read. Anything further away is left alone.
    static func shift(_ role: RGB, _ w: Words, ground: RGB) -> RGB {
        let r = lab(role), b = lab(w.bg), g = lab(ground)
        if abs(r.l - b.l) > 0.24 || hypot(r.a - b.a, r.b - b.b) > 0.06 { return role }
        let i = min(6, contrast(w.ink, role)), d = min(3.8, contrast(w.dim, role)), li = lum(w.ink), ld = lum(w.dim)
        return walk(rgb((g.l + r.l - b.l, g.a + r.a - b.a, g.b + r.b - b.b)), up: li < lum(w.bg)) { let l = lum($0); return contrast(l, li) >= i - 0.005 && contrast(l, ld) >= d - 0.005 }
    }
    /// An accent that could be told from the theme's page can still be told from yours.
    static func legible(_ c: RGB, bg: RGB, ground: RGB) -> RGB {
        let t = min(3, contrast(c, bg)), g = lum(ground)
        return walk(c, up: g < 0.18) { contrast(lum($0), g) >= t - 0.005 }
    }
    /// How well the faintest words must still read over a wallpaper this strong (0 to 1).
    static func target(dim: RGB, ground: RGB, strength: Double) -> Double { let o = contrast(dim, ground); return o <= 3 ? o : o + (3 - o) * strength }
    /// How much of `mix` can go over the page before the faintest words are hard to read.
    static func reach(_ mix: RGB, ground: RGB, dim: RGB, target t: Double, most: Double = 0.9) -> Double {
        func ok(_ a: Double) -> Bool {
            func part(_ x: Int, _ y: Int) -> Double { let v = (Double(x) + Double(y - x) * a) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return contrast(0.2126 * part(ground.r, mix.r) + 0.7152 * part(ground.g, mix.g) + 0.0722 * part(ground.b, mix.b), lum(dim)) >= t
        }
        if ok(most) { return most }
        var lo = 0.0, hi = most
        for _ in 0..<20 { let m = (lo + hi) / 2; if ok(m) { lo = m } else { hi = m } }
        return lo
    }
    /// Your own picture, squeezed into the range words can be read on: where each channel's 256 values go.
    static func photo(dim: RGB, light: Bool, target t: Double) -> [UInt8] {
        if light { let lo = min(0.95, max(0, t * (lum(dim) + 0.05) - 0.05)); return (0...255).map { UInt8(enc(lo + (1 - lo) * lin($0))) } }
        let hi = min(1, max(0.004, (lum(dim) + 0.05) / t - 0.05)); return (0...255).map { UInt8(enc(hi * pow(lin($0), 0.6))) }
    }
    /// Light and dark change places and hues stay. Twice is where you started, or near it.
    static func swap(_ c: RGB) -> RGB {
        let r = Double(255 - c.r), g = Double(255 - c.g), b = Double(255 - c.b)
        func q(_ v: Double) -> Int { Int((min(255, max(0, v)) + 0.5).rounded(.down)) }
        return RGB(q(-0.574 * r + 1.430 * g + 0.144 * b), q(0.426 * r + 0.430 * g + 0.144 * b), q(0.426 * r + 1.430 * g - 0.856 * b))
    }

    /// Runs Themes/ground.json: how many cases, and the ones that came out differently here. One step in 255 is rounding.
    static func check(_ data: Data) -> (ran: Int, wrong: [String]) {
        guard let all = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return (0, ["ground.json can't be read"]) }
        var wrong: [String] = []
        func near(_ a: RGB, _ b: String) -> Bool { guard let b = RGB(b) else { return false }; return abs(a.r - b.r) <= 1 && abs(a.g - b.g) <= 1 && abs(a.b - b.b) <= 1 }
        for c in all {
            func h(_ k: String) -> RGB { RGB(c[k] as? String ?? "") ?? RGB(0, 0, 0) }
            func pair(_ k: String) -> (RGB, String) { let p = c[k] as? [String] ?? ["", ""]; return (RGB(p[0]) ?? RGB(0, 0, 0), p[1]) }
            let name = "\(c["theme"] ?? "") \(c["pick"] ?? "")", bg = h("bg"), ink = h("ink"), dim = h("dim")
            let g = readable(h("pick"), ink: ink, dim: dim, bg: bg)
            if !near(g, c["ground"] as? String ?? "") { wrong.append("\(name) ground \(g.hex)") }
            let gr = h("ground"), t = target(dim: dim, ground: gr, strength: 0.7), su = pair("surface"), li = pair("line"), ac = pair("accent")
            if !near(shift(su.0, Words(ink: ink, dim: dim, bg: bg), ground: gr), su.1) { wrong.append(name + " surface") }
            if !near(shift(li.0, Words(ink: ink, dim: dim, bg: bg), ground: gr), li.1) { wrong.append(name + " line") }
            if !near(legible(ac.0, bg: bg, ground: gr), ac.1) { wrong.append(name + " accent") }
            if abs(reach(ink, ground: gr, dim: dim, target: t) - ((c["inkReach"] as? NSNumber)?.doubleValue ?? -1)) > 0.01 { wrong.append(name + " reach") }
            let lut = photo(dim: dim, light: lum(ink) < lum(bg), target: t), ph = c["photo"] as? [String] ?? []
            for (i, p) in ["000000", "3060C0", "FFFFFF"].enumerated() where i < ph.count { let q = RGB(p)!; if !near(RGB(Int(lut[q.r]), Int(lut[q.g]), Int(lut[q.b])), ph[i]) { wrong.append("\(name) photo \(p)") } }
            if !near(swap(h("pick")), c["swap"] as? String ?? "") { wrong.append(name + " swap") }
        }
        return (all.count, wrong)
    }
}
