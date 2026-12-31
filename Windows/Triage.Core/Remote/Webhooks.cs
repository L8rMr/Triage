using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage.Remote;

// Webhooks: this PC's alerts, to an address you pick.
//
// Slack and Discord get a message they can show; anything else gets JSON, signed so the other end can tell it came from
// here. Straight from this PC to that address: nothing of ours in between. The addresses are keys in themselves (anyone
// who has one can post), so they're kept with Triage's other keys. The Mac has the same (Sources/Triage/Webhooks.swift).

public sealed class Webhook
{
    public string Id { get; set; } = Guid.NewGuid().ToString("D"); public string Url { get; set; } = ""; public string Secret { get; set; } = "";
    public bool On { get; set; } = true; public string? Last { get; set; }
    public Webhook Copy() => (Webhook)MemberwiseClone();

    public enum Kinds { Slack, Discord, Plain }
    public static Kinds KindOf(string url)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var u)) return Kinds.Plain;
        if (u.Host == "hooks.slack.com") return Kinds.Slack;
        return u.Host is "discord.com" or "discordapp.com" or "ptb.discord.com" or "canary.discord.com" && u.AbsolutePath.StartsWith("/api/webhooks/") ? Kinds.Discord : Kinds.Plain;
    }
    /// What to call it on screen: never the whole address.
    public string Name => KindOf(Url) switch { Kinds.Slack => "Slack", Kinds.Discord => "Discord", _ => Uri.TryCreate(Url, UriKind.Absolute, out var u) ? u.Host : "?" };
    public string Tail => "Ends in " + Url[Math.Max(0, Url.Length - 4)..];

    /// What's wrong with an address. null: nothing.
    public static string? Problem(string s)
    {
        if (s.Length > 2000 || !Uri.TryCreate(s, UriKind.Absolute, out var u) || u.Scheme is not ("http" or "https") || u.Host.Length == 0) return "That isn't a web address. It starts with https://";
        if (u.UserInfo.Length > 0) return "Leave the name and password out of the address.";
        if (u.Scheme == "http" && !Near(u.Host)) return "Use an https:// address. Plain http:// only works for something on your own network.";
        return null;
    }
    /// On this PC, or on a network of yours.
    static bool Near(string h)
    {
        h = h.Trim('[', ']').ToLowerInvariant();
        if (h is "localhost" or "::1" || new[] { ".local", ".lan", ".home.arpa", ".ts.net" }.Any(h.EndsWith)) return true;
        if (!IPAddress.TryParse(h, out var ip) || ip.AddressFamily != System.Net.Sockets.AddressFamily.InterNetwork) return false;
        var p = ip.GetAddressBytes();
        return p[0] is 127 or 10 || p[0] == 192 && p[1] == 168 || p[0] == 172 && p[1] is >= 16 and <= 31 || p[0] == 100 && p[1] is >= 64 and <= 127 || p[0] == 169 && p[1] == 254;
    }
}

public sealed record WebhookEvent(string Kind, string Title, string Message, string Computer, long At, string Event = "alert", string Os = "windows", string? Id = null)
{
    public string Id { get; init; } = Id ?? Guid.NewGuid().ToString("D");
    public byte[] Body(Webhook.Kinds k)
    {
        static string Safe(string s) => s.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;");
        var said = $"**{Title}**\n{Message}\n{Computer}";
        var o = k switch
        {
            Webhook.Kinds.Slack => new JsonObject { ["text"] = $"*{Safe(Title)}*\n{Safe(Message)}\n{Safe(Computer)}" },
            Webhook.Kinds.Discord => new JsonObject { ["allowed_mentions"] = new JsonObject { ["parse"] = new JsonArray() }, ["content"] = said.Length > 1900 ? said[..1900] : said },
            _ => new JsonObject { ["at"] = At, ["computer"] = Computer, ["event"] = Event, ["id"] = Id, ["kind"] = Kind, ["message"] = Message, ["os"] = Os, ["title"] = Title, ["version"] = 1 },
        };
        return Encoding.UTF8.GetBytes(o.ToJsonString(ConnectorWire.Plain));
    }
    public static string Sign(string secret, long at, byte[] body) => "sha256=" + Convert.ToHexString(HMACSHA256.HashData(Encoding.UTF8.GetBytes(secret), Encoding.UTF8.GetBytes(at + ".").Concat(body).ToArray())).ToLowerInvariant();
}

public sealed class Webhooks
{
    static readonly Lazy<Webhooks> shared = new(() => new(() => Secrets.Get("webhooks"), b => { if (b != null) return Secrets.Set("webhooks", b); Secrets.Delete("webhooks"); return true; }));
    public static Webhooks Shared => shared.Value;
    public const int Most = 10;

