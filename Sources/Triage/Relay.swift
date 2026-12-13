import Foundation
import CryptoKit
import Security
import SwiftUI
import CoreImage

// MARK: - The Triage relay: iCloud's jobs, for phones without iCloud (Android)
//
// The iPhone finds this Mac anywhere, knocks, pairs from anywhere and gets AI alerts with the app closed, all through
// the user's iCloud. A phone without iCloud gets the same through Triage's own Worker (Tools/license/worker/src/relay.js),
// a blind mailbox and push sender. Each pairing has one mailbox, named and keyed from the pairing secret only the phone
// and this Mac hold:
//   auth = HKDF(secret, "triage-relay-auth-v1")   signs requests (HMAC-SHA256); filed with the Worker once
//   id   = hex(SHA-256(auth))[0..32]              the mailbox name
//   key  = HKDF(secret, "triage-relay-key-v1")    ChaChaPoly for every envelope, bound to its kind ("alert", "card"…)
// The Worker (and Google, which carries the push) only ever sees ids, push tokens and ciphertext.
// Only phones that asked for it (`pushRegister`, sent by Triage for Android) get a mailbox; iPhones keep using iCloud.

struct RelayKeys {
    let auth: Data
    let id: String
    let key: SymmetricKey

    init(secret: Data) {
        let s = SymmetricKey(data: secret)
        let a = HKDF<SHA256>.deriveKey(inputKeyMaterial: s, salt: Data(), info: Data("triage-relay-auth-v1".utf8), outputByteCount: 32)
        auth = a.withUnsafeBytes { Data($0) }
        id = SHA256.hash(data: auth).prefix(16).map { String(format: "%02x", $0) }.joined()
        key = HKDF<SHA256>.deriveKey(inputKeyMaterial: s, salt: Data(), info: Data("triage-relay-key-v1".utf8), outputByteCount: 32)
    }

    static func aad(_ kind: String) -> Data { Data("triage-relay-v1:\(kind)".utf8) }

    func seal(_ kind: String, _ plain: Data) -> String? {
        (try? ChaChaPoly.seal(plain, using: key, authenticating: Self.aad(kind)))?.combined.base64EncodedString()
    }

    func open(_ kind: String, _ env: String) -> [String: Any]? {
        guard let d = Data(base64Encoded: env), let box = try? ChaChaPoly.SealedBox(combined: d),
              let plain = try? ChaChaPoly.open(box, using: key, authenticating: Self.aad(kind)) else { return nil }
        return (try? JSONSerialization.jsonObject(with: plain)) as? [String: Any]
    }

    /// x-triage-sig: HMAC(auth, "METHOD\nPATH\nTIME\nhex(SHA-256(body))").
    func sign(_ method: String, _ path: String, _ time: Int, _ body: Data) -> String {
        let h = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        let msg = Data("\(method)\n\(path)\n\(time)\n\(h)".utf8)
        return HMAC<SHA256>.authenticationCode(for: msg, using: SymmetricKey(data: auth)).map { String(format: "%02x", $0) }.joined()
    }
}

final class Relay {
    static let shared = Relay()
    static let base = UserDefaults.standard.string(forKey: "relay.url") ?? "https://triage.fyi/api/relay"
    private let q = DispatchQueue(label: "triage.relay")
    private var timer: Timer?
    private var knockDelay: TimeInterval = 3
    private var warmUntil = Date()
    /// mailbox id → (signature of the card sent, when). Kept across launches so a restart doesn't rewrite KV.
    private var lastCard: [String: (String, Date)] = {
        var m: [String: (String, Date)] = [:]
        for (id, v) in UserDefaults.standard.dictionary(forKey: "relay.lastCard") ?? [:] {
            if let a = v as? [Any], a.count == 2, let s = a[0] as? String, let t = a[1] as? Double { m[id] = (s, Date(timeIntervalSince1970: t)) }
        }
        return m
    }()
    private func rememberCard(_ id: String, _ sig: String) {     // on q
        lastCard[id] = (sig, Date())
        UserDefaults.standard.set(lastCard.mapValues { [$0.0, $0.1.timeIntervalSince1970] as [Any] }, forKey: "relay.lastCard")
    }
    private var served: Set<String> = []

    private init() {}

    // MARK: Phones with a mailbox (on any thread)

    private static let devicesKey = "relay.devices", queueKey = "relay.queue"

    /// deviceID → ["token": FCM token?, "at": seconds]
    private var devices: [String: [String: Any]] {
        get { UserDefaults.standard.dictionary(forKey: Self.devicesKey) as? [String: [String: Any]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.devicesKey) }
    }

    var hasDevices: Bool { q.sync { !liveDevices.isEmpty } }

