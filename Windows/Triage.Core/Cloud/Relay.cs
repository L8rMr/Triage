using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using Triage.Remote;

namespace Triage.Cloud;

// The Triage relay: iCloud's jobs, for phones without iCloud (Android). The same as Sources/Triage/Relay.swift.
//
// Each pairing has one mailbox on Triage's own Worker (Tools/license/worker/src/relay.js), named and keyed from the
// pairing secret only the phone and this PC hold:
//   auth = HKDF(secret, "triage-relay-auth-v1")   signs requests (HMAC-SHA256); filed with the Worker once
//   id   = hex(SHA-256(auth))[0..32]              the mailbox name
//   key  = HKDF(secret, "triage-relay-key-v1")    ChaChaPoly for every envelope, bound to its kind ("alert", "card"…)
// The Worker (and Google, which carries the push) only ever sees ids, push tokens and ciphertext.
// Only phones that asked for it (`pushRegister`, sent by Triage for Android) get a mailbox.

public sealed class RelayKeys
{
    public readonly byte[] Auth, Key;
    public readonly string Id;

    public RelayKeys(byte[] secret)
    {
        Auth = Crypto.Hkdf(secret, Array.Empty<byte>(), "triage-relay-auth-v1");
        Id = Convert.ToHexString(Crypto.Sha256(Auth)[..16]).ToLowerInvariant();
        Key = Crypto.Hkdf(secret, Array.Empty<byte>(), "triage-relay-key-v1");
    }

    public static byte[] Aad(string kind) => Crypto.Utf8("triage-relay-v1:" + kind);

    public static string Seal(byte[] key, string kind, byte[] plain, byte[]? nonce = null)
    {
        nonce ??= Crypto.Random(12);
        var ct = new byte[plain.Length];
        var tag = new byte[16];
        using (var c = new ChaCha20Poly1305(key)) c.Encrypt(nonce, plain, ct, tag, Aad(kind));
        return Convert.ToBase64String(Crypto.Cat(nonce, ct, tag));
    }

    public static byte[]? Open(byte[] key, string kind, string env)
    {
        try
        {
            var box = Convert.FromBase64String(env);
            if (box.Length < 28) return null;
            var plain = new byte[box.Length - 28];
            using var c = new ChaCha20Poly1305(key);
            c.Decrypt(box[..12], box[12..^16], box[^16..], plain, Aad(kind));
            return plain;
        }
        catch { return null; }
    }

    public string Seal(string kind, byte[] plain, byte[]? nonce = null) => Seal(Key, kind, plain, nonce);
    public JsonObject? Open(string kind, string env) => Open(Key, kind, env) is { } p ? Json.Parse(p) : null;

    /// x-triage-sig: HMAC(auth, "METHOD\nPATH\nTIME\nhex(SHA-256(body))").
    public string Sign(string method, string path, long time, byte[] body) =>
        Convert.ToHexString(Crypto.Hmac(Auth, Crypto.Utf8($"{method}\n{path}\n{time}\n{Convert.ToHexString(Crypto.Sha256(body)).ToLowerInvariant()}"))).ToLowerInvariant();
}

public sealed class Relay
{
    public static readonly Relay Shared = new();
    public static string Base = Environment.GetEnvironmentVariable("TRIAGE_RELAY_URL") ?? "https://triage.fyi/api/relay";
    static readonly HttpClient http = new() { Timeout = TimeSpan.FromSeconds(8) };
    readonly object gate = new();
    Timer? timer;
    double delay = 3;
    DateTime warmUntil = DateTime.MinValue, lastPublish = DateTime.MinValue;
    /// mailbox id → (signature of the card sent, when). Kept across launches so a restart doesn't rewrite KV.
    readonly Dictionary<string, (string sig, DateTime at)> lastCard = LoadLastCard();

