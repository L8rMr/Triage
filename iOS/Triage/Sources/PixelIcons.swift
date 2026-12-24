import SwiftUI
import UIKit

/// The tab and sidebar icons for the pixel-era themes (Phosphor, Macintosh, Windows 95): 12×12 bitmaps drawn
/// square-edged, the way a CRT terminal or System 7 would have drawn them. Same grids as PixelIcons.kt on Android.
enum PixelIcons {
    static let grids: [String: [String]] = [
        "home": [
            ".....##.....",
            "....####....",
            "...##..##...",
            "..##....##..",
            ".##......##.",
            "############",
            ".#........#.",
            ".#.##..##.#.",
            ".#.##..##.#.",
            ".#........#.",
            ".#...##...#.",
            ".##########."],
        "heart": [
            "............",
            ".###....###.",
            "#####..#####",
            "############",
            "############",
            "############",
            ".##########.",
            "..########..",
            "...######...",
            "....####....",
            ".....##.....",
            "............"],
        "files": [
            "............",
            "####........",
            "#..#####....",
            "#.......####",
            "############",
            "#..........#",
            "#..........#",
            "#..........#",
            "#..........#",
            "#..........#",
            "############",
            "............"],
        "remote": [
            "############",
            "#..........#",
            "#.##.......#",
            "#.##.......#",
            "#..........#",
            "#..........#",
            "#..........#",
            "############",
            ".....##.....",
            ".....##.....",
            "...######...",
            "............"],
        "tools": [
            "............",
            "....####....",
            "....#..#....",
            "############",
            "#..........#",
            "#....##....#",
            "#####..#####",
            "#..........#",
            "#..........#",
            "#..........#",
            "############",
            "............"],
        "settings": [
            ".....##.....",
            "..#..##..#..",
            ".##########.",
            "..###..###..",
            ".##......##.",
            "####....####",
            "####....####",
            ".##......##.",
            "..###..###..",
            ".##########.",
            "..#..##..#..",
            ".....##....."],
        "help": [
            "...######...",
            "..##....##..",
            "..##....##..",
            "........##..",
            ".......##...",
            "......##....",
            ".....##.....",
            ".....##.....",
            "............",
            ".....##.....",
            ".....##.....",
            "............"],
    ]

    private static var cache: [String: UIImage] = [:]

    /// A template image (it takes the tab's tint), 2 points to a pixel.
    static func image(_ id: String) -> UIImage? {
        if let i = cache[id] { return i }
        guard let g = grids[id] else { return nil }
        let px: CGFloat = 2
        let r = UIGraphicsImageRenderer(size: CGSize(width: 12 * px, height: 12 * px))
        let img = r.image { c in
            UIColor.black.setFill()
            for (y, row) in g.enumerated() {
                for (x, ch) in row.enumerated() where ch == "#" {
                    c.fill(CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px, height: px))
                }
            }
        }.withRenderingMode(.alwaysTemplate)
        cache[id] = img
        return img
    }
}

extension Palette {
    /// Which icons fit the theme's era: pixels for the CRT and the early Macs and PCs, thin outlines for the
    /// drawn-by-hand looks (Linux, Braun), and today's filled symbols for the rest.
    var iconEra: IconEra {
        switch id {
        case "phosphor", "mac1bit", "win95": .pixel
        case "gnome", "braun": .outline
        default: .filled
        }
    }
}

enum IconEra { case pixel, outline, filled }

extension Pane {
    /// The tab's icon in the theme's era.
    func icon(_ p: Palette) -> Image {
        switch p.iconEra {
        case .pixel: if let i = PixelIcons.image(rawValue) { return Image(uiImage: i) }
        case .outline: return Image(systemName: outline)
        case .filled: break
        }
        return Image(systemName: symbol)
    }
    private var outline: String {
        switch self {
        case .home: "house"
        case .heart: "heart"
        case .files: "folder"
        case .remote: "display"
        case .tools: "wrench.and.screwdriver"
        case .settings: "gearshape"
        case .help: "questionmark.circle"
        }
    }
}

/// CI's simulator pictures of Settings (ci.yml). Only in a Simulator build, so nothing in a real install can turn it on.
enum Shots {
    #if targetEnvironment(simulator)
    static let on = ProcessInfo.processInfo.arguments.contains("-TriageShots")
    static var page: String? {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-TriageShotsPage").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil }
    }
    /// Lay Settings out as it looks with a computer paired and Pro owned.
    static let owned = ProcessInfo.processInfo.arguments.contains("-TriageShotsOwned")
    /// Files instead (with "-files.phone YES", this iPhone's).
    static let files = ProcessInfo.processInfo.arguments.contains("-TriageShotsFiles")
    /// The remote screen as it is half folded, with whatever picture it was given.
    static var laptop = false
    #else
    static let on = false
    static let page: String? = nil
    static let owned = false
    static let files = false
    static let laptop = false
    #endif
}
