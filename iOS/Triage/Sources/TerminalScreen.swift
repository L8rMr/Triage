import SwiftUI
import UIKit
import CryptoKit
import LocalAuthentication

// Pocket Terminal: the computer's command line. The computer decides whether this phone may (Settings › Phone there),
// and asks for a signature from a key only your face, finger, or passcode can use, every time this page opens.

/// This phone's key for one computer. It lives in the Secure Enclave and never leaves it.
enum TermKey {
    private static func name(_ mac: String) -> String { "terminal.key." + mac }
    static func key(for mac: String, _ c: LAContext) throws -> SecureEnclave.P256.Signing.PrivateKey {
        if let d = UserDefaults.standard.data(forKey: name(mac)), let k = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: d, authenticationContext: c) { return k }
        guard let ac = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, [.privateKeyUsage, .userPresence], nil) else { throw LinkError("This phone couldn't make a key") }
        let k = try SecureEnclave.P256.Signing.PrivateKey(compactRepresentable: true, accessControl: ac, authenticationContext: c)
        UserDefaults.standard.set(k.dataRepresentation, forKey: name(mac))      // only this phone's Secure Enclave can read it
        return k
    }
    /// Asks for your face, then signs. Off the main thread: it waits for you.
    @MainActor static func sign(_ mac: String, _ ask: @escaping (String) async throws -> (nonce: String, phone: String)) async throws -> String {
        guard AppLock.method != nil else { throw LinkError("Terminal needs a passcode on this phone. Set one in the Settings app first.") }
        guard SecureEnclave.isAvailable else { throw LinkError("This device can't keep a key safe enough for Terminal") }
        let c = LAContext(); c.localizedReason = "Open the terminal"
        let k = try key(for: mac, c), q = try await ask(k.publicKey.x963Representation.base64EncodedString())
        return try await Task.detached { try k.signature(for: Data("triage-terminal-v1|\(q.phone)|\(q.nonce)".utf8)).derRepresentation.base64EncodedString() }.value
    }
}

struct TermR: Decodable, Identifiable, Hashable { var id: String, name: String, kind: String, began: Double, code: Int? }
struct TermShellR: Decodable, Identifiable { var id: String, name: String }
struct TermBoxR: Decodable, Identifiable { var id: String, name: String, image: String, status: String, running: Bool, project: String }
struct TermProjectR: Decodable, Identifiable { var name: String, status: String, files: [String]; var id: String { name } }

