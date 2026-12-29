import SwiftUI
import AppKit

// MARK: - Free Up Space

struct CleanTarget: Identifiable {
    enum Source {
        case contents(URL)
        case files([URL])
        case trash
    }

    let id: String
    let title: String
    let detail: String
    let symbol: String
    let safe: Bool
    let source: Source
    var size: Int64?
    var count = 0
    /// What the size is made of, biggest first: the files and folders a clear would move to the Trash.
    var parts: [CleanPart] = []
}

struct CleanPart: Identifiable, Hashable {
    let url: URL
    let size: Int64
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

enum Cleaner {
    /// includeDownloads: reading Downloads can wait on a macOS permission prompt, so the rest of the list never waits for it.
    static func targets(includeDownloads: Bool = true) -> [CleanTarget] {
        let h = Places.home
        let lib = h.appendingPathComponent("Library")
        let dev = lib.appendingPathComponent("Developer")
        let ninetyDays = Date().addingTimeInterval(-90 * 86_400)
        let downloads = includeDownloads ? FS.list(Places.downloads, showHidden: false) : []
        let old = downloads.filter { $0.added < ninetyDays }.map(\.url)
        let big = downloads.filter { !$0.isDir && $0.size > 500_000_000 && $0.added >= ninetyDays }.map(\.url)

        return [
            CleanTarget(id: "backups", title: "Old iPhone backups", detail: "Backups older than six months, from phones you may not have anymore",
                        symbol: "iphone", safe: false, source: .files(oldBackups())),
            CleanTarget(id: "derived", title: "Xcode DerivedData", detail: "What Xcode built. It makes new ones next time",
                        symbol: "hammer", safe: true, source: .contents(dev.appendingPathComponent("Xcode/DerivedData"))),
            CleanTarget(id: "simcache", title: "Simulator caches", detail: "Made again when they're needed",
                        symbol: "iphone", safe: true, source: .contents(dev.appendingPathComponent("CoreSimulator/Caches"))),
            CleanTarget(id: "npm", title: "npm cache", detail: "Packages npm can download again",
                        symbol: "shippingbox", safe: true, source: .contents(h.appendingPathComponent(".npm/_cacache"))),
            CleanTarget(id: "brew", title: "Homebrew downloads", detail: "Old installers Homebrew left behind",
                        symbol: "mug", safe: true, source: .contents(lib.appendingPathComponent("Caches/Homebrew"))),
            CleanTarget(id: "pip", title: "pip cache", detail: "Python packages pip can download again",
                        symbol: "chevron.left.forwardslash.chevron.right", safe: true,
                        source: .contents(lib.appendingPathComponent("Caches/pip"))),
            CleanTarget(id: "logs", title: "App logs", detail: "Notes apps write to themselves and rarely read",
                        symbol: "doc.text", safe: true, source: .contents(lib.appendingPathComponent("Logs"))),
            CleanTarget(id: "archives", title: "Xcode Archives", detail: "Old builds of your apps. Keep any you may send in again",
                        symbol: "archivebox", safe: false, source: .contents(dev.appendingPathComponent("Xcode/Archives"))),
            CleanTarget(id: "olddl", title: "Old downloads", detail: "\(old.count) thing\(old.count == 1 ? "" : "s") that came to Downloads over 90 days ago",
                        symbol: "calendar.badge.clock", safe: false, source: .files(old)),
            CleanTarget(id: "bigdl", title: "Large recent downloads", detail: "Files over 500 MB from the last 90 days",
                        symbol: "externaldrive.badge.exclamationmark", safe: false, source: .files(big)),
            CleanTarget(id: "trash", title: "Trash", detail: "Things you already threw away",
                        symbol: "trash", safe: false, source: .trash),
        ]
    }

    /// Finder keeps each phone's backup in a folder of its own. Without Full Disk Access there's nothing to see, and nothing is listed.
    private static func oldBackups() -> [URL] {
        let dir = Places.home.appendingPathComponent("Library/Application Support/MobileSync/Backup"), cutoff = Date().addingTimeInterval(-182 * 86_400)
        let all = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        return all.filter { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantFuture) < cutoff }
    }

