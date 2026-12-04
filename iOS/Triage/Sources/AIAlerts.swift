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
    static let subscriptionID = "triage-ai-alerts"

    /// A tapped alert: open this computer's remote screen (cleared once it's on screen).
    @Published var openRemote: String?
    @Published private(set) var allowed: Bool?          // nil until we've asked iOS
    @Published private(set) var cloudNote = ""

    private lazy var db = CKContainer(identifier: CloudIDs.container).privateCloudDatabase

    func setUp() {
        UNUserNotificationCenter.current().delegate = self
        Task { await refresh() }
    }

    /// Where notifications stand, and if they're on: make sure iOS and iCloud know to push.
    func refresh() async {
        let st = await UNUserNotificationCenter.current().notificationSettings()
        let ok: Bool? = st.authorizationStatus == .notDetermined ? nil : [.authorized, .provisional, .ephemeral].contains(st.authorizationStatus)
        await MainActor.run { allowed = ok }
        if ok == true { await subscribe() }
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
        // Ask iCloud whether this phone's sign-up is really there, every launch. A note saved by another build (a
        // development build signs up in iCloud's development setup, which TestFlight and App Store builds don't use)
        // must not stop this one from signing up for real.
        if let have = try? await db.subscription(for: Self.subscriptionID), (have as? CKQuerySubscription)?.zoneID == CloudIDs.zone {
            await MainActor.run { cloudNote = "" }
            return
        }
        // iCloud reports a refused sign-up per item, not as a thrown error, so each try reads its own result. If the full
        // version is refused, simpler ones follow; the first one iCloud takes wins, and a refusal is shown in Settings.
        var why = ""
        for (n, sub) in Self.candidates().enumerated() {
            do {
                let res = try await db.modifySubscriptions(saving: [sub], deleting: [])
                switch res.saveResults[Self.subscriptionID] {
                case .success?:
                    UserDefaults.standard.removeObject(forKey: "ai.subscription")
                    UserDefaults.standard.set(n, forKey: "ai.subscriptionVariant")
                    await MainActor.run { cloudNote = "" }
                    return
                case .failure(let e)?: why = Self.describe(e)
                case nil: why = "iCloud didn't confirm the sign-up"
                }
            } catch { why = Self.describe(error) }
        }
        await MainActor.run { cloudNote = "iCloud alerts aren't on yet: \(why)" }
    }

    /// The sign-ups to try, fullest first.
    private static func candidates() -> [CKQuerySubscription] {
        func make(_ fill: (CKSubscription.NotificationInfo) -> Void) -> CKQuerySubscription {
            let sub = CKQuerySubscription(recordType: "TriageAlert", predicate: NSPredicate(value: true),
                                          subscriptionID: subscriptionID, options: [.firesOnRecordCreation])
            sub.zoneID = CloudIDs.zone
            let info = CKSubscription.NotificationInfo()
            info.soundName = "default"
            fill(info)
            sub.notificationInfo = info
            return sub
        }
        return [
            make { info in      // the words come from the record; these keys (Localizable.strings) just pass them through
                info.titleLocalizationKey = "AI_ALERT_TITLE"; info.titleLocalizationArgs = ["title"]
                info.subtitleLocalizationKey = "AI_ALERT_SUBTITLE"; info.subtitleLocalizationArgs = ["computer"]
                info.alertLocalizationKey = "AI_ALERT_BODY"; info.alertLocalizationArgs = ["message"]
                info.desiredKeys = ["computer", "macID", "os"]
                info.category = category
                info.shouldSendContentAvailable = true      // lets the app tidy the record away even if you never tap it
            },
            make { info in      // no extras
                info.titleLocalizationKey = "AI_ALERT_TITLE"; info.titleLocalizationArgs = ["title"]
                info.alertLocalizationKey = "AI_ALERT_BODY"; info.alertLocalizationArgs = ["message"]
                info.desiredKeys = ["computer"]
            },
            make { info in      // plainest: fixed words
                info.title = "Your AI needs you"
                info.alertBody = "Open Triage to see what it's asking."
                info.desiredKeys = ["computer"]
            },
        ]
    }

    private static func describe(_ e: Error) -> String {
        let ns = e as NSError
        let server = (ns.userInfo[NSLocalizedDescriptionKey] as? String) ?? ns.localizedDescription
        return "\(server) (CK \(ns.code))"
    }

    // MARK: Arriving

    /// Over the link, from a computer that's connected right now.
    func show(_ b: [String: Any], from computer: String) {
        let c = UNMutableNotificationContent()
        c.title = b["title"] as? String ?? "Your AI needs you"
        c.subtitle = b["computer"] as? String ?? computer
        c.body = b["message"] as? String ?? ""
        c.sound = .default
        c.categoryIdentifier = Self.category
        c.userInfo = ["computer": b["computer"] as? String ?? computer, "macID": b["macID"] as? String ?? ""]
        let id = b["id"] as? String ?? UUID().uuidString
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// A push from iCloud (app in the background or just woken): delete the record, it's done its job.
    func received(_ userInfo: [AnyHashable: Any]) async {
        guard let n = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification,
              let id = n.recordID else { return }
        _ = try? await db.modifyRecords(saving: [], deleting: [id])
    }

    /// Anything left over (the phone was off, or the push was dropped): clear it out when the app comes up.
    func sweep() {
        Task {
            let q = CKQuery(recordType: "TriageAlert", predicate: NSPredicate(value: true))
            guard let res = try? await db.records(matching: q, inZoneWith: CloudIDs.zone, resultsLimit: 50) else { return }
            let ids = res.matchResults.map { $0.0 }
            if !ids.isEmpty { _ = try? await db.modifyRecords(saving: [], deleting: ids) }
        }
    }

    private static func computer(in userInfo: [AnyHashable: Any]) -> String? {
        if let c = userInfo["computer"] as? String, !c.isEmpty { return c }
        if let n = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification {
            return n.recordFields?["computer"] as? String
        }
        return nil
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let info = notification.request.content.userInfo
        Task { await received(info) }
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        Task { await received(info) }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier, let name = Self.computer(in: info) else { return }
        await MainActor.run { openRemote = name }
    }
}

/// Remote notifications need an app delegate: register with Apple, and catch silent wake-ups.
final class TriageAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AlertCenter.shared.setUp()
        return true
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        await AlertCenter.shared.received(userInfo)
        return .newData
    }
}
