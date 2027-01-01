import SwiftUI
import QuickLook
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Places (the sidebar of the Mac's file manager)

/// Files: this iPhone or any connected computer.
struct FilesScreen: View {
    let path: String?
    @EnvironmentObject var link: MacLink
    @AppStorage("files.phone") private var phone = false
    var body: some View { PlacesScreen(path: path, phone: $phone).environmentObject(phone && path == nil ? MacLink.phone : link).id(phone) }
}

/// This iPhone's own files don't need a computer.
struct PhoneOnlyFiles: View {
    let done: () -> Void
    var body: some View {
        NavigationStack { PlacesScreen(path: nil, phone: .constant(true), only: done).environmentObject(MacLink.phone).environment(\.stackRoot, true) }
    }
}

private struct PlacesScreen: View {
    let path: String?
    @Binding var phone: Bool
    var only: (() -> Void)? = nil          // no computer: a Close button instead of the tab's own bar
    @ObservedObject private var share = PhoneShare.shared
    @Environment(\.scenePhase) private var scene
    @EnvironmentObject var link: MacLink
    @State private var places: [Place] = []
    @State private var query = ""
    @State private var filter = FileFilter()
    @State private var asked: String?
    private var whose: String { link.local ? "this \(UIDevice.current.model)" : Computers.display(link.macName) }

    var body: some View {
        Group {
            if let path { FolderScreen(path: path) } else { placesList }
        }
    }

    private var placesList: some View {
        Page("Files", sentence: "Files on \(whose)", help: link.local ? "Browse this \(UIDevice.current.model)'s photos and the folders you've picked. Ask in plain words (“largest videos”). Tap to open; touch and hold for Share, Send to a computer, Move, Rename, Info, and more." : "Browse your \(W.mac)'s folders. Ask in plain words (“big files in Downloads”). Tap a file to open it; touch and hold for Share, Open on \(W.mac), Move, Rename, Info, and more.") {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    if only == nil { WhoseFiles(phone: $phone) }
                    SearchBox("Search \(whose)", text: $query, filter: $filter, phone: link.local) { search() }
                }
                .clearRow()
            }
            Section {
                ForEach(places) { p in
                    NavigationLink(value: FileEntry(name: p.name, path: p.path, dir: true)) { GoRow(icon: FileIcons.place(p), title: p.name) }.buttonStyle(.rowPress)
                        .removable(link.local ? share.picked(p.path) : nil)
                }
                if places.isEmpty { Waiting("Looking for folders…") }
            } header: { Text("Places on \(whose)") }
            if link.local { PhoneSections() }
        }
        .environment(\.sheetClose, only.map { SheetClose(title: "Close", go: $0) })
        .navigationDestination(for: FileEntry.self) { e in FolderScreen(path: e.path).environmentObject(link) }
        // Results get the full folder screen: tap opens the file, long-press for every action.
        .navigationDestination(isPresented: Binding(get: { asked != nil }, set: { if !$0 { asked = nil; filter = FileFilter() } })) {
            if let q = asked { FolderScreen(path: link.info?.home ?? "~", global: true, initialQuery: q, initialFilter: filter).environmentObject(link) }
        }
        .onChange(of: filter) { _, f in if f.on, asked == nil { search() } }
        .task(id: "\(link.macName)\(link.session)\(share.photosAllowed)\(share.folders.count)\(scene == .active)") {
            if link.local { share.recheck() }
            if let d = try? await link.call("favorites"), let p: [Place] = decode(d["places"] ?? []) { places = p }
        }
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty || filter.on else { return }
        asked = q
    }
}

/// What a file or a place looks like in the look's own icons.
enum FileIcons {
    static func place(_ p: Place) -> String {
        switch p.name.lowercased() {
        case "home": return "home"
        case "desktop": return "displayoff"
        case "documents": return "document"
        case "downloads": return "download"
        case "pictures", "photos": return "picture"
        case "music": return "music"
        case "movies", "videos": return "video"
        case "trash", "recycle bin": return "trash"
        default: return IconNames.find(p.symbol).kit == nil ? "folder" : p.symbol
        }
    }
    static func file(_ e: FileEntry) -> String {
        if e.isDir { return "folder" }
        let ext = (e.name as NSString).pathExtension.lowercased(), t = e.type ?? ""
        if ["zip", "gz", "tar", "7z", "rar"].contains(ext) { return "archive" }
        if ["dmg", "pkg", "app", "exe", "msi", "xip", "iso", "deb", "appimage"].contains(ext) || t.contains("application") { return "installer" }
        if ["xlsx", "xls", "csv", "tsv", "numbers"].contains(ext) { return "sheet" }
        if ext == "pdf" || t.contains("pdf") { return "pdf" }
        if ["png", "jpg", "jpeg", "heic", "gif", "webp", "tiff", "svg", "psd"].contains(ext) || t.contains("image") { return "picture" }
        if ["mov", "mp4", "m4v", "mkv", "avi"].contains(ext) || t.contains("movie") || t.contains("video") { return "video" }
        if ["mp3", "m4a", "wav", "flac", "aac"].contains(ext) || t.contains("audio") { return "music" }
        return "document"
    }
}