    static func resolve(_ s: CleanTarget.Source) -> [URL] {
        let fm = FileManager.default
        switch s {
        case .contents(let u): return (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []
        case .files(let f): return f
        case .trash: return (try? fm.contentsOfDirectory(at: Places.home.appendingPathComponent(".Trash"), includingPropertiesForKeys: nil)) ?? []
        }
    }

    static func measure(_ t: CleanTarget) -> CleanTarget {
        var t = t
        let items = resolve(t.source)
        t.count = items.count
        t.parts = items.map { CleanPart(url: $0, size: FS.size(of: $0)) }.sorted { $0.size > $1.size }
        t.size = t.parts.reduce(0) { $0 + $1.size }
        return t
    }
}

struct CleanView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.narrow) private var narrow
    @State private var targets: [CleanTarget] = []
    @State private var working: String?
    /// nil until you touch a checkbox: then "everything safe" is the default pick.
    @State private var checked: Set<String>?
    @State private var asking: Clear?
    /// Opened suggestions, and per-suggestion picks when you've chosen only some of its items.
    @State private var expanded: Set<String> = []
    @State private var partPicks: [String: Set<URL>] = [:]
    /// The last clear: it's in the Trash until the Trash is emptied.
    @State private var result: ClearResult?

    /// What the question is about: everything ticked, or one group by itself.
    struct Clear { let list: [CleanTarget] }

    struct ClearResult {
        enum State { case inTrash, scheduled(Date), emptying, emptied(Int64) }
        let batch: UUID?
        let moved: [Moved]
        let bytes: Int64
        let yours: Int
        var state: State
        /// Still in the Trash, nothing decided yet.
        var fresh: Bool { if case .inTrash = state { return true }; return false }
        /// Undo still works.
        var undoable: Bool {
            switch state { case .inTrash, .scheduled: return true; default: return false }
        }
    }

    private var pickedIDs: Set<String> { checked ?? Set(targets.filter(\.safe).map(\.id)) }
    private var picked: [CleanTarget] { targets.filter { pickedIDs.contains($0.id) && ($0.size ?? 0) > 0 } }
    private func bytes(_ t: CleanTarget) -> Int64 {
        if let p = partPicks[t.id] { return t.parts.filter { p.contains($0.url) }.reduce(0) { $0 + $1.size } }
        return t.size ?? 0
    }
    private var pickedBytes: Int64 { picked.reduce(0) { $0 + bytes($1) } }
    /// Exactly the files a clear will move: the ticked ones when you picked some, otherwise all of them.
    private func chosen(_ t: CleanTarget) -> [CleanPart] {
        if let p = partPicks[t.id] { return t.parts.filter { p.contains($0.url) } }
        return t.parts
    }
    private func toggle(_ t: CleanTarget) {
        if !t.safe && t.id != "trash" && !pickedIDs.contains(t.id) && !Pro.allow("Your call cleanup") { return }
        var s = pickedIDs
        if s.contains(t.id) && partPicks[t.id] == nil { s.remove(t.id) } else { s.insert(t.id) }
        partPicks[t.id] = nil
        checked = s
    }
    private func isPartPicked(_ t: CleanTarget, _ p: CleanPart) -> Bool {
        guard pickedIDs.contains(t.id) else { return false }
        return partPicks[t.id]?.contains(p.url) ?? true
    }
    private func togglePart(_ t: CleanTarget, _ p: CleanPart) {
        let all = Set(t.parts.map(\.url))
        var set = partPicks[t.id] ?? (pickedIDs.contains(t.id) ? all : [])
        if set.contains(p.url) { set.remove(p.url) } else { set.insert(p.url) }
        setParts(t, set)
    }
    private func setParts(_ t: CleanTarget, _ set: Set<URL>) {
        if !t.safe && !set.isEmpty && !Pro.allow("Your call cleanup") { return }
        var s = pickedIDs
        if set.isEmpty { s.remove(t.id); partPicks[t.id] = nil }
        else if set.count == t.parts.count { s.insert(t.id); partPicks[t.id] = nil }
        else { s.insert(t.id); partPicks[t.id] = set }
        checked = s
    }

    /// Biggest first, and the Trash last: it's the one that can't be undone.
    private var shown: [CleanTarget] {
        targets.filter { $0.size == nil || ($0.size ?? 0) > 0 }.sorted { a, b in
            (a.id == "trash") != (b.id == "trash") ? b.id == "trash" : (a.size ?? 0) > (b.size ?? 0)
        }
    }
    private var measuring: Bool { targets.isEmpty || targets.contains { $0.size == nil } }
    private var total: Int64 { targets.compactMap(\.size).reduce(0, +) }

    var body: some View {
        Group { if let own = Skins.current.space(parts) ?? Skins.current.spaceFacts(facts) { own } else { page } }
            .task { await refresh() }
            .onAppear { Permissions.shared.askWhenNeeded(.files) }
            .question($asking) { question($0.list) }
    }

    private var parts: SpaceParts {
        SpaceParts(list: shown, measuring: measuring, total: total, picked: pickedBytes, working: working,
                   on: { pickedIDs.contains($0.id) }, some: { pickedIDs.contains($0.id) && partPicks[$0.id] != nil }, bytes: { bytes($0) }, partOn: { isPartPicked($0, $1) },
                   toggle: { toggle($0) }, togglePart: { togglePart($0, $1) }, setAll: { t, all in setParts(t, all ? Set(t.parts.map(\.url)) : []) },
                   ask: { asking = Clear(list: picked) }, askOne: { asking = Clear(list: [$0]) }, measure: { Task { await refresh() } },
                   result: result == nil ? nil : AnyView(resultCard))
    }
    /// The same page as facts and actions, for a skin with an arrangement of its own.
    private var facts: SpaceFacts {
        SpaceFacts(groups: shown.map(group), total: total, ticked: pickedBytes, measuring: measuring, working: working,
                   clear: { if pickedBytes > 0, working == nil { asking = Clear(list: picked) } }, again: { Task { await refresh() } },
                   result: result == nil ? nil : AnyView(resultCard))
    }
    private func group(_ t: CleanTarget) -> SpaceFacts.Group {
        let on = pickedIDs.contains(t.id)
        return SpaceFacts.Group(id: t.id, title: t.title, detail: t.detail, symbol: t.symbol, size: t.size, ticked: on ? bytes(t) : 0,
                                some: partPicks[t.id].map { "\($0.count) of \(t.parts.count) ticked, \(Fmt.gb(bytes(t), 1))" }, on: on, safe: t.safe, parts: t.parts,
                                toggle: { toggle(t) }, has: { isPartPicked(t, $0) }, flip: { if t.id != "trash" { togglePart(t, $0) } },
                                all: { setParts(t, $0 ? Set(t.parts.map(\.url)) : []) }, ask: { asking = Clear(list: [t]) })
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHead(kicker: "Free Up Space",
                         title: measuring ? "Looking for what could go." : total == 0 ? "Nothing to clear. This disk is tidy." : "You could get \(Fmt.gb(total, 1)) back.",
                         note: "Triage ticked what's safe. The rest is your call.")
                if !measuring && total > 0 { if let own = Skins.current.disk(disk) { own } else { strip } }
                resultCard
                VStack(spacing: 0) { ForEach(shown) { row($0) } }.glass(12, .table, inset: 0)
                foot
            }
            .pagePad()
        }
    }

    private var disk: DiskParts {
        DiskParts(groups: shown.map { t in DiskParts.Group(id: t.id, title: t.title, bytes: pickedIDs.contains(t.id) ? bytes(t) : t.size ?? 0, on: pickedIDs.contains(t.id)) },
                   free: monitor.snap.diskFree, total: monitor.snap.diskTotal) { id in if let t = targets.first(where: { $0.id == id }) { toggle(t) } }
    }

    /// One piece per group, as wide as it is big. Ticked ones are filled in.
    private var strip: some View {
        GeometryReader { g in
            let list = shown, w = g.size.width - CGFloat(max(list.count - 1, 0)) * 2, sum = Double(max(total, 1))
            HStack(alignment: .top, spacing: 2) {
                ForEach(list) { t in
                    let wide = max(6, w * Double(t.size ?? 0) / sum), on = pickedIDs.contains(t.id)
                    let shape = RoundedRectangle(cornerRadius: min(4, Skins.current.metrics.radius))
                    VStack(alignment: .leading, spacing: 6) {
                        ZStack { if on { shape.fill(Theme.button) } else { shape.strokeBorder(Skins.current.palette.edge, lineWidth: 1.5) } }.frame(height: 28)
                        Text(wide < 60 ? " " : t.title).font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1)
                    }
                    .frame(width: wide, alignment: .leading).contentShape(Rectangle()).onTapGesture { toggle(t) }
                    .help("\(t.title), \(Fmt.gb(t.size ?? 0, 1))")
                }
            }
        }
        .frame(height: 54).accessibilityHidden(true)
    }

    private var foot: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Fmt.gb(pickedBytes, 1)) ticked").font(.ui(size: 14, weight: .semibold))
                Text("\(Fmt.gb(monitor.snap.diskFree)) is free now.").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            }
            Spacer()
            Button("Measure Again") { Task { await refresh() } }.buttonStyle(.quiet)
            Button(working ?? (pickedBytes > 0 ? "Free Up \(Fmt.gb(pickedBytes, 1))" : "Nothing Ticked")) { asking = Clear(list: picked) }
                .buttonStyle(.main).disabled(pickedBytes == 0 || working != nil)
        }
        .padding(.vertical, 4)
    }

    /// Says what happens to each thing, by name, before anything moves.
    private func question(_ list: [CleanTarget]) -> Question {
        let bin = list.first { $0.id == "trash" }, rest = list.filter { $0.id != "trash" }
        let size = Fmt.gb(list.reduce(0) { $0 + bytes($1) }, 1)
        var rows = list.map { t -> Question.Row in
            let c = chosen(t)
            let note = t.id == "trash" ? "\(t.count) thing\(t.count == 1 ? "" : "s"), gone for good. You can't undo this." : t.safe && t.id != "olddl" ? t.detail + "."
                : c.count == t.parts.count ? t.detail + "." : "\(c.count) of \(t.parts.count): only the ones you ticked."
            return .init(name: t.title, amount: Fmt.gb(bytes(t), 1), note: note)
        }
        if let i = rows.firstIndex(where: { $0.name == "Trash" }) { rows.append(rows.remove(at: i)) }
        // your own files, one by one; caches are their group's name
        let yours = rest.filter { !$0.safe }.flatMap { t in chosen(t).prefix(40).map { "\($0.name), \(Fmt.gb($0.size, 1))" } }
        if rest.isEmpty {
            return Question(title: "Empty the Trash?", text: "These \(bin?.count ?? 0) things are gone for good. You can't undo this.", answers: [.init(label: "Empty the Trash", danger: true) { clear(list) }])
        }
        var text = (rest.count == 1 ? "They go" : rest.count == 2 ? "Both go" : "All of them go") + " to the Trash, and you can undo it. The space comes back when the Trash is emptied."
        if bin != nil { text += " What's in the Trash now is emptied first, and that can't be undone." }
        return Question(title: "Free up \(size)?", rows: rows, text: text, list: yours.joined(separator: "\n"), answers: [.init(label: "Free Up \(size)") { clear(list) }])
    }

    private func row(_ t: CleanTarget) -> some View {
        let on = pickedIDs.contains(t.id), open = expanded.contains(t.id) && !t.parts.isEmpty
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                Toggle(t.title, isOn: Binding(get: { on }, set: { _ in toggle(t) })).toggleStyle(SkinCheck(some: on && partPicks[t.id] != nil)).noLabel()
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.title).font(.ui(size: 14, weight: .semibold))
                    Text(partPicks[t.id].map { "\($0.count) of \(t.parts.count) ticked, \(Fmt.gb(bytes(t), 1))" } ?? t.detail)
                        .font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(narrow ? 2 : 1)
                }
                Spacer(minLength: 8)
                if !narrow { Tag(t.id == "trash" ? "Can't be undone" : t.safe ? "Safe to clear" : "Your call", t.safe ? .good : .plain).frame(width: 130, alignment: .leading) }
                Group { if let s = t.size { Text(Fmt.gb(s, 1)).font(.ui(size: 14, weight: .semibold)).monospacedDigit() } else { Busy() } }.frame(width: 90, alignment: .trailing)
                Icon(open ? "chevron.down" : "chevron.right", size: 16).foregroundStyle(Theme.ink3).opacity(t.parts.isEmpty ? 0 : 1)
            }
            .frame(minHeight: Skins.current.metrics.groupRow.d)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !t.parts.isEmpty else { return }
                withAnimation(ThemeStore.shared.reduceMotion ? nil : .easeOut(duration: 0.2)) { if expanded.contains(t.id) { expanded.remove(t.id) } else { expanded.insert(t.id) } }
            }
            .modifier(Accordion(open: open) { breakdown(t) })
        }
        .glass(12, .row, inset: 0)
        .accessibilityElement(children: .contain).accessibilityAction(named: open ? "Hide what's in it" : "Show what's in it") { if open { expanded.remove(t.id) } else { expanded.insert(t.id) } }
        .rightClick {
            Button(t.id == "trash" ? "Empty the Trash…" : "Free Up Just This…") { asking = Clear(list: [t]) }.disabled((t.size ?? 0) == 0 || (!t.safe && t.id != "trash" && !Pro.isUnlocked))
            if case .contents(let u) = t.source {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            }
            if case .files(let f) = t.source, !f.isEmpty {
                Button("Show \(f.count) in Finder") { NSWorkspace.shared.activateFileViewerSelecting(f) }
            }
            Button("Measure Again") { Task { await refresh() } }
        }
    }

    /// What's inside a suggestion: every file or folder, its size, and a tick box.
    private func breakdown(_ t: CleanTarget) -> some View {
        let shown = Array(t.parts.prefix(300)), selectable = t.id != "trash"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("\(t.parts.count) thing\(t.parts.count == 1 ? "" : "s"), \(Fmt.gb(t.size ?? 0, 1))").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                Spacer()
                if selectable {
                    Button("Select All") { setParts(t, Set(t.parts.map(\.url))) }.buttonStyle(.quiet)
                    Button("None") { setParts(t, []) }.buttonStyle(.quiet)
                }
            }
            .padding(.vertical, 6)
            ForEach(shown) { p in
                HStack(spacing: 10) {
                    if selectable { Toggle(p.name, isOn: Binding(get: { isPartPicked(t, p) }, set: { _ in togglePart(t, p) })).toggleStyle(.skinCheck).noLabel() }
                    FileIcon(url: p.url, size: 18)
                    Text(p.name).font(.ui(size: 13)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(Fmt.gb(p.size, 1)).font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2)
                    Button { NSWorkspace.shared.activateFileViewerSelecting([p.url]) } label: { Icon("arrow.up.forward.square") }.buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Show in Finder")
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
                .onTapGesture { if selectable { togglePart(t, p) } }
                .rightClick {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([p.url]) }
                    Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(p.url.path, forType: .string) }
                }
            }
            if t.parts.count > shown.count {
                Text("And \(t.parts.count - shown.count) smaller, \(Fmt.gb(t.parts.dropFirst(shown.count).reduce(0) { $0 + $1.size }, 1))").font(.ui(size: 12)).foregroundStyle(Theme.ink2).padding(.vertical, 6)
            }
        }
        .padding(.leading, 34).padding(.bottom, 12)
    }

    private func refresh() async {
        if Shots.active {
            targets = Sample.targets
            if Shots.asking { asking = Clear(list: picked) }
            return
        }
        // everything except Downloads shows up immediately
        let quick = await Work.run { Cleaner.targets(includeDownloads: false) }
        if targets.isEmpty { targets = quick }
        let base = await Work.run { Cleaner.targets() }
        targets = base
        for t in base {
            let measured = await Work.runHeavy { Cleaner.measure(t) }
            if let i = targets.firstIndex(where: { $0.id == measured.id }) { targets[i] = measured }
        }
        HomeModel.shared.take(targets)
    }

    private func clear(_ list: [CleanTarget]) {
        let rest = list.filter { $0.id != "trash" }
        guard let bin = list.first(where: { $0.id == "trash" }) else { clearMany(rest); return }
        guard !rest.isEmpty else {
            FileOps.emptyTrash()
            UndoCenter.shared.show("Asked Finder to empty the Trash")
            checked = nil
            Task { try? await Task.sleep(nanoseconds: 2_000_000_000); await refresh() }
            return
        }
        // with both ticked, the Trash goes first, and only what was in it when you were asked: never what this clear is about to move there
        working = "Clearing…"
        let old = bin.parts.map(\.url)
        DispatchQueue.global(qos: .userInitiated).async {
            let left = TrashKeeper.removeForGood(old)
            DispatchQueue.main.async {
                if left > 0 { UndoCenter.shared.show("\(left) thing\(left == 1 ? "" : "s") in the Trash couldn't be removed. Empty it in Finder.") }
                clearMany(rest)
            }
        }
    }

    // MARK: After a clear: the space is in the Trash until it's emptied, and this says so

    @ViewBuilder private var resultCard: some View {
        if let r = result {
            let info = describe(r)
            Note(kind: .info, icon: info.symbol, title: info.headline, text: info.detail) {
                HStack(spacing: 8) {
                    if r.fresh {
                        if r.batch != nil { Button("Empty in 7 Days") { keepThenEmpty(r) } }
                        Button("Empty These Now") { emptyNow(r) }
                    }
                    if r.undoable { Button("Undo") { undo(r) }.buttonStyle(.quiet) }
                    Button { withAnimation { result = nil } } label: { Icon("xmark") }.buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Hide this")
                }
            }
            .padding(14).glass(14, .need)
            .transition(.opacity)
        }
    }

    private func describe(_ r: ClearResult) -> (symbol: String, headline: String, detail: String) {
        let size = Fmt.gb(r.bytes, 1)
        switch r.state {
        case .inTrash:
            return ("trash", "\(size) is in the Trash.", "The disk gets it back when the Trash is emptied."
                    + (r.yours > 0 ? " That includes \(r.yours) of your own file\(r.yours == 1 ? "" : "s")." : ""))
        case .scheduled(let due):
            return ("calendar.badge.clock", "\(size) is in the Trash until \(due.formatted(date: .abbreviated, time: .omitted)).",
                    "Triage empties just these then, and Undo works until it does. Change this in Settings, Files.")
        case .emptying:
            return ("hourglass", "Emptying \(size) from the Trash.", "Only what this clear moved.")
        case .emptied(let gone):
            return ("checkmark.circle.fill", "\(Fmt.gb(gone, 1)) is back on your disk.",
                    "Only what this clear moved was emptied. Anything else in your Trash was left alone.")
        }
    }

    private func emptyNow(_ r: ClearResult) {
        result?.state = .emptying
        let id = r.batch
        DispatchQueue.global(qos: .userInitiated).async {
            let gone = id.map { TrashKeeper.emptyNow($0) } ?? 0
            DispatchQueue.main.async {
                result?.state = .emptied(gone)
                Task { await refresh() }
            }
        }
    }

    private func keepThenEmpty(_ r: ClearResult) {
        guard let id = r.batch else { return }
        result?.state = .scheduled(TrashKeeper.schedule(id))
    }

    private func undo(_ r: ClearResult) {
        if let id = r.batch { TrashKeeper.forget(id) }
        FileOps.moveBack(r.moved)
        withAnimation { result = nil }
        UndoCenter.shared.show("Put \(Fmt.gb(r.bytes, 1)) back where it was")
        Task { await refresh() }
    }

    private func clearMany(_ list: [CleanTarget]) {
        let urls = list.flatMap { t in partPicks[t.id].map { Array($0) } ?? Cleaner.resolve(t.source) }
        guard !urls.isEmpty else { working = nil; return }
        let freed = list.reduce(0) { $0 + bytes($1) }, yours = list.filter { !$0.safe }.reduce(0) { $0 + chosen($1).count }
        working = "Clearing…"
        DispatchQueue.global(qos: .userInitiated).async {
            let moved = FileOps.trash(urls)
            DispatchQueue.main.async {
                working = nil; checked = nil; partPicks = [:]
                Task { await refresh() }
                let batch = TrashKeeper.remember(moved, bytes: freed)
                withAnimation(.easeOut(duration: 0.2)) {
                    result = ClearResult(batch: batch?.id, moved: moved, bytes: freed, yours: yours,
                                         state: batch?.due.map { ClearResult.State.scheduled($0) } ?? ClearResult.State.inTrash)
                }
            }
        }
    }
}

