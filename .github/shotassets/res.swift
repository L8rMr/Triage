import CoreGraphics
// the sharpest 16:10-ish mode this screen has, up to 1728 points wide (Retina first)
let d = CGMainDisplayID()
let o = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
let all = (CGDisplayCopyAllDisplayModes(d, o) as? [CGDisplayMode]) ?? []
for m in all { print(m.width, m.height, m.pixelWidth, m.pixelHeight) }
let ok = all.filter { $0.width >= 1200 && $0.width <= 1760 && Double($0.width) / Double($0.height) > 1.5 }
if let m = ok.max(by: { ($0.pixelWidth, -abs($0.width - 1440)) < ($1.pixelWidth, -abs($1.width - 1440)) }) {
    var c: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&c); CGConfigureDisplayWithDisplayMode(c, d, m, nil)
    print("picked", m.width, m.height, m.pixelWidth, CGCompleteDisplayConfiguration(c, .forSession).rawValue)
}