// MARK: - One folder

struct FolderScreen: View {
    let path: String
    /// Search the whole Mac instead of this folder (the Files tab's "Ask your Mac").
    var global = false
    var initialQuery: String? = nil
    var initialFilter = FileFilter()
    @EnvironmentObject var link: MacLink
    @Environment(\.horizontalSizeClass) private var hsc
    @AppStorage("files.grid") private var grid = false
    @AppStorage("files.sort") private var sort = "name"
    @AppStorage("files.hidden") private var hidden = false

    @State private var entries: [FileEntry] = []
    @State private var loading = true
    @State private var query = ""
    @State private var filter = FileFilter()
    /// What the results on screen answer.
    @State private var asked = ""
    @State private var results: [FileEntry]?
    @State private var selection = Set<String>()
    @State private var selecting = false
    @State private var inspected: FileEntry?
    @State private var preview: URL?
    @State private var shareItems: [URL] = []
    @State private var sharing = false
    @State private var busy: String?
    @State private var progress = 0.0
    @State private var renaming: FileEntry?
    @State private var newName = ""
    @State private var makingFolder = false
    @State private var pickOp: String?
    @State private var pickItems: [FileEntry] = []
    @State private var confirmTrash: [FileEntry]?
    @State private var importing = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showPhotos = false
    @State private var error: String?
    @State private var toast: String?
    @State private var editing: PDFSource?
    @State private var converting: FileEntry?
    @State private var showFolder: FileEntry?

