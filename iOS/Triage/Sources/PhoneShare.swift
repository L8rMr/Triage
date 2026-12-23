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

    /// Opens every picked folder for as long as the app runs. One that was deleted, or is on a drive that's gone, waits.
    private func open() {
        var r = [PhoneDrive.Root(key: "Triage", url: Self.own, symbol: "folder")]
        for (i, f) in folders.enumerated() {
            var old = false
            guard let u = try? URL(resolvingBookmarkData: f.mark, bookmarkDataIsStale: &old), u.startAccessingSecurityScopedResource() else { continue }
            if old, let m = try? u.bookmarkData() { folders[i].mark = m }
            r.append(.init(key: f.name, url: u, symbol: "folder.badge.person.crop"))
        }
        drive.roots = r
        UserDefaults.standard.set(try? JSONEncoder().encode(folders), forKey: "phone.folders")
    }

    func add(_ u: URL) {
        let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
        guard let m = try? u.bookmarkData() else { return }
        let taken = Set(folders.map(\.name) + ["Triage", "Photos", "Trash"]), base = u.lastPathComponent.replacingOccurrences(of: "/", with: "-")
        var n = base, i = 2; while taken.contains(n) { n = "\(base) \(i)"; i += 1 }
        folders.append(Folder(name: n, mark: m)); open()
    }

    func remove(_ name: String) { folders.removeAll { $0.name == name }; open() }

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
            .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(on ? .phosphor : .secondary).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Photos, picked folders, clean-up, and who may look.
struct PhoneSections: View {
    @ObservedObject private var phone = PhoneShare.shared
    @State private var picking = false
    var body: some View {
        Section {
            if !phone.photosAllowed { Button { Task { await phone.askForPhotos() } } label: { Label("Show Photos and Videos Here", systemImage: "photo.on.rectangle") } }
            Button { picking = true } label: { Label("Add a Folder…", systemImage: "folder.badge.plus") }
                .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { if case .success(let u) = $0 { phone.add(u) } }
            ForEach(phone.folders) { f in
                HStack { Text(f.name); Spacer(); Button("Remove") { phone.remove(f.name) }.font(.footnote).buttonStyle(.borderless) }
            }
        } header: { Text("What Triage can see") } footer: {
            Text("Apple lets apps see Photos and the folders you pick: anything in iCloud Drive, On My iPhone, or a connected drive. Removing one here deletes nothing.")
        }
        Section("Clean up") {
            NavigationLink { DuplicatesScreen().environmentObject(MacLink.phone) } label: { Label("Duplicates", systemImage: "doc.on.doc") }
            NavigationLink { ForgottenScreen().environmentObject(MacLink.phone) } label: { Label("Forgotten Files", systemImage: "clock.arrow.circlepath") }
        }
        Section {
            ForEach([(Sharing.off, "Off", "Computers can't see this iPhone's files."), (.look, "Look and copy", "See this iPhone in Files on your Mac or PC, and copy from it."), (.full, "Look and change", "Also add, move, rename, and throw away.")], id: \.0) { s, t, d in
                Button { phone.set(s) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text(t).foregroundStyle(Color.primary); Text(d).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if phone.sharing == s { Image(systemName: "checkmark").foregroundStyle(Color.phosphor).fontWeight(.semibold) }
                    }
                }
                .accessibilityAddTraits(phone.sharing == s ? .isSelected : [])
            }
        } header: { Text("From your computers") } footer: {
            Text("Only computers paired with this iPhone, over the same encrypted connection, and only while Triage is open here. iOS always asks you before a computer deletes a photo.")
        }
    }
}
