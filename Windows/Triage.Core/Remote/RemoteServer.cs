using System.Collections.Concurrent;
using System.Net;
using System.Net.Sockets;

namespace Triage.Remote;

public enum RemoteMode { Off, View, Full }

/// ViewOnly: this phone may only look, even while Full control is on for the others (missing in older files: it follows the PC).
/// Os: "ios" or "android" when the phone said; Model: "iPhone · iOS 27.1", "Pixel 9 · Android 16".
public record RemoteDevice(string Id, string Name, double Paired, double? LastSeen, string? Os = null, string? Model = null, bool? ViewOnly = null)
{
    public bool IsAndroid => Os == "android";
}
public record RemoteEvent(double T, string Device, string Action);
/// Qr: a one-time 128-bit token and this connection's key fingerprint. The code and QR show only once Allowed.
public record PairingRequest(Guid Session, string Device, string Code, string Qr, bool Allowed = false);

/// Triage Remote for Windows: the same door the iPhone uses on a Mac.
/// Bonjour `_triage._tcp`, a WebSocket on TCP 52384, the same handshake, the same sealed messages.
public sealed class RemoteServer
{
    public static readonly RemoteServer Shared = new();
    public const string ServiceType = "_triage._tcp";
    public const int PreferredPort = 52384;

    public static string MacID
    {
        get
        {
            var s = Store.Str("remote.macID");
            if (!string.IsNullOrEmpty(s)) return s;
            s = Guid.NewGuid().ToString().ToUpperInvariant();
            Store.Set("remote.macID", s);
            return s;
        }
    }

    public static string ComputerName => Platform.ComputerName;

    /// True while a phone is watching live vitals, so the monitor keeps its foreground pace.
    public static volatile bool Watching;

    public bool Listening { get; private set; }
    public int Port { get; private set; }
    public string Status { get; private set; } = "Off";
    public List<RemoteDevice> Devices { get; private set; } = new();
    public Dictionary<Guid, string> Connected { get; } = new();
    public List<RemoteEvent> Log { get; private set; } = new();
    public PairingRequest? Pairing { get; private set; }
    public bool KeepAwake { get; private set; }
    public string? Watcher { get; private set; }
    /// Too many wrong codes: pairing stays off until someone turns it back on in Settings.
    public bool PairingBlocked => Store.Bool(BlockedKey);

    /// Copies for the UI thread: sessions and background work change the live lists.
    public List<RemoteDevice> DevicesSnapshot() { lock (gate) return Devices.ToList(); }
    public List<RemoteEvent> LogSnapshot() { lock (gate) return Log.ToList(); }
    public List<string> ConnectedNames() { lock (gate) return Connected.Values.ToList(); }

    /// Anything visible changed: status, devices, log, pairing.
    public event Action? Changed;
    public event Action<PairingRequest?>? PairingChanged;

    readonly ConcurrentDictionary<Guid, Session> sessions = new();
    TcpListener? listener;
    CancellationTokenSource? cts;
    readonly object gate = new();

    RemoteServer() { }

    public RemoteMode Mode
    {
        get => Store.Str("remote.mode") switch { "view" => RemoteMode.View, "full" => RemoteMode.Full, _ => RemoteMode.Off };
        set
        {
            var old = Mode;
            Store.Set("remote.mode", value.ToString().ToLowerInvariant());
            if (old != value)
            {
                Record("This PC", $"Remote access set to {Title(value)}");
                // down from Full control: a phone watching the screen loses it now, not when it next reconnects
                if (old == RemoteMode.Full) EndDesktop();
                Apply(); Cloud.CloudPresence.Shared.ExposureChanged();
            }
        }
    }

    /// What one phone may do: the PC's setting, or View only when this phone was limited.
    public RemoteMode Access(string? id)
    {
        var m = Mode;
        if (m != RemoteMode.Full || id == null) return m;
        lock (gate)
        {
            if (Devices.FirstOrDefault(d => d.Id == id) is { } d) return d.ViewOnly == true ? RemoteMode.View : m;
            // the list of phones was damaged and started again, so any limits in it are gone: a phone that isn't on the
            // new list may only look until it pairs again
            return File.Exists(Store.PathOf("remote-devices.json.damaged")) ? RemoteMode.View : m;
        }
    }

    /// Settings › Paired phones: View only or Full control for one phone. A connected phone is dropped so it
    /// reconnects (by itself) with the new access; anything it was doing on the screen stops now.
    public void SetViewOnly(RemoteDevice d, bool on)
    {
        lock (gate)
        {
            var i = Devices.FindIndex(x => x.Id == d.Id);
            if (i < 0 || (Devices[i].ViewOnly ?? false) == on) return;
            Devices[i] = Devices[i] with { ViewOnly = on };
            SaveDevices();
        }
        Record("This PC", on ? $"{d.Name} set to View only" : $"{d.Name} set to follow this PC's access");
        var mine = sessions.Values.Where(x => x.DeviceID == d.Id).ToList();
        if (on && mine.Any(x => x.Id == watchingSession)) EndDesktop();
        foreach (var s in mine) s.Close();          // no "bye": the phone keeps its key and comes straight back
        Changed?.Invoke();
    }

