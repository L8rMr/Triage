using System.Net;
using System.Text.Json.Nodes;

namespace Triage.Remote;

/// One phone connection. Handshake in plain JSON (hello ⇄ hello → pair | auth | cloudPair), then every message is
/// ChaChaPoly-sealed with a key fresh for this connection (P-256 ECDH, HKDF salted with the pairing secret + our nonce).
public sealed class Session
{
    public Guid Id { get; } = Guid.NewGuid();
    public readonly IPhoneLink Link;
    readonly RemoteServer server;

    public string? DeviceID;
    public string DeviceName = "iPhone";
    public string? DeviceOS, DeviceModel;
    public volatile bool Subscribed;
    public volatile bool ClipSync;
    /// Pocket Terminal, unlocked by the phone's own key.
    public readonly TermGate Term = new();
    /// App mode's switcher is open: push "windows" when they change.
    public volatile bool AppWatch;
    public bool Framed => Link.Framed;
    /// The handshake is done: sealed messages can go out.
    public bool Ready => key != null && !closed;

    readonly EphemeralKey eph = new();
    byte[]? clientPub;
    readonly byte[] nonce = Crypto.Random(32);
    byte[]? key;
    string? code;
    byte[]? pairToken;
    /// A typed-code exchange answered and not yet confirmed by the phone (a new try while one is open = a wrong code).
    byte[]? pakeIsk;
    volatile bool pairAllowed;
    int attempts;
    long lastSeq;
    volatile bool closed;
    bool cloudCandidate;
    /// Pair from anywhere: the open invite this unknown phone named in its hello (Settings › Phone › Pair from anywhere).
    byte[]? inviteToken;
    string? internetPeer;
    readonly CancellationTokenSource cts = new();

    // screen frames in flight (drop instead of queueing lag)
    int framesInFlight;
    DateTime lastFrameOut;      // the last frame that finished sending (or when sending started after a quiet spell)
    int unfinished;             // frames handed to the link that haven't finished sending
    bool notedStuck;
    readonly List<DateTime> sentAt = new();
    bool needKey;
    readonly object frameGate = new();

    public Session(IPhoneLink link, RemoteServer server)
    {
        Link = link;
        this.server = server;
    }

    public bool Remote => Link.Address is IPAddress a && !Lan(a);
    /// Came from outside the home network (QUIC, or a public address; Tailscale counts as home).
    public bool FromOutside => Framed || (Link.Address is IPAddress a && !RemoteServer.Local(a));
    /// Uploads this connection started: opaque id → the file it created. Later chunks name the id, never a path.
    public readonly System.Collections.Concurrent.ConcurrentDictionary<string, string> Uploads = new();

    /// The person at the PC clicked Allow on the pairing window.
    public void PairingAllowed()
    {
        if (key != null) return;
        pairAllowed = true;
        SendPlain(new D { ["t"] = "pairing", ["state"] = "allowed" });     // older phones ignore it
    }

    public static bool Lan(IPAddress a)
    {
        if (IPAddress.IsLoopback(a)) return true;
        // a phone at home with a public IPv6 address shares this PC's /64: still the home network
        if (a.AddressFamily == System.Net.Sockets.AddressFamily.InterNetworkV6 && !a.IsIPv4MappedToIPv6)
        {
            var b = a.GetAddressBytes();
            foreach (var mine in Cloud.Reach.PublicV6())
                if (IPAddress.TryParse(mine, out var m) && m.GetAddressBytes().Take(8).SequenceEqual(b.Take(8))) return true;
        }
        var s = a.ToString().Split('%')[0];
        if (s.StartsWith("100.")) return false;            // Tailscale / carrier NAT
        if (s.StartsWith("192.168.") || s.StartsWith("10.") || s.StartsWith("169.254.") || s.StartsWith("fe80") || s.StartsWith("fd")) return true;
        if (s.StartsWith("172."))
        {
            var p = s.Split('.');
            if (p.Length > 1 && int.TryParse(p[1], out var b) && b >= 16 && b <= 31) return true;
        }
        return false;
    }