// MARK: - Tidy Downloads

enum FileKind: String, CaseIterable {
    case images = "Images", videos = "Videos", audio = "Audio", documents = "Documents"
    case archives = "Archives", installers = "Installers", code = "Code", other = "Other"

    var symbol: String {
        switch self {
        case .images: return "photo"
        case .videos: return "film"
        case .audio: return "waveform"
        case .documents: return "doc.richtext"
        case .archives: return "doc.zipper"
        case .installers: return "shippingbox"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .other: return "questionmark.folder"
        }
    }

    static func of(_ ext: String) -> FileKind {
        switch ext.lowercased() {
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "tiff", "bmp", "svg", "raw", "psd": return .images
        case "mov", "mp4", "m4v", "mkv", "avi", "webm": return .videos
        case "mp3", "m4a", "wav", "aiff", "flac", "aac", "ogg": return .audio
        case "pdf", "doc", "docx", "xls", "xlsx", "csv", "ppt", "pptx", "pages", "numbers", "key", "txt", "rtf", "md", "epub": return .documents
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz": return .archives
        case "dmg", "pkg", "mpkg", "app", "iso": return .installers
        case "swift", "py", "js", "ts", "json", "html", "css", "sh", "yml", "yaml", "xml", "sql", "ipynb", "rb", "go", "rs": return .code
        default: return .other
        }
    }
}