    private var shown: [FileEntry] {
        let base = results ?? entries
        // asked for the largest or the newest: that's the order, whatever folders are sorted by
        if results != nil, asked.range(of: #"\b(largest|biggest|newest|latest)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { return base }
        switch sort {
        case "date": return base.sorted { ($0.modified ?? 0) > ($1.modified ?? 0) }
        case "size": return base.sorted { ($0.size ?? -1) > ($1.size ?? -1) }
        case "kind":
            return base.sorted {
                let a = $0.isDir ? "" : ($0.name as NSString).pathExtension.lowercased(), b = $1.isDir ? "" : ($1.name as NSString).pathExtension.lowercased()
                return a == b ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : a < b
            }
        default: return base.sorted { $0.isDir != $1.isDir ? $0.isDir : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }
    private var picked: [FileEntry] { shown.filter { selection.contains($0.id) } }
    private var title: String { results != nil ? "Results" : FilePath.name(path) }
    private var whose: String { link.local ? "this \(UIDevice.current.model)" : Computers.display(link.macName) }

    var body: some View {
        Page(title, sentence: global || results != nil ? "Results on \(whose)" : "\(title) on \(whose)", note: headline, help: "Tap to open. Touch and hold, or tap the dots, for everything else you can do. Swipe a row for the quick ones.", plain: true) { content } items: { tools } foot: {
            if selecting { picking }
        }
            .task(id: "\(path)|\(hidden)") {
                if let q = initialQuery, results == nil { query = q; filter = initialFilter; await search() } else if !global { await load() }
            }
            .onChange(of: query) { _, q in if q.isEmpty, results != nil { Task { await search() } } }
            .onChange(of: filter) { _, f in if wanted != asked { Task { await search() } } }
            .navigationDestination(item: $converting) { f in ConverterScreen(files: [f]).environmentObject(link) }
            .navigationDestination(item: $showFolder) { f in FolderScreen(path: f.path).environmentObject(link) }
            .skinCover(item: $editing) { src in NavigationStack { PDFEditView(source: src) }.environmentObject(link) }
            .refreshable { if results != nil { await search() } else { await load() } }
            .quickLookPreview($preview)
            .sheet(isPresented: $sharing) { ShareSheet(items: shareItems).presentationDetents([.medium, .large]) }
            .skinSheet(item: $inspected) { e in
                SheetStack("Done") { FileInfo(entry: e, actions: actions(for: e)) }.environmentObject(link).presentationDetents([.medium, .large])
            }
            .skinSheet(isPresented: Binding(get: { pickOp != nil }, set: { if !$0 { pickOp = nil } })) {
                FolderPicker(start: path, verb: pickOp == "move" ? "Move Here" : "Copy Here") { dir in
                    if let op = pickOp { run(op, pickItems, to: dir) }
                }
                .environmentObject(link)
            }
            .ask("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName).textInputAutocapitalization(.never).askField()
                Button("Rename") { if let e = renaming { rename(e, to: newName) } }
            }
            .ask("New Folder", isPresented: $makingFolder) {
                TextField("Name", text: $newName).askField()
                Button("Create") { mkdir(newName) }
            }
            .ask(trashTitle, isPresented: Binding(get: { confirmTrash != nil }, set: { if !$0 { confirmTrash = nil } })) {
                Button(inTrash ? "Delete" : inPhotos ? "Delete" : "Move to \(link.trashWord)", role: .destructive) { if let t = confirmTrash { trash(t) } }
            } message: { Text(trashNote) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in
                if case .success(let urls) = r { uploadFiles(urls) }
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItems, matching: .any(of: [.images, .videos]))
            .onChange(of: photoItems) { _, items in if !items.isEmpty { uploadPhotos(items) } }
            .trouble($error)
            .overlay { hud }
            .overlay(alignment: .bottom) { Toast(text: toast) }
            .animation(.snappy, value: busy)
    }

    // MARK: Content

    /// How many, and how big: what a folder has to say for itself.
    private var headline: String? {
        if loading && entries.isEmpty && results == nil { return global ? "Looking…" : "Opening…" }
        if let r = results { return r.isEmpty ? "Nothing matched." : r.count == 1 ? "1 match." : "\(r.count) matches." }
        if global { return "Say what you want, or pick a filter." }
        guard !entries.isEmpty else { return "This folder is empty." }
        let size = entries.compactMap { $0.isDir ? nil : $0.size }.reduce(0, +)
        return (entries.count == 1 ? "1 thing" : "\(entries.count) things") + (size > 0 ? ", \(Fmt.bytes(size))." : ".")
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            SearchBox("Search \(global ? whose : FilePath.name(path))", text: $query, filter: $filter, phone: link.local) { Task { await search() } }
            FilterWords(filter: $filter, phone: link.local)
        }
        .padding(.horizontal, Skins.tokens.pad)
        if grid {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: hsc == .regular ? 120 : 100), spacing: 12, alignment: .top)], spacing: 16) {
                ForEach(shown) { e in cell(e) }
            }
            .padding(.horizontal, Skins.tokens.pad)
        } else if !shown.isEmpty {
            LongList(shown) { e in row(e) }
        }
    }

    private func look(_ e: FileEntry) -> FileLook {
        let when = Fmt.shortStamp(e.modified), place = where_(e)
        return FileLook(name: e.shown, detail: [when.isEmpty ? nil : place == nil ? "Changed \(when)" : when, place].compactMap { $0 }.joined(separator: " · "), size: e.isDir ? "" : e.size.map(Fmt.bytes) ?? "", when: when,
                        folder: e.isDir, icon: FileIcons.file(e), thumb: ThumbView.wants(e) ? AnyView(ThumbView(entry: e, size: grid ? 200 : 80)) : nil, picked: selection.contains(e.id), picking: selecting)
    }

    private func row(_ e: FileEntry) -> some View {
        HStack(spacing: 0) {
            Group {
                if e.isDir && !selecting { NavigationLink(value: e) { Worn { $0.fileRow(look(e)) } } }
                else { Button { tap(e) } label: { Worn { $0.fileRow(look(e)) } } }
            }
            .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityAddTraits(selection.contains(e.id) ? .isSelected : [])
            if !selecting {
                Menu { menu(e) } label: { Icon("more", label: "More for \(e.shown)").type(.body).foregroundStyle(Color.quiet).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .padding(.vertical, -8).padding(.trailing, -10)
            }
        }
        .contextMenu { menu(e) }
        .swipes(selecting ? [] : trailing(e), leading: selecting || e.isDir ? [] : [SwipeAct(title: link.local ? "Share" : "To Phone", icon: "send") { save([e]) }])
    }
    private func trailing(_ e: FileEntry) -> [SwipeAct] {
        var a = [SwipeAct(title: "Info", icon: "info") { inspected = e }]
        if inTrash { a.append(SwipeAct(title: "Put Back", icon: "undo") { putBack([e]) }) }
        else if link.canEdit && e.trashable == true { a.append(SwipeAct(title: link.trashWord == "Trash" ? "Trash" : "Bin", icon: "trash", destructive: true) { confirmTrash = [e] }) }
        return a
    }

    private func cell(_ e: FileEntry) -> some View {
        Group {
            if e.isDir && !selecting { NavigationLink(value: e) { Worn { $0.fileCell(look(e)) } } }
            else { Button { tap(e) } label: { Worn { $0.fileCell(look(e)) } } }
        }
        .buttonStyle(PlainPress()).accessibilityElement(children: .combine).accessibilityAddTraits(selection.contains(e.id) ? .isSelected : [])
        .contextMenu { menu(e) }
    }

    /// In search results, say where each thing lives.
    private func where_(_ e: FileEntry) -> String? {
        results == nil ? nil : FilePath.up(e.path).tildePath(home: link.info?.home)
    }

    private func tap(_ e: FileEntry) {
        if selecting {
            if selection.contains(e.id) { selection.remove(e.id) } else { selection.insert(e.id) }
        } else if !e.isDir {
            open(e)
        }
    }

    // MARK: Actions

    private func actions(for e: FileEntry) -> [FileAction] {
        var a: [FileAction] = []
        if !e.isDir {
            a.append(FileAction(title: "Open", symbol: "eye") { open(e) })
            a.append(FileAction(title: link.local ? "Share" : "Share or Save to iPhone", symbol: "square.and.arrow.up") { save([e]) })
            if !link.local, (e.name as NSString).pathExtension.lowercased() == "pdf" {
                a.append(FileAction(title: "Sign or Edit PDF", symbol: "signature") { editPDF(e) })
            }
            if !link.local, link.canEdit { a.append(FileAction(title: "Convert…", symbol: "arrow.triangle.2.circlepath") { converting = e }) }
        }
        if results != nil {
            a.append(FileAction(title: "Show Enclosing Folder", symbol: "folder") {
                showFolder = FileEntry(name: FilePath.name(FilePath.up(e.path)), path: FilePath.up(e.path), dir: true)
            })
        }
        a.append(FileAction(title: "Copy Path", symbol: "link") { UIPasteboard.general.string = e.path; say("Path copied") })
        if inTrash {
            return a.filter { $0.title == "Open" } + [FileAction(title: "Put Back", symbol: "arrow.uturn.backward") { putBack([e]) }, FileAction(title: "Delete for Good", symbol: "trash", destructive: true) { confirmTrash = [e] }]
        }
        if link.local, !e.isDir {
            for l in Links.shared.live where l.phase == .ready && l.canEdit { a.append(FileAction(title: "Send to \(Computers.display(l.macName))", symbol: l.isPC ? "pc" : "laptopcomputer") { sendTo(l, [e]) }) }
        }
        if link.canEdit {
            if !link.local { a.append(FileAction(title: "Open on \(W.mac)", symbol: W.symbol) { simple("open", e, done: "Opened on \(whose)") })
            a.append(FileAction(title: "Show in \(W.finder) on \(W.mac)", symbol: "magnifyingglass") { simple("reveal", e, done: "Shown in \(W.finder)") }) }
            let photo = link.local && PhoneDrive.inPhotos(e.path)
            if e.trashable == true, !photo {
                a.append(FileAction(title: "Rename", symbol: "pencil") { newName = e.name; renaming = e })
                a.append(FileAction(title: "Move to…", symbol: "folder") { pickItems = [e]; pickOp = "move" })
            }
            a.append(FileAction(title: "Copy to…", symbol: "doc.on.doc") { pickItems = [e]; pickOp = "copy" })
            if !photo { a.append(FileAction(title: "Duplicate", symbol: "plus.square.on.square") { run("copy", [e], to: FilePath.up(e.path)) }) }
            if e.trashable == true { a.append(FileAction(title: "Move to \(link.trashWord)", symbol: "trash", destructive: true) { confirmTrash = [e] }) }
        }
        return a
    }

    @ViewBuilder private func menu(_ e: FileEntry) -> some View {
        ForEach(actions(for: e)) { a in
            Button(role: a.destructive ? .destructive : nil, action: a.run) { Label(a.title, systemImage: a.symbol) }
        }
        Button { inspected = e } label: { Label("Get Info", systemImage: "info.circle") }
    }

    /// The folder one level up, on a Mac ("/Users/alen" → "/Users") or a PC ("C:\\Users\\alen" → "C:\\Users"); nil at the top.
    static func parent(of path: String) -> String? {
        let win = path.contains("\\") || path.dropFirst().hasPrefix(":")
        let sep: Character = win ? "\\" : "/"
        var p = path; while p.count > 1 && p.last == sep && !(win && p.count == 3) { p.removeLast() }
        guard let i = p.lastIndex(of: sep) else { return nil }
        if win {
            let up = String(p[..<i])
            if up.count == 2, up.hasSuffix(":") { return p.count > 3 ? up + "\\" : nil }   // "C:\\Users" → "C:\\"; "C:\\" is the top
            return up.isEmpty ? nil : up
        }
        if p == "/" { return nil }
        return i == p.startIndex ? "/" : String(p[..<i])
    }

    @ViewBuilder private var tools: some View {
        // Up one folder: Back goes to the last screen you saw, which after a search or a jump isn't the folder above
        if !global, !selecting, let up = Self.parent(of: path) {
            BarIcon("up", "Up one folder") { showFolder = FileEntry(name: up.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? up, path: up, dir: true) }
        }
        if selecting {
            Button("Done") { selecting = false; selection = [] }.buttonStyle(.word).padding(.trailing, 12)
        } else {
            Menu {
                if link.local, !inTrash, !inPhotos, path != "/" { Button { newName = "New Folder"; makingFolder = true } label: { Label("New Folder", systemImage: "folder.badge.plus") } }
                if link.canEdit, !link.local {
                    Section("Send to \(whose)") {
                        Button { importing = true } label: { Label("Files from This Phone", systemImage: "doc.badge.arrow.up") }
                        Button { showPhotos = true } label: { Label("Photos and Videos", systemImage: "photo.badge.arrow.down") }
                        Button { newName = "New Folder"; makingFolder = true } label: { Label("New Folder", systemImage: "folder.badge.plus") }
                    }
                }
                Section {
                    Button { selecting = true } label: { Label("Select", systemImage: "checkmark.circle") }
                    Picker(selection: $grid) {
                        Label("Icons", systemImage: "square.grid.2x2").tag(true)
                        Label("List", systemImage: "list.bullet").tag(false)
                    } label: { Text("View") }
                    // a picker that's a menu, inside a menu, draws blank rows: the menu is ours, and the picker only its rows
                    Menu {
                        Picker("Sort By", selection: $sort) { Text("Name").tag("name"); Text("Date Modified").tag("date"); Text("Size").tag("size"); Text("Kind").tag("kind") }.pickerStyle(.inline).labelsHidden()
                    } label: { Label("Sort By", systemImage: "arrow.up.arrow.down") }
                    Toggle(isOn: $hidden) { Label("Show Hidden Files", systemImage: "eye.slash") }.toggleStyle(.automatic)
                }
                if link.canEdit, !link.local {
                    Button { simple("reveal", FileEntry(name: title, path: path, dir: true), done: "Shown in \(W.finder)") } label: { Label("Show in \(W.finder) on \(W.mac)", systemImage: W.symbol) }
                }
            } label: { Icon("more", label: "More").type(.title3.weight(.regular)).frame(width: 44, height: 44).contentShape(Rectangle()) }
        }
    }

    /// While selecting: what can be done with what's picked.
    private var picking: some View {
        let files = picked.filter { !$0.isDir }, movable = picked.filter { $0.trashable == true }
        return VStack(spacing: 8) {
            Text(selection.isEmpty ? "Tap the ones you want" : "\(selection.count) picked, \(Fmt.bytes(picked.compactMap(\.size).reduce(0, +)))").type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet)
            HStack(spacing: 6) {
                Button(link.local ? "Share" : "To Phone") { save(files) }.disabled(files.isEmpty)
                Button("Move") { pickItems = movable; pickOp = "move" }.disabled(!link.canEdit || movable.isEmpty)
                Button("Copy") { pickItems = picked; pickOp = "copy" }.disabled(!link.canEdit || picked.isEmpty)
                Button("Trash", role: .destructive) { confirmTrash = movable }.disabled(!link.canEdit || movable.isEmpty)
            }
            .buttonStyle(.small)
        }
    }

    private var inTrash: Bool { link.local && PhoneDrive.inTrash(path) }
    private var inPhotos: Bool { link.local && PhoneDrive.inPhotos((confirmTrash ?? []).first?.path ?? path) }
    private var trashNote: String {
        inTrash ? "This can't be undone." : inPhotos ? "iOS asks you too, and Photos keeps them in Recently Deleted for 30 days."
            : link.local ? "They stay in Triage's Trash for \(PhoneDrive.keepDays) days, so you can still put them back." : "They go to the \(link.trashWord) on \(whose), so you can still put them back."
    }

    private var trashTitle: String {
        let t = confirmTrash ?? []
        let size = Fmt.bytes(t.compactMap(\.size).reduce(0, +))
        if inTrash || inPhotos { return "Delete \(t.count == 1 ? t[0].name : "\(t.count) items") (\(size))\(inTrash ? " for good" : "")?" }
        return t.count == 1 ? "Move \(t[0].name) (\(size)) to the \(link.trashWord)?" : "Move \(t.count) items (\(size)) to the \(link.trashWord)?"
    }

    @ViewBuilder private var hud: some View {
        if let busy {
            VStack(alignment: .leading, spacing: 8) {
                Text(busy).type(.headline)
                ProgressView(value: progress)
                Text("\(Int(progress * 100))%").type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet)
            }
            .padding(20).frame(width: 280).modifier(Carded()).shadow(color: Skins.tokens.shadow, radius: 20, y: 8)
        }
    }

    private func say(_ s: String) {
        toast = s
        Task { try? await Task.sleep(for: .seconds(2.5)); if toast == s { toast = nil } }
    }

    // MARK: Talking to the Mac

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let d = try await link.call("list", ["path": path, "hidden": hidden])
            entries = decode(d["entries"] ?? []) ?? []
        } catch { self.error = error.localizedDescription }
    }

    private var wanted: String { filter.asked(query) }
    private func search() async {
        let q = wanted; asked = q
        guard !q.isEmpty else { results = nil; if !global, entries.isEmpty { await load() }; return }
        loading = true
        defer { loading = false }
        var a: [String: Any] = ["q": q, "limit": 200]
        if !global { a["scope"] = path }
        do { let d = try await link.call("search", a); if asked == q { results = decode(d["hits"] ?? []) ?? [] } } catch { if asked == q { self.error = error.localizedDescription } }
    }

    private func fetch(_ items: [FileEntry]) async -> [URL] {
        guard link.local || Pro.allow("Remote files") else { return [] }
        var out: [URL] = []
        for (i, e) in items.enumerated() {
            if !link.local || PhoneDrive.inPhotos(e.path) { busy = items.count == 1 ? "Getting \(e.name)…" : "Getting \(i + 1) of \(items.count): \(e.name)" }
            progress = 0
            do { out.append(try await link.download(e.path) { progress = $0 }) } catch { self.error = error.localizedDescription; break }
        }
        busy = nil
        return out
    }

    private func open(_ e: FileEntry) {
        Task { if let u = await fetch([e]).first { preview = u } }
    }

    private func editPDF(_ e: FileEntry) {
        Task { if let u = await fetch([e]).first { editing = PDFSource(local: u, macPath: e.path) } }
    }

    /// After a change: redo the search if we're showing results, else reload the folder.
    private func refresh() async { if results != nil { await search() } else { await load() } }

    /// Mac → iPhone: download, then the share sheet's Save to Files / Photos / AirDrop / any app.
    private func save(_ items: [FileEntry]) {
        Task {
            let urls = await fetch(items)
            guard !urls.isEmpty else { return }
            shareItems = urls
            sharing = true
            selecting = false; selection = []
        }
    }

    private func simple(_ op: String, _ e: FileEntry, done: String) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            do { _ = try await link.call(op, ["path": e.path]); say(done) } catch { self.error = error.localizedDescription }
        }
    }

    private func rename(_ e: FileEntry, to n: String) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            guard link.canRenameFiles else {
                self.error = "Update Triage on your \(link.isPC ? "PC" : "Mac") to rename files from the iPhone."
                return
            }
            do {
                _ = try await link.call("rename", ["path": e.path, "name": n])
                UISelectionFeedbackGenerator().selectionChanged()
                await refresh()
            } catch { self.error = error.localizedDescription }
        }
    }

    private func mkdir(_ n: String) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            do { _ = try await link.call("mkdir", ["dir": path, "name": n]); await load() } catch { self.error = error.localizedDescription }
        }
    }

    private func run(_ op: String, _ items: [FileEntry], to dir: String) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            do {
                let d = try await link.call(op, ["paths": items.map(\.path), "dir": dir])
                let ok = (d["done"] as? [String])?.count ?? 0
                say("\(op == "move" ? "Moved" : "Copied") \(ok) item\(ok == 1 ? "" : "s") to \(FilePath.name(dir))")
                selecting = false; selection = []
                await refresh()
            } catch { self.error = error.localizedDescription }
        }
    }

    private func trash(_ items: [FileEntry]) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            do {
                let d = try await link.call("trash", ["paths": items.map(\.path)])
                let done = (d["trashed"] as? [String]) ?? []
                let freed = items.filter { done.contains($0.path) }.compactMap(\.size).reduce(0, +)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                say(inTrash || items.allSatisfy { link.local && PhoneDrive.inPhotos($0.path) } ? "Deleted" : "\(Fmt.bytes(freed)) moved to the \(link.trashWord)")
                entries.removeAll { done.contains($0.path) }
                results?.removeAll { done.contains($0.path) }
                selecting = false; selection = []; inspected = nil
            } catch { self.error = error.localizedDescription }
        }
    }

    private func putBack(_ items: [FileEntry]) {
        Task {
            do {
                let n = (try await link.call("untrash", ["paths": items.map(\.path)])["done"] as? [Any])?.count ?? 0
                say("Put back \(n) item\(n == 1 ? "" : "s")"); selecting = false; selection = []; inspected = nil; await load()
            } catch { self.error = error.localizedDescription }
        }
    }

    /// This iPhone → a computer's Downloads.
    private func sendTo(_ l: MacLink, _ items: [FileEntry]) {
        guard Pro.allow("Remote files") else { return }
        Task {
            var sent = 0
            do {
                let places: [Place] = decode(try await l.call("favorites")["places"] ?? []) ?? []
                let dir = places.first { $0.name == "Downloads" }?.path ?? "~/Downloads"
                for e in items {
                    busy = "Sending \(e.name)…"; progress = 0
                    let u = try await link.download(e.path) { _ in }
                    _ = try await l.upload(file: u, name: e.name, to: dir) { progress = $0 }
                    sent += 1
                }
            } catch { self.error = error.localizedDescription }
            busy = nil; selecting = false; selection = []
            if sent > 0 { say("Sent \(sent) file\(sent == 1 ? "" : "s") to Downloads on \(Computers.display(l.macName))") }
        }
    }

    /// iPhone → Mac: anything from the Files app (iCloud Drive, On My iPhone, other apps' folders).
    private func uploadFiles(_ urls: [URL]) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            var sent = 0
            var skipped: [String] = []
            for u in urls {
                let scoped = u.startAccessingSecurityScopedResource()
                defer { if scoped { u.stopAccessingSecurityScopedResource() } }
                busy = "Sending \(u.lastPathComponent)…"; progress = 0
                // read from disk a piece at a time (a big video no longer gets the app closed for memory)
                do { _ = try await link.upload(file: u, name: u.lastPathComponent, to: path) { progress = $0 }; sent += 1 }
                catch { skipped.append(u.lastPathComponent); self.error = error.localizedDescription }
            }
            busy = nil
            if sent > 0 { say("Sent \(sent) file\(sent == 1 ? "" : "s") to \(whose)"); await load() }
            // nothing is skipped quietly any more: name what didn't go
            if !skipped.isEmpty { self.error = "Didn't send: " + ListFormatter.localizedString(byJoining: skipped) + (self.error.map { " (\($0))" } ?? "") }
        }
    }

    private func uploadPhotos(_ items: [PhotosPickerItem]) {
        guard link.local || Pro.allow("Remote files") else { return }
        Task {
            var sent = 0
            for (i, item) in items.enumerated() {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                let stamp = Date().formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)", timeZone: .current, calendar: .current))
                let name = "iPhone \(stamp) \(i + 1).\(ext)"
                busy = "Sending \(i + 1) of \(items.count)…"; progress = 0
                do { _ = try await link.upload(data, name: name, to: path) { progress = $0 }; sent += 1 } catch { self.error = error.localizedDescription }
            }
            busy = nil
            photoItems = []
            if sent > 0 { say("Sent \(sent) to \(whose)"); await load() }
        }
    }
}