struct TerminalScreen: View {
    /// For pictures: straight into one.
    var start: String?
    @EnvironmentObject var link: MacLink
    @Environment(\.scenePhase) private var phase
    private enum Now { case looking, off, locked, open }
    @State private var now = Now.looking
    @State private var terminals: [TermR] = []
    @State private var shells: [TermShellR] = []
    @State private var docker = false
    @State private var dockerUp = true
    @State private var looked = false
    @State private var boxes: [TermBoxR] = []
    @State private var projects: [TermProjectR] = []
    @State private var going: TermRun?
    @State private var asking = false
    @State private var down: TermProjectR?
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        Page("Terminal", sentence: now == .open ? nil : now == .off ? "Terminal is off." : now == .locked ? "Terminal is locked." : nil,
             help: "\(Computers.display(link.macName))'s command line. Whatever you start keeps running when you leave, until you close it. Logs and Compose are here too if it has Docker.") {
            switch now {
            case .looking: Waiting("Checking…")
            case .off:
                Section {
                    Text("Turn it on on the \(W.mac) first: Triage › Settings › Phone › Terminal, next to this phone's name. It's off until you do, because whoever opens it can do anything you can do there.").fixedSize(horizontal: false, vertical: true)
                }
            case .locked:
                Section {
                    Text("Your \(W.mac) wants to know it's you every time.").foregroundStyle(Color.quiet)
                    Button(asking ? "Waiting…" : "Unlock with \(AppLock.method ?? "your passcode")") { Task { await unlock() } }.buttonStyle(MainButton()).disabled(asking)
                }
            case .open: open
            }
        }
        .toolChrome(error: $error, toast: $toast)
        .ask({ (p: TermProjectR) in "Take \(p.name) down?" }, about: $down, message: { _ in "Its containers stop and are removed. What they keep in volumes stays." }) { p in
            Button("Take Down", role: .destructive) { compose(p, "down") }
        }
        .fullScreenCover(item: $going, onDismiss: { Task { await home() } }) { r in TerminalView(run: r, link: link).modifier(Dressed()) }
        .task {
            await look(first: true)
            if let start, going == nil { if start == "shell", let t = terminals.first { going = TermRun(t, fresh: false) } else { self.start(["kind": start, "container": "a1"]) } }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(now == .open ? 5 : 3)); if Task.isCancelled { break }
                if now == .off || now == .looking { await look(first: false) } else if now == .open, going == nil { await home() }
            }
        }
        .onChange(of: phase) { _, p in
            // out of the app: locked, there and here. Coming back asks again.
            if p == .background, now == .open { going?.stop(); lock() } else if p == .active, now == .locked, !asking, link.phase == .ready { Task { await unlock() } }
        }
        .onDisappear { if going == nil { lock() } }
    }

    @ViewBuilder private var open: some View {
        if !terminals.isEmpty {
            Section(header: Text("Open now").head()) {
                ForEach(terminals) { t in
                    HStack(spacing: 8) {
                        Button { going = TermRun(t, fresh: false) } label: { GoRow(icon: "terminal", title: t.name, detail: t.code == nil ? "Running since \(Date(timeIntervalSince1970: t.began).formatted(date: .omitted, time: .shortened))" : t.code == 0 ? "Finished" : "Stopped with code \(t.code!)") }.buttonStyle(RowPress())
                        Button("Close") { Task { await close(t) } }.buttonStyle(.small)
                    }
                }
            }
        }
        Section(header: Text("Open a new one").head()) {
            ForEach(shells) { s in Button { start(["kind": "shell", "shell": s.id]) } label: { GoRow(icon: "terminal", title: s.name) }.buttonStyle(RowPress()) }
        }
        if docker {
            if looked && !dockerUp { Section(header: Text("Docker").head()) { Text("Docker isn't running on the \(W.mac).").foregroundStyle(Color.quiet) } }
            else if !looked { Section(header: Text("Docker").head()) { Waiting("Looking for containers…") } }
            else {
                Section(header: Text("Containers").head()) {
                    if boxes.isEmpty { Text("No containers.").foregroundStyle(Color.quiet) }
                    ForEach(boxes) { c in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Circle().fill(c.running ? Color.healthy : Color.quiet.opacity(0.4)).frame(width: 8, height: 8).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) { Text(c.name).type(.subheadline.weight(.semibold)); Text(c.status).type(.caption).foregroundStyle(Color.quiet) }
                            }
                            .accessibilityElement(children: .combine)
                            HStack(spacing: 10) {
                                Button("Logs") { start(["kind": "logs", "container": c.id]) }.buttonStyle(.small).accessibilityLabel("\(c.name) logs")
                                if c.running { Button("Open a Shell") { start(["kind": "exec", "container": c.id]) }.buttonStyle(.small).accessibilityLabel("Open a shell in \(c.name)") }
                            }
                        }
                    }
                }
                if !projects.isEmpty {
                    Section(header: Text("Compose").head()) {
                        ForEach(projects) { p in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) { Text(p.name).type(.subheadline.weight(.semibold)); Text(p.status).type(.caption).foregroundStyle(Color.quiet) }.accessibilityElement(children: .combine)
                                Spacer(minLength: 8)
                                Button("Logs") { compose(p, "logs") }.buttonStyle(.small).accessibilityLabel("\(p.name) logs")
                                Menu {
                                    Button("Up") { compose(p, "up") }
                                    Button("Restart") { compose(p, "restart") }
                                    Button("Pull") { compose(p, "pull") }
                                    Button("Stop") { compose(p, "stop") }
                                    Button("Down…", role: .destructive) { down = p }
                                } label: { Icon("more", label: "More for \(p.name)").frame(width: 44, height: 44).contentShape(Rectangle()) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func ask(_ what: String, _ a: [String: Any] = [:]) async throws -> [String: Any] {
        do { return try await link.call("toolTerm", a.merging(["do": what]) { $1 }) }
        catch { if error.localizedDescription == "Terminal is locked" { now = .locked }; throw error }
    }
    private func look(first: Bool) async {
        do {
            let d = try await ask("state")
            guard d["on"] as? Bool == true else { now = .off; return }
            if d["open"] as? Bool == true { now = .open; await home() } else { now = .locked; await unlock() }
        } catch { if first, !Task.isCancelled { self.error = error.localizedDescription } }
    }
    private func unlock() async {
        guard !asking else { return }
        asking = true; defer { asking = false }
        do {
            let sig = try await TermKey.sign(link.macID ?? link.macName) { pub in
                let q = try await link.call("toolTerm", ["do": "ask", "key": pub])
                return (q["nonce"] as? String ?? "", q["phone"] as? String ?? "")
            }
            take(try await link.call("toolTerm", ["do": "unlock", "sig": sig])); now = .open
            await boxesNow()
        } catch let e as LAError where [.userCancel, .appCancel, .systemCancel].contains(e.code) {
        } catch { if (error as NSError).code != LAError.userCancel.rawValue || (error as NSError).domain == "TriageRemote" { self.error = error.localizedDescription } }
    }
    private func lock() { if now == .open { now = .locked }; terminals = []; boxes = []; projects = []; looked = false; let l = link; Task { _ = try? await l.call("toolTerm", ["do": "lock"]) } }
    private func take(_ d: [String: Any]) {
        terminals = decode(d["terminals"] ?? []) ?? []; shells = decode(d["shells"] ?? []) ?? []; docker = d["docker"] as? Bool ?? false
    }
    private func home() async { if let d = try? await ask("home") { take(d); await boxesNow() } }
    private func boxesNow() async {
        guard docker, let d = try? await ask("docker") else { return }
        dockerUp = d["running"] as? Bool ?? false; boxes = decode(d["containers"] ?? []) ?? []; projects = decode(d["projects"] ?? []) ?? []; looked = true
    }
    private func close(_ t: TermR) async { terminals.removeAll { $0.id == t.id }; _ = try? await ask("close", ["id": t.id]) }
    private func compose(_ p: TermProjectR, _ verb: String) { start(["kind": "compose", "project": p.name, "verb": verb]) }
    private func start(_ a: [String: Any]) {
        Task {
            let s = TermLook.fits(UIScreen.main.bounds.size)
            do { if let t: TermR = decode(try await ask("open", a.merging(["cols": s.cols, "rows": s.rows]) { $1 })) { going = TermRun(t, fresh: true) } }
            catch { self.error = error.localizedDescription }
        }
    }
}

// MARK: - One terminal, on this phone

@MainActor final class TermRun: ObservableObject, Identifiable {
    let t: TermR; nonisolated let id: String
    let vt: Vt
    @Published private(set) var beat = 0          // something changed: draw again
    @Published private(set) var code: Int?
    @Published private(set) var trouble: String?
    private weak var link: MacLink?
    private var at = 0, quiet: Int?, loop: Task<Void, Never>?
    private var typed = Data(), sending = false
    private var size: (Int, Int)?

    /// `fresh`: just opened from here. Picking one up again replays what it said, and questions in there were answered long ago.
    init(_ t: TermR, fresh: Bool) {
        self.t = t; id = t.id; quiet = fresh ? 0 : nil
        let s = TermLook.fits(UIScreen.main.bounds.size); vt = Vt(cols: s.cols, rows: s.rows); size = fresh ? s : nil
    }
    func begin(_ l: MacLink) {
        link = l; guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled { guard let self else { return }; if await !self.read() { return } }
        }
    }
    func stop() { loop?.cancel(); loop = nil }

    private func read() async -> Bool {
        guard let link else { return false }
        do {
            let d = try await link.call("toolTerm", ["do": "read", "id": id, "from": at, "wait": 10.0], timeout: 30)
            if Task.isCancelled { return false }
            trouble = nil
            let from = d["from"] as? Int ?? at, to = d["to"] as? Int ?? at, end = d["end"] as? Int ?? to
            if quiet == nil { quiet = end }
            if from > at, at > 0 { vt.feed(Data("\u{1b}c".utf8)) }          // some of it is gone: start clean
            if let b = (d["data"] as? String).flatMap({ Data(base64Encoded: $0) }), !b.isEmpty {
                vt.feed(b)
                if !vt.replies.isEmpty { if from >= quiet ?? 0 { send(Data(vt.replies.utf8)) }; vt.replies = "" }
                beat += 1
            }
            at = to
            if link.isDemo { try? await Task.sleep(for: .milliseconds(150)) }
            if let c = d["code"] as? Int { code = c; return false }
            return true
        } catch {
            if Task.isCancelled { return false }
            let m = error.localizedDescription
            if m == "Terminal is locked" || m == "That terminal has closed" { trouble = m; return false }
            trouble = "Reconnecting…"; try? await Task.sleep(for: .seconds(1)); return true
        }
    }

    /// One message at a time, so letters can't overtake each other; what's typed meanwhile goes together in the next.
    func send(_ d: Data) { guard code == nil else { return }; typed.append(d); push() }
    private func push() {
        guard !sending, !typed.isEmpty, let link else { return }
        sending = true; let d = typed; typed = Data()
        Task {
            do { _ = try await link.call("toolTerm", ["do": "write", "id": id, "data": d.base64EncodedString()]) } catch { trouble = "That didn't get through. Try again." }
            sending = false; push()
        }
    }
    func fit(_ cols: Int, _ rows: Int) {
        if vt.cols != cols || vt.rows != rows { vt.resize(cols, rows); beat += 1 }
        guard size == nil || size! != (cols, rows) else { return }
        size = (cols, rows)
        Task { try? await Task.sleep(for: .milliseconds(120)); guard size! == (cols, rows), let link else { return }; _ = try? await link.call("toolTerm", ["do": "size", "id": id, "cols": cols, "rows": rows]) }
    }
    func paste(_ s: String) {
        let t = s.replacingOccurrences(of: "\r\n", with: "\r").replacingOccurrences(of: "\n", with: "\r").replacingOccurrences(of: "\u{1b}", with: "")
        send(Data((vt.bracketed ? "\u{1b}[200~\(t)\u{1b}[201~" : t).utf8))
    }
}

/// Letters, colors, and how many fit.
enum TermLook {
    static var points: CGFloat { get { let v = UserDefaults.standard.double(forKey: "terminal.size"); return v > 0 ? v : 12 } set { UserDefaults.standard.set(Double(min(24, max(7, newValue))), forKey: "terminal.size") } }
    static func font(_ size: CGFloat, bold: Bool = false, italic: Bool = false) -> UIFont {
        let f = UIFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
        return italic ? f.fontDescriptor.withSymbolicTraits(bold ? [.traitItalic, .traitBold] : .traitItalic).map { UIFont(descriptor: $0, size: size) } ?? f : f
    }
    static func cell(_ size: CGFloat) -> CGSize {
        let f = font(size), w = ("0" as NSString).size(withAttributes: [.font: f]).width
        return CGSize(width: w, height: ceil(f.lineHeight * 1.06))
    }
    static func fits(_ s: CGSize) -> (cols: Int, rows: Int) { let c = cell(points); return (max(20, Int((s.width - 12) / c.width)), max(5, Int((s.height - 160) / c.height))) }

    struct Colors { var page: Int, ink: Int, cursor: Int, sixteen: [Int], ownInk = false }
    /// The screen of its time: a glass tube in green, a console window, black on white, or a plain dark one.
    static func colors(_ theme: String) -> Colors {
        let modern = [0x1D2226, 0xF07178, 0x8FD18A, 0xE6C27A, 0x7DB4F5, 0xD39CF0, 0x73CFD0, 0xD5DADD, 0x6B757C, 0xFF9AA0, 0xB2EBAD, 0xFFE0A3, 0xA9CEFF, 0xE8C2FF, 0xA5ECEC, 0xFFFFFF]
        let dos = [0x000000, 0xCD3131, 0x00A800, 0xA87C00, 0x3B6FE0, 0xB050B0, 0x00A8A8, 0xC0C0C0, 0x808080, 0xFF6060, 0x55FF55, 0xFFFF55, 0x7C9CFF, 0xFF70FF, 0x55FFFF, 0xFFFFFF]
        switch theme {
        case "phosphor": return Colors(page: 0x04120A, ink: 0x5FE08A, cursor: 0xA8FFC4, sixteen: [0x04120A, 0x4FC878, 0x7CFFA6, 0x8CF0AE, 0x4CBF72, 0x66D98E, 0x74EBA0, 0xA8FFC4, 0x3A8F58, 0x8CFFB4, 0xA8FFC4, 0xC2FFD6, 0x7CF0A2, 0x9CFFC0, 0xB0FFCC, 0xE0FFEA])
        case "mac1bit": return Colors(page: 0xFFFFFF, ink: 0x000000, cursor: 0x000000, sixteen: Array(repeating: 0x000000, count: 16), ownInk: true)
        case "win95", "xp": return Colors(page: 0x000000, ink: 0xC0C0C0, cursor: 0xC0C0C0, sixteen: dos)
        case "win11": return Colors(page: 0x0C0C0C, ink: 0xCCCCCC, cursor: 0xFFFFFF, sixteen: [0x0C0C0C, 0xE74856, 0x16C60C, 0xC19C00, 0x3B78FF, 0xB4009E, 0x3A96DD, 0xCCCCCC, 0x767676, 0xF0707C, 0x4FE047, 0xF9F1A5, 0x7AA2FF, 0xD65CC6, 0x61D6D6, 0xF2F2F2])
        case "gnome": return Colors(page: 0x300A24, ink: 0xEEEEEC, cursor: 0xFFFFFF, sixteen: [0x2E3436, 0xEF5350, 0x6FC01A, 0xC4A000, 0x6A9BE0, 0xA97BB0, 0x1FB5B8, 0xD3D7CF, 0x8A8D88, 0xFF6E6E, 0x8AE234, 0xFCE94F, 0x8FB6EA, 0xC9A0CE, 0x34E2E2, 0xEEEEEC])
        default: return Colors(page: 0x101417, ink: 0xE4E8EA, cursor: 0x4ED6A4, sixteen: modern)
        }
    }
    /// The 256 colors: these sixteen, a 6 by 6 by 6 cube, and grays.
    static func rgb(_ c: Int32, _ p: Colors) -> Int {
        if c >= VtRow.rgb { return Int(c & 0xFFFFFF) }
        if c < 16 { return p.sixteen[Int(c)] }
        if c >= 232 { let g = 8 + Int(c - 232) * 10; return g << 16 | g << 8 | g }
        let n = Int(c) - 16, v = [0, 95, 135, 175, 215, 255]; return v[n / 36] << 16 | v[n / 6 % 6] << 8 | v[n % 6]
    }
}

/// The grid itself: draws the letters, takes the keyboard, scrolls back.
final class TermGrid: UIView, UIKeyInput, UIGestureRecognizerDelegate {
    weak var run: TermRun?
    var colors = TermLook.colors("") { didSet { backgroundColor = Self.ui(colors.page); setNeedsDisplay() } }
    var held: () -> Bool = { false }          // Control is waiting for its letter
    var used: () -> Void = {}
    var copy: () -> Void = {}
    private var back = 0                      // rows scrolled up from the end
    private var size = TermLook.points, cell = TermLook.cell(TermLook.points)
    private var pastWas = 0, slid: CGFloat = 0, pinch: CGFloat = 0
    private var fonts: [UInt8: UIFont] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .redraw; isOpaque = true; inputAssistantItem.leadingBarButtonGroups = []; inputAssistantItem.trailingBarButtonGroups = []
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
        let p = UIPanGestureRecognizer(target: self, action: #selector(pan)); p.maximumNumberOfTouches = 1; p.allowedScrollTypesMask = .all; addGestureRecognizer(p)
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(zoom)))
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(long)))
        isAccessibilityElement = true; accessibilityLabel = "Terminal"; accessibilityTraits = [.updatesFrequently, .allowsDirectInteraction]
    }
    required init?(coder: NSCoder) { fatalError() }
    static func ui(_ c: Int) -> UIColor { UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1) }

    override var canBecomeFirstResponder: Bool { true }
    var hasText: Bool { true }
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var inlinePredictionType: UITextInlinePredictionType = .no
    var keyboardType: UIKeyboardType = .asciiCapable
    var keyboardAppearance: UIKeyboardAppearance { colors.page == 0xFFFFFF ? .light : .dark }

    override func layoutSubviews() { super.layoutSubviews(); refit() }
    private func refit() {
        guard bounds.width > 40, bounds.height > 0 else { return }
        run?.fit(max(10, Int((bounds.width - 12) / cell.width)), max(2, Int((bounds.height - 6) / cell.height)))
        setNeedsDisplay()
    }
    /// New words arrived. Reading further up stays where it is.
    func heard() {
        guard let vt = run?.vt else { return }
        if back > 0 { back = min(vt.past.count, back + max(0, vt.past.count - pastWas)) }
        pastWas = vt.past.count; setNeedsDisplay()
    }
    func bottom() { if back != 0 { back = 0; setNeedsDisplay() } }

    // MARK: Drawing

    private func font(_ fl: UInt8) -> UIFont {
        let k = fl & (VtRow.bold | VtRow.italic); if let f = fonts[k] { return f }
        let f = TermLook.font(size, bold: k & VtRow.bold != 0, italic: k & VtRow.italic != 0); fonts[k] = f; return f
    }
    override func draw(_ rect: CGRect) {
        guard let vt = run?.vt, let g = UIGraphicsGetCurrentContext() else { return }
        Self.ui(colors.page).setFill(); g.fill(rect)
        let n = vt.past.count, first = n - back, base = font(0), lift = (cell.height - base.lineHeight) / 2
        for r in 0..<vt.rows {
            let i = first + r; guard i >= 0 else { continue }
            let row = i < n ? vt.past[i] : i - n < vt.rows ? vt.screen[i - n] : VtRow(0), top = 3 + CGFloat(r) * cell.height
            let here = back == 0 && vt.cursorShown && r == vt.y ? vt.x : -1
            var c = 0; let many = min(row.cells.count, vt.cols)
            while c < many {
                // as far as the look stays the same, and every letter is one cell wide
                let a = row.cells[c]; var e = c + 1
                if c != here { while e < many, e != here, row.cells[e].fg == a.fg, row.cells[e].bg == a.bg, row.cells[e].fl == a.fl, simple(a.ch), simple(row.cells[e].ch) { e += 1 } }
                if e < many, row.cells[e].ch == VtRow.tail { e += 1 }
                paint(g, vt, row.cells[c..<e], CGRect(x: 6 + CGFloat(c) * cell.width, y: top, width: CGFloat(e - c) * cell.width, height: cell.height), lift, c == here)
                c = e
            }
            if here >= many { Self.ui(colors.cursor).setFill(); g.fill(CGRect(x: 6 + CGFloat(here) * cell.width, y: top, width: cell.width, height: cell.height)) }
        }
        if back > 0 { let h = bounds.height * CGFloat(vt.rows) / CGFloat(n + vt.rows), y = (bounds.height - h) * CGFloat(first) / CGFloat(max(1, n)); Self.ui(colors.ink).withAlphaComponent(0.5).setFill(); UIBezierPath(roundedRect: CGRect(x: bounds.width - 4, y: y, width: 3, height: max(24, h)), cornerRadius: 1.5).fill() }
    }
    private func simple(_ c: Int32) -> Bool { c >= 32 && c < 127 }
    private func paint(_ g: CGContext, _ vt: Vt, _ cells: ArraySlice<VtRow.Cell>, _ box: CGRect, _ lift: CGFloat, _ cursor: Bool) {
        let a = cells.first!
        var fg = a.fg, bg = a.bg
        if a.fl & VtRow.bold != 0, fg >= 0, fg < 8 { fg += 8 }
        var ink = fg == -1 ? colors.ink : TermLook.rgb(fg, colors), page = bg == -1 ? colors.page : TermLook.rgb(bg, colors)
        if colors.ownInk { ink = colors.ink; if bg != -1 { page = 0xD0D0D0 } }       // one bit of color: a shade behind it is all there is
        if a.fl & VtRow.inverse != 0 { swap(&ink, &page) }
        if cursor { page = colors.cursor; ink = colors.page }
        bg = page == colors.page ? -1 : 0
        if bg != -1 || cursor { Self.ui(page).setFill(); g.fill(box) }
        guard a.fl & VtRow.hidden == 0 else { return }
        var s = ""; for c in cells { s += vt.text(c.ch) }
        if s.allSatisfy({ $0 == " " }) && a.fl & (VtRow.line | VtRow.strike) == 0 { return }
        var at: [NSAttributedString.Key: Any] = [.font: font(a.fl), .foregroundColor: Self.ui(ink).withAlphaComponent(a.fl & VtRow.dim != 0 && !colors.ownInk ? 0.6 : 1), .ligature: 0]
        if a.fl & VtRow.line != 0 { at[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if a.fl & VtRow.strike != 0 { at[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if let c = a.ch as Int32?, c >= 0x2580, c <= 0x259f || (c >= 0x2500 && c <= 0x257f), cells.count == 1, block(g, c, box, Self.ui(ink)) { return }
        (s as NSString).draw(at: CGPoint(x: box.minX, y: box.minY + lift), withAttributes: at)
    }
    /// Lines and blocks are drawn to the edges of their cells, so boxes and bars have no gaps.
    private func block(_ g: CGContext, _ c: Int32, _ b: CGRect, _ ink: UIColor) -> Bool {
        ink.setFill()
        func part(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { g.fill(CGRect(x: b.minX + b.width * x, y: b.minY + b.height * y, width: b.width * w, height: b.height * h)) }
        switch c {
        case 0x2580: part(0, 0, 1, 0.5); return true
        case 0x2581...0x2588: let h = CGFloat(c - 0x2580) / 8; part(0, 1 - h, 1, h); return true
        case 0x2589...0x258f: part(0, 0, CGFloat(0x2590 - c) / 8, 1); return true
        case 0x2590: part(0.5, 0, 0.5, 1); return true
        case 0x2591...0x2593: ink.withAlphaComponent([0.25, 0.5, 0.75][Int(c - 0x2591)]).setFill(); part(0, 0, 1, 1); return true
        default: break
        }
        // left, right, up, down
        let arms: [Int32: (Bool, Bool, Bool, Bool)] = [0x2500: (true, true, false, false), 0x2502: (false, false, true, true), 0x250c: (false, true, false, true), 0x2510: (true, false, false, true), 0x2514: (false, true, true, false), 0x2518: (true, false, true, false),
            0x251c: (false, true, true, true), 0x2524: (true, false, true, true), 0x252c: (true, true, false, true), 0x2534: (true, true, true, false), 0x253c: (true, true, true, true), 0x2501: (true, true, false, false), 0x2503: (false, false, true, true),
            0x256d: (false, true, false, true), 0x256e: (true, false, false, true), 0x2570: (false, true, true, false), 0x256f: (true, false, true, false)]
        guard let a = arms[c] else { return false }
        let w = c == 0x2501 || c == 0x2503 ? max(2, size / 6) : max(1, (size / 12).rounded()), x = b.midX - w / 2, y = b.midY - w / 2
        if a.0 { g.fill(CGRect(x: b.minX, y: y, width: b.width / 2 + w / 2, height: w)) }
        if a.1 { g.fill(CGRect(x: x, y: y, width: b.maxX - x, height: w)) }
        if a.2 { g.fill(CGRect(x: x, y: b.minY, width: w, height: b.height / 2 + w / 2)) }
        if a.3 { g.fill(CGRect(x: x, y: y, width: w, height: b.maxY - y)) }
        return true
    }

    // MARK: Fingers

    private func spot(_ p: CGPoint) -> (Int, Int) { (min(max(1, Int((p.x - 6) / cell.width) + 1), run?.vt.cols ?? 1), min(max(1, Int((p.y - 3) / cell.height) + 1), run?.vt.rows ?? 1)) }
    @objc private func tap(_ g: UITapGestureRecognizer) {
        if !isFirstResponder { becomeFirstResponder(); return }
        guard let r = run, r.vt.mouse > 0, r.vt.mouseSgr, back == 0 else { return }
        let (x, y) = spot(g.location(in: self)); r.send(Data("\u{1b}[<0;\(x);\(y)M\u{1b}[<0;\(x);\(y)m".utf8))
    }
    @objc private func pan(_ g: UIPanGestureRecognizer) {
        guard let r = run else { return }
        if g.state == .began { slid = 0 }
        let d = g.translation(in: self).y - slid, rows = Int(d / cell.height)
        guard rows != 0 else { return }
        slid += CGFloat(rows) * cell.height
        if r.vt.mouse > 0, r.vt.mouseSgr {
            let (x, y) = spot(g.location(in: self)); r.send(Data(String(repeating: "\u{1b}[<\(rows > 0 ? 64 : 65);\(x);\(y)M", count: min(8, abs(rows))).utf8))
        } else if r.vt.alt { r.send(Data(String(repeating: arrow(rows > 0 ? "A" : "B"), count: min(20, abs(rows))).utf8)) }
        else { back = min(r.vt.past.count, max(0, back + rows)); pastWas = r.vt.past.count; setNeedsDisplay() }
    }
    @objc private func zoom(_ g: UIPinchGestureRecognizer) {
        if g.state == .began { pinch = size }
        let s = (min(24, max(7, pinch * g.scale)) * 2).rounded() / 2
        if s != size { bigger(to: s) }
    }
    func bigger(to s: CGFloat) { size = min(24, max(7, s)); TermLook.points = size; cell = TermLook.cell(size); fonts = [:]; refit() }
    var points: CGFloat { size }
    @objc private func long(_ g: UILongPressGestureRecognizer) { if g.state == .began { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); copy() } }

    // MARK: Keys

    func arrow(_ k: String) -> String { (run?.vt.appCursor == true ? "\u{1b}O" : "\u{1b}[") + k }
    func say(_ s: String) { bottom(); run?.send(Data(s.utf8)) }
    /// Control and a letter: ⌃C is 3, ⌃[ is Escape.
    static func control(_ c: Character) -> String? {
        guard let v = c.uppercased().unicodeScalars.first?.value else { return nil }
        switch v { case 64...95: return String(UnicodeScalar(UInt8(v - 64))); case 32: return "\0"; case 63: return "\u{7f}"; default: return nil }
    }
    func insertText(_ t: String) {
        if held() { used(); if t.count == 1, let c = Self.control(t.first!) { say(c); return } }
        say(t.replacingOccurrences(of: "\n", with: "\r"))
    }
    func deleteBackward() { say("\u{7f}") }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var took = false
        for p in presses {
            guard let k = p.key else { continue }
            let plain: [UIKeyboardHIDUsage: String] = [.keyboardUpArrow: arrow("A"), .keyboardDownArrow: arrow("B"), .keyboardRightArrow: arrow("C"), .keyboardLeftArrow: arrow("D"), .keyboardEscape: "\u{1b}", .keyboardTab: k.modifierFlags.contains(.shift) ? "\u{1b}[Z" : "\t",
                .keyboardDeleteForward: "\u{1b}[3~", .keyboardHome: arrow("H"), .keyboardEnd: arrow("F"), .keyboardPageUp: "\u{1b}[5~", .keyboardPageDown: "\u{1b}[6~"]
            if let s = plain[k.keyCode] { say(s); took = true }
            else if k.modifierFlags.contains(.command) { if k.charactersIgnoringModifiers == "v" { if let s = UIPasteboard.general.string { run?.paste(s) }; took = true } else if k.charactersIgnoringModifiers == "c" { copy(); took = true } }
            else if k.modifierFlags.contains(.control), let c = k.charactersIgnoringModifiers.first, let s = Self.control(c) { say(s); took = true }
            else if k.modifierFlags.contains(.alternate), !k.charactersIgnoringModifiers.isEmpty { say("\u{1b}" + k.charactersIgnoringModifiers); took = true }
        }
        if !took { super.pressesBegan(presses, with: event) }
    }
    override var accessibilityValue: String? { get { run.map { r in r.vt.screen.map { row in row.cells.prefix(row.end).map { r.vt.text($0.ch) }.joined() }.filter { !$0.isEmpty }.suffix(12).joined(separator: "\n") } } set {} }
}

private struct TermGridView: UIViewRepresentable {
    @ObservedObject var run: TermRun
    let grid: TermGrid, colors: TermLook.Colors
    func makeUIView(context: Context) -> TermGrid { grid.run = run; grid.colors = colors; return grid }
    func updateUIView(_ v: TermGrid, context: Context) { v.heard() }
}

/// The whole screen: a name on top, the grid, and the keys a phone's keyboard doesn't have.
struct TerminalView: View {
    @ObservedObject var run: TermRun
    let link: MacLink
    @Environment(\.dismiss) private var dismiss
    @State private var grid = TermGrid()
    @State private var ctrl = false
    @State private var copying = false
    @State private var ending = false
    private var c: TermLook.Colors { TermLook.colors(Skins.current.id) }
    private var ink: Color { Color(uiColor: TermGrid.ui(c.ink)) }
    @Environment(\.verticalSizeClass) private var tall
    @State private var typing = false
    /// Sideways with the keyboard up there is hardly any room: the name makes way for the lines.
    private var tight: Bool { tall == .compact && typing && run.trouble == nil && run.code == nil }
    private var line: Color { c.ownInk ? ink : ink.opacity(0.18) }          // one bit of color has no half tones
    private var page: Color { Color(uiColor: TermGrid.ui(c.page)) }

    var body: some View {
        VStack(spacing: 0) {
            if !tight { HStack(spacing: 4) {
                key("chevron.down", "Back. It keeps running.") { dismiss() }
                VStack(spacing: 1) {
                    Text(run.vt.title.isEmpty ? run.t.name : run.vt.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if let s = run.trouble ?? run.code.map({ $0 == 0 ? "Finished" : "Stopped with code \($0)" }) { Text(s).font(.system(size: 12)).opacity(0.8) }
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                Menu {
                    Button("Copy Text…") { copying = true }
                    Button("Bigger Letters") { grid.bigger(to: grid.points + 1) }
                    Button("Smaller Letters") { grid.bigger(to: grid.points - 1) }
                    Button("Close Terminal", role: .destructive) { if run.code == nil { ending = true } else { close() } }
                } label: { Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel("More")
            }
            .padding(.horizontal, 6)
            line.frame(height: 1) }
            TermGridView(run: run, grid: grid, colors: c)
            if run.code == nil { keys }
        }
        .foregroundStyle(ink).background { page.ignoresSafeArea() }.tint(ink)
        .preferredColorScheme(c.page == 0xFFFFFF ? .light : .dark).statusBarHidden(tall == .compact)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        .onAppear {
            grid.held = { ctrl }; grid.used = { ctrl = false }; grid.copy = { copying = true }
            run.begin(link)
            if run.t.kind != "logs", !UserDefaults.standard.bool(forKey: "shot.end") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { grid.becomeFirstResponder() } }
        }
        .onDisappear { run.stop() }
        .onChange(of: run.trouble) { _, t in if t == "Terminal is locked" { dismiss() } }
        .sheet(isPresented: $copying) { TermCopy(text: run.vt.allText) }
        .confirmationDialog("Close this terminal?", isPresented: $ending, titleVisibility: .visible) { Button("Close Terminal", role: .destructive) { close() } } message: { Text("Whatever runs in it stops.") }
    }
    private func close() { let l = link, id = run.id; run.stop(); Task { _ = try? await l.call("toolTerm", ["do": "close", "id": id]) }; dismiss() }

    private func key(_ symbol: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(label)
    }
    private var keys: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                cap("esc") { grid.say("\u{1b}") }
                cap("tab") { grid.say("\t") }
                cap("ctrl", on: ctrl) { ctrl.toggle(); if ctrl, !grid.isFirstResponder { grid.becomeFirstResponder() } }.accessibilityValue(ctrl ? "On" : "Off")
                cap("^C", says: "Control C") { grid.say("\u{3}") }
                cap("←", says: "Left", again: true) { grid.say(grid.arrow("D")) }
                cap("↑", says: "Up", again: true) { grid.say(grid.arrow("A")) }
                cap("↓", says: "Down", again: true) { grid.say(grid.arrow("B")) }
                cap("→", says: "Right", again: true) { grid.say(grid.arrow("C")) }
                ForEach(["|", "/", "-", "~", "*", "$", "&", ">"], id: \.self) { s in cap(s) { grid.say(s) } }
                cap("paste") { if let s = UIPasteboard.general.string { grid.bottom(); run.paste(s) } }
                cap("home") { grid.say(grid.arrow("H")) }
                cap("end") { grid.say(grid.arrow("F")) }
                cap("pg up", says: "Page up") { grid.say("\u{1b}[5~") }
                cap("pg dn", says: "Page down") { grid.say("\u{1b}[6~") }
            }
            .padding(.horizontal, 8).padding(.vertical, tight ? 3 : 6)
        }
        .overlay(alignment: .top) { line.frame(height: 1) }
    }
    private func cap(_ t: String, says: String? = nil, on: Bool = false, again: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6); go() } label: {
            Text(t).font(.system(size: 15, weight: .medium, design: .monospaced)).padding(.horizontal, 10).frame(minWidth: 40, minHeight: tight ? 36 : 40)
                .foregroundStyle(on ? page : ink).background(on ? ink : c.ownInk ? page : ink.opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
                .overlay { if c.ownInk { RoundedRectangle(cornerRadius: 8).strokeBorder(ink, lineWidth: 1) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).buttonRepeatBehavior(again ? .enabled : .disabled).accessibilityLabel(says ?? t)
    }
}

/// Everything it said, as text you can select.
private struct TermCopy: View {
    let text: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetStack("Done") {
            VStack(spacing: 0) { Words(text: text) }
                .safeAreaInset(edge: .bottom) { Button("Copy Everything") { UIPasteboard.general.string = text; UINotificationFeedbackGenerator().notificationOccurred(.success); dismiss() }.buttonStyle(MainButton()).padding(16) }
        }
    }
    private struct Words: UIViewRepresentable {
        let text: String
        func makeUIView(context: Context) -> UITextView {
            let v = UITextView(); v.isEditable = false; v.font = TermLook.font(12); v.backgroundColor = .clear; v.textColor = UIColor(Color.ink); v.text = text; v.textContainerInset = .init(top: 16, left: 12, bottom: 16, right: 12)
            DispatchQueue.main.async { v.scrollRangeToVisible(NSRange(location: max(0, (text as NSString).length - 1), length: 1)) }
            return v
        }
        func updateUIView(_ v: UITextView, context: Context) {}
    }
}
