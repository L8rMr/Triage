namespace Triage.Cloud;

/// When this PC rewrites its route card in the Triage relay (Cloudflare KV, 1,000 writes a day on the free plan),
/// and how often it checks the mailbox for knocks. The same rules as Sources/Triage/RelayPolicy.swift.
public static class RelayPolicy
{
    /// How often the card is compared with the last one sent.
    public static readonly TimeSpan CheckEvery = TimeSpan.FromMinutes(30);
    /// An unchanged card is still rewritten after this long, so the relay's copy never goes stale.
    public static readonly TimeSpan RefreshAfter = TimeSpan.FromHours(24);
    /// Knocks: every 3 s for 15 minutes after a phone was around, once a minute after that, and every 15 minutes
    /// once no Android phone has registered or knocked for 3 days.
    public static readonly TimeSpan WarmFor = TimeSpan.FromMinutes(15), IdleAfter = TimeSpan.FromDays(3);
    public const double Fast = 3, Slow = 60, Idle = 900;

    /// The change check, from the stable parts of a card as Reach.Card() builds it (router doors only, before any
    /// STUN address): id, name, os, port, sorted LAN IPv4s, the router's publicHost/publicPort, and tcp/tls.
    /// Rotating temporary IPv6 addresses ("v6"), STUN-only addresses and "doors"/"seen" still travel in the card,
    /// they just don't cause a rewrite.
    public static string Signature(IReadOnlyDictionary<string, object?> c)
    {
        string S(string k) => c.TryGetValue(k, out var v) && v != null ? (v is bool b ? (b ? "true" : "false") : Convert.ToString(v, System.Globalization.CultureInfo.InvariantCulture) ?? "") : "";
        var lan = c.TryGetValue("lan", out var l) && l is System.Collections.IEnumerable e && l is not string
            ? string.Join(",", e.Cast<object?>().Select(x => x?.ToString() ?? "").Where(x => x.Length > 0 && !x.Contains(':')).OrderBy(x => x, StringComparer.Ordinal))
            : "";
        return $"id={S("id")}|name={S("name")}|os={S("os")}|port={S("port")}|lan={lan}|ph={S("publicHost")}|pp={S("publicPort")}|tcp={S("tcp")}|tls={S("tls")}";
    }

    /// Send the card to a mailbox only when it changed since the last one sent there, or that one is a day old.
    public static bool ShouldSend(string sig, (string sig, DateTime at)? last, DateTime now) =>
        last is not var (s, at) || s != sig || now - at >= RefreshAfter;

    /// Seconds until the next knock check.
    public static double KnockDelay(DateTime now, DateTime warmUntil, double current, DateTime? lastAndroid)
    {
        if (now < warmUntil) return Fast;
        if (lastAndroid is not { } la || now - la >= IdleAfter) return Idle;
        return Math.Min(Math.Max(current * 2, Fast), Slow);
    }
}
