import Foundation
import CryptoKit
import SwiftUI
import AppKit

// MARK: - Triage Pro: free tier, 14-day trial, license keys
//
// Free: Heart and Checkup (with Quit), the menu bar pulse, Home, Files in a list with Quick Look, safe cleanup.
// Pro ($39 once, one person on up to 3 computers, every phone): everything else.
// A key is Ed25519-signed by the Worker (Tools/license) and checked here, offline, against the public key below.
// Nothing ever asks a server whether a key is good. The trial start lives in the Keychain, so deleting prefs won't reset it.

struct LicenseInfo: Equatable {
    let plan: String          // pro, family, appstore
    let computers: Int
    let people: Int
    let issued: Date
    let updatesUntil: Date
    let id: String            // 8 bytes of a hash of the buyer's email, hex

    var planName: String { plan == "family" ? "Triage Family" : "Triage Pro" }
    var seats: String {
        plan == "family" ? "\(people) people, up to \(computers) computers, every phone"
            : "You, on up to \(computers) computers (any mix of Mac and PC), plus all your phones"
    }
}

enum LicenseKey {
    static let publicKey = "3DUVa1bhGVGQQF6jtG5r0ydItYrN273E7CaUOZurB/s=" // LICENSE_PUBLIC_KEY (Tools/license/keygen.mjs --write)
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
    private static let epoch = Date(timeIntervalSince1970: 1_704_067_200)   // 2024-01-01 UTC

    /// Forgiving: any case, spaces or dashes, with or without "TRIAGE-", and 0/1/8 typed for O/I/B.
    static func decode(_ text: String, publicKey: String = publicKey) -> LicenseInfo? {
        var s = String(String.UnicodeScalarView(text.uppercased().unicodeScalars.filter { (65...90).contains($0.value) || (48...57).contains($0.value) }))
        s = s.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "1", with: "I").replacingOccurrences(of: "8", with: "B")
        if s.count == 134 && s.hasPrefix("TRIAGE") { s.removeFirst(6) }
        guard s.count == 128, let b = unbase32(s), b.count == 80, b[0] == 1,
              let raw = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              key.isValidSignature(Data(b[16..<80]), for: Data(b[0..<16])) else { return nil }
        let day: (Int) -> Date = { epoch.addingTimeInterval(Double(Int(b[$0]) << 8 | Int(b[$0 + 1])) * 86400) }
        let plan = [1: "pro", 2: "family", 3: "appstore"][Int(b[1])] ?? "pro"
        return LicenseInfo(plan: plan, computers: Int(b[2]), people: Int(b[3]), issued: day(4), updatesUntil: day(6),
                           id: b[8..<16].map { String(format: "%02x", $0) }.joined())
    }

    private static func unbase32(_ s: String) -> [UInt8]? {
        var out: [UInt8] = [], bits = 0, value = 0
        for c in s {
            guard let i = alphabet.firstIndex(of: c) else { return nil }
            value = (value << 5 | i) & 0xFFFF; bits += 5
            if bits >= 8 { out.append(UInt8((value >> (bits - 8)) & 0xFF)); bits -= 8 }
        }
        return out
    }
}

final class License: ObservableObject {
    static let shared = License()
    static let buyURL = URL(string: "https://triage.alenlvovich.com/buy")!
    static let price = "$39"
    static let trialDays = 14

    enum State: Equatable { case licensed(LicenseInfo), trial(daysLeft: Int), expired }

    @Published private(set) var info: LicenseInfo? = nil
    @Published private(set) var trialStart: Date
    /// A Pro feature someone just reached for, while locked: RootView shows the calm locked card for it.
    @Published var asking: ProAsk? = nil

    private static let lock = NSLock()
    private static var unlocked = false
    private var timer: Timer?
    private var ready = false

