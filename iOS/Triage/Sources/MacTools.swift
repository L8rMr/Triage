import SwiftUI
import Charts
import UIKit

// MARK: - Shared bits

/// Pick files on the Mac: browse its places and folders, tick what you want.
final class PickState: ObservableObject {
    @Published var picked: [String: FileEntry] = [:]
    let exts: Set<String>?
    let multiple: Bool
    init(exts: Set<String>?, multiple: Bool) { self.exts = exts; self.multiple = multiple }
    func allows(_ e: FileEntry) -> Bool { exts.map { $0.contains((e.name as NSString).pathExtension.lowercased()) } ?? true }
    func toggle(_ e: FileEntry) {
        if picked[e.path] != nil { picked[e.path] = nil; return }
        if !multiple { picked = [:] }
        picked[e.path] = e
    }
}

struct MacFilePicker: View {
    var title = "Choose Files"
    var exts: Set<String>? = nil
    var multiple = true
    var onPick: ([FileEntry]) -> Void
    @EnvironmentObject var link: MacLink
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state: PickState
    @State private var places: [Place] = []

    init(title: String = "Choose Files", exts: Set<String>? = nil, multiple: Bool = true, onPick: @escaping ([FileEntry]) -> Void) {
        self.title = title; self.exts = exts; self.multiple = multiple; self.onPick = onPick
        _state = StateObject(wrappedValue: PickState(exts: exts, multiple: multiple))
    }

    var body: some View {
        SheetStack("Cancel") {
            Page(title, pulse: false) {
                Section(header: Text("On \(link.macName)").head()) {
                    ForEach(places) { p in
                        NavigationLink(value: FileEntry(name: p.name, path: p.path, dir: true)) { GoRow(icon: p.symbol, title: p.name) }.buttonStyle(.rowPress)
                    }
                }
            } items: { ChooseFiles(done: choose) }
            .navigationDestination(for: FileEntry.self) { e in PickFolder(path: e.path, title: e.name, done: choose) }
            .task { if let d = try? await link.call("favorites"), let p: [Place] = decode(d["places"] ?? []) { places = p } }
        }
        .environmentObject(state)
    }

    private func choose() {
        onPick(Array(state.picked.values).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
        dismiss()
    }
}
private struct ChooseFiles: View {
    @EnvironmentObject var state: PickState
    let done: () -> Void
    var body: some View { Button(state.picked.isEmpty ? "Choose" : "Choose \(state.picked.count)", action: done).buttonStyle(.word).disabled(state.picked.isEmpty).padding(.trailing, 12) }
}

private struct PickFolder: View {
    let path: String
    let title: String
    let done: () -> Void
    @EnvironmentObject var link: MacLink
    @EnvironmentObject var state: PickState
    @State private var entries: [FileEntry] = []
    @State private var loading = true

    var body: some View {
        Page(title, pulse: false) {
            if loading { Waiting("Opening…") } else if entries.isEmpty { Text("This folder is empty.").foregroundStyle(Color.quiet) }
            ForEach(entries) { e in
                if e.isDir {
                    NavigationLink(value: e) { GoRow(icon: "folder.fill", title: e.name) }.buttonStyle(.rowPress)
                } else {
                    let ok = state.allows(e)
                    TickRow(state.picked[e.path] != nil) { state.toggle(e) } label: {
                        HStack {
                            Icon(e.symbol).frame(width: 22).foregroundStyle(Color.quiet)
                            VStack(alignment: .leading) {
                                Text(e.name).lineLimit(1)
                                Text(Fmt.bytes(e.size ?? 0) + " · " + Fmt.date(e.modified)).type(.caption).foregroundStyle(Color.quiet)
                            }
                        }
                    }
                    .disabled(!ok)
                    .opacity(ok ? 1 : 0.35)
                }
            }
        } items: { ChooseFiles(done: done) }
        .task {
            if let d = try? await link.call("list", ["path": path]), let all: [FileEntry] = decode(d["entries"] ?? []) {
                entries = all.sorted { ($0.isDir ? 0 : 1, $0.name.lowercased()) < ($1.isDir ? 0 : 1, $1.name.lowercased()) }
            }
            loading = false
        }
    }
}

/// A row with a size bar: the bigger it is, the more of the row it fills.
struct SizeBar: View {
    let fraction: Double
    var tone: Meter.Tone = .plain
    var body: some View { MeterBar(fraction, tone: tone) }
}

extension View {
    /// Things every tool page does: what went wrong, and the little "done" message.
    func toolChrome(error: Binding<String?>, toast: Binding<String?>) -> some View { trouble(error).overlay(alignment: .bottom) { Toast(text: toast.wrappedValue) } }
}

@MainActor func flash(_ toast: Binding<String?>, _ text: String) {
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    toast.wrappedValue = text
    Task { try? await Task.sleep(for: .seconds(2)); toast.wrappedValue = nil }
}

private func name(_ path: String) -> String { (path as NSString).lastPathComponent }
private func folder(_ path: String, home: String?) -> String { (path as NSString).deletingLastPathComponent.tildePath(home: home) }

// MARK: - Disk Map: a map of what's eating the disk, tap to go inside

struct DiskNodeR: Decodable, Identifiable, Hashable { var path: String; var name: String; var size: Double; var dir: Bool; var id: String { path } }

struct DiskMapScreen: View {
    var path: String? = nil
    @EnvironmentObject var link: MacLink
    @State private var nodes: [DiskNodeR] = []
    @State private var here = ""
    @State private var loading = true
    @State private var error: String?
    @State private var toast: String?

    private var total: Double { nodes.reduce(0) { $0 + $1.size } }

    var body: some View {
        Page(here.isEmpty || path == nil ? "Disk Map" : name(here), sentence: nodes.first.map { "\($0.name) is the biggest, at \(Fmt.bytes($0.size))." }, help: "Bigger boxes are bigger folders. Tap a folder to go inside. The round arrow measures again.") {
            Section {
                Treemap(nodes: Array(nodes.prefix(40)))
                    .frame(height: 260).padding(8).flushRow()
            } footer: {
                Text(loading ? "Measuring… \(nodes.count) items so far" : "\(Fmt.bytes(total)) in \(nodes.count) items. Tap a folder to go inside.").head()
            }
            Section {
                ForEach(nodes) { n in
                    let row = VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Icon(n.dir ? "folder.fill" : "doc").foregroundStyle(n.dir ? Color.folder : Color.quiet).frame(width: 22)
                            Text(n.name).lineLimit(1)
                            Spacer()
                            Text(Fmt.bytes(n.size)).type(.subheadline.monospacedDigit()).foregroundStyle(Color.quiet)
                        }
                        SizeBar(fraction: n.size / max(nodes.first?.size ?? 1, 1))
                    }
                    if n.dir { NavigationLink(value: n) { row }.buttonStyle(.rowPress) } else { row }
                }
            }
        } items: {
            BarIcon("arrow.clockwise", "Measure again") { Task { await load(refresh: true) } }
        }
        .navigationDestination(for: DiskNodeR.self) { n in DiskMapScreen(path: n.path) }
        .toolChrome(error: $error, toast: $toast)
        .task { await poll() }
    }

    private func poll() async {
        await load(refresh: false)
        while loading && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(700))
            await load(refresh: false)
        }
    }

    private func load(refresh: Bool) async {
        do {
            var a: [String: Any] = ["refresh": refresh]
            if let path { a["path"] = path }
            let d = try await link.call("toolDiskMap", a)
            nodes = decode(d["nodes"] ?? []) ?? []
            here = d["path"] as? String ?? ""
            loading = (d["loading"] as? Bool) ?? false
            if refresh { await poll() }
        } catch { self.error = error.localizedDescription; loading = false }
    }
}

/// Squarified treemap: big things look big. Tap a tile to open it.
struct Treemap: View {
    let nodes: [DiskNodeR]

