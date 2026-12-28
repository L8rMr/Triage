import Foundation

// MARK: - What agents may ping you for (Settings › Phone › AI alerts)
//
// The person picks what counts. The choices are written into the triage-notify skill and every connected tool's note,
// so agents follow them, and quiet hours are enforced here by Triage itself (alerts are held and sent when they end),
// so they hold even for an agent that ignores its instructions. The Windows app has the same keys, text and rules
// (Windows/Triage.Core/Remote/AiPrefs.cs): change both together.

struct PingKind: Identifiable {
    let id: String
    let title: String
    let long: String
    let short: String
}

enum AIPrefs {
    static let kinds: [PingKind] = [
        PingKind(id: "signin", title: "Getting in", long: "a password, passkey, 2FA, or SMS code, \"approve on your other device\", single sign-on, a CAPTCHA or \"are you human\" check.", short: "a sign-in, 2FA code, or CAPTCHA"),
        PingKind(id: "money", title: "Money", long: "confirming a purchase, payment, renewal, or subscription, or a card that has to be entered. They enter card details on screen themselves; never ask them to send you any.", short: "a payment or purchase to confirm"),
        PingKind(id: "permission", title: "Permission", long: "a system or app prompt you can't or must not click yourself: an Allow or privacy prompt, a Windows UAC or admin prompt, an administrator password, a keychain prompt, a permission request from your own tool.", short: "an Allow, admin, or permission prompt you can't click"),
        PingKind(id: "decision", title: "A decision that's theirs", long: "anything irreversible or risky (deleting their data, sending a message or email as them, a force push, deploying to production, spending money), or a choice where guessing wrong would waste their time.", short: "a risky or irreversible decision that's mine"),
        PingKind(id: "hands", title: "Hands needed", long: "plug in a device, insert or touch a security key, unlock or approve something on another device.", short: "something physical (plug in a device, touch a security key)"),
        PingKind(id: "stuck", title: "Truly stuck", long: "you've tried the reasonable fixes and can't go on without information only they have.", short: "being truly stuck"),
    ]

    /// Labels for Settings.
    static let labels: [String: (String, String)] = [
        "signin": ("Sign-ins and codes", "Passwords, 2FA codes, CAPTCHAs"),
        "money": ("Payments", "Purchases, renewals, cards to enter"),
        "permission": ("Permission prompts", "Allow buttons, admin passwords. Also Claude Code's own permission prompts"),
        "decision": ("Decisions that are yours", "Deleting things, sending as you, deploying, spending"),
        "hands": ("Hands needed", "Plug something in, touch a security key"),
        "stuck": ("Stuck", "It tried and can't go on without you"),
    ]

    private static var d: UserDefaults { .standard }

    static func allowed(_ id: String) -> Bool { d.object(forKey: "ai.allow." + id) as? Bool ?? true }
    static func setAllowed(_ id: String, _ on: Bool) { d.set(on, forKey: "ai.allow." + id); changed() }

    /// "never", "asked" (only when the person asks to be told), "always" (every long task).
    static var finished: String {
        get { d.string(forKey: "ai.finished") ?? "asked" }
        set { d.set(newValue, forKey: "ai.finished"); changed() }
    }

    static var rule: String {
        get { d.string(forKey: "ai.customRule") ?? "" }
        set { d.set(clean(newValue), forKey: "ai.customRule"); changed() }
    }

    static var quietOn: Bool {
        get { d.bool(forKey: "ai.quiet.on") }
        set { d.set(newValue, forKey: "ai.quiet.on"); changed() }
    }
    /// Minutes after midnight.
    static var quietStart: Int {
        get { d.object(forKey: "ai.quiet.start") as? Int ?? 23 * 60 }
        set { d.set(newValue, forKey: "ai.quiet.start"); changed() }
    }
    static var quietEnd: Int {
        get { d.object(forKey: "ai.quiet.end") as? Int ?? 7 * 60 }
        set { d.set(newValue, forKey: "ai.quiet.end"); changed() }
    }

    /// Pings from a tool's own hook (Claude Code, Codex) only go out after this many seconds without keyboard or
    /// mouse input here. 0: always. Whatever was picked back when this was in minutes still counts.
    static var awaySeconds: Int {
        get { d.object(forKey: "ai.awaySeconds") as? Int ?? (d.object(forKey: "ai.awayMinutes") as? Int).map { $0 * 60 } ?? 30 }
        set { d.set(awayClean(newValue), forKey: "ai.awaySeconds") }
    }
    static let awayChoices = [0, 15, 30, 60, 120, 300, 600]
    /// 5 seconds to 2 hours; under that it would ping while you read a line.
    static func awayClean(_ s: Int) -> Int { s <= 0 ? 0 : min(max(s, 5), 7200) }
    static func awayText(_ s: Int) -> String { s == 0 ? "Always ping" : s % 60 == 0 ? "\(s / 60) minute\(s == 60 ? "" : "s")" : "\(s) seconds" }

