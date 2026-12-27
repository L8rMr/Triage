import Foundation
import UIKit
import CloudKit
import UserNotifications

// MARK: - "Your AI needs you"
//
// A computer sends an alert when an AI agent on it needs a person. With this app open it arrives over the encrypted
// link and becomes a local notification. With the app closed, the computer leaves a small TriageAlert record in this
// Apple Account's private iCloud database; this phone is subscribed to new ones, so Apple pushes it. Either way,
// tapping it opens that computer's screen. The record is deleted as soon as it lands.

final class AlertCenter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = AlertCenter()
    static let category = "TRIAGE_AI"
    static let subscriptionID = "triage-ai-alerts-zone"

    /// A tapped alert: open this computer's remote screen (cleared once it's on screen).
    @Published var openRemote: String?
    /// …or, for one of the computer's own alerts ("processor over 90%"), the page that shows what's behind it.
    var openPage: AlertPage?
    @Published private(set) var allowed: Bool?          // nil until we've asked iOS
    @Published private(set) var cloudNote = ""
    /// Settings › AI alerts: off keeps the phone quiet (nothing shown, iCloud stops pushing) without touching iOS's permission.
    @Published var enabled: Bool = UserDefaults.standard.object(forKey: "ai.on") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "ai.on")
            Task { if enabled { await refresh() } else { await unsubscribe() } }
        }
    }

    private lazy var db = CKContainer(identifier: CloudIDs.container).privateCloudDatabase

    func setUp() {
        UNUserNotificationCenter.current().delegate = self
        // registered, with a placeholder: when previews are hidden on the Lock Screen, what your AI wrote stays hidden
        UNUserNotificationCenter.current().setNotificationCategories(Set([
            UNNotificationCategory(identifier: Self.category, actions: [], intentIdentifiers: [],
                                   hiddenPreviewsBodyPlaceholder: "Your AI needs you", options: [])
        ] + AskRule.categories))
        Task { await refresh() }
    }

    /// Where notifications stand, and if they're on: make sure iOS and iCloud know to push.
    func refresh() async {
        let st = await UNUserNotificationCenter.current().notificationSettings()
        let ok: Bool? = st.authorizationStatus == .notDetermined ? nil : [.authorized, .provisional, .ephemeral].contains(st.authorizationStatus)
        await MainActor.run { allowed = ok }
        if ok == true && enabled { await subscribe() }
    }

    /// Asked once, the first time a computer that can send alerts is connected (or from Settings).
    func askOnce() {
        guard !UserDefaults.standard.bool(forKey: "ai.asked") else { return }
        UserDefaults.standard.set(true, forKey: "ai.asked")
        Task { await ask() }
    }

    func ask() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refresh()
    }

    /// Apple pushes new TriageAlert records to this phone, even when Triage is closed.
    private func subscribe() async {
        await MainActor.run { UIApplication.shared.registerForRemoteNotifications() }
        guard (try? await CKContainer(identifier: CloudIDs.container).accountStatus()) == .available else {
            await MainActor.run { cloudNote = "Sign in to iCloud on this iPhone to get alerts while Triage is closed." }
            return
        }
        // Ask iCloud whether this phone's sign-up is really there, every launch (a saved flag can't be trusted).
        if (try? await db.subscription(for: Self.subscriptionID)) is CKRecordZoneSubscription {
            await MainActor.run { cloudNote = "" }
            return
        }
        // Watch the whole alerts zone. iCloud production refuses a sign-up for one record type unless it was first made in
        // development, but a zone sign-up (what Apple's own sync uses) is always allowed. The push can't carry the
        // record's words, so it says something general and the notification add-on swaps in the real ones on arrival.
        let sub = CKRecordZoneSubscription(zoneID: CloudIDs.alertZone, subscriptionID: Self.subscriptionID)
        let info = CKSubscription.NotificationInfo()
        info.title = "Your AI needs you"
        info.alertBody = "Tap to see what it's asking."
        info.soundName = "default"
        info.category = Self.category
        info.shouldSendMutableContent = true
        sub.notificationInfo = info
        var why = ""
        do {
            _ = try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: CloudIDs.alertZone)], deleting: [])
            let res = try await db.modifySubscriptions(saving: [sub], deleting: [])
            switch res.saveResults[Self.subscriptionID] {      // a refusal comes back here, not thrown
            case .success?:
                UserDefaults.standard.removeObject(forKey: "ai.subscription")
                await MainActor.run { cloudNote = "" }
                return
            case .failure(let e)?: why = Self.describe(e)
            case nil: why = "iCloud didn't confirm the sign-up"
            }
        } catch { why = Self.describe(error) }
        await MainActor.run { cloudNote = "iCloud alerts aren't on yet: \(why)" }
    }

    private static func describe(_ e: Error) -> String {
        let ns = e as NSError
        return "\(ns.localizedDescription) (CK \(ns.code))"
    }

    // MARK: Arriving

    /// Off: stop iCloud's pushes to this phone (on again signs it back up).
    private func unsubscribe() async {
        _ = try? await db.deleteSubscription(withID: Self.subscriptionID)
        await MainActor.run { cloudNote = "" }
    }

    /// Over the link, from a computer that's connected right now.
    func show(_ b: [String: Any], from computer: String) {
        guard enabled else { return }
        // the computer's own alerts come every way there is: whichever lands first shows it, and the add-on that dresses
        // up iCloud's push is told
        if let id = b["id"] as? String, id.hasPrefix("watch-") {
            let g = UserDefaults(suiteName: SnapStore.group); var shown = g?.dictionary(forKey: "ai.shown") as? [String: Double] ?? [:]
            guard shown[id] == nil else { return }
            shown[id] = Date().timeIntervalSince1970
            g?.set(shown, forKey: "ai.shown")
        }
        AlertLog.shared.add(id: b["id"] as? String ?? UUID().uuidString, title: b["title"] as? String ?? "Your AI needs you",
                            body: b["message"] as? String ?? "", computer: b["computer"] as? String ?? computer)
        let c = UNMutableNotificationContent()
        c.title = b["title"] as? String ?? "Your AI needs you"
        c.subtitle = b["computer"] as? String ?? computer
        c.body = b["message"] as? String ?? ""
        c.sound = .default
        let id = b["id"] as? String ?? UUID().uuidString
        // a computer that lets this phone only look sends the words without the question: no buttons that couldn't work
        c.categoryIdentifier = (b["ask"] == nil ? nil : AskRule.category(id)) ?? Self.category
        if b["ask"] == nil, id.hasPrefix("ask-"), Links.shared.link(for: computer)?.mode == "full" { c.categoryIdentifier = AskRule.category(id) ?? Self.category }
        c.userInfo = ["computer": b["computer"] as? String ?? computer, "macID": b["macID"] as? String ?? ""]
        if id.hasPrefix("ask-") { c.interruptionLevel = .timeSensitive }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// An alert was seen or tapped: clear it out of iCloud, it's done its job.
    func received(_ userInfo: [AnyHashable: Any]) async {
        if let id = userInfo["alertID"] as? String, !id.isEmpty, !id.hasPrefix("watch-") {      // your other phones and iPads read that one too: the computer clears it
            _ = try? await db.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: id, zoneID: CloudIDs.alertZone)])
        }
    }

    /// Anything left over (the phone was off, or the push was dropped): clear it out when the app comes up.
    func sweep() { Task { await collect() } }

    @MainActor private var collecting: Task<Void, Never>?
    /// …written down first: if iOS showed only "Your AI needs you", these are the only words there are. One at a time, so
    /// a tap that waits for this finds what another one just read.
    @MainActor func collect() async {
        if let t = collecting { return await t.value }
        let t = Task {
            guard let ch = try? await db.recordZoneChanges(inZoneWith: CloudIDs.alertZone, since: nil) else { return }
            let new = ch.modificationResultsByID.values.compactMap { try? $0.get().record }.filter { $0.recordType == "TriageAlert" }
            await MainActor.run {
                for r in new where AlertCenter.fresh(r["at"] as? Date ?? r.creationDate) {
                    AlertLog.shared.add(id: r.recordID.recordName, title: r["title"] as? String ?? "Your AI needs you", body: r["message"] as? String ?? "",
                                        computer: r["computer"] as? String ?? "", at: r["at"] as? Date ?? r.creationDate ?? Date())
                }
            }
            let ids = ch.modificationResultsByID.filter { id, r in
                !id.recordName.hasPrefix("watch-") || -((try? r.get().record.creationDate) ?? .distantPast).timeIntervalSinceNow > 30 * 60
            }.map(\.key)
            if !ids.isEmpty { _ = try? await db.modifyRecords(saving: [], deleting: ids) }
        }
        collecting = t; await t.value; collecting = nil
    }
    static func fresh(_ d: Date?, now: Date = Date()) -> Bool { d.map { now.timeIntervalSince($0) < 3600 } ?? false }

    /// What a tapped notification opens. With no details in it (iOS showed iCloud's own words), the newest alert this phone
    /// knows about; with none of those either, the Alerts page. Never nothing.
    static func target(id: String, computer: String?, log: [LoggedAlert], now: Date = Date()) -> AskCenter.Open {
        if let computer, !computer.isEmpty { return .init(id: id, computer: computer) }
        if let a = log.first(where: { $0.end == nil && !$0.computer.isEmpty && !$0.id.hasPrefix("watch-") && fresh(Date(timeIntervalSince1970: $0.t), now: now) }) { return .init(id: a.id, computer: a.computer) }
        return .init(id: AskCenter.Open.list, computer: "")
    }

    private static func computer(in userInfo: [AnyHashable: Any]) -> String? {
        if let c = userInfo["computer"] as? String, !c.isEmpty { return c }
        return nil
    }

    // MARK: UNUserNotificationCenterDelegate
    //
    // These take iOS's "done" themselves instead of being async. Written as async, Swift says "done" from a background
    // thread, and iOS closes the app for it: tapping any notification could crash Triage.

    /// Does the work, then tells iOS it's done, on the main thread as iOS requires.
    static func finish(_ work: @escaping @MainActor () async -> Void, _ done: @escaping () -> Void) {
        Task { @MainActor in await work(); done() }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        let info = notification.request.content.userInfo
        if info["empty"] as? Bool == true { return done([]) }      // the app's own clean-up, nothing new to show
        Task { await received(info) }
        done(enabled ? [.banner, .list, .sound] : [])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        Self.finish({ await self.tapped(response) }, done)
    }

    @MainActor private func tapped(_ response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        Task { await received(info) }
        let content = response.notification.request.content
        guard let name = Self.computer(in: info) else {
            guard [UNNotificationDefaultActionIdentifier, AskRule.open].contains(response.actionIdentifier) else { return }
            await collect(); AlertLog.shared.reload()
            AskCenter.shared.open = Self.target(id: "", computer: nil, log: AlertLog.shared.all)
            return
        }
        let id = info["alertID"] as? String ?? response.notification.request.identifier
        if AskRule.category(id) != nil {
            if let p = AskRule.payload(response.actionIdentifier, id: id, text: (response as? UNTextInputNotificationResponse)?.userText) {
                await AskCenter.shared.fromNotification(p, computer: name, title: content.title)
            } else if [UNNotificationDefaultActionIdentifier, AskRule.open].contains(response.actionIdentifier) {
                AskCenter.shared.open = .init(id: id, computer: name)
            }
            return
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        // connected, and it's one of the computer's own: straight to what's behind it. Anything else opens the alert itself,
        // at once: the computer may be asleep, locked, or a minute from connecting, and its words are already here.
        if let p = AlertPage.of(id), Links.shared.link(for: name)?.phase == .ready { openPage = p; openRemote = name; return }
        AlertLog.shared.add(id: id, title: content.title, body: content.body, computer: name, at: response.notification.date)
        AskCenter.shared.open = Self.target(id: id, computer: name, log: [])
    }
}

/// Where one of the computer's own alerts opens. The id says what it's about ("watch-disk-…"); an agent's alert has no page.
enum AlertPage: String, Identifiable {
    case apps, space, alerts
    var id: String { rawValue }
    static func of(_ id: String) -> AlertPage? {
        let p = id.split(separator: "-")
        guard p.count > 2, p[0] == "watch" else { return nil }
        switch p[1] { case "cpu", "mem", "hot", "heart": return .apps; case "disk": return .space; default: return .alerts }
    }
}

/// Remote notifications need an app delegate: register with Apple, and catch silent wake-ups.
final class TriageAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AlertCenter.shared.setUp()
        AppShortcuts.update()
        return true
    }

    /// The Home Screen shortcuts ("Open Lich") arrive through the scene.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        c.delegateClass = TriageSceneDelegate.self
        return c
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any], fetchCompletionHandler done: @escaping (UIBackgroundFetchResult) -> Void) {
        AlertCenter.finish({ await AlertCenter.shared.received(userInfo) }, { done(.newData) })
    }
}