    private init() {
        trialStart = Self.loadTrialStart()
        info = Self.storedKey().flatMap { LicenseKey.decode($0) }
        refresh()
        ready = true
        // the trial ends while Triage is open: lock without a restart
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in DispatchQueue.main.async { License.shared.refresh() } }
    }

    var state: State {
        if let info { return .licensed(info) }
        let left = Self.trialDays - Int(Self.now.timeIntervalSince(trialStart) / 86400)
        return left > 0 ? .trial(daysLeft: min(left, Self.trialDays)) : .expired
    }

    var trialEnds: Date { trialStart.addingTimeInterval(Double(Self.trialDays) * 86400) }

    /// Safe from any thread.
    static var isUnlocked: Bool {
        if Shots.active { return true }               // CI screenshots show everything
        lock.lock(); defer { lock.unlock() }
        return unlocked
    }

    func refresh() {
        var on = false
        if case .licensed = state { on = true }
        if case .trial = state { on = true }
        Self.lock.lock(); let changed = Self.unlocked != on; Self.unlocked = on; Self.lock.unlock()
        objectWillChange.send()
        if changed && ready { ThemeStore.shared.objectWillChange.send() }
    }

    /// Returns an error to show, or nil when the key took.
    @discardableResult func enter(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "Paste your key first" }
        guard let i = LicenseKey.decode(t) else { return "That key doesn't check out. Copy it again from your receipt email, dashes and all." }
        LicenseStore.set(Data(t.utf8), "key")
        UserDefaults.standard.set(t, forKey: "license.key")
        info = i
        refresh()
        return nil
    }

    func remove() {
        LicenseStore.delete("key")
        UserDefaults.standard.removeObject(forKey: "license.key")
        info = nil
        refresh()
    }

    /// 12 months of updates, then Triage keeps working as it is: auto-update stops installing anything newer.
    func coversUpdate(released: Date) -> Bool {
        guard let info else { return true }
        return released <= info.updatesUntil.addingTimeInterval(86400)
    }

    /// The phone's hello and vitals carry this, so the phone can unlock its own Pro screens.
    static func stamp(_ d: inout [String: Any]) {
        d["pro"] = isUnlocked
        if case .trial(let n) = shared.state, shared.info == nil { d["trialDays"] = n }
        if var ops = d["ops"] as? [String] { ops.append("license"); d["ops"] = ops }
    }

    func openSettings() {
        UserDefaults.standard.set(SettingsView.Section.license.rawValue, forKey: "settings.section")
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    // MARK: Storage

    private static var now: Date {
        // a clock wound back doesn't buy more trial
        let seen = UserDefaults.standard.object(forKey: "license.seen") as? Date ?? .distantPast
        let n = max(Date(), seen)
        if n.timeIntervalSince(seen) > 3600 { UserDefaults.standard.set(n, forKey: "license.seen") }
        return n
    }

    private static func storedKey() -> String? {
        LicenseStore.get("key").flatMap { String(data: $0, encoding: .utf8) } ?? UserDefaults.standard.string(forKey: "license.key")
    }

    /// The earliest of the Keychain and the prefs: deleting one doesn't reset the trial.
    private static func loadTrialStart() -> Date {
        let kc = LicenseStore.get("trial").flatMap { String(data: $0, encoding: .utf8) }.flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
        let pref = UserDefaults.standard.object(forKey: "license.trialStart") as? Date
        let start = [kc, pref, Date()].compactMap { $0 }.min()!
        if kc == nil || kc != start { LicenseStore.set(Data(String(start.timeIntervalSince1970).utf8), "trial") }
        if pref != start { UserDefaults.standard.set(start, forKey: "license.trialStart") }
        return start
    }
}

enum LicenseStore {
    static let service = "com.alenlvovich.triage.license"