    static Dictionary<string, (string, DateTime)> LoadLastCard()
    {
        var m = new Dictionary<string, (string, DateTime)>();
        try
        {
            if (JsonNode.Parse(Store.Str("relay.lastCard") ?? "{}") is JsonObject o)
                foreach (var (id, v) in o)
                    if (v is JsonArray a && a.Count == 2 && a[0]?.ToString() is string sg && a[1] is JsonNode t && double.TryParse(t.ToString(), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var secs))
                        m[id] = (sg, DateTimeOffset.FromUnixTimeMilliseconds((long)(secs * 1000)).UtcDateTime);
        }
        catch { }
        return m;
    }

    void RememberCard(string id, string sig)      // under gate
    {
        lastCard[id] = (sig, DateTime.UtcNow);
        var o = new JsonObject();
        foreach (var (k, (sg, at)) in lastCard) o[k] = new JsonArray(sg, new DateTimeOffset(at, TimeSpan.Zero).ToUnixTimeMilliseconds() / 1000.0);
        Store.Set("relay.lastCard", o.ToJsonString());
    }

    /// The last time any Android phone registered or knocked ("at" in relay.devices).
    DateTime? LastAndroidSeen()
    {
        lock (gate)
        {
            double? max = null;
            foreach (var d in Devices())
                if (RemoteServer.Shared.Secret(d.Key) != null && d.Value is JsonObject e && e.Dbl("at") is double at) max = max is double m ? Math.Max(m, at) : at;
            return max is double x ? DateTimeOffset.FromUnixTimeMilliseconds((long)(x * 1000)).UtcDateTime : null;
        }
    }
    readonly HashSet<string> served = new();

    // MARK: Phones with a mailbox

    static JsonObject Devices() { try { return JsonNode.Parse(Store.Str("relay.devices") ?? "{}") as JsonObject ?? new(); } catch { return new(); } }
    static JsonArray Queue() { try { return JsonNode.Parse(Store.Str("relay.queue") ?? "[]") as JsonArray ?? new(); } catch { return new(); } }

    /// Phones that registered and are still paired (forgetting a phone takes its mailbox with it).
    List<(string device, string? token)> Live()
    {
        lock (gate) return Devices().Where(d => RemoteServer.Shared.Secret(d.Key) != null).Select(d => (d.Key, d.Value?["token"]?.ToString())).ToList();
    }

    public bool HasDevices => Live().Count > 0;

    static RelayKeys? Keys(string device) => RemoteServer.Shared.Secret(device) is { } s ? new RelayKeys(s) : null;

    /// `pushRegister` from a phone: where to push, and keep alerts for it until it's back. Then hand over what waited.
    public void Register(Session s, string? token)
    {
        if (s.DeviceID is not { } device || Keys(device) is not { } k) return;
        List<JsonObject> waiting;
        lock (gate)
        {
            var d = Devices();
            var e = new JsonObject { ["at"] = DateTimeOffset.UtcNow.ToUnixTimeSeconds() };
            if (!string.IsNullOrEmpty(token)) e["token"] = token;
            d[device] = e;
            Store.Set("relay.devices", d.ToJsonString());
            waiting = TakeQueued(device);
        }
        foreach (var w in waiting) s.Push("alert", ToD(w));
        if (waiting.Count > 0) RemoteServer.Shared.Record(s.DeviceName, $"Handed over {waiting.Count} alert{(waiting.Count == 1 ? "" : "s")} kept while it was away");
        _ = Task.Run(async () =>
        {
            await Send("POST", "/register", new JsonObject { ["id"] = k.Id, ["auth"] = Convert.ToBase64String(k.Auth) }, null);
            await PublishCard(false);      // only if this mailbox's card changed or is a day old
        });
        Start();
    }

