namespace Triage.Remote;

/// What agents may ping you for (Settings › Phone › AI alerts). The choices are written into the triage-notify skill
/// and every connected tool's note, so agents follow them, and quiet hours are enforced by Triage itself (alerts are
/// held and sent when they end), so they hold even for an agent that ignores its instructions.
/// The Mac app has the same keys, text and rules (Sources/Triage/AIPrefs.swift): change both together.
public sealed record PingKind(string Id, string Title, string Long, string Short);

public static class AiPrefs
{
    public static readonly IReadOnlyList<PingKind> Kinds = new PingKind[]
    {
        new("signin", "Getting in", "a password, passkey, 2FA, or SMS code, \"approve on your other device\", single sign-on, a CAPTCHA or \"are you human\" check.", "a sign-in, 2FA code, or CAPTCHA"),
        new("money", "Money", "confirming a purchase, payment, renewal, or subscription, or a card that has to be entered. They enter card details on screen themselves; never ask them to send you any.", "a payment or purchase to confirm"),
        new("permission", "Permission", "a system or app prompt you can't or must not click yourself: an Allow or privacy prompt, a Windows UAC or admin prompt, an administrator password, a keychain prompt, a permission request from your own tool.", "an Allow, admin, or permission prompt you can't click"),
        new("decision", "A decision that's theirs", "anything irreversible or risky (deleting their data, sending a message or email as them, a force push, deploying to production, spending money), or a choice where guessing wrong would waste their time.", "a risky or irreversible decision that's mine"),
        new("hands", "Hands needed", "plug in a device, insert or touch a security key, unlock or approve something on another device.", "something physical (plug in a device, touch a security key)"),
        new("stuck", "Truly stuck", "you've tried the reasonable fixes and can't go on without information only they have.", "being truly stuck")
    };

    /// Labels for Settings.
    public static readonly IReadOnlyDictionary<string, (string Title, string Hint)> Labels = new Dictionary<string, (string, string)>
    {
        ["signin"] = ("Sign-ins and codes", "Passwords, 2FA codes, CAPTCHAs"),
        ["money"] = ("Payments", "Purchases, renewals, cards to enter"),
        ["permission"] = ("Permission prompts", "Allow buttons, admin passwords. Also Claude Code's own permission prompts"),
        ["decision"] = ("Decisions that are yours", "Deleting things, sending as you, deploying, spending"),
        ["hands"] = ("Hands needed", "Plug something in, touch a security key"),
        ["stuck"] = ("Stuck", "It tried and can't go on without you")
    };

    public static bool Allowed(string id) => Store.Bool("ai.allow." + id, true);
    public static void SetAllowed(string id, bool on) { Store.Set("ai.allow." + id, on); Changed(); }

    /// "never", "asked" (only when the person asks to be told), "always" (every long task).
    public static string Finished { get => Store.Str("ai.finished") ?? "asked"; set { Store.Set("ai.finished", value); Changed(); } }
    public static string Rule { get => Store.Str("ai.customRule") ?? ""; set { Store.Set("ai.customRule", Clean(value)); Changed(); } }
    public static bool QuietOn { get => Store.Bool("ai.quiet.on"); set { Store.Set("ai.quiet.on", value); Changed(); } }
    /// Minutes after midnight.
    public static int QuietStart { get => (int)Store.Dbl("ai.quiet.start", 23 * 60); set { Store.Set("ai.quiet.start", (double)value); Changed(); } }
    public static int QuietEnd { get => (int)Store.Dbl("ai.quiet.end", 7 * 60); set { Store.Set("ai.quiet.end", (double)value); Changed(); } }

    /// Pings from a tool's own hook (Claude Code, Codex) only go out after this many minutes without keyboard or
    /// mouse input here. 0: always.
    /// Seconds. Whatever was picked back when this was in minutes still counts. 0: always ping.
    public static int AwaySeconds { get => (int)Store.Dbl("ai.awaySeconds", Store.Has("ai.awayMinutes") ? Store.Dbl("ai.awayMinutes", 2) * 60 : 30); set => Store.Set("ai.awaySeconds", (double)AwayClean(value)); }
    public static readonly int[] AwayChoices = { 0, 15, 30, 60, 120, 300, 600 };
    /// 5 seconds to 2 hours; under that it would ping while you read a line.
    public static int AwayClean(int s) => s <= 0 ? 0 : Math.Clamp(s, 5, 7200);
    public static string AwayText(int s) => s == 0 ? "Always ping" : s % 60 == 0 ? $"{s / 60} minute{(s == 60 ? "" : "s")}" : $"{s} seconds";

