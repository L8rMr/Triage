using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;

using Triage.Remote;

namespace Triage.Cloud;

/// The way in when no direct one works. This PC keeps one small WebSocket open to Triage's introducer (a Cloudflare
/// Worker). A paired phone that can't reach us directly (no router forwarding, a changed home address, a strict
/// network) asks it to knock: we answer with our fresh internet address and open our router toward the phone, like
/// the iCloud knock, then the phone opens QUIC straight to us. Screens, files and keys never pass through it. We're
/// known there only by a random token we hand our paired phones on every connection. No iCloud needed.
public sealed class Introducer
{
    public static readonly Introducer Shared = new();
    public static readonly string Base = Environment.GetEnvironmentVariable("TRIAGE_INTRODUCER") ?? "wss://triage-relay.alenlvovich.workers.dev";   // the variable is for tests

    /// Random, made once, handed to paired phones in our card. Possession is what lets a phone knock.
    public static string Token
    {
        get
        {
            var t = Store.Str("introducer.token");
            if (t is { Length: 32 }) return t;
            t = Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant();
            Store.Set("introducer.token", t);
            return t;
        }
    }

    public bool Connected { get; private set; }
    ClientWebSocket? live;

    /// A new token (a phone was forgotten: the token in its card stops working). The others get it in their card
    /// the next time they connect.
    public void Rotate()
    {
        Store.Set("introducer.token", Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant());
        try { live?.Abort(); } catch { }      // reconnect under the new token
    }
    /// Why the last check-in dropped (shown in Settings when it isn't connected).
    public string? LastError { get; private set; }
    int started;

    public void Start()
    {
        if (!NetOptions.Introducer) return;     // Settings › Advanced › Triage's introducer
        if (Interlocked.Exchange(ref started, 1) == 1) return;
        _ = Task.Run(Loop);
    }

    async Task Loop()
    {
        var backoff = 2.0;
        while (true)
        {
            // only while the PC is reachable from anywhere: in home-only mode nothing waits at the introducer
            if (RemoteServer.Shared.Mode != RemoteMode.Off && RemoteServer.Shared.Exposed)
            {
                using var ws = new ClientWebSocket();
                live = ws;
                ws.Options.KeepAliveInterval = TimeSpan.Zero;       // our own "ping": the introducer answers it without waking
                try
                {
                    await ws.ConnectAsync(new Uri($"{Base}/c/{Token}"), CancellationToken.None);
                    Connected = true;
                    backoff = 2;
                    using var stop = new CancellationTokenSource();
                    var pinger = Task.Run(async () =>
                    {
                        while (!stop.IsCancellationRequested && ws.State == WebSocketState.Open)
                        {
                            await Send(ws, "ping");
                            await Task.Delay(TimeSpan.FromSeconds(45), stop.Token).ContinueWith(_ => { });
                        }
                    });
                    var buf = new byte[4096];
                    while (ws.State == WebSocketState.Open)
                    {
                        var sb = new StringBuilder();
                        WebSocketReceiveResult r;
                        do
                        {
                            r = await ws.ReceiveAsync(buf, CancellationToken.None);
                            if (r.MessageType == WebSocketMessageType.Close) break;
                            sb.Append(Encoding.UTF8.GetString(buf, 0, r.Count));
                        } while (!r.EndOfMessage);
                        if (r.MessageType == WebSocketMessageType.Close) break;
                        var text = sb.ToString();
                        if (!text.StartsWith('{')) continue;                // "pong"
                        JsonObject? o = null;
                        try { o = JsonNode.Parse(text) as JsonObject; } catch { }
                        if (o?["t"]?.ToString() == "knock") _ = Knocked(ws, o);
                    }
                    stop.Cancel();
                }
                catch (Exception e) { LastError = e.GetBaseException().Message; }
                Connected = false;
            }
            await Task.Delay(TimeSpan.FromSeconds(backoff));
            backoff = Math.Min(backoff * 2, 120);
        }
    }

    /// A phone is at the door: open our router toward it and say where to find us.
    async Task Knocked(ClientWebSocket ws, JsonObject o)
    {
        try
        {
            if (RemoteServer.Shared.Mode == RemoteMode.Off) return;
            var host = o["host"]?.ToString();
            if (host == null || !int.TryParse(o["port"]?.ToString(), out var port) || !int.TryParse(o["n"]?.ToString(), out var n)) return;
            // an IPv6 phone aims at our IPv6 front gate (no NAT: its address and port are just ours); IPv4 at what STUN sees
            var me = host.Contains(':') && Gate.Shared.V6 is string v6 ? (v6, Gate.Port)
                : PortMap.Udp.Mapped ?? (await Stun.Query(Ports.Quic) is var (h, p) ? (h, p) : null);
            Punch.Knock(Ports.Quic, host, port);
            var a = new JsonObject { ["t"] = "ready", ["n"] = n };
            if (me is var (mh, mp)) { a["host"] = mh; a["port"] = mp; }
            await Send(ws, a.ToJsonString());
            RemoteServer.Shared.Record("Phone", host.Contains(':') ? "Opened a direct internet connection (introduced, IPv6)" : "Opened a direct internet connection (introduced)");
        }
        catch { }
    }

    readonly SemaphoreSlim sending = new(1, 1);

    async Task Send(ClientWebSocket ws, string s)
    {
        await sending.WaitAsync();
        try { await ws.SendAsync(Encoding.UTF8.GetBytes(s), WebSocketMessageType.Text, true, CancellationToken.None); }
        catch { }
        finally { sending.Release(); }
    }
}