struct TidyItem: Identifiable {
    let url: URL
    let size: Int64
    let kind: FileKind
    let flags: [String]
    let added: Date
    let source: String?
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

enum Tidier {
    static let inProgress: Set<String> = ["crdownload", "download", "part", "partial", "opdownload"]

    static func plan() -> [TidyItem] {
        let fm = FileManager.default
        let items = FS.list(Places.downloads, showHidden: false).filter { !$0.isDir || $0.url.pathExtension == "app" }
        let names = Set(items.map { $0.name.lowercased() })
        let apps = ((try? fm.contentsOfDirectory(atPath: "/Applications")) ?? []).map { $0.lowercased() }
        let ninety = Date().addingTimeInterval(-90 * 86_400)

        return items.compactMap { f in
            let ext = f.url.pathExtension.lowercased()
            if inProgress.contains(ext) { return nil }
            let kind = FileKind.of(ext)
            var flags: [String] = []
            if kind == .installers {
                let token = f.name.lowercased().split(whereSeparator: { !$0.isLetter }).first.map(String.init) ?? ""
                if token.count > 2, apps.contains(where: { $0.hasPrefix(token) }) { flags.append("Installed?") }
            }
            let stripped = f.name.replacingOccurrences(of: #" ?\(\d+\)(?=\.[^.]+$|$)"#, with: "", options: .regularExpression)
            if stripped != f.name, names.contains(stripped.lowercased()) { flags.append("Duplicate?") }
            if f.added < ninety { flags.append("90+ days old") }
            let froms = NSMetadataItem(url: f.url)?.value(forAttribute: "kMDItemWhereFroms") as? [String]
            let host = froms?.compactMap { URL(string: $0)?.host }.first.map {
                $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0
            }
            return TidyItem(url: f.url, size: f.isDir ? FS.size(of: f.url) : f.size, kind: kind, flags: flags,
                            added: f.added, source: host)
        }
    }

    static func apply(_ plan: [TidyItem]) -> [Moved] {
        let fm = FileManager.default
        var moved: [Moved] = []
        for item in plan {
            let dir = Places.downloads.appendingPathComponent(item.kind.rawValue)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = FileOps.unique(dir.appendingPathComponent(item.url.lastPathComponent))
            if (try? fm.moveItem(at: item.url, to: dest)) != nil { moved.append(Moved(from: item.url, to: dest)) }
        }
        Tally.count("files.tidied", moved.count)
        return moved
    }
}

struct TidyView: View {
    @EnvironmentObject var model: AppModel
    @State private var plan: [TidyItem] = []
    @State private var loaded = false
    @State private var excluded: Set<URL> = []

