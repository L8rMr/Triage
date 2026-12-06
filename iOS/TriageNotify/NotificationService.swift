import UserNotifications
import CloudKit

/// iCloud's push for the alerts zone can only say "something changed". This runs as it arrives: it reads the newest
/// alert this phone hasn't shown yet and puts its real words (which computer, what the AI is asking) on the notification.
final class NotificationService: UNNotificationServiceExtension {
    private var handler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        handler = contentHandler
        let c = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        content = c
        Task {
            if let rec = await Self.newest() {
                c.title = rec["title"] as? String ?? "Your AI needs you"
                c.subtitle = rec["computer"] as? String ?? ""
                c.body = rec["message"] as? String ?? ""
                var info = c.userInfo
                info["alertID"] = rec.recordID.recordName
                info["computer"] = rec["computer"] as? String ?? ""
                info["macID"] = rec["macID"] as? String ?? ""
                c.userInfo = info
                Self.markShown(rec.recordID.recordName)
            } else {
                var info = c.userInfo
                info["empty"] = true          // a clean-up, not a new alert: the app hides it if it's open
                c.userInfo = info
                // and with nothing to say, nothing to show or sound (a computer tidying old alerts out of iCloud)
                c.title = ""; c.subtitle = ""; c.body = ""; c.sound = nil
            }
            finish()
        }
    }

    override func serviceExtensionTimeWillExpire() { finish() }

    private func finish() {
        guard let h = handler, let c = content else { return }
        handler = nil
        h(c)
    }

    private static let group = UserDefaults(suiteName: "group.com.alenlvovich.triage")
    private static let zone = CKRecordZone.ID(zoneName: "TriageAlerts", ownerName: CKCurrentUserDefaultName)

    private static var shown: [String: Double] { group?.dictionary(forKey: "ai.shown") as? [String: Double] ?? [:] }

    private static func markShown(_ id: String) {
        var d = shown.filter { Date().timeIntervalSince1970 - $0.value < 7 * 86400 }
        d[id] = Date().timeIntervalSince1970
        group?.set(d, forKey: "ai.shown")
    }

    /// The newest alert from the last half hour that hasn't been on this phone's screen yet.
    private static func newest() async -> CKRecord? {
        let db = CKContainer(identifier: "iCloud.com.alenlvovich.triage").privateCloudDatabase
        guard let ch = try? await db.recordZoneChanges(inZoneWith: zone, since: nil) else { return nil }
        let seen = shown
        return ch.modificationResultsByID.values
            .compactMap { try? $0.get().record }
            .filter { $0.recordType == "TriageAlert" && seen[$0.recordID.recordName] == nil }
            .filter { -(($0["at"] as? Date) ?? $0.creationDate ?? .distantPast).timeIntervalSinceNow < 30 * 60 }
            .max { (($0["at"] as? Date) ?? .distantPast) < (($1["at"] as? Date) ?? .distantPast) }
    }
}