    /// The phone reached us on the local network (so turning Wi-Fi off would cut it off).
    public bool OverLAN => !Framed && Link.Address is IPAddress a && Lan(a);

    public void Start()
    {
        var peer = Link.Peer;
        if (Framed || Remote) internetPeer = peer;
        if (Framed) server.Record("Internet", $"Connection attempt from {peer}");
        else if (Remote) server.Record("Internet", $"TCP connection from {peer}");
        _ = Task.Run(ReceiveLoop);
        // anyone who hasn't finished the handshake in two minutes goes away
        _ = Task.Delay(TimeSpan.FromMinutes(2)).ContinueWith(_ => { if (key == null) Close(); });
    }

    async Task ReceiveLoop()
    {
        while (!closed)
        {
            var d = await Link.ReceiveAsync(cts.Token);
            if (d == null) { Close(); return; }
            if (d.Length == 0) continue;
            try { Handle(d); } catch (Exception e) { Reject("Couldn't read that: " + e.Message); }
        }
    }

    public void Close()
    {
        if (closed) return;
        closed = true;
        try { cts.Cancel(); } catch { }
        Link.Close();
        server.Dropped(this);
    }

    const string NoKey = "This PC couldn't save the pairing key, so nothing was paired. Check that the disk isn't full, then try again.";

    public void Reject(string why)
    {
        if (internetPeer != null) server.Record("Internet", $"Refused {internetPeer}: {why}");
        if (key != null) Push("bye", new D { ["reason"] = why }); else SendPlain(new D { ["t"] = "error", ["error"] = why });
        _ = Task.Delay(300).ContinueWith(_ => Close());
    }

    // MARK: Sending

    void SendPlain(D o) => _ = Link.SendAsync(Json.Bytes(o));

    public void SendSecure(D o)
    {
        var k = key;
        if (k == null || closed) return;
        _ = Link.SendAsync(Crypto.Seal(k, Json.Bytes(o)));
    }

    public void Push(string type, D body) => SendSecure(new D { ["t"] = type, ["body"] = body });

    int soundOut;
    /// Sound goes beside the picture and never waits for it. A link that's 200 ms behind drops sound instead of piling it up.
    public void PushSound(byte[] packet)
    {
        var k = key;
        if (k == null || closed || Volatile.Read(ref soundOut) >= 10) return;
        Interlocked.Increment(ref soundOut);
        _ = Link.SendAsync(Crypto.Seal(k, packet)).ContinueWith(_ => Interlocked.Decrement(ref soundOut));
    }

    /// Screen frames: sealed raw bytes, a few in flight at most, so a slow moment drops frames instead of building lag.
    /// Returns false when the frame was dropped: video then needs a fresh keyframe. `sent` hears how long the send took (ms).
    public bool PushBinary(byte[] payload, Action<double>? sent = null)
    {
        var k = key;
        if (k == null || closed) return false;
        var video = payload[0] == 0x56;
        var isKey = video && payload.Length > 2 && payload[2] == 1;
        lock (frameGate)
        {
            var now = DateTime.UtcNow;
            sentAt.RemoveAll(t => (now - t).TotalSeconds > 1.0);
            framesInFlight = Math.Min(framesInFlight, sentAt.Count);
            if (video && needKey && !isKey) return true;
            var limit = video ? (isKey ? 8 : 4) : 2;
            if (framesInFlight >= limit)
            {
                if (video) needKey = true;
                Stuck(now);
                return false;
            }
            Stuck(now);
            if (unfinished++ == 0) lastFrameOut = now;
            if (isKey) needKey = false;
            framesInFlight++;
            sentAt.Add(now);
        }
        var box = Crypto.Seal(k, payload);
        var started = System.Diagnostics.Stopwatch.GetTimestamp();
        _ = Link.SendAsync(box).ContinueWith(_ =>
        {
            sent?.Invoke(System.Diagnostics.Stopwatch.GetElapsedTime(started).TotalMilliseconds);
            lock (frameGate)
            {
                lastFrameOut = DateTime.UtcNow;
                unfinished = Math.Max(0, unfinished - 1);
                if (notedStuck) { notedStuck = false; server.Record(DeviceName, "Screen frames are getting through again"); }
                framesInFlight = Math.Max(0, framesInFlight - 1);
                if (sentAt.Count > 0) sentAt.RemoveAt(0);
            }
        });
        return true;
    }