    @State private var sort = ColumnSort(key: "size", ascending: false)
    @State private var fName = ""
    @State private var fKinds: Set<String> = []
    @State private var fSizes: Set<String> = []
    @State private var fAdded: Set<String> = []
    @State private var fSources: Set<String> = []
    @State private var fFlags: Set<String> = []

    private let wCheck: CGFloat = 28, wKind: CGFloat = 112, wSize: CGFloat = 88
    private let wAdded: CGFloat = 132, wSource: CGFloat = 128, wFlags: CGFloat = 132
    private static let unknownSource = "Unknown"
    private static let noFlags = "No flags"

    private var filtersOn: Bool {
        !fName.isEmpty || !fKinds.isEmpty || !fSizes.isEmpty || !fAdded.isEmpty || !fSources.isEmpty || !fFlags.isEmpty
    }
    private func clearFilters() { fName = ""; fKinds = []; fSizes = []; fAdded = []; fSources = []; fFlags = [] }

    // options with live counts
    private var kindOptions: [FilterOption] {
        FileKind.allCases.compactMap { k in
            let n = plan.filter { $0.kind == k }.count
            return n > 0 ? FilterOption(id: k.rawValue, label: k.rawValue, symbol: k.symbol, count: n) : nil
        }
    }
    private var sourceOptions: [FilterOption] {
        var counts: [String: Int] = [:]
        plan.forEach { counts[$0.source ?? Self.unknownSource, default: 0] += 1 }
        return counts.sorted { $0.value > $1.value }.map {
            FilterOption(id: $0.key, label: $0.key, symbol: $0.key == Self.unknownSource ? "questionmark.circle" : "globe", count: $0.value)
        }
    }
    private var flagOptions: [FilterOption] {
        var counts: [String: Int] = [:]
        plan.forEach { t in
            if t.flags.isEmpty { counts[Self.noFlags, default: 0] += 1 }
            t.flags.forEach { counts[$0, default: 0] += 1 }
        }
        return counts.sorted { $0.key < $1.key }.map { FilterOption(id: $0.key, label: $0.key, symbol: "flag", count: $0.value) }
    }

