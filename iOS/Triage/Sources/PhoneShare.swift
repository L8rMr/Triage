import Photos
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// What a paired computer may do with this iPhone's files. Off until the person turns it on, here on the phone.
enum Sharing: String, CaseIterable {
    case off, look, full
    /// Whether a computer asking for this gets an answer.
    func allows(_ op: String) -> Bool { self != .off && (PhoneDrive.read.contains(op) || (self == .full && PhoneDrive.write.contains(op))) }
}

/// This iPhone's files: Photos, the folders the person picked, and Triage's own. Answers the Files screens here, and the
/// computers it's paired with.
final class PhoneShare: ObservableObject {
    static let shared = PhoneShare()
    private static let q = DispatchQueue(label: "triage.phone-files", qos: .userInitiated, attributes: .concurrent)

    @Published private(set) var sharing = Sharing(rawValue: UserDefaults.standard.string(forKey: "phone.sharing") ?? "") ?? .off
    @Published private(set) var photosAllowed = PhotoShelf.allowed
    @Published private(set) var folders: [Folder] = []
    struct Folder: Codable, Identifiable { let name: String; var mark: Data; var id: String { name } }

    let drive: PhoneDrive
    private let photos = PhotoShelf()
    /// Triage's own folder, which the Files app shows under On My iPhone.
    static let own = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    private init() {
        let bin = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Phone Trash", isDirectory: true)
        drive = PhoneDrive(roots: [], bin: bin)
        drive.thumbs = Self.thumb
        if PhotoShelf.allowed { drive.photos = photos }
        folders = (UserDefaults.standard.data(forKey: "phone.folders")).flatMap { try? JSONDecoder().decode([Folder].self, from: $0) } ?? []
        open()
        Self.q.async { PhotoShelf.sweep(); self.drive.sweep() }
    }

    /// The picked folders that are open now, and whether iOS has to be told when Triage is done with one.
    private var using: [String: (url: URL, scoped: Bool)] = [:]

    /// Opens every picked folder for as long as the app runs. One that was deleted, or is on a drive that's gone, waits.
    private func open() {
        var r = [PhoneDrive.Root(key: "Triage", url: Self.own, symbol: "folder")], keep: [Folder] = []
        for var f in folders {
            if using[f.name] == nil {
                var old = false
                guard let u = try? URL(resolvingBookmarkData: f.mark, bookmarkDataIsStale: &old) else { keep.append(f); continue }
                let scoped = u.startAccessingSecurityScopedResource()
                guard FileManager.default.isReadableFile(atPath: u.path) else { if scoped { u.stopAccessingSecurityScopedResource() }; keep.append(f); continue }
                if old, let m = try? u.bookmarkData() { f.mark = m }
                using[f.name] = (u, scoped)
            }
            guard let u = using[f.name]?.url else { continue }
            // 1.1.14 let the same folder be added twice: the second one goes
            if r.contains(where: { PhoneDrive.samePlace($0.url, u) }) { continue }
            r.append(.init(key: f.name, url: u, symbol: "folder.badge.person.crop")); keep.append(f)
        }
        drive.roots = r
        for (n, x) in using where !keep.contains(where: { $0.name == n }) { if x.scoped { x.url.stopAccessingSecurityScopedResource() }; using[n] = nil }
        folders = keep
        UserDefaults.standard.set(try? JSONEncoder().encode(keep), forKey: "phone.folders")
    }

    /// Adds a folder the person picked. If it isn't added, says why.
    @discardableResult func add(_ u: URL) -> String? {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        if let r = drive.roots.first(where: { PhoneDrive.samePlace($0.url, u) }) { return "“\(r.key)” is already here." }
        guard let m = try? u.bookmarkData() else { return "Triage couldn't open that folder. Try picking it again." }
        let taken = Set(folders.map(\.name) + ["Triage", "Photos", "Trash"]), base = u.lastPathComponent.replacingOccurrences(of: "/", with: "-")
        var n = base, i = 2; while taken.contains(n) { n = "\(base) \(i)"; i += 1 }
        folders.append(Folder(name: n, mark: m)); open()
        return nil
    }

    /// Takes a folder off the list. Its files stay where they are.
    func remove(_ name: String) { folders.removeAll { $0.name == name }; open() }
    /// The picked folder a place is, if it's one: those can be taken off the list.
    func picked(_ path: String) -> Folder? { folders.first { "/" + $0.name == path } }