    /// Frames are going out but none has finished sending for 5 s: the link to this phone isn't carrying them. Said once.
    void Stuck(DateTime now)        // under frameGate
    {
        if (unfinished == 0 || notedStuck || (now - lastFrameOut).TotalSeconds <= 5) return;
        notedStuck = true;
        server.Record(DeviceName, "Screen frames aren't getting through (the connection is too slow, or large packets are blocked)");
    }

    // MARK: Handshake

    /// Pair from anywhere: the code made in Settings stands in for the 6-digit one, its proof bound to both keys.
    void PairInvited(byte[]? proof)
    {
        if (inviteToken is not { } token || DeviceID == null || clientPub == null || proof == null) { Reject("Not pairing"); return; }
        if (!Crypto.HmacValid(token, Transcript("pairinvite"), proof))
        {
            Cloud.Relay.Shared.InviteFailed();
            server.PairingFailed();
            server.Record(DeviceName, "Pairing from anywhere failed: wrong code");
            Reject("That code didn't match. Make a new one on the PC.");
            return;
        }
        var secret = Crypto.Hkdf(eph.Shared(clientPub), token, "triage-pair-v1");
        Cloud.Relay.Shared.InviteUsed();
        inviteToken = null;
        if (!server.StorePairing(DeviceID, DeviceName, secret)) { Reject(NoKey); return; }
        server.Record(DeviceName, "Paired from anywhere with a code");
        Unlock(secret);
        SendSecure(new D { ["t"] = "ready", ["body"] = RemoteApi.Hello(server.Access(DeviceID)) });
        server.Authenticated(this);
    }

    byte[] Transcript(string label) => Crypto.Cat(Crypto.Utf8(label), clientPub ?? Array.Empty<byte>(), eph.PublicRaw, nonce);