    static func set(_ d: Data, _ account: String) {
        delete(account)
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                  kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock, kSecAttrLabel: "Triage license"]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func get(_ account: String) -> Data? {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                  kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func delete(_ account: String) {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Gates (each one a single call at the feature)

struct ProAsk: Identifiable { let id = UUID(); let feature: String }

enum Pro {
    static var isUnlocked: Bool { License.isUnlocked }
    static let freeTools: Set<ToolID> = [.clean]
    static let freeThemes: Set<String> = ["vitalos", "apple"]

    static func locks(_ t: ToolID) -> String? { isUnlocked || freeTools.contains(t) ? nil : t.title }
    static func allowsTheme(_ id: String) -> Bool { isUnlocked || freeThemes.contains(id) }

    /// For buttons and hotkeys: true when unlocked; otherwise shows the locked card (on `page`, if given) and says no.
    @discardableResult static func allow(_ feature: String, page: String? = nil) -> Bool {
        if isUnlocked { return true }
        DispatchQueue.main.async {
            if let page { SearchCommands.go(page) } else { License.shared.asking = ProAsk(feature: feature) }
        }
        return false
    }
}

/// `ProGate("App Uninstaller") { UninstallerView() }`: the page when unlocked, the calm locked card when not.
struct ProGate<Content: View>: View {
    let feature: String?
    let content: Content
    @ObservedObject private var license = License.shared

    init(_ feature: String?, @ViewBuilder content: () -> Content) {
        self.feature = feature
        self.content = content()
    }

    var body: some View {
        if let feature, !Pro.isUnlocked {
            ProLocked(feature: feature).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            content
        }
    }
}

struct ProLocked: View {
    let feature: String
    var compact = false
    @ObservedObject private var license = License.shared

    private var trialLine: String {
        switch license.state {
        case .expired: return "Your 14-day trial ended \(license.trialEnds.formatted(date: .abbreviated, time: .omitted))."
        default: return "Try it free for 14 days."
        }
    }

    var body: some View {
        VStack(alignment: compact ? .leading : .center, spacing: 10) {
            Image(systemName: "lock.fill").font(.system(size: compact ? 16 : 26)).foregroundStyle(.secondary)
            Text(feature).font(.ui(size: compact ? 14 : 18, weight: .semibold))
            Text("Part of Triage Pro — \(License.price) once. \(trialLine)")
                .font(.ui(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(compact ? .leading : .center)
            HStack(spacing: 8) {
                Button("Buy") { NSWorkspace.shared.open(License.buyURL) }.buttonStyle(.borderedProminent)
                Button("Enter Key") { license.asking = nil; license.openSettings() }
            }
        }
        .padding(compact ? 14 : 28)
        .frame(maxWidth: compact ? .infinity : 420, alignment: compact ? .leading : .center)
        .glass(14)
    }
}

/// The sheet behind `Pro.allow`: the same card, plus a way out.
struct ProAskSheet: View {
    let ask: ProAsk
    var body: some View {
        VStack(spacing: 12) {
            ProLocked(feature: ask.feature)
            Button("Not now") { License.shared.asking = nil }.buttonStyle(.borderless)
        }
        .padding(20)
    }
}

/// The menu bar panel's quiet countdown. Nothing at all once licensed.
struct TrialChip: View {
    @ObservedObject private var license = License.shared
    var body: some View {
        switch license.state {
        case .trial(let n):
            Button("Pro trial · \(n) day\(n == 1 ? "" : "s")") { license.openSettings() }
                .buttonStyle(.borderless).foregroundStyle(.secondary).help("Everything in Triage Pro is on until \(license.trialEnds.formatted(date: .abbreviated, time: .omitted))")
        case .expired:
            Button("Free") { license.openSettings() }.buttonStyle(.borderless).foregroundStyle(.secondary).help("Triage Pro is \(License.price) once")
        case .licensed:
            EmptyView()
        }
    }
}

// MARK: - Settings › License

struct LicensePage: View {
    @ObservedObject private var license = License.shared
    @State private var key = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("License").font(.ui(size: 24, weight: .bold))
            Text("One price, no subscription, no account. Your key is checked on this Mac, offline.").font(.ui(size: 12)).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 10) {
            switch license.state {
            case .licensed(let i):
                Label(i.planName, systemImage: "checkmark.seal.fill").font(.ui(size: 16, weight: .semibold)).foregroundStyle(Theme.good)
                Text(i.seats).font(.ui(size: 12)).foregroundStyle(.secondary)
                Text("Updates until \(i.updatesUntil.formatted(date: .long, time: .omitted)). After that Triage keeps working as it is.")
                    .font(.ui(size: 12)).foregroundStyle(.secondary)
                Text("License \(i.id) · issued \(i.issued.formatted(date: .abbreviated, time: .omitted))").font(.ui(size: 11)).foregroundStyle(.tertiary).textSelection(.enabled)
                Button("Remove Key From This Mac") { license.remove() }.controlSize(.small)
            case .trial(let n):
                Label("Pro trial: \(n) day\(n == 1 ? "" : "s") left", systemImage: "hourglass").font(.ui(size: 16, weight: .semibold))
                Text("Everything is on until \(license.trialEnds.formatted(date: .long, time: .omitted)). Then the free parts stay free: Heart, Checkup, Home, Files and safe cleanup.")
                    .font(.ui(size: 12)).foregroundStyle(.secondary)
            case .expired:
                Label("Free", systemImage: "heart").font(.ui(size: 16, weight: .semibold))
                Text("Heart, Checkup, the menu bar pulse, Home, Files and safe cleanup are yours to keep. Pro adds remote control from your iPhone, AI alerts, every tool and theme, and more.")
                    .font(.ui(size: 12)).foregroundStyle(.secondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(12)

        if license.info == nil {
            VStack(alignment: .leading, spacing: 10) {
                Text("ENTER KEY").font(.ui(size: 10, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
                TextField("TRIAGE-XXXXXXXX-XXXXXXXX-…", text: $key, axis: .vertical)
                    .textFieldStyle(.roundedBorder).font(.system(size: 12, design: .monospaced)).lineLimit(2...4)
                    .onSubmit { error = license.enter(key) }
                if let error { Text(error).font(.ui(size: 11)).foregroundStyle(Theme.warn) }
                HStack {
                    Button("Enter Key") { error = license.enter(key) }.buttonStyle(.borderedProminent).disabled(key.isEmpty)
                    Button("Paste") { key = NSPasteboard.general.string(forType: .string) ?? ""; error = license.enter(key) }
                    Spacer()
                    Button("Buy Triage Pro — \(License.price)") { NSWorkspace.shared.open(License.buyURL) }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(12)
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("PLANS AND RESTORE").font(.ui(size: 10, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
            Text("Pro, \(License.price) once: you, on up to 3 computers (Mac or PC), every phone, 12 months of updates. Family, $59: 5 people, 10 computers.")
                .font(.ui(size: 12)).foregroundStyle(.secondary)
            Text("Restore on a new Mac: paste the key from your receipt email. Bought Pro on your iPhone? Open Triage there › Settings › Triage Pro › Unlock this computer.")
                .font(.ui(size: 12)).foregroundStyle(.secondary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(12)
    }
}

// MARK: - From the phone: a key typed (or bought) there

extension RemoteAPI {
    static func license(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        if let key = a["key"] as? String {
            if let e = License.shared.enter(key) { done(.failure(RemoteError(message: e))); return }
            RemoteServer.shared.record(s.deviceName, "Unlocked Triage Pro on this Mac")
        }
        var d: [String: Any] = [:]
        License.stamp(&d)
        done(.success(d))
    }
}