    var body: some View {
        GeometryReader { g in
            let rects = Self.layout(nodes.map(\.size), in: CGRect(origin: .zero, size: g.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(nodes.indices, rects)), id: \.0) { i, r in
                    let n = nodes[i]
                    NavigationLink(value: n) {
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: min(6, Skins.tokens.radius), style: .continuous)
                                .fill(n.dir ? Color.phosphor.opacity(i == 0 ? 1 : 0.8 - Double(i % 5) * 0.12) : Skins.tokens.track)
                            if r.width > 54 && r.height > 30 {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(n.name).type(.caption2.weight(.semibold)).lineLimit(1)
                                    Text(Fmt.bytes(n.size)).type(.caption2.monospacedDigit()).opacity(0.8)
                                }
                                .foregroundStyle(n.dir && i % 5 < 3 ? AnyShapeStyle(ReadableOn(fill: Skins.tokens.accent, ink: Skins.tokens.accentInk)) : AnyShapeStyle(Color.ink))
                                .padding(5)
                            }
                        }
                    }
                    .buttonStyle(PlainPress())
                    .disabled(!n.dir)
                    .frame(width: max(r.width - 2, 1), height: max(r.height - 2, 1))
                    .offset(x: r.minX + 1, y: r.minY + 1)
                }
            }
        }
    }

    /// Squarified layout (Bruls et al.): rows that keep tiles close to square.
    static func layout(_ sizes: [Double], in rect: CGRect) -> [CGRect] {
        let total = sizes.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else { return sizes.map { _ in .zero } }
        let scale = Double(rect.width * rect.height) / total
        var areas = sizes.map { $0 * scale }
        var out: [CGRect] = []
        var r = rect
        while !areas.isEmpty {
            let side = Double(min(r.width, r.height))
            var row: [Double] = []
            func worst(_ row: [Double]) -> Double {
                let s = row.reduce(0, +), mx = row.max() ?? 0, mn = row.min() ?? 1
                return max(side * side * mx / (s * s), (s * s) / (side * side * max(mn, 0.0001)))
            }
            while let next = areas.first, row.isEmpty || worst(row + [next]) <= worst(row) {
                row.append(next); areas.removeFirst()
            }
            let s = row.reduce(0, +)
            let thick = CGFloat(s / side)
            var pos: CGFloat = 0
            for a in row {
                let len = CGFloat(a / Double(thick))
                if r.width >= r.height {
                    out.append(CGRect(x: r.minX, y: r.minY + pos, width: thick, height: len))
                } else {
                    out.append(CGRect(x: r.minX + pos, y: r.minY, width: len, height: thick))
                }
                pos += len
            }
            if r.width >= r.height { r = CGRect(x: r.minX + thick, y: r.minY, width: r.width - thick, height: r.height) }
            else { r = CGRect(x: r.minX, y: r.minY + thick, width: r.width, height: r.height - thick) }
        }
        return out
    }
}

// MARK: - Duplicate Finder

struct DupFileR: Decodable, Hashable { var path: String; var size: Double; var modified: Double }

/// Duplicate Finder looks on the computer, or on this phone.
struct WhoseDuplicates: View {
    @EnvironmentObject var link: MacLink
    @State private var phone = false
    var body: some View {
        if phone { DuplicatesScreen(phone: $phone, computer: Computers.display(link.macName)).environmentObject(MacLink.phone).id("phone") }
        else { DuplicatesScreen(phone: $phone, computer: Computers.display(link.macName)).id("computer") }
    }
}

struct DuplicatesScreen: View {
    /// Where to look, when there's a choice.
    var phone: Binding<Bool>? = nil
    var computer = ""
    @EnvironmentObject var link: MacLink
    @State private var groups: [[DupFileR]] = []
    @State private var running = false
    @State private var status = ""
    @State private var minMB = 1.0
    @State private var root: String?
    @State private var marked: Set<String> = []
    @State private var started = false
    @State private var choosing = false
    @State private var confirm = false
    @State private var error: String?
    @State private var toast: String?

    private var markedBytes: Double { groups.flatMap { $0 }.filter { marked.contains($0.path) }.reduce(0) { $0 + $1.size } }

