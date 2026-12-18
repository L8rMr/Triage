import Foundation

/// When to ask for an App Store rating: only once someone clearly uses Triage, never on the first day,
/// at most once per app version (iOS itself also caps it at 3 times a year).
/// The rule: connected on 3 different days, 5 or more connections in all, and the latest one lasted a minute.
enum ReviewAsk {
    private static let d = UserDefaults.standard
    private static let daysKey = "review.days", countKey = "review.count", askedKey = "review.askedVersion"

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    /// A connection reached ready. Returns true when this is a good moment to ask.
    static func connected(now: Date = .now) -> Bool {
        let day = ISO8601DateFormatter.string(from: now, timeZone: .current, formatOptions: [.withFullDate])
        var days = Set(d.stringArray(forKey: daysKey) ?? [])
        days.insert(day)
        d.set(Array(days.sorted().suffix(30)), forKey: daysKey)
        let count = d.integer(forKey: countKey) + 1
        d.set(count, forKey: countKey)
        return should(days: days.count, count: count, asked: d.string(forKey: askedKey), version: version)
    }

    static func should(days: Int, count: Int, asked: String?, version: String) -> Bool {
        days >= 3 && count >= 5 && asked != version
    }

    static func markAsked() { d.set(version, forKey: askedKey) }
}
