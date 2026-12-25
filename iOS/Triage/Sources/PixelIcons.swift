import SwiftUI
import UIKit

/// The tab icons of the pixel-era looks until their own kit has them (Phosphor, Macintosh, Windows 95): 12×12 bitmaps drawn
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
    /// The CRT and the early Macs and PCs, whose icons are pixels.
    var pixels: Bool { ["phosphor", "mac1bit", "win95"].contains(id) }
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