    /// Phones that registered and are still paired (forgetting a phone on the Mac takes its mailbox with it).
    private var liveDevices: [String: [String: Any]] { devices.filter { RemoteServer.shared.secret(for: $0.key) != nil } }

    private func keys(_ device: String) -> RelayKeys? { RemoteServer.shared.secret(for: device).map { RelayKeys(secret: $0) } }

    /// `pushRegister` from a phone: where to push, and keep alerts for it until it's back. Then hand over what waited.
    func register(device: String?, token: String?, session: RemoteSession) {
        guard let device, let k = keys(device) else { return }
        q.async {
            var d = self.devices
            var e: [String: Any] = ["at": Date().timeIntervalSince1970]
            if let token, !token.isEmpty { e["token"] = token }
            d[device] = e
            self.devices = d
            let waiting = self.takeQueued(for: device)
            RemoteServer.shared.queue.async { waiting.forEach { session.push("alert", $0) } }
            if !waiting.isEmpty { RemoteServer.shared.record(session.deviceName, "Handed over \(waiting.count) alert\(waiting.count == 1 ? "" : "s") kept while it was away") }
        }
        Task {
            _ = await post("/register", body: ["id": k.id, "auth": k.auth.base64EncodedString()], keys: nil)
            await publishCard(force: false)      // only if this mailbox's card changed or is a day old
        }
        DispatchQueue.main.async { self.start() }
    }

    // MARK: Alerts: push now, and keep until the phone is back

    private func takeQueued(for device: String) -> [[String: Any]] {     // on q
        let now = Date().timeIntervalSince1970
        let all = (UserDefaults.standard.array(forKey: Self.queueKey) as? [[String: Any]] ?? []).filter { now - ($0["at"] as? Double ?? 0) < 86_400 }
        let mine = all.filter { $0["device"] as? String == device }.compactMap { $0["body"] as? [String: Any] }
        UserDefaults.standard.set(all.filter { $0["device"] as? String != device }, forKey: Self.queueKey)
        return mine
    }

    private func enqueue(_ body: [String: Any], for device: String) {     // on q
        var all = UserDefaults.standard.array(forKey: Self.queueKey) as? [[String: Any]] ?? []
        all.append(["device": device, "body": body, "at": Date().timeIntervalSince1970])
        let mine = all.filter { $0["device"] as? String == device }
        if mine.count > 20, let oldest = mine.first, let i = all.firstIndex(where: { ($0["at"] as? Double) == (oldest["at"] as? Double) && $0["device"] as? String == device }) { all.remove(at: i) }
        UserDefaults.standard.set(all, forKey: Self.queueKey)
    }

    /// No phone took the alert over the link: push it to every phone with a mailbox, and keep it for their next
    /// connection. Answers how many pushes Firebase took and how many phones it's kept for.
    func deliver(_ body: [String: Any]) async -> (pushed: Int, kept: Int) {
        let list: [(String, String?)] = q.sync {
            let l = liveDevices
            for id in l.keys { enqueue(RemoteAPI.jsonSafe(body) as? [String: Any] ?? body, for: id) }
            return l.map { ($0.key, $0.value["token"] as? String) }
        }
        guard let plain = try? JSONSerialization.data(withJSONObject: RemoteAPI.jsonSafe(body)) else { return (0, list.count) }
        var pushed = 0
        for (device, token) in list {
            guard let token, let k = keys(device), let env = k.seal("alert", plain) else { continue }
            let (code, o) = await post("/push", body: ["token": token, "env": env], keys: k)
            if code == 200 { pushed += 1 }
            else if code == 410 || o?["gone"] as? Bool == true {           // the app was uninstalled: stop pushing there
                q.async { var d = self.devices; d[device]?["token"] = nil; self.devices = d }
            }
        }
        return (pushed, list.count)
    }

    // MARK: Route cards and knocks (what the iPhone reads from iCloud)

    /// Every few seconds while a phone has been around lately, once a minute otherwise.
    func warm() {
        DispatchQueue.main.async {
            self.warmUntil = Date().addingTimeInterval(RelayPolicy.warmFor)
            if self.timer != nil, self.knockDelay > RelayPolicy.fast { self.schedule(after: RelayPolicy.fast) }
        }
    }

    /// On main.
    func start() {
        guard timer == nil, hasDevices else { return }
        knockDelay = 3
        schedule(after: 2)
    }

    private func schedule(after d: TimeInterval) {      // on main
        timer?.invalidate()
        knockDelay = d
        timer = Timer.scheduledTimer(withTimeInterval: d, repeats: false) { [weak self] _ in Task { await self?.tick() } }
    }

    private var lastPublish = Date.distantPast

    /// The last time any Android phone registered or knocked ("at" in relay.devices).
    private var lastAndroidSeen: Date? {
        q.sync { liveDevices.values.compactMap { $0["at"] as? Double }.max().map { Date(timeIntervalSince1970: $0) } }
    }

