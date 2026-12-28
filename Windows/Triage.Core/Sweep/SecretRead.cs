using System.Text.RegularExpressions;

namespace Triage.Sweep;

// Secrets Sweep: passwords and keys left lying around in ordinary files.
//
// Reading only: a file's text goes in, and what looks like a real key comes out, already hidden. Two kinds: keys with a shape
// of their own (sk-ant-…, ghp_…), which are sure; and "password = …" in code or settings, which has to look random enough
// and not like an example. Pure, so every case is tested. The Mac has the same (Sources/Triage/SecretRead.swift).

/// What: "GitHub token". Shown: "ghp_••••4f2a". Print: the same secret has the same print, and it can't be turned back.
public sealed record SecretHit(string What, string Shown, int Line, bool Sure, string Secret);

public static class SecretRead
{
    sealed record Shape(string What, Regex Re, string Hint);
    static Shape S(string what, string re, string hint) => new(what, new Regex(re, RegexOptions.CultureInvariant), hint);
    // hint: plain text that has to be in the file at all, so most files cost one quick look
    static readonly Shape[] Shapes =
    {
        S("Anthropic key", @"\bsk-ant-(?:api|admin|oat|ort)\d\d-[\w-]{40,}", "sk-ant-"), S("OpenAI key", @"\bsk-(?:proj|svcacct|admin)-[\w-]{40,}|\bsk-[A-Za-z0-9]{20}T3BlbkFJ[A-Za-z0-9]{20}\b", "sk-"),
        S("GitHub token", @"\bgh[pousr]_[A-Za-z0-9]{36,}\b|\bgithub_pat_\w{60,}", "gh"), S("GitLab token", @"\bgl(?:pat|ptt|rt|dt)-[\w-]{20,}", "gl"),
        S("AWS key", @"\b(?:AKIA|ASIA)[A-Z2-7]{16}\b", "IA"), S("Google API key", @"\bAIza[\w-]{35}(?![\w-])", "AIza"), S("Google sign-in secret", @"\bGOCSPX-[\w-]{28}(?![\w-])", "GOCSPX-"),
        S("Slack token", @"\bxox[abeoprs]-[\w-]{20,}", "xox"), S("Slack webhook", @"https://hooks\.slack\.com/(?:services|workflows)/[\w/-]{30,}", "hooks.slack.com"), S("Discord webhook", @"https://(?:\w+\.)?discord(?:app)?\.com/api/webhooks/\d{15,}/[\w-]{50,}", "/api/webhooks/"),
        S("Stripe key", @"\b[rs]k_live_[A-Za-z0-9]{20,}", "k_live_"), S("SendGrid key", @"\bSG\.[\w-]{20,24}\.[\w-]{39,50}", "SG."), S("Twilio key", @"\bSK[0-9a-f]{32}\b", "SK"), S("npm token", @"\bnpm_[A-Za-z0-9]{36}\b", "npm_"), S("PyPI token", @"\bpypi-AgEIcHlwaS5vcmc[\w-]{50,}", "pypi-"),
        S("Hugging Face token", @"\bhf_[A-Za-z]{34}\b", "hf_"), S("Cloudflare token", @"\bcf(?:ut|k|at)_[A-Za-z0-9]{40,}\b", "cf"), S("DigitalOcean token", @"\bdo[opr]_v1_[0-9a-f]{64}\b", "_v1_"), S("Telegram bot token", @"\b\d{8,10}:AA[\w-]{33}(?![\w-])", ":AA"), S("Shopify token", @"\bshp(?:at|ca|pa|ss)_[0-9a-fA-F]{32}\b", "shp"),
        S("Supabase key", @"\bsb_secret_[\w-]{20,}|\bsbp_[0-9a-f]{40}\b", "sb"), S("Groq key", @"\bgsk_[A-Za-z0-9]{50,}\b", "gsk_"), S("xAI key", @"\bxai-[A-Za-z0-9]{70,}\b", "xai-"), S("Private key", @"-----BEGIN (?:[A-Z]+ )*PRIVATE KEY(?: BLOCK)?-----", "PRIVATE KEY"),
        S("Password in a web address", @"\b(?:https?|ftp|postgres(?:ql)?|mysql|mariadb|mongodb(?:\+srv)?|rediss?|amqps?|smtps?)://[^\s:/@'""<>]{0,60}:(?<s>[^\s/@'""<>]{4,200})@[\w.-]+", "://"),
    };

