using System.Globalization;

namespace Triage;

// Alerts you pick yourself, the pure half: what can be watched, when a reading is worth telling you about, and what the
// alert says. No clock, no settings, no machine in here, so the build tests every rule. Mac: Sources/Triage/WatchRules.swift,
// the same rules with the same tests: change both together.

/// One thing Triage can watch. `Under`: tells you when it falls below the limit instead of when it goes over.
/// `Slack`: how far back it has to come before it can tell you again. `Smooth`: a short dip doesn't start the count over.
public sealed record WatchKind(string Id, string Title, string What, int[] Limits, int Limit, int[] Minutes, int For, bool Under = false, double Slack = 5, bool Smooth = false)
{
    public static readonly WatchKind[] All =
    {
        new("cpu", "The processor is busy", "Over", new[] { 50, 60, 70, 80, 90, 95 }, 90, new[] { 1, 2, 5, 10, 15, 30 }, 5, Smooth: true),
        new("mem", "Memory is full", "Over", new[] { 70, 80, 85, 90, 95 }, 90, new[] { 1, 2, 5, 10, 15, 30 }, 5, Smooth: true),
        new("hot", "It's running hot", "At", new[] { 2, 3 }, 2, new[] { 1, 2, 5, 10, 15, 30 }, 2, Slack: 1),
        new("heart", "The heart rate is high", "Over", new[] { 100, 110, 120, 130, 140, 150, 160 }, 120, new[] { 1, 2, 5, 10, 15, 30 }, 5, Slack: 10, Smooth: true),
        new("disk", "Running out of space", "Under", new[] { 2, 5, 10, 20, 50, 100, 200 }, 10, Array.Empty<int>(), 0, Under: true, Slack: 2),
        new("battery", "The battery is low", "Under", new[] { 5, 10, 15, 20, 30, 40, 50 }, 20, Array.Empty<int>(), 0, Under: true),
        new("net", "The internet is down", "", Array.Empty<int>(), 1, new[] { 1, 2, 5, 10, 15, 30 }, 2, Slack: 1),
    };
    public static WatchKind? Of(string id) => All.FirstOrDefault(k => k.Id == id);

    public string LimitText(int v) => Id switch { "heart" => $"{v} bpm", "disk" => $"{v} GB", "hot" => v >= 3 ? "Very hot" : "Hot", "net" => "", _ => $"{v}%" };
    public static string ForText(int m) => m == 1 ? "1 minute" : $"{m} minutes";
    public bool Bad(double v, int limit) => Id is "hot" or "net" ? v >= limit : Under ? v < limit : v > limit;
    public bool Fine(double v, int limit) => Id is "hot" or "net" ? v <= limit - Slack : Under ? v >= limit + Slack : v <= limit - Slack;
}

/// How one rule is doing. Told: it already told you about this stretch, and stays quiet until things have been fine again.
public sealed class WatchState
{
    public double? Since, LastAt, Eased;
    public double ToldAt; public bool Told;

    public const double Again = 30 * 60;      // never twice within half an hour, however often it comes and goes
    const double Asleep = 150;                // no readings for this long: the computer slept, so the count starts over
    const double Ease = 20;

    /// A reading (null: it can't be read, or doesn't apply, like a battery while it's plugged in). True: tell them, now.
    public bool Step(double now, double? value, WatchKind k, int limit, int minutes)
    {
        var gap = LastAt is double l ? now - l : 0;
        LastAt = now;
        if (gap is > Asleep or < 0) { Since = null; Eased = null; }
        if (value is not double x || !double.IsFinite(x)) { Since = null; Eased = null; Told = false; return false; }
        if (k.Smooth) { Eased = Eased is double e ? e + (x - e) * (1 - Math.Exp(-Math.Max(gap, 0) / Ease)) : x; x = Eased.Value; }
        if (k.Fine(x, limit)) Told = false;
        if (!k.Bad(x, limit)) { Since = null; return false; }
        Since ??= now;
        if (Told || now - Since < minutes * 60 || (ToldAt > 0 && now >= ToldAt && now - ToldAt < Again)) return false;
        Told = true; ToldAt = now;
        return true;
    }
}

/// The app behind it: its name, and how much it's using, already in words.
public sealed record Blame(string Name, string Amount);

public static class WatchWords
{
    static readonly CultureInfo En = CultureInfo.GetCultureInfo("en-US");
    public static string Clock(DateTime t) => t.ToString("h:mm tt", En);

    public static (string title, string message) Alert(WatchKind k, double value, int limit, int minutes, Blame? app, string machine, int? minutesLeft = null)
    {
        var stretch = $"for {WatchKind.ForText(minutes)}";
        var most = app == null ? "No single app stands out: it's spread across many." : $"{app.Name} is using the most, {app.Amount}.";
        return k.Id switch
        {
            "cpu" => ($"Processor over {limit}% {stretch}", most),
            "mem" => ($"Memory over {limit}% {stretch}", most),
            "heart" => ($"Heart rate over {limit} bpm {stretch}", most),
            "hot" => ($"Running {(limit >= 3 ? "very hot" : "hot")} {stretch}", app == null ? "Give it some air: check that nothing covers its vents." : $"{app.Name} is working it hardest, {app.Amount}."),
            "disk" => ($"Only {value.ToString(value < 10 ? "0.#" : "0", En)} GB of space left", $"Free Up Space can find things on this {machine} that are safe to clear."),
            "battery" => ($"Battery at {Math.Floor(value):0}%", minutesLeft is > 0 and < 1000 ? $"About {Left(minutesLeft.Value)} left, and it isn't plugged in." : "It isn't plugged in."),
            _ => ($"The internet has been down {stretch}", $"This {machine} is still on, but nothing on the internet answers it."),
        };
    }

    static string Left(int m) => m < 60 ? $"{m} minute{(m == 1 ? "" : "s")}" : m % 60 == 0 ? $"{m / 60} hour{(m == 60 ? "" : "s")}" : $"{m / 60} hour{(m < 120 ? "" : "s")} and {m % 60} minute{(m % 60 == 1 ? "" : "s")}";

    public static (string title, string message) Back(double seconds, DateTime since)
    {
        var m = Math.Max(1, (int)Math.Round(seconds / 60));
        return ("The internet is back", $"It was down for {Left(m)}, from {Clock(since)}.");
    }

    /// An alert that couldn't leave the computer when it happened says when that was.
    public static string Late(string message, double at, double now, DateTime when) => now - at < 180 ? message : $"At {Clock(when)}: {message}";
}

/// Alerts that haven't reached every phone yet, because the computer had no way out. Each way out is tried until it works once.
public sealed class WatchPost
{
    public string Id = "", Title = "", Message = "";
    public double At;
    public bool Link, Push, Cloud, Kept, Note;        // which ways have taken it (Kept: held for a phone's next connection; Note: written in the log)
    public const double Keep = 12 * 3600; public const int Most = 10;

    /// What's still worth sending: nothing older than 12 hours, and the newest ten.
    public static List<WatchPost> Fresh(IEnumerable<WatchPost> l, double now) => l.Where(p => now - p.At < Keep && p.At <= now + 60).OrderByDescending(p => p.At).Take(Most).OrderBy(p => p.At).ToList();
}
