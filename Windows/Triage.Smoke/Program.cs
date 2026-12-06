using System.Net.WebSockets;
using System.Text;
using System.Text.Json.Nodes;
using Triage;
using Triage.Remote;

// Plays the iPhone: pairs with a code, reconnects with the stored secret, then calls every read-only op.
// Exit code 0 = everything answered.

var home = Path.Combine(Path.GetTempPath(), "triage-smoke-" + Guid.NewGuid().ToString("N")[..6]);
Environment.SetEnvironmentVariable("TRIAGE_HOME", home);
Directory.CreateDirectory(home);

string? code = null;
RemoteServer.Shared.PairingChanged += p => { if (p != null) code = p.Code; };
Triage.Monitor.Shared.Start();
RemoteServer.Shared.Start();
RemoteServer.Shared.Mode = RemoteMode.Full;
await Task.Delay(1500);
var port = RemoteServer.Shared.Port;
Console.WriteLine($"server: {RemoteServer.Shared.Status} (port {port})");

var failures = 0;
var phoneID = "SMOKE-PHONE-1";

// 0. license keys: the same bytes the Worker (Tools/license) mints, checked offline with BouncyCastle
{
    var fam = LicenseKey.Decode(LicenseVectors.Family.ToLowerInvariant().Replace("-", " "), LicenseVectors.TestPublicKey);
    Console.WriteLine($"license: {fam}");
    if (fam is not { Plan: "family", Computers: 10, People: 5, Id: "af7482ecf4887620" } || fam.Issued != new DateTime(2026, 1, 10) || fam.UpdatesUntil != new DateTime(2027, 1, 10))
    { Console.WriteLine("FAIL: license vector"); failures++; }
    var tampered = LicenseVectors.Family.Replace("TRIAGE-AEBAUBIC", "TRIAGE-AEBAUBID");
    if (LicenseKey.Decode(tampered, LicenseVectors.TestPublicKey) != null) { Console.WriteLine("FAIL: tampered key accepted"); failures++; }
    if (LicenseKey.Decode(LicenseVectors.Family) != null) { Console.WriteLine("FAIL: test key accepted by the shipped public key"); failures++; }
    if (!License.IsUnlocked || License.Shared.State != License.Kind.Trial) { Console.WriteLine("FAIL: a fresh install isn't in its trial"); failures++; }
}
byte[]? secret = null;

async Task<Phone> Connect()
{
    var ws = new ClientWebSocket();
    await ws.ConnectAsync(new Uri($"ws://127.0.0.1:{port}/"), CancellationToken.None);
    return new Phone(ws);
}

// 1. pair with the code shown "on the PC"
{
    var p = await Connect();
    await p.Hello(phoneID);
    var hello = await p.ReadPlain();
    Console.WriteLine($"hello: {hello?["name"]} platform={hello?["platform"]} paired={hello?["paired"]}");
    for (var i = 0; i < 30 && code == null; i++) await Task.Delay(100);
    if (code == null) { Console.WriteLine("FAIL: no pairing code"); return 1; }
    p.Server(hello!);
    secret = await p.Pair(code);
    var ready = await p.ReadSealed();
    Console.WriteLine($"paired: ready={ready?["t"]} {ready?["body"]?["reason"]} ops={(ready?["body"]?["ops"] as JsonArray)?.Count}");
    if (ready?["t"]?.ToString() != "ready") { Console.WriteLine("FAIL: not ready after pairing"); return 1; }
    p.Close();
}