    /// Approve, deny, and answer from the phone. (Only phones with Full control can.)
    public static bool Answer { get => Store.Bool("ai.answer", true); set { Store.Set("ai.answer", value); Changed(); } }
    /// Hold a finished turn so you can send the next instruction from the phone.
    public static bool Reply { get => Store.Bool("ai.reply", true); set { Store.Set("ai.reply", value); Changed(); } }

    /// The last alert from each tool, for Settings: "12:41 PM · sent".
    public static void NoteLast(string? from, string status)
    {
        var key = "ai.last." + (from ?? "Your AI").ToLowerInvariant();
        Store.Set(key, $"{DateTime.Now:h:mm tt} · {status}");
        LastChanged?.Invoke();
    }
    public static string? Last(string name) => Store.Str("ai.last." + name.ToLowerInvariant());
    public static event Action? LastChanged;

    public static string Clean(string s)
    {
        var one = s.Replace("\r", " ").Replace("\n", " ").Replace("<!--", "").Replace("-->", "").Trim();
        return one.Length > 500 ? one[..500] : one;
    }

    public static string Hhmm(int m) => $"{m / 60:00}:{m % 60:00}";

    public static bool QuietNow(DateTime? at = null)
    {
        if (!QuietOn || QuietStart == QuietEnd) return false;
        var t = at ?? DateTime.Now;
        var now = t.Hour * 60 + t.Minute;
        return QuietStart < QuietEnd ? now >= QuietStart && now < QuietEnd : now >= QuietStart || now < QuietEnd;
    }

    /// Every change reaches the connected tools right away.
    static void Changed() { try { _ = Task.Run(AiConnect.Upgrade); } catch { } }

    public static string Fill(string t)
    {
        var on = Kinds.Where(k => Allowed(k.Id)).ToList();
        var off = Kinds.Where(k => !Allowed(k.Id)).ToList();
        var items = on.Select(k => $"**{k.Title}**: {k.Long}").ToList();
        var shorts = on.Select(k => k.Short).ToList();
        switch (Finished)
        {
            case "always":
                items.Add("**Finished**: one ping whenever a task that took more than a few minutes finishes or fails, with the outcome.");
                shorts.Add("a long task finishing or failing");
                break;
            case "asked":
                items.Add("**Finished**, only if they asked to be told or said they were stepping away: one ping when a long task (more than a few minutes) finishes or fails, with the outcome.");
                shorts.Add("a long task finishing, if I asked to be told");
                break;
        }
        var when = items.Count == 0 ? "Nothing: the user has turned off every kind of ping in Triage. Don't send any; ask in chat instead."
            : string.Join("\n", items.Select((x, i) => $"{i + 1}. {x}"));
        var whenShort = shorts.Count == 0 ? "nothing (I've turned them all off)" : List(shorts);
        var dont = off.Count == 0 ? "" : $"\n- For {And(off.Select(k => k.Title.ToLowerInvariant()).ToList())}: the user turned these off in Triage. Ask in chat instead.";
        if (Finished == "never") dont += "\n- To say a task finished: the user turned that off.";
        var dontShort = off.Count == 0 ? "" : $" I've turned off pings for {List(off.Select(k => k.Short).ToList())}.";
        var r = Rule;
        var custom = r.Length == 0 ? "" : $"\n**The user's own rule, which comes before everything below:** {r}\n";
        var customShort = r.Length == 0 ? "" : $"My own rule, which comes first: {r}\n\n";
        var quiet = QuietOn ? $"The user's quiet hours are {Hhmm(QuietStart)}–{Hhmm(QuietEnd)}: alerts sent then are held and delivered when they end (output `Held…`). Still send them when the rules say to.\n\n" : "";
        return t.Replace("{WHEN_SHORT}", whenShort).Replace("{WHEN}", when).Replace("{DONT_SHORT}", dontShort).Replace("{DONT}", dont)
            .Replace("{CUSTOM_SHORT}", customShort).Replace("{CUSTOM}", custom).Replace("{QUIET}", quiet);
    }

    static string And(IList<string> a) => a.Count <= 1 ? string.Join("", a) : string.Join(", ", a.Take(a.Count - 1)) + (a.Count > 2 ? ", and " : " and ") + a[^1];
    static string List(IList<string> a) => a.Count <= 1 ? string.Join("", a) : string.Join("; ", a.Take(a.Count - 1)) + "; or " + a[^1];

    /// Which of Claude Code's own notifications ping the phone (null: none, so no hook).
    public static string? ClaudeMatcher
    {
        get
        {
            var m = new List<string>();
            if (Allowed("permission")) m.Add("permission_prompt");
            if (Allowed("decision") || Allowed("stuck")) m.Add("elicitation_dialog");
            if (Finished != "never" || Allowed("stuck")) m.Add("idle_prompt");
            return m.Count == 0 ? null : string.Join("|", m);
        }
    }
}