    List<JsonObject> TakeQueued(string device)      // under gate
    {
        var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        var all = Queue().OfType<JsonObject>().Where(q => now - (q.Dbl("at") ?? 0) < 86_400).ToList();
        var mine = all.Where(q => q.Str("device") == device).Select(q => q["body"] as JsonObject).OfType<JsonObject>().Select(b => (JsonObject)b.DeepClone()).ToList();
        Store.Set("relay.queue", new JsonArray(all.Where(q => q.Str("device") != device).Select(q => (JsonNode)q.DeepClone()).ToArray()).ToJsonString());
        return mine;
    }

    void Enqueue(JsonObject body, string device)    // under gate
    {
        var all = Queue().OfType<JsonObject>().Select(q => (JsonObject)q.DeepClone()).ToList();
        all.Add(new JsonObject { ["device"] = device, ["body"] = body.DeepClone(), ["at"] = DateTimeOffset.UtcNow.ToUnixTimeSeconds() });
        var mine = all.Where(q => q.Str("device") == device).ToList();
        if (mine.Count > 20) all.Remove(mine[0]);
        Store.Set("relay.queue", new JsonArray(all.Select(q => (JsonNode)q).ToArray()).ToJsonString());
    }

    /// No phone took the alert over the link: push it to every phone with a mailbox, and keep it for their next
    /// connection. Answers how many pushes Firebase took and how many phones it's kept for.
    public async Task<(int pushed, int kept)> Deliver(D body)
    {
        var live = Live();
        if (live.Count == 0) return (0, 0);
        var plain = Json.Bytes(body);
        var node = Json.Parse(plain) ?? new JsonObject();
        lock (gate) foreach (var (device, _) in live) Enqueue(node, device);
        var pushed = 0;
        foreach (var (device, token) in live)
        {
            if (string.IsNullOrEmpty(token) || Keys(device) is not { } k) continue;
            var (code, o) = await Send("POST", "/push", new JsonObject { ["token"] = token, ["env"] = k.Seal("alert", plain) }, k);
            if (code == 200) pushed++;
            else if (code == 410 || o?["gone"]?.GetValue<bool>() == true)
                lock (gate) { var d = Devices(); if (d[device] is JsonObject e) { e.Remove("token"); Store.Set("relay.devices", d.ToJsonString()); } }
        }
        return (pushed, live.Count);
    }

    // MARK: Route cards and knocks (what the iPhone reads from iCloud)

    public void Warm()
    {
        lock (gate)
        {
            warmUntil = DateTime.UtcNow + RelayPolicy.WarmFor;
            if (timer != null && delay > RelayPolicy.Fast) { delay = RelayPolicy.Fast; timer.Change(TimeSpan.FromSeconds(RelayPolicy.Fast), Timeout.InfiniteTimeSpan); }
        }
    }

    public void Start()
    {
        lock (gate)
        {
            if (timer != null || !RemoteServer.Shared.Exposed) return;
            delay = 3;
            timer = new Timer(async _ => await Tick(), null, TimeSpan.FromSeconds(2), Timeout.InfiniteTimeSpan);
        }
    }

    async Task Tick()
    {
        if (!RemoteServer.Shared.Exposed || !HasDevices) { lock (gate) { timer?.Dispose(); timer = null; } return; }
        var any = false;
        try
        {
            any = await ServeKnocks();
            if (DateTime.UtcNow - lastPublish > RelayPolicy.CheckEvery) await PublishCard(false);
        }
        catch { }
        var lastAndroid = LastAndroidSeen();
        lock (gate)
        {
            if (timer == null) return;
            if (any) warmUntil = DateTime.UtcNow + RelayPolicy.WarmFor;
            delay = RelayPolicy.KnockDelay(DateTime.UtcNow, warmUntil, delay, lastAndroid);
            timer.Change(TimeSpan.FromSeconds(delay), Timeout.InfiniteTimeSpan);
        }
    }