    readonly object gate = new(); readonly List<Webhook> all; readonly Func<byte[]?, bool> keep; int waiting;
    public event Action? Changed;
    public List<Webhook> All { get { lock (gate) return all.Select(h => h.Copy()).ToList(); } }
    /// Tries again this long after each miss (seconds); the last one repeats, for a day.
    public double[] Waits = { 30, 120, 600, 1800 };
    // nowhere but the address you gave
    readonly HttpClient web = new(new SocketsHttpHandler { AllowAutoRedirect = false, UseCookies = false }) { Timeout = TimeSpan.FromSeconds(15) };

    /// The tests bring their own place to keep them.
    public Webhooks(Func<byte[]?> load, Func<byte[]?, bool> save)
    {
        keep = save; List<Webhook>? l = null;
        try { if (load() is { } b) l = JsonSerializer.Deserialize<List<Webhook>>(b); } catch { }
        all = l ?? new();
    }
    bool Save() { try { return keep(all.Count == 0 ? null : JsonSerializer.SerializeToUtf8Bytes(all)); } catch { return false; } }

    // MARK: Changing them

    /// What went wrong, or null.
    public string? Add(string url)
    {
        var u = url.Trim(); if (Webhook.Problem(u) is { } p) return p;
        lock (gate)
        {
            if (all.Any(h => h.Url == u)) return "That one's already here.";
            if (all.Count >= Most) return "Ten is the most. Remove one first.";
            all.Add(new() { Url = u, Secret = "whk_" + Convert.ToHexString(RandomNumberGenerator.GetBytes(24)).ToLowerInvariant() });
            if (!Save()) { all.RemoveAt(all.Count - 1); return "Triage couldn't save that on this PC."; }
        }
        Changed?.Invoke(); return null;
    }
    public void Remove(string id) { lock (gate) { all.RemoveAll(h => h.Id == id); Save(); } Changed?.Invoke(); }
    public void Turn(string id, bool on) => Change(id, h => h.On = on);
    void Change(string id, Action<Webhook> f) { lock (gate) { if (all.FirstOrDefault(h => h.Id == id) is not { } h) return; f(h); Save(); } Changed?.Invoke(); }

    // MARK: Sending

    public void Tell(string kind, string title, string message, double at)
    {
        foreach (var h in All.Where(h => h.On)) _ = Send(h.Id, new(kind, title, message, Platform.ComputerName, (long)at));
    }
    public Task<string> Test(string id) => Send(id, new("test", "Triage can reach you here", "This is what an alert looks like.", Platform.ComputerName, (long)Time.Now, "test"), test: true);

    /// What an answer means: it arrived (""), it's worth trying again (null), or it never will be (why).
    public static string? Read(int status) => status switch
    {
        >= 200 and < 300 => "",
        408 or 425 or 429 or >= 500 => null,
        >= 300 and < 400 => $"It sent us somewhere else ({status}). Use the address it points to",
        401 or 403 => $"It said no ({status}). Check the address",
        404 or 410 => $"Nothing's there any more ({status}). Make a new address",
        _ => $"It didn't take it ({status})",
    };

    public async Task<string> Send(string id, WebhookEvent e, int tries = 0, bool test = false)
    {
        Webhook? h; lock (gate) h = all.FirstOrDefault(x => x.Id == id)?.Copy();
        if (h == null || !h.On && !test) return "";
        var k = Webhook.KindOf(h.Url); var b = e.Body(k); var now = (long)Time.Now; int? status = null;
        try
        {
            using var r = new HttpRequestMessage(HttpMethod.Post, h.Url) { Content = new ByteArrayContent(b) };
            r.Content.Headers.ContentType = new("application/json"); r.Headers.TryAddWithoutValidation("User-Agent", "Triage");
            if (k == Webhook.Kinds.Plain) { r.Headers.TryAddWithoutValidation("X-Triage-Timestamp", now.ToString()); r.Headers.TryAddWithoutValidation("X-Triage-Signature", WebhookEvent.Sign(h.Secret, now, b)); }
            using var a = await web.SendAsync(r, HttpCompletionOption.ResponseHeadersRead).ConfigureAwait(false);
            status = (int)a.StatusCode;
        }
        catch { }
        var said = status is int s ? Read(s) : null; string words;
        if (said == "") words = "Sent at " + DateTime.Now.ToString("t");
        else if (said != null) words = said;
        else
        {
            words = status is int bad ? $"It's having trouble ({bad})" : "Couldn't reach it";
            // a test says so now; an alert keeps trying for a day
            if (!test && now - e.At < 86_400)
            {
                if (Interlocked.Increment(ref waiting) <= 50)
                {
                    words += ". Trying again";
                    _ = Task.Delay(TimeSpan.FromSeconds(Waits[Math.Min(tries, Waits.Length - 1)])).ContinueWith(_ => { Interlocked.Decrement(ref waiting); return Send(id, e, tries + 1); });
                }
                else Interlocked.Decrement(ref waiting);
            }
        }
        Change(id, x => x.Last = words);
        return words;
    }
}