    private func tick() async {
        let exposed = await MainActor.run { RemoteServer.shared.exposed }
        if exposed && hasDevices {
            let served = await serveKnocks()
            if Date().timeIntervalSince(lastPublish) > RelayPolicy.checkEvery { await publishCard(force: false) }
            let lastAndroid = lastAndroidSeen
            await MainActor.run {
                if served { self.warmUntil = Date().addingTimeInterval(RelayPolicy.warmFor) }
                self.schedule(after: RelayPolicy.knockDelay(now: Date(), warmUntil: self.warmUntil, current: self.knockDelay, lastAndroid: lastAndroid))
            }
        } else {
            await MainActor.run { self.timer?.invalidate(); self.timer = nil }
        }
    }

    /// This Mac's card, with the address STUN sees when the router has no UDP door (as the iCloud record has it).
    private func card() async -> [String: Any] {
        var c = Reach.card()
        if c["publicPort"] == nil, CloudPresence.shared.quicOpen, let a = await Stun.query(localPort: CloudIDs.quicPort) {
            c["publicHost"] = a.host; c["publicPort"] = a.port
        }
        c["seen"] = Date().timeIntervalSince1970
        return c
    }

    func publishCard(force: Bool) async {
        guard await MainActor.run(body: { RemoteServer.shared.exposed }) else { return }
        lastPublish = Date()
        // the change check uses the router-only card (no STUN address, no temporary IPv6): see RelayPolicy
        let sig = RelayPolicy.signature(Reach.card())
        let todo = q.sync { () -> [(String, RelayKeys)] in
            liveDevices.keys.compactMap { d in keys(d).map { (d, $0) } }
                .filter { force || RelayPolicy.shouldSend(sig: sig, last: lastCard[$0.1.id].map { (sig: $0.0, at: $0.1) }) }
        }
        guard !todo.isEmpty else { return }
        let c = await card()                       // the full card, STUN address and IPv6 included
        guard let plain = try? JSONSerialization.data(withJSONObject: c) else { return }
        for (_, k) in todo {
            guard let env = k.seal("card", plain) else { continue }
            if (await post("/box/card", body: ["env": env], keys: k, method: "PUT")).0 == 200 { q.sync { rememberCard(k.id, sig) } }
        }
    }

    /// A phone away from home asked (through its mailbox) for a door: open the router toward it, answer with our address.
    private func serveKnocks() async -> Bool {
        var any = false
        for device in q.sync(execute: { Array(liveDevices.keys) }) {
            guard let k = keys(device), let env = await get("/box/knock", keys: k), let o = k.open("knock", env),
                  let ph = o["phoneHost"] as? String, let pp = o["phonePort"] as? Int, let at = o["at"] as? Double,
                  Date().timeIntervalSince1970 - at < 30 else { continue }
            let tag = "\(k.id)@\(at)"
            if q.sync(execute: { served.contains(tag) }) { continue }
            q.sync { _ = served.insert(tag) }
            var me = PortMap.udp.mapped
            if me == nil { me = await Stun.query(localPort: CloudIDs.quicPort) }
            Punch.knock(from: CloudIDs.quicPort, to: ph, port: pp)
            var door: [String: Any] = ["at": Date().timeIntervalSince1970]
            if let me { door["macHost"] = me.host; door["macPort"] = me.port }
            if let plain = try? JSONSerialization.data(withJSONObject: door), let denv = k.seal("door", plain) {
                _ = await post("/box/door", body: ["env": denv], keys: k, method: "PUT")
            }
            _ = await post("/box/knock", body: nil, keys: k, method: "DELETE")
            RemoteServer.shared.record("Phone", "Opened a direct internet connection (relay knock)")
            q.sync { var d = devices; d[device]?["at"] = Date().timeIntervalSince1970; devices = d }    // still around
            any = true
        }
        return any
    }

    // MARK: Pair from anywhere (what same-iCloud pairing is to the iPhone)

    struct Invite { let token: Data; let id: String; let until: Date; var fails = 0 }
    private var invite: Invite?

    static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    static func code(_ token: Data) -> String {
        var bits = 0, n = 0, s = ""
        for b in token {
            bits = (bits << 8) | Int(b); n += 8
            while n >= 5 { s.append(alphabet[(bits >> (n - 5)) & 31]); n -= 5 }
        }
        return stride(from: 0, to: s.count, by: 4).map { i in String(Array(s)[i..<min(i + 4, s.count)]) }.joined(separator: "-")
    }

