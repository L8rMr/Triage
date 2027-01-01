using System.Net.WebSockets;
using System.Text;
using System.Text.Json.Nodes;
using Triage;
using Triage.Remote;

// Plays the iPhone: pairs with a code, reconnects with the stored secret, then calls every read-only op.
// Exit code 0 = everything answered.

// `--signin-look`: what's waiting on this screen right now, for the test with real windows (.github/workflows/signin.yml)
if (args.Contains("--signin-look")) { Console.WriteLine("waiting: " + (SignInWatch.Waiting() is { } at ? $"{at.Kind} in {at.App}" : "nothing") + $" (front: {SignInWatch.Front()})"); return 0; }

var home = Path.Combine(Path.GetTempPath(), "triage-smoke-" + Guid.NewGuid().ToString("N")[..6]);
Environment.SetEnvironmentVariable("TRIAGE_HOME", home);
// the relay is never reached from here: pushes fail fast, so alerts are kept for the phone (checked in 1c)
Environment.SetEnvironmentVariable("TRIAGE_RELAY_URL", "http://127.0.0.1:9/api/relay");
Directory.CreateDirectory(home);

string? code = null, qr = null;
var autoAllow = true;          // plays the person clicking Allow on the PC's pairing window
RemoteServer.Shared.PairingChanged += p =>
{
    if (p == null) return;
    if (p.Allowed) { code = p.Code; qr = p.Qr; }
    else if (autoAllow) _ = Task.Run(async () => { await Task.Delay(50); RemoteServer.Shared.AllowPairing(); });
};
// phones name themselves with a UUID (a stable one per test phone here)
static string Id(string name) => new Guid(System.Security.Cryptography.MD5.HashData(System.Text.Encoding.UTF8.GetBytes(name))).ToString().ToUpperInvariant();

// an iPhone paired by an older build: its secret was filed under the bare phone id, next to the PC's other secrets
var legacyID = Id("SMOKE-LEGACY");
var legacySecret = Crypto.Random(32);
Store.Save("remote-devices.json", new List<RemoteDevice> { new(legacyID, "Old iPhone", Time.Now, null) });
Secrets.Set(legacyID, legacySecret);
Secrets.Set("license.key", System.Text.Encoding.UTF8.GetBytes("TRIAGE-SMOKE-NOT-A-PAIRING-SECRET"));

Triage.Monitor.Shared.Start();
RemoteServer.Shared.Start();
RemoteServer.Shared.Mode = RemoteMode.Full;
await Task.Delay(1500);
var port = RemoteServer.Shared.Port;
Console.WriteLine($"server: {RemoteServer.Shared.Status} (port {port})");

var failures = 0;
var phoneID = Id("SMOKE-PHONE-1");

// themes: 16, each once, Triage Classic right after Triage, and free like Triage and Apple Pro; Slumber Party last, and not free
{
    var ids = AppTheme.All.Select(t => t.Id).ToList();
    if (ids.Count != 16 || ids.Distinct().Count() != 16 || ids[^1] != "slumber" || AppTheme.All[^1].Name != "Slumber Party" || ids[0] != "vitalos" || ids[1] != "classic" || AppTheme.All[1].Name != "Triage Classic") { Console.WriteLine($"FAIL: themes are {string.Join(" ", ids)}"); failures++; }
    if (!License.FreeThemes.SetEquals(new[] { "vitalos", "classic", "apple" })) { Console.WriteLine($"FAIL: free themes are {string.Join(" ", License.FreeThemes)}"); failures++; }
    if (AppTheme.LightApple.Id != "apple" || AppTheme.DarkWin11.Id != "win11" || !AppTheme.HasModes("classic")) { Console.WriteLine("FAIL: a theme's other mode belongs to another theme"); failures++; }
    else Console.WriteLine($"ok   themes: {ids.Count}");
}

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
    // 12 months of updates: a key unlocks builds made before its updates-until, not after
    Console.WriteLine($"build date: {License.BuildDate:yyyy-MM-dd}");
    if (Math.Abs((DateTime.UtcNow - License.BuildDate).TotalDays) > 3) { Console.WriteLine("FAIL: no build date stamped"); failures++; }
    if (fam != null && (!License.Covers(fam, new DateTime(2026, 6, 1)) || License.Covers(fam, new DateTime(2027, 3, 1))))
    { Console.WriteLine("FAIL: updates-until vs build date"); failures++; }
    // Founder's Lifetime: updates forever, whatever the build; Founder #42; Pro seats
    var life = LicenseKey.Decode(LicenseVectors.Lifetime, LicenseVectors.LifetimePublicKey);
    Console.WriteLine($"lifetime: {life} founder {life?.Founder}");
    if (life is not { Plan: "lifetime", Lifetime: true, Computers: 3, People: 1, Founder: 42 } || life.UpdatesUntil != DateTime.MaxValue
        || !License.Covers(life, new DateTime(2099, 1, 1)) || !License.Covers(life, now: new DateTime(2099, 1, 1)) || !life.PlanName.Contains("updates forever"))
    { Console.WriteLine("FAIL: Founder's Lifetime key"); failures++; }
    var test = fam! with { Plan = "test" };
    if (License.Covers(test, now: new DateTime(2027, 2, 1)) || !License.Covers(test, now: new DateTime(2026, 6, 1))) { Console.WriteLine("FAIL: sandbox test key lifetime"); failures++; }
    // beta keys: format version 2, plan 6, Pro until their end date whatever the build, then free with the thank-you
    var beta = LicenseKey.Decode(LicenseVectors.Beta.ToLowerInvariant().Replace("-", " "), LicenseVectors.BetaPublicKey);
    Console.WriteLine($"beta: {beta}");
    if (beta is not { Plan: "beta", Beta: true, Expires: true, Computers: 3, People: 1, Id: "32755137d13cdca8" }
        || beta.Issued != new DateTime(2026, 12, 7) || beta.UpdatesUntil != new DateTime(2027, 3, 31) || beta.PlanName != "Triage Beta")
    { Console.WriteLine("FAIL: beta key vector"); failures++; }
    else
    {
        if (!License.Covers(beta, new DateTime(2099, 1, 1), now: new DateTime(2027, 3, 31, 23, 0, 0)) || License.Covers(beta, new DateTime(2026, 1, 1), now: new DateTime(2027, 4, 2)))
        { Console.WriteLine("FAIL: beta end date"); failures++; }
        if (!License.EndedLine(beta).Contains("$5 once") || License.EndedUrl(beta) != "https://triage.fyi/beta/thanks/" || License.EndedUrl(fam!) != License.RenewUrl)
        { Console.WriteLine("FAIL: beta ended offer"); failures++; }
    }
    if (LicenseKey.Decode(LicenseVectors.UnknownPlan, LicenseVectors.BetaPublicKey) != null) { Console.WriteLine("FAIL: unknown plan accepted"); failures++; }
    if (LicenseKey.Decode(LicenseVectors.BetaV1, LicenseVectors.BetaPublicKey) != null) { Console.WriteLine("FAIL: beta plan in a v1 key accepted"); failures++; }
    if (LicenseKey.Decode(LicenseVectors.Beta) != null) { Console.WriteLine("FAIL: beta vector accepted by the shipped public key"); failures++; }
}
byte[]? secret = null;

async Task<Phone> Connect()
{
    // turned off and on again, it takes the PC a moment to listen: a phone tries again too
    for (var n = 0; ; n++)
    {
        var ws = new ClientWebSocket();
        try { await ws.ConnectAsync(new Uri($"ws://127.0.0.1:{port}/"), CancellationToken.None); return new Phone(ws); }
        catch (WebSocketException) when (n < 20) { ws.Dispose(); await Task.Delay(250); }
    }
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
    var allowed = await p.ReadPlain();
    if (allowed?["t"]?.ToString() != "pairing") { Console.WriteLine($"FAIL: no 'allowed' after Allow ({allowed?.ToJsonString()})"); return 1; }
    secret = await p.Pair(code);
    var ready = await p.ReadSealed();
    Console.WriteLine($"paired: ready={ready?["t"]} {ready?["body"]?["reason"]} ops={(ready?["body"]?["ops"] as JsonArray)?.Count}");
    if (ready?["t"]?.ToString() != "ready") { Console.WriteLine("FAIL: not ready after pairing"); return 1; }
    p.Close();
}

// 1b. pair a second phone by scanning the QR (128-bit token + this connection's key fingerprint)
{
    code = null; qr = null;
    var p = await Connect();
    await p.Hello(Id("SMOKE-PHONE-QR"));
    var hello = await p.ReadPlain();
    for (var i = 0; i < 30 && qr == null; i++) await Task.Delay(100);
    p.Server(hello!);
    await p.ReadPlain();          // "pairing allowed"
    var q = System.Web.HttpUtility.ParseQueryString(new Uri(qr!).Query);
    var ok = q["f"] == p.Fingerprint && q["m"] == hello!["macID"]?.ToString();
    var t = q["t"]!.Replace('-', '+').Replace('_', '/');
    t = t.PadRight(t.Length + (4 - t.Length % 4) % 4, '=');
    await p.PairQR(Convert.FromBase64String(t));
    var ready = await p.ReadSealed();
    Console.WriteLine($"qr pairing: fingerprint {(ok ? "matches" : "MISMATCH")}, {ready?["t"]}");
    if (!ok || ready?["t"]?.ToString() != "ready") { Console.WriteLine("FAIL: QR pairing"); failures++; }
    p.Close();
}

// 1c. the relay for Android: keys and the sealed alert match the shared vector (droid-scripts/relay_vectors.py, also
//     checked by the Android app and the Worker); pair from anywhere with an invite code; pushRegister keeps alerts for
//     a phone that's away and hands them over when it's back
{
    var rk = new Triage.Cloud.RelayKeys(Convert.FromHexString("101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f"));
    const string env = "QEFCQ0RFRkdISUpL86rzXfLKq4lrXleplAHAIPKOtWZOhEERxWDFQF45fHJ8fkj68w7CDPJIp8VLzmAMX9rQ//sz3x2iw8fn6Y99AdmyacAleUXNJ7eCnkfyA0oICvRWLlC1VppEa3K0SYX/UA==";
    const string plain = "{\"id\":\"alert-1\",\"title\":\"Claude Code needs you\",\"message\":\"Waiting at a sign-in\"}";
    var invite = Convert.FromHexString("6162636465666768696a");
    var vec = Convert.ToHexString(rk.Auth).ToLowerInvariant() == "59334a0dc520797ea5d3423cd20d77753aff7fe5954c1395463582f57501d920"
        && rk.Id == "debed4677823fcc9c712c3b0966d0acd"
        && Convert.ToHexString(rk.Key).ToLowerInvariant() == "ac62b063d26f194200263f371458d3a4428034c38312456dccc061c3d0d280aa"
        && rk.Seal("alert", Encoding.UTF8.GetBytes(plain), Convert.FromHexString("404142434445464748494a4b")) == env
        && rk.Open("alert", env)?["title"]?.ToString() == "Claude Code needs you"
        && rk.Open("card", env) == null
        && rk.Sign("POST", "/api/relay/push", 1765000000, Encoding.UTF8.GetBytes("{\"x\":1}")) == "ccf8f9dfbb850df4165fc8a6eb08ccd1aec8a390dcf214c638613a3530c377bd"
        && Triage.Cloud.Relay.Code(invite) == "MFRG-GZDF-MZTW-Q2LK"
        && Triage.Cloud.Relay.InviteID(invite) == "f707ef0fcc9cea885a500c6c96ff4714"
        && Convert.ToHexString(Triage.Cloud.Relay.InviteKey(invite)).ToLowerInvariant() == "051d2c8a01fb1aa78e15de3343018c8fb89f5c3954b81aa3f01cb66011b67a58";
    Console.WriteLine($"relay vector: {(vec ? "ok" : "MISMATCH")}");
    if (!vec) { Console.WriteLine("FAIL: relay crypto vector"); failures++; }

    // a wrong code is refused, the right one pairs (no Allow click: making the code was the person's yes)
    var token = Crypto.Random(10);
    Triage.Cloud.Relay.Shared.OpenInvite(token);
    var droidID = Id("SMOKE-ANDROID");
    var bad = await Connect();
    await bad.Hello(droidID, Triage.Cloud.Relay.InviteID(token));
    bad.Server((await bad.ReadPlain())!);
    await bad.PairInvite(Crypto.Random(10));
    var no = await bad.ReadPlain();
    if (no?["t"]?.ToString() != "error") { Console.WriteLine($"FAIL: a wrong invite code was accepted ({no?.ToJsonString()})"); failures++; }
    bad.Close();
    await Task.Delay(300);
    var p = await Connect();
    await p.Hello(droidID, Triage.Cloud.Relay.InviteID(token));
    p.Server((await p.ReadPlain())!);
    var droidSecret = await p.PairInvite(token);
    var ready = await p.ReadSealed();
    Console.WriteLine($"invite pairing: {ready?["t"]}");
    if (ready?["t"]?.ToString() != "ready") { Console.WriteLine("FAIL: pairing from anywhere with an invite code"); failures++; }
    if (Triage.Cloud.Relay.Shared.InviteToken(Triage.Cloud.Relay.InviteID(token)) != null) { Console.WriteLine("FAIL: an invite code worked twice"); failures++; }
    await p.Call(900, "pushRegister", new JsonObject { ["token"] = "smoke-fcm-token-0123456789", ["platform"] = "android" });
    var reg = await p.ReadReply(900);
    if (reg?["ok"]?.GetValue<bool>() != true) { Console.WriteLine($"FAIL: pushRegister ({reg?.ToJsonString()})"); failures++; }
    p.Close();
    await Task.Delay(300);
    // away: an alert nobody takes over the link is kept for it (its push has nowhere to go in this test)
    var (pushed, kept) = await Triage.Cloud.Relay.Shared.Deliver(new D { ["id"] = "alert-kept", ["title"] = "Codex needs you", ["message"] = "Kept for you" });
    Console.WriteLine($"relay deliver: pushed {pushed}, kept for {kept}");
    if (kept != 1) { Console.WriteLine("FAIL: alert not kept for the away phone"); failures++; }
    // back: it reconnects and registers again; the kept alert comes over the link
    var p2 = await Connect();
    await p2.Hello(droidID);
    p2.Server((await p2.ReadPlain())!);
    await p2.Auth(droidSecret);
    await p2.ReadSealed();
    await p2.Call(901, "pushRegister", new JsonObject { ["platform"] = "android" });
    JsonObject? handed = null;
    for (var i = 0; i < 6 && handed == null; i++) { var m = await p2.ReadSealed(); if (m?["t"]?.ToString() == "alert") handed = m; }
    Console.WriteLine($"kept alert handed over: {handed?["body"]?["message"]}");
    if (handed?["body"]?["id"]?.ToString() != "alert-kept") { Console.WriteLine("FAIL: kept alert not handed over on reconnect"); failures++; }
    p2.Close();
}