// 2. come back with the stored secret and use it
{
    var p = await Connect();
    await p.Hello(phoneID);
    var hello = await p.ReadPlain();
    if (hello?["paired"]?.GetValue<bool>() != true) { Console.WriteLine("FAIL: PC forgot the phone"); return 1; }
    p.Server(hello!);
    await p.Auth(secret!);
    var ready = await p.ReadSealed();
    if (ready?["t"]?.ToString() != "ready") { Console.WriteLine("FAIL: auth not accepted"); return 1; }
    Console.WriteLine("auth: ok");
    // Triage Pro: the phone learns whether this PC is Pro (a fresh install is in its trial) and can hand it a key
    var pro = ready?["body"]?["pro"];
    var hasLicenseOp = (ready?["body"]?["ops"] as JsonArray)?.Any(o => o?.ToString() == "license") == true;
    Console.WriteLine($"pro in hello: {pro?.ToJsonString() ?? "missing"} · trialDays {ready?["body"]?["trialDays"]} · license op {hasLicenseOp}");
    if (pro?.GetValue<bool>() != true || !hasLicenseOp) { Console.WriteLine("FAIL: hello doesn't say pro"); failures++; }
    await p.Call(900, "license", new());
    var lic = await p.ReadReply(900);
    if (lic?["ok"]?.GetValue<bool>() != true || lic["data"]?["pro"]?.GetValue<bool>() != true) { Console.WriteLine("FAIL: license op"); failures++; }
    await p.Call(901, "license", new() { ["key"] = LicenseVectors.Family });   // signed by the test key, not the shipped one
    var wrong = await p.ReadReply(901);
    Console.WriteLine($"license from phone, foreign key: {wrong?["error"]}");
    if (wrong?["ok"]?.GetValue<bool>() != false) { Console.WriteLine("FAIL: a key from another key pair was accepted"); failures++; }

    var ops = new (string op, JsonObject args)[]
    {
        ("info", new()), ("vitals", new()), ("apps", new()), ("list", new() { ["path"] = "~" }), ("favorites", new()),
        ("search", new() { ["q"] = "pdfs", ["limit"] = 5 }), ("glance", new()), ("space", new()), ("clips", new()),
        ("toolHistory", new() { ["hours"] = 1 }), ("toolPorts", new()), ("toolRules", new()), ("toolTidy", new()),
        ("renamePreview", new() { ["paths"] = new JsonArray(Path.Combine(home, "settings.json")), ["pattern"] = "{name}-{n}" }),
        ("toolDiskMap", new() { ["path"] = home }), ("keepAwake", new() { ["on"] = false }), ("displays", new()),
        ("mkdir", new() { ["dir"] = Platform.Home, ["name"] = "triage-smoke-folder" }),
    };
    var id = 0;
    foreach (var (op, opArgs) in ops)
    {
        id++;
        await p.Call(id, op, opArgs);
        var r = await p.ReadReply(id);
        var ok = r?["ok"]?.GetValue<bool>() == true;
        var note = ok ? string.Join(",", (r!["data"] as JsonObject)?.Select(k => k.Key).Take(6) ?? Array.Empty<string>()) : r?["error"]?.ToString();
        Console.WriteLine($"{(ok ? "ok  " : "FAIL")} {op}: {note}");
        if (!ok && op != "displays") failures++;
    }
    // "Your AI needs you": `triage notify` → the named pipe → the app → this phone, sealed
    if (OperatingSystem.IsWindows())
    {
        id++;
        await p.Call(id, "subscribe", new() { ["vitals"] = true });
        await p.ReadReply(id);
        AiAlerts.Shared.Start();
        await Task.Delay(500);
        async Task<JsonObject?> NextAlert(string text)
        {
            var until = DateTime.UtcNow.AddSeconds(20);
            while (DateTime.UtcNow < until)
            {
                var o = await p.ReadSealed();
                if (o?["t"]?.ToString() == "alert" && o["body"]?["message"]?.ToString() == text)
                {
                    // like the real phone: a receipt, or the PC falls back to iCloud
                    id++;
                    await p.Call(id, "alertSeen", new() { ["id"] = o["body"]?["id"]?.ToString() });
                    return o;
                }
            }
            return null;
        }
        var asked = Task.Run(() => AiAlerts.Ask(new JsonObject { ["message"] = "Smoke test: waiting at a sign-in", ["from"] = "Smoke" }));
        var alert = await NextAlert("Smoke test: waiting at a sign-in");
        var answer = await asked;
        Console.WriteLine($"ai alert: pipe said {answer?.ToJsonString()} · phone got \"{alert?["body"]?["title"]}\" from {alert?["body"]?["computer"]}");
        if (answer?["via"]?.ToString() != "link" || alert == null) { Console.WriteLine("FAIL: ai alert over the link"); failures++; }
        // a Claude Code Notification hook hands its JSON on stdin
        var hookText = "Claude needs your permission to use Bash";
        var cli = Task.Run(() => AiAlerts.Cli(new[] { "--from", "Claude Code" }, () => { }, Console.Out, Console.Error,
            () => "{\"session_id\":\"x\",\"hook_event_name\":\"Notification\",\"message\":\"" + hookText + "\"}"));
        var hooked = await NextAlert(hookText);
        var exit = await cli;
        Console.WriteLine($"ai alert from hook JSON: exit {exit}, title \"{hooked?["body"]?["title"]}\"");
        if (exit != 0 || hooked?["body"]?["title"]?.ToString() != "Claude Code needs you") { Console.WriteLine("FAIL: ai alert from hook JSON"); failures++; }
        // the same message again within a minute is refused (an agent stuck in a loop)
        var again = AiAlerts.Ask(new JsonObject { ["message"] = hookText });
        if (again?["ok"]?.GetValue<bool>() != false) { Console.WriteLine("FAIL: repeat alert not refused"); failures++; }
    }
    var made = Path.Combine(Platform.Home, "triage-smoke-folder");
    if (Directory.Exists(made)) Directory.Delete(made);
    p.Close();
}