    private var visible: [TidyItem] {
        let list = plan.filter { t in
            if !TextFilter.matches(t.name, fName) { return false }
            if !fKinds.isEmpty && !fKinds.contains(t.kind.rawValue) { return false }
            if !fSizes.isEmpty && !fSizes.contains(SizeBucket.of(t.size).rawValue) { return false }
            if !fAdded.isEmpty && !fAdded.contains(DateBucket.of(t.added).rawValue) { return false }
            if !fSources.isEmpty && !fSources.contains(t.source ?? Self.unknownSource) { return false }
            if !fFlags.isEmpty {
                let tags = t.flags.isEmpty ? [Self.noFlags] : t.flags
                if !tags.contains(where: { fFlags.contains($0) }) { return false }
            }
            return true
        }
        let sorted: [TidyItem]
        switch sort.key {
        case "name": sorted = list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case "kind": sorted = list.sorted { ($0.kind.rawValue, $1.size) < ($1.kind.rawValue, $0.size) }
        case "added": sorted = list.sorted { $0.added < $1.added }
        case "source": sorted = list.sorted { ($0.source ?? "~") < ($1.source ?? "~") }
        default: sorted = list.sorted { $0.size < $1.size }
        }
        return sort.ascending ? sorted : sorted.reversed()
    }

