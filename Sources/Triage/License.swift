import Foundation
import CryptoKit
import SwiftUI
import AppKit
import UserNotifications

// MARK: - Triage Pro: free tier, 14-day trial, license keys
//
// Free: Heart and Checkup (with Quit), the menu bar pulse, Home, Files in a list with Quick Look, safe cleanup.
// Pro ($5 once, every update forever, one person on up to 3 computers, every phone): everything else.
// A key is Ed25519-signed by the Worker (Tools/license) and checked here, offline, against the public key in LicenseKey.swift.
// Nothing ever asks a server whether a key is good. The trial start lives in the Keychain, so deleting prefs won't reset it.

// LicenseInfo and LicenseKey (the offline check) live in LicenseKey.swift, shared with the iPhone app.

final class License: ObservableObject {
    static let shared = License()
    static let buyURL = URL(string: "https://triage.fyi/buy")!
    /// The one renew link, the same as the reminders': triage.fyi/renew/#<this Mac's key>
    static var renewURL: URL { RenewReminder.renewLink(storedKey()) }
    static let price = "$5"
    static let renewPrice = "$19 a year"
    static let trialDays = 14

    /// updatesEnded: a good key whose 12 months of updates ended before this build came out. Builds from before then
    /// stay Pro forever; this one runs free until updates are renewed.
    enum State: Equatable { case licensed(LicenseInfo), trial(daysLeft: Int), updatesEnded(LicenseInfo), expired }

    /// When this copy was built: TriageBuildDate (yyyy-MM-dd, stamped by the release build), else when the app's
    /// executable was written (builds from source).
    static let buildDate: Date = {
        if let s = Bundle.main.object(forInfoDictionaryKey: "TriageBuildDate") as? String {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
            if let d = f.date(from: s) { return d }
        }
        let exe = Bundle.main.executableURL.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        return exe ?? Date()
    }()