// 1c. other secrets on this PC (the license key) are never a phone's pairing secret
{
    var p = await Connect();
    await p.Hello("license.key");
    var no = await p.ReadPlain();
    Console.WriteLine($"hello as \"license.key\": {no?["t"]} {no?["error"]}");
    if (no?["t"]?.ToString() != "error") { Console.WriteLine("FAIL: a non-UUID phone id was answered"); failures++; }
    p.Close();
}

// 1d. a phone paired by an older build still gets in (its secret moved under "pair:")
{
    var p = await Connect();
    await p.Hello(legacyID);
    var hello = await p.ReadPlain();
    p.Server(hello!);
    await p.Auth(legacySecret);
    var ready = await p.ReadSealed();
    var moved = Secrets.Get(legacyID) == null;
    Console.WriteLine($"legacy pairing: {ready?["t"]} · old entry removed {moved}");
    if (ready?["t"]?.ToString() != "ready" || !moved) { Console.WriteLine("FAIL: legacy pairing secret migration"); failures++; }
    p.Close();
}

// 1e. proofs sent before anyone clicks Allow don't count toward the lockout
{
    autoAllow = false;
    var p = await Connect();
    await p.Hello(Id("SMOKE-EARLY"));
    var hello = await p.ReadPlain();
    p.Server(hello!);
    string? said = null;
    for (var i = 0; i < 8; i++)
    {
        await p.Pair("000000", expectSealed: false);
        said = (await p.ReadPlain())?["error"]?.ToString();
        if (said != "Click Allow on the PC first") break;
    }
    var fails = Store.Dbl("remote.pairFails", 0);
    Console.WriteLine($"before Allow: \"{said}\" · counted {fails}");
    if (said != "Click Allow on the PC first" || fails != 0 || RemoteServer.Shared.PairingBlocked) { Console.WriteLine("FAIL: pre-Allow proofs counted"); failures++; }
    p.Close();
    await Task.Delay(500);
    RemoteServer.Shared.CancelPairing();
    autoAllow = true;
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
    // a free PC (trial over) refuses Pro requests itself, whatever the phone thinks, and still answers vitals
    License.Shared.TestTrialStart(DateTime.UtcNow.AddDays(-30));
    foreach (var (n, op, freeArgs, wantOk) in new (int, string, JsonObject, bool)[]
    {
        (910, "screenStart", new(), false), (911, "mkdir", new() { ["dir"] = Platform.Home, ["name"] = "triage-smoke-free" }, false),
        (912, "toolPorts", new(), false), (913, "vitals", new(), true), (914, "list", new() { ["path"] = "~" }, true),
    })
    {
        await p.Call(n, op, freeArgs);
        var rr = await p.ReadReply(n);
        var ok = rr?["ok"]?.GetValue<bool>() == true;
        Console.WriteLine($"free PC, {op}: {(ok ? "ok" : rr?["error"])}");
        if (ok != wantOk || (!ok && rr?["error"]?.ToString().StartsWith("Part of Triage Pro") != true)) { Console.WriteLine($"FAIL: free PC and {op}"); failures++; }
    }
    if (License.Remote(null, "Phone", (_, _) => { }, share: true).ContainsKey("key")) { Console.WriteLine("FAIL: a PC without a key handed one over"); failures++; }
    if (License.RemoteUnlocked || License.Shared.State != License.Kind.Expired) { Console.WriteLine("FAIL: trial over but still Pro"); failures++; }
    License.Shared.TestTrialStart(DateTime.UtcNow);
    // "Ready for away?" rides along in the hello: four yes/no answers the phone can show
    var away = ready?["body"]?["away"] as JsonObject;
    Console.WriteLine($"away: {away?.ToJsonString()}");
    if (away == null || new[] { "ready", "reachable", "screen", "control" }.Any(k => away[k] is not JsonValue v || !v.TryGetValue<bool>(out _)))
    { Console.WriteLine("FAIL: hello has no away verdict"); failures++; }

    var ops = new (string op, JsonObject args)[]
    {
        ("info", new()), ("vitals", new()), ("apps", new()), ("list", new() { ["path"] = "~" }), ("favorites", new()),
        ("search", new() { ["q"] = "pdfs", ["limit"] = 5 }), ("glance", new()), ("space", new()), ("clips", new()),
        ("toolHistory", new() { ["hours"] = 1 }), ("toolPorts", new()), ("toolRules", new()), ("toolTidy", new()),
        ("renamePreview", new() { ["paths"] = new JsonArray(Path.Combine(home, "settings.json")), ["pattern"] = "{name}-{n}" }),
        ("toolDiskMap", new() { ["path"] = home }), ("keepAwake", new() { ["on"] = false }), ("displays", new()),
        ("mkdir", new() { ["dir"] = Platform.Home, ["name"] = "triage-smoke-folder" }),
        ("renameDevice", new() { ["name"] = "Smoke iPhone" }),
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
    // Undo from the phone: rename two files, put them back; and one copy of every duplicate stays
    {
        async Task<JsonObject?> Ask(string op, JsonObject a) { id++; await p.Call(id, op, a); return await p.ReadReply(id); }
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} undo: {what}"); if (!ok) failures++; }
        var dir = Path.Combine(Platform.Home, "triage-smoke-folder"); Directory.CreateDirectory(dir);
        var one = Path.Combine(dir, "one.txt"); var two = Path.Combine(dir, "two.txt");
        File.WriteAllText(one, "1"); File.WriteAllText(two, "2");
        var ren = await Ask("batchRename", new() { ["paths"] = new JsonArray(one, two), ["pattern"] = "trip {n}" });
        var uid = ren?["data"]?["undo"]?.ToString();
        Check(uid != null && !File.Exists(one) && File.Exists(Path.Combine(dir, "trip 01.txt")), "a rename can be undone from the phone");
        var list = (await Ask("undoList", new()))?["data"]?["changes"] as JsonArray;
        Check(list?.Count == 1 && list[0]?["id"]?.ToString() == uid && list[0]?["title"]?.ToString() == "Renamed 2 files", "it's on the list");
        var un = await Ask("undoRun", new() { ["id"] = uid });
        Check(un?["data"]?["back"]?.GetValue<int>() == 2 && File.ReadAllText(one) == "1" && File.ReadAllText(two) == "2", "both names are back");
        Check((await Ask("undoRun", new() { ["id"] = uid }))?["ok"]?.GetValue<bool>() == false, "only once");
        var tr = await Ask("trash", new() { ["paths"] = new JsonArray(one, two), ["groups"] = new JsonArray(new JsonArray(one, two)) });
        Check((tr?["data"]?["trashed"] as JsonArray)?.Count == 1 && File.Exists(one) != File.Exists(two), "Duplicate Finder: the last copy stays, whatever was ticked");
        // only copies that are really there count
        var uCopy = Path.Combine(dir, "copy1.txt"); File.WriteAllText(uCopy, "same");
        var uLone = await Ask("trash", new() { ["paths"] = new JsonArray(Path.Combine(dir, "gone.txt"), uCopy), ["groups"] = new JsonArray(new JsonArray(Path.Combine(dir, "gone.txt"), uCopy)) });
        Check(File.Exists(uCopy), "Duplicate Finder: a copy that's already gone isn't the one that stays");
        // a name that's taken: stuck, and a second try works once it's free
        var uFrom = Path.Combine(dir, "stuck-from.txt"); var uTo = Path.Combine(dir, "stuck-to.txt"); File.WriteAllText(uTo, "s"); File.WriteAllText(uFrom, "new");
        var uStuck = Triage.Remote.RemoteUndo.Able(new(), "Moved", new() { (uFrom, uTo) })["undo"]!.ToString()!;
        Check((await Ask("undoRun", new() { ["id"] = uStuck }))?["data"]?["stuck"]?.GetValue<int>() == 1 && File.ReadAllText(uFrom) == "new", "never on top of something newer");
        File.Delete(uFrom);
        Check((await Ask("undoRun", new() { ["id"] = uStuck }))?["data"]?["back"]?.GetValue<int>() == 1 && File.ReadAllText(uFrom) == "s", "a stuck undo can be tried again");
        Check(Triage.Remote.RemoteUndo.IsResting(uFrom), "Autopilot leaves what was put back alone");
        var rule = RuleStore.Shared.Rules.First(r => !r.Enabled);
        Check((await Ask("ruleRun", new() { ["id"] = rule.Id }))?["ok"]?.GetValue<bool>() == false, "a rule that's off doesn't run");
    }
    // this PC asking the phone for its files: the phone answers, and only that phone
    {
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} phone files: {what}"); if (!ok) failures++; }
        var pf = PhoneFiles.Shared; var big = Crypto.Random((4 << 20) + 777); var got = new MemoryStream(); string? toldName = null; var sharing = "look"; var asks = 0;
        Check(pf.Phones.Count == 0, "a phone that hasn't offered isn't there");
        async Task Offer(string how) { sharing = how; id++; await p.Call(id, "phoneFiles", new() { ["sharing"] = how, ["home"] = "/storage/emulated/0" }); await p.ReadReply(id); }
        JsonObject Answer(string op, JsonObject a)
        {
            asks++;
            if (sharing == "off" || (sharing == "look" && op is "upload" or "trash")) throw new RemoteError("This phone only lets computers look.");
            switch (op)
            {
                case "list": return new() { ["entries"] = new JsonArray(new JsonObject { ["name"] = "a.jpg", ["path"] = "/storage/emulated/0/a.jpg", ["size"] = big.Length }) };
                case "fetch": { var at = (int)a["offset"]!.GetValue<long>(); var n = (int)Math.Min(a["max"]!.GetValue<long>(), big.Length - at); return new() { ["data"] = Convert.ToBase64String(big, at, n), ["size"] = big.Length, ["done"] = at + n >= big.Length }; }
                case "upload": { toldName ??= a["name"]?.ToString(); got.Write(Convert.FromBase64String(a["data"]!.ToString())); return a["last"]!.GetValue<bool>() ? new() { ["target"] = "/storage/emulated/0/Download/x" } : new() { ["upload"] = "u1" }; }
                default: throw new RemoteError("This phone can't do that yet.");
            }
        }
        // the phone's side: answers whatever it's asked until the PC has what it wanted
        async Task<T?> While<T>(Task<T> work)
        {
            while (await Task.WhenAny(work, Task.Delay(400)) != work)
            {
                var o = await p.ReadSealed();
                if (o?["t"]?.ToString() != "phoneAsk") continue;
                var q = (JsonObject)o["body"]!; var say = new JsonObject { ["id"] = q["id"]!.ToString() };
                try { say["data"] = Answer(q["op"]!.ToString(), (JsonObject)q["args"]!); say["ok"] = true; } catch (RemoteError e) { say["ok"] = false; say["error"] = e.Message; }
                id++; await p.Call(id, "phoneAnswer", say); await p.ReadReply(id);
            }
            try { return await work; } catch (RemoteError e) { Console.WriteLine("       (" + e.Message + ")"); return default; }
        }
        await Offer("look");
        var me = pf.Phones.SingleOrDefault();
        Check(me is { Sharing: "look", CanChange: false, Home: "/storage/emulated/0" }, "offered: it's in Files");
        var l = await While(pf.Ask(me!.Id, "list", new Dictionary<string, object?> { ["path"] = "~" }));
        Check((l?["entries"] as JsonArray)?.Count == 1, "lists a folder on the phone");
        var into = Path.Combine(home, "from phone");
        var one = await While(pf.Pull(me.Id, "/storage/emulated/0/a.jpg", "..\\..\\a?.jpg", into)); var two = await While(pf.Pull(me.Id, "/storage/emulated/0/a.jpg", "../../a?.jpg", into));
        Check(one != null && File.ReadAllBytes(one).SequenceEqual(big) && Path.GetDirectoryName(one) == into && Path.GetFileName(one) == "a_.jpg", "copies a big file here, whole, and only into the folder picked");
        Check(two != null && Path.GetFileName(two) == "a_ (2).jpg" && Directory.GetFiles(into).Length == 2, "a second one doesn't write over the first, and nothing half-done is left");
        Check(await While(pf.Send(me.Id, one!, "~")) == null && got.Length == 0, "look only: the phone says no to a change");
        await Offer("full");
        Check(await While(pf.Send(me.Id, one!, "~/Download")) != null && got.ToArray().SequenceEqual(big) && toldName == "a_.jpg", "copies a big file to the phone, whole");
        id++; await p.Call(id, "phoneAnswer", new() { ["id"] = "made-up", ["ok"] = true, ["data"] = new JsonObject() }); Check((await p.ReadReply(id))?["ok"]?.GetValue<bool>() == true, "an answer nobody asked for changes nothing");
        await Offer("off"); var n0 = asks; Check(pf.Phones.Single().Sharing == "off" && await While(pf.Ask(me.Id, "list")) == null && asks == n0 + 1, "switched off on the phone: off here too");
        foreach (var (a, b) in new[] { ("CON.txt", "_CON.txt"), ("a/b/c.txt", "c.txt"), ("..", "file"), ("x. ", "x"), ("tab\there", "tab_here"), ("ok name (1).jpg", "ok name (1).jpg") }) Check(PhoneFiles.Safe(a) == b, $"the name “{a}” lands as “{PhoneFiles.Safe(a)}”");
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
        // Approve from the phone: an agent's own hook JSON in, the phone's answer out, sealed the whole way
        async Task<(string said, JsonObject? body)> Asked(string hook, Func<JsonObject, JsonObject?> reply, string from = "Claude Code")
        {
            var o = new StringWriter();
            var run = Task.Run(() => Asks.Cli(new[] { "--from", from }, () => hook, o, ""));
            var until = DateTime.UtcNow.AddSeconds(15); JsonObject? body = null;
            while (DateTime.UtcNow < until && !run.IsCompleted)
            {
                var m = await p.ReadSealed();
                if (m?["t"]?.ToString() != "alert" || m["body"]?["id"]?.ToString().StartsWith("ask-") != true) continue;
                body = (JsonObject)m["body"]!;
                id++; await p.Call(id, "alertSeen", new() { ["id"] = body["id"]!.ToString() }); await p.ReadReply(id);
                if (reply(body) is not { } a) break;
                a["id"] = body["id"]!.ToString();
                id++; await p.Call(id, "aiAnswer", a);
                var r = await p.ReadReply(id);
                if (r?["ok"]?.GetValue<bool>() != true) { Console.WriteLine("FAIL: aiAnswer: " + r?["error"]); failures++; }
                id++; await p.Call(id, "aiAnswer", a.DeepClone().AsObject());
                if ((await p.ReadReply(id))?["ok"]?.GetValue<bool>() == true) { Console.WriteLine("FAIL: the same question answered twice"); failures++; }
                break;
            }
            await Task.WhenAny(run, Task.Delay(8000));
            return (run.IsCompleted ? o.ToString().Trim() : "(still waiting)", body);
        }
        void Check(bool good, string what) { Console.WriteLine($"{(good ? "ok  " : "FAIL")} ask: {what}"); if (!good) failures++; }
        AiPrefs.Answer = true; Check(AiPrefs.AwaySeconds == 30 && AiPrefs.AwayText(30) == "30 seconds" && AiPrefs.AwayText(60) == "1 minute" && AiPrefs.AwayClean(1) == 5 && AiPrefs.AwayClean(99999) == 7200 && AiPrefs.AwayClean(-1) == 0, $"away starts at 30 seconds ({AiPrefs.AwaySeconds})");
        Triage.Store.Set("ai.awayMinutes", 5.0); Check(AiPrefs.AwaySeconds == 300, "a time picked before, in minutes, still counts"); AiPrefs.AwaySeconds = 45; Check(AiPrefs.AwaySeconds == 45, "any number of seconds");
        AiPrefs.AwaySeconds = 0; Asks.Shared.Idle = () => 600;
        string Hook(string cmd) => new JsonObject { ["hook_event_name"] = "PermissionRequest", ["tool_name"] = "Bash", ["cwd"] = @"C:\work\shop", ["tool_input"] = new JsonObject { ["command"] = cmd } }.ToJsonString();
        var (yes, yb) = await Asked(Hook("npm test"), _ => new() { ["answer"] = "allow" });
        Check(yes.Contains("\"behavior\":\"allow\""), $"approved from the phone → {yes}");
        Check(yb?["message"]?.ToString() == "npm test" && yb["id"]!.ToString().StartsWith("ask-p-") && yb["ask"]?["folder"]?.ToString() == "shop", "the phone saw the whole command and the folder");
        var (no, _) = await Asked(Hook("del *.*"), _ => new() { ["answer"] = "deny", ["message"] = "not that" });
        Check(no.Contains("\"deny\"") && no.Contains("not that") && !no.Contains("allow"), $"denied → {no}");
        var (lng, lb) = await Asked(Hook("echo safe\nformat c:"), _ => new() { ["answer"] = "maybe" });
        Check(lng == "" && lb!["id"]!.ToString().StartsWith("ask-l-"), "two lines have to be opened to be approved, and a garbled answer approves nothing");
        var idle = 600.0; Asks.Shared.Idle = () => idle;
        var (back, _) = await Asked(Hook("npm test"), _ => { idle = 0; return null; }, "Codex");
        Check(back == "", "Codex: back at the keyboard, it asks there");
        RemoteServer.Shared.SetViewOnly(RemoteServer.Shared.DevicesSnapshot()[0], false);
        Check(AiPrefs.Answer && !RemoteApi.AllOps.Contains("aiAnswer") && RemoteApi.WriteOps.Contains("aiAnswer") && !License.FreeOps.Contains("aiAnswer"), "answering needs Full control and Pro");
        // the same message again within a minute is refused (an agent stuck in a loop)
        var again = AiAlerts.Ask(new JsonObject { ["message"] = hookText });
        if (again?["ok"]?.GetValue<bool>() != false) { Console.WriteLine("FAIL: repeat alert not refused"); failures++; }
    }
    // alerts you pick yourself: chosen from the phone, noticed here, back to the phone
    if (OperatingSystem.IsWindows())
    {
        void Check(bool good, string what) { Console.WriteLine($"{(good ? "ok  " : "FAIL")} alerts: {what}"); if (!good) failures++; }
        async Task<JsonObject?> Op(string op, JsonObject a) { id++; await p.Call(id, op, a); return await p.ReadReply(id); }
        async Task<string?> Pick(string act) { var r = await Op("reportAct", new() { ["id"] = "alerts", ["act"] = act }); return r?["ok"]?.GetValue<bool>() == true ? r["data"]?["said"]?.ToString() : null; }
        async Task<JsonObject?> Alert(int ms)
        {
            var until = DateTime.UtcNow.AddMilliseconds(ms);
            while (DateTime.UtcNow < until)
            {
                if (await p.ReadSealed() is not { } o || o["t"]?.ToString() != "alert" || o["body"] is not JsonObject b) continue;      // the vitals keep coming, so this never sits still
                await Op("alertSeen", new() { ["id"] = b["id"]?.ToString() });
                return b;
            }
            return null;
        }
        var w = Triage.Watch.Shared; w.Pretend = true; w.Forget();
        var popped = new List<string>(); w.Local = (a, _) => { lock (popped) popped.Add(a); };
        var page = (await Op("toolReport", new() { ["id"] = "alerts" }))?["data"];
        var rows = page?["sections"]?[0]?["rows"] as JsonArray;
        Check(rows?.Count == 7 && rows.All(r => r!["on"]?.GetValue<bool>() == false && r["flip"]!.ToString().EndsWith(":1") && r["picks"] == null), "the phone sees seven things to watch, all off");
        Check(await Pick("on:cpu:1") == "Watching: The processor is busy" && await Pick("limit:cpu:50") != null && await Pick("for:cpu:1") == "The processor is busy: over 50% for 1 minute", "turned on and set from the phone");
        Check(await Pick("limit:cpu:51") == null && await Pick("on:cpu:2") == null && await Pick("limit:nope:50") == null && await Pick("for:disk:5") == null && await Pick("") == null, "anything the page doesn't offer is refused");
        rows = (await Op("toolReport", new() { ["id"] = "alerts" }))?["data"]?["sections"]?[0]?["rows"] as JsonArray;
        Check(rows?[0]?["on"]?.GetValue<bool>() == true && (rows[0]!["picks"] as JsonArray)?.Count == 2 && rows[0]!["picks"]![0]!["value"]?.ToString() == "50%", "and the page shows it");
        var apps = new List<AppUsage> { new() { Id = "v", Name = "Video Exporter", Cpu = 88, Memory = 2_000_000_000 } };
        var t0 = Triage.Time.Now;
        for (var s = 0; s <= 65; s += 5) w.Step(t0 - 65 + s, new() { ["cpu"] = 97 }, apps, null);
        var got = await Alert(8000);
        Check(got?["title"]?.ToString() == "Processor over 50% for 1 minute" && got["message"]?.ToString() == "Video Exporter is using the most, 88%." && got["id"]!.ToString().StartsWith("watch-cpu-") && popped.Contains("Processor over 50% for 1 minute"), $"the phone and this PC both heard: {got?["title"]} · {got?["message"]}");
        for (var i = 0; i < 40 && w.Waiting > 0; i++) await Task.Delay(250);
        Check(w.Waiting == 0, "nothing left waiting");
        // no way out: it waits, and goes when there is one
        var real = w.Deliver; var tries = 0; w.Deliver = _ => { tries++; return Task.FromResult(false); };
        Check(await Pick("on:disk:1") != null, "disk on");
        w.Step(t0, new() { ["disk"] = 4.2 }, apps, null); await Task.Delay(300); await w.Post();
        Check(tries >= 2 && w.Waiting == 1 && File.ReadAllText(Triage.Store.PathOf("alerts-waiting.json")).Contains("Only 4.2 GB"), "with no way out it's kept, on disk too, and tried again");
        w.Deliver = real; await Task.WhenAll(w.Post(), Task.Run(async () => got = await Alert(8000)));
        Check(got?["title"]?.ToString() == "Only 4.2 GB of space left" && w.Waiting == 0, "then it gets through, once");
        // the internet: down is told, back says how long
        await Pick("on:net:1"); await Pick("for:net:1"); popped.Clear(); w.Deliver = _ => Task.FromResult(false);
        for (var s = 480; s <= 600; s += 30) w.Step(t0 - 700 + s, new() { ["net"] = 1 }, apps, null);
        await Task.Delay(300); w.Step(t0 - 100, new() { ["net"] = 0 }, apps, null); await Task.Delay(300);
        Check(popped.SequenceEqual(new[] { "The internet has been down for 1 minute", "The internet is back" }) && w.Waiting == 1, "the internet: down, then back, and only “it's back” is left to send");
        w.Forget(); w.Deliver = real;
        // quiet hours hold it for the phone
        var (qo, qs, qe) = (AiPrefs.QuietOn, AiPrefs.QuietStart, AiPrefs.QuietEnd); var nowMin = (int)DateTime.Now.TimeOfDay.TotalMinutes;
        AiPrefs.QuietStart = (nowMin + 1435) % 1440; AiPrefs.QuietEnd = (nowMin + 60) % 1440; AiPrefs.QuietOn = true;
        await Pick("on:disk:1"); w.Step(Triage.Time.Now, new() { ["disk"] = 1.1 }, apps, null); await Task.Delay(500);
        Check(w.Waiting == 1, "quiet hours hold it"); (AiPrefs.QuietOn, AiPrefs.QuietStart, AiPrefs.QuietEnd) = (qo, qs, qe);
        got = null; await Task.WhenAll(w.Post(), Task.Run(async () => got = await Alert(8000)));
        Check(got?["title"]?.ToString() == "Only 1.1 GB of space left", "and let it go when they end");
        // a phone that may only look can see the page, not change it
        RemoteServer.Shared.SetViewOnly(RemoteServer.Shared.DevicesSnapshot()[0], true);
        Check(RemoteApi.ToolWriteOps.Contains("reportAct"), "changing one needs Full control");
        RemoteServer.Shared.SetViewOnly(RemoteServer.Shared.DevicesSnapshot()[0], false);
        // and for real: every core busy for a minute, noticed from Windows' own numbers
        w.Forget(); await Pick("limit:cpu:50"); await Pick("for:cpu:1"); await Pick("on:cpu:1"); w.Pretend = false;
        using (var stop = new CancellationTokenSource())
        {
            for (var i = 0; i < Environment.ProcessorCount; i++) new Thread(() => { while (!stop.IsCancellationRequested) { } }) { IsBackground = true, Priority = ThreadPriority.BelowNormal }.Start();
            var began = DateTime.UtcNow; got = await Alert(150_000); stop.Cancel();
            Check(got?["title"]?.ToString() == "Processor over 50% for 1 minute" && got["message"]!.ToString().Contains("Smoke"), $"a really busy PC, after {(DateTime.UtcNow - began).TotalSeconds:0} s: {got?["title"]} · {got?["message"]}");
        }
        w.Forget();
    }
    // the PC's sound, with remote desktop. Build machines have no speakers, so there the phone is told why; the sound test
    // (sound.yml) gives one a pretend sound card and listens to a real note all the way through.
    if (OperatingSystem.IsWindows())
    {
        void Check(bool good, string what) { Console.WriteLine($"{(good ? "ok  " : "FAIL")} sound: {what}"); if (!good) failures++; }
        async Task<JsonObject?> Op(string op, JsonObject a) { id++; await p.Call(id, op, a); return await p.ReadReply(id); }
        var early = await Op("screenSound", new() { ["on"] = true });
        Check(early?["ok"]?.GetValue<bool>() != true, "not without the screen: " + early?["error"]);
        var scr = await Op("screenStart", new() { ["fps"] = 10, ["maxWidth"] = 640 });
        Check(scr?["data"]?["sound"]?.GetValue<bool>() == true, "the phone's told this PC can: " + scr?["error"]);
        var live = Environment.GetEnvironmentVariable("TRIAGE_SOUND_TEST") == "1";
        var on = (await Op("screenSound", new() { ["on"] = true }))?["data"];
        if (!live) Check(on?["on"]?.GetValue<bool>() == true || on?["why"]?.ToString().Contains("nothing to play sound through") == true, "with no speakers it says so: " + on?["why"]);
        else
        {
            Check(on?["on"]?.GetValue<bool>() == true, "it's on: " + on?["why"]);
            async Task<short[]> Hear(int ms) { p.Sounds.Clear(); var until = DateTime.UtcNow.AddMilliseconds(ms); while (DateTime.UtcNow < until) await Op("info", new()); return p.Sounds.SelectMany(b => SoundCodec.Open(b)!.Value.pcm).ToArray(); }
            var idle = await Hear(1500); Check(idle.Length == 0, $"nothing playing, nothing sent ({idle.Length})");
            Triage.SoundTests.Play(440);
            await Hear(700); var note = await Hear(3000);
            var (hz, level) = Triage.SoundTests.Pitch(note);
            Check(Math.Abs(hz - 440) < 3 && level > 1000 && note.Length / 2 is > 120_000 and < 165_000, $"a real 440 Hz note, heard on the phone at {hz:0.0} Hz, loudness {level:0}, {note.Length / 2 / 48.0:0} ms of it in 3 s");
            var q = (await Op("screenSound", new() { ["on"] = true, ["quiet"] = true }))?["data"];
            Triage.Mixer.Shared.Refresh(); await Hear(500); var muted = await Hear(1500); (hz, level) = Triage.SoundTests.Pitch(muted);
            Check(q?["quiet"]?.GetValue<bool>() == true && Triage.Mixer.Shared.Muted && Math.Abs(hz - 440) < 3 && level > 1000, $"with the PC's own speakers off it's still heard: {hz:0.0} Hz, loudness {level:0}");
            await Op("screenSound", new() { ["on"] = false }); Triage.Mixer.Shared.Refresh(); await Hear(300);
            Check(!Triage.Mixer.Shared.Muted && (await Hear(1000)).Length == 0, "turned off: the speakers are back and nothing more comes");
            await Op("screenSound", new() { ["on"] = true, ["quiet"] = true }); await Op("screenStop", new()); Triage.Mixer.Shared.Refresh(); await Hear(300);
            Check(!Triage.Mixer.Shared.Muted && (await Hear(1000)).Length == 0 && SoundShare.Shared.Owner == null, "closing the screen ends the sound, and the speakers are back");
            Triage.SoundTests.Hush();
        }
        await Op("screenStop", new());
        Check(SoundShare.Shared.Owner == null, "nothing left running");
    }
    var made = Path.Combine(Platform.Home, "triage-smoke-folder");
    // file rename really renames the file (it used to rename the phone), and the phone's own name is separate
    var before = Path.Combine(made, "smoke.txt");
    File.WriteAllText(before, "hello");
    id++;
    await p.Call(id, "rename", new() { ["path"] = before, ["name"] = "renamed.txt" });
    var rn = await p.ReadReply(id);
    var renamedOk = rn?["ok"]?.GetValue<bool>() == true && File.Exists(Path.Combine(made, "renamed.txt")) && !File.Exists(before);
    Console.WriteLine($"{(renamedOk ? "ok  " : "FAIL")} file rename on disk: {rn?["error"]}");
    if (!renamedOk) failures++;
    id++;
    await p.Call(id, "rename", new() { ["name"] = "Old-style name" });          // older phones: rename without a path
    var dn = await p.ReadReply(id);
    if (dn?["data"]?["name"]?.ToString() != "Old-style name") { Console.WriteLine("FAIL: rename without a path should rename the phone"); failures++; }
    // uploads: the first chunk answers an id; later chunks name it, never a path
    id++;
    await p.Call(id, "upload", new() { ["dir"] = made, ["name"] = "up.bin", ["data"] = Convert.ToBase64String("abc"u8.ToArray()), ["last"] = false });
    var up1 = await p.ReadReply(id);
    var uploadID = up1?["data"]?["upload"]?.ToString();
    id++;
    await p.Call(id, "upload", new() { ["upload"] = uploadID, ["data"] = Convert.ToBase64String("def"u8.ToArray()), ["last"] = true });
    var up2 = await p.ReadReply(id);
    var upFile = Path.Combine(made, "up.bin");
    var upOk = uploadID != null && up2?["ok"]?.GetValue<bool>() == true && File.Exists(upFile) && File.ReadAllText(upFile) == "abcdef";
    Console.WriteLine($"{(upOk ? "ok  " : "FAIL")} upload by id: {up2?["error"]}");
    if (!upOk) failures++;
    var evil = Path.Combine(Platform.Home, "triage-smoke-evil.txt");
    foreach (var bad in new JsonObject[] { new() { ["target"] = evil }, new() { ["upload"] = "not-a-real-id" }, new() { ["upload"] = uploadID } })
    {
        bad["data"] = Convert.ToBase64String("x"u8.ToArray());
        id++;
        await p.Call(id, "upload", bad);
        var r = await p.ReadReply(id);
        if (r?["ok"]?.GetValue<bool>() != false || File.Exists(evil)) { Console.WriteLine($"FAIL: upload accepted {bad.ToJsonString()}"); failures++; }
    }
    if (File.Exists(evil)) File.Delete(evil);
    // View only: no AppData, no hidden files, no keeping the PC awake, no clipboard history, no file rename
    RemoteServer.Shared.Mode = RemoteMode.View;
    var viewChecks = new (string op, JsonObject args, bool allowed)[]
    {
        ("list", new() { ["path"] = "~" }, true),
        ("list", new() { ["path"] = Path.Combine(Platform.Home, "AppData") }, false),
        ("fetch", new() { ["path"] = Path.Combine(Platform.Home, "AppData", "Roaming", "x") }, false),
        ("keepAwake", new() { ["on"] = true }, false),
        ("clips", new(), false),
        ("rename", new() { ["path"] = Path.Combine(made, "renamed.txt"), ["name"] = "nope.txt" }, false),
        ("renameDevice", new() { ["name"] = "Smoke iPhone" }, true),
    };
    foreach (var (op, opArgs, allowed) in viewChecks)
    {
        id++;
        await p.Call(id, op, opArgs);
        var r = await p.ReadReply(id);
        var ok = r?["ok"]?.GetValue<bool>() == true;
        Console.WriteLine($"{(ok == allowed ? "ok  " : "FAIL")} view only {op}: {(ok ? "allowed" : r?["error"])}");
        if (ok != allowed) failures++;
    }
    RemoteServer.Shared.Mode = RemoteMode.Full;
    // one phone limited to View only while the PC allows Full control
    {
        var me = RemoteServer.Shared.DevicesSnapshot().First(d => RemoteServer.Shared.Secret(d.Id) != null);
        var kept = RemoteServer.Shared.Secret(me.Id)!;
        void Is(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} per phone: {what}"); if (!ok) failures++; }
        Is(RemoteServer.Shared.Access(me.Id) == RemoteMode.Full, "follows the PC until limited");
        RemoteServer.Shared.SetViewOnly(me, true);
        Is(RemoteServer.Shared.Access(me.Id) == RemoteMode.View, "limited phone gets View only");
        Is(RemoteServer.Shared.Access(Guid.NewGuid().ToString()) == RemoteMode.Full, "other phones keep Full control");
        Is(RemoteServer.Shared.StorePairing(me.Id, me.Name, kept) && RemoteServer.Shared.Access(me.Id) == RemoteMode.View, "pairing again keeps the limit");
        Is(Store.Load<List<RemoteDevice>>("remote-devices.json")!.First(d => d.Id == me.Id).ViewOnly == true, "the limit is saved");
        File.WriteAllText(Store.PathOf("remote-devices.json.damaged"), "");
        Is(RemoteServer.Shared.Access(Guid.NewGuid().ToString()) == RemoteMode.View, "a lost list doesn't hand out Full control");
        File.Delete(Store.PathOf("remote-devices.json.damaged"));
        RemoteServer.Shared.Mode = RemoteMode.Off;
        Is(RemoteServer.Shared.Access(me.Id) == RemoteMode.Off, "off is off for everyone");
        RemoteServer.Shared.Mode = RemoteMode.Full;
        RemoteServer.Shared.SetViewOnly(RemoteServer.Shared.DevicesSnapshot().First(d => d.Id == me.Id), false);
        Is(RemoteServer.Shared.Access(me.Id) == RemoteMode.Full, "limit lifted");
    }
    // a damaged file is kept, not written over, and a key that can't be saved says so
    {
        void Is(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} saving: {what}"); if (!ok) failures++; }
        File.WriteAllText(Store.PathOf("smoke-damaged.json"), "[{\"a\":");
        Is(Store.Load<List<string>>("smoke-damaged.json") == null && File.Exists(Store.PathOf("smoke-damaged.json.damaged")), "damaged file is copied aside");
        Is(Secrets.Set("smoke-key", new byte[] { 4, 5 }) && Secrets.Get("smoke-key") is { Length: 2 }, "a saved key reads back");
    }
    if (Directory.Exists(made)) Directory.Delete(made, true);
    p.Close();
}

