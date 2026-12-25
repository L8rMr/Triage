import SwiftUI
import AppKit

enum HomeData {
    static func recentFiles() -> [FileItem] {
        let dirs = ["Desktop", "Documents", "Downloads"].map { Places.home.appendingPathComponent($0) }
        let all = dirs.flatMap { FS.list($0, showHidden: false) }.filter { !$0.isDir }
        return Array(all.sorted { $0.modified > $1.modified }.prefix(12))
    }

    static func downloads() -> [FileItem] {
        Array(FS.list(Places.downloads, showHidden: false).sorted { $0.added > $1.added }.prefix(5))
    }
}
