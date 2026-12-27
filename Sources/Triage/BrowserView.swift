import SwiftUI
import AppKit
import QuickLook

struct BrowserView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var showInspector = true
    @Environment(\.narrow) private var narrow
    /// The preview goes over the list: there's no room beside it.
    private var over: Bool { narrow || (Skins.current.metrics.snugPanes && model.panes.count > 1) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                FilesHead(pane: model.active, mode: $mode)
                PaneRow { i, pane in
                    PaneView(pane: pane, isActive: i == model.activePane, mode: Pro.isUnlocked ? mode : "list")   // free: the list
                        .simultaneousGesture(TapGesture().onEnded { model.activePane = i })
                }
                FilesFoot(pane: model.active)
            }
            // beside the list, or over it when there's no room for both
            if showInspector && !over { side }
        }
        .overlay(alignment: .trailing) {
            if showInspector && over && !model.active.selection.isEmpty { side.background(Theme.bg).clipped().shadow(color: Skins.current.palette.shadow, radius: 16).padding(.top, Skins.current.metrics.tallFilesHead ? 92 : 72) }      // under the buttons, so it can be closed
        }
        .quickLookPreview($model.peek)
    }

    private var side: some View {
        HStack(spacing: 0) { Rectangle().fill(Theme.stroke).frame(width: 1); InspectorSlot(pane: model.active) }
    }
}

/// The open folders side by side, each told how wide it is, so its columns can leave before they push the window's edge.
struct PaneRow<V: View>: View {
    @EnvironmentObject var model: AppModel
    @ViewBuilder let one: (Int, Pane) -> V
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 1) { ForEach(Array(model.panes.enumerated()), id: \.element.id) { i, pane in one(i, pane) } }
                .frame(width: g.size.width, height: g.size.height)
                .environment(\.paneRoom, g.size.width / CGFloat(max(1, model.panes.count)))
        }
    }
}
private struct PaneRoomKey: EnvironmentKey { static let defaultValue = CGFloat.infinity }
extension EnvironmentValues { var paneRoom: CGFloat { get { self[PaneRoomKey.self] } set { self[PaneRoomKey.self] = newValue } } }

/// Where you are, and what you can do here.
struct FilesHead: View {
    @ObservedObject var pane: Pane
    @Binding var mode: String
    @EnvironmentObject var model: AppModel
    @AppStorage("inspector") private var showInspector = true
    @AppStorage("groupBy") private var groupBy = GroupBy.none.rawValue
    @Environment(\.narrow) private var narrow