    private var toMove: [TidyItem] { visible.filter { !excluded.contains($0.url) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHead(kicker: "Tidy Downloads", title: !loaded ? "Looking through Downloads." : plan.isEmpty ? "Downloads is already tidy." : "\(plan.count) loose file\(plan.count == 1 ? "" : "s") could be sorted into folders.",
                     note: "Each ticked file moves into a folder for its kind, inside Downloads. Undo puts it all back.") {
                Button("Tidy \(toMove.count) File\(toMove.count == 1 ? "" : "s")") { tidy() }.buttonStyle(.main).disabled(toMove.isEmpty)
            }

            if loaded && plan.isEmpty {
                Note(.empty, icon: "tray.and.arrow.down", "Nothing loose in Downloads.", text: "New files show up here as they arrive.")
            } else {
                VStack(spacing: 0) {
                    headerRow
                    Hairline()
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(visible) { item in row(item) }
                            if loaded && visible.isEmpty {
                                VStack(spacing: 6) {
                                    Text("No files match these filters.").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                                    Button("Clear filters") { clearFilters() }
                                }
                                .padding(30)
                            }
                            if !loaded { Busy().padding(30) }
                        }
                        .padding(.vertical, 4)
                    }
                    Hairline(inset: 14)
                    Group {
                        if filtersOn {
                            FilterSummary(shown: visible.count, total: plan.count,
                                          bytes: visible.reduce(0) { $0 + $1.size }, clear: clearFilters)
                        } else {
                            HStack {
                                Text("\(plan.count) loose files · \(Fmt.bytes(plan.reduce(0) { $0 + $1.size }))")
                                Spacer()
                                Text("Click a column title to sort, its funnel to filter")
                            }
                            .font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                }
                .glass(12, .table, inset: 14)
            }
        }
        .pagePad()
        .task { await load() }
    }