    /// Approve, deny, and answer from the phone. (Only phones with Full control can.)
    static var answer: Bool {
        get { d.object(forKey: "ai.answer") as? Bool ?? true }
        set { d.set(newValue, forKey: "ai.answer"); changed() }
    }
    /// Hold a finished turn so you can send the next instruction from the phone.
    static var reply: Bool {
        get { d.object(forKey: "ai.reply") as? Bool ?? true }
        set { d.set(newValue, forKey: "ai.reply"); changed() }
    }

    /// The last alert from each tool, for Settings: "12:41 · sent".
    static func noteLast(_ from: String?, _ status: String) {
        let key = (from ?? "Your AI").lowercased()
        let line = Date().formatted(date: .omitted, time: .shortened) + " · " + status
        DispatchQueue.main.async {
            var all = d.dictionary(forKey: "ai.lastByTool") as? [String: String] ?? [:]
            all[key] = line
            d.set(all, forKey: "ai.lastByTool")
            NotificationCenter.default.post(name: .aiLastChanged, object: nil)
        }
    }
    static func last(_ name: String) -> String? {
        (d.dictionary(forKey: "ai.lastByTool") as? [String: String])?[name.lowercased()]
    }

    static func clean(_ s: String) -> String {
        let one = s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "<!--", with: "").replacingOccurrences(of: "-->", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(one.prefix(500))
    }

    static func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

    static func quietNow(_ date: Date = Date()) -> Bool {
        guard quietOn, quietStart != quietEnd else { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let now = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return quietStart < quietEnd ? (now >= quietStart && now < quietEnd) : (now >= quietStart || now < quietEnd)
    }

    /// Every change reaches the connected tools right away.
    private static func changed() {
        DispatchQueue.main.async { AIConnect.shared.upgrade() }
    }

    // MARK: Filling in the skill and the note

    static func fill(_ t: String) -> String {
        let on = kinds.filter { allowed($0.id) }
        let off = kinds.filter { !allowed($0.id) }
        var items = on.map { "**\($0.title)**: \($0.long)" }
        var shorts = on.map(\.short)
        switch finished {
        case "always":
            items.append("**Finished**: one ping whenever a task that took more than a few minutes finishes or fails, with the outcome.")
            shorts.append("a long task finishing or failing")
        case "asked":
            items.append("**Finished**, only if they asked to be told or said they were stepping away: one ping when a long task (more than a few minutes) finishes or fails, with the outcome.")
            shorts.append("a long task finishing, if I asked to be told")
        default: break
        }
        let when = items.isEmpty ? "Nothing: the user has turned off every kind of ping in Triage. Don't send any; ask in chat instead."
            : items.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let whenShort = shorts.isEmpty ? "nothing (I've turned them all off)" : list(shorts)
        var dont = off.isEmpty ? "" : "\n- For \(and(off.map { $0.title.lowercased() })): the user turned these off in Triage. Ask in chat instead."
        if finished == "never" { dont += "\n- To say a task finished: the user turned that off." }
        let dontShort = off.isEmpty ? "" : " I've turned off pings for \(list(off.map(\.short)))."
        let r = rule
        let custom = r.isEmpty ? "" : "\n**The user's own rule, which comes before everything below:** \(r)\n"
        let customShort = r.isEmpty ? "" : "My own rule, which comes first: \(r)\n\n"
        let quiet = quietOn ? "The user's quiet hours are \(hhmm(quietStart))–\(hhmm(quietEnd)): alerts sent then are held and delivered when they end (output `Held…`). Still send them when the rules say to.\n\n" : ""
        return t.replacingOccurrences(of: "{WHEN_SHORT}", with: whenShort).replacingOccurrences(of: "{WHEN}", with: when)
            .replacingOccurrences(of: "{DONT_SHORT}", with: dontShort).replacingOccurrences(of: "{DONT}", with: dont)
            .replacingOccurrences(of: "{CUSTOM_SHORT}", with: customShort).replacingOccurrences(of: "{CUSTOM}", with: custom)
            .replacingOccurrences(of: "{QUIET}", with: quiet)
    }

    private static func and(_ a: [String]) -> String {
        a.count <= 1 ? a.joined() : a.dropLast().joined(separator: ", ") + (a.count > 2 ? ", and " : " and ") + a.last!
    }

    private static func list(_ a: [String]) -> String {
        a.count <= 1 ? a.joined() : a.dropLast().joined(separator: "; ") + "; or " + a.last!
    }

    /// Which of Claude Code's own notifications ping the phone (nil: none, so no hook).
    static var claudeMatcher: String? {
        var m: [String] = []
        if allowed("permission") { m.append("permission_prompt") }
        if allowed("decision") || allowed("stuck") { m.append("elicitation_dialog") }
        if finished != "never" || allowed("stuck") { m.append("idle_prompt") }
        return m.isEmpty ? nil : m.joined(separator: "|")
    }
}

extension Notification.Name {
    static let aiLastChanged = Notification.Name("triage.ai.lastChanged")
}