    /// This PC's card, with the address STUN sees when the router has no UDP door (as the iCloud record has it).
    static async Task<D> Card()
    {
        var c = Reach.Card();
        if (!c.ContainsKey("publicPort") && QuicDoor.Shared.Open && await Stun.Query(Ports.Quic) is var (h, p)) { c["publicHost"] = h; c["publicPort"] = p; }
        return c;
    }

    public async Task PublishCard(bool force)
    {
        if (!RemoteServer.Shared.Exposed) return;
        lastPublish = DateTime.UtcNow;
        // the change check uses the router-only card (no STUN address, no temporary IPv6): see RelayPolicy
        var sig = RelayPolicy.Signature(Reach.Card());
        var todo = new List<RelayKeys>();
        foreach (var (device, _) in Live())
        {
            if (Keys(device) is not { } k) continue;
            lock (gate) if (force || RelayPolicy.ShouldSend(sig, lastCard.TryGetValue(k.Id, out var prev) ? prev : ((string sig, DateTime at)?)null, DateTime.UtcNow)) todo.Add(k);
        }
        if (todo.Count == 0) return;
        var c = await Card();                      // the full card, STUN address and IPv6 included
        c["seen"] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;
        var plain = Json.Bytes(c);
        foreach (var k in todo)
            if ((await Send("PUT", "/box/card", new JsonObject { ["env"] = k.Seal("card", plain) }, k)).code == 200)
                lock (gate) RememberCard(k.Id, sig);
    }

    /// A phone away from home asked (through its mailbox) for a door: open the router toward it, answer with our address.
    async Task<bool> ServeKnocks()
    {
        var any = false;
        foreach (var (device, _) in Live())
        {
            if (Keys(device) is not { } k) continue;
            var (code, box) = await Send("GET", "/box/knock", null, k);
            if (code != 200 || box?.Str("env") is not { } env || k.Open("knock", env) is not { } o) continue;
            var ph = o.Str("phoneHost"); var pp = o.Int("phonePort"); var at = o.Dbl("at") ?? 0;
            if (ph == null || pp == null || DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0 - at > 30) continue;
            lock (gate) { if (!served.Add($"{k.Id}@{at}")) continue; }
            var me = PortMap.Udp.Mapped ?? (await Stun.Query(Ports.Quic) is var (h, p) ? (h, p) : null);
            Punch.Knock(Ports.Quic, ph, pp.Value);
            var door = new D { ["at"] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0 };
            if (me is var (mh, mp)) { door["macHost"] = mh; door["macPort"] = mp; }
            await Send("PUT", "/box/door", new JsonObject { ["env"] = k.Seal("door", Json.Bytes(door)) }, k);
            await Send("DELETE", "/box/knock", null, k);
            RemoteServer.Shared.Record("Phone", "Opened a direct internet connection (relay knock)");
            lock (gate) { var d = Devices(); if (d[device] is JsonObject e) { e["at"] = DateTimeOffset.UtcNow.ToUnixTimeSeconds(); Store.Set("relay.devices", d.ToJsonString()); } }   // still around
            any = true;
        }
        return any;
    }

    // MARK: Pair from anywhere (what same-iCloud pairing is to the iPhone)

    sealed class Invite { public byte[] Token = Array.Empty<byte>(); public string Id = ""; public DateTime Until; public int Fails; }
    Invite? invite;

    const string Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

    public static string Code(byte[] token)
    {
        var sb = new StringBuilder();
        int bits = 0, n = 0;
        foreach (var b in token)
        {
            bits = (bits << 8) | b; n += 8;
            while (n >= 5) { sb.Append(Alphabet[(bits >> (n - 5)) & 31]); n -= 5; }
        }
        var s = sb.ToString();
        return string.Join("-", Enumerable.Range(0, (s.Length + 3) / 4).Select(i => s.Substring(i * 4, Math.Min(4, s.Length - i * 4))));
    }

