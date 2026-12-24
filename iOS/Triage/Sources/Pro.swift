import SwiftUI
import StoreKit

// MARK: - Triage Pro on the phone
//
// Free: vitals and the widget for one computer. Pro: the remote screen, file actions, AI alerts, a second computer.
// The phone is Pro when (a) it bought Pro here, (b) its free 14-day trial is running, or (c) a computer it's connected
// to says "pro" (a computer with a key, or in its own trial). A purchase here also gets a license key from the Worker
// (Tools/license, /appstore), which the phone can hand to the computer over the link, so one purchase covers both.

enum ProIDs {
    /// Non-consumable, $5.
    static let pro = "com.alenlvovich.triage.pro"
    /// Non-consumable at $0: Apple's pattern for a free trial of a one-time purchase. Its purchase date starts the clock.
    static let trial = "com.alenlvovich.triage.trial"
    static let trialDays = 14
    /// The one server: turns this phone's App Store purchase into a key the computers accept (never checks keys).
    static let keyEndpoint = URL(string: "https://triage.fyi/api/license/appstore")!
    static let buyOnWeb = URL(string: "https://triage.fyi/buy")!
}

struct ProAsk: Identifiable { let id = UUID(); let feature: String }

final class Pro: ObservableObject {
    static let shared = Pro()

    @Published private(set) var purchased = UserDefaults.standard.bool(forKey: "pro.purchased")
    @Published private(set) var trialStarted = UserDefaults.standard.object(forKey: "pro.trialStarted") as? Date
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var key = Pro.storedKey()

    /// The license key lives in the Keychain (this phone only, out of backups). Older copies kept it in UserDefaults:
    /// moved over the first time it's read.
    private static func storedKey() -> String? {
        if let d = Keychain.get("pro.key"), let k = String(data: d, encoding: .utf8) { return k }
        guard let old = UserDefaults.standard.string(forKey: "pro.key") else { return nil }
        Keychain.set(Data(old.utf8), for: "pro.key")
        UserDefaults.standard.removeObject(forKey: "pro.key")
        return old
    }
    private static func storeKey(_ k: String) {
        Keychain.set(Data(k.utf8), for: "pro.key")
        UserDefaults.standard.removeObject(forKey: "pro.key")
    }
    @Published private(set) var busy: String?
    @Published var note: String?
    /// US storefront: a "Buy on the web" link is allowed there (App Review Guideline 3.1.1(a)).
    @Published private(set) var webLinkAllowed = false
    /// A Pro feature someone just reached for while locked: the root view shows the locked card.
    @Published var asking: ProAsk?

    private var updates: Task<Void, Never>?

    var trialEnds: Date? { trialStarted.map { $0.addingTimeInterval(Double(ProIDs.trialDays) * 86400) } }
    var trialDaysLeft: Int? {
        guard let end = trialEnds, end > Date() else { return nil }
        return max(1, Int(ceil(end.timeIntervalSinceNow / 86400)))
    }
    /// The connected computer that makes this phone Pro, if any.
    var viaComputer: String? { Links.shared.all.first { $0.phase == .ready && $0.pro }?.macName }

    /// A license key on this phone (bought on the web, or minted for this phone's App Store purchase), checked offline.
    /// A key covers every phone its owner has; a test key (a sandbox purchase) or a beta key only until its date.
    var keyInfo: LicenseInfo? { key.flatMap { LicenseKey.decode($0) } }
    var keyUnlocks: Bool {
        guard let i = keyInfo, !keyRevoked else { return false }
        return i.active()
    }
    /// triage.fyi says this key was revoked (it leaked): it stops unlocking Pro here until it's restored.
    var keyRevoked: Bool { keyInfo != nil && LicenseCheckIn.revoked(key) }

    /// About once a day, and right after a key arrives: the key's hash and a random install id, nothing else.
    /// Phones never count toward a key's computers; this is for the tracker and for revoking.
    func checkIn(force: Bool = false) {
        guard keyInfo != nil else { return }
        LicenseCheckIn.run(key: key, platform: "iphone", force: force) { [weak self] in self?.objectWillChange.send() }
    }
    /// A beta key that has run out: Settings says thanks (and, where links out are allowed, offers 40% off Founder's Lifetime).
    var betaEnded: Bool { keyInfo.map { $0.beta && !$0.active() } ?? false }

    var isUnlocked: Bool { purchased || keyUnlocks || trialDaysLeft != nil || viaComputer != nil }