    var body: some View {
        let m = Skins.current.metrics
        Group {
            if m.tallFilesHead {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) { title; Spacer(minLength: 8); tools }
                    HStack(alignment: .center, spacing: 8) { Crumbs(pane: pane); Spacer(minLength: 8); filter }
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) { title; Crumbs(pane: pane) }
                    Spacer(minLength: 8)
                    filter
                    tools
                }
            }
        }
        .padding(.leading, m.pad).padding(.trailing, 14).padding(.top, 14).padding(.bottom, 8)
        .background { keys }
    }

    private var title: some View { Text(Places.name(pane.url)).font(.ui(size: 22, weight: .semibold)).lineLimit(1).accessibilityAddTraits(.isHeader) }
    private var filter: some View { FilterField(hint: "Filter", text: $pane.filterText).frame(width: narrow ? 104 : 132) }
    @ViewBuilder private var tools: some View {
        tool("folder.badge.plus", kit: "add", "New Folder (⇧⌘N)") { model.newFolder() }
        ThemeSegments(selection: Binding(get: { Pro.isUnlocked ? mode : "list" }, set: { if $0 == "list" || Pro.allow("Icon view") { mode = $0 } }),
                      options: [("list", "List", "list.bullet"), ("grid", "Grid", "square.grid.2x2")], iconOnly: true).frame(width: 80)
        tool("rectangle.split.2x1", on: model.panes.count > 1, model.panes.count > 1 ? "Close the second folder (⌘D)" : "Show two folders side by side (⌘D)") { model.toggleSplit() }
        tool("sidebar.right", on: showInspector, "Preview, and “Can I delete this?” (⌥⌘I)") { showInspector.toggle() }.keyboardShortcut("i", modifiers: [.command, .option])
        more
    }

    private func tool(_ symbol: String, kit: String? = nil, on: Bool = false, _ help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { ToolGlyph(symbol: symbol, kit: kit, on: on) }.buttonStyle(.plain).iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var more: some View {
        Menu {
            Button("Enclosing Folder (⌘↑)") { pane.goUp() }
            Button("Select All") { pane.selection = Set(pane.visible.map(\.url)) }
            Button("Peek") { model.peek = pane.selection.first }.disabled(pane.selection.isEmpty)
            Button("Open in Terminal") { FileOps.openTerminal(at: pane.url) }
            Divider()
            Picker("Sort by", selection: Binding(get: { pane.sortKey }, set: { pane.setSort($0, ascending: pane.sortAscending) })) {
                Text("Name").tag("name"); Text("Kind").tag("kind"); Text("Date changed").tag("modified"); Text("Date added").tag("added"); Text("Size").tag("size")
            }
            Picker("Order", selection: Binding(get: { pane.sortAscending }, set: { pane.setSort(pane.sortKey, ascending: $0) })) {
                Text("Smallest or oldest first").tag(true); Text("Biggest or newest first").tag(false)
            }
            Picker("Group by", selection: $groupBy) { ForEach(GroupBy.allCases) { Text($0.rawValue).tag($0.rawValue) } }
            Toggle("Show Hidden Files", isOn: $pane.showHidden)
            Divider()
            if model.panes.count > 1 {
                Button("Copy to Other Folder (F5)") { model.transfer(Array(pane.selection), move: false) }.disabled(pane.selection.isEmpty)
                Button("Move to Other Folder (F6)") { model.transfer(Array(pane.selection), move: true) }.disabled(pane.selection.isEmpty)
            }
            Button("Move to Trash") { model.trash(Array(pane.selection)) }.disabled(pane.selection.isEmpty)
        } label: { ToolGlyph(symbol: "ellipsis") }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("More")
    }

    /// Keys that work whether or not the menu has been opened.
    private var keys: some View {
        Group {
            Button("") { model.peek = pane.selection.first }.keyboardShortcut(.space, modifiers: []).disabled(pane.selection.isEmpty)
            Button("") { model.trash(Array(pane.selection)) }.keyboardShortcut(.delete, modifiers: .command).disabled(pane.selection.isEmpty)
            Button("") { pane.goUp() }.keyboardShortcut(.upArrow, modifiers: .command)
        }
        .buttonStyle(.plain).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }
}

/// A round toolbar button's face: chosen, or under the pointer.
struct ToolGlyph: View {
    let symbol: String
    var kit: String? = nil
    var on = false
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let p = Skins.current.palette, shape = RoundedRectangle(cornerRadius: Skins.current.metrics.buttonRadius, style: .circular)
        Group { if let kit { Icon(kit: kit, symbol, size: 20) } else { Icon(symbol, size: 20) } }
            .foregroundStyle(on ? Theme.on(true, Theme.accent) : p.ink).opacity(enabled ? 1 : 0.4)
            .frame(width: 32, height: 32).background(on ? p.pick : hover && enabled ? p.hover : .clear, in: shape).contentShape(Rectangle())
            .onHover { hover = $0 }
    }
}

/// This Mac › Users › Alex › Downloads. Each part goes there.
struct Crumbs: View {
    @ObservedObject var pane: Pane
    var body: some View {
        HStack(spacing: 4) {
            if Skins.current.leastScale < 1 {
                // Whole names only: the first folders go before the last one is cut.
                let all = pane.crumbs
                ViewThatFits(in: .horizontal) {
                    ForEach(0..<max(1, all.count), id: \.self) { n in parts(Array(all.dropFirst(n)), cut: n > 0).fixedSize() }
                    parts(Array(all.suffix(1)), cut: false).lineLimit(1).truncationMode(.middle)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) { parts(pane.crumbs, cut: false) }
            }
            if let b = pane.gitBranch { Text("on \(b)").font(.ui(size: 11, design: .monospaced)).lineLimit(1).help("The project's branch in Git") }
        }
        .font(.ui(size: 12)).foregroundStyle(Theme.ink2).frame(height: 20)
    }
    private func parts(_ list: [URL], cut: Bool) -> some View {
        HStack(spacing: 4) {
            if cut { Text("… ›").accessibilityHidden(true) }
            ForEach(list, id: \.self) { u in
                Button(u.path == "/" ? "This Mac" : Places.name(u)) { pane.go(u) }.buttonStyle(.plain)
                if u.path != pane.url.standardizedFileURL.path { Text("›").accessibilityHidden(true) }
            }
        }
    }
}

