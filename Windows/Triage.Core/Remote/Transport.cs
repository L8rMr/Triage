using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;

namespace Triage.Remote;

/// One phone's pipe: WebSocket on the local network / router door, or length-prefixed frames over QUIC.
public interface IPhoneLink
{
    string Peer { get; }
    IPAddress? Address { get; }
    bool Framed { get; }
    Task<byte[]?> ReceiveAsync(CancellationToken ct);
    Task SendAsync(byte[] data);
    void Close();
    /// Why the last receive ended, in plain words, for the Connection Log's "Disconnected" line.
    string? Why { get; }
    /// The largest message accepted: small until the phone has proved itself (a hello is a few hundred bytes), then
    /// big enough for uploads. A stranger can't make the PC buffer 16 MB per connection.
    int Limit { get; set; }
}

/// A WebSocket the phone opened (NWProtocolWebSocket on iOS). We do the HTTP upgrade ourselves, no web server needed.
public sealed class WebSocketLink : IPhoneLink
{
    public string? Why { get; private set; }
    readonly TcpClient tcp;
    readonly WebSocket ws;
    readonly SemaphoreSlim sendGate = new(1, 1);
    public string Peer { get; }
    public IPAddress? Address { get; }
    public bool Framed => false;
    public int Limit { get; set; } = 64 << 10;

    WebSocketLink(TcpClient tcp, WebSocket ws)
    {
        this.tcp = tcp;
        this.ws = ws;
        var ep = tcp.Client.RemoteEndPoint as IPEndPoint;
        Address = ep?.Address.IsIPv4MappedToIPv6 == true ? ep.Address.MapToIPv4() : ep?.Address;
        Peer = ep == null ? "?" : $"{Address}:{ep.Port}";
    }