// MARK: - Pieces

struct FileAction: Identifiable {
    var id: String { title }
    let title: String
    let symbol: String
    var destructive = false
    let run: () -> Void
}

/// Real thumbnails from the Mac's Quick Look for pictures, PDFs and videos; icons for the rest.
struct ThumbView: View {
    let entry: FileEntry
    var size = 120
    @EnvironmentObject var link: MacLink
    @State private var image: UIImage?

    static func wants(_ entry: FileEntry) -> Bool {
        guard !entry.isDir else { return false }
        let ext = (entry.name as NSString).pathExtension.lowercased()
        return ["png", "jpg", "jpeg", "heic", "gif", "webp", "tiff", "pdf", "mov", "mp4", "m4v", "key", "pages", "numbers", "psd", "svg"].contains(ext)
    }

    var body: some View {
        Group {
            if let image {
                // a tall or wide picture fills its square and stops there: a fill by itself spills over the rows around it
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: min(6, Skins.tokens.radius), style: .continuous)).modifier(Kept())
            } else {
                GeometryReader { g in Icon(FileIcons.file(entry)).font(.system(size: g.size.width * 0.66)).foregroundStyle(entry.isDir ? Color.folder : Skins.tokens.file ?? Color.quiet).frame(width: g.size.width, height: g.size.height) }
            }
        }
        .task(id: entry.path) {
            guard Self.wants(entry) else { return }
            let key = "\(link.local ? "phone" : "")\(entry.path)|\(size)" as NSString
            if let hit = ThumbCache.shared.object(forKey: key) { image = hit; return }
            guard let d = try? await link.call("thumb", ["path": entry.path, "size": size]),
                  let b = (d["jpg"] as? String).flatMap({ Data(base64Encoded: $0) }), let img = UIImage(data: b) else { return }
            ThumbCache.shared.setObject(img, forKey: key)
            image = img
        }
    }
}