/// How much is here, what's chosen, what's under way, and the last thing that can be undone.
struct FilesFoot: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    var body: some View {
        let picked = pane.items.filter { pane.selection.contains($0.url) }
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 10) {
                if let busy = model.busy { Busy(busy) }
                else if let t = undo.toast {
                    Text(t.message).lineLimit(1)
                    if t.undo != nil { Button("Undo") { undo.undoLast() }.buttonStyle(.quiet) }
                }
                Spacer(minLength: 8)
                Text(picked.isEmpty ? "\(pane.items.count) thing\(pane.items.count == 1 ? "" : "s"), \(Fmt.gb(pane.items.reduce(0) { $0 + $1.size }, 1))"
                     : "\(picked.count) of \(pane.items.count) chosen, \(Fmt.gb(picked.reduce(0) { $0 + $1.size }, 1))").foregroundStyle(Theme.ink2).lineLimit(1)
            }
            .font(.ui(size: 12)).padding(.leading, Skins.current.metrics.pad).padding(.trailing, 20).frame(height: 40)
        }
    }
}

struct PaneView: View {
    @ObservedObject var pane: Pane
    let isActive: Bool
    let mode: String
    @EnvironmentObject var model: AppModel
    @State private var dropTargeted = false
    @AppStorage("groupBy") private var groupBy = GroupBy.none.rawValue

    var body: some View {
        VStack(spacing: 0) {
            if model.panes.count > 1 { HStack { Crumbs(pane: pane); Spacer(minLength: 0) }.padding(.horizontal, 14).padding(.bottom, 4) }
            if pane.waiting && pane.items.isEmpty && !pane.accessDenied {
                Note(kind: .info, title: "Opening \(Places.name(pane.url)).", text: "If this takes a while, macOS is probably asking whether Triage may open this folder. Look for its question, and choose Allow.") { EmptyView() }
                    .frame(maxWidth: 420).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if pane.accessDenied {
                Note(kind: .empty, icon: "lock.fill", title: "Triage isn't allowed to open \(Places.name(pane.url)).", text: "macOS asks once for each folder. Turn Triage on under Files and Folders, or Full Disk Access, then try again.") {
                    HStack(spacing: 8) {
                        Button("Open Privacy Settings") { Perm.files.openSettings() }
                        Button("Try Again") { pane.reload() }.buttonStyle(.main)
                    }
                }
                .frame(maxWidth: 420).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if mode == "grid" && !pane.accessDenied {
                HStack(spacing: 8) {
                    FilterPill("Kind", options: pane.kindOptions, selection: $pane.filterKinds)
                    FilterPill("Size", options: pane.sizeOptions, selection: $pane.filterSizes)
                    FilterPill("Modified", options: pane.dateOptions, selection: $pane.filterDates)
                    Spacer()
                }
                .padding(.horizontal, 14).padding(.bottom, 8)
            }
            if pane.isFiltered {
                FilterSummary(shown: pane.visible.count, total: pane.items.count,
                              bytes: pane.visible.reduce(0) { $0 + $1.size }, clear: pane.clearFilters)
                    .padding(.horizontal, 14).padding(.bottom, 6)
            }
            if model.panes.count > 1 { Rectangle().fill(isActive ? Theme.accent : Theme.stroke).frame(height: 1) }
            Group {
                if pane.accessDenied || (pane.waiting && pane.items.isEmpty) { EmptyView() }
                else if pane.visible.isEmpty {
                    Note(kind: .empty, icon: pane.isFiltered ? "line.3.horizontal.decrease" : "folder", title: pane.isFiltered ? "Nothing here matches." : "This folder is empty.",
                         text: pane.isFiltered ? "" : "If you expected something, macOS may not have given Triage access yet.") {
                        if pane.isFiltered { Button("Clear the Filter") { pane.clearFilters() } }
                    }
                    .frame(maxWidth: 360).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if mode == "grid" {
                    grid
                } else {
                    table
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(dropTargeted ? 1 : 0).padding(4)
            )
            .dropDestination(for: URL.self) { urls, _ in
                model.drop(urls, into: pane.url)
                return true
            } isTargeted: { dropTargeted = $0 }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func select(_ item: FileItem) {
        model.activePane = model.panes.firstIndex { $0.id == pane.id } ?? 0
        if NSEvent.modifierFlags.contains(.command) {
            if pane.selection.contains(item.url) { pane.selection.remove(item.url) } else { pane.selection.insert(item.url) }
        } else {
            pane.selection = [item.url]
        }
    }

    private func targets(_ item: FileItem) -> [URL] {
        pane.selection.contains(item.url) ? Array(pane.selection) : [item.url]
    }

    private var grid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(Grouper.group(pane.visible, by: GroupBy(rawValue: groupBy) ?? .none)) { group in
                    if !group.id.isEmpty {
                        HStack(spacing: 8) {
                            Icon(group.symbol).foregroundStyle(Theme.accent)
                            Text(group.id).font(.ui(size: 13, weight: .semibold))
                            Text("\(group.items.count)").font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                            if group.total > 0 {
                                Text("· \(Fmt.bytes(group.total))").font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                            }
                            Spacer()
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 136, maximum: 160), spacing: 14)], spacing: 14) {
                        ForEach(group.items) { item in
                            FileCard(item: item, selected: pane.selection.contains(item.url))
                                .onTapGesture(count: 2) { model.open(item.url, in: pane) }
                                .onTapGesture { select(item) }
                                .fileAccessibility(item, selected: pane.selection.contains(item.url),
                                                   open: { model.open(item.url, in: pane) }, select: { select(item) })
                                .rightClick { FileMenu(urls: targets(item), pane: pane, model: model) }
                                .draggable(item.url)
                        }
                    }
                }
            }
            .padding(18)
        }
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { pane.selection = [] })
    }

