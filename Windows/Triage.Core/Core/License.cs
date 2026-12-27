using System.Text;
using Microsoft.Win32;
using Org.BouncyCastle.Crypto.Parameters;
using Org.BouncyCastle.Crypto.Signers;

namespace Triage;

// Triage Pro: free tier, 14-day trial, license keys. Same rules and the same key bytes as the Mac (License.swift).
// A key is Ed25519-signed by the Worker (Tools/license) and checked here, offline. Nothing ever asks a server about it.
// The trial start is kept three ways (DPAPI file, registry, settings) and the earliest wins, so deleting one doesn't reset it.

public sealed record LicenseInfo(string Plan, int Computers, int People, DateTime Issued, DateTime UpdatesUntil, string Id)
{
    /// Founder's Lifetime only: which of the first 1,000 (the last 2 bytes of the id).
    public int? Founder { get; init; }
    /// Founder's Lifetime: every update forever (its updates-until is "never", DateTime.MaxValue here).
    public bool Lifetime => Plan == "lifetime";
    /// Pro or Family with updates-until "never" (the year 2203): a gift key from Triage, outside the 1,000 founder
    /// numbers. Older builds read it as Pro with updates until 2203, which is the same thing.
    public bool Gift => !Lifetime && !Expires && UpdatesUntil.Year >= 2200;
    /// A free beta-tester key: Pro until the beta ends (UpdatesUntil holds that day), whatever the build, then free.
    public bool Beta => Plan == "beta";
    /// Keys that stop on a date rather than covering builds up to one: beta keys and sandbox test keys.
    public bool Expires => Beta || Plan == "test";
    /// For keys that expire: still on at `now` (through the whole of the last day).
    public bool Active(DateTime? now = null) => !Expires || (now ?? DateTime.UtcNow) <= UpdatesUntil.AddDays(1);
    public string PlanName => (Plan == "family" ? "Triage Family" : Lifetime ? "Founder's Lifetime · updates forever" : Beta ? "Triage Beta" : "Full version") + (Gift ? " · updates forever" : "");
    public string UpdatesLine => Lifetime || Gift ? "Updates forever, including future major versions."
        : Beta ? $"Full version until {UpdatesUntil:MMMM d, yyyy}, then Triage keeps going on the free plan. Thank you for testing."
        : $"Included until {UpdatesUntil:MMMM d, yyyy}. After that Triage keeps working as it is.";
    /// After a beta: the thank-you (and the 40% off Founder's Lifetime) the apps show once a beta key runs out.
    public const string BetaEndedTitle = "Beta ended — thanks!";
    public const string BetaEndedLine = "Your beta key ran out, so Triage is on the free plan now. Thank you for testing. Keep the full version for $5 once: every update, forever.";
    public const string BetaOfferUrl = "https://triage.fyi/beta/thanks/";
    public string Seats => Plan == "family" ? $"{People} people, up to {Computers} computers, every phone"
        : $"You, on up to {Computers} computers (any mix of Mac and PC), plus all your phones";
}

public static class LicenseKey
{
    public const string PublicKey = "jdz3zwb+GNU3/QZyyLTmIVxKplgqu/tNq+F7UjQXWD8="; // LICENSE_PUBLIC_KEY (Tools/license/keygen.mjs --write)
    const string Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    static readonly DateTime Epoch = new(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    /// Forgiving: any case, spaces or dashes, with or without "TRIAGE-", and 0/1/8 typed for O/I/B.
    public static LicenseInfo? Decode(string text, string publicKey = PublicKey)
    {
        var sb = new StringBuilder();
        foreach (var c in text.ToUpperInvariant())
            if (c is >= 'A' and <= 'Z' or >= '0' and <= '9') sb.Append(c switch { '0' => 'O', '1' => 'I', '8' => 'B', _ => c });
        var s = sb.ToString();
        if (s.Length == 134 && s.StartsWith("TRIAGE")) s = s[6..];
        if (s.Length != 128) return null;
        var b = Unbase32(s);
        // version 1 for every plan but beta (6), which is version 2; a plan byte we don't know is no key at all
        if (b == null || b.Length != 80 || b[1] is < 1 or > 6 || b[0] != (b[1] == 6 ? 2 : 1)) return null;
        try
        {
            var v = new Ed25519Signer();
            v.Init(false, new Ed25519PublicKeyParameters(Convert.FromBase64String(publicKey), 0));
            v.BlockUpdate(b, 0, 16);
            if (!v.VerifySignature(b[16..80])) return null;
        }
        catch { return null; }
        DateTime Day(int i) => Epoch.AddDays(b[i] << 8 | b[i + 1]);
        var plan = b[1] switch { 1 => "pro", 2 => "family", 3 => "appstore", 4 => "test", 5 => "lifetime", 6 => "beta", _ => null };
        if (plan == null) return null;
        var life = plan == "lifetime";
        return new LicenseInfo(plan, b[2], b[3], Day(4), life ? DateTime.MaxValue : Day(6), Convert.ToHexString(b, 8, 8).ToLowerInvariant())
            { Founder = life ? b[14] << 8 | b[15] : null };
    }

    static byte[]? Unbase32(string s)
    {
        var o = new List<byte>(80);
        int bits = 0, value = 0;
        foreach (var c in s)
        {
            var i = Alphabet.IndexOf(c);
            if (i < 0) return null;
            value = (value << 5 | i) & 0xFFFF; bits += 5;
            if (bits >= 8) { o.Add((byte)(value >> (bits - 8))); bits -= 8; }
        }
        return o.ToArray();
    }
}

public sealed class License
{
    public static readonly License Shared = new();
    public const string BuyUrl = "https://triage.fyi/buy";
    /// The one renew link, the same as the reminders': triage.fyi/renew/#<this PC's key>
    public static string RenewUrl => Shared.RenewLink;
    public const string Price = "$5";
    public const string RenewPrice = "$19 a year";
    public const int TrialDays = 14;
    /// CI screenshots (--shots) and the smoke test show everything.
    public static bool Showcase;

