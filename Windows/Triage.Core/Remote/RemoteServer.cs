using System.Collections.Concurrent;
using System.Net;
using System.Net.Sockets;

namespace Triage.Remote;

public enum RemoteMode { Off, View, Full }

public record RemoteDevice(string Id, string Name, double Paired, double? LastSeen);
public record RemoteEvent(double T, string Device, string Action);
public record PairingRequest(Guid Session, string Device, string Code);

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
            if (old != value) { Record("This PC", $"Remote access set to {Title(value)}"); Apply(); }
        }
    }

    public static string Title(RemoteMode m) => m switch { RemoteMode.View => "View only", RemoteMode.Full => "Full control", _ => "Off" };
    public static string Raw(RemoteMode m) => m.ToString().ToLowerInvariant();

    public void Start()
    {
        Devices = Store.Load<List<RemoteDevice>>("remote-devices.json") ?? new();
        Log = Store.Load<List<RemoteEvent>>("remote-log.json") ?? new();
        Apply();
        if (Store.Bool("remote.keepAwake")) SetKeepAwake(true, null);
        Cloud.CloudPresence.Shared.Start();
        Cloud.Introducer.Shared.Start();          // the way in when none of the direct ones work (no iCloud needed)
        Monitor.Shared.Ticked += PushVitals;
        Theme.Changed += id => Each(s => s.Push("theme", new D { ["id"] = id }));
    }

    // MARK: Listener

    void Apply()
    {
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
            Cloud.QuicDoor.Shared.Start();
            Cloud.PortMap.Udp.Start(Cloud.Ports.Quic);
            Cloud.PortMap.Tcp.Start(Port);
            if (Store.Bool("remote.keepAwake")) SetKeepAwake(true, null);      // stay reachable again once access is back on
            if (fallback) _ = ReclaimPort(l, Make);
        }
        catch (Exception e)
        {
            Status = $"Couldn't start: {e.Message}";
        }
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
            Cloud.PortMap.Tcp.Start(Port);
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
            if (c.Client.RemoteEndPoint is IPEndPoint rep && Throttled(rep.Address)) { try { c.Close(); } catch { } continue; }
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
                    if (Mode == RemoteMode.Off) { link.Close(); return; }
                    var s = new Session(link, this);
                    sessions[s.Id] = s;
                    s.Start();
                }
                catch { try { c.Close(); } catch { } }
            });
        }
    }

    readonly Dictionary<string, (DateTime start, int n)> attempts = new();

    /// Internet addresses get 12 tries a minute; past that they're dropped unanswered (slows any guessing to a crawl).
    /// The home network is never throttled.
    public bool Throttled(IPAddress a)
    {
        if (a.IsIPv4MappedToIPv6) a = a.MapToIPv4();
        if (Session.Lan(a)) return false;
        lock (attempts)
        {
            var k = a.ToString(); var now = DateTime.UtcNow;
            if (attempts.Count > 500) attempts.Clear();
            var (start, n) = attempts.TryGetValue(k, out var v) && (now - v.start).TotalSeconds < 60 ? v : (now, 0);
            attempts[k] = (start, n + 1);
            return n + 1 > 12;
        }
    }

    /// A phone arriving over the internet (QUIC + length-prefixed frames instead of WebSocket).
    public void AcceptFramed(IPhoneLink link)
    {
        if (Mode == RemoteMode.Off) { link.Close(); return; }
        if (link.Address is IPAddress fa && Throttled(fa)) { link.Close(); return; }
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
        // remote access off: close the router doors too
        Cloud.PortMap.Udp.Stop();
        Cloud.PortMap.Tcp.Stop();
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
        StopWatching(s);
        if (s.ClipSync) ClipboardWatchChanged();
        Watching = sessions.Values.Any(x => x.Subscribed);
        string? name;
        lock (gate) { Connected.Remove(s.Id, out name); }
        if (name != null) Record(name, "Disconnected");
        if (Pairing?.Session == s.Id) EndPairing();
        if (Listening) Status = StatusLine;
        Changed?.Invoke();
    }

    public void Authenticated(Session s)
    {
        lock (gate) Connected[s.Id] = s.DeviceName;
        var i = Devices.FindIndex(d => d.Id == s.DeviceID);
        if (i >= 0) { Devices[i] = Devices[i] with { LastSeen = Time.Now, Name = s.DeviceName }; SaveDevices(); }
        Record(s.DeviceName, "Connected");
        Status = StatusLine;
        Changed?.Invoke();
    }

    // MARK: Pairing

    public string BeginPairing(Session s)
    {
        var code = System.Security.Cryptography.RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
        Pairing = new PairingRequest(s.Id, s.DeviceName, code);
        PairingChanged?.Invoke(Pairing);
        Changed?.Invoke();
        return code;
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

    public void StorePairing(string id, string name, byte[] secret)
    {
        Secrets.Set(id, secret);
        Devices.RemoveAll(d => d.Id == id);
        Devices.Add(new RemoteDevice(id, name, Time.Now, Time.Now));
        SaveDevices();
        EndPairing();
        Record(name, "Paired");
    }

    public byte[]? Secret(string id) => Secrets.Get(id);

    public void Forget(RemoteDevice d)
    {
        Secrets.Delete(d.Id);
        Devices.RemoveAll(x => x.Id == d.Id);
        SaveDevices();
        Record(d.Name, "Forgotten on this PC");
        foreach (var s in sessions.Values.Where(x => x.DeviceID == d.Id)) s.Reject("This iPhone was removed on the PC");
        Changed?.Invoke();
    }

    // MARK: Remote desktop

    Guid? watchingSession;
    Timer? pointerTimer;
    (int x, int y) lastPointer = (-1, -1);

    public void StartWatching(Session s)
    {
        var id = s.Id;
        Platform.HoldDisplay(true);
        Desktop.Screen.Shared.OnFrame = frame =>
        {
            if (sessions.TryGetValue(id, out var ss) && !ss.PushBinary(frame) && frame[0] == 0x56) Desktop.Screen.Shared.RequestKeyframe();
        };
        pointerTimer?.Dispose();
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
        if (p == lastPointer) return;
        lastPointer = p;
        var d = Desktop.Screen.Shared.Bounds;
        if (d.W <= 0 || p.x < d.X || p.y < d.Y || p.x >= d.X + d.W || p.y >= d.Y + d.H) return;
        if (sessions.TryGetValue(id, out var s))
            s.Push("cursor", new D { ["x"] = (p.x - d.X) / (double)d.W, ["y"] = (p.y - d.Y) / (double)d.H });
    }

    public void StopWatching(Session s)
    {
        if (watchingSession != s.Id) return;
        pointerTimer?.Dispose(); pointerTimer = null;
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
        pointerTimer?.Dispose(); pointerTimer = null;
        Desktop.Screen.Shared.OnFrame = null;
        Desktop.Screen.Shared.Stop();
        Platform.HoldDisplay(false);
        Record(Watcher ?? "iPhone", "Remote desktop stopped from the PC");
        watchingSession = null;
        Watcher = null;
        if (sessions.TryGetValue(id, out var s)) s.Push("desktopEnded", new D());
        Changed?.Invoke();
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
        foreach (var s in live) s.Push("alert", body);
        return live.Count;
    }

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
        lock (gate)
        {
            Log.Insert(0, new RemoteEvent(Time.Now, device, action));
            if (Log.Count > 300) Log.RemoveRange(300, Log.Count - 300);
            Store.Save("remote-log.json", Log);
        }
        Changed?.Invoke();
    }

    void SaveDevices() => Store.Save("remote-devices.json", Devices);
}