enum ThumbCache {
    static let shared: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 400; return c }()
}

private struct FileInfo: View {
    let entry: FileEntry
    let actions: [FileAction]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Page("Info", pulse: false) {
            Section {
                VStack(spacing: 12) {
                    ThumbView(entry: entry, size: 400).frame(width: 140, height: 140)
                    Text(entry.shown).type(.headline).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8).clearRow()
            }
            Section {
                if let s = entry.size { LabeledContent("Size", value: Fmt.bytes(s)) }
                if let m = entry.modified { LabeledContent("Modified", value: Date(timeIntervalSince1970: m).formatted(date: .abbreviated, time: .shortened)) }
                if let u = entry.used { LabeledContent("Last opened", value: Date(timeIntervalSince1970: u).formatted(date: .abbreviated, time: .shortened)) }
                if let t = entry.type { LabeledContent("Kind", value: UTType(t)?.localizedDescription ?? t) }
                LabeledContent("Where", value: FilePath.up(entry.path))
            }
            Section {
                ForEach(actions) { a in
                    Button(role: a.destructive ? .destructive : nil) { dismiss(); a.run() } label: { GoRow(icon: a.symbol, title: a.title, arrow: false) }.buttonStyle(.rowPress)
                }
            } footer: {
                if entry.trashable != true { Text("Triage protects system, Library, and hidden files from remote changes.").head() }
            }
        }
    }
}