    /// UpdatesEnded: a good key whose 12 months of updates ended before this build came out. Builds from before then
    /// stay Pro for good; this one runs free until updates are renewed.
    public enum Kind { Licensed, Trial, UpdatesEnded, Expired }

    /// When this build was made (BuildDate assembly metadata, stamped by Triage.Core.csproj).
    public static readonly DateTime BuildDate =
        typeof(License).Assembly.GetCustomAttributes(typeof(System.Reflection.AssemblyMetadataAttribute), false)
            .OfType<System.Reflection.AssemblyMetadataAttribute>().FirstOrDefault(m => m.Key == "BuildDate")?.Value is { } v
        && DateTime.TryParse(v, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AdjustToUniversal | System.Globalization.DateTimeStyles.AssumeUniversal, out var d)
            ? d : DateTime.UtcNow;

    /// Does this key unlock a build made on `build`? Test keys (sandbox purchases) and beta keys only until their date, whatever the build.
    public static bool Covers(LicenseInfo i, DateTime? build = null, DateTime? now = null) => i.Lifetime || (i.Expires
        ? i.Active(now)
        : (build ?? BuildDate).ToUniversalTime() <= i.UpdatesUntil.AddDays(1));
    public event Action? Changed;
    public LicenseInfo? Info { get; private set; }
    public DateTime TrialStart { get; private set; }
    public DateTime TrialEnds => TrialStart.AddDays(TrialDays);

    License()
    {
        Migrate();
        TrialStart = LoadTrialStart();
        var k = ReadFile("key") ?? Store.Str("license.key");
        Info = k != null ? LicenseKey.Decode(k) : null;
    }

    /// The key as entered (null without one). The check-in sends only its hash.
    public string? KeyText => Info == null ? null : ReadFile("key") ?? Store.Str("license.key");

    /// triage.fyi says this key was revoked (it leaked): Triage acts as if no key were entered until it's restored.
    public bool Revoked => KeyText is { } k && Store.Str("license.revoked") == LicenseCheckIn.Hash(k);

    /// Computers this key was last seen on (from the check-in; 0 until the first one). Phones don't count.
    public int SeenOn => (int)Store.Dbl("license.computers", 0);

    /// More computers than the key covers: a gentle note in Settings, never a block.
    public bool OverSeats => Info != null && !Revoked && SeenOn > Info.Computers;

    public void Refresh() => Changed?.Invoke();

    public Kind State => Info != null && !Revoked && Covers(Info, now: Now) ? Kind.Licensed : DaysLeft > 0 ? Kind.Trial : Info != null && !Revoked ? Kind.UpdatesEnded : Kind.Expired;
    public int DaysLeft => Math.Clamp(TrialDays - (int)((Now - TrialStart).TotalDays), 0, TrialDays);
    public static bool IsUnlocked => Showcase || RemoteUnlocked;
    /// What the iPhone gets: the real state, never the screenshot showcase.
    public static bool RemoteUnlocked => Shared.State is Kind.Licensed or Kind.Trial;