    public static string InviteID(byte[] t) => Convert.ToHexString(Crypto.Hkdf(t, Array.Empty<byte>(), "triage-invite-id-v1", 16)).ToLowerInvariant();
    public static byte[] InviteKey(byte[] t) => Crypto.Hkdf(t, Array.Empty<byte>(), "triage-invite-key-v1");

    /// A one-time code, good for 10 minutes: this PC's card goes to the relay sealed with it. Answers (code, QR text).
    public async Task<(string code, string qr)> MakeInvite()
    {
        if (!RemoteServer.Shared.Exposed) throw new RemoteError("Turn on Reach this PC from anywhere first");
        var t = Crypto.Random(10);
        var id = InviteID(t);
        var c = await Card();
        c["seen"] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;
        var (code, _) = await Send("PUT", "/invite/" + id, new JsonObject { ["env"] = RelayKeys.Seal(InviteKey(t), "invite", Json.Bytes(c)) }, null);
        if (code != 200) throw new RemoteError(code == 503 ? "The Triage relay isn't set up yet" : $"Couldn't reach the Triage relay ({code})");
        OpenInvite(t);
        RemoteServer.Shared.Record("This PC", "Made a code to pair a phone from anywhere (10 minutes)");
        var c16 = Code(t);
        return (c16, $"triage://invite?c={c16.Replace("-", "")}&m={RemoteServer.MacID}");
    }

    /// Start accepting this invite token (MakeInvite, or the Smoke test).
    public void OpenInvite(byte[] token) { lock (gate) invite = new Invite { Token = token, Id = InviteID(token), Until = DateTime.UtcNow.AddMinutes(10) }; }

    /// The token a phone's hello names, while that invite is open.
    public byte[]? InviteToken(string? id)
    {
        lock (gate) return invite != null && id != null && invite.Id == id && DateTime.UtcNow < invite.Until ? invite.Token : null;
    }

    public void InviteUsed()
    {
        string? id;
        lock (gate) { id = invite?.Id; invite = null; }
        if (id != null) _ = Send("DELETE", "/invite/" + id, null, null);
    }

    public void InviteFailed()
    {
        lock (gate)
        {
            if (invite == null) return;
            if (++invite.Fails >= 3) { invite = null; RemoteServer.Shared.Record("This PC", "Pair-from-anywhere code cancelled after three wrong tries"); }
        }
    }

    // MARK: HTTP

    static async Task<(int code, JsonObject? body)> Send(string method, string sub, JsonObject? body, RelayKeys? k)
    {
        try
        {
            var url = new Uri(Base + sub);
            var data = body == null ? Array.Empty<byte>() : Encoding.UTF8.GetBytes(body.ToJsonString());
            var req = new HttpRequestMessage(new HttpMethod(method), url);
            if (body != null) req.Content = new ByteArrayContent(data) { Headers = { { "content-type", "application/json" } } };
            if (k != null)
            {
                var t = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
                req.Headers.Add("x-triage-relay", k.Id);
                req.Headers.Add("x-triage-time", t.ToString());
                req.Headers.Add("x-triage-sig", k.Sign(method, url.AbsolutePath, t, data));
            }
            using var res = await http.SendAsync(req);
            return ((int)res.StatusCode, Json.Parse(await res.Content.ReadAsByteArrayAsync()));
        }
        catch { return (0, null); }
    }

    /// A JSON object back into the server's dictionary form (for Session.Push).
    public static D ToD(JsonObject o)
    {
        var d = new D();
        foreach (var (k, v) in o) d[k] = Plain(v);
        return d;
    }

    static object? Plain(JsonNode? n) => n switch
    {
        null => null,
        JsonObject o => ToD(o),
        JsonArray a => a.Select(Plain).ToList(),
        JsonValue v when v.TryGetValue<bool>(out var b) => b,
        JsonValue v when v.TryGetValue<double>(out var x) => x,
        JsonValue v when v.TryGetValue<string>(out var s) => s,
        _ => n.ToJsonString(),
    };
}