    private var table: some View {
        FileListView(pane: pane, model: model)
    }
}

/// List view built from the shared column headers: sort by clicking a title, filter from the funnel in each column.
struct FileListView: View {
    @ObservedObject var pane: Pane
    let model: AppModel
    @State private var anchor: URL?
    @State private var safetyFilter: Set<String> = []
    @ObservedObject private var safety = SafetyCache.shared

    private var rows: [FileItem] {
        guard !safetyFilter.isEmpty else { return pane.visible }
        return pane.visible.filter { f in
            guard let v = safety.verdicts[f.url] else { return true }
            return safetyFilter.contains(v.level.title)
        }
    }

    @Environment(\.narrow) private var narrow
    @AppStorage("inspector") private var showInspector = true
    private var wKind: CGFloat { Skins.current.metrics.fileKind }
    private var wSize: CGFloat { Skins.current.metrics.fileSize }
    private var wDate: CGFloat { Skins.current.metrics.fileDate }
    /// The preview says whether a file is safe to delete; without it, the list does.
    private var safe: Bool { !showInspector && !narrow && !(Skins.current.metrics.snugPanes && model.panes.count > 1) }
    /// No room for the kind, or a theme that leaves it out (a width of 0).
    private var tight: Bool { narrow || model.panes.count > 1 || wKind == 0 }
    /// Two folders in a small window: the name and the size stay, and the date is in the preview.
    private var dated: Bool { model.panes.count < 2 || Skins.current.metrics.snugDates && room >= Skins.current.metrics.pad + 222 + wDate + wSize }
    @Environment(\.paneRoom) private var room

    private var sortBinding: Binding<ColumnSort> {
        Binding(get: { ColumnSort(key: pane.sortKey, ascending: pane.sortAscending) },
                set: { pane.setSort($0.key, ascending: $0.ascending) })
    }