    private var headerRow: some View {
        HStack(spacing: 0) {
            Toggle("", isOn: Binding(
                get: { !visible.isEmpty && visible.allSatisfy { !excluded.contains($0.url) } },
                set: { on in visible.forEach { if on { excluded.remove($0.url) } else { excluded.insert($0.url) } } }))
                .noLabel().toggleStyle(.skinCheck)
                .frame(width: wCheck, alignment: .leading)
                .iconHelp("Tick or untick everything shown")
            ColumnHeader("Name", sortKey: "name", sort: $sort, text: $fName)
            ColumnHeader("Kind", width: wKind, sortKey: "kind", sort: $sort, options: kindOptions, selection: $fKinds)
            ColumnHeader("Size", width: wSize, sortKey: "size", sort: $sort,
                         options: FilterOption.sizes(plan.map(\.size)), selection: $fSizes, defaultAscending: false)
            ColumnHeader("Added", width: wAdded, sortKey: "added", sort: $sort,
                         options: FilterOption.dates(plan.map(\.added)), selection: $fAdded, defaultAscending: false)
            ColumnHeader("From", width: wSource, sortKey: "source", sort: $sort, options: sourceOptions, selection: $fSources)
            ColumnHeader("Flags", width: wFlags, sort: $sort, options: flagOptions, selection: $fFlags)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func row(_ item: TidyItem) -> some View {
        let off = excluded.contains(item.url)
        return HStack(spacing: 0) {
            Toggle("", isOn: Binding(get: { !off },
                                     set: { on in if on { excluded.remove(item.url) } else { excluded.insert(item.url) } }))
                .noLabel().toggleStyle(.skinCheck)
                .frame(width: wCheck, alignment: .leading)
            HStack(spacing: 8) {
                FileIcon(url: item.url, size: 18)
                Text(item.name).font(.ui(size: 12)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
            }
            .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
            Label(item.kind.rawValue, icon: item.kind.symbol)
                .font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1)
                .frame(width: wKind, alignment: .leading)
            Text(Fmt.bytes(item.size)).font(.ui(size: 12, weight: item.size > 500_000_000 ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(item.size > 500_000_000 ? Theme.net : Theme.ink2)
                .frame(width: wSize, alignment: .leading)
            Text(item.added, format: .relative(presentation: .numeric))
                .font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1)
                .frame(width: wAdded, alignment: .leading)
            Text(item.source ?? "—").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                .lineLimit(1).truncationMode(.middle)
                .frame(width: wSource, alignment: .leading)
            HStack(spacing: 4) {
                ForEach(item.flags, id: \.self) { f in
                    Tag(f, .heat)
                }
                Spacer(minLength: 0)
            }
            .frame(width: wFlags, alignment: .leading)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .opacity(off ? 0.5 : 1).rowLook()
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
        .rightClick {
            Button("Open") { NSWorkspace.shared.open(item.url) }
            Button("Peek") { model.route = .files; model.peek = item.url }
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Divider()
            Button("Only show \(item.kind.rawValue)") { fKinds = [item.kind.rawValue] }
            Button("Only show files from \(item.source ?? Self.unknownSource)") { fSources = [item.source ?? Self.unknownSource] }
        }
    }

    private func load() async {
        plan = await Work.run { Tidier.plan() }
        loaded = true
    }

    private func tidy() {
        let list = toMove
        DispatchQueue.global(qos: .userInitiated).async {
            let moved = Tidier.apply(list)
            DispatchQueue.main.async {
                Task { await load() }
                model.reloadAll()
                UndoCenter.shared.show("Tidied \(moved.count) file\(moved.count == 1 ? "" : "s") into folders") {
                    FileOps.moveBack(moved)
                    model.reloadAll()
                    Task { await load() }
                }
            }
        }
    }
}


/// Hangs a panel under a row that opens and closes in place.
struct Accordion<Panel: View>: ViewModifier {
    let open: Bool
    @ViewBuilder let panel: () -> Panel
    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            content
            if open { panel().transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .clipped()
    }
}