    /// Does this key unlock this build? Test keys (sandbox purchases) and beta keys only until their date, whatever the build.
    static func covers(_ i: LicenseInfo, build: Date = License.buildDate, now: Date = Date()) -> Bool {
        i.lifetime ? true
            : i.expires ? i.active(now: now) : build <= i.updatesUntil.addingTimeInterval(86400)
    }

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
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in
            DispatchQueue.main.async { License.shared.refresh(); License.shared.remindIfDue(); License.shared.checkIn() }
        }
        if !Shots.active { DispatchQueue.main.asyncAfter(deadline: .now() + 15) { License.shared.remindIfDue(); License.shared.checkIn() } }
    }

    // MARK: Renewal reminders (RenewReminder has the rules)

    /// Days of updates left on a key that runs out and covers this build; nil otherwise (free, trial, Lifetime, ended).
    var updatesDaysLeft: Int? {
        guard case .licensed(let i) = state, RenewReminder.applies(plan: i.plan, licensed: true),
              Calendar(identifier: .gregorian).component(.year, from: i.updatesUntil) < 2200 else { return nil }   // gift keys: updates forever
        return RenewReminder.daysLeft(i.updatesUntil, now: Self.now)
    }
    /// The renew page, carrying only the start of this Mac's key.
    var renewLink: URL { RenewReminder.renewLink(Self.storedKey()) }

    private static func tags(_ name: String) -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: name) ?? []) }
    private static func addTag(_ name: String, _ tag: String) {
        var l = UserDefaults.standard.stringArray(forKey: name) ?? []
        guard !l.contains(tag) else { return }
        l.append(tag)
        UserDefaults.standard.set(Array(l.suffix(30)), forKey: name)
    }

    /// The Home card's threshold, until closed.
    var reminderBanner: Int? {
        guard case .licensed(let i) = state else { return nil }
        return RenewReminder.banner(plan: i.plan, id: i.id, until: i.updatesUntil, licensed: true, now: Self.now, dismissed: Self.tags("license.renewDismissed"))
    }

    func dismissReminder() {
        guard case .licensed(let i) = state, let t = reminderBanner else { return }
        Self.addTag("license.renewDismissed", RenewReminder.tag(id: i.id, until: i.updatesUntil, t))
        objectWillChange.send()
    }

    /// One notification at 30, 7 and 1 days left, each once per key and expiry date.
    func remindIfDue() {
        guard !Shots.active, case .licensed(let i) = state,
              let t = RenewReminder.due(plan: i.plan, id: i.id, until: i.updatesUntil, licensed: true, now: Self.now, fired: Self.tags("license.renewFired")),
              let days = updatesDaysLeft else { return }
        Self.addTag("license.renewFired", RenewReminder.tag(id: i.id, until: i.updatesUntil, t))
        let c = UNMutableNotificationContent()
        c.title = RenewReminder.title(days)
        c.body = RenewReminder.detail()
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "renew-\(t)", content: c, trigger: nil))
        objectWillChange.send()
    }

    var state: State {
        if let info, !revoked, Self.covers(info, now: Self.now) { return .licensed(info) }
        let left = Self.trialDays - Int(Self.now.timeIntervalSince(trialStart) / 86400)
        if left > 0 { return .trial(daysLeft: min(left, Self.trialDays)) }
        if let info, !revoked { return .updatesEnded(info) }
        return .expired
    }

    /// triage.fyi says this key was revoked (it leaked): Triage acts as if no key were entered until it's restored.
    var revoked: Bool { info != nil && LicenseCheckIn.revoked(Self.storedKey()) }
    /// More computers than the key covers: a gentle note in Settings, never a block.
    var overSeats: Bool { guard let info, !revoked else { return false }; return LicenseCheckIn.computers > info.computers }

    /// About once a day, and right after a key is entered: the key's hash and a random install id, nothing else.
    func checkIn(force: Bool = false) {
        guard info != nil else { return }
        LicenseCheckIn.run(key: Self.storedKey(), platform: "mac", force: force) { [weak self] in self?.refresh() }
    }

    var isLicensed: Bool { if case .licensed = state { return true }; return false }
    var trialEnds: Date { trialStart.addingTimeInterval(Double(Self.trialDays) * 86400) }

    /// Safe from any thread.
    static var isUnlocked: Bool {
        if Shots.active { return true }               // CI screenshots show everything
        return reallyUnlocked
    }
    /// What the iPhone gets: the real state, never the screenshot showcase.
    static var reallyUnlocked: Bool {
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
        UserDefaults.standard.removeObject(forKey: "license.removed")
        LicenseCheckIn.reset()
        refresh()
        checkIn(force: true)
        return nil
    }

    /// The receipt email's "Unlock Triage" button, by way of triage://license?key=…: the same offline check as a pasted
    /// key, then a plain answer either way. Never silent: a bad link says why and offers Settings › License.
    func openLink(_ key: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {     // let a cold launch put its window up first
            NSApp.activate(ignoringOtherApps: true)
            let same = self.isLicensed && self.info != nil && LicenseKey.decode(key) == self.info
            let error: String? = LicenseLink.shapeProblem(key) ?? (same ? nil : self.enter(key))
            let a = NSAlert()
            if let error {
                a.alertStyle = .warning
                a.messageText = "The full version didn't unlock"
                a.informativeText = error
                a.addButton(withTitle: "Open Settings › License")
                a.addButton(withTitle: "Not Now")
                if a.runModal() == .alertFirstButtonReturn { self.openSettings() }
                return
            }
            guard let i = self.info else { return }
            if case .updatesEnded = self.state {
                a.alertStyle = .warning
                a.messageText = i.beta ? LicenseInfo.betaEndedTitle : "Key saved: \(i.planName)"
                a.informativeText = License.endedLine(i)
                a.addButton(withTitle: License.endedButton(i))
                a.addButton(withTitle: "OK")
                if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(License.endedURL(i)) }
                return
            }
            a.messageText = same ? "The full version is already unlocked here" : "Full version unlocked"
            a.informativeText = [i.planName, i.seats, i.founder.map { "Founder #\($0) of 1,000. Thank you for being early." }, i.updatesLine]
                .compactMap { $0 }.joined(separator: "\n")
            a.addButton(withTitle: "OK")
            a.runModal()
        }
    }

    /// For Copy Key: the key as it was entered.
    var keyText: String? { info == nil ? nil : Self.storedKey() }

    func remove() {
        UserDefaults.standard.set(info?.id, forKey: "license.removed")     // a phone won't put it straight back
        LicenseStore.delete("key")
        UserDefaults.standard.removeObject(forKey: "license.key")
        info = nil
        refresh()
    }

    /// 12 months of updates, then Triage keeps working as it is: auto-update won't install a build this key
    /// wouldn't unlock (it would turn Pro off). Free copies, and keys that already don't cover this build, update as usual.
    func coversUpdate(released: Date) -> Bool {
        guard let info, !info.expires, !info.lifetime, case .licensed = state else { return true }
        return Self.covers(info, build: released)
    }

    // MARK: The iPhone's Pro requests, checked here (not just on the phone)

    /// What a free computer still answers: vitals and the widget, looking around its files, quitting an app.
    static let freeOps: Set<String> = ["vitals", "info", "apps", "list", "search", "renameDevice", "glance", "space", "thumb",
                                       "favorites", "setTheme", "alertSeen", "pushRegister", "license", "keepAwake", "quitApp", "displays", "screenStop", "phoneFiles", "phoneAnswer",
                                       "undoList", "undoRun"]          // putting back what a phone moved never needs anything

    /// nil when the phone may do this; otherwise the line it answers with. Phones look for its first words, "Part of Triage Pro",
    /// to open their locked card, so those stay as they are (people see "the full version", never this line).
    static func refusal(_ op: String, _ a: [String: Any] = [:]) -> String? {
        if reallyUnlocked || freeOps.contains(op) || (op == "rename" && a["path"] == nil) { return nil }
        let feature = RemoteAPI.desktopOps.contains(op) || op == "input" ? "Remote screen"
            : op.hasPrefix("tool") || RemoteAPI.toolWriteOps.contains(op) ? "Tools"
            : op == "aiAlerts" ? "AI alerts" : "Remote files"
        return "Part of Triage Pro: \(feature). Unlock it on this Mac (Settings › License) or buy Pro on the iPhone."
    }

    /// The phone's hello and vitals carry this, so the phone can unlock its own Pro screens.
    static func stamp(_ d: inout [String: Any]) {
        d["pro"] = reallyUnlocked
        if case .trial(let n) = shared.state, shared.info == nil { d["trialDays"] = n }
    }

    /// "Renew updates ($19 a year) or keep using a version from before …"
    static func endedLine(_ i: LicenseInfo) -> String {
        if i.beta { return LicenseInfo.betaEndedLine }
        let d: (Date) -> String = { $0.formatted(date: .abbreviated, time: .omitted) }
        return "Your key covers versions released until \(d(i.updatesUntil)). This one came out \(d(buildDate)). Triage keys now get every update forever, so write to hello@triage.fyi for a free replacement key. Or keep using a version from before \(d(i.updatesUntil)): it stays Pro for good."
    }

    /// The button under endedLine, and where it goes: renew updates, or (after a beta) 40% off Founder's Lifetime.
    static func endedButton(_ i: LicenseInfo) -> String { i.beta ? "Keep the Full Version, $5 Once" : "Get Updates Forever" }
    static func endedURL(_ i: LicenseInfo) -> URL { i.beta ? LicenseInfo.betaOfferURL : renewURL }

    func openSettings() {
        OpenSettings.section(SettingsView.Section.license.rawValue)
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
    private var ended: LicenseInfo? { if case .updatesEnded(let i) = license.state { return i }; return nil }

    var body: some View {
        VStack(alignment: compact ? .leading : .center, spacing: 10) {
            Image(systemName: "lock.fill").font(.system(size: compact ? 16 : 26)).foregroundStyle(.secondary)
            Text(feature).font(.ui(size: compact ? 14 : 18, weight: .semibold))
            Text(ended.map { License.endedLine($0) } ?? "Part of the full version — \(License.price) once. \(trialLine)")
                .font(.ui(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(compact ? .leading : .center)
            HStack(spacing: 8) {
                if let ended {
                    Button(License.endedButton(ended)) { NSWorkspace.shared.open(License.endedURL(ended)) }.buttonStyle(.borderedProminent)
                } else {
                    Button("Buy") { NSWorkspace.shared.open(License.buyURL) }.buttonStyle(.borderedProminent)
                }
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
            Button("Free trial · \(n) day\(n == 1 ? "" : "s")") { license.openSettings() }
                .buttonStyle(.borderless).foregroundStyle(.secondary).help("Everything in the full version is on until \(license.trialEnds.formatted(date: .abbreviated, time: .omitted))")
        case .expired:
            Button("Free") { license.openSettings() }.buttonStyle(.borderless).foregroundStyle(.secondary).help("The full version is \(License.price) once")
        case .updatesEnded(let i):
            Button(i.beta ? "Beta ended" : "Updates ended") { license.openSettings() }.buttonStyle(.borderless).foregroundStyle(.secondary)
                .help(i.beta ? "Thanks for testing. Triage is on the free plan now" : "Renew updates to keep the full version going")
        case .licensed:
            EmptyView()
        }
    }
}

// MARK: - Settings › License

struct LicensePage: View {
    @ObservedObject private var license = License.shared
    @State private var key = ""
    @State private var copied = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("License").font(.ui(size: 24, weight: .bold))
            Text("One price, no subscription, no account. Your key is checked on this Mac, offline.").font(.ui(size: 12)).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 10) {
            if license.revoked, let gone = license.info {
                Label("This key was turned off", systemImage: "xmark.seal").font(.ui(size: 16, weight: .semibold)).foregroundStyle(Theme.warn)
                Text("License \(gone.id) was revoked, usually because it was shared publicly. Triage is on the free plan now. If you bought it, reply to your receipt email and we'll send a new one.")
                    .font(.ui(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Remove Key From This Mac") { license.remove() }.controlSize(.small)
                Divider()
            }
            switch license.state {
            case .licensed(let i):
                Label(i.planName, systemImage: "checkmark.seal.fill").font(.ui(size: 16, weight: .semibold)).foregroundStyle(Theme.good)
                Text(i.seats).font(.ui(size: 12)).foregroundStyle(.secondary)
                if license.overSeats {
                    Text("On \(LicenseCheckIn.computers) computers. This key covers \(i.computers). Nothing stops working, but if it's on a computer you don't use any more, remove it there (Settings › License).")
                        .font(.ui(size: 12)).foregroundStyle(Theme.heat).fixedSize(horizontal: false, vertical: true)
                }
                if let n = i.founder { Text("Founder #\(n) of 1,000. Thank you for being early.").font(.ui(size: 12, weight: .medium)).foregroundStyle(Theme.accent) }
                Text(i.updatesLine)
                    .font(.ui(size: 12)).foregroundStyle(.secondary)
                if let d = license.updatesDaysLeft {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(d) day\(d == 1 ? "" : "s") of updates left").font(.ui(size: 12, weight: .semibold))
                            Text(RenewReminder.detail()).font(.ui(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Get Updates Forever") { NSWorkspace.shared.open(license.renewLink) }.controlSize(.small)
                    }
                }
                Text("License \(i.id) · issued \(i.issued.formatted(date: .abbreviated, time: .omitted))").font(.ui(size: 11)).foregroundStyle(.tertiary).textSelection(.enabled)
                HStack {
                    Button(copied ? "Copied" : "Copy Key") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(license.keyText ?? "", forType: .string)
                        copied = true
                    }
                    Button("Remove Key From This Mac") { license.remove() }
                }.controlSize(.small)
                Text("Another computer? Your phone brings the key along when it connects, or paste it there in Settings › License.").font(.ui(size: 11)).foregroundStyle(.secondary)
            case .updatesEnded(let i):
                Label(i.beta ? LicenseInfo.betaEndedTitle : "\(i.planName): updates ended", systemImage: i.beta ? "heart.fill" : "clock.badge.exclamationmark").font(.ui(size: 16, weight: .semibold))
                Text(License.endedLine(i)).font(.ui(size: 12)).foregroundStyle(.secondary)
                HStack {
                    Button(License.endedButton(i)) { NSWorkspace.shared.open(License.endedURL(i)) }.buttonStyle(.borderedProminent)
                    Button("Remove Key From This Mac") { license.remove() }
                }.controlSize(.small)
            case .trial(let n):
                Label("Free trial: \(n) day\(n == 1 ? "" : "s") left", systemImage: "hourglass").font(.ui(size: 16, weight: .semibold))
                Text("Everything is on until \(license.trialEnds.formatted(date: .long, time: .omitted)). Then the free parts stay free: Heart, Checkup, Home, Files, and safe cleanup.")
                    .font(.ui(size: 12)).foregroundStyle(.secondary)
            case .expired:
                Label("Free", systemImage: "heart").font(.ui(size: 16, weight: .semibold))
                Text("Heart, Checkup, the menu bar pulse, Home, Files, and safe cleanup are yours to keep. The full version adds remote control from your iPhone, AI alerts, every tool and theme, and more.")
                    .font(.ui(size: 12)).foregroundStyle(.secondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(12)

        if !license.isLicensed {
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
                    Button("Buy the Full Version — \(License.price)") { NSWorkspace.shared.open(License.buyURL) }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(12)
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("PLANS AND RESTORE").font(.ui(size: 10, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
            Text("Full version, \(License.price) once: you, on up to 3 computers (Mac or PC), every phone, every update forever. No subscription.")
                .font(.ui(size: 12)).foregroundStyle(.secondary)
            Text("Restore on a new Mac: paste the key from your receipt email. Bought it on your iPhone? Open Triage there › Settings › Full version › Unlock this computer.")
                .font(.ui(size: 12)).foregroundStyle(.secondary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(12)
    }
}

// MARK: - From the phone: a key typed (or bought) there

extension RemoteAPI {
    static func license(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        // a phone passing its key along by itself: never over a key that works, or back onto a Mac it was removed from
        let skip = a["auto"] as? Bool == true && (License.shared.isLicensed
            || (a["key"] as? String).flatMap({ LicenseKey.decode($0) })?.id == UserDefaults.standard.string(forKey: "license.removed"))
        if let key = a["key"] as? String, !skip {
            if let e = License.shared.enter(key) { done(.failure(RemoteError(message: e))); return }
            RemoteServer.shared.record(s.deviceName, "Unlocked the full version on this Mac")
        }
        var d: [String: Any] = [:]
        License.stamp(&d)
        // your own phone (Full control only) takes the key along to your other computers, so you enter it once
        if a["share"] as? Bool == true, let id = s.deviceID, s.server.access(for: id) == .full, License.shared.isLicensed, let k = License.shared.keyText {
            d["key"] = k
            RemoteServer.shared.record(s.deviceName, "Took your license key along for your other computers")
        }
        done(.success(d))
    }
}
