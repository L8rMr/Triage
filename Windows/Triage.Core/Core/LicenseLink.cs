using Microsoft.Win32;

namespace Triage;

// One-tap unlock from the receipt email. Its button is https://triage.fyi/activate#TRIAGE-… (the key in
// the fragment, so no server ever logs it). That page opens triage://license?key=TRIAGE-…, which Windows hands to
// Triage.exe as its first argument. The key is then checked offline, exactly like one pasted in Settings › License.
// Same rules as the Mac (Sources/Triage/LicenseKey.swift, LicenseLink).
public static class LicenseLink
{
    public const string Scheme = "triage";
    public const string Host = "triage.fyi";
    /// The site's old address: receipts sent before the move still point there.
    public const string OldHost = "triage.alenlvovich.com";
    static readonly string[] Hosts = { Host, "www." + Host, OldHost, "www." + OldHost };

    /// The key a link carries; "" for a license link with no key in it; null when it isn't a license link at all
    /// (a file path, --background, triage://pair…), so the caller carries on as before.
    public static string? KeyFrom(string? arg)
    {
        if (string.IsNullOrWhiteSpace(arg) || !Uri.TryCreate(arg.Trim(), UriKind.Absolute, out var u)) return null;
        var frag = u.Fragment.Length > 1 ? Uri.UnescapeDataString(u.Fragment[1..]) : null;
        if (u.Scheme.Equals(Scheme, StringComparison.OrdinalIgnoreCase))
        {
            if (u.Host.ToLowerInvariant() is not ("license" or "activate" or "unlock")) return null;
            string? q = null;
            foreach (var part in u.Query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
            {
                var eq = part.IndexOf('=');
                if (eq > 0 && part[..eq].Equals("key", StringComparison.OrdinalIgnoreCase)) { q = Uri.UnescapeDataString(part[(eq + 1)..].Replace('+', ' ')); break; }
            }
            return (q ?? frag ?? "").Trim();
        }
        if (u.Scheme is "https" or "http")
        {
            var h = u.Host.ToLowerInvariant();
            if (Array.IndexOf(Hosts, h) < 0 || !u.AbsolutePath.StartsWith("/activate", StringComparison.OrdinalIgnoreCase)) return null;
            return (frag ?? "").Trim();
        }
        return null;
    }

    /// The first license link among the command-line arguments, if any.
    public static string? KeyFromArgs(IEnumerable<string> args)
    {
        foreach (var a in args) if (KeyFrom(a) is { } k) return k;
        return null;
    }

    /// Why a link's key can't work, before the signature is even checked; null when it's the right shape.
    public static string? ShapeProblem(string key)
    {
        var s = new System.Text.StringBuilder();
        foreach (var c in (key ?? "").ToUpperInvariant()) if (c is >= 'A' and <= 'Z' or >= '0' and <= '9') s.Append(c);
        var t = s.ToString();
        if (t.Length == 0) return "That link has no key in it. Copy the key from your receipt email and paste it in Settings › License.";
        var n = t.StartsWith("TRIAGE") ? t.Length - 6 : t.Length;
        if (n < 128) return "That link's key is cut short (some mail apps break long links). Copy the key from your receipt email and paste it in Settings › License.";
        if (n > 128) return "That link's key has extra characters on the end. Copy the key from your receipt email and paste it in Settings › License.";
        return null;
    }

    /// What Windows runs for a triage: link: this exe, with the link as its one argument.
    public static string Command(string exe) => $"\"{exe}\" \"%1\"";

    /// triage: links open this copy of Triage. Per user (HKCU), no admin; run on every launch so a moved or reinstalled
    /// Triage takes the links with it. The installer writes the same keys.
    public static void Register(string exe)
    {
        if (!OperatingSystem.IsWindows() || string.IsNullOrEmpty(exe)) return;
        try
        {
            using var k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\" + Scheme);
            k.SetValue("", "URL:Triage");
            k.SetValue("URL Protocol", "");
            using (var icon = k.CreateSubKey("DefaultIcon")) icon.SetValue("", $"\"{exe}\",0");
            using var cmd = k.CreateSubKey(@"shell\open\command");
            if (cmd.GetValue("") as string != Command(exe)) cmd.SetValue("", Command(exe));
        }
        catch { }
    }
}