    /// Separate from iPhone access: only when this is on does Triage open router ports, listen for QUIC, accept
    /// connections from outside the home network, learn its public address (STUN) and publish itself to iCloud.
    public bool ReachAnywhere
    {
        get => Store.Bool("remote.reachAnywhere");
        set
        {
            var old = ReachAnywhere;
            Store.Set("remote.reachAnywhere", value);
            if (old == value) return;
            Record("This PC", value ? "Reach from anywhere: on" : "Reach from anywhere: off (home network only)");
            ApplyReach();
        }
    }

    /// iPhone access is on and reachable from outside the home network.
    public bool Exposed => Mode != RemoteMode.Off && ReachAnywhere;

    public static string Title(RemoteMode m) => m switch { RemoteMode.View => "View only", RemoteMode.Full => "Full control", _ => "Off" };
    public static string Raw(RemoteMode m) => m.ToString().ToLowerInvariant();

    // MARK: Full control times out

    /// Settings › Advanced › Security: Full control drops to View only after this many minutes with no phone connected
    /// (0 = never). Someone who gets hold of a phone later can look, not click.
    public static int FullControlIdleMinutes { get => (int)(Store.Dbl("remote.fullIdle", 0)); set => Store.Set("remote.fullIdle", (double)value); }
    double lastPhone = Time.Now;
    Timer? idleTimer;

    void CheckIdle()
    {
        var m = FullControlIdleMinutes;
        if (m <= 0 || Mode != RemoteMode.Full) return;
        lock (gate) if (Connected.Count > 0) { lastPhone = Time.Now; return; }
        if (Time.Now - lastPhone < m * 60) return;
        Mode = RemoteMode.View;
        Record("This PC", $"No phone for {Span(m)}: Full control switched to View only");
    }

    static string Span(int m) =>
        m % 1440 == 0 ? $"{m / 1440} day{(m == 1440 ? "" : "s")}" : m % 60 == 0 ? $"{m / 60} hour{(m == 60 ? "" : "s")}" : $"{m} minute{(m == 1 ? "" : "s")}";

    public void Start()
    {
        Devices = Store.Load<List<RemoteDevice>>("remote-devices.json") ?? new();
        Log = Store.Load<List<RemoteEvent>>("remote-log.json") ?? new();
        idleTimer ??= new Timer(_ => { try { CheckIdle(); } catch { } }, null, TimeSpan.FromMinutes(1), TimeSpan.FromMinutes(1));
        MigrateSecrets();
        // New setting: PCs already paired with a phone keep reaching it from anywhere; new installs start home-only.
        if (!Store.Has("remote.reachAnywhere"))
            Store.Set("remote.reachAnywhere", Mode != RemoteMode.Off && Devices.Count > 0);
        Apply();
        if (Store.Bool("remote.keepAwake")) SetKeepAwake(true, null);
        Cloud.CloudPresence.Shared.Start();
        SoundShare.Shared.PutBack();
        Cloud.Relay.Shared.Start();               // …and the Triage relay for phones without iCloud (Android)
        Cloud.Introducer.Shared.Start();          // the way in when none of the direct ones work (no iCloud needed)
        Monitor.Shared.Ticked += PushVitals;
        Theme.Changed += id => Each(s => s.Push("theme", new D { ["id"] = id }));
    }

    // MARK: Listener

    void Apply()
    {
        if (Mode != RemoteMode.Full) PocketTerminal.Shared.End();
        if (Mode == RemoteMode.Off) { Stop(); return; }
        if (listener != null) { Status = StatusLine; Changed?.Invoke(); return; }
        try
        {
            TcpListener Make(int port)
            {
                // IPv6 + IPv4 on one socket where the PC has IPv6; IPv4 only where it doesn't
                if (Socket.OSSupportsIPv6)
                {
                    try { var six = new TcpListener(IPAddress.IPv6Any, port); six.Server.DualMode = true; six.Start(); return six; }
                    catch (SocketException e) when (e.SocketErrorCode != SocketError.AddressAlreadyInUse) { }
                }
                var four = new TcpListener(IPAddress.Any, port);
                four.Start();
                return four;
            }
            TcpListener l;
            var fallback = false;
            try { l = Make(PreferredPort); }
            catch (SocketException) { l = Make(0); fallback = true; }
            listener = l;
            Port = ((IPEndPoint)l.LocalEndpoint).Port;
            cts = new CancellationTokenSource();
            Listening = true;
            Status = StatusLine;
            _ = AcceptLoop(l, cts.Token);
            Bonjour.Shared.Advertise(ComputerName, ServiceType, Port, new() { ["id"] = MacID, ["os"] = "windows" });
            if (Exposed) OpenDoors();
            if (Store.Bool("remote.keepAwake")) SetKeepAwake(true, null);      // stay reachable again once access is back on
            if (fallback) _ = ReclaimPort(l, Make);
        }
        catch (Exception e)
        {
            Status = $"Couldn't start: {e.Message}";
        }
        Changed?.Invoke();
    }

