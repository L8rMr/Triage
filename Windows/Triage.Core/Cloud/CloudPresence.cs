using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using Triage.Remote;

namespace Triage.Cloud;

/// Triage anywhere, Windows edition: the same small record in your private iCloud database that a Mac keeps
/// (name, pairing key, addresses), so the iPhone finds this PC over cellular and pairs without a code.
/// Windows has no CloudKit framework, so this speaks CloudKit Web Services after you sign in to iCloud once.
public sealed class CloudPresence
{
    public static readonly CloudPresence Shared = new();
    public string Status { get; private set; } = "Starting…";
    public string? PublicAddress { get; private set; }
    public event Action? Changed;
    bool started, ready;
    Timer? publishTimer, pollTimer, keepAlive;
    DateTime lastPunch = DateTime.MinValue;
    readonly object timerGate = new();
    DateTime warmUntil = DateTime.MinValue;
    double pollDelay = 3;

    /// Shared with phones through the private database only; proves "same iCloud account" during pairing.
    /// Encrypted for this Windows user (DPAPI); older builds kept it in settings.json, so it moves over once.
    public static byte[] CloudSecret
    {
        get
        {
            lock (secretGate)
            {
                if (cached != null) return cached;
                var d = Secrets.Get("cloud-secret");
                if (d == null)
                {
                    byte[]? old = null;
                    if (Store.Str("remote.cloudSecret") is string s) try { old = Convert.FromBase64String(s); } catch { }
                    d = old ?? Crypto.Random(32);
                    Secrets.Set("cloud-secret", d);
                    if (Secrets.Get("cloud-secret") is { } back && back.SequenceEqual(d)) Store.Set("remote.cloudSecret", (string?)null);
                    else if (old == null) Store.Set("remote.cloudSecret", Convert.ToBase64String(d));      // no DPAPI: don't lose it
                }
                return cached = d;
            }
        }
    }
    static byte[]? cached;
    static readonly object secretGate = new();

    void Set(string s) { Status = s; Changed?.Invoke(); }

    public void Start()
    {
        if (started) return;
        started = true;
        PortMap.Udp.Changed += m => { _ = Publish(); };
        PortMap.Tcp.Changed += m => { _ = Publish(); };
        CloudKitWeb.Shared.SignedIn += () => _ = SetUp();
        _ = SetUp();
    }

    async Task SetUp()
    {
        if (!CloudKitWeb.Shared.Configured) { Set("iCloud isn't set up in this build yet"); return; }
        if (!CloudKitWeb.Shared.HasToken) { Set("Sign in to iCloud (Settings › iPhone) to reach this PC from anywhere"); return; }
        try { await CloudKitWeb.Shared.EnsureZone(); }
        catch (Exception e) { Set("iCloud: " + e.Message); return; }
        ready = true;
        ExposureChanged();
    }

    /// iPhone access or "Reach from anywhere" changed. Only while both are on does this PC publish itself, ping STUN
    /// and check for knocks; otherwise nothing leaves the PC, and the old record comes out of iCloud.
    public void ExposureChanged()
    {
        if (!ready) return;
        lock (timerGate)
        {
            if (RemoteServer.Shared.Exposed)
            {
                if (publishTimer != null) return;
                _ = Publish();
                publishTimer = new Timer(async _ => await Publish(), null, TimeSpan.FromMinutes(5), TimeSpan.FromMinutes(5));
                keepAlive = new Timer(async _ => await RefreshAddress(), null, TimeSpan.FromSeconds(25), TimeSpan.FromSeconds(25));
                if (!watchingNet)
                {
                    watchingNet = true;
                    // react to a new network right away (after DHCP settles) instead of waiting for the 25 s keep-alive
                    System.Net.NetworkInformation.NetworkChange.NetworkAddressChanged += (_, _) =>
                        _ = Task.Run(async () => { await Task.Delay(3000); await RefreshAddress(); });
                }
                warmUntil = DateTime.UtcNow.AddMinutes(15);
                pollDelay = 3;
                pollTimer = new Timer(async _ => await PollPunch(), null, TimeSpan.FromSeconds(3), Timeout.InfiniteTimeSpan);
            }
            else
            {
                publishTimer?.Dispose(); publishTimer = null;
                keepAlive?.Dispose(); keepAlive = null;
                pollTimer?.Dispose(); pollTimer = null;
                PublicAddress = null;
                Set(RemoteServer.Shared.Mode == RemoteMode.Off ? "Off" : "Home network only. Turn on Reach from anywhere to connect away from home.");
                if (Store.Bool("cloud.published")) _ = Unpublish();
            }
        }
    }