    var body: some View {
        let pad = Skins.current.metrics.pad
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Color.clear.frame(width: 20, height: 1)
                ColumnHeader("Name", sortKey: "name", sort: sortBinding, text: $pane.filterText)
                if dated {
                    ColumnHeader("Changed", width: wDate, sortKey: "modified", sort: sortBinding,
                                 options: pane.dateOptions, selection: $pane.filterDates, defaultAscending: false)
                }
                ColumnHeader("Size", width: wSize, sortKey: "size", sort: sortBinding,
                             options: pane.sizeOptions, selection: $pane.filterSizes, defaultAscending: false, right: true)
                if !tight {
                    ColumnHeader("Kind", width: wKind, sortKey: "kind", sort: sortBinding,
                                 options: pane.kindOptions, selection: $pane.filterKinds)
                }
                if safe {
                    ColumnHeader("Delete?", width: 74, sort: sortBinding,
                                 options: Safety.allCases.map { FilterOption(id: $0.title, label: $0.title, symbol: $0.symbol) },
                                 selection: $safetyFilter)
                }
            }
            .padding(.horizontal, 10).frame(height: 28).padding(.leading, pad - 10).padding(.trailing, 6)
            Hairline().padding(.leading, pad).padding(.trailing, 16)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, item in row(item, odd: i % 2 == 1) }
                }
                .padding(.vertical, 4).padding(.leading, pad - 10).padding(.trailing, 6)
            }
            .modifier(WholeRows(row: Skins.current.metrics.fileRow.d, above: 4))
            .background(Color.clear.contentShape(Rectangle()).onTapGesture { pane.selection = [] })
        }
    }

    private func row(_ item: FileItem, odd: Bool) -> some View {
        let selected = pane.selection.contains(item.url)
        return HStack(spacing: 12) {
            FileIcon(url: item.url, folder: item.isDir, size: 18).frame(width: 20)
            Text(item.name).font(.ui(size: 13, weight: selected ? .semibold : .regular)).lineLimit(1).truncationMode(.middle).nameLook(selected)
                .frame(minWidth: model.panes.count > 1 ? 90 : 120, maxWidth: .infinity, alignment: .leading)
            if dated {
                Text(Clock.short(item.modified)).foregroundStyle(Theme.on(selected, Theme.ink2)).lineLimit(1)
                    .frame(width: wDate, alignment: .leading).help(item.modified.formatted(date: .complete, time: .shortened))
            }
            Text(item.isDir ? "" : Fmt.gb(item.size, 1)).monospacedDigit().frame(width: wSize, alignment: .trailing)
            if !tight { Text(FileWords.kind(item.url.pathExtension, folder: item.isDir)).foregroundStyle(Theme.on(selected, Theme.ink2)).lineLimit(1).frame(width: wKind, alignment: .leading) }
            if safe { SafetyBadge(url: item.url).frame(width: 74, alignment: .leading) }
        }
        .font(.ui(size: 12))
        .padding(.horizontal, 10).frame(minHeight: Skins.current.metrics.fileRow.d)
        .rowLook(selected, odd: odd)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.open(item.url, in: pane) }
        .onTapGesture { select(item) }
        .fileAccessibility(item, selected: selected, open: { model.open(item.url, in: pane) }, select: { select(item) })
        .rightClick {
            FileMenu(urls: selected ? Array(pane.selection) : [item.url], pane: pane, model: model)
        }
        .draggable(item.url)
    }

    private func select(_ item: FileItem) {
        model.activePane = model.panes.firstIndex { $0.id == pane.id } ?? 0
        let flags = NSEvent.modifierFlags
        if flags.contains(.shift), let a = anchor,
           let i = pane.visible.firstIndex(where: { $0.url == a }),
           let j = pane.visible.firstIndex(where: { $0.url == item.url }) {
            pane.selection = Set(pane.visible[min(i, j)...max(i, j)].map(\.url))
        } else if flags.contains(.command) {
            if pane.selection.contains(item.url) { pane.selection.remove(item.url) } else { pane.selection.insert(item.url) }
            anchor = item.url
        } else {
            pane.selection = [item.url]
            anchor = item.url
        }
    }
}

struct FileMenu: View {
    let urls: [URL]
    let pane: Pane
    let model: AppModel