    internal void OpenDoors()
    {
        Cloud.QuicDoor.Shared.Start();
        Cloud.PortMap.Udp.Start(Cloud.Ports.Quic);
        Cloud.PortMap.Tcp.Start(Port > 0 ? Port : PreferredPort);
    }

    /// Router ports and the QUIC door: everything the internet could reach.
    static void CloseDoors()
    {
        Cloud.PortMap.Udp.Stop();
        Cloud.PortMap.Tcp.Stop();
        Cloud.QuicDoor.Shared.Stop();
    }

    /// "Reach from anywhere" flipped while iPhone access is on.
    void ApplyReach()
    {
        if (Exposed) { if (Listening) OpenDoors(); }
        else
        {
            CloseDoors();
            foreach (var s in sessions.Values.Where(x => x.FromOutside)) s.Reject("This PC only answers on its home network now");
        }
        Cloud.CloudPresence.Shared.ExposureChanged();
        Changed?.Invoke();
    }

    /// The usual port was taken when Triage started (most often the copy it's replacing during an update hasn't let go
    /// yet). Keep trying for a while and move back to it, so the firewall rule and the router door for 52384 match again.
    async Task ReclaimPort(TcpListener temp, Func<int, TcpListener> make)
    {
        for (var i = 0; i < 120; i++)                       // every 5 s for 10 minutes
        {
            await Task.Delay(5000);
            if (listener != temp) return;                    // stopped, or already moved
            TcpListener l;
            try { l = make(PreferredPort); } catch (SocketException) { continue; }
            var old = cts;
            listener = l;
            Port = PreferredPort;
            cts = new CancellationTokenSource();
            _ = AcceptLoop(l, cts.Token);
            try { temp.Stop(); } catch { }                    // connections already open stay open
            old?.Cancel();
            Bonjour.Shared.Advertise(ComputerName, ServiceType, Port, new() { ["id"] = MacID, ["os"] = "windows" });
            Cloud.PortMap.Tcp.Stop();
            if (Exposed) Cloud.PortMap.Tcp.Start(Port);
            Status = StatusLine;
            Changed?.Invoke();
            return;
        }
    }

