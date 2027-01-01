using System.IO.Pipes;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.Json.Nodes;
using Triage.Cloud;

namespace Triage.Remote;

/// "Your AI needs you". An AI agent (Claude Code, ChatGPT, Cursor, any script) runs `triage notify "Waiting at a sign-in"`
/// when it needs a person. The command hands the message to the running app over a named pipe that only this Windows user
/// can open (network clients are refused), and the app sends it to the paired iPhone: over the encrypted link when the
/// phone app is open, otherwise as a tiny record in the user's private iCloud database that the phone is subscribed to,
/// so Apple's own push wakes it. That second way needs this PC signed in to iCloud (Settings › Phone). No server of ours.
public sealed class AiAlerts
{
    static readonly System.Collections.Concurrent.ConcurrentDictionary<string, TaskCompletionSource<bool>> receipts = new();

    /// The phone app's "alertSeen": proof an alert handed over the link was really shown.
    public static void Seen(string id) { if (receipts.TryRemove(id, out var t)) t.TrySetResult(true); }

    static async Task<bool> Receipt(string id, TimeSpan wait)
    {
        var t = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
        receipts[id] = t;
        var done = await Task.WhenAny(t.Task, Task.Delay(wait));
        receipts.TryRemove(id, out _);
        return done == t.Task;
    }

    static bool alertZoneMade;
    public static readonly AiAlerts Shared = new();
    public string? Last { get; private set; }
    public event Action? Changed;
    readonly List<(DateTime at, string msg)> recent = new();
    readonly object gate = new();
    bool started;
    Timer? sweeper;

    /// Per Windows user: two people signed in to the same PC each get their own.
    public static string PipeName => "Triage.AI." + (OperatingSystem.IsWindows() ? WindowsIdentity.GetCurrent().User?.Value ?? Environment.UserName : Environment.UserName);

    public void Start()
    {
        if (started || !OperatingSystem.IsWindows()) return;
        started = true;
        Asks.Door = PipeName;
        var asks = Asks.Shared;
        asks.On = () => AiPrefs.Answer && License.IsUnlocked && RemoteServer.Shared.CanControl;
        asks.Idle = IdleSeconds;
        asks.AwaySeconds = () => AiPrefs.AwaySeconds;
        asks.Tell = TellPhones;
        asks.Gone = Settled;
        Connector.Shared.Notify = (m, t, f) => Handle(m, t, f);        // the same rules as `triage notify`
        asks.Missed = a => { if (AiPrefs.Answer) later.Add(a, Time.Now, "PC"); };
        asks.Plain = e => License.IsUnlocked ? Alert(e.Message, e.Title, e.From) : Task.CompletedTask;
        SignInWatch.Shared.Start();
        laterTimer = new Timer(async _ => await SendLater(), null, TimeSpan.FromSeconds(3), TimeSpan.FromSeconds(3));
        _ = Task.Run(Loop);
        sweeper = new Timer(async _ => await Sweep(), null, TimeSpan.FromSeconds(10), TimeSpan.FromMinutes(1));
        foreach (var d in DropDirs) try { Directory.CreateDirectory(d); } catch { }
        dropper = new Timer(_ => SweepDrops(), null, TimeSpan.FromSeconds(1), TimeSpan.FromMilliseconds(750));
    }

    // MARK: You'd only just left

    readonly AskLater later = new();
    Timer? laterTimer; int sendingLater;
    async Task SendLater()
    {
        if (later.Count == 0 || Interlocked.Exchange(ref sendingLater, 1) == 1) return;
        try
        {
            var asks = Asks.Shared;
            foreach (var e in later.Due(Time.Now, asks.Idle() ?? double.MaxValue / 2, asks.AwaySeconds(), asks.Holding)) await asks.Plain(e);
        }
        catch { }
        finally { sendingLater = 0; }
    }

    async Task<JsonObject> Alert(string msg, string? title, string? from)
    {
        var r = await HandleSend(Clip(msg, 240), title, from);
        AiPrefs.NoteLast(from, r["ok"]?.GetValue<bool>() == true ? (r["via"]?.ToString() == "held" ? "held for quiet hours" : "sent")
            : "not sent, " + (r["error"]?.ToString() ?? "").ToLowerInvariant());
        return r;
    }

