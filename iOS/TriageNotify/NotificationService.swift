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
                let id = rec.recordID.recordName
                if id.hasPrefix("ask-") {
                    // buttons by what the id allows, the same as AskRule in the app
                    let k = id.dropFirst(4).prefix(2)
                    c.categoryIdentifier = k == "p-" ? "TRIAGE_ASK_P" : k == "r-" ? "TRIAGE_ASK_R" : "TRIAGE_ASK_L"
                    c.interruptionLevel = .timeSensitive
                }
                Self.markShown(id)
                Self.log(id: id, title: c.title, body: c.body, computer: c.subtitle)
            } else {
                var info = c.userInfo
                info["empty"] = true          // a clean-up, not a new alert: the app hides it if it's open
                c.userInfo = info
                await Self.clearSettled()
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

    /// Alerts in the app keeps what came in while Triage was closed (AlertLog reads the same list).
    private static func log(id: String, title: String, body: String, computer: String) {
        var l = group?.array(forKey: "alerts.log") as? [[String: Any]] ?? []
        guard !l.contains(where: { $0["id"] as? String == id }) else { return }
        l.insert(["id": id, "t": Date().timeIntervalSince1970, "title": title, "body": body, "computer": computer], at: 0)
        group?.set(Array(l.prefix(60)), forKey: "alerts.log")
    }

    /// A question that's gone from iCloud was answered somewhere: take its notification down too.
    private static func clearSettled() async {
        let n = UNUserNotificationCenter.current()
        let asks = await n.deliveredNotifications().filter { ($0.request.content.userInfo["alertID"] as? String)?.hasPrefix("ask-") == true }
        guard !asks.isEmpty, let ch = try? await CKContainer(identifier: "iCloud.com.alenlvovich.triage").privateCloudDatabase.recordZoneChanges(inZoneWith: zone, since: nil) else { return }
        let left = Set(ch.modificationResultsByID.keys.map(\.recordName))
        n.removeDeliveredNotifications(withIdentifiers: asks.filter { !left.contains($0.request.content.userInfo["alertID"] as? String ?? "") }.map(\.request.identifier))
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