// 2z. a typed code sent the old way (a proof that could be cracked offline) is refused: only the PAKE pairs now
{
    code = null;
    var p = await Connect();
    await p.Hello(Id("SMOKE-OLD-PROOF"));
    var hello = await p.ReadPlain();
    for (var i = 0; i < 30 && code == null; i++) await Task.Delay(100);
    if (hello?["t"]?.ToString() == "hello" && code != null)
    {
        p.Server(hello!);
        await p.ReadPlain();          // "pairing allowed"
        await p.PairOldProof(code);
        var said = (await p.ReadPlain())?["error"]?.ToString();
        Console.WriteLine($"old typed proof: {said}");
        if (said?.Contains("Update Triage") != true) failures++;
    }
    else { Console.WriteLine($"old typed proof: couldn't start ({hello?.ToJsonString()})"); failures++; }
    p.Close();
    await Task.Delay(300);
}

// 3. a stranger with a wrong code gets refused after three tries
async Task<string?> Stranger(string id, int tries)
{
    code = null;
    var p = await Connect();
    await p.Hello(Id(id));
    var hello = await p.ReadPlain();
    if (hello?["t"]?.ToString() == "error") { p.Close(); return hello["error"]?.ToString(); }
    for (var i = 0; i < 30 && code == null; i++) await Task.Delay(100);
    p.Server(hello!);
    await p.ReadPlain();          // "pairing allowed"
    string? last = null;
    for (var i = 0; i < tries; i++)
    {
        await p.Pair("000000" == code ? "111111" : "000000", expectSealed: false);
        last = (await p.ReadPlain())?["error"]?.ToString();
    }
    p.Close();
    await Task.Delay(300);
    return last;
}
{
    var last = await Stranger("SMOKE-STRANGER", 3);
    Console.WriteLine($"wrong code: {last}");
    if (last?.Contains("three times") != true) failures++;
}