    static func inviteID(_ t: Data) -> String {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: t), salt: Data(), info: Data("triage-invite-id-v1".utf8), outputByteCount: 16)
            .withUnsafeBytes { Data($0) }.map { String(format: "%02x", $0) }.joined()
    }

    /// A one-time code, good for 10 minutes: this Mac's card goes to the relay sealed with it. Answers (code, QR text).
    func makeInvite() async throws -> (code: String, qr: String) {
        guard await MainActor.run(body: { RemoteServer.shared.exposed }) else { throw RemoteError(message: "Turn on Reach this Mac from anywhere first") }
        var bytes = [UInt8](repeating: 0, count: 10)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let t = Data(bytes)
        let id = Self.inviteID(t)
        let key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: t), salt: Data(), info: Data("triage-invite-key-v1".utf8), outputByteCount: 32)
        let c = await card()
        guard let plain = try? JSONSerialization.data(withJSONObject: c),
              let env = (try? ChaChaPoly.seal(plain, using: key, authenticating: RelayKeys.aad("invite")))?.combined.base64EncodedString() else {
            throw RemoteError(message: "Couldn't seal the invite")
        }
        let (code, _) = await post("/invite/\(id)", body: ["env": env], keys: nil, method: "PUT")
        guard code == 200 else { throw RemoteError(message: code == 503 ? "The Triage relay isn't set up yet" : "Couldn't reach the Triage relay (\(code))") }
        q.sync { invite = Invite(token: t, id: id, until: Date().addingTimeInterval(600)) }
        RemoteServer.shared.record("This Mac", "Made a code to pair a phone from anywhere (10 minutes)")
        let code16 = Self.code(t)
        return (code16, "triage://invite?c=\(code16.replacingOccurrences(of: "-", with: ""))&m=\(RemoteServer.macID)")
    }

    /// The token a phone's hello names, while that invite is open.
    func inviteToken(for id: String) -> Data? {
        q.sync { invite.flatMap { $0.id == id && Date() < $0.until ? $0.token : nil } }
    }

    func inviteUsed() {
        let id = q.sync { () -> String? in defer { invite = nil }; return invite?.id }
        if let id { Task { _ = await post("/invite/\(id)", body: nil, keys: nil, method: "DELETE") } }
    }

    func inviteFailed() {
        let gone = q.sync { () -> Bool in
            invite?.fails += 1
            if (invite?.fails ?? 0) >= 3 { invite = nil; return true }
            return false
        }
        if gone { RemoteServer.shared.record("This Mac", "Pair-from-anywhere code cancelled after three wrong tries") }
    }

    // MARK: HTTP

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        return URLSession(configuration: c)
    }()

    private func post(_ sub: String, body: [String: Any]?, keys k: RelayKeys?, method: String = "POST") async -> (Int, [String: Any]?) {
        guard let url = URL(string: Self.base + sub) else { return (0, nil) }
        var r = URLRequest(url: url)
        r.httpMethod = method
        let data = body.flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data()
        if body != nil { r.httpBody = data; r.setValue("application/json", forHTTPHeaderField: "content-type") }
        if let k {
            let t = Int(Date().timeIntervalSince1970)
            r.setValue(k.id, forHTTPHeaderField: "x-triage-relay")
            r.setValue(String(t), forHTTPHeaderField: "x-triage-time")
            r.setValue(k.sign(method, url.path, t, data), forHTTPHeaderField: "x-triage-sig")
        }
        guard let (d, resp) = try? await session.data(for: r) else { return (0, nil) }
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0, (try? JSONSerialization.jsonObject(with: d)) as? [String: Any])
    }

    private func get(_ sub: String, keys k: RelayKeys) async -> String? {
        let (code, o) = await post(sub, body: nil, keys: k, method: "GET")
        return code == 200 ? o?["env"] as? String : nil
    }
}

// MARK: - Settings › iPhone › Pair from anywhere

struct InviteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var made: (code: String, qr: String)?
    @State private var why: String?

    var body: some View {
        VStack(spacing: 14) {
            Text("Pair a phone from anywhere").font(.system(size: 17, weight: .semibold))
            if let made {
                if let img = Self.qr(made.qr) {
                    Image(decorative: img, scale: 1).interpolation(.none).resizable().frame(width: 180, height: 180)
                        .padding(10).background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Text(made.code).font(.system(size: 24, weight: .bold, design: .monospaced)).kerning(2).textSelection(.enabled)
                Text("In Triage on the phone: Away from your computer? Pair with its code. Scan this or type the code. It works once, for the next 10 minutes, and only travels sealed: the relay can't read it.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 340)
            } else if let why {
                Text(why).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 340)
            } else {
                ProgressView().controlSize(.small)
            }
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
        .padding(24)
        .task {
            do { made = try await Relay.shared.makeInvite() } catch { why = (error as? RemoteError)?.message ?? error.localizedDescription }
        }
    }

    static func qr(_ text: String) -> CGImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(text.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }
}