    var body: some View {
        Page("Duplicate Finder", sentence: groups.isEmpty ? nil : groups.count == 1 ? "1 file has extra copies." : "\(groups.count) files have extra copies.",
             help: "Finds files whose contents are identical, byte for byte. One copy of each always stays; the rest go to the \(link.trashWord).") {
            if let phone { Section { Choose("Look on", phone, [(computer, false), ("This \(UIDevice.current.model)", true)]).clearRow() } }
            Section {
                Button { choosing = true } label: {
                    LabeledContent("Look in", value: root.map { name($0) } ?? (link.local ? "Everything Triage can see" : "Your home folder"))
                }
                .buttonStyle(.rowPress)
                Pick("Ignore files under", $minMB, [("100 KB", 0.1), ("1 MB", 1.0), ("10 MB", 10.0), ("100 MB", 100.0)])
                Button(running ? "Stop" : (started ? "Scan again" : "Find duplicates")) { Task { if running { await stop() } else { await start() } } }
                    .fontWeight(.semibold)
            } footer: {
                Text(running ? (status.isEmpty ? "Looking…" : status)
                     : "Files count as duplicates only when their contents are identical, byte for byte. You choose which copies go.").head()
            }
            if !groups.isEmpty {
                Section {
                    Text("Tick the copies you don't need. One of each always stays.")
                    Menu("Tick all the extra copies…") {
                        Button("Keep the oldest copy") { keep { $0.min { $0.modified < $1.modified } } }
                        Button("Keep the newest copy") { keep { $0.max { $0.modified < $1.modified } } }
                        Button("Keep the one with the shortest path") { keep { $0.min { $0.path.count < $1.path.count } } }
                    }
                }
                ForEach(groups.indices, id: \.self) { gi in
                    Section(header: Text(name(groups[gi].first?.path ?? "") + " · " + Fmt.bytes(groups[gi].first?.size ?? 0) + " × \(groups[gi].count)").head()) {
                        ForEach(groups[gi], id: \.path) { f in
                            TickRow(marked.contains(f.path)) { mark(f, in: groups[gi]) } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(folder(f.path, home: link.info?.home)).type(.subheadline).lineLimit(2)
                                        Text("Modified " + Fmt.date(f.modified)).type(.caption).foregroundStyle(Color.quiet)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if started && !running {
                Text("No duplicates found.").foregroundStyle(Color.quiet)
            }
        } foot: {
            if link.canEdit && !marked.isEmpty && !running {
                Button { confirm = true } label: {
                    Text("Move \(marked.count) copies (\(Fmt.bytes(markedBytes))) to the \(link.trashWord)")
                }
                .buttonStyle(MainButton(kind: .danger))
            }
        }
        .ask("Move \(marked.count) duplicate copies to the \(link.trashWord)?", isPresented: $confirm) {
            Button("Move to \(link.trashWord)", role: .destructive) { Task { await trash() } }
        } message: { Text("One copy of every file stays. You can put them back from the \(link.trashWord) on the \(W.mac).") }
        .skinSheet(isPresented: $choosing) { FolderChooser(title: "Look in") { root = $0 }.environmentObject(link) }
        .toolChrome(error: $error, toast: $toast)
        .task { await state() }
    }

    /// One copy of every file stays, always: the last one can't be ticked.
    private func mark(_ f: DupFileR, in g: [DupFileR]) {
        if marked.contains(f.path) { marked.remove(f.path); return }
        guard DupRule.canMark(f.path, group: g.map(\.path), marked: marked) else { flash($toast, "That's the last copy, so it stays"); return }
        marked.insert(f.path)
    }

    private func keep(_ pick: ([DupFileR]) -> DupFileR?) {
        marked = []
        for g in groups { let k = pick(g); for f in g where f.path != k?.path { marked.insert(f.path) } }
    }

    private func start() async {
        started = true
        var a: [String: Any] = ["kind": "dupes", "action": "start", "minMB": minMB]
        if let root { a["root"] = root }
        _ = try? await link.call("toolScan", a)
        await poll()
    }
    private func stop() async { _ = try? await link.call("toolScan", ["kind": "dupes", "action": "stop"]); await state() }
    private func poll() async {
        repeat {
            try? await Task.sleep(for: .milliseconds(900))
            await state()
        } while running && !Task.isCancelled
    }
    private func state() async {
        do {
            let d = try await link.call("toolScan", ["kind": "dupes", "action": "state"])
            let wasRunning = running
            running = (d["running"] as? Bool) ?? false
            status = d["status"] as? String ?? ""
            let g: [[DupFileR]] = decode(d["groups"] ?? []) ?? []
            if g != groups || (wasRunning && !running) {
                groups = g          // nothing starts ticked: you say what goes
                marked.formIntersection(g.flatMap { $0 }.map(\.path))
            }
            if running { started = true; if !wasRunning { Task { await poll() } } }
        } catch { self.error = error.localizedDescription }
    }
    private func trash() async {
        do {
            let going = groups.filter { g in g.contains { marked.contains($0.path) } }.map { $0.map(\.path) }
            let d = try await link.call("trash", ["paths": Array(marked), "groups": going])
            let done = (d["trashed"] as? [String]) ?? []
            groups = groups.map { $0.filter { !done.contains($0.path) } }.filter { $0.count > 1 }
            marked.subtract(done)
            flash($toast, "Moved \(done.count) to the \(link.trashWord)")
        } catch { self.error = error.localizedDescription }
    }
}

/// Pick a folder on the Mac (for scans).
struct FolderChooser: View {
    var title: String
    var pick: (String) -> Void
    @EnvironmentObject var link: MacLink
    @Environment(\.dismiss) private var dismiss
    @State private var places: [Place] = []
    var body: some View {
        SheetStack("Cancel") {
            Page(title, pulse: false) {
                Section { ForEach(places) { p in Button { pick(p.path); dismiss() } label: { GoRow(icon: p.symbol, title: p.name, arrow: false) }.buttonStyle(.rowPress) } }
            }
            .task { if let d = try? await link.call("favorites"), let p: [Place] = decode(d["places"] ?? []) { places = p } }
        }
    }
}

// MARK: - Forgotten Files

struct ForgottenR: Decodable, Identifiable, Hashable { var path: String; var size: Double; var used: Double; var id: String { path } }

struct ForgottenScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var items: [ForgottenR] = []
    @State private var running = false
    @State private var months = 12
    @State private var minMB = 50
    @State private var picks: Set<String> = []
    @State private var confirm = false
    @State private var searched = false
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Forgotten Files", sentence: items.isEmpty ? searched && !running ? "Nothing forgotten that big." : nil : "\(items.count) big file\(items.count == 1 ? "" : "s") nobody has opened.", help: "Big files in your home folder you haven't opened in a long time: good candidates to delete or move off.") {
            Section {
                Pick(link.local ? "Not changed in" : "Not opened in", $months, [("6 months", 6), ("1 year", 12), ("2 years", 24), ("3 years", 36)])
                Pick("Bigger than", $minMB, [("10 MB", 10), ("50 MB", 50), ("200 MB", 200), ("1 GB", 1000)])
                Button(running ? "Searching…" : "Find forgotten files") { Task { await start() } }.disabled(running).fontWeight(.semibold)
            } footer: { Text(link.local ? "iOS doesn't say when a file was last opened, so this goes by when it was taken or last changed." : "Big files in your home folder that you haven't opened in a long time.").head() }
            if !items.isEmpty {
                Section(header: Text("\(items.count) files · \(Fmt.bytes(items.reduce(0) { $0 + $1.size }))").head()) {
                    ForEach(items) { f in
                        TickRow(picks.contains(f.path)) { if picks.contains(f.path) { picks.remove(f.path) } else { picks.insert(f.path) } } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(name(f.path)).lineLimit(1)
                                    Text(folder(f.path, home: link.info?.home) + (link.local ? " · last changed " : " · last opened ") + Fmt.date(f.used))
                                        .type(.caption).foregroundStyle(Color.quiet).lineLimit(1)
                                }
                                Spacer()
                                Text(Fmt.bytes(f.size)).type(.subheadline.monospacedDigit())
                            }
                        }
                    }
                }
            }
        } foot: {
            if link.canEdit && !picks.isEmpty {
                Button { confirm = true } label: {
                    Text("Move \(picks.count) to the \(link.trashWord)")
                }
                .buttonStyle(MainButton(kind: .danger))
            }
        }
        .ask("Move \(picks.count) files to the \(link.trashWord)?", isPresented: $confirm) {
            Button("Move to \(link.trashWord)", role: .destructive) { Task { await trash() } }
        } message: { Text("They go to the \(link.trashWord), so you can still put them back.") }
        .toolChrome(error: $error, toast: $toast)
    }

    private func start() async {
        searched = true; running = true; picks = []
        do {
            var d = try await link.call("toolScan", ["kind": "forgotten", "action": "start", "months": months, "minMB": minMB])
            while (d["running"] as? Bool) == true && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(800))
                d = try await link.call("toolScan", ["kind": "forgotten", "action": "state"])
            }
            items = decode(d["items"] ?? []) ?? []
        } catch { self.error = error.localizedDescription }
        running = false
    }

    private func trash() async {
        do {
            let d = try await link.call("trash", ["paths": Array(picks)])
            let done = Set((d["trashed"] as? [String]) ?? [])
            items.removeAll { done.contains($0.path) }
            picks.subtract(done)
            flash($toast, "Moved \(done.count) to the \(link.trashWord)")
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - App Uninstaller

struct InstalledR: Decodable, Identifiable, Hashable {
    var path: String; var name: String; var size: Double; var leftovers: Int; var leftoverBytes: Double
    var version: String?; var bundleID: String?; var used: Double?
    var id: String { path }
}

struct UninstallerScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var apps: [InstalledR] = []
    @State private var loading = true
    @State private var query = ""
    @State private var sortBySize = true
    @State private var removing: InstalledR?
    @State private var error: String?
    @State private var toast: String?

    private var shown: [InstalledR] {
        let f = query.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(query) }
        return sortBySize ? f.sorted { $0.size + $0.leftoverBytes > $1.size + $1.leftoverBytes } : f
    }

    var body: some View {
        Page("App Uninstaller", sentence: loading || apps.isEmpty ? nil : apps.max { $0.size + $0.leftoverBytes < $1.size + $1.leftoverBytes }.map { "\($0.name) takes the most, \(Fmt.bytes($0.size + $0.leftoverBytes))." }, help: "Uninstalling takes the settings and caches an app left behind too. \(W.pc ? "On a PC, the app's own uninstaller does it." : "Everything goes to the \(W.trash).")") {
            Section { SearchBox("Find an app", text: $query).clearRow() }
            if loading { Section { Waiting("Measuring apps…") } }
            Section { ForEach(shown) { a in
                HStack(spacing: 12) {
                    AppIconView(path: a.path)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).type(.subheadline.weight(.semibold))
                        Text([a.version.map { "v\($0)" }, a.used.flatMap { $0 > 946_684_800 ? "used " + Fmt.date($0) : nil } ?? "never opened",
                              a.leftovers > 0 ? "\(a.leftovers) leftovers" : nil].compactMap { $0 }.joined(separator: " · "))
                            .type(.caption).foregroundStyle(Color.quiet).lineLimit(1)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Fmt.bytes(a.size + a.leftoverBytes)).type(.subheadline.monospacedDigit())
                        if link.canEdit { Button("Uninstall", role: .destructive) { removing = a }.buttonStyle(.small) }
                    }
                }
                .swipes(link.canEdit ? [SwipeAct(title: "Uninstall", icon: "uninstall", destructive: true) { removing = a }] : [])
                .contextMenu { if link.canEdit { Button("Uninstall…", role: .destructive) { removing = a } } }
            } }
        } items: {
            Menu {
                Picker("Sort", selection: $sortBySize) { Text("Biggest first").tag(true); Text("A to Z").tag(false) }
            } label: { Icon("filter", label: "Sort").type(.title3.weight(.regular)).frame(width: 44, height: 44).contentShape(Rectangle()) }
        }
        .ask({ (a: InstalledR) in "Uninstall \(a.name)?" }, about: $removing, message: { a in
            W.pc ? "Its own uninstaller opens on the PC, and finishes there." : "The app (\(Fmt.bytes(a.size))) and \(a.leftovers) leftover item\(a.leftovers == 1 ? "" : "s") (\(Fmt.bytes(a.leftoverBytes))) go to the \(W.trash). \(W.putBack)"
        }) { a in
            Button("Uninstall", role: .destructive) { Task { await remove(a) } }
        }
        .toolChrome(error: $error, toast: $toast)
        .task { await poll() }
        .refreshable { await load(refresh: true); await poll() }
    }

    private func poll() async {
        await load(refresh: false)
        while loading && !Task.isCancelled { try? await Task.sleep(for: .seconds(1)); await load(refresh: false) }
    }
    private func load(refresh: Bool) async {
        do {
            let d = try await link.call("toolApps", ["refresh": refresh])
            apps = decode(d["apps"] ?? []) ?? []
            loading = (d["loading"] as? Bool) ?? false
        } catch { self.error = error.localizedDescription; loading = false }
    }
    private func remove(_ a: InstalledR) async {
        do {
            _ = try await link.call("uninstallApp", ["path": a.path, "confirm": "REMOVE"])
            apps.removeAll { $0.path == a.path }
            flash($toast, W.pc ? "\(a.name)'s own uninstaller is open on the PC" : "\(a.name) is in the \(W.trash)")
        } catch { self.error = error.localizedDescription }
    }
}