/// Browse to a folder on the Mac to move or copy into.
struct FolderPicker: View {
    let start: String
    let verb: String
    let choose: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetStack("Cancel") { PickerFolder(path: start, verb: verb) { dir in choose(dir); dismiss() } }
    }
}

private struct PickerFolder: View {
    let path: String
    let verb: String
    let choose: (String) -> Void
    @EnvironmentObject var link: MacLink
    @State private var dirs: [FileEntry] = []

    var body: some View {
        Page(FilePath.name(path), sentence: "\(FilePath.name(path)) on \(link.local ? "this \(UIDevice.current.model)" : Computers.display(link.macName))", pulse: false) {
            Section {
                if let up = FolderScreen.parent(of: path) {
                    NavigationLink { PickerFolder(path: up, verb: verb, choose: choose).environmentObject(link) } label: { GoRow(icon: "up", title: "Up to \(FilePath.name(up))") }.buttonStyle(.rowPress)
                }
                ForEach(dirs) { d in
                    NavigationLink { PickerFolder(path: d.path, verb: verb, choose: choose).environmentObject(link) } label: { GoRow(icon: "folder", title: d.name) }.buttonStyle(.rowPress)
                }
            }
        } foot: { Button(verb) { choose(path) }.buttonStyle(MainButton()) }
        .task {
            if let d = try? await link.call("list", ["path": path]), let all: [FileEntry] = decode(d["entries"] ?? []) { dirs = all.filter(\.isDir) }
        }
    }
}