    static readonly Regex Named = new(@"(?<![A-Za-z])(?<n>[\w.-]{0,40}?(?:passw(?:or)?d|passwd|pwd|secret|api[_-]?key|access[_-]?key|auth[_-]?token|access[_-]?token|refresh[_-]?token|bot[_-]?token|private[_-]?key|client[_-]?secret|credential)[\w-]{0,20})[""']?\s*(?::=|=>|[:=])\s*(?:(?<q>[""'`])(?<v>[^""'`\r\n]{6,300})\k<q>|(?<v>[^\s""'`,;#(){}\[\]<>]{8,300}))", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex Bearer = new(@"\b(?:Bearer|Basic)\s+(?<v>[A-Za-z0-9_\-.=+/]{24,400})", RegexOptions.CultureInvariant);
    static readonly Regex Example = new(@"example|sample|placeholder|change[_-]?me|your[_ -]|<.*>|\$\{|\{\{|^\$|^%|xxxx|\*{3}|\.{3}|•|dummy|fake|foobar|lorem|todo|redacted|removed|insert|replace|^(true|false|null|none|undefined|string|password|secret|token|test\w{0,6}|admin|root|user\w*|localhost|postgres|required|optional|enabled|disabled)$|process\.env|os\.environ|getenv|import\.meta|env\(|secrets?\.|vault|keychain|1234567|abcdef|0{8}|^op://", RegexOptions.IgnoreCase);

    public const int LongestLine = 4000;

    /// loose: settings files and shell history, where a value has no quotes around it.
    public static List<SecretHit> Text(string text, bool loose)
    {
        var o = new List<SecretHit>(); var seen = new HashSet<string>(); var shapes = Shapes.Where(s => text.Contains(s.Hint, StringComparison.Ordinal)).ToList();
        var words = text.Contains("Bearer ") || text.Contains("Basic ") || Any(text, "pass", "pwd", "secret", "key", "token", "credential"); if (shapes.Count == 0 && !words) return o;
        var line = 0; var at = 0;
        while (at <= text.Length)
        {
            var end = text.IndexOf('\n', at); if (end < 0) end = text.Length; line++; var l = text.AsSpan(at, Math.Min(end - at, LongestLine)).ToString(); at = end + 1;
            void Add(string what, string secret, bool sure) { if (o.Count < 200 && seen.Add(secret)) o.Add(new(what, Hide(secret), line, sure, secret)); }
            foreach (var s in shapes) if (l.Contains(s.Hint, StringComparison.Ordinal)) foreach (Match m in s.Re.Matches(l)) { var v = m.Groups["s"].Success ? m.Groups["s"].Value : m.Value; if (s.What == "Private key") { if (Body(l[(m.Index + m.Length)..], text, at) is { } k) Add(s.What, v + "|" + k, true); } else if (!Example.IsMatch(v) && (s.What != "Password in a web address" || Likely(v, 4))) Add(s.What, v, true); }
            if (!words) { if (end == text.Length) break; continue; }
            foreach (Match m in Named.Matches(l))
            {
                var v = m.Groups["v"].Value.TrimEnd('\\', '.', ')'); var quoted = m.Groups["q"].Success; var name = m.Groups["n"].Value;
                if (!quoted && !loose || seen.Any(x => x.Contains(v) || v.Contains(x)) || Example.IsMatch(v) || NotIt(name)) continue;
                var pass = Regex.IsMatch(name, "passw|passwd|pwd", RegexOptions.IgnoreCase);
                if (pass ? Likely(v, 6) : Random_(v)) Add(pass ? "Password" : "Key or token", v, false);
            }
            foreach (Match m in Bearer.Matches(l)) { var v = m.Groups["v"].Value; if (!Example.IsMatch(v) && Random_(v) && !seen.Any(x => x.Contains(v) || v.Contains(x))) Add("Key or token", v, false); }
            if (end == text.Length) break;
        }
        return o;
    }
    /// The key itself, after its heading: on the same line (in JSON), or within the next few. null: only the heading, as in instructions.
    static string? Body(string rest, string t, int at)
    {
        var e = at; for (var i = 0; i < 5 && e < t.Length; i++) { e = t.IndexOf('\n', e); if (e < 0) { e = t.Length; break; } e++; }
        var m = Regex.Match(rest + "\n" + (at < t.Length ? t[at..Math.Min(e, at + 2000)] : ""), @"[A-Za-z0-9+/=]{40,}"); return m.Success && !Example.IsMatch(m.Value) && Bits(m.Value) > 3 ? m.Value : null;
    }
    static bool Any(string t, params string[] w) => w.Any(x => t.Contains(x, StringComparison.OrdinalIgnoreCase));
    /// "passwordField", "secretName", "tokenUrl": about one, not one.
    static bool NotIt(string name) => Regex.IsMatch(name, @"(field|label|name|url|uri|path|file|hint|text|type|id|length|policy|reset|error|message|placeholder|regex|pattern|input|column|header|prefix|suffix|count|limit|expir\w*|ttl|hash(ed)?|public\w*|publishable\w*)$", RegexOptions.IgnoreCase);

    /// Something a person might really use as a password: not a word from code.
    static bool Likely(string v, int least) => v.Length >= least && v.Length <= 128 && !v.Contains(' ') && !Example.IsMatch(v) && (v.Any(char.IsDigit) || v.Any(c => "!@#$%^&*+=?~".Contains(c))) && v.Any(char.IsLetter) && !Regex.IsMatch(v, @"^[a-z]+([A-Z][a-z]+)+\d?$|^[\w.]+\(|^\w+(\.\w+)+$|^/|^\\|://");
    /// Random enough to be a key: made by a machine, not a name.
    static bool Random_(string v)
    {
        if (v.Length < 16 || v.Contains(' ') || Regex.IsMatch(v, @"^[\w-]+(\.[a-zA-Z_][\w-]*)+$") && !v.StartsWith("eyJ") || v.Contains("://") || Regex.IsMatch(v, @"^[/~.\\]|^[A-Za-z]:\\|^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-", RegexOptions.IgnoreCase)) return false;
        if (!v.Any(char.IsDigit) || !v.Any(char.IsLetter)) return false;
        return Bits(v) >= (Regex.IsMatch(v, "^[0-9a-fA-F]+$") ? 3.0 : 3.5);
    }
    /// How many different things each letter could have been (Shannon).
    static double Bits(string v) => -v.GroupBy(c => c).Sum(g => { var p = (double)g.Count() / v.Length; return p * Math.Log2(p); });

    /// The start that says whose it is, and the end you can match with the website. Never enough to use.
    public static string Hide(string v)
    {
        if (v.StartsWith("-----BEGIN")) return v[..v.IndexOf("-----", 5)].Trim('-').ToLowerInvariant().Replace("begin ", "") is var k ? char.ToUpperInvariant(k[0]) + k[1..] : "";
        if (v.StartsWith("https://hooks.") || v.Contains("/api/webhooks/")) return v[..(v.IndexOf('/', 8) + 1)] + "••••" + v[^4..];
        var head = Regex.Match(v, @"^(sk-ant-\w{3,5}-|sk-proj-|sk-|gh[pousr]_|github_pat_|glpat-|xox\w-|[rs]k_live_|AKIA|ASIA|AIza|npm_|hf_|pypi-|gsk_|xai-|eyJ)").Value;
        return v.Length < 16 ? "••••••••" : head + "••••" + v[^4..];
    }
}