/// The Mac app's own icon, fetched as a thumbnail.
struct AppIconView: View {
    let path: String
    @EnvironmentObject var link: MacLink
    @State private var img: UIImage?
    var body: some View {
        Group {
            if let img { Image(uiImage: img).resizable().modifier(Kept()) } else { Letter((path as NSString).lastPathComponent) }
        }
        .frame(width: 34, height: 34)
        .task(id: path) {
            guard img == nil, let d = try? await link.call("thumb", ["path": path, "size": 96]),
                  let b = d["jpg"] as? String, let data = Data(base64Encoded: b) else { return }
            img = UIImage(data: data)
        }
    }
}

// MARK: - Startup Items

struct StartupR: Decodable, Identifiable, Hashable {
    var id: String; var label: String; var program: String; var scope: String; var kind: String
    var enabled: Bool; var running: Bool; var canToggle: Bool; var vendor: String
}

struct StartupScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var items: [StartupR] = []
    @State private var login: [String] = []
    @State private var removing: String?
    @State private var loaded = false
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Startup Items", sentence: loaded ? login.isEmpty ? "Nothing opens by itself at login." : login.count == 1 ? "1 app opens by itself at login." : "\(login.count) apps open by themselves at login." : nil, help: "What opens at login and what runs in the background. Your own items can be switched off; system ones are shown so you know.") {
            Section {
                if login.isEmpty { Text(loaded ? "None" : "Loading…").foregroundStyle(Color.quiet) }
                ForEach(login, id: \.self) { n in
                    HStack {
                        Label(n, symbol: "power")
                        Spacer()
                        if link.canEdit { Button("Remove") { removing = n }.buttonStyle(.small).type(.subheadline) }
                    }
                }
            } header: { Text("Opens at login").head() } footer: { Text("Removing one only stops it opening by itself. The app stays.").head() }
            ForEach(["You", "All users", "System"], id: \.self) { scope in
                let list = items.filter { $0.scope == scope }
                if !list.isEmpty {
                    Section {
                        ForEach(list) { i in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Circle().fill(i.running ? Color.healthy : Color.quiet.opacity(0.4)).frame(width: 7, height: 7)
                                        Text(i.vendor).type(.subheadline.weight(.semibold))
                                    }
                                    Text(i.label).type(.caption.monospaced()).foregroundStyle(Color.quiet).lineLimit(1)
                                }
                                Spacer()
                                if i.canToggle && link.canEdit {
                                    Toggle(i.vendor, isOn: Binding(get: { i.enabled }, set: { on in Task { await set(i, on) } })).bareToggle()
                                } else {
                                    Text(i.enabled ? "On" : "Off").type(.caption).foregroundStyle(Color.quiet)
                                }
                            }
                        }
                    } header: {
                        Text(scope == "You" ? "Your background items" : scope == "All users" ? "For everyone" : "System services").head()
                    } footer: {
                        if scope != "You" { Text("These need an admin to change. Shown so you know what's running.").head() }
                    }
                }
            }
        }
        .ask({ (n: String) in "Stop \(n) opening at login?" }, about: $removing, message: { _ in "To bring it back, add it again on the \(W.mac), in \(W.pc ? "Settings › Apps › Startup" : "System Settings › General › Login Items")." }) { n in
            Button("Remove") { Task { await removeLogin(n) } }
        }
        .toolChrome(error: $error, toast: $toast)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            let d = try await link.call("toolStartup")
            items = (decode(d["items"] ?? []) ?? [StartupR]()).sorted { $0.vendor.localizedStandardCompare($1.vendor) == .orderedAscending }
            login = d["login"] as? [String] ?? []
            loaded = true
        } catch { self.error = error.localizedDescription }
    }
    private func set(_ i: StartupR, _ on: Bool) async {
        do {
            _ = try await link.call("startupSet", ["id": i.id, "on": on])
            try? await Task.sleep(for: .milliseconds(600))
            await load()
            flash($toast, on ? "Turned on" : "Turned off")
        } catch { self.error = error.localizedDescription }
    }
    private func removeLogin(_ n: String) async {
        do { _ = try await link.call("loginItemRemove", ["name": n]); login.removeAll { $0 == n }; flash($toast, "Removed") }
        catch { self.error = error.localizedDescription }
    }
}

// MARK: - Network by App

struct NetR: Decodable, Identifiable { var name: String; var down: Double; var up: Double; var received: Double; var sent: Double; var id: String { name } }

struct NetworkScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var apps: [NetR] = []
    @State private var available = true
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Network by App", sentence: apps.max { $0.down + $0.up < $1.down + $1.up }.map { $0.down + $0.up < 1 ? "Nothing is using the internet right now." : "\($0.name) is using the internet the most." }, help: "Which apps are downloading (the arrow down) and uploading (the arrow up) right now, updated every 2 seconds.") {
            if !available { Text("This \(W.mac) doesn't have nettop, so per-app traffic isn't available.").foregroundStyle(Color.quiet) }
            let peak = max(apps.map { $0.down + $0.up }.max() ?? 1, 1)
            ForEach(apps) { a in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(a.name).type(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Label(Self.rate(a.down), symbol: "arrow.down").type(.caption.monospacedDigit()).foregroundStyle(Color.quiet).labelStyle(TightLabel())
                        Label(Self.rate(a.up), symbol: "arrow.up").type(.caption.monospacedDigit()).foregroundStyle(Color.quiet).labelStyle(TightLabel())
                    }
                    SizeBar(fraction: (a.down + a.up) / peak)
                    Text("\(Fmt.bytes(a.received)) in · \(Fmt.bytes(a.sent)) out since it started").type(.caption2).foregroundStyle(Color.quiet)
                }
            }
        }
        .toolChrome(error: $error, toast: $toast)
        .task {
            while !Task.isCancelled {
                if let d = try? await link.call("toolNetwork") {
                    available = (d["available"] as? Bool) ?? true
                    apps = decode(d["apps"] ?? []) ?? []
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    static func rate(_ bps: Double) -> String { bps < 1 ? "0" : Fmt.bytes(bps) + "/s" }
}

struct TightLabel: LabelStyle { func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 2) { c.icon; c.title } } }

// MARK: - Servers and Ports

struct ListenerR: Decodable, Identifiable { var pid: Int; var command: String; var app: String; var host: String; var port: Int; var local: Bool; var id: String { "\(pid):\(host):\(port)" } }
struct ContainerR: Decodable, Identifiable { var id: String; var name: String; var image: String; var status: String; var ports: String; var running: Bool }

