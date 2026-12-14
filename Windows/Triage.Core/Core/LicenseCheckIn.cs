using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;

namespace Triage;

/// Tells triage.fyi a key is in use, so the tracker can show which keys were redeemed and on how many computers, and so a
/// key that leaked can be revoked. Sends a SHA-256 of the key (never the key), a random id made for this install, the
/// platform, and the app version: nothing else. When a key is entered, then about once a day. Offline, or the server
/// down: nothing changes, the key keeps working, and it tries again later.
public static class LicenseCheckIn
{
    public static string Url = Environment.GetEnvironmentVariable("TRIAGE_LICENSE_SEEN") ?? "https://triage.fyi/api/license/seen";
    static readonly SemaphoreSlim one = new(1, 1);
    static Timer? timer;

    /// SHA-256 of the key, trimmed and upper-cased, as lowercase hex: the same on every platform and in the tracker.
    public static string Hash(string key) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(key.Trim().ToUpperInvariant()))).ToLowerInvariant();

    /// A random id for this install, made once. Not tied to the PC, the person, or the key.
    public static string InstallId
    {
        get
        {
            var id = Store.Str("install.id");
            if (id is { Length: >= 8 }) return id;
            id = Guid.NewGuid().ToString("N");
            Store.Set("install.id", id);
            return id;
        }
    }

    /// Check in at launch (after a short wait) and then every few hours, at most once a day.
    public static void Start()
    {
        timer ??= new Timer(_ => _ = Run(), null, TimeSpan.FromSeconds(30), TimeSpan.FromHours(6));
    }

    /// force: right after a key is entered. Returns true when the server answered.
    public static async Task<bool> Run(bool force = false, HttpMessageHandler? handler = null)
    {
        var key = License.Shared.KeyText;
        if (string.IsNullOrWhiteSpace(key)) return false;
        var last = Store.Dbl("license.checkedIn", 0);
        if (!force && DateTimeOffset.UtcNow.ToUnixTimeSeconds() - last < 20 * 3600) return false;
        if (!await one.WaitAsync(0)) return false;
        try
        {
            using var h = handler != null ? new HttpClient(handler, false) : new HttpClient();
            h.Timeout = TimeSpan.FromSeconds(15);
            var body = new JsonObject { ["k"] = Hash(key), ["i"] = InstallId, ["p"] = "windows", ["v"] = (System.Reflection.Assembly.GetEntryAssembly()?.GetName().Version ?? new Version(0, 0, 0)).ToString(3) };
            using var r = await h.PostAsync(Url, new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"));
            if (!r.IsSuccessStatusCode) return false;
            var o = JsonNode.Parse(await r.Content.ReadAsStringAsync()) as JsonObject;
            if (o?["ok"]?.GetValue<bool>() != true) return false;
            Apply(key, o["revoked"]?.GetValue<bool>() == true, o["computers"]?.GetValue<int>() ?? 0);
            return true;
        }
        catch { return false; }
        finally { one.Release(); }
    }

    /// What the server said about this key. Revoked is kept with the key's hash, so entering a different key clears it.
    public static void Apply(string key, bool revoked, int computers)
    {
        Store.Set("license.revoked", revoked ? Hash(key) : null);
        Store.Set("license.computers", (double)computers);
        Store.Set("license.checkedIn", (double)DateTimeOffset.UtcNow.ToUnixTimeSeconds());
        License.Shared.Refresh();
    }
}