    void Handle(byte[] data)
    {
        if (key != null) { HandleSecure(data); return; }
        var o = Json.Parse(data);
        var t = o.Str("t");
        if (o == null || t == null) { Reject("Unreadable message"); return; }
        switch (t)
        {
            case "hello":
            {
                if (server.Mode == RemoteMode.Off) { Reject("Remote access is off on this PC"); return; }
                var id = o.Str("id");
                var pubB64 = o.Str("pub");
                byte[]? pub = null;
                try { if (pubB64 != null) pub = Convert.FromBase64String(pubB64); } catch { }
                // phones name themselves with a UUID; anything else could collide with this PC's other secrets ("license.key")
                if (string.IsNullOrEmpty(id) || !Guid.TryParse(id, out _) || pub == null || pub.Length != 64) { Reject("Bad hello"); return; }
                DeviceID = id;
                var name = o.Str("name") ?? "iPhone";
                DeviceName = name.Length > 60 ? name[..60] : name;
                DeviceOS = o.Str("os") is "ios" or "android" ? o.Str("os") : null;
                DeviceModel = o.Str("model") is { Length: > 0 } m ? (m.Length > 60 ? m[..60] : m) : null;
                clientPub = pub;
                var known = server.Secret(id) != null;
                // newer iPhones send salted hashes of the iCloud computers they know (not the ids themselves)
                var sameCloud = o.Strs("cloud").Contains(RemoteServer.MacID) || CloudHashed(o);
                // a phone holding this PC's pair-from-anywhere code (no iCloud: Android) is expected from the internet
                var invited = known ? null : Cloud.Relay.Shared.InviteToken(o.Str("invite"));
                if (internetPeer != null) server.Record("Internet", $"Hello from {DeviceName} at {internetPeer} ({(known ? "paired" : "not paired")})");
                // From the internet, a phone this PC has never paired gets nothing back, not even our name:
                // to a scanner the port looks dead. (Pairing happens only on the home network anyway.)
                if (!known && !OverLAN && !sameCloud && invited == null)
                {
                    server.Record("Internet", $"Ignored an unknown device from {internetPeer}");
                    Close(); return;
                }
                // one new phone at a time, and none while pairing is paused after wrong codes
                if (!known && !sameCloud && server.ClaimPairing(this) is string why)
                {
                    server.Record(DeviceName, "Pairing refused: " + why);
                    Reject(why); return;
                }
                SendPlain(new D
                {
                    ["t"] = "hello", ["v"] = 1, ["name"] = RemoteServer.ComputerName, ["macID"] = RemoteServer.MacID,
                    ["pub"] = Convert.ToBase64String(eph.PublicRaw), ["nonce"] = Convert.ToBase64String(nonce),
                    ["paired"] = known, ["mode"] = RemoteServer.Raw(server.Access(DeviceID)), ["platform"] = "windows", ["pake"] = 1,
                });
                // Same iCloud account? The phone read our pairing key from the private database: no code needed.
                cloudCandidate = !known && sameCloud;
                inviteToken = cloudCandidate ? null : invited;
                if (!known && !cloudCandidate && inviteToken == null)
                {
                    // A new phone pairs with a code only on the same network: nobody on the internet can pop the code up.
                    if (!OverLAN) { Reject("Pair on the same Wi-Fi first (or sign the phone into the same iCloud account)"); return; }
                    var fp = Convert.ToHexString(Crypto.Sha256(eph.PublicRaw)[..8]).ToLowerInvariant();
                    (code, pairToken) = server.BeginPairing(this, fp);
                }
                break;
            }
            case "repair":
            {
                // A phone this PC knows, that forgot its key (Forget on the phone): pair it again, by the same rules as a
                // new phone (same Wi-Fi, Allow on the PC, then the code). The old key stays until the new pairing replaces it.
                if (DeviceID == null || code != null || inviteToken != null) break;
                if (!OverLAN) { Reject("Pair on the same Wi-Fi first"); return; }
                if (server.ClaimPairing(this) is string why) { server.Record(DeviceName, "Pairing refused: " + why); Reject(why); return; }
                server.Record(DeviceName, "Asked to pair again (forgotten on the phone)");
                var fp = Convert.ToHexString(Crypto.Sha256(eph.PublicRaw)[..8]).ToLowerInvariant();
                (code, pairToken) = server.BeginPairing(this, fp);
                break;
            }
            case "auth":
            {
                var secret = DeviceID == null ? null : server.Secret(DeviceID);
                var mac = B64(o.Str("mac"));
                if (secret == null || mac == null || !Crypto.HmacValid(secret, Transcript("auth"), mac))
                {
                    Reject("This iPhone isn't paired with this PC any more"); return;
                }
                Unlock(secret);
                SendSecure(new D { ["t"] = "ready", ["body"] = RemoteApi.Hello(server.Access(DeviceID)) });
                server.Authenticated(this);
                break;
            }
            case "cloudPair":
            {
                var proof = B64(o.Str("proof"));
                if (!cloudCandidate || DeviceID == null || clientPub == null || proof == null) { Reject("Not pairing"); return; }
                var cloud = Cloud.CloudPresence.CloudSecret;
                if (!Crypto.HmacValid(cloud, Transcript("cloudpair"), proof)) { Reject("This iPhone isn't on the same iCloud account"); return; }
                var secret = Crypto.Hkdf(eph.Shared(clientPub), cloud, "triage-pair-v1");
                if (!server.StorePairing(DeviceID, DeviceName, secret)) { Reject(NoKey); return; }
                server.Record(DeviceName, "Paired through iCloud");
                Unlock(secret);
                SendSecure(new D { ["t"] = "ready", ["body"] = RemoteApi.Hello(server.Access(DeviceID)) });
                server.Authenticated(this);
                break;
            }
            case "pair":
            {
                if (o.Str("name") is { Length: > 0 } pn) DeviceName = pn.Trim().Length > 40 ? pn.Trim()[..40] : pn.Trim();
                var proof = B64(o.Str("proof"));
                if (o.Bool("invite") == true) { PairInvited(proof); return; }
                if (B64(o.Str("pake")) is { } yPhone) { PairTyped(yPhone); return; }
                if (code == null || pairToken == null || DeviceID == null || clientPub == null || proof == null) { Reject("Not pairing"); return; }
                // scanned QR: the 128-bit token keys the proof (nothing to guess or crack); typed: the 6-digit code
                var qr = o.Bool("qr") == true;
                // a typed code as a plain proof could be cracked offline by someone in the middle: only the PAKE now
                if (!qr) { Reject("Update Triage on this phone to pair with a typed code, or scan the QR code on the PC."); return; }
                var k = qr ? pairToken : Crypto.Sha256(Crypto.Utf8(code));
                // before Allow there's no code on screen to guess: say so, and count nothing (else anyone on the
                // network could run up the lockout without the person at the PC ever seeing a request)
                if (!pairAllowed) { SendPlain(new D { ["t"] = "error", ["error"] = "Click Allow on the PC first", ["retry"] = true }); return; }
                if (!Crypto.HmacValid(k, Transcript(qr ? "pairqr" : "pair"), proof))
                {
                    attempts++;
                    var paused = server.PairingFailed();
                    if (paused || attempts >= 3)
                    {
                        server.EndPairing();
                        server.Record(DeviceName, paused ? "Pairing failed: too many wrong codes" : "Pairing failed: wrong code three times");
                        Reject(paused ? "Too many wrong codes. Pairing is paused on this PC." : "Wrong code three times. Start pairing again.");
                    }
                    else SendPlain(new D { ["t"] = "error", ["error"] = "Wrong code", ["retry"] = true });
                    return;
                }
                var secret = Crypto.Hkdf(eph.Shared(clientPub), qr ? pairToken : Crypto.Utf8(code), "triage-pair-v1");
                if (!server.StorePairing(DeviceID, DeviceName, secret)) { Reject(NoKey); return; }
                code = null;
                pairToken = null;
                Unlock(secret);
                var hello = RemoteApi.Hello(server.Access(DeviceID));
                hello["secret"] = Convert.ToBase64String(secret);
                SendSecure(new D { ["t"] = "ready", ["body"] = hello });
                server.Authenticated(this);
                break;
            }
            case "pakeConfirm":
            {
                var tag = B64(o.Str("tag"));
                if (pakeIsk is not { } isk || code == null || DeviceID == null || clientPub == null || tag == null) { Reject("Not pairing"); return; }
                pakeIsk = null;
                if (!System.Security.Cryptography.CryptographicOperations.FixedTimeEquals(Cpace.Tag(isk, "phone"), tag)) { WrongCode(); return; }
                var secret = Crypto.Hkdf(eph.Shared(clientPub), isk, "triage-pair-v2");
                if (!server.StorePairing(DeviceID, DeviceName, secret)) { Reject(NoKey); return; }
                code = null;
                pairToken = null;
                Unlock(secret);
                var hello = RemoteApi.Hello(server.Access(DeviceID));
                hello["secret"] = Convert.ToBase64String(secret);
                SendSecure(new D { ["t"] = "ready", ["body"] = hello });
                server.Authenticated(this);
                break;
            }
            default:
                Reject("Say hello first");
                break;
        }
    }