    /// A phone was just around: check for knocks every 3 s for the next 15 minutes, then slow down to once a minute.
    public void Warm()
    {
        lock (timerGate)
        {
            warmUntil = DateTime.UtcNow.AddMinutes(15);
            if (pollTimer == null || pollDelay <= 3) return;
            pollDelay = 3;
            pollTimer.Change(TimeSpan.FromSeconds(3), Timeout.InfiniteTimeSpan);
        }
    }

    async Task Unpublish()
    {
        try { await CloudKitWeb.Shared.Delete(new[] { "mac-" + RemoteServer.MacID }); Store.Set("cloud.published", false); } catch { }
    }

    string lastLan = "";
    bool watchingNet;

    async Task RefreshAddress()
    {
        if (!RemoteServer.Shared.Exposed) return;
        // our address on this network changed: tell the phones right away, before another computer gets the old one
        var lan = string.Join(",", Bonjour.LanAddresses().Select(x => x.ToString()));
        if (lan != lastLan)
        {
            var first = lastLan.Length == 0;
            lastLan = lan;
            if (!first)
            {
                // a new network: the old router's door is gone. Forget it, tell the phones where we are now (STUN),
                // then ask this network's router for a door of its own.
                RemoteServer.Shared.Record("Internet", "Network changed. Updating where phones can find this PC");
                PortMap.Udp.Forget(); PortMap.Tcp.Forget();
                await Publish();
                RemoteServer.Shared.OpenDoors();
                return;
            }
        }
        if (PortMap.Udp.Mapped != null) return;
        if (await Stun.Query(Ports.Quic) is var (h, p))
        {
            var s = $"{h}:{p}";
            if (s != PublicAddress) { PublicAddress = s; await Publish(); }
        }
    }

    public async Task Publish()
    {
        if (!CloudKitWeb.Shared.HasToken || !RemoteServer.Shared.Exposed) return;
        var a = PortMap.Udp.Mapped ?? (await Stun.Query(Ports.Quic) is var (h, p) ? (h, p) : null);
        if (a is var (ah, ap)) PublicAddress = $"{ah}:{ap}";
        var server = RemoteServer.Shared;
        var mode = RemoteServer.Raw(server.Mode) + (PortMap.Tcp.Mapped is var (_, tp) ? $";tcp={tp};tls" : "") + ";os=windows" + (VpnCheck.On() ? ";vpn" : "");
        var fields = new JsonObject
        {
            ["name"] = F(RemoteServer.ComputerName),
            ["macID"] = F(RemoteServer.MacID),
            ["secret"] = F(Convert.ToBase64String(CloudSecret)),
            ["lan"] = new JsonObject { ["value"] = new JsonArray(Bonjour.LanAddresses().Select(x => (JsonNode)x.ToString()).ToArray()) },
            ["port"] = F(RemoteServer.PreferredPort),
            ["quicPort"] = F(Ports.Quic),
            ["mode"] = F(mode),
            ["seen"] = F(DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()),
        };
        if (a is var (h2, p2)) { fields["publicHost"] = F(h2); fields["publicPort"] = F(p2); }
        try
        {
            await CloudKitWeb.Shared.Save("mac-" + RemoteServer.MacID, "TriageMac", fields);
            Store.Set("cloud.published", true);
            Set(PortMap.Tcp.Mapped != null || PortMap.Udp.Mapped != null ? "In iCloud · reachable from anywhere (router door open)"
                : PublicAddress != null ? "In iCloud · reachable through iCloud knock" : "In iCloud");
        }
        catch (Exception e) { Set("iCloud: " + e.Message); }
    }

    static JsonObject F(object v) => new() { ["value"] = v switch { string s => s, int i => i, long l => l, _ => JsonValue.Create(v) } };

    /// Every 3 s while a phone has been around lately, backing off to once a minute when nobody is.
    async Task PollPunch()
    {
        var served = await ServePunch();
        lock (timerGate)
        {
            if (pollTimer == null) return;
            if (served) warmUntil = DateTime.UtcNow.AddMinutes(15);
            pollDelay = DateTime.UtcNow < warmUntil ? 3 : Math.Min(pollDelay * 2, 60);
            pollTimer.Change(TimeSpan.FromSeconds(pollDelay), Timeout.InfiniteTimeSpan);
        }
    }