    // MARK: The drop folder (for agents in a sandbox)
    //
    // Some agents run commands in a sandbox that can't open the pipe (Codex's Windows sandbox runs them under a
    // restricted token). They can still write to this user's own temp folder, which only this user can open, so
    // `triage notify` leaves the request there as a file and Triage picks it up within a second.

    Timer? dropper;
    int sweepingDrops;

    public static IReadOnlyList<string> DropDirs => new[]
    {
        Path.Combine(Path.GetTempPath(), "triage-alerts"),
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Temp", "triage-alerts"),
    }.Select(Path.GetFullPath).Distinct(StringComparer.OrdinalIgnoreCase).ToList();

    void SweepDrops()
    {
        if (Interlocked.Exchange(ref sweepingDrops, 1) == 1) return;
        try
        {
            foreach (var d in DropDirs)
            {
                if (!Directory.Exists(d)) continue;
                foreach (var f in Directory.GetFiles(d, "*.json"))
                {
                    string? text = null;
                    try { if (new FileInfo(f).Length < 16_384) text = File.ReadAllText(f); } catch { continue; }
                    try { File.Delete(f); } catch { continue; }    // whoever deletes it, sends it: never twice
                    var reply = Path.ChangeExtension(f, ".reply");
                    JsonObject? o = null;
                    try { o = text == null ? null : JsonNode.Parse(text) as JsonObject; } catch { }
                    if (o == null) { WriteReply(reply, Fail("Triage didn't understand that")); continue; }
                    _ = Task.Run(async () => WriteReply(reply, await Handle(o["message"]?.ToString() ?? "", o["title"]?.ToString(), o["from"]?.ToString(), o["auto"]?.GetValue<bool>() == true)));
                }
                foreach (var f in Directory.GetFiles(d, "*.reply"))
                    try { if (DateTime.UtcNow - File.GetLastWriteTimeUtc(f) > TimeSpan.FromMinutes(2)) File.Delete(f); } catch { }
            }
        }
        catch { }
        finally { sweepingDrops = 0; }
    }

    static void WriteReply(string path, JsonObject o) { try { File.WriteAllText(path, o.ToJsonString()); } catch { } }

    // MARK: The local door (this user only)