struct PortsScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var listeners: [ListenerR] = []
    @State private var containers: [ContainerR] = []
    @State private var docker = false
    @State private var stopping: ListenerR?
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Servers and Ports", help: "Things listening for connections on the \(W.mac) (dev servers, databases) and Docker containers. Tap Stop to end one.") {
            Section {
                if listeners.isEmpty { Text("Nothing is listening.").foregroundStyle(Color.quiet) }
                ForEach(listeners.sorted { $0.port < $1.port }) { l in
                    HStack {
                        Text(verbatim: ":\(l.port)").type(.headline.monospacedDigit()).frame(minWidth: 64, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.app).type(.subheadline.weight(.semibold))
                            Text(l.local ? "This \(W.mac) only" : "Open to the network (\(l.host))").type(.caption)
                                .foregroundStyle(l.local ? Color.quiet : Color.amber)
                        }
                        Spacer()
                        if link.canEdit { Button("Stop") { stopping = l }.buttonStyle(.small).type(.subheadline) }
                    }
                }
            } header: { Text("Listening").head() } footer: { Text("Stopping a server ends the app that runs it.").head() }
            if docker {
                Section(header: Text("Docker").head()) {
                    if containers.isEmpty { Text("No containers.").foregroundStyle(Color.quiet) }
                    ForEach(containers) { c in
                        HStack {
                            Circle().fill(c.running ? Color.healthy : Color.quiet.opacity(0.4)).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).type(.subheadline.weight(.semibold))
                                Text(c.image + (c.ports.isEmpty ? "" : " · " + c.ports)).type(.caption).foregroundStyle(Color.quiet).lineLimit(1)
                            }
                            Spacer()
                            if link.canEdit {
                                Menu {
                                    if c.running {
                                        Button("Restart") { Task { await dock(c, "restart") } }
                                        Button("Stop", role: .destructive) { Task { await dock(c, "stop") } }
                                    } else {
                                        Button("Start") { Task { await dock(c, "start") } }
                                    }
                                } label: { Icon("more", label: "More").frame(width: 44, height: 44).contentShape(Rectangle()) }
                            }
                        }
                    }
                }
            }
        }
        .ask({ (l: ListenerR) in "Stop \(l.app) on port \(String(l.port))?" }, about: $stopping, message: { _ in "Unsaved work in that app may be lost." }) { l in
            Button("Stop", role: .destructive) { Task { await kill(l) } }
        }
        .toolChrome(error: $error, toast: $toast)
        .task {
            while !Task.isCancelled {
                if let d = try? await link.call("toolPorts") {
                    listeners = decode(d["listeners"] ?? []) ?? []
                    containers = decode(d["containers"] ?? []) ?? []
                    docker = (d["docker"] as? Bool) ?? false
                }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func kill(_ l: ListenerR) async {
        do { _ = try await link.call("portKill", ["pid": l.pid]); flash($toast, "Stopped \(l.app)") } catch { self.error = error.localizedDescription }
    }
    private func dock(_ c: ContainerR, _ verb: String) async {
        do { _ = try await link.call("docker", ["id": c.id, "verb": verb]); flash($toast, "\(verb.capitalized): \(c.name)") }
        catch { self.error = error.localizedDescription }
    }
}

// MARK: - Health History

struct SampleR: Decodable, Identifiable { var t: Double; var bpm: Double; var cpu: Double; var mem: Double; var health: Double; var top: String?; var id: Double { t } }

struct HistoryScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var hours = 24.0

    /// Times along the bottom: every 4 hours for a day ("4 AM"); the date over the time for 3 days and longer.
    @AxisContentBuilder private var timeAxis: some AxisContent {
        let step = hours <= 24 ? 4 : hours <= 72 ? 12 : hours <= 168 ? 24 : 48
        AxisMarks(values: .stride(by: .hour, count: step)) { v in
            AxisGridLine()
            AxisValueLabel(centered: false) {
                if let d = v.as(Date.self) {
                    if hours <= 24 { Text(d, format: .dateTime.hour()) }
                    else {
                        VStack(spacing: 0) {
                            Text(d, format: .dateTime.month(.abbreviated).day())
                            Text(d, format: .dateTime.hour())
                        }
                    }
                }
            }
        }
    }
    @State private var samples: [SampleR] = []
    @State private var error: String?
    @State private var toast: String?

    private var peak: SampleR? { samples.max { $0.bpm < $1.bpm } }
    private var avg: Double { samples.isEmpty ? 0 : samples.reduce(0) { $0 + $1.bpm } / Double(samples.count) }
    private var calm: Double { samples.isEmpty ? 0 : Double(samples.filter { $0.bpm < 100 }.count) / Double(samples.count) }

    var body: some View {
        Page("Health History", sentence: samples.isEmpty ? nil : calm >= 0.995 ? "Calm the whole time." : "Calm \(Fmt.pct(calm * 100)) of the time.", help: "Your \(W.mac)'s heart rate (how hard it's working) over days, with the busiest moment and what caused it.") {
            Section { Choose("Range", $hours, [("Day", 24.0), ("3 days", 72.0), ("Week", 168.0), ("2 weeks", 336.0)]).clearRow() }
            Section {
                Chart(samples) { s in
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: s.t)), y: .value("bpm", s.bpm))
                        .foregroundStyle(Color.pulse(s.bpm))
                        .interpolationMethod(.monotone)
                    if let p = peak, p.t == s.t {
                        PointMark(x: .value("Time", Date(timeIntervalSince1970: s.t)), y: .value("bpm", s.bpm))
                            .annotation(position: .top) { Text("\(Int(s.bpm))").type(.caption2.weight(.bold)) }
                    }
                }
                .chartYAxisLabel("bpm")
                .chartXAxis { timeAxis }
                .frame(height: 220)
            } header: { Text("Heart rate").head() }
            Section(header: Text("Report card").head()) {
                LabeledContent("Average", value: "\(Int(avg)) bpm")
                LabeledContent("Calm (under 100 bpm)", value: Fmt.pct(calm * 100))
                if let p = peak {
                    LabeledContent("Busiest moment", value: "\(Int(p.bpm)) bpm, " + Date(timeIntervalSince1970: p.t).formatted(date: .abbreviated, time: .shortened))
                    if let top = p.top, !top.isEmpty { LabeledContent("Working hardest then", value: top) }
                }
            }
            Section {
                Chart(samples) { s in
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: s.t)), y: .value("%", s.cpu), series: .value("", "Processor"))
                        .foregroundStyle(Color.phosphor)
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: s.t)), y: .value("%", s.mem), series: .value("", "Memory"))
                        .foregroundStyle(Color.ink).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                .chartXAxis { timeAxis }
                .frame(height: 180)
            } header: { Text("Processor and memory").head() } footer: { Text("The solid line is the processor, and the dashed one is memory, as a percentage.").head() }
        }
        .toolChrome(error: $error, toast: $toast)
        .task(id: hours) {
            do { let d = try await link.call("toolHistory", ["hours": hours]); samples = decode(d["samples"] ?? []) ?? [] }
            catch { self.error = error.localizedDescription }
        }
    }
}

// MARK: - Drive Health

struct DriveR: Decodable, Identifiable {
    var id: String; var name: String; var bus: String; var isInternal: Bool; var ssd: Bool; var size: Double; var smart: String
    var level: String; var summary: String; var notes: [String]
    var trim: String?; var percentUsed: Int?; var hours: Int?; var written: Double?; var temp: Int?; var spare: Int?; var mediaErrors: Int?; var unsafeShutdowns: Int?
    enum CodingKeys: String, CodingKey {
        case id, name, bus, isInternal = "internal", ssd, size, smart, level, summary, notes, trim, percentUsed, hours, written, temp, spare, mediaErrors, unsafeShutdowns
    }
}
struct VolumeR: Decodable, Identifiable { var name: String; var path: String; var format: String; var total: Double; var free: Double; var importantFree: Double; var id: String { path } }

struct DrivesScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var drives: [DriveR] = []
    @State private var volumes: [VolumeR] = []
    @State private var snapshots = 0
    @State private var smartctl = true
    @State private var loading = true
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Drive Health", sentence: drives.first.map { $0.summary.hasSuffix(".") ? $0.summary : $0.summary + "." }, help: "SMART status and wear for each drive, plus free space per volume. Wear and temperature need smartctl on the \(W.mac).") {
            if loading && drives.isEmpty { Waiting("Asking the drives…") }
            ForEach(drives) { d in
                Section {
                    HStack(spacing: 12) {
                        Icon(d.ssd ? "internaldrive.fill" : "externaldrive.fill").type(.title2).foregroundStyle(color(d.level))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name).type(.headline)
                            Text("\(Fmt.bytes(d.size)) · \(d.bus) · \(d.isInternal ? "internal" : "external")").type(.caption).foregroundStyle(Color.quiet)
                        }
                        Spacer()
                        Text(d.summary).type(.subheadline.weight(.semibold)).foregroundStyle(color(d.level)).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("SMART status", value: d.smart)
                    if let v = d.percentUsed { LabeledContent("Wear", value: "\(v)% used") }
                    if let v = d.hours { LabeledContent("Hours in use", value: "\(v.formatted()) h") }
                    if let v = d.written { LabeledContent("Data written", value: Fmt.bytes(v)) }
                    if let v = d.temp { LabeledContent("Temperature", value: "\(v) °C") }
                    if let v = d.spare { LabeledContent("Spare blocks left", value: "\(v)%") }
                    if let v = d.mediaErrors { LabeledContent("Media errors", value: "\(v)") }
                    if let v = d.unsafeShutdowns { LabeledContent("Unsafe shutdowns", value: "\(v)") }
                    if let t = d.trim { LabeledContent("TRIM", value: t) }
                    ForEach(d.notes, id: \.self) { n in Label(n, symbol: "info.circle").type(.caption).foregroundStyle(Color.quiet) }
                }
            }
            if !smartctl && !drives.isEmpty {
                Section { Text("Install smartctl from Triage › Drive Health on the \(W.mac) for wear, hours, and temperature.").type(.footnote).foregroundStyle(Color.quiet) }
            }
            if !volumes.isEmpty {
                Section(header: Text("Volumes").head()) {
                    ForEach(volumes) { v in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(v.name).type(.subheadline.weight(.semibold)); Text(v.format).type(.caption).foregroundStyle(Color.quiet); Spacer()
                                Text("\(Fmt.bytes(v.importantFree)) free").type(.caption.monospacedDigit()) }
                            SizeBar(fraction: v.total > 0 ? (v.total - v.importantFree) / v.total : 0)
                        }
                    }
                    if snapshots > 0 { LabeledContent("Local Time Machine snapshots", value: "\(snapshots)") }
                }
            }
        }
        .toolChrome(error: $error, toast: $toast)
        .task { await load(false) }
        .refreshable { await load(true) }
    }

    private func color(_ level: String) -> Color { level == "good" ? .healthy : level == "critical" ? .coral : level == "watch" ? .amber : .quiet }

    private func load(_ refresh: Bool) async {
        do {
            let d = try await link.call("toolDrives", ["refresh": refresh])
            drives = decode(d["drives"] ?? []) ?? []
            volumes = decode(d["volumes"] ?? []) ?? []
            snapshots = d["snapshots"] as? Int ?? 0
            smartctl = (d["smartctl"] as? Bool) ?? true
        } catch { self.error = error.localizedDescription }
        loading = false
    }
}