    /// A typed code, as CPace: our share and a tag only the right code reproduces. The phone checks the tag, then
    /// confirms with its own. Each try is one guess for anyone in the middle, and tries are counted here.
    void PairTyped(byte[] yPhone)
    {
        if (code == null || DeviceID == null || clientPub == null) { Reject("Not pairing"); return; }
        if (!pairAllowed) { SendPlain(new D { ["t"] = "error", ["error"] = "Click Allow on the PC first", ["retry"] = true }); return; }
        if (pakeIsk != null) { pakeIsk = null; if (!WrongCode(quiet: true)) return; }      // the last try's code was wrong
        var sid = Crypto.Sha256(Transcript("pake"));
        Cpace.Side side;
        try { side = new Cpace.Side(Cpace.Generator(code, sid)); } catch { Reject("Couldn't start pairing. Try again."); return; }
        if (yPhone.Length != 32 || side.Shared(yPhone) is not { } k) { Reject("That doesn't look like Triage"); return; }
        pakeIsk = Cpace.Isk(sid, yPhone, side.Share, k);
        SendPlain(new D { ["t"] = "pake", ["y"] = Convert.ToBase64String(side.Share), ["tag"] = Convert.ToBase64String(Cpace.Tag(pakeIsk, "pc")) });
    }