    /// What the receipt email's "Unlock Triage" link (or a pasted key) came to. The root view shows it as an alert.
    struct Unlocked: Identifiable { let id = UUID(); let ok: Bool; let title: String; let message: String }
    @Published var unlocked: Unlocked?

    /// For buttons: true when unlocked; otherwise shows the calm locked card and says no.
    @discardableResult static func allow(_ feature: String) -> Bool {
        if shared.isUnlocked { return true }
        DispatchQueue.main.async { shared.asking = ProAsk(feature: feature) }
        return false
    }

    func computersChanged() { objectWillChange.send() }

    /// "Part of Triage Pro: Remote screen. Unlock it on …" → "Remote screen". The computer refuses Pro requests
    /// itself when it isn't Pro; the phone turns that into its calm locked card instead of an error.
    static func feature(fromRefusal m: String) -> String? {
        guard m.hasPrefix("Part of Triage Pro") else { return nil }
        let rest = m.dropFirst("Part of Triage Pro".count).drop { $0 == ":" || $0 == " " }
        let f = rest.prefix { $0 != "." }
        return f.isEmpty ? "Full version" : String(f)
    }

    func start() {
        guard updates == nil else { return }
        updates = Task.detached { [weak self] in
            for await r in Transaction.updates {
                if case .verified(let t) = r { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            let p = (try? await Product.products(for: [ProIDs.pro, ProIDs.trial])) ?? []
            let us = await Storefront.current?.countryCode == "USA"
            await MainActor.run {
                products = Dictionary(uniqueKeysWithValues: p.map { ($0.id, $0) })
                webLinkAllowed = us
            }
        }
    }

    /// What the App Store says this Apple ID owns.
    func refresh() async {
        var bought = false, trial: Date?, jws: String?
        for await r in Transaction.currentEntitlements {
            guard case .verified(let t) = r, t.revocationDate == nil else { continue }
            if t.productID == ProIDs.pro { bought = true; jws = r.jwsRepresentation }
            if t.productID == ProIDs.trial { trial = t.originalPurchaseDate }
        }
        let b = bought, tr = trial
        await MainActor.run {
            purchased = b
            UserDefaults.standard.set(b, forKey: "pro.purchased")
            if let tr { trialStarted = tr; UserDefaults.standard.set(tr, forKey: "pro.trialStarted") }
        }
        if bought, key == nil, let jws { await fetchKey(jws) }
    }

    func buy(_ id: String) async {
        guard let p = products[id] else { await say("The App Store isn't answering. Try again in a moment."); return }
        await MainActor.run { busy = id }
        defer { Task { await MainActor.run { self.busy = nil } } }
        do {
            if case .success(let r) = try await p.purchase(), case .verified(let t) = r {
                await t.finish()
                await refresh()
                if id == ProIDs.pro { await fetchKey(r.jwsRepresentation) }
            }
        } catch { await say(error.localizedDescription) }
    }

    func restore() async {
        do { try await AppStore.sync() } catch { await say(error.localizedDescription); return }
        await refresh()
        await say(purchased ? "The full version is back" : "No purchase found on this Apple ID")
    }

    /// The Worker asks Apple about this purchase and answers with a license key for the computers.
    func fetchKey(_ jws: String) async {
        var req = URLRequest(url: ProIDs.keyEndpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["jws": jws])
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let k = o["key"] as? String else { return }
        await MainActor.run { key = k; Pro.storeKey(k); LicenseCheckIn.reset(); checkIn(force: true) }
    }

    /// A key pasted in Settings › Triage Pro: checked here, offline. Returns why it didn't take, or nil.
    @discardableResult func enter(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = LicenseLink.shapeProblem(t) { return t.isEmpty ? "Paste your key first" : p }
        guard LicenseKey.decode(t) != nil else { return "That key doesn't check out. Copy it again from your receipt email, dashes and all." }
        key = t
        Pro.storeKey(t)
        LicenseCheckIn.reset()
        checkIn(force: true)
        // and on to every computer connected right now, as with a key bought here
        for l in Links.shared.all where l.phase == .ready && l.needsKey { carryKey(to: l) }
        return nil
    }

    /// triage://license?key=… or https://triage.fyi/activate#… (a Universal Link): never silent.
    func openLink(_ k: String) {
        let same = key != nil && LicenseKey.decode(k) != nil && LicenseKey.decode(k) == keyInfo
        // a link (from any web page or message) never replaces a key that works: pasting it in Settings does
        if !same, let i = keyInfo, i.active(), LicenseKey.decode(k) != nil {
            unlocked = Unlocked(ok: false, title: "You already have the full version",
                                message: "This phone's key still works, so the link didn't replace it. To use the new key instead, paste it in Settings › Full version.")
            return
        }
        if let e = same ? nil : enter(k) {
            unlocked = Unlocked(ok: false, title: "The full version didn't unlock", message: e + " You can paste it in Settings › Full version.")
            return
        }
        guard let i = keyInfo else { return }
        let computers = Links.shared.all.filter { $0.phase == .ready && $0.supports("license") }.map(\.macName)
        if i.beta && !i.active() {
            unlocked = Unlocked(ok: false, title: LicenseInfo.betaEndedTitle, message: LicenseInfo.betaEndedLine)
            return
        }
        let lines = [i.planName, i.seats, i.founder.map { "Founder #\($0) of 1,000." }, i.beta ? i.updatesLine : nil,
                     computers.isEmpty ? "Connect to a computer and it gets the key too." : "Sending the key to \(computers.joined(separator: ", ")) too."]
        unlocked = Unlocked(ok: true, title: same ? "The full version is already unlocked" : "Full version unlocked", message: lines.compactMap { $0 }.joined(separator: "\n"))
    }

    /// The computer checks Pro for remote requests itself, so a key bought here goes along to each computer this phone
    /// connects to (one person, up to 3 computers). Quietly; once per connection.
    /// And the other way: a computer you entered a key on hands it to this phone (Full control only), so your other
    /// computers get it without you typing it again.
    func ready(_ link: MacLink) {
        if link.needsKey { carryKey(to: link); return }
        guard key == nil, link.mode == "full", link.supports("license") else { return }
        Task { @MainActor in
            guard let d = try? await link.call("license", ["share": true]), let k = d["key"] as? String, key == nil,
                  let i = LicenseKey.decode(k), i.active() else { return }
            key = k
            Pro.storeKey(k)
            LicenseCheckIn.reset()
            checkIn(force: true)
            for l in Links.shared.all where l !== link && l.phase == .ready && l.needsKey { carryKey(to: l) }
        }
    }

    func carryKey(to link: MacLink) {
        guard key != nil, link.supports("license") else { return }
        Task { await unlock(link, quiet: true) }
    }

    /// Hand the key to a computer over the link: it checks it offline, like a key typed there.
    func unlock(_ link: MacLink, quiet: Bool = false) async {
        guard let key else { return }
        do {
            // `auto`: the computer keeps a key it has, and one removed there stays removed
            let d = try await link.call("license", quiet ? ["key": key, "auto": true] : ["key": key])
            if (d["pro"] as? Bool) != false, d["trialDays"] == nil { await say("\(link.macName) has the full version now") }
        } catch { if !quiet { await say(error.localizedDescription) } }
    }

    private func say(_ s: String) async {
        await MainActor.run { note = s }
        try? await Task.sleep(for: .seconds(3))
        await MainActor.run { if note == s { note = nil } }
    }
}

// MARK: - The calm locked state

/// `ProGate("Remote screen") { RemoteScreen(…) }`: the screen when unlocked, the locked card when not.
struct ProGate<Content: View>: View {
    let feature: String
    let content: Content
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var links = Links.shared

    init(_ feature: String, @ViewBuilder content: () -> Content) {
        self.feature = feature
        self.content = content()
    }

    var body: some View {
        if pro.isUnlocked {
            content
        } else {
            ScrollView { ProLocked(feature: feature).padding(20) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.glass900)
        }
    }
}

struct ProLocked: View {
    let feature: String
    @ObservedObject private var pro = Pro.shared

    private var price: String { pro.products[ProIDs.pro]?.displayPrice ?? "$5" }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.fill").font(.title).foregroundStyle(.secondary)
            Text(feature).font(.title3.weight(.semibold))
            Text("Part of the full version — \(price) once." + (pro.trialStarted == nil ? " Try it free for 14 days." : ""))
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { Task { await pro.buy(ProIDs.pro) } } label: {
                Text(pro.busy == ProIDs.pro ? "Buying…" : "Buy").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).disabled(pro.busy != nil)
            if pro.trialStarted == nil {
                Button { Task { await pro.buy(ProIDs.trial) } } label: { Text("Try Free for 14 Days").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).disabled(pro.busy != nil)
            }
            if pro.webLinkAllowed {
                Link("Buy on the web", destination: ProIDs.buyOnWeb).font(.footnote)
            }
            Text("Already have the full version on your computer? Connect to it, and this phone gets it too.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let n = pro.note { Text(n).font(.footnote).foregroundStyle(.orange) }
        }
        .padding(20)
        .frame(maxWidth: 420)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct ProAskSheet: View {
    let ask: ProAsk
    var body: some View {
        VStack(spacing: 12) {
            ProLocked(feature: ask.feature)
            Button("Not now") { Pro.shared.asking = nil }
        }
        .padding()
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Settings › Triage Pro

struct ProSection: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var links = Links.shared

    var body: some View {
        Section {
            if pro.purchased {
                Label("Full version", systemImage: "checkmark.seal.fill").foregroundStyle(Color.phosphor)
            } else if pro.keyUnlocks, let i = pro.keyInfo {
                Label(i.planName, systemImage: "checkmark.seal.fill").foregroundStyle(Color.phosphor)
            } else if let via = pro.viaComputer {
                Label("Full version through \(Computers.display(via))", systemImage: "checkmark.seal.fill").foregroundStyle(Color.phosphor)
            } else if let n = pro.trialDaysLeft {
                Label("Free trial: \(n) day\(n == 1 ? "" : "s") left", systemImage: "hourglass")
            } else if pro.keyRevoked {
                VStack(alignment: .leading, spacing: 4) {
                    Label("This key was turned off", systemImage: "xmark.seal").foregroundStyle(.orange)
                    Text("It was revoked, usually because it was shared publicly, so it doesn't unlock the full version any more. If you bought it, reply to your receipt email and we'll send a new one.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else if pro.betaEnded {
                VStack(alignment: .leading, spacing: 4) {
                    Label(LicenseInfo.betaEndedTitle, systemImage: "heart.fill").foregroundStyle(Color.phosphor)
                    Text(LicenseInfo.betaEndedLine).font(.footnote).foregroundStyle(.secondary)
                }
                if pro.webLinkAllowed { Link("Keep the Full Version, $5 Once", destination: LicenseInfo.betaOfferURL) }
            } else {
                Label("Free: vitals and the widget for one computer", systemImage: "heart")
            }
            // already Pro through a computer: nothing to sell (that read as if Pro was missing)
            if !pro.purchased && !pro.keyUnlocks && pro.viaComputer == nil {
                Button(pro.busy == ProIDs.pro ? "Buying…" : "Buy the Full Version — \(pro.products[ProIDs.pro]?.displayPrice ?? "$5")") {
                    Task { await pro.buy(ProIDs.pro) }
                }
                .disabled(pro.busy != nil)
                if pro.trialStarted == nil {
                    Button("Try Free for 14 Days") { Task { await pro.buy(ProIDs.trial) } }.disabled(pro.busy != nil)
                }
                if pro.webLinkAllowed { Link("Buy on the web", destination: ProIDs.buyOnWeb) }
            }
            if let key = pro.key {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your key for Macs and PCs").font(.caption).foregroundStyle(.secondary)
                    Text(key).font(.caption.monospaced()).textSelection(.enabled)
                }
                Button("Copy Key") { Pasteboard.copyLocal(key) }      // this phone only (no Universal Clipboard), gone in 2 minutes
                if link.phase == .ready, link.supports("license"), link.needsKey {
                    Button("Unlock \(link.macName) Too") { Task { await pro.unlock(link) } }
                }
            }
            if pro.key == nil { KeyEntry() }
            Button("Restore Purchases") { Task { await pro.restore() } }
            if let n = pro.note { Text(n).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("Full version") } footer: {
            if !pro.purchased && !pro.keyUnlocks && pro.viaComputer == nil {
                Text("Remote screen, file actions, AI alerts, and more computers. One purchase covers 3 computers and every phone.")
            }
        }
    }
}

/// Settings › Triage Pro: paste a key bought on the web (or tap "Unlock Triage" in the receipt email instead).
private struct KeyEntry: View {
    @ObservedObject private var pro = Pro.shared
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Have a key? Tap Unlock Triage in your receipt email, or paste it here.").font(.caption).foregroundStyle(.secondary)
            TextField("TRIAGE-XXXXXXXX-…", text: $text, axis: .vertical)
                .font(.caption.monospaced()).lineLimit(2...4)
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                .onSubmit { error = pro.enter(text) }
            HStack {
                Button("Enter Key") { error = pro.enter(text) }.disabled(text.isEmpty)
                Spacer()
                Button("Paste") { text = UIPasteboard.general.string ?? ""; error = pro.enter(text) }
            }
            .buttonStyle(.borderless)
            if let error { Text(error).font(.footnote).foregroundStyle(.orange) }
        }
    }
}
