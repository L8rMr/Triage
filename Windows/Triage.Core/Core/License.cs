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
    public string PlanName => Plan == "family" ? "Triage Family" : "Triage Pro";
    public string Seats => Plan == "family" ? $"{People} people, up to {Computers} computers, every phone"
        : $"You, on up to {Computers} computers (any mix of Mac and PC), plus all your phones";
}

public static class LicenseKey
{
    public const string PublicKey = "3DUVa1bhGVGQQF6jtG5r0ydItYrN273E7CaUOZurB/s="; // LICENSE_PUBLIC_KEY (Tools/license/keygen.mjs --write)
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
        if (b == null || b.Length != 80 || b[0] != 1) return null;
        try
        {
            var v = new Ed25519Signer();
            v.Init(false, new Ed25519PublicKeyParameters(Convert.FromBase64String(publicKey), 0));
            v.BlockUpdate(b, 0, 16);
            if (!v.VerifySignature(b[16..80])) return null;
        }
        catch { return null; }
        DateTime Day(int i) => Epoch.AddDays(b[i] << 8 | b[i + 1]);
        var plan = b[1] switch { 2 => "family", 3 => "appstore", _ => "pro" };
        return new LicenseInfo(plan, b[2], b[3], Day(4), Day(6), Convert.ToHexString(b, 8, 8).ToLowerInvariant());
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
    public const string BuyUrl = "https://triage.alenlvovich.com/buy";
    public const string Price = "$39";
    public const int TrialDays = 14;
    /// CI screenshots (--shots) and the smoke test show everything.
    public static bool Showcase;

    public enum Kind { Licensed, Trial, Expired }
    public event Action? Changed;
    public LicenseInfo? Info { get; private set; }
    public DateTime TrialStart { get; private set; }
    public DateTime TrialEnds => TrialStart.AddDays(TrialDays);

    License()
    {
        TrialStart = LoadTrialStart();
        var k = Secrets.Get("license.key") is { } raw ? Encoding.UTF8.GetString(raw) : Store.Str("license.key");
        Info = k != null ? LicenseKey.Decode(k) : null;
    }

    public Kind State => Info != null ? Kind.Licensed : DaysLeft > 0 ? Kind.Trial : Kind.Expired;
    public int DaysLeft => Math.Clamp(TrialDays - (int)((Now - TrialStart).TotalDays), 0, TrialDays);
    public static bool IsUnlocked => Showcase || Shared.State != Kind.Expired;
    public static readonly HashSet<string> FreeTools = new() { "clean" };
    public static readonly HashSet<string> FreeThemes = new() { "vitalos", "apple" };
    public static bool AllowsTheme(string id) => IsUnlocked || FreeThemes.Contains(id);

    /// Returns an error to show, or null when the key took.
    public string? Enter(string text)
    {
        var t = (text ?? "").Trim();
        if (t.Length == 0) return "Paste your key first";
        var i = LicenseKey.Decode(t);
        if (i == null) return "That key doesn't check out. Copy it again from your receipt email, dashes and all.";
        Secrets.Set("license.key", Encoding.UTF8.GetBytes(t));
        Store.Set("license.key", t);
        Info = i;
        Changed?.Invoke();
        return null;
    }

    public void Remove()
    {
        Secrets.Delete("license.key");
        Store.Set("license.key", (string?)null);
        Info = null;
        Changed?.Invoke();
    }

    /// 12 months of updates, then Triage keeps working as it is: auto-update stops installing anything newer.
    public bool CoversUpdate(DateTime released) => Info == null || released.ToUniversalTime() <= Info.UpdatesUntil.AddDays(1);

    /// The phone's hello and vitals carry this, so the phone can unlock its own Pro screens.
    public static void Stamp(D d)
    {
        d["pro"] = IsUnlocked;
        if (Shared.State == Kind.Trial) d["trialDays"] = Shared.DaysLeft;
        if (d.TryGetValue("ops", out var ops) && ops is List<string> l && !l.Contains("license")) l.Add("license");
    }

    /// The `license` op: the phone hands over a key it was given (or bought), or just asks how things stand.
    public static D Remote(string? key, string device, Action<string, string> record)
    {
        if (!string.IsNullOrWhiteSpace(key))
        {
            if (Shared.Enter(key) is { } e) throw new RemoteError(e);
            record(device, "Unlocked Triage Pro on this PC");
        }
        var d = new D();
        Stamp(d);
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

    static DateTime LoadTrialStart()
    {
        var found = new List<DateTime> { DateTime.UtcNow };
        if (Secrets.Get("license.trial") is { } raw && long.TryParse(Encoding.UTF8.GetString(raw), out var a)) found.Add(new DateTime(a, DateTimeKind.Utc));
        if (Store.Str("license.trialStart") is { } p && long.TryParse(p, out var b)) found.Add(new DateTime(b, DateTimeKind.Utc));
        if (OperatingSystem.IsWindows())
            try { if (Registry.CurrentUser.OpenSubKey(RegPath)?.GetValue("t") is string r && long.TryParse(r, out var c)) found.Add(new DateTime(c, DateTimeKind.Utc)); } catch { }
        var start = found.Where(d => d.Year >= 2024).Min();
        var ticks = start.Ticks.ToString();
        Secrets.Set("license.trial", Encoding.UTF8.GetBytes(ticks));
        Store.Set("license.trialStart", ticks);
        if (OperatingSystem.IsWindows())
            try { using var k = Registry.CurrentUser.CreateSubKey(RegPath); k.SetValue("t", ticks); } catch { }
        return start;
    }
}