    @MainActor func askForPhotos() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        recheck()
        if !photosAllowed, let u = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(u) }
    }
    func recheck() { let now = PhotoShelf.allowed; drive.photos = now ? photos : nil; if photosAllowed != now { photosAllowed = now } }

    // MARK: Asking and answering

    func ask(_ op: String, _ a: [String: Any]) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { c in
            Self.q.async { do { c.resume(returning: try self.drive.answer(op, a)) } catch { c.resume(throwing: LinkError(error.localizedDescription)) } }
        }
    }

    /// A file as something Quick Look and Share can open: where it is, or fetched out of Photos.
    func file(_ path: String) async throws -> URL {
        try await withCheckedThrowingContinuation { c in
            Self.q.async { do { c.resume(returning: PhoneDrive.inPhotos(path) ? try self.photos.file(path) : try self.drive.at(path)) } catch { c.resume(throwing: LinkError(error.localizedDescription)) } }
        }
    }

    func set(_ s: Sharing) {
        sharing = s; UserDefaults.standard.set(s.rawValue, forKey: "phone.sharing")
        for l in Links.shared.all where l.phase == .ready { tell(l) }
    }

    /// Lets a computer know whether this phone's files are there to be asked for. Older computers don't have the question.
    func tell(_ l: MacLink) { if l.ops.contains("phoneFiles") { l.send("phoneFiles", ["sharing": sharing.rawValue, "home": "/"]) } }

    func answer(_ l: MacLink, _ b: [String: Any]) {
        guard let id = b["id"] as? String, let op = b["op"] as? String else { return }
        let now = sharing
        Self.q.async {
            var say: [String: Any] = ["id": id]
            do {
                guard now.allows(op) else { throw PhoneRefusal(now == .look ? "This iPhone only lets computers look. Change it in Triage on the phone: Files › This iPhone." : "This iPhone isn't sharing its files. Turn it on in Triage on the phone: Files › This iPhone.") }
                say["data"] = try self.drive.answer(op, b["args"] as? [String: Any] ?? [:]); say["ok"] = true
            } catch { say["ok"] = false; say["error"] = error.localizedDescription }
            l.send("phoneAnswer", say)
        }
    }

    private static func thumb(_ u: URL, _ size: Int) -> Data? {
        let r = QLThumbnailGenerator.Request(fileAt: u, size: CGSize(width: size, height: size), scale: 1, representationTypes: .thumbnail), done = DispatchSemaphore(value: 0)
        var d: Data?
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { t, _ in d = t?.uiImage.jpegData(compressionQuality: 0.8); done.signal() }
        return done.wait(timeout: .now() + 10) == .success ? d : nil
    }
}

// MARK: - The bits of Files only the phone has

/// This iPhone or any connected computer, one tap apart.
struct WhoseFiles: View {
    @Binding var phone: Bool
    @ObservedObject private var links = Links.shared
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("This iPhone", "iphone", phone) { phone = true }
                ForEach(links.live, id: \.macName) { l in chip(l.macName, l.isPC ? "pc" : "laptopcomputer", !phone && l === links.active) { phone = false; links.select(l) } }
            }
        }
        .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)).listRowSeparator(.hidden)
    }
    private func chip(_ t: String, _ s: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { tap() } } label: { Label(t, systemImage: s).font(.subheadline.weight(on ? .semibold : .regular)) }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(on ? .phosphor : Color.quiet).accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension View {
    /// Swipe left or long-press to take a picked folder off the list. Nothing for places that always stay.
    @ViewBuilder func removable(_ f: PhoneShare.Folder?) -> some View {
        if let f {
            swipeActions(edge: .trailing) { Button("Remove", role: .destructive) { withAnimation { PhoneShare.shared.remove(f.name) } } }
                .contextMenu { Button("Remove From Triage", systemImage: "minus.circle", role: .destructive) { withAnimation { PhoneShare.shared.remove(f.name) } } }
        } else { self }
    }
}

/// Photos, picked folders, clean-up, and who may look.
struct PhoneSections: View {
    @ObservedObject private var phone = PhoneShare.shared
    @State private var picking = false
    @State private var why: String?
    var body: some View {
        Section {
            if !phone.photosAllowed { Button { Task { await phone.askForPhotos() } } label: { Label("Show Photos and Videos Here", systemImage: "photo.on.rectangle") } }
            Button { picking = true } label: { Label("Add a Folder…", systemImage: "folder.badge.plus") }
                .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { if case .success(let u) = $0 { why = phone.add(u) } }
                .alert(why ?? "", isPresented: Binding(get: { why != nil }, set: { if !$0 { why = nil } })) { Button("OK") {} }
            ForEach(phone.folders) { f in
                HStack { Text(f.name); Spacer(); Button("Remove", role: .destructive) { withAnimation { phone.remove(f.name) } }.buttonStyle(.borderless).accessibilityLabel("Remove \(f.name)") }
                    .removable(f)
            }
        } header: { Text("What Triage can see").head() } footer: {
            Text("Apple lets apps see Photos and the folders you pick: anything in iCloud Drive, On My iPhone, or a connected drive. To take a folder off the list, tap Remove or swipe it left. Its files stay where they are.").head()
        }
        Section(header: Text("Clean up").head()) {
            NavigationLink { DuplicatesScreen().environmentObject(MacLink.phone) } label: { Label("Duplicates", systemImage: "doc.on.doc") }
            NavigationLink { ForgottenScreen().environmentObject(MacLink.phone) } label: { Label("Forgotten Files", systemImage: "clock.arrow.circlepath") }
        }
        Section {
            ForEach([(Sharing.off, "Off", "Computers can't see this iPhone's files."), (.look, "Look and copy", "See this iPhone in Files on your Mac or PC, and copy from it."), (.full, "Look and change", "Also add, move, rename, and throw away.")], id: \.0) { s, t, d in
                Button { phone.set(s) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text(t).foregroundStyle(Color.primary); Text(d).font(.caption).foregroundStyle(Color.quiet) }
                        Spacer()
                        if phone.sharing == s { Image(systemName: "checkmark").foregroundStyle(Color.phosphor).fontWeight(.semibold) }
                    }
                }
                .accessibilityAddTraits(phone.sharing == s ? .isSelected : [])
            }
        } header: { Text("From your computers").head() } footer: {
            Text("Only computers paired with this iPhone, over the same encrypted connection, and only while Triage is open here. iOS always asks you before a computer deletes a photo.").head()
        }
    }
}
