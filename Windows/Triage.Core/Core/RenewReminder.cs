namespace Triage;

/// A heads-up before a key's 12 months of updates run out: at 30, 7 and 1 days left, one reminder each (a
/// notification, and a card on Home until it's closed). Each fires once per key and expiry date, so renewing (a new
/// key with a later date) starts fresh. Same rules as the Mac (Sources/Triage/RenewReminder.swift).
public static class RenewReminder
{
    public static readonly int[] Thresholds = { 30, 7, 1 };
    public const string RenewBase = "https://triage.fyi/renew/";

    /// Whole days from today (UTC) to the last day of updates. 0 or less: they've run out.
    public static int DaysLeft(DateTime updatesUntil, DateTime now) => (updatesUntil.Date - now.ToUniversalTime().Date).Days;

    /// The reminder due with this many days left: the tightest threshold reached (1, else 7, else 30), or null.
    /// Missing one (Triage was closed at 30) never stacks up: at 5 days left only the 7-day one is due.
    public static int? Threshold(int daysLeft)
    {
        if (daysLeft <= 0) return null;
        foreach (var t in Thresholds.OrderBy(t => t)) if (daysLeft <= t) return t;
        return null;
    }

    /// Only keys that run out and cover this build: not Founder's Lifetime, not 14-day test keys, not ones already ended.
    public static bool Applies(LicenseInfo? i, bool licensed) => i != null && licensed && !i.Lifetime && !i.Expires && !i.Gift;   // gift keys: updates forever, nothing to renew

    /// What "once" is counted by: this key, this expiry date, this threshold.
    public static string Tag(LicenseInfo i, int threshold) => $"{i.Id}:{i.UpdatesUntil:yyyy-MM-dd}:{threshold}";

    /// The threshold to notify about now, or null. `fired` holds the tags already notified.
    public static int? Due(LicenseInfo? i, bool licensed, DateTime now, ICollection<string> fired)
    {
        if (!Applies(i, licensed) || Threshold(DaysLeft(i!.UpdatesUntil, now)) is not int t) return null;
        return fired.Contains(Tag(i, t)) ? null : t;
    }

    /// The Home card to show, or null: the current threshold, until it's closed.
    public static int? Banner(LicenseInfo? i, bool licensed, DateTime now, ICollection<string> dismissed)
    {
        if (!Applies(i, licensed) || Threshold(DaysLeft(i!.UpdatesUntil, now)) is not int t) return null;
        return dismissed.Contains(Tag(i, t)) ? null : t;
    }

    /// "in 7 days" / "tomorrow"
    public static string When(int daysLeft) => daysLeft == 1 ? "tomorrow" : $"in {daysLeft} days";

    public static string Title(int daysLeft) => $"Your Triage updates run out {When(daysLeft)}";

    /// What renewing does. The Store copy can't stay on an older version, so it says what happens instead.
    public static string Detail(bool store) => "Write to hello@triage.fyi for a free updates-forever key" +
        (store ? ". After that, new updates will switch this PC to Free until you renew." : " — your current version keeps working either way.");

    public static string Message(int daysLeft, bool store) => $"{Title(daysLeft)}. {Detail(store)}";

    /// The start of a key and nothing more ("TRIAGE-ABCDEFGH"), for the renew page to recognize. Never the whole key.
    public static string? KeyPrefix(string? key)
    {
        if (string.IsNullOrWhiteSpace(key)) return null;
        var s = new string(key.ToUpperInvariant().Where(c => c is >= 'A' and <= 'Z' or >= '0' and <= '9').ToArray());
        if (s.StartsWith("TRIAGE")) s = s[6..];
        return s.Length >= 8 ? "TRIAGE-" + s[..8] : null;
    }

    /// The one renew link (reminders and every Renew button): the whole key rides after the #, which browsers never send
    /// to a server, so triage.fyi/renew/ can hand it to the checkout (a renewal is only ever for a key you already have).
    public static string RenewLink(string? key)
    {
        var k = new string((key ?? "").ToUpperInvariant().Where(c => c is >= 'A' and <= 'Z' or >= '0' and <= '9' or '-').ToArray());
        return k.Length >= 16 ? RenewBase + "#" + k : RenewBase;
    }
}