// 3b. one pairing at a time: a second new phone is turned away while the first is pairing
{
    autoAllow = false;
    var a = await Connect();
    await a.Hello(Id("SMOKE-PAIRING-A"));
    await a.ReadPlain();
    var b = await Connect();
    await b.Hello(Id("SMOKE-PAIRING-B"));
    var no = await b.ReadPlain();
    Console.WriteLine($"second pairing: {no?["error"]}");
    if (no?["error"]?.ToString()?.Contains("Another device is pairing") != true) { Console.WriteLine("FAIL: two pairings at once"); failures++; }
    a.Close(); b.Close();
    await Task.Delay(500);
    RemoteServer.Shared.CancelPairing();
    autoAllow = true;
}

// 3c. wrong codes add up across connections: five pause pairing, and Settings turns it back on
{
    var last = await Stranger("SMOKE-STRANGER-2", 2);      // 3 + 2 = 5
    Console.WriteLine($"fifth wrong code: {last}");
    var paused = await Stranger("SMOKE-STRANGER-3", 1);
    Console.WriteLine($"after five: {paused}");
    if (last?.Contains("Too many wrong codes") != true || paused?.Contains("paused") != true) { Console.WriteLine("FAIL: pairing lockout"); failures++; }
    RemoteServer.Shared.ResumePairing();
    var again = await Stranger("SMOKE-STRANGER-4", 1);
    Console.WriteLine($"after turning it back on: {again}");
    if (again != "Wrong code") { Console.WriteLine("FAIL: pairing didn't come back on"); failures++; }
}

