import SwiftUI
import UniformTypeIdentifiers

/// A paired phone in Files: browse, ask in plain words, copy both ways, clean up duplicates. Every question goes to the
/// phone, which answers (or says no) itself. The PC: Windows/Triage.App/Pages/PhonePane.cs.
struct PhonePane: View {
    let id: String
    @ObservedObject private var all = PhoneFiles.shared
    @StateObject private var m = PhonePaneModel()
    @State private var asking = ""
    @State private var renaming: PhoneFile?
    @State private var making = false
    @State private var name = ""
    @State private var over = false
    private var phone: PhoneFiles.Phone? { all.phones.first { $0.id == id } }

    var body: some View {
        Group {
            if let phone {
                if phone.sharing == "off" {
                    middle("lock", "\(phone.name) isn't sharing its files", "It's your phone's choice, so it's switched on there: open Triage on the phone, then Files › This phone › From your computers.")
                } else { files(phone) }
            } else {
                middle("iphone", "This phone isn't connected", "Open Triage on the phone and it shows up here. Its files can only be seen while Triage is open on it.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: "\(id)\(phone?.sharing != "off" && phone != nil)") { if let phone, phone.sharing != "off" { await m.start(phone) } }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Rename") { if let f = renaming, name != f.name { m.change("rename", ["path": f.path, "name": name]) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("New Folder", isPresented: $making) {
            TextField("Name", text: $name)
            Button("Create") { m.change("mkdir", ["dir": m.dir, "name": name]) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func middle(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(.secondary)
            Text(title).font(.ui(size: 16, weight: .semibold))
            if !text.isEmpty { Text(text).font(.ui(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(30)
    }

    private func files(_ phone: PhoneFiles.Phone) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { m.goBack() } label: { Image(systemName: "chevron.left") }.disabled(!m.canGoBack).iconHelp("Back")
                Button { m.up() } label: { Image(systemName: "arrow.up") }.disabled(m.dir == phone.home && m.asked == nil && !m.dupes).iconHelp("Enclosing folder")
                Text(m.dupes ? "Duplicates" : m.asked.map { "“\($0)”" } ?? (m.dir == phone.home ? phone.name : (m.dir as NSString).lastPathComponent)).font(.ui(size: 15, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                TextField("Ask: largest videos", text: $asking).textFieldStyle(.roundedBorder).frame(width: 190).onSubmit { m.search(asking) }
                if phone.canChange && !m.isPhotos { Button { name = "New Folder"; making = true } label: { Image(systemName: "folder.badge.plus") }.iconHelp("New folder") }
                Button { Task { await m.load() } } label: { Image(systemName: "arrow.clockwise") }.iconHelp("Refresh")
                Button("Find Duplicates") { m.findDuplicates() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(m.places) { p in
                        Button { m.go(p.path) } label: { Label(p.name, systemImage: p.symbol) }
                            .buttonStyle(.bordered).controlSize(.small).tint(p.path == m.dir && m.asked == nil && !m.dupes ? Theme.accent : nil)
                    }
                }
            }
            Group { if m.dupes { copies(phone) } else { listing(phone) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(over ? Theme.accent : Theme.stroke, lineWidth: over ? 2 : 1))
                .dropDestination(for: URL.self) { urls, _ in m.send(urls); return true } isTargeted: { over = $0 }
            footer(phone)
        }
        .padding(12)
    }

    @ViewBuilder private func listing(_ phone: PhoneFiles.Phone) -> some View {
        if let e = m.error {
            VStack(spacing: 10) { middle("lock", "Couldn't open this", e).frame(maxHeight: 200); Button("Try Again") { Task { await m.load() } } }
        } else if m.shown.isEmpty { middle("folder", m.loading ? "Loading…" : m.asked != nil ? "Nothing matched" : "This folder is empty", "") }
        else {
            Table(m.shown, selection: $m.picked, sortOrder: $m.order) {
                TableColumn("Name", value: \.name) { f in Label { Text(f.name).lineLimit(1) } icon: { Image(systemName: f.symbol).foregroundStyle(f.dir ? Theme.accent : .secondary) } }
                TableColumn("Date Modified", value: \.modified) { f in Text(f.modified, format: .dateTime.year().month().day().hour().minute()).foregroundStyle(.secondary) }.width(150)
                TableColumn("Size", value: \.size) { f in Text(f.dir ? "--" : Fmt.bytes(f.size)).foregroundStyle(.secondary) }.width(80)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                let sel = m.items.filter { ids.contains($0.path) }
                if sel.count == 1 { Button("Open") { m.open(sel[0]) } }
                if sel.contains(where: { !$0.dir }) { Button("Copy to Downloads") { m.copy(sel, to: Places.downloads) }; Button("Copy to…") { choose(sel) } }
                if m.asked != nil, sel.count == 1 { Button("Show in Folder") { m.go((sel[0].path as NSString).deletingLastPathComponent) } }
                if phone.canChange, sel.contains(where: \.trashable) {
                    if sel.count == 1, !m.isPhotos { Button("Rename") { name = sel[0].name; renaming = sel[0] } }
                    Divider()
                    Button(m.trashWord) { m.trash(sel) }
                }
            } primaryAction: { ids in if let f = m.items.first(where: { ids.contains($0.path) }) { m.open(f) } }
        }
    }

    private func choose(_ f: [PhoneFile]) {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = "Copy Here"
        if p.runModal() == .OK, let u = p.url { m.copy(f, to: u) }
    }

    @ViewBuilder private func footer(_ phone: PhoneFiles.Phone) -> some View {
        let sel = m.items.filter { m.picked.contains($0.path) }
        HStack(spacing: 8) {
            if let b = m.busy {
                VStack(alignment: .leading, spacing: 4) { Text(b).font(.ui(size: 12)).lineLimit(1); ProgressView(value: m.progress) }
                Button("Stop") { m.stop() }
            } else if m.dupes {
                Text(m.scanning ? m.status : "\(Fmt.bytes(m.groups.flatMap { $0 }.filter { m.extra.contains($0.path) }.reduce(0) { $0 + $1.size })) to free. Only files that match byte for byte are shown.").font(.ui(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button("Move \(m.extra.count) cop\(m.extra.count == 1 ? "y" : "ies") to the Phone's Trash") { m.trashCopies() }.disabled(m.extra.isEmpty || !phone.canChange)
            } else {
                Text(m.loading ? "Loading…" : sel.isEmpty ? "\(m.items.count) item\(m.items.count == 1 ? "" : "s")" + (phone.canChange ? " · drop files here to send them" : " · look only") : "\(sel.count) of \(m.items.count) selected · \(Fmt.bytes(sel.reduce(0) { $0 + $1.size }))")
                    .font(.ui(size: 11)).foregroundStyle(.secondary)
                Spacer()
                if sel.contains(where: { !$0.dir }) {
                    Button("Copy to…") { choose(sel) }
                    Button("Copy to Downloads") { m.copy(sel, to: Places.downloads) }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .frame(minHeight: 28)
    }

    @ViewBuilder private func copies(_ phone: PhoneFiles.Phone) -> some View {
        if m.scanning { middle("doc.on.doc", "Looking for duplicates…", m.status) }
        else if m.groups.isEmpty { middle("doc.on.doc", "No duplicates", "Every file over 100 KB on the phone is one of a kind.") }
        else {
            List(Array(m.groups.enumerated()), id: \.offset) { _, g in
                Section("\(g[0].name) · \(Fmt.bytes(g[0].size)) × \(g.count)") {
                    ForEach(g) { f in
                        Toggle(isOn: Binding(get: { m.extra.contains(f.path) }, set: { if $0 { m.extra.insert(f.path) } else { m.extra.remove(f.path) } })) {
                            Text(f.path.replacingOccurrences(of: phone.home + "/", with: "") + "  ·  " + f.modified.formatted(date: .abbreviated, time: .omitted)).font(.ui(size: 12)).foregroundStyle(.secondary)
                        }
                        .help("Ticked copies go to the phone's Trash")
                    }
                }
            }
        }
    }
}

struct PhoneFile: Identifiable, Equatable {
    let path: String, name: String, dir: Bool, size: Int64, modified: Date, trashable: Bool
    var id: String { path }
    init(_ o: [String: Any]) {
        path = o["path"] as? String ?? ""; name = o["name"] as? String ?? (path as NSString).lastPathComponent
        dir = o["dir"] as? Bool ?? false; size = (o["size"] as? NSNumber)?.int64Value ?? 0
        modified = Date(timeIntervalSince1970: (o["modified"] as? NSNumber)?.doubleValue ?? 0); trashable = o["trashable"] as? Bool ?? false
    }
    var symbol: String { dir ? "folder.fill" : FileKind.of((name as NSString).pathExtension).symbol }
}

@MainActor final class PhonePaneModel: ObservableObject {
    struct Place: Identifiable { let name: String, path: String, symbol: String; var id: String { path } }
    @Published var places: [Place] = []
    @Published var items: [PhoneFile] = []
    @Published var picked = Set<String>()
    @Published var order: [KeyPathComparator<PhoneFile>] = [KeyPathComparator(\.name, comparator: .localizedStandard)] { didSet { ordered = true } }
    private var ordered = false
    @Published var dir = ""
    @Published var asked: String?
    @Published var error: String?
    @Published var loading = false
    @Published var busy: String?
    @Published var progress = 0.0
    @Published var dupes = false
    @Published var groups: [[PhoneFile]] = []
    @Published var extra = Set<String>()
    @Published var scanning = false
    @Published var status = ""
    private var back: [String] = [], phone: PhoneFiles.Phone?, job: Task<Void, Never>?

    var canGoBack: Bool { dupes || asked != nil || !back.isEmpty }
    /// The iPhone's photo library: Apple keeps its names and its own Recently Deleted.
    var isPhotos: Bool { phone?.android == false && dir.hasPrefix("/Photos") }
    var trashWord: String { isPhotos ? "Delete From Photos (asks on the phone)" : "Move to the Phone's Trash" }
    var shown: [PhoneFile] {
        if asked != nil && !ordered { return items }       // an answer comes in its own order
        let s = items.sorted(using: order)
        return order.first?.keyPath == \PhoneFile.name ? s.filter(\.dir) + s.filter { !$0.dir } : s
    }

    private func call(_ op: String, _ a: [String: Any] = [:]) async throws -> [String: Any] { try await PhoneFiles.shared.ask(phone?.id ?? "", op, a) }
    private func words(_ e: Error) -> String { (e as? RemoteError)?.message ?? e.localizedDescription }
    private func say(_ s: String) { UndoCenter.shared.show(s) }

    func start(_ p: PhoneFiles.Phone) async {
        phone = p; if dir.isEmpty { dir = p.home }
        places = ((try? await call("favorites"))?["places"] as? [[String: Any]] ?? []).map { Place(name: $0["name"] as? String ?? "", path: $0["path"] as? String ?? "", symbol: $0["symbol"] as? String ?? "folder") }
        await load()
    }

    func load() async {
        loading = true; error = nil; picked = []; ordered = false
        let d = dir, q = asked
        do {
            let r = q == nil ? try await call("list", ["path": d]) : try await call("search", ["q": q!, "limit": 300])
            guard d == dir, q == asked else { return }
            items = ((r["entries"] ?? r["hits"]) as? [[String: Any]] ?? []).map(PhoneFile.init)
        } catch { if d == dir && q == asked { self.error = words(error); items = [] } }
        loading = false
    }
    private func reload() { Task { await load() } }

    func go(_ to: String) { if asked == nil && !dupes { back.append(dir) }; dupes = false; asked = nil; dir = to; reload() }
    func goBack() { if dupes || asked != nil { dupes = false; asked = nil } else if let b = back.popLast() { dir = b }; reload() }
    func up() { let p = (dir as NSString).deletingLastPathComponent; if dupes || asked != nil || dir == phone?.home || p.isEmpty { goBack() } else { go(p) } }
    func search(_ q: String) { let t = q.trimmingCharacters(in: .whitespaces); if !t.isEmpty { asked = t; dupes = false; reload() } }
    func stop() { job?.cancel() }

    private func run(_ what: @escaping () async throws -> Void) {
        guard busy == nil else { return }
        job = Task { do { try await what() } catch is CancellationError { say("Stopped") } catch { say(words(error)) }; busy = nil; job = nil }
    }
    private func step(_ s: String) -> (Double) -> Void { busy = s; progress = 0; return { p in Task { @MainActor in self.progress = p } } }

    func copy(_ files: [PhoneFile], to dir: URL) {
        guard Pro.allow("Remote files"), let phone else { return }
        let want = files.filter { !$0.dir }
        guard !want.isEmpty else { say("Pick files to copy. Folders can't be copied whole yet."); return }
        run {
            var last: URL?
            for (i, f) in want.enumerated() { last = try await PhoneFiles.shared.pull(phone.id, path: f.path, name: f.name, to: dir, progress: self.step("Copying \(f.name) (\(i + 1) of \(want.count))")) }
            self.say("Copied \(want.count) item\(want.count == 1 ? "" : "s") to \(dir.lastPathComponent)")
            if want.count == 1, let last { NSWorkspace.shared.activateFileViewerSelecting([last]) }
        }
    }

    func send(_ urls: [URL]) {
        guard Pro.allow("Remote files"), let phone, mayChange() else { return }
        let want = urls.filter { !FS.isFolder($0) }, to = asked == nil && !dupes ? dir : phone.android ? phone.home + "/Download" : phone.home
        guard !want.isEmpty else { say("Folders can't be sent whole yet. Drop the files inside."); return }
        run {
            for (i, u) in want.enumerated() { try await PhoneFiles.shared.send(phone.id, file: u, to: to, progress: self.step("Sending \(u.lastPathComponent) (\(i + 1) of \(want.count))")) }
            self.say("Sent \(want.count) item\(want.count == 1 ? "" : "s") to \(phone.name)"); await self.load()
        }
    }

    func open(_ f: PhoneFile) {
        if f.dir { go(f.path); return }
        guard Pro.allow("Remote files"), let phone else { return }
        run {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("Triage phone/\(UUID().uuidString.prefix(8))")
            let u = try await PhoneFiles.shared.pull(phone.id, path: f.path, name: f.name, to: tmp, progress: self.step("Opening \(f.name)"))
            // something that runs is shown, never started, just because it was double-clicked on a phone
            let t = UTType(filenameExtension: u.pathExtension) ?? .data
            if t.conforms(to: .executable) || t.conforms(to: .script) || t.conforms(to: .application) || t.conforms(to: .diskImage) || ["pkg", "mpkg", "command", "terminal", "webloc", "jar"].contains(u.pathExtension.lowercased()) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            else { NSWorkspace.shared.open(u) }
        }
    }

    private func mayChange() -> Bool {
        if PhoneFiles.shared.phones.first(where: { $0.id == phone?.id })?.canChange == true { return true }
        say("\(phone?.name ?? "The phone") only lets computers look. Change it in Triage on the phone: Files › This phone."); return false
    }

    func change(_ op: String, _ a: [String: Any]) {
        guard Pro.allow("Remote files"), mayChange() else { return }
        run { _ = try await self.call(op, a); await self.load() }
    }

    func trash(_ f: [PhoneFile]) {
        let want = f.filter(\.trashable).map(\.path)
        guard !want.isEmpty, Pro.allow("Remote files"), mayChange() else { return }
        let photos = isPhotos
        run {
            let n = (try await PhoneFiles.shared.ask(self.phone?.id ?? "", "trash", ["paths": want], seconds: 120)["trashed"] as? [Any])?.count ?? 0
            self.say(photos ? "Deleted \(n). They're in Recently Deleted in Photos for 30 days." : "Moved \(n) item\(n == 1 ? "" : "s") to the phone's Trash. They stay there for 30 days."); await self.load()
        }
    }

    func findDuplicates() {
        guard Pro.allow("Duplicate Finder") else { return }
        dupes = true; asked = nil; scanning = true; groups = []; extra = []; status = ""
        Task {
            do {
                var d = try await call("toolScan", ["kind": "dupes", "action": "start", "minMB": 0.1])
                while dupes {
                    status = d["status"] as? String ?? ""
                    if d["running"] as? Bool != true {
                        groups = (d["groups"] as? [[[String: Any]]] ?? []).map { $0.map(PhoneFile.init) }
                        for g in groups { extra.formUnion(g.sorted { $0.modified < $1.modified }.dropFirst().map(\.path)) }      // the oldest stays
                        break
                    }
                    try await Task.sleep(nanoseconds: 800_000_000); d = try await call("toolScan", ["kind": "dupes", "action": "state"])
                }
            } catch { say(words(error)) }
            scanning = false
        }
    }

    func trashCopies() {
        guard Pro.allow("Remote files"), mayChange() else { return }
        // one of every file always stays, whatever was ticked
        guard !groups.contains(where: { $0.allSatisfy { extra.contains($0.path) } }) else { say("Leave at least one copy of every file unticked."); return }
        let want = Array(extra)
        run {
            let gone = Set(try await PhoneFiles.shared.ask(self.phone?.id ?? "", "trash", ["paths": want], seconds: 120)["trashed"] as? [String] ?? [])
            self.groups = self.groups.map { $0.filter { !gone.contains($0.path) } }.filter { $0.count > 1 }; self.extra.subtract(gone)
            self.say("Moved \(gone.count) cop\(gone.count == 1 ? "y" : "ies") to the phone's Trash. They stay there for 30 days.")
        }
    }
}