    async Task<bool> ServePunch()
    {
        if (!RemoteServer.Shared.Exposed || !CloudKitWeb.Shared.HasToken) return false;
        try
        {
            var rec = await CloudKitWeb.Shared.Lookup("punch-" + RemoteServer.MacID);
            var f = rec?["fields"] as JsonObject;
            if (f == null || V(f, "state") != "ask") return false;
            var ph = V(f, "phoneHost");
            if (ph == null || !int.TryParse(V(f, "phonePort"), out var pp)) return false;
            if (!long.TryParse(V(f, "at"), out var at) || DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() - at > 30_000) return false;
            if ((DateTime.UtcNow - lastPunch).TotalSeconds < 1) return false;
            lastPunch = DateTime.UtcNow;
            var me = PortMap.Udp.Mapped ?? (await Stun.Query(Ports.Quic) is var (h, p) ? (h, p) : null);
            Punch.Knock(Ports.Quic, ph, pp);
            f["state"] = F("ready");
            if (me is var (mh, mp)) { f["macHost"] = F(mh); f["macPort"] = F(mp); }
            await CloudKitWeb.Shared.Save("punch-" + RemoteServer.MacID, "TriagePunch", f, rec?["recordChangeTag"]?.GetValue<string>());
            RemoteServer.Shared.Record("iPhone", "Opened a direct internet connection");
            return true;
        }
        catch { return false; }
    }

    static string? V(JsonObject f, string k) => f[k]?["value"]?.ToString();
}

/// CloudKit Web Services for the private database (the Windows stand-in for CKContainer).
/// One-time sign-in through Apple's own page; the web auth token is kept encrypted for this Windows user.
public sealed class CloudKitWeb
{
    public static readonly CloudKitWeb Shared = new();
    public const string Container = "iCloud.com.alenlvovich.triage";
    /// The CloudKit API token (a public client token, like the ones CloudKit JS pages embed). Set at build time.
    public static string ApiToken = Environment.GetEnvironmentVariable("TRIAGE_CK_TOKEN") ?? BuildToken.Value;
    public const int CallbackPort = 52390;
    static readonly HttpClient http = new() { Timeout = TimeSpan.FromSeconds(15) };
    public event Action? SignedIn;
    readonly SemaphoreSlim gate = new(1, 1);

    public bool Configured => ApiToken.Length > 10;
    public bool HasToken => Token != null;

    string? Token
    {
        get { var b = Secrets.Get("ck-web-auth"); return b == null ? null : Encoding.UTF8.GetString(b); }
        set { if (value == null) Secrets.Delete("ck-web-auth"); else Secrets.Set("ck-web-auth", Encoding.UTF8.GetBytes(value)); }
    }

    string Url(string path) =>
        $"https://api.apple-cloudkit.com/database/1/{Container}/production/private/{path}?ckAPIToken={Uri.EscapeDataString(ApiToken)}" +
        (Token != null ? "&ckWebAuthToken=" + Uri.EscapeDataString(Token) : "");