    /// "Renew updates ($19 a year) or keep using a version from before …"
    public static string EndedLine(LicenseInfo i) => i.Beta ? LicenseInfo.BetaEndedLine
        // the Store keeps its copy up to date, so there's no older version to stay on: say so plainly
        : Flavor.IsStore ? $"Your key covers versions released until {i.UpdatesUntil:MMM d, yyyy}. The Microsoft Store has since installed a newer one, so this PC is on the free plan for now. Triage keys now get every update forever: write to hello@triage.fyi for a free replacement key."
        : $"Your key covers versions released until {i.UpdatesUntil:MMM d, yyyy}. This one came out {BuildDate:MMM d, yyyy}. Triage keys now get every update forever, so write to hello@triage.fyi for a free replacement key. Or keep using a version from before {i.UpdatesUntil:MMM d, yyyy}: it stays Pro for good.";

    /// The button under EndedLine, and where it goes: renew updates, or (after a beta) 40% off Founder's Lifetime.
    public static string EndedButton(LicenseInfo i) => i.Beta ? "Keep the Full Version, $5 Once" : "Get Updates Forever";
    public static string EndedUrl(LicenseInfo i) => i.Beta ? LicenseInfo.BetaOfferUrl : RenewUrl;

    // MARK: Renewal reminders (RenewReminder has the rules)

    /// Days of updates left on a key that runs out and covers this build; null otherwise (free, trial, Lifetime, ended).
    public int? UpdatesDaysLeft => RenewReminder.Applies(Info, State == Kind.Licensed) ? RenewReminder.DaysLeft(Info!.UpdatesUntil, Now) : null;
    /// The renew page, carrying only the start of this PC's key.
    public string RenewLink => RenewReminder.RenewLink(ReadFile("key") ?? Store.Str("license.key"));

    static List<string> Tags(string name) => (Store.Str(name) ?? "").Split('\n', StringSplitOptions.RemoveEmptyEntries).ToList();
    static void AddTag(string name, string tag) { var l = Tags(name); if (!l.Contains(tag)) { l.Add(tag); Store.Set(name, string.Join("\n", l.TakeLast(30))); } }

    /// The reminder to notify about now (marked as sent, so it never comes again), or null.
    public int? TakeDueReminder()
    {
        if (RenewReminder.Due(Info, State == Kind.Licensed, Now, Tags("license.renewFired")) is not int t) return null;
        AddTag("license.renewFired", RenewReminder.Tag(Info!, t));
        return t;
    }
    /// The Home card's threshold, until closed.
    public int? ReminderBanner => RenewReminder.Banner(Info, State == Kind.Licensed, Now, Tags("license.renewDismissed"));
    public void DismissReminder()
    {
        if (ReminderBanner is int t) AddTag("license.renewDismissed", RenewReminder.Tag(Info!, t));
    }

    /// For the smoke test only: pretend the trial began on `start`.
    public void TestTrialStart(DateTime start) { TrialStart = start; Changed?.Invoke(); }

    // MARK: The iPhone's Pro requests, checked here (not just on the phone)

    /// What a free PC still answers: vitals and the widget, looking around its files, quitting an app.
    public static readonly HashSet<string> FreeOps = new() { "vitals", "info", "apps", "list", "search", "renameDevice", "glance", "space", "thumb",
        "favorites", "setTheme", "alertSeen", "pushRegister", "license", "keepAwake", "quitApp", "displays", "screenStop", "phoneFiles", "phoneAnswer",
        "undoList", "undoRun" };      // putting back what a phone moved never needs anything

    /// null when the phone may do this; otherwise the line it answers with. Phones look for its first words, "Part of Triage Pro",
    /// to open their locked card, so those stay as they are (people see "the full version", never this line).
    public static string? Refusal(string op, bool deviceRename = false)
    {
        if (RemoteUnlocked || deviceRename || FreeOps.Contains(op)) return null;
        var feature = Triage.Remote.Desktop.Ops.Names.Contains(op) || op == "input" ? "Remote screen"
            : op.StartsWith("tool") || Triage.Remote.RemoteApi.ToolWriteOps.Contains(op) ? "Tools" : op == "aiAlerts" ? "AI alerts" : "Remote files";
        return $"Part of Triage Pro: {feature}. Unlock it on this PC (Settings, Plan) or buy Pro on the iPhone.";
    }
    public static readonly HashSet<string> FreeTools = new() { "clean" };
    public static readonly HashSet<string> FreeThemes = new() { "vitalos", "classic", "apple" };
    public static bool AllowsTheme(string id) => IsUnlocked || FreeThemes.Contains(id);

    /// Returns an error to show, or null when the key took.
    public string? Enter(string text)
    {
        var t = (text ?? "").Trim();
        if (t.Length == 0) return "Paste your key first";
        var i = LicenseKey.Decode(t);
        if (i == null) return "That key doesn't check out. Copy it again from your receipt email, dashes and all.";
        WriteFile("key", t);
        Store.Set("license.key", t);
        Store.Set("license.computers", (string?)null);
        Store.Set("license.removed", (string?)null);
        Info = i;
        Changed?.Invoke();
        _ = LicenseCheckIn.Run(force: true);
        return null;
    }