    NamedPipeServerStream Open()
    {
        using var id = WindowsIdentity.GetCurrent();
        var me = id.User!;
        var sec = new PipeSecurity();
        sec.SetOwner(me);        // what the other side checks for (Asks.Dial)
        sec.AddAccessRule(new PipeAccessRule(me, PipeAccessRights.FullControl, AccessControlType.Allow));
        // nobody coming in over the network, not even this same account
        sec.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.NetworkSid, null), PipeAccessRights.FullControl, AccessControlType.Deny));
        return NamedPipeServerStreamAcl.Create(PipeName, PipeDirection.InOut, NamedPipeServerStream.MaxAllowedServerInstances,
            PipeTransmissionMode.Byte, PipeOptions.Asynchronous, 4096, 4096, sec);
    }

    async Task Loop()
    {
        while (true)
        {
            NamedPipeServerStream s;
            try { s = Open(); await s.WaitForConnectionAsync(); }
            catch { await Task.Delay(2000); continue; }
            _ = Task.Run(() => Serve(s));
        }
    }

    async Task Serve(NamedPipeServerStream s)
    {
        using (s)
        {
            try
            {
                using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(5));
                var ms = new MemoryStream();
                var buf = new byte[4096];
                while (ms.Length < 1_000_000)      // a question to answer carries the whole command
                {
                    var n = await s.ReadAsync(buf, cts.Token);
                    if (n <= 0) break;
                    ms.Write(buf, 0, n);
                    if (Array.IndexOf(buf, (byte)'\n', 0, n) >= 0) break;
                }
                var o = JsonNode.Parse(Encoding.UTF8.GetString(ms.ToArray())) as JsonObject;
                if (o?["connector"] is JsonObject k)       // another AI app asking about this PC
                {
                    await Connector.Shared.Serve(s, k);
                    try { s.WaitForPipeDrain(); } catch { }
                    return;
                }
                if (o?["guard"] is JsonObject g)           // an agent about to do something (Agent Guard)
                {
                    await Triage.Guard.AgentGuard.Serve(s, g);
                    try { s.WaitForPipeDrain(); } catch { }
                    return;
                }
                if (Triage.Remote.Ask.From_(o?["ask"]) is { } ask)
                {
                    await Asks.Serve(s, ask);
                    return;
                }
                var answer = o == null ? Fail("Triage didn't understand that")
                    : await Handle(o["message"]?.ToString() ?? "", o["title"]?.ToString(), o["from"]?.ToString(), o["auto"]?.GetValue<bool>() == true);
                var bytes = Encoding.UTF8.GetBytes(answer.ToJsonString() + "\n");
                await s.WriteAsync(bytes);
                await s.FlushAsync();
                try { s.WaitForPipeDrain(); } catch { }
            }
            catch { }
        }
    }

    static JsonObject Fail(string why) => new() { ["ok"] = false, ["error"] = why };

    public static string Clip(string s, int n) => AiAlertText.Clip(s, n);

    async Task<JsonObject> Handle(string message, string? title, string? from, bool auto = false)
    {
        var msg = Clip(message, 240);
        if (msg.Length == 0) return Fail("Nothing to send: add a message");
        if (!License.IsUnlocked) return Fail("AI alerts are part of the full version. Open Triage, Settings, Plan.");
        from = string.IsNullOrWhiteSpace(from) ? null : Clip(from, 40);
        // it's already on the phone as a question with buttons: Claude Code's own "needs your permission" would be a second buzz
        if (auto && from != null && Asks.Shared.Holding(from))
            return new JsonObject { ["ok"] = true, ["via"] = "skipped", ["note"] = "Already waiting for your answer" };
        if (auto && from != null && later.Told(from, Time.Now, Asks.Shared.Idle() ?? double.MaxValue / 2))
            return new JsonObject { ["ok"] = true, ["via"] = "skipped", ["note"] = "Your phone already heard" };
        // A tool's own hook fires every time the agent stops for you. Only buzz the phone if you've stepped away.
        if (auto && Asks.Shared.AwaySeconds() > 0 && Asks.Shared.Idle() is double idle && idle < Asks.Shared.AwaySeconds())
        {
            later.Add(from ?? "Your AI", title is { Length: > 0 } ? title : $"{from ?? "Your AI"} needs you", msg, Time.Now);
            AiPrefs.NoteLast(from, "skipped — you were at the PC");
            return new JsonObject { ["ok"] = true, ["via"] = "skipped", ["note"] = $"Not sent: you're at this PC (used it {(int)idle} s ago). It goes to the phone if you leave without touching it." };
        }
        return await Alert(msg, title, from);
    }

    /// Seconds since the last keyboard or mouse input in this Windows session (null where that can't be read).
    public static double? IdleSeconds()
    {
        if (!OperatingSystem.IsWindows()) return null;
        var li = new LASTINPUTINFO { cbSize = (uint)System.Runtime.InteropServices.Marshal.SizeOf<LASTINPUTINFO>() };
        if (!GetLastInputInfo(ref li)) return null;
        return unchecked((uint)Environment.TickCount - li.dwTime) / 1000.0;
    }
    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    // MARK: Questions you can answer from the phone (Asks has the rules)

    async Task<bool> TellPhones(Ask ask)
    {
        if (ask.Kind == "reply" && !AiPrefs.Reply) return false;
        if (AiPrefs.QuietNow()) return false;               // it waits at the computer; the usual alert is held till morning
        lock (gate)
        {
            var now = DateTime.UtcNow;
            asked.RemoveAll(t => (now - t).TotalMinutes >= 10);
            if (asked.Count >= 60) return false;            // an agent in a loop
            asked.Add(now);
        }
        var r = await Send(ask.Title, ask.Line, ask);
        var ok = r["ok"]?.GetValue<bool>() == true;
        AiPrefs.NoteLast(ask.From, ok ? "asked your phone" : "couldn't ask your phone, so it's asking here");
        return ok;
    }
    readonly List<DateTime> asked = new();

    /// Answered, or over: phones take it down, and it doesn't wait in iCloud.
    void Settled(string id)
    {
        RemoteServer.Shared.PushAlertGone(id);
        if (CloudKitWeb.Shared.HasToken) _ = Task.Run(async () => { try { await CloudKitWeb.Shared.Delete(new List<string> { id }, CloudKitWeb.AlertZone); } catch { } });
    }

    async Task<JsonObject> HandleSend(string msg, string? title, string? from, string? id = null, Func<bool>? still = null)
    {
        var t = Clip(string.IsNullOrWhiteSpace(title) ? $"{from ?? "Your AI"} needs you" : title, 80);
        // an agent stuck in a loop shouldn't buzz the phone forever
        lock (gate)
        {
            var now = DateTime.UtcNow;
            recent.RemoveAll(r => (now - r.at).TotalMinutes >= 10);
            if (recent.Any(r => r.msg == msg && (now - r.at).TotalSeconds < 60)) return Fail("Already sent that a moment ago");
            if (recent.Count >= 20) return Fail("Too many alerts in 10 minutes: try again later");
            recent.Add((now, msg));
        }
        return await Send(t, msg, null, id, still);
    }

    /// From SignInWatch. An agent that has just said it needs you has said it already.
    /// still: is it waiting now? Asked before each step, so a box you've just answered isn't news a minute later.
    public async Task<(bool ok, string? id)> Waiting(string title, string message, Func<bool> still)
    {
        lock (gate) if (recent.Any(r => (DateTime.UtcNow - r.at).TotalSeconds < 60)) return (true, null);
        // nobody needs to hear about a password box when quiet hours end
        if (AiPrefs.QuietNow() || !still()) return (true, null);
        var id = "alert-" + Guid.NewGuid().ToString().ToUpperInvariant(); var r = await HandleSend(message, title, null, id, still);
        return (r["ok"]?.GetValue<bool>() == true, r["via"]?.ToString() == "gone" ? null : id);
    }

    // MARK: Delivery

    /// Over the link to every phone that's open right now; otherwise through iCloud.
    public async Task<JsonObject> Send(string title, string message, Ask? ask = null, string? id = null, Func<bool>? still = null)
    {
        var r = await Deliver(title, message, ask, id, still);
        if (r["ok"]?.GetValue<bool>() == true && r["via"]?.ToString() is not ("held" or "gone") && !title.StartsWith("Test from Triage")) Tally.Count("ai.sent");
        return r;
    }
    async Task<JsonObject> Deliver(string title, string message, Ask? ask, string? own, Func<bool>? still)
    {
        // Quiet hours: Triage holds it and sends it when they end, whatever the agent was told.
        if (AiPrefs.QuietNow() && !title.StartsWith("Test from Triage"))
        {
            Hold(title, message);
            var until = AiPrefs.Hhmm(AiPrefs.QuietEnd);
            Note($"Held for quiet hours (until {until}): {message}");
            return new JsonObject { ["ok"] = true, ["via"] = "held", ["note"] = $"Held: it's your quiet hours. Triage sends it to your iPhone at {until}." };
        }
        var id = ask?.Id ?? own ?? "alert-" + Guid.NewGuid().ToString().ToUpperInvariant();
        var body = new D
        {
            ["id"] = id, ["title"] = title, ["message"] = message, ["computer"] = RemoteServer.ComputerName,
            ["macID"] = RemoteServer.MacID, ["os"] = "windows", ["at"] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0,
        };
        // the whole question goes along where it can: to a phone on the link (Full control only, below), and through the push
        // when it's small enough. Otherwise the phone asks for it (aiAsks) when it's opened.
        if (ask != null && Json.Bytes(ask.Wire()).Length < 1500) body["ask"] = ask.Wire();
        // A link can look open while iOS has the phone app asleep in the background, so "handed over" isn't "seen".
        // The phone answers with a receipt; with none within a few seconds, the alert goes through iCloud as well.
        if (RemoteServer.Shared.PushAlert(body) > 0 && await Receipt(id, TimeSpan.FromSeconds(4)))
        {
            Note("Sent to your iPhone: " + message);
            RemoteServer.Shared.Record("AI alert", message);
            return new JsonObject { ["ok"] = true, ["via"] = "link", ["note"] = "Sent to your iPhone" };
        }
        if (still?.Invoke() == false) { RemoteServer.Shared.PushAlertGone(id); return new JsonObject { ["ok"] = true, ["via"] = "gone" }; }
        // Phones without iCloud (Android): a push through the Triage relay, and the alert kept for their next connection
        var (pushed, kept) = await Relay.Shared.Deliver(body);
        if (pushed > 0 || kept > 0)
        {
            Note((pushed > 0 ? "Sent to your phone through Triage push: " : "Kept for your phone until it connects: ") + message);
            RemoteServer.Shared.Record("AI alert", message + (pushed > 0 ? " (push)" : " (kept for your phone)"));
        }
        var relayed = new JsonObject { ["ok"] = true, ["via"] = pushed > 0 ? "push" : "kept", ["note"] = pushed > 0 ? "Sent to your phone" : "Your phone gets it as soon as it connects" };
        var ck = CloudKitWeb.Shared;
        if (!ck.Configured || !ck.HasToken)
        {
            if (pushed > 0 || kept > 0) return relayed;
            var why = !ck.Configured ? "No iPhone is connected, and this build can't reach iCloud"
                : "No iPhone is connected. To reach it while Triage is closed on the phone, sign in to iCloud in Settings › Phone";
            Note("Not sent: " + why);
            return Fail(why);
        }
        try
        {
            if (!alertZoneMade) { await ck.EnsureZone(CloudKitWeb.AlertZone); alertZoneMade = true; }
            await ck.Save(id, "TriageAlert", new JsonObject
            {
                ["macID"] = F(RemoteServer.MacID), ["computer"] = F(RemoteServer.ComputerName), ["os"] = F("windows"),
                ["title"] = F(title), ["message"] = F(message), ["at"] = F(DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()),
            }, zone: CloudKitWeb.AlertZone);
            Remember(id);
            Note("Sent through iCloud: " + message);
            RemoteServer.Shared.Record("AI alert", message + " (through iCloud)");
            return new JsonObject { ["ok"] = true, ["via"] = "icloud", ["note"] = "Sent to your iPhone through iCloud" };
        }
        catch (Exception e)
        {
            Note("Not sent: iCloud didn't take it: " + e.Message);
            return pushed > 0 || kept > 0 ? relayed : Fail("iCloud didn't take it: " + e.Message);
        }
    }

    /// One of your own alerts (Watch.cs): to every phone, every way there is, not just the first that works. Each way takes
    /// it once; the id is the same on all of them, so a phone reached twice shows it once. False: some way is still to go
    /// (no internet, or quiet hours), and Watch tries again in a minute.
    public async Task<bool> SendEverywhere(WatchPost p)
    {
        if (AiPrefs.QuietNow() && !p.Id.StartsWith("watch-test-")) return false;
        var message = WatchWords.Late(p.Message, p.At, Time.Now, DateTimeOffset.FromUnixTimeMilliseconds((long)(p.At * 1000)).LocalDateTime);
        var body = new D
        {
            ["id"] = p.Id, ["title"] = p.Title, ["message"] = message, ["computer"] = RemoteServer.ComputerName,
            ["macID"] = RemoteServer.MacID, ["os"] = "windows", ["at"] = p.At,
        };
        if (!p.Link) p.Link = RemoteServer.Shared.PushAlert(body) > 0 && await Receipt(p.Id, TimeSpan.FromSeconds(4));
        var ok = true; var kept = false;
        if (!p.Push)
        {
            var r = await Relay.Shared.DeliverAll(body, !p.Kept);
            p.Kept |= r.kept > 0; kept = p.Kept;
            if (r.pushed > 0 && r.left == 0) p.Push = true; else if (r.left > 0) ok = false;
        }
        var ck = CloudKitWeb.Shared;
        if (!p.Cloud && ck.Configured && ck.HasToken)
            try
            {
                if (!alertZoneMade) { await ck.EnsureZone(CloudKitWeb.AlertZone); alertZoneMade = true; }
                await ck.Save(p.Id, "TriageAlert", new JsonObject
                {
                    ["macID"] = F(RemoteServer.MacID), ["computer"] = F(RemoteServer.ComputerName), ["os"] = F("windows"),
                    ["title"] = F(p.Title), ["message"] = F(message), ["at"] = F(DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()),      // when it was sent: a phone skips anything over half an hour old
                }, zone: CloudKitWeb.AlertZone);
                Remember(p.Id);
                p.Cloud = true;
            }
            catch { ok = false; }
        if (!p.Note && (p.Link || p.Push || p.Cloud || kept)) { p.Note = true; RemoteServer.Shared.Record("Alert", p.Title); }
        return ok && (p.Link || p.Push || p.Cloud || kept);
    }

    public Task<JsonObject> SendTest() => Send("Test from Triage", "This is what it looks like when your AI needs you.");

    static JsonObject F(object v) => new() { ["value"] = v switch { string s => s, long l => l, _ => JsonValue.Create(v.ToString()) } };

    void Note(string s) { Last = $"{s} · {DateTime.Now:h:mm tt}"; Changed?.Invoke(); }

    // MARK: Tidying iCloud: alerts are deleted a few minutes after they were sent, read or not

    void Remember(string id)
    {
        lock (gate)
        {
            var d = Store.Load<Dictionary<string, double>>("ai-alerts-sent.json") ?? new();
            d[id] = Time.Now;
            Store.Save("ai-alerts-sent.json", d);
        }
    }

    // MARK: Quiet hours: held alerts, kept across restarts, sent when quiet hours end

    static void Hold(string title, string message)
    {
        lock (heldGate)
        {
            var a = Held();
            a.Add(new JsonObject { ["title"] = title, ["message"] = message });
            while (a.Count > 20) a.RemoveAt(0);
            Store.Set("ai.held", a.ToJsonString());
        }
    }

    static JsonArray Held() { try { return JsonNode.Parse(Store.Str("ai.held") ?? "[]") as JsonArray ?? new(); } catch { return new(); } }
    static readonly object heldGate = new();

    async Task ReleaseHeld()
    {
        if (AiPrefs.QuietNow()) return;
        JsonArray a;
        lock (heldGate) { a = Held(); if (a.Count == 0) return; Store.Set("ai.held", (string?)null); }
        foreach (var h in a)
            await Send(h?["title"]?.ToString() ?? "Your AI needs you", "(held during quiet hours) " + (h?["message"]?.ToString() ?? ""));
    }

    async Task Sweep()
    {
        try { await ReleaseHeld(); } catch { }
        Dictionary<string, double> d;
        lock (gate) d = Store.Load<Dictionary<string, double>>("ai-alerts-sent.json") ?? new();
        var old = d.Where(x => Time.Now - x.Value > 30 * 60).Select(x => x.Key).ToList();
        if (old.Count == 0) return;
        // The phone clears an alert when it lands; this catches the ones it never saw, so the words don't sit in iCloud.
        // One batch, after the phone's own 30-minute window, and the phone stays quiet for a clean-up.
        if (CloudKitWeb.Shared.HasToken)
            try { await CloudKitWeb.Shared.Delete(old, CloudKitWeb.AlertZone); } catch { return; }
        lock (gate)
        {
            var now = Store.Load<Dictionary<string, double>>("ai-alerts-sent.json") ?? new();
            foreach (var k in old) now.Remove(k);
            Store.Save("ai-alerts-sent.json", now);
        }
    }

    // MARK: The command line side (Triage.exe notify …)

    public const string Usage = "triage notify \"message\" [--title \"Title\"] [--from \"Claude Code\"]\n" +
        "  Sends the message to your paired iPhone. Tapping it opens this PC's screen in Triage.\n" +
        "  With no message, reads it from standard input (plain text, or a hook's JSON with a \"message\" field).\n" +
        "triage tools\n" +
        "  Everything else a script can ask for or do, such as `triage overview --json` or `triage quit-app Chrome`.\n" +
        "  Turn it on in Triage › Settings › AI, under Scripts.";

    /// Runs `notify`: returns the process exit code. `launch` starts Triage when it isn't running.
    public static int Cli(string[] a, Action launch, TextWriter output, TextWriter error, Func<string?> readStdin)
    {
        string? title = null, from = null;
        var auto = false;
        var words = new List<string>();
        for (var i = 0; i < a.Length; i++)
        {
            switch (a[i])
            {
                case "--title" or "-t": if (++i < a.Length) title = a[i]; break;
                case "--from" or "-f": if (++i < a.Length) from = a[i]; break;
                case "--auto": auto = true; break;    // run by a tool's own hook, not by the model: only pings when you're away
                case "--help" or "-h" or "/?": output.WriteLine(Usage); return 0;
                default: words.Add(a[i]); break;
            }
        }
        // Codex runs its notify program with a JSON description of the turn as the last argument.
        if (words.Count > 0 && words[^1].StartsWith('{'))
        {
            try
            {
                if (JsonNode.Parse(words[^1]) is JsonObject turn && turn["type"] != null)
                {
                    words.RemoveAt(words.Count - 1);
                    if (words.Count == 0)
                    {
                        var said = Clip(turn["last-assistant-message"]?.ToString() ?? "", 140);
                        words.Add(said.Length == 0 ? "Finished its turn and is waiting for you" : "Waiting for you: " + said);
                    }
                }
            }
            catch { }
        }
        var message = string.Join(" ", words);
        if (message.Length == 0 || message == "-")
        {
            var input = readStdin() ?? "";
            try
            {
                if (JsonNode.Parse(input) is JsonObject o)
                {
                    message = o["message"]?.ToString() ?? "";
                    if (title == null && o["title"]?.ToString() is { Length: > 0 } t) title = t;
                }
                else message = input;
            }
            catch { message = input; }
        }
        message = message.Trim();
        if (message.Length == 0) { error.WriteLine(Usage); return 64; }
        var req = new JsonObject { ["message"] = message };
        if (auto) req["auto"] = true;
        if (title != null) req["title"] = title;
        if (from != null) req["from"] = from;

        var answer = Ask(req);
        string? dropped = null;
        if (answer == null) answer = Drop(req, out dropped);
        if (answer == null)
        {
            // Triage isn't running: start it in the tray, then wait for it to answer (or to pick up the dropped file)
            try { launch(); } catch { }
            for (var i = 0; i < 30 && answer == null; i++)
            {
                Thread.Sleep(500);
                answer = dropped != null ? ReadReply(dropped) : Ask(req);
            }
        }
        if (answer == null && dropped != null) { output.WriteLine("Queued: Triage will send it to your iPhone as soon as it's open on this PC."); return 0; }
        if (answer == null) { error.WriteLine("triage: Triage isn't running. Open it and try again."); return 69; }
        if (answer["ok"]?.GetValue<bool>() == true) { output.WriteLine(answer["note"]?.ToString() ?? "Sent"); return 0; }
        error.WriteLine("triage: " + (answer["error"]?.ToString() ?? "Not sent"));
        return 75;
    }

    /// For sandboxed agents: write the request where Triage looks, then wait a few seconds for its answer.
    static JsonObject? Drop(JsonObject req, out string? dropped)
    {
        dropped = null;
        foreach (var d in DropDirs)
        {
            try
            {
                Directory.CreateDirectory(d);
                var id = Guid.NewGuid().ToString("N");
                var part = Path.Combine(d, id + ".part");
                var file = Path.Combine(d, id + ".json");
                File.WriteAllText(part, req.ToJsonString());
                File.Move(part, file);
                dropped = file;
            }
            catch { continue; }
            for (var i = 0; i < 40; i++)                 // up to 10 s for Triage to pick it up and answer
            {
                Thread.Sleep(250);
                if (ReadReply(dropped) is { } r) return r;
            }
            return null;
        }
        return null;
    }

    static JsonObject? ReadReply(string dropped)
    {
        var reply = Path.ChangeExtension(dropped, ".reply");
        try
        {
            if (!File.Exists(reply)) return null;
            var text = File.ReadAllText(reply);
            File.Delete(reply);
            return JsonNode.Parse(text) as JsonObject ?? new JsonObject { ["ok"] = true, ["note"] = "Sent" };
        }
        catch { return null; }
    }

    /// One round trip over the app's pipe. null when nobody's listening (or a sandbox won't let us reach it).
    public static JsonObject? Ask(JsonObject req)
    {
        try
        {
            using var c = Asks.Dial(PipeName);
            var bytes = Encoding.UTF8.GetBytes(req.ToJsonString() + "\n");
            c.Write(bytes);
            c.Flush();
            var ms = new MemoryStream();
            var buf = new byte[4096];
            var task = Task.Run(() =>
            {
                int n;
                while ((n = c.Read(buf, 0, buf.Length)) > 0)
                {
                    ms.Write(buf, 0, n);
                    if (Array.IndexOf(buf, (byte)'\n', 0, n) >= 0) break;
                }
            });
            if (!task.Wait(TimeSpan.FromSeconds(20))) return Fail("Triage didn't answer in time");
            return JsonNode.Parse(Encoding.UTF8.GetString(ms.ToArray())) as JsonObject ?? Fail("Triage didn't answer");
        }
        catch (TimeoutException) { return null; }
        catch (IOException) { return null; }
        catch (UnauthorizedAccessException) { return null; }   // a sandbox in the way, or not our pipe: use the drop folder
        catch (Exception) { return null; }
    }
}