// MARK: - Wi-Fi

struct WiFiR: Decodable, Identifiable, Hashable { var ssid: String; var rssi: Int; var secure: Bool; var known: Bool; var channel: String; var bars: Int; var id: String { ssid } }

struct WiFiScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var ssid: String?
    @State private var power = true
    @State private var rssi = 0
    @State private var tx = 0.0
    @State private var ip: String?
    @State private var nets: [WiFiR] = []
    @State private var scanning = false
    @State private var locationAllowed = true
    @State private var joining: WiFiR?
    @State private var password = ""
    @State private var busy: String?
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Wi-Fi", sentence: ssid.map { "On \($0), and the signal is \(rssi > -55 ? "excellent" : rssi > -67 ? "good" : rssi > -75 ? "fair" : "weak")." }, help: "The \(W.mac)'s Wi-Fi: signal, speed, and nearby networks. Tap one to make the \(W.mac) join it.") {
            Section {
                Toggle(isOn: Binding(get: { power }, set: { on in Task { await setPower(on) } })) { Label("Wi-Fi", symbol: "wifi") }
                    .disabled(!link.canEdit)
                if let ssid {
                    LabeledContent("Network", value: ssid)
                    LabeledContent("Signal", value: "\(rssi) dBm · " + (rssi > -55 ? "excellent" : rssi > -67 ? "good" : rssi > -75 ? "fair" : "weak"))
                    LabeledContent("Speed", value: "\(Int(tx)) Mbps")
                    if let ip { LabeledContent("IP address", value: ip) }
                } else if power {
                    Text("Not connected").foregroundStyle(Color.quiet)
                }
            } header: { Text(link.macName).head() }
            if power {
                Section {
                    ForEach(nets) { n in
                        Button { if n.ssid != ssid { if n.secure && !n.known { password = ""; joining = n } else { Task { await join(n, nil) } } } } label: {
                            HStack {
                                Icon(n.bars >= 3 ? "wifi" : n.bars == 2 ? "wifi" : "wifi.exclamationmark")
                                    .symbolVariant(.none).foregroundStyle(n.bars >= 2 ? Color.phosphor : Color.quiet)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(n.ssid).fontWeight(n.ssid == ssid ? .semibold : .regular)
                                    Text([n.channel, n.known ? "saved" : nil].compactMap { $0 }.joined(separator: " · ")).type(.caption).foregroundStyle(Color.quiet)
                                }
                                Spacer()
                                if busy == n.ssid { ProgressView() }
                                else if n.ssid == ssid { Icon("checkmark").foregroundStyle(Color.phosphor) }
                                else if n.secure { Icon("lock.fill").type(.caption).foregroundStyle(Color.quiet) }
                            }
                        }
                        .buttonStyle(.rowPress)
                        .disabled(!link.canEdit)
                    }
                } header: {
                    HStack { Text("Networks nearby").head(); Spacer(); if scanning { ProgressView() } }
                } footer: {
                    if !locationAllowed && nets.isEmpty { Text("Allow Location for Triage on the \(W.mac) (System Settings › Privacy) so \(W.os) shares network names.").head() }
                }
            }
        } items: {
            BarIcon("arrow.clockwise", "Look again") { Task { await load(scan: true) } }
        }
        .ask("Join \(joining?.ssid ?? "")", isPresented: Binding(get: { joining != nil }, set: { if !$0 { joining = nil } })) {
            SecureField("Password", text: $password).askField()
            Button("Join") { if let n = joining { Task { await join(n, password) } } }
        } message: { Text("The \(W.mac) joins this network. If your phone reaches the \(W.mac) over this Wi-Fi, it may drop for a moment.") }
        .toolChrome(error: $error, toast: $toast)
        .task { await load(scan: false); await load(scan: true) }
    }

    private func load(scan: Bool) async {
        if scan { scanning = true }
        do {
            let d = try await link.call("toolWifi", ["scan": scan])
            ssid = d["ssid"] as? String
            power = (d["power"] as? Bool) ?? false
            rssi = d["rssi"] as? Int ?? 0
            tx = d["txRate"] as? Double ?? 0
            ip = d["ip"] as? String
            locationAllowed = (d["locationAllowed"] as? Bool) ?? true
            let n: [WiFiR] = decode(d["networks"] ?? []) ?? []
            if !n.isEmpty || scan { nets = n }
        } catch { self.error = error.localizedDescription }
        scanning = false
    }
    private func setPower(_ on: Bool) async {
        do { _ = try await link.call("wifiPower", ["on": on]); power = on; try? await Task.sleep(for: .seconds(2)); await load(scan: on) }
        catch { self.error = error.localizedDescription }
    }
    private func join(_ n: WiFiR, _ pw: String?) async {
        busy = n.ssid
        do {
            var a: [String: Any] = ["ssid": n.ssid]
            if let pw { a["password"] = pw }
            let d = try await link.call("wifiJoin", a)
            flash($toast, d["message"] as? String ?? "Done")
            await load(scan: false)
        } catch { self.error = error.localizedDescription }
        busy = nil
    }
}

// MARK: - Sound Mixer

struct AudioAppR: Decodable, Identifiable { var id: String; var name: String; var playing: Bool; var level: Double }
struct DeviceR: Decodable, Identifiable, Hashable { var id: Int; var name: String }