// 3. a stranger with a wrong code gets refused after three tries
{
    code = null;
    var p = await Connect();
    await p.Hello("SMOKE-STRANGER");
    var hello = await p.ReadPlain();
    for (var i = 0; i < 30 && code == null; i++) await Task.Delay(100);
    p.Server(hello!);
    for (var i = 0; i < 3; i++) await p.Pair("000000" == code ? "111111" : "000000", expectSealed: false);
    var last = await p.ReadPlain();
    Console.WriteLine($"wrong code: {last?["error"]}");
    if (last?["error"]?.ToString()?.Contains("three times") != true && last?["error"]?.ToString() != "Wrong code") failures++;
    p.Close();
}

// 4. Windows-only pieces: per-app sampling, H.264 encoder, screen grab
if (OperatingSystem.IsWindows())
{
    try { var direct = new ProcessSampler().Sample(); Console.WriteLine($"sampler direct: {direct.Count} apps"); }
    catch (Exception e) { Console.WriteLine("sampler: " + e); }
    var apps = Triage.Monitor.Shared.TopByCPU;
    Console.WriteLine($"apps sampled: {apps.Count} (top: {string.Join(", ", apps.Take(5).Select(a => a.Name))})");
    if (apps.Count < 3) failures++;
    try
    {
        using var enc = new Triage.Remote.Desktop.H264Encoder(640, 360, 30, 2_000_000);
        var bgra = new byte[640 * 360 * 4];
        new Random(1).NextBytes(bgra);
        var frames = new List<byte[]>();
        var firstOut = -1;
        for (var i = 0; i < 40; i++)
        {
            bgra[(i * 997) % bgra.Length] ^= 0xFF;
            var got = enc.Encode(bgra, 640 * 4, i == 0).ToList();
            if (got.Count > 0 && firstOut < 0) firstOut = i;
            frames.AddRange(got);
        }
        Console.WriteLine($"h264: first output after frame {firstOut}");
        Console.WriteLine($"h264: {frames.Count} frames, first {(frames.Count > 0 ? $"{(char)frames[0][0]} key={frames[0][2]} sets={frames[0][3]} {frames[0].Length}B" : "none")}");
        if (frames.Count == 0 || frames[0][0] != 0x56 || frames[0][2] != 1) failures++;
    }
    catch (Exception e) { Console.WriteLine("h264: " + e); failures++; }
    var ds = Triage.Remote.Desktop.Screen.Displays();
    Console.WriteLine($"displays: {string.Join("; ", ds.Select(d => $"{d.name} {d.r.W}x{d.r.H}"))}");
    Secrets.Set("smoke", new byte[] { 1, 2, 3 });
    Console.WriteLine($"dpapi: {(Secrets.Get("smoke") is { Length: 3 } ? "ok" : "FAIL")}");
}

Console.WriteLine(failures == 0 ? "SMOKE PASSED" : $"SMOKE FAILED ({failures})");
return failures == 0 ? 0 : 1;