    public void Remove()
    {
        Store.Set("license.removed", Info?.Id);      // a phone won't put it straight back
        try { File.Delete(PathOf("key")); } catch { }
        Store.Set("license.key", (string?)null);
        Info = null;
        Changed?.Invoke();
    }

    /// 12 months of updates, then Triage keeps working as it is: auto-update stops installing anything newer.
    /// (Free copies, and keys that already don't cover this build, update as usual: they have nothing to lose.)
    public bool CoversUpdate(DateTime released) => Info == null || Info.Lifetime || Info.Expires || State != Kind.Licensed || Covers(Info, released);

    /// The phone's hello and vitals carry this, so the phone can unlock its own Pro screens.
    public static void Stamp(D d)
    {
        d["pro"] = RemoteUnlocked;
        if (Shared.State == Kind.Trial) d["trialDays"] = Shared.DaysLeft;
    }

    /// The `license` op: the phone hands over a key it was given (or bought), or just asks how things stand.
    /// `auto`: the phone passing its key along by itself, so never over a key that works, or back onto a PC it was
    /// removed from. `share`: your own phone (Full control only) takes the key along to your other computers.
    public static D Remote(string? key, string device, Action<string, string> record, bool auto = false, bool share = false)
    {
        var skip = auto && (Shared.State == Kind.Licensed || (key != null && LicenseKey.Decode(key)?.Id is { } id && id == Store.Str("license.removed")));
        if (!string.IsNullOrWhiteSpace(key) && !skip)
        {
            if (Shared.Enter(key) is { } e) throw new RemoteError(e);
            record(device, "Unlocked the full version on this PC");
        }
        var d = new D();
        Stamp(d);
        if (share && Shared.State == Kind.Licensed && Shared.KeyText is { } mine)
        {
            d["key"] = mine;
            record(device, "Took your license key along for your other computers");
        }
        return d;
    }

    // MARK: Storage

    /// A clock wound back doesn't buy more trial.
    static DateTime Now
    {
        get
        {
            var seen = DateTime.UnixEpoch.AddSeconds(Math.Clamp(Store.Dbl("license.seen", 0), 0, 4e9));
            var n = DateTime.UtcNow > seen ? DateTime.UtcNow : seen;
            if ((n - seen).TotalHours > 1) Store.Set("license.seen", (double)new DateTimeOffset(n).ToUnixTimeSeconds());
            return n;
        }
    }

    const string RegPath = @"Software\Triage\License";

    // Not in Secrets: that store is keyed by names a phone can pick (its device id), so nothing of ours may live there.
    // Nothing here is secret anyway; it only has to survive someone deleting the settings file.
    static string PathOf(string name) { var dir = Path.Combine(Store.Dir, "license"); Directory.CreateDirectory(dir); return Path.Combine(dir, name); }
    static string? ReadFile(string name) { try { var p = PathOf(name); return File.Exists(p) ? File.ReadAllText(p).Trim() : null; } catch { return null; } }
    static void WriteFile(string name, string v) { try { File.WriteAllText(PathOf(name), v); } catch { } }

    /// Earlier builds kept these in Secrets: move them out once.
    static void Migrate()
    {
        foreach (var n in new[] { "key", "trial" })
            if (Secrets.Get("license." + n) is { } raw)
            {
                if (ReadFile(n) == null) WriteFile(n, Encoding.UTF8.GetString(raw));
                Secrets.Delete("license." + n);
            }
    }

    static DateTime LoadTrialStart()
    {
        var found = new List<DateTime> { DateTime.UtcNow };
        if (ReadFile("trial") is { } raw && long.TryParse(raw, out var a)) found.Add(new DateTime(a, DateTimeKind.Utc));
        if (Store.Str("license.trialStart") is { } p && long.TryParse(p, out var b)) found.Add(new DateTime(b, DateTimeKind.Utc));
        if (OperatingSystem.IsWindows())
            try { if (Registry.CurrentUser.OpenSubKey(RegPath)?.GetValue("t") is string r && long.TryParse(r, out var c)) found.Add(new DateTime(c, DateTimeKind.Utc)); } catch { }
        var start = found.Where(d => d.Year >= 2024).Min();
        var ticks = start.Ticks.ToString();
        WriteFile("trial", ticks);
        Store.Set("license.trialStart", ticks);
        if (OperatingSystem.IsWindows())
            try { using var k = Registry.CurrentUser.CreateSubKey(RegPath); k.SetValue("t", ticks); } catch { }
        return start;
    }
}
