import Foundation

// Secrets Sweep: passwords and keys left lying around in ordinary files.
//
// Reading only: a file's text goes in, and what looks like a real key comes out, already hidden. Two kinds: keys with a shape
// of their own (sk-ant-…, ghp_…), which are sure; and "password = …" in code or settings, which has to look random enough
// and not like an example. Pure, so every case is tested (`Triage --sweep-check`). Windows has the same
// (Triage.Core/Sweep/SecretRead.cs): change both together.

/// what: "GitHub token". shown: "ghp_••••4f2a". secret never leaves this file and SecretSweep.
struct SecretHit { var what: String, shown: String, line: Int, sure: Bool, secret: String }

enum SecretRead {
    /// hint: plain text that has to be in the file at all, so most files cost one quick look.
    private static let shapes: [(what: String, re: String, hint: String)] = [
        ("Anthropic key", #"\bsk-ant-(?:api|admin|oat|ort)\d\d-[\w-]{40,}"#, "sk-ant-"), ("OpenAI key", #"\bsk-(?:proj|svcacct|admin)-[\w-]{40,}|\bsk-[A-Za-z0-9]{20}T3BlbkFJ[A-Za-z0-9]{20}\b"#, "sk-"),
        ("GitHub token", #"\bgh[pousr]_[A-Za-z0-9]{36,}\b|\bgithub_pat_\w{60,}"#, "gh"), ("GitLab token", #"\bgl(?:pat|ptt|rt|dt)-[\w-]{20,}"#, "gl"),
        ("AWS key", #"\b(?:AKIA|ASIA)[A-Z2-7]{16}\b"#, "IA"), ("Google API key", #"\bAIza[\w-]{35}(?![\w-])"#, "AIza"), ("Google sign-in secret", #"\bGOCSPX-[\w-]{28}(?![\w-])"#, "GOCSPX-"),
        ("Slack token", #"\bxox[abeoprs]-[\w-]{20,}"#, "xox"), ("Slack webhook", #"https://hooks\.slack\.com/(?:services|workflows)/[\w/-]{30,}"#, "hooks.slack.com"), ("Discord webhook", #"https://(?:\w+\.)?discord(?:app)?\.com/api/webhooks/\d{15,}/[\w-]{50,}"#, "/api/webhooks/"),
        ("Stripe key", #"\b[rs]k_live_[A-Za-z0-9]{20,}"#, "k_live_"), ("SendGrid key", #"\bSG\.[\w-]{20,24}\.[\w-]{39,50}"#, "SG."), ("Twilio key", #"\bSK[0-9a-f]{32}\b"#, "SK"), ("npm token", #"\bnpm_[A-Za-z0-9]{36}\b"#, "npm_"), ("PyPI token", #"\bpypi-AgEIcHlwaS5vcmc[\w-]{50,}"#, "pypi-"),
        ("Hugging Face token", #"\bhf_[A-Za-z]{34}\b"#, "hf_"), ("Cloudflare token", #"\bcf(?:ut|k|at)_[A-Za-z0-9]{40,}\b"#, "cf"), ("DigitalOcean token", #"\bdo[opr]_v1_[0-9a-f]{64}\b"#, "_v1_"), ("Telegram bot token", #"\b\d{8,10}:AA[\w-]{33}(?![\w-])"#, ":AA"), ("Shopify token", #"\bshp(?:at|ca|pa|ss)_[0-9a-fA-F]{32}\b"#, "shp"),
        ("Supabase key", #"\bsb_secret_[\w-]{20,}|\bsbp_[0-9a-f]{40}\b"#, "sb"), ("Groq key", #"\bgsk_[A-Za-z0-9]{50,}\b"#, "gsk_"), ("xAI key", #"\bxai-[A-Za-z0-9]{70,}\b"#, "xai-"), ("Private key", #"-----BEGIN (?:[A-Z]+ )*PRIVATE KEY(?: BLOCK)?-----"#, "PRIVATE KEY"),
        ("Password in a web address", #"\b(?:https?|ftp|postgres(?:ql)?|mysql|mariadb|mongodb(?:\+srv)?|rediss?|amqps?|smtps?)://[^\s:/@'"<>]{0,60}:([^\s/@'"<>]{4,200})@[\w.-]+"#, "://"),
    ]
    private static let named = #"(?<![A-Za-z])([\w.-]{0,40}?(?:passw(?:or)?d|passwd|pwd|secret|api[_-]?key|access[_-]?key|auth[_-]?token|access[_-]?token|refresh[_-]?token|bot[_-]?token|private[_-]?key|client[_-]?secret|credential)[\w-]{0,20})["']?\s*(?::=|=>|[:=])\s*(?:(["'`])([^"'`\r\n]{6,300})\2|([^\s"'`,;#(){}\[\]<>]{8,300}))"#
    private static let bearer = #"\b(?:Bearer|Basic)\s+([A-Za-z0-9_\-.=+/]{24,400})"#
    private static let example = #"example|sample|placeholder|change[_-]?me|your[_ -]|<.*>|\$\{|\{\{|^\$|^%|xxxx|\*{3}|\.{3}|•|dummy|fake|foobar|lorem|todo|redacted|removed|insert|replace|^(true|false|null|none|undefined|string|password|secret|token|test\w{0,6}|admin|root|user\w*|localhost|postgres|required|optional|enabled|disabled)$|process\.env|os\.environ|getenv|import\.meta|env\(|secrets?\.|vault|keychain|1234567|abcdef|0{8}|^op://"#
    private static let words = "pass|pwd|secret|key|token|credential|bearer |basic "
    static let longestLine = 4000

    /// loose: settings files and shell history, where a value has no quotes around it.
    static func text(_ text: String, loose: Bool) -> [SecretHit] { read(text, loose: loose, shapesOnly: false) }
    /// Only keys with a shape of their own.
    static func sure(_ text: String) -> [SecretHit] { read(text, loose: false, shapesOnly: true) }
    private static func read(_ text: String, loose: Bool, shapesOnly: Bool) -> [SecretHit] {
        let t = text as NSString, n = t.length; var o: [(at: Int, hit: SecretHit)] = [], seen: [String] = []
        // where each line starts, only worked out once something's been found
        var starts: [Int]?
        func line(_ at: Int) -> Int {
            if starts == nil { var s = [0], k = 0; while case let r = t.range(of: "\n", range: NSRange(location: k, length: n - k)), r.location != NSNotFound { s.append(r.location + 1); k = r.location + 1 }; starts = s }
            var lo = 0, hi = starts!.count; while lo < hi { let mid = (lo + hi) / 2; if starts![mid] <= at { lo = mid + 1 } else { hi = mid } }; return lo
        }
        func add(_ what: String, _ secret: String, _ sure: Bool, _ at: Int) { if o.count < 200, !seen.contains(secret) { seen.append(secret); o.append((at, SecretHit(what: what, shown: hide(secret), line: line(at), sure: sure, secret: secret))) } }
        func known(_ v: String) -> Bool { seen.contains { $0.contains(v) || v.contains($0) } }

        for s in shapes where t.range(of: s.hint, options: .literal).location != NSNotFound {
            for m in Rx.of(s.re, false).matches(in: text, range: NSRange(location: 0, length: n)) {
                let own = m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound, v = t.substring(with: own ? m.range(at: 1) : m.range)
                if s.what == "Private key" { if let k = body(t, m.range.location + m.range.length) { add(s.what, v + "|" + k, true, m.range.location) } }
                else if !Rx.has(v, example), s.what != "Password in a web address" || likely(v, 4) { add(s.what, v, true, m.range.location) }
            }
        }
        if shapesOnly { return o.sorted { $0.at < $1.at }.map(\.hit) }
        // then "password = …", only on lines that say something like it
        var next = 0
        for w in Rx.of(words).matches(in: text, range: NSRange(location: 0, length: n)) where w.range.location >= next {
            var l = t.lineRange(for: NSRange(location: w.range.location, length: 0)); next = l.location + l.length; l.length = min(l.length, longestLine)
            for m in Rx.of(named).matches(in: text, options: [.withTransparentBounds], range: l) {
                let quoted = m.range(at: 2).location != NSNotFound, name = t.substring(with: m.range(at: 1)); var v = t.substring(with: quoted ? m.range(at: 3) : m.range(at: 4))
                while let c = v.last, "\\.)".contains(c) { v.removeLast() }
                if !quoted && !loose || v.isEmpty || known(v) || Rx.has(v, example) || notIt(name) { continue }
                let pass = Rx.has(name, "passw|passwd|pwd")
                if pass ? likely(v, 6) : random(v) { add(pass ? "Password" : "Key or token", v, false, m.range.location) }
            }
            for m in Rx.of(bearer, false).matches(in: text, range: l) { let v = t.substring(with: m.range(at: 1)); if !Rx.has(v, example), random(v), !known(v) { add("Key or token", v, false, m.range.location) } }
        }
        return o.sorted { $0.at < $1.at }.map(\.hit)
    }

    /// The key itself, after its heading: on the same line (in JSON), or within the next few. nil: only the heading, as in instructions.
    private static func body(_ t: NSString, _ at: Int) -> String? {
        let s = t.substring(with: NSRange(location: at, length: min(2000, t.length - at))).components(separatedBy: "\n").prefix(6).joined(separator: "\n")
        guard let k = Rx.all(s, "[A-Za-z0-9+/=]{40,}", fold: false).first?[0], !Rx.has(k, example), bits(k) > 3 else { return nil }
        return k
    }
    /// "passwordField", "secretName", "tokenUrl": about one, not one.
    private static func notIt(_ name: String) -> Bool { Rx.has(name, #"(field|label|name|url|uri|path|file|hint|text|type|id|length|policy|reset|error|message|placeholder|regex|pattern|input|column|header|prefix|suffix|count|limit|expir\w*|ttl|hash(ed)?|public\w*|publishable\w*)$"#) }
    /// Something a person might really use as a password: not a word from code.
    private static func likely(_ v: String, _ least: Int) -> Bool {
        v.count >= least && v.count <= 128 && !v.contains(" ") && !Rx.has(v, example) && Rx.has(v, #"[0-9!@#$%^&*+=?~]"#) && v.contains(where: \.isLetter) && !Rx.has(v, #"^[a-z]+([A-Z][a-z]+)+\d?$|^[\w.]+\(|^\w+(\.\w+)+$|^/|^\\|://"#, fold: false)
    }
    /// Random enough to be a key: made by a machine, not a name.
    private static func random(_ v: String) -> Bool {
        if v.count < 16 || v.contains(" ") || v.contains("://") || !v.hasPrefix("eyJ") && Rx.has(v, #"^[\w-]+(\.[a-zA-Z_][\w-]*)+$"#, fold: false) || Rx.has(v, #"^[/~.\\]|^[A-Za-z]:\\|^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-"#) { return false }
        if !v.contains(where: \.isNumber) || !v.contains(where: \.isLetter) { return false }
        return bits(v) >= (v.allSatisfy(\.isHexDigit) ? 3.0 : 3.5)
    }
    /// How many different things each letter could have been (Shannon).
    private static func bits(_ v: String) -> Double { var n: [Character: Int] = [:]; for c in v { n[c, default: 0] += 1 }; let all = Double(v.count); return -n.values.reduce(0.0) { $0 + Double($1) / all * log2(Double($1) / all) } }

    /// The start that says whose it is, and the end you can match with the website. Never enough to use.
    static func hide(_ v: String) -> String {
        if v.hasPrefix("-----BEGIN") { let k = v.dropFirst(11).components(separatedBy: "-----")[0].lowercased(); return k.prefix(1).uppercased() + k.dropFirst() }
        if v.hasPrefix("https://"), let h = URL(string: v)?.host { return "https://\(h)/••••\(v.suffix(4))" }
        let head = Rx.all(v, #"^(sk-ant-\w{3,5}-|sk-proj-|sk-|gh[pousr]_|github_pat_|glpat-|xox\w-|[rs]k_live_|AKIA|ASIA|AIza|npm_|hf_|pypi-|gsk_|xai-|eyJ)"#, fold: false).first?[0] ?? ""
        return v.count < 16 ? "••••••••" : head + "••••" + v.suffix(4)
    }
}