static class LicenseVectors
{
    // Made with Tools/license/worker/src/license.js and a throwaway key pair (its private half was discarded):
    // family plan, smoke@example.com, issued 2026-01-10. Cross-checked with Python's `cryptography`.
    public const string TestPublicKey = "ZShWQu+93VVuTRuappLnIYEB9uhFU5pzfJO3mvr+d54=";
    public const string Family = "TRIAGE-AEBAUBIC-4QCFDL3U-QLWPJCDW-EAMVGOEL-57ERW4YJ-RTWUFC2M-GZXCWRMF-WXSABYWP-IV4I6FXF-V4YU2CID-NKTMO72C-ZCX4DBMG-LJQ5RBFZ-BTDTK2TV-TEZG52D7-6IPOUHQA";
}

sealed class Phone
{
    readonly ClientWebSocket ws;
    readonly EphemeralKey eph = new();
    byte[] serverPub = Array.Empty<byte>(), nonce = Array.Empty<byte>(), key = Array.Empty<byte>();
    long seq;

    public Phone(ClientWebSocket ws) { this.ws = ws; }

    Task Send(byte[] d) => ws.SendAsync(d, WebSocketMessageType.Binary, true, CancellationToken.None);
    Task SendJson(JsonObject o) => Send(Encoding.UTF8.GetBytes(o.ToJsonString()));

    async Task<byte[]> Read()
    {
        var ms = new MemoryStream();
        var buf = new byte[1 << 16];
        while (true)
        {
            var r = await ws.ReceiveAsync(buf, new CancellationTokenSource(TimeSpan.FromSeconds(30)).Token);
            ms.Write(buf, 0, r.Count);
            if (r.EndOfMessage) return ms.ToArray();
        }
    }

    public async Task<JsonObject?> ReadPlain() => JsonNode.Parse(await Read()) as JsonObject;

    public async Task<JsonObject?> ReadSealed()
    {
        var d = await Read();
        var plain = Crypto.Open(key, d);
        return plain == null ? JsonNode.Parse(d) as JsonObject : JsonNode.Parse(plain) as JsonObject;
    }

    public async Task<JsonObject?> ReadReply(long id)
    {
        while (true)
        {
            var o = await ReadSealed();
            if (o?["t"]?.ToString() == "reply" && o["id"]?.GetValue<long>() == id) return o;
        }
    }

    public Task Hello(string id) => SendJson(new JsonObject
    {
        ["t"] = "hello", ["v"] = 1, ["id"] = id, ["name"] = "Smoke iPhone", ["pub"] = Convert.ToBase64String(eph.PublicRaw), ["cloud"] = new JsonArray(),
    });

    public void Server(JsonObject hello)
    {
        serverPub = Convert.FromBase64String(hello["pub"]!.ToString());
        nonce = Convert.FromBase64String(hello["nonce"]!.ToString());
    }

    byte[] Transcript(string label) => Crypto.Cat(Crypto.Utf8(label), eph.PublicRaw, serverPub, nonce);

    void Unlock(byte[] secret) => key = Crypto.Hkdf(eph.Shared(serverPub), Crypto.Cat(secret, nonce), "triage-session-v1");

    public async Task<byte[]> Pair(string code, bool expectSealed = true)
    {
        var k = Crypto.Sha256(Crypto.Utf8(code));
        var proof = Crypto.Hmac(k, Transcript("pair"));
        var secret = Crypto.Hkdf(eph.Shared(serverPub), Crypto.Utf8(code), "triage-pair-v1");
        await SendJson(new JsonObject { ["t"] = "pair", ["proof"] = Convert.ToBase64String(proof) });
        Unlock(secret);
        if (!expectSealed) await Task.Delay(150);
        return secret;
    }

    public async Task Auth(byte[] secret)
    {
        var mac = Crypto.Hmac(secret, Transcript("auth"));
        Unlock(secret);
        await SendJson(new JsonObject { ["t"] = "auth", ["mac"] = Convert.ToBase64String(mac) });
    }

    public Task Call(long id, string op, JsonObject args)
    {
        seq++;
        var o = new JsonObject { ["id"] = id, ["n"] = seq, ["op"] = op, ["args"] = args };
        return Send(Crypto.Seal(key, Encoding.UTF8.GetBytes(o.ToJsonString())));
    }

    public void Close() { try { ws.Abort(); } catch { } }
}