    async Task AcceptLoop(TcpListener l, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            TcpClient c;
            try { c = await l.AcceptTcpClientAsync(ct); }
            catch { break; }
            if (c.Client.RemoteEndPoint is IPEndPoint rep && (Throttled(rep.Address) || (!Exposed && !Local(rep.Address)))) { try { c.Close(); } catch { } continue; }
            _ = Task.Run(async () =>
            {
                try
                {
                    var from = (c.Client.RemoteEndPoint as IPEndPoint)?.Address;
                    if (from?.IsIPv4MappedToIPv6 == true) from = from.MapToIPv4();
                    var outside = from != null && !Session.Lan(from);
                    WebSocketLink? link;
                    try { link = await WebSocketLink.Accept(c); }
                    catch (Exception e) { if (outside) Record("Internet", $"Door handshake from {from} failed: {e.Message}"); throw; }
                    if (link == null) { if (outside) Record("Internet", $"Door handshake from {from} didn't finish"); c.Close(); return; }
                    if (Mode == RemoteMode.Off || TooManyStrangers) { link.Close(); return; }
                    var s = new Session(link, this);
                    sessions[s.Id] = s;
                    s.Start();
                }
                catch { try { c.Close(); } catch { } }
            });
        }
    }

    readonly Dictionary<string, (DateTime start, int n)> attempts = new();

    /// Internet addresses get 12 tries a minute, home-network ones 30; past that they're dropped unanswered (slows any
    /// guessing to a crawl). Only this PC itself is never throttled.
    public bool Throttled(IPAddress a)
    {
        if (a.IsIPv4MappedToIPv6) a = a.MapToIPv4();
        if (IPAddress.IsLoopback(a)) return false;
        var limit = Session.Lan(a) ? 30 : 12;
        lock (attempts)
        {
            var k = a.ToString(); var now = DateTime.UtcNow;
            // forget addresses quiet for a minute (clearing them all at once let a sprayer start over)
            if (attempts.Count > 500) foreach (var old in attempts.Where(x => (now - x.Value.start).TotalSeconds >= 60).Select(x => x.Key).ToList()) attempts.Remove(old);
            if (attempts.Count > 2000) return true;
            var (start, n) = attempts.TryGetValue(k, out var v) && (now - v.start).TotalSeconds < 60 ? v : (now, 0);
            attempts[k] = (start, n + 1);
            return n + 1 > limit;
        }
    }

    /// The home network, this PC, or the user's own Tailscale network (100.64.0.0/10).
    public static bool Local(IPAddress a)
    {
        if (a.IsIPv4MappedToIPv6) a = a.MapToIPv4();
        if (Session.Lan(a)) return true;
        var b = a.GetAddressBytes();
        return b.Length == 4 && b[0] == 100 && b[1] >= 64 && b[1] <= 127;
    }

    /// At most 16 connections still saying hello at once: a crowd of strangers can't tie the PC up.
    bool TooManyStrangers => sessions.Values.Count(x => !x.Ready) >= 16;

    /// A phone arriving over the internet (QUIC + length-prefixed frames instead of WebSocket).
    public void AcceptFramed(IPhoneLink link)
    {
        if (!Exposed) { link.Close(); return; }
        if (link.Address is IPAddress fa && Throttled(fa)) { link.Close(); return; }
        if (TooManyStrangers) { link.Close(); return; }
        var s = new Session(link, this);
        sessions[s.Id] = s;
        s.Start();
    }

    string StatusLine
    {
        get
        {
            lock (gate) return Connected.Count == 0 ? $"Waiting for your iPhone on port {Port}" : string.Join(", ", Connected.Values.OrderBy(x => x)) + " connected";
        }
    }

    void Stop()
    {
        CloseDoors();       // remote access off: close the router doors too
        cts?.Cancel();
        try { listener?.Stop(); } catch { }
        listener = null;
        Bonjour.Shared.Stop();
        foreach (var s in sessions.Values) s.Close();
        sessions.Clear();
        Listening = false;
        lock (gate) Connected.Clear();
        EndPairing();
        var keep = Store.Bool("remote.keepAwake");
        SetKeepAwake(false, null);
        Store.Set("remote.keepAwake", keep);
        Watching = false;
        Status = "Off";
        Changed?.Invoke();
    }

    public void Dropped(Session s)
    {
        sessions.TryRemove(s.Id, out _);
        PhoneFiles.Shared.Gone(s);
        StopWatching(s);
        Desktop.Input.ReleaseHeld();          // a drag cut off by a dropped connection doesn't leave the button down
        if (s.ClipSync) ClipboardWatchChanged();
        Watching = sessions.Values.Any(x => x.Subscribed);
        string? name;
        lock (gate) { Connected.Remove(s.Id, out name); }
        lastPhone = Time.Now;
        if (name != null) Record(name, s.Link.Why is { Length: > 0 } why ? $"Disconnected · {why}" : "Disconnected");
        lock (pairGate) if (pairingSession == s.Id) pairingSession = null;
        if (Pairing?.Session == s.Id) EndPairing();
        if (Listening) Status = StatusLine;
        Changed?.Invoke();
    }

    public void Authenticated(Session s)
    {
        Cloud.CloudPresence.Shared.Warm();       // a phone is around: answer knocks quickly for a while
        Cloud.Relay.Shared.Warm();
        lock (gate)
        {
            Connected[s.Id] = s.DeviceName;
            lastPhone = Time.Now;
            var i = Devices.FindIndex(d => d.Id == s.DeviceID);
            if (i >= 0)
            {
                var old = Devices[i].Name;
                Devices[i] = Devices[i] with { LastSeen = Time.Now, Name = s.DeviceName, Os = s.DeviceOS ?? Devices[i].Os, Model = s.DeviceModel ?? Devices[i].Model };
                SaveDevices();
                // renamed on the phone: its earlier lines in the log take the new name too
                if (!string.IsNullOrEmpty(old) && old != s.DeviceName) Relabel(e => e.Device == old, s.DeviceName);
            }
            // knocks don't say who's knocking; the phone that gets in right after was the one
            var since = Time.Now - 90;
            Relabel(e => e.T >= since && e.Device is "Phone" or "iPhone" && e.Action.StartsWith("Opened a direct internet connection"), s.DeviceName);
        }
        Record(s.DeviceName, "Connected");
        Status = StatusLine;
        Changed?.Invoke();
    }

    // MARK: Pairing
    //
    // One phone pairs at a time, and only after the person at the PC clicks Allow. Wrong codes count across every
    // connection: 5 pause pairing for 10 minutes, 20 turn it off until it's turned back on in Settings.

    const string FailsKey = "remote.pairFails", PausedKey = "remote.pairPausedUntil", BlockedKey = "remote.pairBlocked";
    readonly object pairGate = new();
    Guid? pairingSession;
    readonly Dictionary<string, DateTime> lastAsk = new();

    /// null when this new phone may start pairing (and it's now the one pairing); otherwise why not.
    public string? ClaimPairing(Session s)
    {
        if (Store.Bool(BlockedKey)) return "Pairing is off on this PC after too many wrong codes. Turn it back on in Triage › Settings › Phone.";
        var left = Store.Dbl(PausedKey, 0) - Time.Now;
        if (left > 0) return $"Too many wrong codes. Pairing is paused on this PC for {(int)(left / 60) + 1} more minutes.";
        lock (pairGate)
        {
            if (pairingSession is Guid p && p != s.Id && sessions.ContainsKey(p)) return "Another device is pairing with this PC. Try again in a minute.";
            // one pairing request per address every 10 s, so nobody can keep popping the window up
            var from = s.Link.Address?.ToString() ?? "";
            if (!IPAddress.IsLoopback(s.Link.Address ?? IPAddress.Loopback) && lastAsk.TryGetValue(from, out var at) && (DateTime.UtcNow - at).TotalSeconds < 10)
                return "Wait a few seconds, then try pairing again.";
            if (lastAsk.Count > 200) lastAsk.Clear();
            lastAsk[from] = DateTime.UtcNow;
            pairingSession = s.Id;
        }
        return null;
    }

    /// The phone's way in: a 6-digit code and a 128-bit QR token, shown once the person at the PC allows it.
    public (string code, byte[] token) BeginPairing(Session s, string fingerprint)
    {
        var code = System.Security.Cryptography.RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
        var token = Crypto.Random(16);
        var t = Convert.ToBase64String(token).Replace('+', '-').Replace('/', '_').TrimEnd('=');
        Pairing = new PairingRequest(s.Id, s.DeviceName, code, $"triage://pair?t={t}&f={fingerprint}&m={MacID}");
        PairingChanged?.Invoke(Pairing);
        Changed?.Invoke();
        return (code, token);
    }

    /// The person clicked Allow: show the code and QR, and let the phone try.
    public void AllowPairing()
    {
        var p = Pairing;
        if (p == null || p.Allowed) return;
        Pairing = p with { Allowed = true };
        if (sessions.TryGetValue(p.Session, out var s)) s.PairingAllowed();
        PairingChanged?.Invoke(Pairing);
        Changed?.Invoke();
    }

    /// A wrong code or QR proof. Answers true when pairing just got paused or turned off.
    public bool PairingFailed()
    {
        int n;
        lock (pairGate) { n = (int)Store.Dbl(FailsKey, 0) + 1; Store.Set(FailsKey, n); }
        if (n >= 20)
        {
            Store.Set(BlockedKey, true);
            Record("This PC", $"Pairing turned off: {n} wrong codes. Turn it back on in Settings");
            return true;
        }
        if (n % 5 == 0)
        {
            Store.Set(PausedKey, Time.Now + 600);
            Record("This PC", $"Pairing paused for 10 minutes: {n} wrong codes");
            return true;
        }
        return false;
    }

    /// Settings › Phone: "Turn pairing back on".
    public void ResumePairing()
    {
        Store.Set(FailsKey, 0); Store.Set(PausedKey, 0); Store.Set(BlockedKey, false);
        Record("This PC", "Pairing turned back on");
    }

    public void EndPairing()
    {
        if (Pairing == null) return;
        Pairing = null;
        PairingChanged?.Invoke(null);
        Changed?.Invoke();
    }

    /// The person clicked "Not now" on the PC.
    public void CancelPairing()
    {
        var p = Pairing;
        if (p == null) return;
        EndPairing();
        if (sessions.TryGetValue(p.Session, out var s)) s.Reject("Pairing was cancelled on the PC");
    }

    /// False when Windows wouldn't keep the key: then nothing is paired (it used to look paired, and the phone was
    /// refused at its next connection).
    public bool StorePairing(string id, string name, byte[] secret)
    {
        if (!Secrets.Set(PairKey(id), secret))
        {
            Record(name, "Pairing failed: this PC couldn't save the key");
            EndPairing();
            return false;
        }
        lock (pairGate) { pairingSession = null; Store.Set(FailsKey, 0); }
        lock (gate)
        {
            var limit = Devices.FirstOrDefault(d => d.Id == id)?.ViewOnly;      // pairing again never lifts a limit you set
            Devices.RemoveAll(d => d.Id == id);
            var sess = sessions.Values.FirstOrDefault(x => x.DeviceID == id);
            Devices.Add(new RemoteDevice(id, name, Time.Now, Time.Now, sess?.DeviceOS, sess?.DeviceModel, limit));
            SaveDevices();
        }
        EndPairing();
        Record(name, "Paired");
        return true;
    }

    /// Pairing secrets live under their own prefix, apart from the license key, iCloud tokens and the like, and only for
    /// UUID-shaped phone ids.
    static string PairKey(string id) => "pair:" + id;
    public byte[]? Secret(string id) => Guid.TryParse(id, out _) ? Secrets.Get(PairKey(id)) : null;

    /// Older builds filed pairing secrets under the bare phone id: move them under "pair:" once.
    void MigrateSecrets()
    {
        foreach (var d in DevicesSnapshot())
        {
            if (Secrets.Get(d.Id) is not { } old) continue;
            if (Guid.TryParse(d.Id, out _) && Secrets.Get(PairKey(d.Id)) == null) Secrets.Set(PairKey(d.Id), old);
            Secrets.Delete(d.Id);
        }
    }

    public void Forget(RemoteDevice d)
    {
        Secrets.Delete(PairKey(d.Id));
        lock (gate) { Devices.RemoveAll(x => x.Id == d.Id); SaveDevices(); }
        TermAccess.Set(d.Id, false);
        Record(d.Name, "Forgotten on this PC");
        Cloud.Introducer.Shared.Rotate();      // the forgotten phone's card can't knock any more
        foreach (var s in sessions.Values.Where(x => x.DeviceID == d.Id)) s.Reject("This iPhone was removed on the PC");
        Changed?.Invoke();
    }

    // MARK: Remote desktop

    Guid? watchingSession;
    Timer? pointerTimer;
    (int x, int y) lastPointer = (-1, -1);
    readonly ScrollContext scrollContext = new();

    /// Another phone is already watching: its name. Only one screen stream at a time.
    public string? ScreenBusy(Session s)
    {
        if (watchingSession is not Guid id || id == s.Id || !sessions.TryGetValue(id, out var old)) return null;
        // the same phone on a new connection (Wi-Fi to cellular, a dropped link): its old one is stale, so the new one takes over
        if (old.DeviceID != null && old.DeviceID == s.DeviceID)
        {
            Record(s.DeviceName ?? "Phone", "Picked up remote desktop on its new connection");
            old.Close();
            return null;
        }
        return Watcher ?? "Another phone";
    }

    /// A phone has this PC's screen open.
    public bool ScreenWatched => watchingSession != null;
    public bool IsWatching(Session s) => watchingSession == s.Id;

    public void StartWatching(Session s)
    {
        var id = s.Id;
        if (SoundShare.Shared.Owner is { } had && had != id) SoundShare.Shared.Stop(had);      // the new phone asks for its own
        Platform.HoldDisplay(true);
        var screen = Desktop.Screen.Shared;
        screen.OnFrame = frame =>
        {
            if (!sessions.TryGetValue(id, out var ss) || ss.PushBinary(frame, screen.FrameSent)) return;
            // dropped: the link is backed up. The bitrate steps down; video asks for a keyframe (throttled in Screen)
            screen.FrameDropped();
            if (frame[0] == 0x56) screen.RequestKeyframe();
        };
        screen.OnAppGone = wid => { if (sessions.TryGetValue(id, out var gs)) gs.Push("appGone", new D { ["id"] = wid }); };
        screen.OnSealedFrame = sf => { if (sessions.TryGetValue(id, out var fs)) fs.Push("sframe", new D { ["b"] = sf }); };
        screen.OnPrompt = pr =>
        {
            if (!sessions.TryGetValue(id, out var ps)) return;
            if (pr == null) { ps.Push("prompt", new D { ["active"] = false }); return; }
            var what = pr.Kind == "secure" ? "Windows is asking for approval or a sign-in" : $"{pr.App} is running as administrator";
            ps.Push("prompt", new D
            {
                ["active"] = true, ["kind"] = pr.Kind, ["control"] = false, ["what"] = what,
                // the prompt helper is set up on this PC: a phone that scanned its code can answer (the phone decides)
                ["helper"] = pr.Kind == "secure" && SecureDesk.Available, ["pc"] = MacID,
                ["text"] = $"{what}. Windows only takes the real mouse and keyboard there, so answer it at the PC.",
            });
        };
        // nothing can be captured: say why over the black picture (the phones show it like a prompt banner)
        screen.OnTrouble = why =>
        {
            if (!sessions.TryGetValue(id, out var ts)) return;
            if (why == null) { if (PromptWatch.Current == null) ts.Push("prompt", new D { ["active"] = false }); return; }
            ts.Push("prompt", new D
            {
                ["active"] = true, ["kind"] = "capture", ["control"] = false, ["helper"] = false, ["pc"] = MacID,
                ["what"] = "The PC's screen can't be seen", ["text"] = why,
            });
        };
        pointerTimer?.Dispose();
        scrollContext.Reset();
        pointerTimer = new Timer(_ => FollowPointer(id), null, 0, 15);       // ~60 Hz: the phone draws the pointer from these
        if (watchingSession != id) Record(s.DeviceName, "Started remote desktop");
        watchingSession = id;
        Watcher = s.DeviceName;
        Changed?.Invoke();
    }

    /// While the phone watches, tell it where the pointer is (on the shown screen, 0…1).
    void FollowPointer(Guid id)
    {
        var p = Desktop.Input.Cursor();
        // what's under the pointer scrolls? (older phones ignore "ctx")
        scrollContext.Tick(p != lastPointer, p.x, p.y, c =>
        {
            if (sessions.TryGetValue(id, out var cs)) cs.Push("ctx", new D { ["scrollable"] = c.Scrollable, ["app"] = c.App, ["browser"] = c.Browser });
        });
        if (p == lastPointer) return;
        lastPointer = p;
        if (Desktop.Screen.Shared.App is { } a)          // App mode: on the window's picture
        {
            if (Desktop.AppFit.Unmap(p.x, p.y, a.Crop, a.OutW, a.OutH) is { } n && sessions.TryGetValue(id, out var cs2))
                cs2.Push("cursor", new D { ["x"] = n.x, ["y"] = n.y });
            return;
        }
        var d = Desktop.Screen.Shared.Bounds;
        if (d.W <= 0 || p.x < d.X || p.y < d.Y || p.x >= d.X + d.W || p.y >= d.Y + d.H) return;
        if (sessions.TryGetValue(id, out var s))
            s.Push("cursor", new D { ["x"] = (p.x - d.X) / (double)d.W, ["y"] = (p.y - d.Y) / (double)d.H });
    }

    public void StopWatching(Session s)
    {
        if (s.AppWatch) { s.AppWatch = false; AppWatchChanged(null); }
        if (watchingSession != s.Id) return;
        SoundShare.Shared.Stop(null);
        pointerTimer?.Dispose(); pointerTimer = null;
        Desktop.AppWindows.Restore();
        Desktop.Screen.Shared.OnFrame = null;
        Desktop.Screen.Shared.Stop();
        Platform.HoldDisplay(false);
        watchingSession = null;
        Watcher = null;
        Record(s.DeviceName, "Ended remote desktop");
        Changed?.Invoke();
    }

    /// The person at the PC pulled the plug on the phone's remote session.
    public void EndDesktop()
    {
        if (watchingSession is not Guid id) return;
        SoundShare.Shared.Stop(null);
        pointerTimer?.Dispose(); pointerTimer = null;
        Desktop.AppWindows.Restore();
        Desktop.Screen.Shared.OnFrame = null;
        Desktop.Screen.Shared.Stop();
        Platform.HoldDisplay(false);
        Record(Watcher ?? "iPhone", "Remote desktop stopped from the PC");
        watchingSession = null;
        Watcher = null;
        if (sessions.TryGetValue(id, out var s)) s.Push("desktopEnded", new D());
        Changed?.Invoke();
    }

    // MARK: App mode's window list

    Timer? appTimer;
    string appSig = "";
    readonly object appGate = new();

    /// A phone opened or closed App mode's switcher: while any phone watches, look at the open windows once a
    /// second and push "windows" when one opens, closes or is retitled. `sig`: what the phone was just sent.
    public void AppWatchChanged(string? sig)
    {
        lock (appGate)
        {
            if (sig != null) appSig = sig;
            var any = sessions.Values.Any(x => x.AppWatch);
            if (any && appTimer == null) appTimer = new Timer(_ => PollWindows(), null, 1000, 1000);
            else if (!any) { appTimer?.Dispose(); appTimer = null; }
        }
    }

    void PollWindows()
    {
        try
        {
            var wins = Desktop.AppWindows.List();
            var sig = Desktop.AppWindows.Signature(wins);
            lock (appGate) { if (sig == appSig) return; appSig = sig; }
            var body = Desktop.AppWindows.Wire(wins);
            foreach (var s in sessions.Values.Where(x => x.AppWatch)) s.Push("windows", body);
        }
        catch { }
    }

    // MARK: Clipboard sync

    Timer? clipTimer;
    string? lastClip;

    public void ClipboardWatchChanged()
    {
        var any = sessions.Values.Any(s => s.ClipSync);
        if (any && clipTimer == null)
        {
            lastClip = Platform.ClipboardText();
            clipTimer = new Timer(_ => PollClipboard(), null, 400, 400);
        }
        else if (!any) { clipTimer?.Dispose(); clipTimer = null; }
    }

    public void NoteOwnClipboardChange(string text) => lastClip = text;

    void PollClipboard()
    {
        var t = Platform.ClipboardText();
        if (t == null || t == lastClip) return;
        lastClip = t;
        if (t.Length == 0 || t.Length >= 200_000) return;
        if (Platform.ClipboardIsPrivate()) return;           // password managers' copies stay on the PC
        foreach (var s in sessions.Values.Where(x => x.ClipSync)) s.Push("clipboard", new D { ["text"] = t });
    }

    // MARK: Live vitals

    void PushVitals()
    {
        if (!Listening || !Watching) return;
        var v = RemoteApi.Vitals();
        foreach (var s in sessions.Values.Where(x => x.Subscribed)) s.Push("vitals", v);
    }

    /// "Your AI needs you": hand the alert to every phone that's connected right now. Answers how many got it.
    public int PushAlert(D body)
    {
        if (!Listening) return 0;
        var live = sessions.Values.Where(s => s.Ready && s.Subscribed).ToList();
        foreach (var s in live)
        {
            if (!body.ContainsKey("ask") || Access(s.DeviceID) == RemoteMode.Full) { s.Push("alert", body); continue; }
            var less = new D(); foreach (var (k, v) in body) if (k != "ask") less[k] = v;      // View only: told, but can't answer
            s.Push("alert", less);
        }
        return live.Count;
    }

    /// An answered question comes off every phone that's connected.
    public void PushAlertGone(string id)
    {
        foreach (var s in sessions.Values.Where(s => s.Ready && s.Subscribed)) s.Push("alertGone", new D { ["id"] = id });
    }

    /// Is there a paired phone that's allowed to do more than look?
    public bool CanControl { get { lock (gate) return Mode == RemoteMode.Full && Devices.Any(d => d.ViewOnly != true); } }

    public void SubscriptionChanged() => Watching = sessions.Values.Any(s => s.Subscribed);

    void Each(Action<Session> f) { foreach (var s in sessions.Values) f(s); }

    // MARK: Keep awake

    /// Survives restarts and app updates: the PC stays awake until someone turns it off.
    public void SetKeepAwake(bool on, string? device)
    {
        Store.Set("remote.keepAwake", on);
        if (on && Mode == RemoteMode.Off) return;          // remembered; applies when iPhone access is turned on
        if (on == KeepAwake) return;
        KeepAwake = Platform.KeepSystemAwake(on);
        if (device != null) Record(device, on ? "Stay reachable: on (the PC won't sleep)" : "Stay reachable: off (the PC can sleep)");
        Changed?.Invoke();
    }

    // MARK: Activity log

    public void Record(string device, string action)
    {
        Tally.Shared?.Log(device, action, Time.Now);
        lock (gate)
        {
            // the same line again within a minute (internet scanners knocking, say) counts up instead of pushing
            // real phone actions out of the 300 kept
            var head = Log.Count > 0 ? Log[0] : null;
            var m = head == null ? null : System.Text.RegularExpressions.Regex.Match(head.Action, @"^(.*) \(×(\d+)\)$");
            var baseText = m is { Success: true } ? m.Groups[1].Value : head?.Action;
            if (head != null && head.Device == device && baseText == action && Time.Now - head.T < 60)
                Log[0] = head with { T = Time.Now, Action = $"{action} (×{(m is { Success: true } ? int.Parse(m.Groups[2].Value) : 1) + 1})" };
            else Log.Insert(0, new RemoteEvent(Time.Now, device, action));
            if (Log.Count > 300) Log.RemoveRange(300, Log.Count - 300);
            SaveLogSoon();
        }
        Changed?.Invoke();
    }

    /// The log file is written at most every 2 seconds: a burst of attempts is one disk write, not hundreds.
    int logSavePending;
    void SaveLogSoon()
    {
        if (Interlocked.Exchange(ref logSavePending, 1) == 1) return;
        _ = Task.Delay(2000).ContinueWith(_ =>
        {
            Interlocked.Exchange(ref logSavePending, 0);
            lock (gate) Store.Save("remote-log.json", Log);
        });
    }

    void Relabel(Func<RemoteEvent, bool> which, string name)    // under gate
    {
        var changed = false;
        for (var i = 0; i < Log.Count; i++)
            if (which(Log[i])) { Log[i] = Log[i] with { Device = name }; changed = true; }
        if (changed) Store.Save("remote-log.json", Log);
    }

    public void ClearLog()
    {
        lock (gate) { Log.Clear(); Store.Save("remote-log.json", Log); }
        Changed?.Invoke();
    }

    void SaveDevices() => Store.Save("remote-devices.json", Devices);
}