// 4. Windows-only pieces: per-app sampling, H.264 encoder, screen grab
if (OperatingSystem.IsWindows())
{
    {
        // the list has to add up to the number at the top, with something busy going on
        var s = new ProcessSampler(); s.Sample();
        var spin = System.Diagnostics.Stopwatch.StartNew(); while (spin.ElapsedMilliseconds < 1500) { }
        var list = s.Sample(); var sum = list.Sum(a => a.Cpu); var win = list.FirstOrDefault(a => a.IsSystem);
        var good = s.Whole > 5 && Math.Abs(sum - s.Whole) < 2;
        Console.WriteLine($"{(good ? "ok  " : "FAIL")} apps add up to the PC: {sum:0.0}% of {s.Whole:0.0}% (Windows {win?.Cpu:0.0}%, of it no program's {win?.Processes.FirstOrDefault(p => p.Pid == 0)?.Cpu ?? 0:0.0}%)");
        if (!good) failures++;
        // Windows' own row holds only Windows: a service somebody else made goes by its own name
        var windir = Environment.GetFolderPath(Environment.SpecialFolder.Windows) + "\\";
        var stray = win?.Processes.Where(p => p.Path.Length > 0 && !p.Path.StartsWith(windir, StringComparison.OrdinalIgnoreCase) && !p.Path.Contains("Windows", StringComparison.OrdinalIgnoreCase)).Select(p => p.Path).ToList() ?? new();
        var services = list.Where(a => a.Service).ToList();
        var own = stray.Count == 0 && services.Count > 0 && services.All(a => !a.CanQuit) && !list.Any(a => a.Id != "windows" && a.Processes.All(p => p.Name.Equals("conhost.exe", StringComparison.OrdinalIgnoreCase)));
        Console.WriteLine($"{(own ? "ok  " : "FAIL")} nothing hides under Windows: services {string.Join(", ", services.Select(a => a.Name))}{(stray.Count > 0 ? "; still there: " + string.Join(", ", stray) : "")}");
        Console.WriteLine($"     all: {string.Join(", ", list.OrderByDescending(a => a.Memory).Take(40).Select(a => a.Name + " " + a.Processes.Count))}");
        if (!own) failures++;
    }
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

// 4b. smooth scrolling: wheel fractions carry over, and the scroll context names browsers
{
    void Check(bool ok, string what) { Console.WriteLine($"scroll: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    var w = new Triage.Remote.Desktop.WheelCarry();
    int sy = 0, sx = 0;
    for (var i = 0; i < 10; i++) { var (x, y) = w.Add(0.1, 0.1); sx += x; sy += y; }
    Check(sy == 2 && sx == -2, $"tiny scrolls add up ({sx}, {sy})");            // 10 × 0.1 px × 2.4 = 2.4 → 2
    var (_, big) = w.Add(0, 50, fresh: true);
    Check(Math.Abs(big - 120) <= 1, "50 px is one notch");
    var (_, back) = w.Add(0, -0.3);
    Check(back == 0, "a fraction waits");
    var (nx, ny) = w.Add(double.NaN, double.PositiveInfinity);
    Check(nx == 0 && ny == 0, "ignores junk");
    Check(ScrollContext.Classify("msedge") == ("Edge", true) && ScrollContext.Classify("Chrome.exe") == ("Chrome", true), "knows browsers");
    Check(ScrollContext.Classify("notepad", "Notepad") == ("Notepad", false), "other apps by name");
    // the real UI Automation call, so a wrong COM layout fails here and not on Alen's PC
    var c = Triage.Remote.Desktop.Input.Cursor();
    var over = ScrollContext.UnderPointer(c.x, c.y);
    Console.WriteLine($"scroll: under pointer ({c.x}, {c.y}) scrolls = {over?.ToString() ?? "unknown"}");
}

// 4c. a backed-up link (the PC downloading) turns the screen stream down, and a clear one turns it back up
{
    void Check(bool ok, string what) { Console.WriteLine($"rate: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    var r = new Triage.Remote.Desktop.RateControl(6_000_000, 30);
    var t = 0.0;
    bool Second(int drops = 0, double slowMs = 5) { for (var i = 0; i < drops; i++) r.Dropped(); r.Sent(slowMs); t += 1.0; return r.Tick(t); }
    r.Tick(t);                                                         // starts the first window
    Check(!Second() && r.Bitrate == 6_000_000 && r.Fps == 30, "a clean link stays put");
    Check(Second(drops: 3) && r.Bitrate == 3_600_000 && r.Fps == 30, "drops cut the bitrate 40%");
    Check(Second(drops: 1) && r.Bitrate == 2_160_000 && r.Fps < 30, "still backed up: fewer frames too");
    for (var i = 0; i < 10; i++) Second(slowMs: 400);                  // slow sends count as backed up
    Check(r.Bitrate == Triage.Remote.Desktop.RateControl.FloorBitrate && r.Fps == Triage.Remote.Desktop.RateControl.FloorFps, $"floors at 1 Mbps / 15 fps ({r.Bitrate}, {r.Fps})");
    Check(!Second() && !Second() && r.Bitrate == 1_000_000, "waits out 3 clean seconds");
    Check(Second() && r.Bitrate == 1_150_000 && r.Fps > 15, "then steps up 15%");
    for (var i = 0; i < 120; i++) Second();
    Check(r.Bitrate == 6_000_000 && r.Fps == 30 && r.Level == 1, "climbs back to what the phone asked for");
    r.Dropped(); r.Tick(t + 0.5);
    Check(r.Bitrate == 6_000_000, "decides once a second, not per frame");
    var low = new Triage.Remote.Desktop.RateControl(800_000, 10);
    low.Tick(0); low.Dropped(); low.Tick(1); low.Dropped(); low.Tick(2);
    Check(low.Bitrate == 800_000 && low.Fps == 10, "a low ask is its own floor");
}

// 4d. App mode: a window fitted to the phone, captured in the phone's shape, taps landing where they should (the Mac's cases)
{
    void Check(bool ok, string what) { Console.WriteLine($"appfit: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    bool Near(Triage.Remote.Desktop.RectD x, double X, double Y, double W, double H) => Math.Abs(x.X - X) < 0.01 && Math.Abs(x.Y - Y) < 0.01 && Math.Abs(x.W - W) < 0.01 && Math.Abs(x.H - H) < 0.01;
    var tall = Triage.Remote.Desktop.AppFit.Size(390, 844, 1.75, 1440, 875);
    Check(tall.h == 875 && Math.Abs(tall.w / tall.h - 390.0 / 844) < 0.01, $"portrait phone: as tall as the screen, the phone's shape ({tall})");
    var wide = Triage.Remote.Desktop.AppFit.Size(844, 390, 1.75, 1440, 875);
    Check(wide.w == 1440 && wide.h == 665, $"sideways phone: as wide as the screen ({wide})");
    var roomy = Triage.Remote.Desktop.AppFit.Size(390, 844, 1.75, 3000, 2000);
    Check(roomy == (683, 1477), $"a big screen: phone × 1.75 ({roomy})");
    var placed = Triage.Remote.Desktop.AppFit.Place(new Triage.Remote.Desktop.RectD(100, 100, 800, 600), 404, 875, new Triage.Remote.Desktop.RectD(0, 25, 1440, 875));
    Check(Near(placed, 298, 25, 404, 875), $"centred where it was, kept under the top edge ({placed})");
    var display = new Triage.Remote.Desktop.RectD(0, 0, 1440, 900);
    var grown = Triage.Remote.Desktop.AppFit.Crop(new Triage.Remote.Desktop.RectD(100, 100, 300, 300), display, 0.5);
    Check(Near(grown, 100, 0, 300, 600), $"crop grows to the phone's shape, stays on screen ({grown})");
    var big = Triage.Remote.Desktop.AppFit.Crop(new Triage.Remote.Desktop.RectD(200, 100, 600, 600), display, 0.5);
    Check(Near(big, 200, 0, 600, 900), $"too big: bars, never cut ({big})");
    Check(Near(Triage.Remote.Desktop.AppFit.Content(big, 500, 1000), 0, 125, 500, 750), "bars split evenly");
    var mid = Triage.Remote.Desktop.AppFit.Map(0.5, 0.5, grown, 500, 1000);
    Check(Math.Abs(mid.x - 250) < 0.01 && Math.Abs(mid.y - 300) < 0.01, "the middle of the phone is the middle of the crop");
    var corner = Triage.Remote.Desktop.AppFit.Map(0, 0, grown, 500, 1000);
    Check(Math.Abs(corner.x - 100) < 0.01 && Math.Abs(corner.y) < 0.01, "the corner is the corner");
    Check(Triage.Remote.Desktop.AppFit.Map(0.5, 0.05, big, 500, 1000).y == 0, "a tap on a bar lands on the edge");
    var there = Triage.Remote.Desktop.AppFit.Map(0.3, 0.7, big, 500, 1000);
    var back = Triage.Remote.Desktop.AppFit.Unmap(there.x, there.y, big, 500, 1000) ?? (0, 0);
    Check(Math.Abs(back.x - 0.3) < 0.001 && Math.Abs(back.y - 0.7) < 0.001, "pointer maps back to the same spot");
    Check(Triage.Remote.Desktop.AppFit.Unmap(50, 50, big, 500, 1000) == null, "a pointer outside the window isn't drawn");
    var px = Triage.Remote.Desktop.AppFit.Output(390, 844, 3, 2200);
    Check(px == (1016, 2200), $"picture: the phone's pixels, long side capped, even ({px})");
    // the real window list, so a wrong P/Invoke fails here and not on Alen's PC
    var wins = Triage.Remote.Desktop.AppWindows.List();
    var wire = Triage.Remote.Desktop.AppWindows.Wire(wins);
    Console.WriteLine($"appfit: {wins.Count} open windows ({string.Join(", ", wins.Take(5).Select(w => w.App))}), {((D)wire["icons"]!).Count} icons");
}

// 4e. one-tap unlock: the receipt email's https link and the page's triage:// link carry the key; nothing else does
{
    void Check(bool ok, string what) { Console.WriteLine($"link: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    var k = LicenseVectors.Family;
    var email = "https://triage.fyi/activate#" + k;
    Check(LicenseLink.KeyFrom(email) == k, "the email's https link");
    Check(LicenseLink.KeyFrom("https://triage.fyi/activate/#" + k) == k, "with a trailing slash");
    Check(LicenseLink.KeyFrom("https://triage.alenlvovich.com/activate#" + k) == k, "an email sent before the move (old host)");
    Check(LicenseLink.KeyFrom("triage://license?key=" + k) == k, "the page's triage:// link");
    Check(LicenseLink.KeyFrom("triage://license/?key=" + k) == k, "with a slash before the query (as some browsers pass it)");
    Check(LicenseLink.KeyFrom("TRIAGE://License?Key=" + k) == k, "any case");
    Check(LicenseLink.KeyFrom("triage://license?key=" + Uri.EscapeDataString(k)) == k, "percent-encoded");
    Check(LicenseLink.KeyFrom("triage://license#" + k) == k, "the key in the fragment");
    Check(LicenseLink.KeyFrom("triage://license") == "", "a license link with no key");
    Check(LicenseLink.KeyFrom("triage://pair?t=1&f=2&m=3") == null, "pairing links aren't license links");
    Check(LicenseLink.KeyFrom("https://example.com/activate#" + k) == null, "another site's link isn't one");
    Check(LicenseLink.KeyFrom("--background") == null && LicenseLink.KeyFrom(@"C:\Users\a\file.pdf") == null && LicenseLink.KeyFrom(null) == null, "flags and files aren't");
    Check(LicenseLink.KeyFromArgs(new[] { "--background", "triage://license?key=" + k }) == k, "found among the arguments");
    var d = LicenseKey.Decode(LicenseLink.KeyFrom(email)!, LicenseVectors.TestPublicKey);
    Check(d is { Plan: "family" }, "the link's key checks out offline");
    Check(LicenseLink.ShapeProblem(k) == null, "a whole key is the right shape");
    Check(LicenseLink.ShapeProblem(k[..^20])?.Contains("cut short") == true, "a cut-off key says so");
    Check(LicenseLink.ShapeProblem("")?.Contains("no key") == true, "an empty one says so");
    Check(LicenseLink.Command(@"C:\Program Files\Triage\Triage.exe") == "\"C:\\Program Files\\Triage\\Triage.exe\" \"%1\"", "Windows runs the exe with the link as one argument");
}

// 4b. renewal reminders: 30, 7 and 1 days before updates run out, each once per key and expiry date
{
    void Check(bool ok, string what) { Console.WriteLine($"renew: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    var now = new DateTime(2027, 3, 1, 15, 0, 0, DateTimeKind.Utc);
    LicenseInfo Key(int daysLeft, string plan = "pro", string id = "00aa11bb22cc33dd") =>
        new(plan, 3, 1, now.AddDays(-300).Date, now.Date.AddDays(daysLeft), id);
    var none = new HashSet<string>();
    int? Due(int days) => RenewReminder.Due(Key(days), true, now, none);
    Check(Due(31) == null, "31 days: nothing yet");
    Check(Due(30) == 30, "30 days: the 30-day one");
    Check(Due(8) == 30, "8 days: still the 30-day one");
    Check(Due(7) == 7, "7 days: the 7-day one");
    Check(Due(2) == 7, "2 days: still the 7-day one");
    Check(Due(1) == 1, "1 day: the last one");
    Check(Due(0) == null && Due(-5) == null, "0 days: nothing (updates have run out)");
    var k7 = Key(7);
    var fired = new HashSet<string> { RenewReminder.Tag(k7, 7) };
    Check(RenewReminder.Due(k7, true, now, fired) == null, "the 7-day one fires once");
    Check(RenewReminder.Due(k7, true, now.AddDays(2), fired) == null, "and not again two days later");
    Check(RenewReminder.Due(k7, true, now.AddDays(6), fired) == 1, "the 1-day one still comes");
    Check(RenewReminder.Banner(k7, true, now, new HashSet<string>()) == 7, "Home card shows");
    Check(RenewReminder.Banner(k7, true, now, new HashSet<string> { RenewReminder.Tag(k7, 7) }) == null, "a closed card stays closed");
    var renewed = new LicenseInfo("pro", 3, 1, now.Date, now.Date.AddDays(372), k7.Id);
    Check(RenewReminder.Due(renewed, true, now, fired) == null, "renewed mid-window: nothing (a year left)");
    Check(RenewReminder.Tag(renewed, 7) != RenewReminder.Tag(k7, 7), "a renewed key counts its reminders afresh");
    Check(RenewReminder.Due(Key(7, "lifetime"), true, now, none) == null && RenewReminder.Due(Key(7, "test"), true, now, none) == null, "Lifetime and test keys: never");
    Check(RenewReminder.Due(k7, false, now, none) == null && RenewReminder.Due(null, false, now, none) == null, "ended, free or trial: never");
    Check(RenewReminder.Due(Key(7), true, now.Date.AddHours(23.9), none) == 7 && RenewReminder.DaysLeft(now.Date.AddDays(1), now.Date.AddMinutes(1)) == 1, "counts whole days");
    var key = "TRIAGE-ABCDEFGH-IJKLMNOP-QRSTUVWX";
    Check(RenewReminder.KeyPrefix(key) == "TRIAGE-ABCDEFGH" && RenewReminder.KeyPrefix("abcdefghijkl") == "TRIAGE-ABCDEFGH", "key prefix: the first 8 only");
    Check(RenewReminder.RenewLink(key) == "https://triage.fyi/renew/#" + key.ToUpperInvariant() && !RenewReminder.RenewLink(key).Contains('?'), "renew link: the whole key, after the # only");
    Check(RenewReminder.RenewLink(null) == "https://triage.fyi/renew/", "renew link without a key");
    Check(RenewReminder.Message(7, false).Contains("in 7 days") && RenewReminder.Message(7, false).Contains("keeps working either way"), "desktop words");
    Check(RenewReminder.Message(1, true).Contains("tomorrow") && RenewReminder.Message(1, true).Contains("switch this PC to Free"), "Store words");
}

// 4b. moving from the Microsoft Store copy: its data (in its package's LocalCache) lands in this copy's folder
if (OperatingSystem.IsWindows())
{
    void Check(bool ok, string what) { Console.WriteLine($"store move: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    var pkg = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages", StoreMove.Family);
    var made = !Directory.Exists(pkg);
    var src = Path.Combine(pkg, "LocalCache", "Roaming", "Triage");
    // its own empty settings folder, so the rest of the smoke test keeps its settings and paired phones
    var keepHome = Environment.GetEnvironmentVariable("TRIAGE_HOME");
    Environment.SetEnvironmentVariable("TRIAGE_HOME", Path.Combine(Path.GetTempPath(), "triage-move-" + Guid.NewGuid().ToString("N")[..6]));
    Store.Reload();
    try
    {
        Directory.CreateDirectory(Path.Combine(src, "keys"));
        File.WriteAllText(Path.Combine(src, "settings.json"), "{\"theme.id\":\"win11\",\"license.key\":\"TRIAGE-STORE-TEST\"}");
        File.WriteAllText(Path.Combine(src, "remote-devices.json"), "[]");
        File.WriteAllBytes(Path.Combine(src, "keys", "abc.key"), new byte[] { 1, 2, 3 });
        Check(StoreMove.Offer, "offers the move when the Store copy has data");
        var (n, err) = StoreMove.Copy();
        Check(err == null && n == 3, $"copies everything ({n} files{(err != null ? ", " + err : "")})");
        Check(Store.Str("theme.id") == "win11" && Store.Str("license.key") == "TRIAGE-STORE-TEST", "settings and key arrive (read fresh, not the loaded copy)");
        Check(File.Exists(Store.PathOf(Path.Combine("keys", "abc.key"))) && File.Exists(Store.PathOf("remote-devices.json")), "paired phones and identity keys arrive");
        Check(StoreMove.Done && !StoreMove.Offer, "marked done, not offered again");
    }
    finally
    {
        if (made) try { Directory.Delete(pkg, true); } catch { }
        Environment.SetEnvironmentVariable("TRIAGE_HOME", keepHome);
        Store.Reload();
    }
}

// 4c. key check-ins: the same key hash as the server and the tracker; nothing to send without a key
{
    void Check(bool ok, string what) { Console.WriteLine($"check-in: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    Check(LicenseCheckIn.Hash(" triage-abcd-efgh ") == "2fd17c4a6504d0ec0ba7018c35497d6ab621c6387c8fcb25efea642f4bd8b303", "hash matches the server's (trimmed, upper-cased SHA-256)");
    var id = LicenseCheckIn.InstallId;
    Check(id.Length >= 8 && id == LicenseCheckIn.InstallId, "one random install id, kept");
    if (License.Shared.KeyText == null) Check(!LicenseCheckIn.Run(force: true).GetAwaiter().GetResult(), "no key: nothing sent");
}

// 4f. pairing with a typed code (CPace): the vectors the Mac, iPhone and Android check too
{
    void Check(bool ok, string what) { Console.WriteLine($"cpace: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    byte[] H(string x) => Convert.FromHexString(x);
    string X(byte[]? b) => b == null ? "null" : Convert.ToHexString(b).ToLowerInvariant();
    var sid = H("4b2736d71c7fcbc6e3b59c784e3ce320e40dc3f0ef78ef57d56ba6a6f069f7c8");
    var g = Triage.Cpace.Generator("482913", sid);
    Check(X(g) == "d38d09fef888a536dbb9966f2c984fff576e63d58af676957681dd5ef8b31648", "generator");
    Check(X(Triage.Cpace.Generator("111111", sid)) == "f84f3a8b22980ee0c2ab46f84444bdb404b64576771d29682923739fb425fa05", "generator, other branch");
    var phone = new Triage.Cpace.Side(g, H("d1a3630a3b300928fb5715966bcebc55f528fad018aee883edfdc31d743af86b"));
    var pc = new Triage.Cpace.Side(g, H("63d68c761ab3c64ca65f924465f2d7f016276ab8477aa75e3e07816f2dda2b5e"));
    Check(X(phone.Share) == "2d9d9d2cc0ea34db79fc975b541abcdad57ae23ad2d69c026b5365a4c418612a", "phone share");
    Check(X(pc.Share) == "7502e048cff7320f3ad1457ae0059024716c8feabf6b4eca121357ea61af8c12", "PC share");
    var k = phone.Shared(pc.Share)!;
    Check(X(k) == "8c62408956402c82c751fa06cdb5e6ad2e6c783f78e07694b045d1a6f90f3f47" && X(pc.Shared(phone.Share)) == X(k), "shared key");
    var isk = Triage.Cpace.Isk(sid, phone.Share, pc.Share, k);
    Check(X(isk) == "caa0faa362125f0da99ec17007028a0eeef8a4a6be2cb439d25c0e161b3be556", "session key");
    Check(X(Triage.Cpace.Tag(isk, "pc")) == "216e5417feadc4219f50e69e79476d3d1afec52947ac13cefa2e6cac3c30c665", "PC tag");
    Check(X(Triage.Cpace.Tag(isk, "phone")) == "c86d7af8f4ec09c53d2d9401926e3bd60ad1b4c4772c4ed0b241237815a11a89", "phone tag");
    Check(Triage.Cpace.X25519(phone.Share, new byte[32]) == null, "low-order point refused");
}

// 4d2. the tools that are a report: GPU, camera and mic, crashes, and browsers
{
    void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} reports: {what}"); if (!ok) failures++; }
    var (load, byPid) = Triage.Sensors.Split(new[] { ("pid_10_luid_0x0_0x1_phys_0_eng_0_engtype_3D", 40.0), ("pid_20_luid_0x0_0x1_phys_0_eng_0_engtype_3D", 15.0), ("pid_10_luid_0x0_0x1_phys_0_eng_1_engtype_Copy", 5.0), ("junk", 99.0) });
    Check(load == 55 && byPid[10] == 40 && byPid[20] == 15, "the graphics chip is as busy as its busiest engine");
    Check(Triage.CameraMic.StoreName("Microsoft.WindowsCamera_8wekyb3d8bbwe") == "Windows Camera" && Triage.CameraMic.ExeName("C:#Nope#Zoom#bin#Zoom.exe") == "Zoom", "camera and mic apps get their names");
    var now = DateTime.Now.ToFileTime();
    Check(Triage.CameraMic.When(now, 0)?.end == null && Triage.CameraMic.When(now, now + 10_000_000)?.end != null, "still on, and turned off, are told apart");
    var ev = @"<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><System><Provider Name='Application Error'/><EventID>1000</EventID><TimeCreated SystemTime='2026-12-17T21:20:01.0000000Z'/></System><EventData><Data Name='AppName'>Photoshop.exe</Data><Data>1</Data><Data>2</Data><Data Name='ModuleName'>nvwgf2umx.dll</Data><Data>4</Data><Data>5</Data><Data Name='ExceptionCode'>c0000005</Data></EventData></Event>"
        + "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><System><EventID>41</EventID><TimeCreated SystemTime='2026-12-16T21:20:01.0000000Z'/></System><EventData><Data Name='BugcheckCode'>278</Data></EventData></Event>"
        + "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><System><EventID>1001</EventID><TimeCreated SystemTime='2026-12-15T21:20:01.0000000Z'/></System><EventData><Data Name='param1'>0x0000013b (0x1, 0x2)</Data></EventData></Event>";
    var cr = Triage.Crashes.Parse(ev);
    Check(cr.Count == 3 && cr[0].App == "Photoshop" && cr[0].Why.Contains("nvwgf2umx.dll") && !cr[0].Bad, "an app's crash is read from the event log, with the plug-in to blame");
    Check(cr.Count == 3 && cr[1].Bad && cr[1].Why.Contains("graphics driver") && cr[2].Kind == "Blue screen", "blue screens say what to try");
    Check(Triage.Crashes.Parse("not xml <").Count == 0, "a broken log is no crashes, not an error");

    // a made-up browser: clearing touches its cache and cookies, and nothing else
    var root = Directory.CreateTempSubdirectory("browsers").FullName;
    var (oldLocal, oldRunning) = (Triage.Browsers.Local, Triage.Browsers.Running);
    Triage.Browsers.Local = root; Triage.Browsers.Running = _ => false;
    try
    {
        var prof = Path.Combine(root, "Google", "Chrome", "User Data", "Default");
        void Put(string rel, string text) { var f = Path.Combine(prof, rel); Directory.CreateDirectory(Path.GetDirectoryName(f)!); File.WriteAllText(f, text); }
        Put("Preferences", "{\"profile\":{\"name\":\"Work\"}}"); Put("Bookmarks", "keep"); Put("Login Data", "keep"); Put("History", "keep");
        Put(Path.Combine("Cache", "Cache_Data", "f_1"), new string('x', 2_000_000)); Put(Path.Combine("Network", "Cookies"), "c");
        Put(Path.Combine("Extensions", "abc", "1.2_0", "manifest.json"), "{\"name\":\"__MSG_appName__\",\"default_locale\":\"en\",\"host_permissions\":[\"<all_urls>\"]}");
        Put(Path.Combine("Extensions", "abc", "1.2_0", "_locales", "en", "messages.json"), "{\"appname\":{\"message\":\"Coupon Helper\"}}");
        var rows = Triage.Browsers.Report().Sections.First(s => s.Title == "Google Chrome").Rows;
        Check(rows.Any(r => r.Title == "Coupon Helper" && r.Tone == "warn"), "an extension that reads every site stands out, by its real name");
        Check(rows.Any(r => r.Act?.Id == "cache:chrome") && rows.Any(r => r.Act?.Id == "cookies:chrome:Default"), "cache and cookies each have a button");
        foreach (var bad in new[] { "cache:nope", "cookies:chrome:..", @"cookies:chrome:..\..\Windows", "cookies:chrome", "", "bookmarks:chrome" })
        {
            var refused = false; try { Triage.Browsers.Act(bad); } catch (Triage.RemoteError) { refused = true; }
            Check(refused, $"a made-up button does nothing: \"{bad}\"");
        }
        Triage.Browsers.Running = _ => true;
        var open = false; try { Triage.Browsers.Act("cache:chrome"); } catch (Triage.RemoteError) { open = true; }
        Check(open && File.Exists(Path.Combine(prof, "Cache", "Cache_Data", "f_1")), "an open browser is left alone");
        Triage.Browsers.Running = _ => false;
        Triage.Browsers.Act("cache:chrome");
        Check(!File.Exists(Path.Combine(prof, "Cache", "Cache_Data", "f_1")), "the cache is cleared");
        Triage.Browsers.Act("cookies:chrome:Default");
        Check(!File.Exists(Path.Combine(prof, "Network", "Cookies")), "cookies go to the Recycle Bin");
        Check(new[] { "Bookmarks", "Login Data", "History", "Preferences" }.All(f => File.Exists(Path.Combine(prof, f))), "bookmarks, passwords, and history stay");
    }
    finally { (Triage.Browsers.Local, Triage.Browsers.Running) = (oldLocal, oldRunning); try { Directory.Delete(root, true); } catch { } }

    foreach (var id in Triage.Reports.Ids)      // each one for real, on this machine
    {
        var t0 = DateTime.UtcNow; var r = Triage.Reports.Build(id);
        Check(r.Headline.Length > 0 && Triage.Json.Bytes(r.Wire()).Length > 20, $"{id}: {r.Headline} · {string.Join(", ", r.Sections.Select(s => $"{s.Title} ({s.Rows.Count})"))} · {(DateTime.UtcNow - t0).TotalMilliseconds:0} ms");
    }
}

// 4d2b. the rules for alerts you pick yourself
failures += Triage.LaterTests.Run();
failures += Triage.SignInTests.Run();
failures += Triage.WatchTests.Run();
failures += Triage.SoundTests.Run();
failures += Triage.ConnectorTests.Run();
        failures += Triage.GuardTests.Run();
        failures += Triage.SweepTests.Run();
        failures += TallyTests.Run();

// 4d3. the game overlay: the numbers, where it sits, and (on Windows) counting the frames of a real window
{
    void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} overlay: {what}"); if (!ok) failures++; }
    var st = new Triage.FrameStats(); long t = 1_000_000_000;
    for (var i = 0; i < 600; i++) st.Add(t += i % 100 == 50 ? 1_000_000 : 166_667);      // 60 a second, with a 100 ms hitch in every hundred
    var rd = st.Read(t);
    Check(rd is { } a && a.Low1 is > 9 and < 11 && a.Fps is > 50 and < 61, $"a steady game with stutters: {rd?.Fps:0} FPS, 1% low {rd?.Low1:0}");
    Check(st.Read(t + 50_000_000) == null, "a game that stopped drawing has no FPS, not an old one");
    var lay = new Triage.OverlayLayout();
    var spots = new HashSet<string>(); var l2 = lay; for (var i = 0; i < 6; i++) { l2 = l2.NextSpot(); spots.Add(l2.Spot); }
    Check(spots.Count == 6 && l2.Spot == lay.Spot, "the shortcut goes around every spot and back");
    foreach (var s in Triage.OverlayLayout.Spots.Select(s => s.Id).Append("free"))
    {
        var (x, y) = (lay with { Spot = s, X = 0.99, Y = 0.99 }).Place(-1920, 0, 1920, 1080, 300, 40, 12);
        Check(x >= -1920 && x + 300 <= 0 && y >= 0 && y + 40 <= 1080, $"stays on its screen: {s} at {x:0},{y:0}");
    }
    Check(string.Join(",", lay.Toggle("cpu", false).Toggle("ram", true).Move("ram", -1).Stats) == "fps,low1,gpu,ram,gputemp", "stats turn on, off, and move");
    (lay with { Spot = "br" }).Save(null); (lay with { Spot = "tc", Stats = new() { "fps", "nonsense" } }).Save("Hades2");
    Check(Triage.OverlayLayout.For("other").Spot == "br" && Triage.OverlayLayout.For("HADES2") is { Spot: "tc", Stats.Count: 1 }, "each game can have its own layout");
    Triage.OverlayLayout.Forget("hades2"); Check(Triage.OverlayLayout.For("Hades2").Spot == "br", "and give it back");
    Triage.Store.Set("overlay.layout", "{broken"); Check(Triage.OverlayLayout.For(null).Stats.Count == 5, "a damaged setting is the usual layout"); Triage.Store.Set("overlay.layout", (string?)null);

    if (OperatingSystem.IsWindows() && Triage.FrameWatch.Allowed())
    {
        Triage.GameStats.Shared.Want();      // as the overlay does: the game report above stops listening on its own after a while
        Check(Triage.FrameWatch.Shared.Start(), "listens to Windows' frame timing" + (Triage.FrameWatch.Shared.Problem is { } p ? ": " + p : ""));
        var frames = FrameTest.Run(60, 4.0);
        // Windows hands them over about once a second, and a window that stopped drawing soon has no number: keep looking, and draw again once
        // (a busy machine handed them over too late on Dec 29)
        var got = Triage.FrameWatch.Shared.Read(Environment.ProcessId); bool Right() => frames > 0 && got is { } r && Math.Abs(r.Fps - frames / 4.0) < 6;
        for (var again = 0; again < 2 && !Right(); again++) { if (again > 0) { Triage.GameStats.Shared.Want(); frames = FrameTest.Run(60, 4.0); } for (var i = 0; i < 25 && !Right(); i++) { Thread.Sleep(100); got = Triage.FrameWatch.Shared.Read(Environment.ProcessId) ?? got; } }
        Check(Right(), $"counts a real window's frames: drew {frames / 4.0:0} a second, read {got?.Fps:0.0} (1% low {got?.Low1:0.0}), {Triage.FrameWatch.Shared.Events} events");
        Triage.FrameWatch.Shared.Stop();
        Check(!Triage.FrameWatch.Shared.Running && Triage.FrameWatch.Shared.Start(), "stops, and starts again");
        Triage.FrameWatch.Shared.Stop();
        var t0 = System.Diagnostics.Process.GetCurrentProcess().TotalProcessorTime; var sw = System.Diagnostics.Stopwatch.StartNew();
        for (var i = 0; i < 20; i++) { Triage.GameStats.Shared.Read(); Thread.Sleep(500); }
        var cost = (System.Diagnostics.Process.GetCurrentProcess().TotalProcessorTime - t0).TotalSeconds / sw.Elapsed.TotalSeconds / Environment.ProcessorCount * 100;
        Check(cost < 2, $"reading the numbers costs {cost:0.00}% of this machine's processor");
    }
}

// 4e. the QUIC door's front gate (UDP 52386): a phone's packets reach the door on 52385 and the answers come back
{
    void Check(bool ok, string what) { Console.WriteLine($"gate: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    System.Net.Sockets.Socket? door = null;
    try
    {
        door = new System.Net.Sockets.Socket(System.Net.Sockets.AddressFamily.InterNetworkV6, System.Net.Sockets.SocketType.Dgram, System.Net.Sockets.ProtocolType.Udp) { DualMode = true };
        door.Bind(new System.Net.IPEndPoint(System.Net.IPAddress.IPv6Any, Triage.Cloud.Ports.Quic));
    }
    catch { door?.Dispose(); door = null; }      // the real QUIC door already has it: the echo half can't run here
    // the Network and Ports pages and phones all ask at once
    var pids = System.Diagnostics.Process.GetProcesses().Select(p => p.Id).ToArray();
    Parallel.For(0, 4000, i => Triage.Tcp.ProcessName(pids[i % pids.Length]));
    Check(true, "app names can be looked up from many threads at once");
    // another program on the build machine can hold the port for a moment
    for (var i = 0; i < 20 && !Triage.Cloud.Gate.Shared.Up; i++) { Triage.Cloud.Gate.Shared.Start(); if (!Triage.Cloud.Gate.Shared.Up) Thread.Sleep(1000); }
    Check(Triage.Cloud.Gate.Shared.Up, "opens on its own port");
    if (door != null)
    {
        var echo = Task.Run(async () =>
        {
            var b = new byte[2048];
            var r = await door.ReceiveFromAsync(b, System.Net.Sockets.SocketFlags.None, new System.Net.IPEndPoint(System.Net.IPAddress.IPv6Any, 0));
            await door.SendToAsync(b.AsMemory(0, r.ReceivedBytes), System.Net.Sockets.SocketFlags.None, r.RemoteEndPoint);
        });
        using var phone = new System.Net.Sockets.UdpClient(System.Net.Sockets.AddressFamily.InterNetwork);
        // a stand-in QUIC Initial: long header, type Initial, padded to 1200 bytes (anything else can't open a flow)
        var hello = new byte[1200]; hello[0] = 0xC3; System.Text.Encoding.ASCII.GetBytes("quic-initial-stand-in").CopyTo(hello, 5);
        using (var junk = new System.Net.Sockets.UdpClient(System.Net.Sockets.AddressFamily.InterNetwork))
        {
            var j = System.Text.Encoding.ASCII.GetBytes("not-quic");
            await junk.SendAsync(j, j.Length, new System.Net.IPEndPoint(System.Net.IPAddress.Loopback, Triage.Cloud.Gate.Port));
            var none = await junk.ReceiveAsync().WaitAsync(TimeSpan.FromMilliseconds(600)).ContinueWith(t => t.IsCompletedSuccessfully);
            Check(!none, "drops a packet that isn't a QUIC Initial");
        }
        await phone.SendAsync(hello, hello.Length, new System.Net.IPEndPoint(System.Net.IPAddress.Loopback, Triage.Cloud.Gate.Port));
        var back = await phone.ReceiveAsync().WaitAsync(TimeSpan.FromSeconds(3)).ContinueWith(t => t.IsCompletedSuccessfully ? t.Result.Buffer : null);
        Check(back != null && back.SequenceEqual(hello), "passes a packet to the door and its answer back");
        door.Dispose();
    }
}

// 5. the updater refuses anything it can't vouch for
{
    var good = "{\"version\":\"1.2.0\",\"sha\":\"abc1234def\",\"url\":\"https://github.com/L8rMr/Triage/releases/download/v1.2.0/TriageSetup.exe\",\"sha256\":\"" + new string('a', 64) + "\"}";
    var info = UpdateCheck.Parse(good);
    void Check(bool ok, string what) { Console.WriteLine($"update: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    Check(info != null && info.Version == new Version(1, 2, 0), "reads version.json");
    Check(info != null && UpdateCheck.IsNewer(info, new Version(1, 1, 9, 0)) && !UpdateCheck.IsNewer(info, new Version(1, 2, 0, 0)), "compares versions");
    Check(UpdateCheck.Parse(good.Replace("github.com/L8rMr/Triage/releases/download", "example.com/x")) == null, "refuses a download from elsewhere");
    Check(UpdateCheck.Parse(good.Replace(new string('a', 64), "abc")) == null, "refuses a missing hash");
    Check(info!.Signed, "a release is signed unless it says otherwise");
    Check(UpdateCheck.Parse(good.Replace("}", ",\"signed\":false}")) is { Signed: false }, "reads an unsigned release (offered as a download, never run)");
    var tmp = Path.Combine(home, "TriageSetup-test.exe");
    File.WriteAllBytes(tmp, Encoding.UTF8.GetBytes("not an installer"));
    using (var held = new FileStream(tmp, FileMode.Open, FileAccess.Read, FileShare.Read))
    {
        Check(UpdateCheck.Refuse(tmp, held, info!) is string r1 && r1.Contains("didn't match"), "refuses a wrong hash");
        held.Position = 0;
        var right = info! with { Sha256 = UpdateCheck.Sha256(held) };
        if (OperatingSystem.IsWindows())
            Check(UpdateCheck.Refuse(tmp, held, right) is string r2 && r2.Contains("isn't signed"), "refuses an unsigned file");
    }
    if (OperatingSystem.IsWindows())
    {
        // a Microsoft-signed system file: trusted by Windows, but not Triage's publisher
        var sysFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
        if (File.Exists(sysFile))
        {
            Console.WriteLine($"update: system file signature trusted={UpdateCheck.SignatureTrusted(sysFile)} publisher={UpdateCheck.FromPublisher(sysFile)}");
            if (UpdateCheck.FromPublisher(sysFile)) { Console.WriteLine("update: accepted a stranger's signature FAIL"); failures++; }
        }
    }
}

// crash reports: opt-in, and holding only what's promised
{
    void Check(bool ok, string what) { Console.WriteLine($"crash: {what} {(ok ? "ok" : "FAIL")}"); if (!ok) failures++; }
    var pending = Store.PathOf("crash-pending.json");
    Exception oops;
    try { try { throw new IOException(@"C:\Users\sam\Taxes.pdf"); } catch (Exception x) { throw new InvalidOperationException("sam@example.com", x); } } catch (Exception x) { oops = x; }
    CrashReports.To = CrashReports.Address.From("");
    CrashReports.Record(oops, true);
    Check(!File.Exists(pending), "no address, nothing kept");
    CrashReports.To = CrashReports.Address.From("https://abc123@o42.ingest.us.sentry.io/99");
    Check(CrashReports.To is { Url: "https://o42.ingest.us.sentry.io/api/99/envelope/", Key: "abc123" }, "address");
    var e = CrashReports.Event(oops, true);
    var s = e.ToJsonString();
    Check(!s.Contains("sam") && !s.Contains("Taxes") && s.Contains("System.IO.IOException"), "no messages, only the kind of error");
    Check(e.Select(p => p.Key).Order().SequenceEqual(new[] { "contexts", "event_id", "exception", "level", "platform", "release", "sdk", "timestamp" }), "only the promised fields");
    CrashReports.Record(oops, true);
    Check(File.Exists(pending) && CrashReports.Settle() && File.Exists(pending), "asks first, sends nothing");
    var catcher = new CrashCatcher();
    Check(await CrashReports.Send(catcher) && !File.Exists(pending), "sent on yes, then deleted");
    var lines = catcher.Body.Split('\n');
    Check(lines.Length == 4 && lines[1].Contains($"\"length\":{Encoding.UTF8.GetByteCount(lines[2])}") && catcher.Auth.Contains("sentry_key=abc123"), "envelope");
    File.WriteAllText(pending, s);
    CrashReports.Choice = "never";
    Check(!File.Exists(pending) && !CrashReports.Settle(), "Never deletes the waiting report");
}

// Process X-Ray last: it leaves Windows checking files for a few seconds, and the overlay's test wants a quiet PC
failures += PastTests.Run();
failures += WireTests.Run();
failures += ExposureTests.Run();
failures += TerminalTests.Run();
failures += ApiTests.Run();
failures += GuideTests.Run();
failures += GroundTests.Run();
failures += XRayTests.Run();
Console.WriteLine(failures == 0 ? "SMOKE PASSED" : $"SMOKE FAILED ({failures})");
return failures == 0 ? 0 : 1;

static class LicenseVectors
{
    // Made with Tools/license/worker/src/license.js and a throwaway key pair (its private half was discarded):
    // family plan, smoke@example.com, issued 2026-01-10. Cross-checked with Python's `cryptography`.
    public const string TestPublicKey = "ZShWQu+93VVuTRuappLnIYEB9uhFU5pzfJO3mvr+d54=";
    // Founder's Lifetime #42 (founder@example.com, 2026-12-06), from another throwaway pair (private half discarded)
    public const string LifetimePublicKey = "myZ2hXjWcxwmYdHaEWzEg/nlD+KjhcmLRceM+jRFYDI=";
    public const string Lifetime = "TRIAGE-AECQGAIE-F3777SLR-JIA5OWIA-FIOYLNCK-74N437FO-JU7FMHV2-254ZJI5C-FUOBOMUZ-GFCW53O5-S5332U7D-232BDIXR-35LFDTPR-UBZNTQCT-AP4L2HKG-JTVBQPGS-3XOVJ5QM";
    // A beta key (format v2, plan 6; beta@example.com, 2026-12-07 → 2027-03-31), an unknown plan 9, and a beta plan
    // wrongly in a v1 key, all from a third throwaway pair (private half discarded). Android LicenseTest and the Mac's --license-check use them too.
    public const string BetaPublicKey = "IMO2lSwJ12ajBUtineP+k7dzykntddOb820vnBbdLLo=";
    public const string Beta = "TRIAGE-AIDAGAIE-F4CKCMTV-KE35CPG4-VBAMYS4A-QBRBAZGD-5LOID7ZF-PZNTCPFU-6ZIA5VBL-VGATBPOR-LWVLIXZO-FWF333QA-DYFADC4Y-AE2UGF7N-CKFMLIVV-QN3BRD7K-UZRMDJQH";
    public const string UnknownPlan = "TRIAGE-AEEQGAIE-F4CKCMTV-KE35CPG4-VDC3LGLJ-C6RMNJ7B-M2DKOW6Q-YZGAOOKG-MJFE72J6-VV5Y2TBT-NZMQ7CCF-CAVR7PQX-E2FJPIVW-6NQR32RW-AQ6374FB-FDN4Y2U2-YMG3XVAO";
    public const string BetaV1 = "TRIAGE-AEDAGAIE-F4CKCMTV-KE35CPG4-VAQYI4SM-TOCUG6IQ-LDSYHUQP-U37IXUHB-GXEHVTMT-PHPRHWST-BJPQNABP-DAL6OBRL-F2YDALBM-DHSBE6IG-GEFLYTK6-HMHVKJOK-QPGH32YL";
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

    /// A plain message Pair already read (an error instead of the PC's share): ReadPlain answers it first.
    JsonObject? early;
    public async Task<JsonObject?> ReadPlain()
    {
        if (early is { } e) { early = null; return e; }
        return JsonNode.Parse(await Read()) as JsonObject;
    }

    public readonly List<byte[]> Sounds = new();
    public async Task<JsonObject?> ReadSealed()
    {
        byte[] d; byte[]? plain;
        do      // the picture and the sound are raw bytes: kept aside
        {
            d = await Read(); plain = Crypto.Open(key, d);
            if (plain is { Length: > 0 } && plain[0] == 0x41) Sounds.Add(plain);
        }
        while (plain is { Length: > 0 } && plain[0] is 0x41 or 0x46 or 0x56);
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

    public Task Hello(string id, string? invite = null)
    {
        var o = new JsonObject { ["t"] = "hello", ["v"] = 1, ["id"] = id, ["name"] = "Smoke iPhone", ["pub"] = Convert.ToBase64String(eph.PublicRaw), ["cloud"] = new JsonArray() };
        if (invite != null) o["invite"] = invite;
        return SendJson(o);
    }

    /// Pair from anywhere (Android): the invite code's token keys the proof, like the QR's.
    public async Task<byte[]> PairInvite(byte[] token)
    {
        var proof = Crypto.Hmac(token, Transcript("pairinvite"));
        var secret = Crypto.Hkdf(eph.Shared(serverPub), token, "triage-pair-v1");
        await SendJson(new JsonObject { ["t"] = "pair", ["invite"] = true, ["proof"] = Convert.ToBase64String(proof), ["name"] = "Smoke Android" });
        Unlock(secret);
        return secret;
    }

    public void Server(JsonObject hello)
    {
        serverPub = Convert.FromBase64String(hello["pub"]!.ToString());
        nonce = Convert.FromBase64String(hello["nonce"]!.ToString());
    }

    public string Fingerprint => Convert.ToHexString(Crypto.Sha256(serverPub)[..8]).ToLowerInvariant();

    public async Task<byte[]> PairQR(byte[] token)
    {
        var proof = Crypto.Hmac(token, Transcript("pairqr"));
        var secret = Crypto.Hkdf(eph.Shared(serverPub), token, "triage-pair-v1");
        await SendJson(new JsonObject { ["t"] = "pair", ["qr"] = true, ["proof"] = Convert.ToBase64String(proof) });
        Unlock(secret);
        return secret;
    }

    byte[] Transcript(string label) => Crypto.Cat(Crypto.Utf8(label), eph.PublicRaw, serverPub, nonce);

    void Unlock(byte[] secret) => key = Crypto.Hkdf(eph.Shared(serverPub), Crypto.Cat(secret, nonce), "triage-session-v1");

    /// A typed code, as the phones do it (CPace): our share, the PC's share and tag, then our tag (empty when the
    /// PC's tag says the code was wrong, so the PC counts it and answers "Wrong code").
    public async Task<byte[]> Pair(string code, bool expectSealed = true)
    {
        var sid = Crypto.Sha256(Transcript("pake"));
        var side = new Triage.Cpace.Side(Triage.Cpace.Generator(code, sid));
        await SendJson(new JsonObject { ["t"] = "pair", ["pake"] = Convert.ToBase64String(side.Share), ["name"] = "Smoke iPhone" });
        var a = JsonNode.Parse(await Read()) as JsonObject;
        if (a?["t"]?.ToString() != "pake") { early = a; return Array.Empty<byte>(); }
        var yPc = Convert.FromBase64String(a["y"]!.ToString());
        var k = side.Shared(yPc);
        var isk = k == null ? null : Triage.Cpace.Isk(sid, side.Share, yPc, k);
        if (isk == null || !Triage.Cpace.Tag(isk, "pc").SequenceEqual(Convert.FromBase64String(a["tag"]!.ToString())))
        {
            await SendJson(new JsonObject { ["t"] = "pakeConfirm", ["tag"] = "" });
            return Array.Empty<byte>();
        }
        var secret = Crypto.Hkdf(eph.Shared(serverPub), isk, "triage-pair-v2");
        Unlock(secret);
        await SendJson(new JsonObject { ["t"] = "pakeConfirm", ["tag"] = Convert.ToBase64String(Triage.Cpace.Tag(isk, "phone")) });
        return secret;
    }

    /// The old typed proof (phones before 1.1): the PC must refuse it now.
    public Task PairOldProof(string code) =>
        SendJson(new JsonObject { ["t"] = "pair", ["proof"] = Convert.ToBase64String(Crypto.Hmac(Crypto.Sha256(Crypto.Utf8(code)), Transcript("pair"))) });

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

/// Stands in for Sentry: keeps what it was sent.
sealed class CrashCatcher : System.Net.Http.HttpMessageHandler
{
    public string Body = "", Auth = "";
    protected override async Task<System.Net.Http.HttpResponseMessage> SendAsync(System.Net.Http.HttpRequestMessage r, CancellationToken c)
    {
        Body = await r.Content!.ReadAsStringAsync(c);
        Auth = string.Join(",", r.Headers.GetValues("X-Sentry-Auth"));
        return new(System.Net.HttpStatusCode.OK);
    }
}