    async Task<JsonObject> Post(string path, JsonObject body)
    {
        await gate.WaitAsync();
        try
        {
            var res = await http.PostAsync(Url(path), new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"));
            var text = await res.Content.ReadAsStringAsync();
            var o = JsonNode.Parse(text) as JsonObject ?? new JsonObject();
            Rotate(res, o);
            if (res.StatusCode == (HttpStatusCode)421 || res.StatusCode == HttpStatusCode.Unauthorized)
            {
                Token = null;
                throw new RemoteError("Sign in to iCloud again (Settings › iPhone)");
            }
            if (!res.IsSuccessStatusCode) throw new RemoteError(o["reason"]?.ToString() ?? $"CloudKit said {(int)res.StatusCode}");
            return o;
        }
        finally { gate.Release(); }
    }

    /// The web auth token changes as it's used: keep the newest one.
    void Rotate(HttpResponseMessage res, JsonObject o)
    {
        if (o["ckWebAuthToken"]?.ToString() is { Length: > 10 } t) Token = t;
        if (res.Headers.TryGetValues("X-Apple-CloudKit-Web-Auth-Token", out var h) && h.FirstOrDefault() is { Length: > 10 } ht) Token = ht;
    }

    /// AI alerts live in a zone of their own: the phone watches the whole zone, so nothing else may write there.
    public const string AlertZone = "TriageAlerts";

    public async Task EnsureZone(string zone = "Triage")
    {
        await Post("zones/modify", new JsonObject
        {
            ["operations"] = new JsonArray(new JsonObject { ["operationType"] = "create", ["zone"] = new JsonObject { ["zoneID"] = new JsonObject { ["zoneName"] = zone } } }),
        }).ContinueWith(t => { });       // "already exists" is fine
    }

    public async Task Save(string recordName, string type, JsonObject fields, string? changeTag = null, string zone = "Triage")
    {
        var rec = new JsonObject { ["recordName"] = recordName, ["recordType"] = type, ["fields"] = fields.DeepClone() };
        if (changeTag != null) rec["recordChangeTag"] = changeTag;
        var o = await Post("records/modify", new JsonObject
        {
            ["operations"] = new JsonArray(new JsonObject { ["operationType"] = changeTag != null ? "update" : "forceReplace", ["record"] = rec }),
            ["zoneID"] = new JsonObject { ["zoneName"] = zone },
        });
        if (o["records"] is JsonArray a && a.FirstOrDefault() is JsonObject r && r["serverErrorCode"] != null)
            throw new RemoteError(r["reason"]?.ToString() ?? r["serverErrorCode"]!.ToString());
    }

    public async Task Delete(IEnumerable<string> recordNames, string zone = "Triage")
    {
        var ops = new JsonArray(recordNames.Select(n => (JsonNode)new JsonObject
        {
            ["operationType"] = "forceDelete", ["record"] = new JsonObject { ["recordName"] = n },
        }).ToArray());
        if (ops.Count == 0) return;
        await Post("records/modify", new JsonObject { ["operations"] = ops, ["zoneID"] = new JsonObject { ["zoneName"] = zone } });
    }

    public async Task<JsonObject?> Lookup(string recordName)
    {
        var o = await Post("records/lookup", new JsonObject
        {
            ["records"] = new JsonArray(new JsonObject { ["recordName"] = recordName }),
            ["zoneID"] = new JsonObject { ["zoneName"] = "Triage" },
        });
        return o["records"] is JsonArray a && a.FirstOrDefault() is JsonObject r && r["serverErrorCode"] == null ? r : null;
    }

    /// Starts Apple's sign-in: returns the page to open. The page sends the token back to a tiny listener on this PC.
    public async Task<string?> BeginSignIn()
    {
        if (!Configured) return null;
        Token = null;
        var res = await http.GetAsync($"https://api.apple-cloudkit.com/database/1/{Container}/production/private/users/caller?ckAPIToken={Uri.EscapeDataString(ApiToken)}");
        var o = JsonNode.Parse(await res.Content.ReadAsStringAsync()) as JsonObject;
        var url = o?["redirectURL"]?.ToString();
        if (url == null) return null;
        _ = Listen();
        return url;
    }

    /// Catches Apple's redirect (http://localhost:52390/…?ckWebAuthToken=…).
    async Task Listen()
    {
        using var l = new HttpListener();
        l.Prefixes.Add($"http://localhost:{CallbackPort}/");
        l.Prefixes.Add($"http://127.0.0.1:{CallbackPort}/");
        try { l.Start(); } catch { return; }
        var deadline = DateTime.UtcNow.AddMinutes(10);
        while (DateTime.UtcNow < deadline)
        {
            var ctxTask = l.GetContextAsync();
            if (await Task.WhenAny(ctxTask, Task.Delay(TimeSpan.FromMinutes(10))) != ctxTask) break;
            var ctx = ctxTask.Result;
            var token = ctx.Request.QueryString["ckWebAuthToken"] ?? ctx.Request.QueryString["ckSession"];
            var ok = !string.IsNullOrEmpty(token);
            var page = ok ? "<html><body style='font-family:Segoe UI;background:#0B0D10;color:#3DDC97;text-align:center;padding-top:20vh'><h2>Triage is signed in to iCloud.</h2><p style='color:#999'>You can close this tab.</p></body></html>"
                          : "<html><body style='font-family:Segoe UI;text-align:center;padding-top:20vh'><h2>That didn't work.</h2><p>Try signing in again from Triage.</p></body></html>";
            var b = Encoding.UTF8.GetBytes(page);
            ctx.Response.ContentType = "text/html; charset=utf-8";
            ctx.Response.OutputStream.Write(b);
            ctx.Response.Close();
            if (ok) { Token = token; SignedIn?.Invoke(); break; }
        }
        l.Stop();
    }

    public void SignOut() { Token = null; }
}

/// Filled in by the build (CI writes the token here); empty in source control.
public static partial class BuildToken
{
    public static string Value => Get();
    static partial void Fill(ref string v);
    static string Get() { var v = ""; Fill(ref v); return v; }
}


/// A VPN is carrying this PC's traffic (a work VPN, for example). Reported to the phone so it can say why it can't connect.
public static class VpnCheck
{
    static readonly string[] Words = { "vpn", "anyconnect", "globalprotect", "pangp", "wireguard", "fortinet", "forticlient", "zscaler",
                                       "juniper", "pulse secure", "openvpn", "tap-windows", "wintun", "nordlynx", "tunnel" };
    public static bool On()
    {
        try
        {
            foreach (var ni in System.Net.NetworkInformation.NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus != System.Net.NetworkInformation.OperationalStatus.Up) continue;
                var d = (ni.Description + " " + ni.Name).ToLowerInvariant();
                var vpnish = ni.NetworkInterfaceType == System.Net.NetworkInformation.NetworkInterfaceType.Ppp || Words.Any(d.Contains);
                if (!vpnish || d.Contains("tailscale") || d.Contains("hyper-v") || d.Contains("wsl")) continue;
                if (ni.GetIPProperties().UnicastAddresses.Any(a => a.Address.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork)) return true;
            }
        }
        catch { }
        return false;
    }
}