struct SoundScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var master = 0.5
    @State private var muted = false
    @State private var output = 0
    @State private var devices: [DeviceR] = []
    @State private var apps: [AudioAppR] = []
    @State private var supported = true
    @State private var problem: String?
    @State private var dragging = false
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Volume", help: "Volume for the whole \(W.mac) and for each app, and which speakers it plays through.") {
            Section {
                HStack(spacing: 12) {
                    Button { Task { await set(["muted": !muted]) } } label: {
                        Icon(muted ? "speaker.slash.fill" : "volume", label: muted ? "Unmute" : "Mute").frame(width: 32, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PlainPress()).foregroundStyle(muted ? Color.coral : Color.phosphor)
                    Slide(name: "Volume", value: $master) { e in dragging = e; if !e { Task { await set(["master": master]) } } }
                    Text(muted ? "Muted" : Fmt.pct(master * 100)).type(.subheadline.monospacedDigit()).foregroundStyle(Color.quiet).frame(minWidth: 46, alignment: .trailing)
                }
                if !devices.isEmpty {
                    Pick("Plays through", Binding(get: { output }, set: { o in output = o; Task { await set(["output": o]) } }), devices.map { ($0.name, $0.id) })
                }
            } header: { Text("\(link.macName) volume").head() }
            Section {
                if !supported { Text("Per-app volume needs \(W.os) 14.2 or later.").foregroundStyle(Color.quiet) }
                if apps.isEmpty && supported { Text("Nothing is playing sound.").foregroundStyle(Color.quiet) }
                ForEach(apps) { a in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle().fill(a.playing ? Color.healthy : Color.quiet.opacity(0.4)).frame(width: 7, height: 7)
                            Text(a.name).type(.subheadline.weight(.semibold))
                            Spacer()
                            Text(Fmt.pct(a.level * 100)).type(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                        }
                        Slide(name: a.name, value: Binding(get: { a.level }, set: { v in if let i = apps.firstIndex(where: { $0.id == a.id }) { apps[i].level = v } })) { e in dragging = e; if !e, let v = apps.first(where: { $0.id == a.id })?.level { Task { await set(["app": a.id, "level": v]) } } }
                    }
                }
                if let problem { Text(problem).type(.footnote).foregroundStyle(Color.amber) }
            } header: { Text("Apps").head() } footer: {
                if !apps.isEmpty { Button("Reset All to 100%") { Task { await set(["reset": true]) } }.buttonStyle(.word) }
            }
        }
        .disabled(!link.canEdit)
        .toolChrome(error: $error, toast: $toast)
        .task {
            while !Task.isCancelled {
                if !dragging, let d = try? await link.call("toolSound") { apply(d) }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func apply(_ d: [String: Any]) {
        master = d["master"] as? Double ?? master
        muted = (d["muted"] as? Bool) ?? false
        output = d["output"] as? Int ?? output
        devices = decode(d["devices"] ?? []) ?? devices
        apps = decode(d["apps"] ?? []) ?? []
        supported = (d["supported"] as? Bool) ?? true
        problem = d["problem"] as? String
    }
    private func set(_ a: [String: Any]) async {
        do { apply(try await link.call("soundSet", a)) } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Tidy Downloads

struct TidyR: Decodable, Identifiable, Hashable { var path: String; var name: String; var size: Double; var kind: String; var added: Double; var source: String?; var flags: [String]; var id: String { path } }

struct TidyScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var items: [TidyR] = []
    @State private var picks: Set<String> = []
    @State private var loading = true
    @State private var error: String?
    @State private var toast: String?

    private var kinds: [String] { Array(Set(items.map(\.kind))).sorted() }

    var body: some View {
        Page("Tidy Downloads", sentence: loading ? nil : items.isEmpty ? "Downloads is already tidy." : items.count == 1 ? "1 download can be sorted." : "\(items.count) downloads can be sorted.", help: "Sorts loose downloads into folders by kind (Images, Documents…). Things in progress or just opened stay unticked.") {
            if loading { Waiting("Looking in Downloads…") }
            ForEach(kinds, id: \.self) { k in
                let list = items.filter { $0.kind == k }
                Section {
                    ForEach(list) { i in
                        TickRow(picks.contains(i.path)) { if picks.contains(i.path) { picks.remove(i.path) } else { picks.insert(i.path) } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(i.name).lineLimit(1)
                                    Text([Fmt.bytes(i.size), "added " + Fmt.date(i.added), i.source].compactMap { $0 }.joined(separator: " · "))
                                        .type(.caption).foregroundStyle(Color.quiet).lineLimit(1)
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("\(k), to Downloads/\(k)").head()
                        Spacer()
                        Button(list.allSatisfy { picks.contains($0.path) } ? "None" : "All") {
                            if list.allSatisfy({ picks.contains($0.path) }) { picks.subtract(list.map(\.path)) } else { picks.formUnion(list.map(\.path)) }
                        }
                        .buttonStyle(.word)
                    }
                }
            }
        } foot: {
            if link.canEdit && !picks.isEmpty {
                Button { Task { await apply() } } label: {
                    Text("Tidy \(picks.count) file\(picks.count == 1 ? "" : "s") into folders")
                }
                .buttonStyle(MainButton())
            }
        }
        .toolChrome(error: $error, toast: $toast)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            let d = try await link.call("toolTidy")
            items = decode(d["items"] ?? []) ?? []
            picks = Set(items.filter { $0.flags.isEmpty }.map(\.path))   // flagged ones (in progress, opened recently) stay unticked
        } catch { self.error = error.localizedDescription }
        loading = false
    }
    private func apply() async {
        do {
            let d = try await link.call("tidyApply", ["paths": Array(picks)])
            flash($toast, "Tidied \(d["moved"] as? Int ?? 0) files into folders")
            await load()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Folder Autopilot

struct RuleR: Decodable, Identifiable { var id: String; var name: String; var enabled: Bool; var sentence: String; var action: String; var lastCount: Int; var waiting: Int; var lastRun: Double? }

struct AutopilotScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var rules: [RuleR] = []
    @State private var loaded = false
    @State private var running: RuleR?
    private var sentence: String? {
        let n = rules.filter(\.enabled).count
        return rules.isEmpty ? nil : n == 1 ? "1 rule is on." : "\(n) rules are on."
    }
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Folder Autopilot", sentence: sentence, help: "Rules that keep folders tidy on their own, every 15 minutes. Make rules on the \(W.mac); switch them on and run them here.") {
            if loaded && rules.isEmpty {
                Text("No rules yet. Make them in Triage › Folder Autopilot on the \(W.mac); they run every 15 minutes.").foregroundStyle(Color.quiet)
            }
            ForEach(rules) { r in
                Section {
                    Toggle(isOn: Binding(get: { r.enabled }, set: { on in Task { await set(r, on) } })) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.name).type(.headline)
                            Text(r.sentence).type(.subheadline).foregroundStyle(Color.quiet)
                        }
                    }
                    .disabled(!link.canEdit)
                    HStack {
                        Text(!r.enabled ? "Off" : r.waiting == 0 ? "Nothing waiting" : "\(r.waiting) file\(r.waiting == 1 ? "" : "s") waiting").type(.caption)
                        if let t = r.lastRun { Text("· last ran \(Fmt.date(t)) (\(r.lastCount))").type(.caption).foregroundStyle(Color.quiet) }
                        Spacer()
                        if link.canEdit {
                            Button("Run Now") { running = r }.buttonStyle(.small).type(.subheadline).disabled(r.waiting == 0 || !r.enabled)
                        }
                    }
                }
            }
        }
        .ask({ (r: RuleR) in "Run “\(r.name)” now?" }, about: $running, message: { $0.sentence }) { r in
            Button(r.action == "trash" ? "Move \(r.waiting) to the \(W.trash)" : "Run on \(r.waiting) File\(r.waiting == 1 ? "" : "s")", role: r.action == "trash" ? .destructive : nil) { Task { await run(r) } }
        }
        .toolChrome(error: $error, toast: $toast)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do { let d = try await link.call("toolRules"); rules = decode(d["rules"] ?? []) ?? [] } catch { self.error = error.localizedDescription }
        loaded = true
    }
    private func set(_ r: RuleR, _ on: Bool) async {
        do { let d = try await link.call("ruleSet", ["id": r.id, "enabled": on]); rules = decode(d["rules"] ?? []) ?? rules }
        catch { self.error = error.localizedDescription }
    }
    private func run(_ r: RuleR) async {
        do {
            let d = try await link.call("ruleRun", ["id": r.id])
            flash($toast, "Moved \(d["moved"] as? Int ?? 0) files")
            await load()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Converter

struct ConvTarget: Hashable { var ext: String; var label: String }
struct RenameRow: Hashable { var path: String; var name: String; var clash: Bool }

struct ConverterScreen: View {
    @EnvironmentObject var link: MacLink
    @State var files: [FileEntry] = []           // a file sent here from Files is already picked
    @State private var targets: [ConvTarget] = []
    @State private var to = ""
    @State private var quality = 0.85
    @State private var picking = false
    @State private var running = false
    @State private var progress = 0.0
    @State private var outputs: [String] = []
    @State private var failed: [String] = []
    @State private var error: String?
    @State private var toast: String?

    private var hasImages: Bool { ["jpg", "heic", "jp2", "mp4", "mov", "m4v", "gif"].contains(to) }

    var body: some View {
        Page("Converter", help: "Converts images, PDFs, documents, audio, video, and data files. The new files land next to the originals.") {
            Section {
                Button { picking = true } label: { GoRow(icon: "add", title: files.isEmpty ? "Choose files on \(link.macName)" : "Change files") }.buttonStyle(.rowPress)
                ForEach(files) { f in
                    let drop: () -> Void = { files.removeAll { $0.path == f.path }; Task { await loadTargets() } }
                    HStack { Label(f.name, symbol: f.symbol).lineLimit(1); Spacer(minLength: 4); Button { drop() } label: { Icon("close", label: "Take \(f.name) off").type(.footnote).foregroundStyle(Color.quiet).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(PlainPress()).padding(-10) }
                        .swipes([SwipeAct(title: "Remove", icon: "close") { drop() }])
                }
            } header: { Text("Files").head() } footer: {
                Text("Images, PDFs, documents (Word, RTF, HTML, Markdown), audio, video, and data (CSV, TSV, JSON). The new files land next to the originals.").head()
            }
            if !targets.isEmpty {
                Section(header: Text("Convert to").head()) {
                    Pick("Format", $to, targets.map { ($0.label, $0.ext) })
                    if hasImages {
                        VStack(alignment: .leading) {
                            Text("Quality \(Int(quality * 100))%").type(.subheadline)
                            Slide(name: "Quality", value: $quality, range: 0.3...1)
                        }
                    }
                }
                Section {
                    Button { Task { await convert() } } label: {
                        HStack { Text(running ? "Converting…" : "Convert \(files.count) file\(files.count == 1 ? "" : "s")").fontWeight(.semibold); Spacer(); if running { ProgressView(value: progress).frame(width: 90) } }
                    }
                    .disabled(running || to.isEmpty || !link.canEdit)
                }
            }
            if !outputs.isEmpty {
                Section(header: Text("Made").head()) { ForEach(outputs, id: \.self) { Label(name($0), symbol: "checkmark.circle.fill").foregroundStyle(Color.healthy) } }
            }
            if !failed.isEmpty {
                Section(header: Text("Didn't work").head()) { ForEach(failed, id: \.self) { Text($0).type(.caption).foregroundStyle(Color.coral) } }
            }
        }
        .task { if !files.isEmpty && targets.isEmpty { await loadTargets() } }
        .skinSheet(isPresented: $picking) {
            MacFilePicker(title: "Files to convert") { picked in files = picked; outputs = []; failed = []; Task { await loadTargets() } }
        }
        .toolChrome(error: $error, toast: $toast)
    }

    private func loadTargets() async {
        targets = []; to = ""
        guard !files.isEmpty else { return }
        do {
            let d = try await link.call("convertTargets", ["paths": files.map(\.path)])
            targets = ((d["targets"] as? [[String: String]]) ?? []).compactMap { t in t["ext"].map { ConvTarget(ext: $0, label: t["label"] ?? $0) } }
            to = targets.first?.ext ?? ""
        } catch { self.error = error.localizedDescription }
    }

    private func convert() async {
        running = true; progress = 0; outputs = []; failed = []
        do {
            let d = try await link.call("convert", ["paths": files.map(\.path), "to": to, "quality": quality])
            guard let job = d["job"] as? String else { throw LinkError("The \(W.mac) didn't start the job") }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(600))
                let s = try await link.call("jobState", ["job": job])
                progress = Double(s["finished"] as? Int ?? 0) / Double(max(s["total"] as? Int ?? 1, 1))
                outputs = s["outputs"] as? [String] ?? []
                failed = s["failed"] as? [String] ?? []
                if (s["running"] as? Bool) != true { break }
            }
            flash($toast, "Converted \(outputs.count) file\(outputs.count == 1 ? "" : "s")")
        } catch { self.error = error.localizedDescription }
        running = false
    }
}

// MARK: - Batch Rename

struct RenameScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var files: [FileEntry] = []
    @State private var pattern = "{name}"
    @State private var find = ""
    @State private var replace = ""
    @State private var regex = false
    @State private var caseMode = "keep"
    @State private var start = 1
    @State private var pad = 2
    @State private var preview: [RenameRow] = []
    @State private var picking = false
    @State private var sure = false
    @State private var ordering = false
    @State private var error: String?
    @State private var toast: String?

    private var key: String { [pattern, find, replace, "\(regex)", caseMode, "\(start)", "\(pad)", files.map(\.path).joined()].joined(separator: "|") }

    var body: some View {
        Page("Batch Rename", help: "Renames many files at once. {name} keeps the old name, {n} numbers them, {date} adds the date. Red means that name is taken.") {
            Section {
                Button { picking = true } label: { GoRow(icon: "add", title: files.isEmpty ? "Choose files on \(link.macName)" : "Change the \(files.count) files") }.buttonStyle(.rowPress)
            }
            if !files.isEmpty {
                Section {
                    TextField("Pattern", text: $pattern).textInputAutocapitalization(.never).autocorrectionDisabled().fielded()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(["{name}", "{n}", "{date}", "{created}", "{folder}"], id: \.self) { t in
                                Button(t) { pattern += t }.buttonStyle(.small)
                            }
                        }
                    }
                    Steps("Numbers start at \(start)", $start, in: 0...9999)
                    Steps("Digits: \(pad)", $pad, in: 1...6)
                } header: { Text("New name").head() } footer: { Text("{n} numbers the files in the order shown. {date} is the date modified.").head() }
                Section(header: Text("Find and replace").head()) {
                    TextField("Find", text: $find).textInputAutocapitalization(.never).autocorrectionDisabled().fielded()
                    TextField("Replace with", text: $replace).textInputAutocapitalization(.never).autocorrectionDisabled().fielded()
                    Toggle("Regular expression", isOn: $regex)
                    Pick("Letters", $caseMode, [("Keep", "keep"), ("lowercase", "lower"), ("UPPERCASE", "upper"), ("Title Case", "title"), ("kebab-case", "kebab")])
                }
                Section(header: Text("Preview").head()) {
                    ForEach(preview, id: \.path) { p in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name(p.path)).type(.caption).foregroundStyle(Color.quiet).strikethrough(name(p.path) != p.name)
                                Text(p.name).type(.subheadline).foregroundStyle(p.clash ? Color.coral : Color.ink)
                            }
                            if ordering {
                                Spacer(minLength: 4)
                                BarIcon("up", "Move \(name(p.path)) up") { move(p.path, -1) }
                                BarIcon("arrow.down", "Move \(name(p.path)) down") { move(p.path, 1) }
                            }
                        }
                        .draggable(p.path)
                        .dropDestination(for: String.self) { d, _ in drop(d.first, on: p.path) }
                    }
                }
            }
        } items: {
            if !files.isEmpty { Button(ordering ? "Done" : "Reorder") { withAnimation { ordering.toggle() } }.buttonStyle(.word).padding(.trailing, 12) }
        } foot: {
            if link.canEdit && !files.isEmpty {
                let clashes = preview.filter(\.clash).count
                Button { sure = true } label: {
                    Text(clashes > 0 ? "Rename (\(clashes) clash\(clashes == 1 ? "" : "es") skipped)" : "Rename \(files.count) files")
                }
                .buttonStyle(MainButton())
            }
        }
        .skinSheet(isPresented: $picking) { MacFilePicker(title: "Files to rename") { files = $0 } }
        .ask("Rename \(preview.filter { !$0.clash && name($0.path) != $0.name }.count) files?", isPresented: $sure) {
            Button("Rename") { Task { await apply() } }
        } message: { Text(preview.first { !$0.clash && name($0.path) != $0.name }.map { "“\(name($0.path))” becomes “\($0.name)”, and so on." } ?? "Nothing would change: every name stays the same.") }
        .toolChrome(error: $error, toast: $toast)
        .task(id: key) {
            try? await Task.sleep(for: .milliseconds(250))     // let typing settle
            await load(apply: false)
        }
    }

    private func move(_ path: String, _ by: Int) {
        guard let i = files.firstIndex(where: { $0.path == path }), files.indices.contains(i + by) else { return }
        withAnimation { files.swapAt(i, i + by) }
    }
    private func drop(_ path: String?, on target: String) -> Bool {
        guard let path, path != target, let from = files.firstIndex(where: { $0.path == path }), let to = files.firstIndex(where: { $0.path == target }) else { return false }
        withAnimation { let f = files.remove(at: from); files.insert(f, at: to) }
        return true
    }

    private var args: [String: Any] {
        ["paths": files.map(\.path), "pattern": pattern, "find": find, "replace": replace, "regex": regex, "case": caseMode, "start": start, "pad": pad]
    }

    private func load(apply: Bool) async {
        guard !files.isEmpty else { preview = []; return }
        if let d = try? await link.call("renamePreview", args), let p = d["preview"] as? [[String: Any]] {
            preview = p.map { RenameRow(path: $0["path"] as? String ?? "", name: $0["name"] as? String ?? "", clash: ($0["clash"] as? Bool) ?? false) }
        }
    }

    private func apply() async {
        do {
            let d = try await link.call("batchRename", args)
            let n = d["renamed"] as? Int ?? 0
            let skipped = (d["skipped"] as? [String]) ?? []
            flash($toast, "Renamed \(n)" + (skipped.isEmpty ? "" : ", skipped \(skipped.count)"))
            files = []; preview = []
        } catch { self.error = error.localizedDescription }
    }
}