    var body: some View {
        Button("Open") { urls.forEach { model.open($0, in: pane) } }
        Button("Peek") { model.peek = urls.first }
        if urls.count == 1, let u = urls.first, ["pdf", "png", "jpg", "jpeg", "heic", "tiff"].contains(u.pathExtension.lowercased()) {
            Button("Edit in PDF Editor") {
                if u.pathExtension.lowercased() == "pdf" { PDFEditorModel.shared.open(u) } else { PDFEditorModel.shared.openImage(u) }
                model.route = .tool(.pdf)
            }
        }
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
        Button("Open in Terminal") {
            if let u = urls.first { FileOps.openTerminal(at: FS.isFolder(u) ? u : u.deletingLastPathComponent()) }
        }
        Button("Can I delete this?") {
            pane.selection = Set(urls)
            UserDefaults.standard.set(true, forKey: "inspector")
        }
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
        }
        if model.panes.count > 1 {
            Divider()
            Button("Copy to Other Folder") { model.transfer(urls, move: false) }
            Button("Move to Other Folder") { model.transfer(urls, move: true) }
        }
        Divider()
        Button("Batch Rename") { UserDefaults.standard.set(urls.map(\.path), forKey: "rename.pending"); model.route = .tool(.rename) }
        Button("Convert") { UserDefaults.standard.set(urls.map(\.path), forKey: "convert.pending"); model.route = .tool(.converter) }
        Divider()
        Button("Move to Trash") { model.trash(urls) }
    }
}

struct FileCard: View {
    /// When it last changed, short.
    static func when(_ d: Date) -> String { d > .distantPast ? Clock.short(d) : " " }
    let item: FileItem
    let selected: Bool
    @State private var count: Int?

    var body: some View {
        VStack(spacing: 7) {
            Group {
                if item.isDir { if Skins.current.asBefore { FolderGlyph().frame(width: 64, height: 56) } else { FileIcon(url: item.url, folder: true, size: 54) } } else { Thumb(url: item.url, size: 96) }
            }
            .frame(height: 82)
            Text(item.name)
                .font(.ui(size: 12, weight: .medium))
                .lineLimit(2).truncationMode(.middle)
                .multilineTextAlignment(.center).nameLook(selected)
            Text(item.isDir ? (count.map { "\($0) item\($0 == 1 ? "" : "s")" } ?? " ") : Fmt.gb(item.size, 1))
                .font(.ui(size: 11)).foregroundStyle(Theme.on(selected, Theme.ink2))
            Text(FileCard.when(item.modified))
                .font(.ui(size: 10)).monospacedDigit().foregroundStyle(Theme.on(selected, Theme.ink3)).lineLimit(1)
                .help("Modified \(item.modified.formatted(date: .complete, time: .shortened))")
        }
        .padding(10)
        .frame(width: 140, height: 174)
        .modifier(CardLook(selected: selected))
        .contentShape(Rectangle())
        .task(id: item.url) {
            guard item.isDir else { return }
            let path = item.url.path
            count = await Work.run {
                (try? FileManager.default.contentsOfDirectory(atPath: path).filter { !$0.hasPrefix(".") }.count) ?? 0
            }
        }
    }
}

/// Shows the preview for whatever is selected in the active pane.
struct InspectorSlot: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    var body: some View {
        Group {
            if pane.selection.count == 1, let u = pane.selection.first { FileInspector(url: u) { model.trash([u]) } }
            else {
                VStack(spacing: 8) {
                    Icon("sidebar.right", size: 24).foregroundStyle(Theme.ink3)
                    Text(pane.selection.isEmpty ? "Choose a file to see it here, and whether it's safe to delete." : "\(pane.selection.count) things chosen")
                        .font(.ui(size: 13)).foregroundStyle(Theme.ink2).multilineTextAlignment(.center)
                }
                .padding(24).frame(maxHeight: .infinity)
            }
        }
        .frame(width: 288)
    }
}


extension View {
    /// A file row or card for VoiceOver and Full Keyboard Access: one element with the file's name, kind, size and
    /// date, a button that opens it (the default action), and Select as a named action. Taps alone reached neither.
    func fileAccessibility(_ item: FileItem, selected: Bool, open: @escaping () -> Void, select: @escaping () -> Void) -> some View {
        self
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name)
            .accessibilityValue([item.isDir ? "Folder" : Fmt.bytes(item.size),
                                 item.modified.formatted(date: .abbreviated, time: .shortened)].joined(separator: ", "))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { open() }
            .accessibilityAction(named: "Select") { select() }
    }
}

/// A file in the grid: boxed in the looks that box things, a plain spot that lights up when chosen in the rest.
private struct CardLook: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        if Skins.current.native {
            content.glass(14, .cell).overlay(RoundedRectangle(cornerRadius: min(14, Skins.current.metrics.radius), style: .continuous).strokeBorder(selected ? Theme.accent : .clear, lineWidth: 1.5))
        } else { content.rowLook(selected) }
    }
}
