using System.Diagnostics;
using System.Net.Http;
using System.Reflection;
using System.Text;
using System.Text.Json.Nodes;

namespace Triage;

/// Opt-in crash reports. Nothing is sent unless the person says yes: after a problem the next launch asks once, and
/// Settings › Advanced has Ask me / Always / Never.
///
/// The report is built here from a short list of fields: the kind of error, where in Triage's code it happened, and the
/// Triage and Windows versions. Error messages are left out because they can hold file names. (crash.log keeps the full
/// text, on this PC only.) It goes straight to Sentry's intake with no Sentry library in the app.
///
/// Off entirely in builds made without the TRIAGE_CRASH_DSN environment variable. See Tools/CRASH_REPORTS.md.
public static class CrashReports
{
    const string Pending = "crash-pending.json";
    static readonly object gate = new();
    static bool saved, savedFatal;

    public const string AskTitle = "Triage hit a problem last time";
    public const string AskText = "Send a crash report to help fix it?\n\nIt says what kind of error it was, where in Triage's code it happened, and your Triage and Windows versions. No file names, screenshots, or anything you typed.";

    /// Where reports go, from a Sentry DSN (https://key@host/project).
    public sealed record Address(string Url, string Key)
    {
        public static Address? From(string? dsn)
        {
            if (!Uri.TryCreate(dsn?.Trim(), UriKind.Absolute, out var u) || u.Scheme != "https") return null;
            var project = u.AbsolutePath.Trim('/');
            if (u.UserInfo.Length == 0 || project.Length == 0 || !project.All(char.IsAsciiDigit)) return null;
            return new($"https://{u.Authority}/api/{project}/envelope/", u.UserInfo.Split(':')[0]);
        }
    }

    public static Address? To = Address.From(typeof(CrashReports).Assembly.GetCustomAttributes<AssemblyMetadataAttribute>().FirstOrDefault(a => a.Key == "CrashDsn")?.Value);
    public static bool Available => To != null;

    /// "ask" (the default), "always" or "never"
    public static string Choice
    {
        get => Store.Str("crash.send") is "always" or "never" ? Store.Str("crash.send")! : "ask";
        set { Store.Set("crash.send", value); if (value == "never") Drop(); }
    }

    /// An error nothing caught. Written to disk only; Settle decides about it at the next launch. The first problem of a
    /// run is kept, except that one that closed Triage replaces one that didn't.
    public static void Record(Exception? e, bool fatal)
    {
        try
        {
            if (e == null || !Available || Choice == "never") return;
            lock (gate)
            {
                if (saved && (savedFatal || !fatal)) return;
                saved = true; savedFatal = fatal;
                File.WriteAllText(Store.PathOf(Pending), Event(e, fatal).ToJsonString());
            }
        }
        catch { }
    }

    /// At launch: true when there's a report to ask about. A standing Always sends it, Never deletes it.
    public static bool Settle()
    {
        try
        {
            if (!Available || !File.Exists(Store.PathOf(Pending))) return false;
            if (Choice == "ask") return true;
            if (Choice == "always") _ = Send(); else Drop();
        }
        catch { }
        return false;
    }

    public static void Drop() { try { File.Delete(Store.PathOf(Pending)); } catch { } }

    /// Sends the waiting report and deletes it. Offline: it waits for the next launch.
    public static async Task<bool> Send(HttpMessageHandler? handler = null)
    {
        try
        {
            var f = Store.PathOf(Pending);
            if (To is not { } to || !File.Exists(f)) return false;
            var json = File.ReadAllText(f);
            File.Delete(f);
            var id = JsonNode.Parse(json)?["event_id"]?.GetValue<string>();
            if (id == null) return false;
            using var h = handler != null ? new HttpClient(handler, false) : new HttpClient();
            h.Timeout = TimeSpan.FromSeconds(20);
            using var m = new HttpRequestMessage(HttpMethod.Post, to.Url);
            m.Headers.TryAddWithoutValidation("X-Sentry-Auth", $"Sentry sentry_version=7, sentry_client=triage/1, sentry_key={to.Key}");
            var body = $"{{\"event_id\":\"{id}\"}}\n{{\"type\":\"event\",\"length\":{Encoding.UTF8.GetByteCount(json)}}}\n{json}\n";
            m.Content = new ByteArrayContent(Encoding.UTF8.GetBytes(body));
            m.Content.Headers.TryAddWithoutValidation("Content-Type", "application/x-sentry-envelope");
            try
            {
                using var r = await h.SendAsync(m);
                return r.IsSuccessStatusCode;
            }
            catch { if (!File.Exists(f)) File.WriteAllText(f, json); return false; }
        }
        catch { return false; }
    }

    /// The whole report. If it isn't written here, it isn't sent.
    public static JsonObject Event(Exception e, bool fatal)
    {
        // the cause first and the outermost last, frames oldest first: the order Sentry reads
        var values = new JsonArray();
        var chain = new List<Exception>();
        for (var x = e; x != null && chain.Count < 5; x = x.InnerException) chain.Add(x);
        chain.Reverse();
        foreach (var x in chain)
        {
            var frames = new JsonArray();
            foreach (var f in new StackTrace(x, true).GetFrames().Take(100).Reverse())
            {
                var type = f.GetMethod()?.DeclaringType?.FullName ?? "";
                var o = new JsonObject
                {
                    ["module"] = type, ["function"] = f.GetMethod()?.Name ?? "?",
                    ["in_app"] = type.StartsWith("Triage.", StringComparison.Ordinal),
                };
                if (f.GetFileLineNumber() is > 0 and var line) { o["lineno"] = line; o["filename"] = f.GetFileName()?.Split('\\', '/')[^1]; }
                frames.Add(o);
            }
            values.Add(new JsonObject { ["type"] = x.GetType().FullName, ["stacktrace"] = new JsonObject { ["frames"] = frames } });
        }
        var v = (Assembly.GetEntryAssembly()?.GetName().Version ?? new Version(0, 0, 0)).ToString(3);
        return new JsonObject
        {
            ["event_id"] = Guid.NewGuid().ToString("N"),
            ["timestamp"] = DateTimeOffset.UtcNow.ToUnixTimeSeconds(),
            ["platform"] = "csharp",
            ["level"] = fatal ? "fatal" : "error",
            ["release"] = $"triage-windows@{v}",
            ["sdk"] = new JsonObject { ["name"] = "triage", ["version"] = "1", ["settings"] = new JsonObject { ["infer_ip"] = "never" } },
            ["contexts"] = new JsonObject { ["os"] = new JsonObject { ["name"] = "Windows", ["version"] = Environment.OSVersion.Version.ToString() } },
            ["exception"] = new JsonObject { ["values"] = values },
        };
    }
}