/// A file's name and folder, on a Mac, this phone, or a PC (NSString knows only the first two).
enum FilePath {
    static func onPC(_ p: String) -> Bool { p.hasPrefix("\\\\") || p.range(of: #"^[A-Za-z]:([\\/]|$)"#, options: .regularExpression) != nil }
    /// "C:\\Users\\alex\\Downloads" → "Downloads"; a drive is its own name.
    static func name(_ p: String) -> String { onPC(p) ? p.split { $0 == "\\" || $0 == "/" }.last.map(String.init) ?? p : (p as NSString).lastPathComponent }
    /// The folder it's in; the top is in itself.
    static func up(_ p: String) -> String { onPC(p) ? FolderScreen.parent(of: p.replacingOccurrences(of: "/", with: "\\")) ?? p : (p as NSString).deletingLastPathComponent }
}

/// What the button in a Files search box narrows things down to. It's turned into the plain words every version of Triage on a computer already understands.
struct FileFilter: Equatable {
    var kind = "", when = "", size = "", order = ""
    static let kinds = [("photo", "Photos"), ("video", "Videos"), ("screenshot", "Screenshots"), ("pdf", "PDFs"), ("doc", "Documents"), ("audio", "Music and audio"), ("zip", "Archives"), ("installer", "Installers")]
    static let sizes = [("over 10 mb", "Over 10 MB"), ("over 100 mb", "Over 100 MB"), ("over 1 gb", "Over 1 GB")]
    static let orders = [("largest", "Largest first"), ("newest", "Newest first")]
    static func whens(phone: Bool) -> [(String, String)] { [("today", "Today"), ("this week", "This week"), ("this month", "This month"), ("this year", "This year"), phone ? ("older than 1 year", "Over a year old") : ("last year", "Last year")] }
    static func kinds(phone: Bool) -> [(String, String)] { phone ? kinds.filter { $0.0 != "installer" } : kinds }
    var on: Bool { self != FileFilter() }
    /// The filters first: a folder ("in downloads") has to end what's asked.
    func asked(_ typed: String) -> String { [order, kind, size, when, typed.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }.joined(separator: " ") }
    /// What's picked, each with how to take it off.
    func picked(phone: Bool) -> [(at: WritableKeyPath<FileFilter, String>, name: String)] {
        let all: [(WritableKeyPath<FileFilter, String>, [(String, String)])] = [(\.kind, Self.kinds), (\.when, Self.whens(phone: phone)), (\.size, Self.sizes), (\.order, Self.orders)]
        return all.compactMap { k, l in l.first { $0.0 == self[keyPath: k] }.map { (k, $0.1) } }
    }
}

/// The button at the end of a Files search box.
struct FilterButton: View {
    @Binding var filter: FileFilter
    let phone: Bool
    var body: some View {
        Menu {
            pick("Kind", "Any kind", $filter.kind, FileFilter.kinds(phone: phone)); pick("Changed", "Any time", $filter.when, FileFilter.whens(phone: phone))
            pick("Size", "Any size", $filter.size, FileFilter.sizes); pick("Order", "As it comes", $filter.order, FileFilter.orders)
            if filter.on { Section { Button("Clear Filters", systemImage: "xmark") { filter = FileFilter() } } }
        } label: {
            Icon("filter", label: filter.on ? "Filters, \(filter.picked(phone: phone).map(\.name).joined(separator: ", "))" : "Filters").type(.body)
                .foregroundStyle(filter.on ? Color.phosphor : Color.quiet).frame(width: 44, height: 40).contentShape(Rectangle())
        }
    }
    private func pick(_ name: String, _ any: String, _ at: Binding<String>, _ l: [(String, String)]) -> some View {
        Menu { Picker(name, selection: at) { Text(any).tag(""); ForEach(l, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline).labelsHidden() } label: {
            // what's picked, so it can be read without opening it
            if let x = l.first(where: { $0.0 == at.wrappedValue }) { Text("\(name): \(x.1)") } else { Text(name) }
        }
    }
}

/// What's picked, under the box: a tap takes one off.
struct FilterWords: View {
    @Binding var filter: FileFilter
    let phone: Bool
    var body: some View {
        let l = filter.picked(phone: phone)
        if !l.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(l, id: \.name) { x in Button { filter[keyPath: x.at] = "" } label: { Label(x.name, symbol: "close") }.buttonStyle(.small).accessibilityLabel("Remove \(x.name)") } }.padding(2)
            }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

extension String {
    func tildePath(home: String?) -> String {
        guard let home, hasPrefix(home) else { return self }
        return "~" + dropFirst(home.count)
    }
}

extension FileEntry {
    init(name: String, path: String, dir: Bool) {
        self.name = name; self.path = path; self.dir = dir
        size = nil; modified = nil; used = nil; type = nil; trashable = nil
    }
}