    public static async Task<WebSocketLink?> Accept(TcpClient tcp)
    {
        tcp.NoDelay = true;
        // a phone that vanished (out of range, battery died) without closing: Windows notices within about a minute
        // (30 s quiet, then 3 probes 10 s apart) instead of never, so Full control can drop and quiet updates install
        try
        {
            tcp.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
            tcp.Client.SetSocketOption(SocketOptionLevel.Tcp, SocketOptionName.TcpKeepAliveTime, 30);
            tcp.Client.SetSocketOption(SocketOptionLevel.Tcp, SocketOptionName.TcpKeepAliveInterval, 10);
            tcp.Client.SetSocketOption(SocketOptionLevel.Tcp, SocketOptionName.TcpKeepAliveRetryCount, 3);
        }
        catch { }
        Stream stream = tcp.GetStream();
        // Away from home the phone wraps the WebSocket in TLS (first byte 0x16): carrier middleboxes can't read
        // it, so they can't stall it. Same port, so the one router door serves both. Who's who is still proven by
        // the pairing keys inside; the certificate is only the wrapping.
        var first = new byte[1];
        var peeked = await Task.Run(() => { try { tcp.Client.ReceiveTimeout = 10_000; return tcp.Client.Receive(first, SocketFlags.Peek); } catch { return 0; } });
        if (peeked == 0) return null;
        if (first[0] == 0x16)
        {
            var ssl = new System.Net.Security.SslStream(stream, false);
            await ssl.AuthenticateAsServerAsync(new System.Net.Security.SslServerAuthenticationOptions { ServerCertificate = Cloud.QuicDoor.Certificate() })
                .WaitAsync(TimeSpan.FromSeconds(10));
            stream = ssl;
        }
        else stream.ReadTimeout = 10_000;
        // read the HTTP request head
        var head = new StringBuilder();
        var buf = new byte[1];
        while (head.Length < 8192)
        {
            var n = await stream.ReadAsync(buf.AsMemory(0, 1)).AsTask().WaitAsync(TimeSpan.FromSeconds(10));
            if (n == 0) return null;
            head.Append((char)buf[0]);
            if (head.Length >= 4 && head.ToString(head.Length - 4, 4) == "\r\n\r\n") break;
        }
        var lines = head.ToString().Split("\r\n");
        string? key = null;
        var origin = false;
        foreach (var l in lines)
        {
            var i = l.IndexOf(':');
            if (i > 0 && l[..i].Trim().Equals("Sec-WebSocket-Key", StringComparison.OrdinalIgnoreCase)) key = l[(i + 1)..].Trim();
            if (i > 0 && l[..i].Trim().Equals("Origin", StringComparison.OrdinalIgnoreCase)) origin = true;
        }
        // a web page in a browser on this PC (or anywhere) always sends Origin; the phone apps never do. Without this,
        // any site could open ws://127.0.0.1 and pop the pairing window up again and again.
        if (key == null || origin)
        {
            var no = Encoding.ASCII.GetBytes("HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
            await stream.WriteAsync(no);
            return null;
        }
        var accept = Convert.ToBase64String(SHA1.HashData(Encoding.ASCII.GetBytes(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
        var resp = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
                   $"Sec-WebSocket-Accept: {accept}\r\n\r\n";
        await stream.WriteAsync(Encoding.ASCII.GetBytes(resp));
        if (stream is NetworkStream ns) ns.ReadTimeout = Timeout.Infinite;
        var ws = WebSocket.CreateFromStream(stream, new WebSocketCreationOptions { IsServer = true, KeepAliveInterval = TimeSpan.FromSeconds(20) });
        return new WebSocketLink(tcp, ws);
    }

    public async Task<byte[]?> ReceiveAsync(CancellationToken ct)
    {
        var ms = new MemoryStream();
        var buf = new byte[64 * 1024];
        while (true)
        {
            WebSocketReceiveResult r;
            try { r = await ws.ReceiveAsync(buf, ct); }
            catch (Exception e) { Why = ct.IsCancellationRequested ? "closed here" : e.InnerException?.Message ?? e.Message; return null; }
            if (r.MessageType == WebSocketMessageType.Close) { Why = "the phone closed it"; return null; }
            ms.Write(buf, 0, r.Count);
            if (ms.Length > Limit) { Why = "a message too big"; return null; }
            if (r.EndOfMessage) return ms.ToArray();
        }
    }

    public async Task SendAsync(byte[] data)
    {
        await sendGate.WaitAsync();
        try { if (ws.State == WebSocketState.Open) await ws.SendAsync(data, WebSocketMessageType.Binary, true, CancellationToken.None); }
        catch { }
        finally { sendGate.Release(); }
    }

    public void Close()
    {
        try { ws.Abort(); } catch { }
        try { tcp.Close(); } catch { }
    }
}

/// 4-byte big-endian length, then the message (QUIC streams from the internet; same messages as the WebSocket).
public sealed class FramedLink : IPhoneLink
{
    public string? Why { get; private set; }
    readonly Stream stream;
    readonly Action closeAll;
    readonly SemaphoreSlim sendGate = new(1, 1);
    public string Peer { get; }
    public IPAddress? Address { get; }
    public bool Framed => true;
    public int Limit { get; set; } = 64 << 10;

    public FramedLink(Stream stream, IPEndPoint? remote, Action closeAll)
    {
        this.stream = stream;
        this.closeAll = closeAll;
        // through the front gate the door sees loopback: use the phone's real address, so it's throttled and logged
        if (remote != null && IPAddress.IsLoopback(remote.Address) && Triage.Cloud.Gate.Shared?.PhoneFor(remote.Port) is { } phone) remote = phone;
        Address = remote?.Address.IsIPv4MappedToIPv6 == true ? remote.Address.MapToIPv4() : remote?.Address;
        Peer = remote == null ? "?" : $"{Address}:{remote.Port}";
    }

    public async Task<byte[]?> ReceiveAsync(CancellationToken ct)
    {
        try
        {
            var len = new byte[4];
            await stream.ReadExactlyAsync(len, ct);
            var n = (len[0] << 24) | (len[1] << 16) | (len[2] << 8) | len[3];
            if (n < 0 || n > Limit) { Why = "a message too big"; return null; }
            var body = new byte[n];
            await stream.ReadExactlyAsync(body, ct);
            return body;
        }
        catch (EndOfStreamException) { Why = "the phone closed it"; return null; }
        catch (Exception e) { Why = ct.IsCancellationRequested ? "closed here" : e.InnerException?.Message ?? e.Message; return null; }
    }

    public async Task SendAsync(byte[] data)
    {
        await sendGate.WaitAsync();
        try
        {
            var len = new byte[] { (byte)(data.Length >> 24), (byte)(data.Length >> 16), (byte)(data.Length >> 8), (byte)data.Length };
            await stream.WriteAsync(len);
            await stream.WriteAsync(data);
            await stream.FlushAsync();
        }
        catch { }
        finally { sendGate.Release(); }
    }

    public void Close()
    {
        try { stream.Dispose(); } catch { }
        try { closeAll(); } catch { }
    }
}