    /// One wrong code. Three on this connection, or too many on this PC, ends pairing. Answers whether to go on.
    bool WrongCode(bool quiet = false)
    {
        attempts++;
        var paused = server.PairingFailed();
        if (paused || attempts >= 3)
        {
            server.EndPairing();
            server.Record(DeviceName, paused ? "Pairing failed: too many wrong codes" : "Pairing failed: wrong code three times");
            Reject(paused ? "Too many wrong codes. Pairing is paused on this PC." : "Wrong code three times. Start pairing again.");
            return false;
        }
        if (!quiet) SendPlain(new D { ["t"] = "error", ["error"] = "Wrong code", ["retry"] = true });
        return true;
    }

    static bool CloudHashed(JsonObject? o)
    {
        if (B64(o.Str("cloudSalt")) is not { Length: >= 16 } salt) return false;
        var mine = Convert.ToHexString(Crypto.Sha256(Crypto.Cat(salt, Crypto.Utf8(RemoteServer.MacID)))[..16]).ToLowerInvariant();
        return o.Strs("cloudH").Contains(mine);
    }

    static byte[]? B64(string? s)
    {
        if (s == null) return null;
        try { return Convert.FromBase64String(s); } catch { return null; }
    }

    /// Fresh key for this connection: ECDH of two throwaway keys, salted with the pairing secret and our nonce.
    void Unlock(byte[] secret)
    {
        if (clientPub == null) return;
        key = Crypto.Hkdf(eph.Shared(clientPub), Crypto.Cat(secret, nonce), "triage-session-v1");
        Link.Limit = 16 << 20;        // proved: uploads may come in big pieces now
    }

    // MARK: Requests

    void HandleSecure(byte[] data)
    {
        var plain = Crypto.Open(key!, data);
        var req = plain == null ? null : Json.Parse(plain);
        if (req == null) { Reject("Couldn't decrypt"); return; }
        var seq = req.Long("n") ?? 0;
        if (seq <= lastSeq) return;           // replayed frame
        lastSeq = seq;
        object rid = req.Long("id") ?? seq;
        var op = req.Str("op") ?? "";
        var args = req.Obj("args") ?? new JsonObject();

        if (op == "input")                    // the hot path: no reply
        {
            if (server.Access(DeviceID) == RemoteMode.Full && License.RemoteUnlocked && args.Arr("events") is JsonArray ev) Desktop.Input.Handle(ev);
            return;
        }
        // clicks and keys for a Windows prompt, sealed by the phone for Triage's prompt helper: passed along unopened
        if (op == "secureInput")
        {
            // always passed on: a phone checking in after setup must reach the helper; the helper itself only acts
            // on Windows' approval screen, and only for a phone holding its key
            // (View only: nothing is passed, since approving a Windows prompt is control)
            if (server.Access(DeviceID) == RemoteMode.Full && args.Str("b") is string sealedBatch) SecureDesk.Relay(sealedBatch);
            return;
        }
        if (op == "subscribe")
        {
            Subscribed = args.Bool("vitals") ?? true;
            server.SubscriptionChanged();
            SendSecure(new D { ["t"] = "reply", ["id"] = rid, ["ok"] = true, ["data"] = new D() });
            return;
        }
        _ = Task.Run(async () =>
        {
            try
            {
                var d = await RemoteApi.Perform(op, args, this, server.Access(DeviceID));
                SendSecure(new D { ["t"] = "reply", ["id"] = rid, ["ok"] = true, ["data"] = d });
            }
            catch (RemoteError e) { SendSecure(new D { ["t"] = "reply", ["id"] = rid, ["ok"] = false, ["error"] = e.Message }); }
            catch (Exception e) { SendSecure(new D { ["t"] = "reply", ["id"] = rid, ["ok"] = false, ["error"] = e.Message }); }
        });
    }
}
