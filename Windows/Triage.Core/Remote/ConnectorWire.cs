using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Triage.Remote;

// The connector: other AI apps asking Triage about this PC (MCP over stdin and stdout).
//
// Claude, Codex, Cursor, and the rest start `triage mcp` and talk JSON-RPC to it, a line at a time. This file is only the
// talking: every call goes over Triage's own local door (the same one as `triage notify`) to the running app, which
// decides (Connector.cs). Nothing is decided here, so changing this process changes nothing about what's allowed.
// The Mac has the same (Sources/Triage/ConnectorWire.swift): change both together.

public sealed record ConnectorTool(string Name, string Cat, JsonObject Schema, JsonObject Shown)
{
    public static readonly JsonObject File = (JsonObject)JsonNode.Parse(ConnectorTools.Json.Replace("{C}", "PC").Replace("{T}", "Recycle Bin"))!;
    public static readonly IReadOnlyList<ConnectorTool> All = ((JsonArray)File["tools"]!).Select(n =>
    {
        var shown = (JsonObject)n!.DeepClone();
        shown.Remove("cat");
        return new ConnectorTool(n["name"]!.ToString(), n["cat"]!.ToString(), (JsonObject)n["inputSchema"]!, shown);
    }).ToList();
    public static ConnectorTool? Named(string? n) => All.FirstOrDefault(t => t.Name == n);

    /// What's wrong with these arguments, in words the AI can act on. null: nothing.
    public string? Problem(JsonObject a)
    {
        var props = (JsonObject)Schema["properties"]!;
        foreach (var k in (Schema["required"] as JsonArray)?.Select(x => x!.ToString()) ?? Enumerable.Empty<string>()) if (a[k] == null) return $"{Name} needs `{k}`.";
        foreach (var (k, v) in a.OrderBy(x => x.Key, StringComparer.Ordinal))
        {
            if (props[k] is not JsonObject p) return $"{Name} has no `{k}`. It takes: {(props.Count == 0 ? "nothing" : string.Join(", ", props.Select(x => x.Key).Order(StringComparer.Ordinal)))}.";
            if (v == null) continue;
            switch (p["type"]!.ToString())
            {
                case "string":
                    if (Text(v) is not { Length: <= 4000 } s) return $"`{k}` has to be text.";
                    if (p["enum"] is JsonArray e && !e.Any(x => x!.ToString() == s)) return $"`{k}` has to be one of: {string.Join(", ", e.Select(x => x!.ToString()))}.";
                    break;
                case "integer":
                    if (v.GetValueKind() != JsonValueKind.Number || a.Dbl(k) is not double n || !double.IsFinite(n) || n != Math.Round(n) || Math.Abs(n) >= 1e15) return $"`{k}` has to be a whole number.";
                    if (p.Dbl("minimum") is double lo && n < lo) return $"`{k}` can't be under {(long)lo}.";
                    if (p.Dbl("maximum") is double hi && n > hi) return $"`{k}` can't be over {(long)hi}.";
                    break;
                case "boolean": if (v.GetValueKind() is not (JsonValueKind.True or JsonValueKind.False)) return $"`{k}` has to be true or false."; break;
                case "array":
                    if (v is not JsonArray l || l.Any(x => Text(x) is not { Length: <= 4000 })) return $"`{k}` has to be a list of texts.";
                    if (p.Int("minItems") is int few && l.Count < few) return $"`{k}` can't be empty.";
                    if (p.Int("maxItems") is int most && l.Count > most) return $"`{k}` can hold {most} at most. Ask in smaller lots.";
                    break;
            }
        }
        return null;
    }
    static string? Text(JsonNode? v) => v is JsonValue x && x.GetValueKind() == JsonValueKind.String ? x.GetValue<string>() : null;
}

/// One conversation with one AI app. Speaks the version from July 2026 (every message says who's asking) and the ones
/// before it (a hello first). Pure: `call` is what a tool does, so every case is tested (the smoke test).
public sealed class ConnectorWire
{
    public const string Modern = "2026-07-28";
    public static readonly string[] Older = { "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" };
    readonly string version; readonly Func<string, string, JsonObject, string, JsonObject> call;
    volatile string hello = "";     // the older versions say who they are once
    public static readonly JsonSerializerOptions Plain = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    /// client, tool, arguments, request → { ok, data | error }
    public ConnectorWire(string version, Func<string, string, JsonObject, string, JsonObject> call) { this.version = version; this.call = call; }
    JsonObject Me => new() { ["name"] = "triage", ["title"] = "Triage", ["version"] = version };

    /// null: nothing to say back (it was a notification, or an answer to something we never asked).
    public string? Answer(string line)
    {
        JsonNode? any;
        try { any = JsonNode.Parse(line); } catch { return Say(Error(null, -32700, "That isn't JSON")); }
        if (any is not JsonObject m) return Say(Error(null, -32600, "One message at a time, please"));
        if (m["method"] is not JsonValue mv || mv.GetValueKind() != JsonValueKind.String) return m.ContainsKey("result") || m.ContainsKey("error") ? null : Say(Error(m["id"], -32600, "No method"));
        if (m["id"] is not JsonValue id || id.GetValueKind() is not (JsonValueKind.String or JsonValueKind.Number)) return null;
        return Say(Reply(id, mv.GetValue<string>(), m["params"] as JsonObject ?? new()));
    }
    static string Say(JsonObject o) => o.ToJsonString(Plain);

    JsonObject Reply(JsonNode id, string method, JsonObject p)
    {
        const string k = "io.modelcontextprotocol/";
        var meta = p["_meta"] as JsonObject; var asked = meta.Str(k + "protocolVersion"); var now = asked != null;
        if (asked != null && asked != Modern) return Error(id, -32022, "Unsupported protocol version", new JsonObject { ["supported"] = Versions(), ["requested"] = asked });
        if (now && meta![k + "clientCapabilities"] is not JsonObject) return Error(id, -32602, $"Missing {k}clientCapabilities");
        JsonObject Ok(JsonObject r)
        {
            if (now) { r["resultType"] = "complete"; r["_meta"] = new JsonObject { [k + "serverInfo"] = Me }; }
            return new JsonObject { ["jsonrpc"] = "2.0", ["id"] = id.DeepClone(), ["result"] = r };
        }
        static string Who(JsonNode? i) => (i as JsonObject).Str("name") ?? (i as JsonObject).Str("title") ?? "";
        switch (method)
        {
            case "initialize":
                var v = p.Str("protocolVersion") ?? "";
                hello = Who(p["clientInfo"]);
                return Ok(new() { ["protocolVersion"] = Older.Contains(v) ? v : Older[0], ["capabilities"] = new JsonObject { ["tools"] = new JsonObject() }, ["serverInfo"] = Me, ["instructions"] = ConnectorTool.File["instructions"]!.ToString() });
            case "server/discover":
                if (!now) return Error(id, -32602, $"Missing {k}protocolVersion");
                return Ok(new() { ["supportedVersions"] = Versions(), ["capabilities"] = new JsonObject { ["tools"] = new JsonObject() }, ["instructions"] = ConnectorTool.File["instructions"]!.ToString(), ["ttlMs"] = 300_000, ["cacheScope"] = "public" });
            case "ping": return Ok(new());
            case "tools/list":
                var r = new JsonObject { ["tools"] = new JsonArray(ConnectorTool.All.Select(t => t.Shown.DeepClone()).ToArray()) };
                if (now) { r["ttlMs"] = 300_000; r["cacheScope"] = "public"; }
                return Ok(r);
            case "tools/call":
                if (ConnectorTool.Named(p.Str("name")) is not { } t) return Error(id, -32602, "Unknown tool: " + p.Str("name"));
                var a = p["arguments"] as JsonObject ?? new();
                var got = t.Problem(a) is { } bad ? new JsonObject { ["ok"] = false, ["error"] = bad } : call(now ? Who(meta![k + "clientInfo"]) : hello, t.Name, a, Key(id));
                var good = got.Bool("ok") == true;
                var words = good ? (got["data"] as JsonObject ?? new()).ToJsonString(Plain) : got.Str("error") ?? "Triage couldn't do that";
                return Ok(new() { ["content"] = new JsonArray(new JsonObject { ["type"] = "text", ["text"] = words }), ["isError"] = !good });
            default: return Error(id, -32601, "Triage doesn't do " + method);
        }
    }

    static JsonArray Versions() => new(new[] { Modern }.Concat(Older).Select(x => (JsonNode)x).ToArray());
    public static string Key(JsonNode? id) => id == null ? "" : id.GetValueKind() == JsonValueKind.String ? "s" + id : "n" + id.ToJsonString();
    static JsonObject Error(JsonNode? id, int code, string message, JsonObject? data = null)
    {
        var e = new JsonObject { ["code"] = code, ["message"] = message };
        if (data != null) e["data"] = data;
        var o = new JsonObject { ["jsonrpc"] = "2.0", ["error"] = e };
        if (id != null) o["id"] = id.DeepClone();
        return o;
    }
}

/// `triage mcp [--as claude]`, started by the AI app and ended by it (it closes our input).
public static class ConnectorCli
{
    public static int Run(string[] a, Stream input, Stream output, string door, Action open)
    {
        var i = Array.IndexOf(a, "--as"); var me = i >= 0 && i + 1 < a.Length ? a[i + 1] : "";
        var calls = new System.Collections.Concurrent.ConcurrentDictionary<string, CancellationTokenSource>();
        var wire = new ConnectorWire(typeof(ConnectorCli).Assembly.GetName().Version?.ToString(3) ?? "1", (client, tool, args, request) =>
        {
            using var stop = calls[request] = new CancellationTokenSource(TimeSpan.FromSeconds(90));
            try { return Ask(new JsonObject { ["connector"] = new JsonObject { ["as"] = me, ["client"] = client, ["tool"] = tool, ["args"] = args.DeepClone() } }, door, open, stop.Token); }
            finally { calls.TryRemove(request, out _); }
        });
        var gate = new object(); var busy = new System.Collections.Concurrent.ConcurrentDictionary<Task, bool>();
        using var r = new StreamReader(input, new UTF8Encoding(false));
        while (r.ReadLine() is { } line)
        {
            if (string.IsNullOrWhiteSpace(line)) continue;
            if (line.Contains("notifications/cancelled"))
            {
                try
                {
                    if (JsonNode.Parse(line) is JsonObject o && o["id"] == null && o.Str("method") == "notifications/cancelled")
                    {
                        if (calls.TryGetValue(ConnectorWire.Key((o["params"] as JsonObject)?["requestId"]), out var c)) try { c.Cancel(); } catch { }
                        continue;
                    }
                }
                catch { }
            }
            // a call can wait for a person; the next one mustn't wait for it
            var t = Task.Factory.StartNew(() =>
            {
                if (wire.Answer(line) is not { } said) return;
                var b = Encoding.UTF8.GetBytes(said + "\n");
                lock (gate) { try { output.Write(b); output.Flush(); } catch { } }
            }, TaskCreationOptions.LongRunning);
            busy[t] = true;
            _ = t.ContinueWith(x => busy.TryRemove(x, out _));
        }
        // it stopped asking: finish what's nearly done, let go of anything that's waiting for a person
        if (!Task.WaitAll(busy.Keys.ToArray(), 2000)) foreach (var c in calls.Values) try { c.Cancel(); } catch { }
        return 0;
    }

    static readonly object opening = new();
    public static JsonObject Ask(JsonObject o, string door, Action open, CancellationToken stop)
    {
        System.IO.Pipes.NamedPipeClientStream? c = null;
        try { c = Asks.Dial(door); }
        catch
        {
            lock (opening)
            {
                try { c = Asks.Dial(door); } catch { }
                if (c == null)
                {
                    try { open(); } catch { }
                    for (var n = 0; n < 25 && c == null && !stop.IsCancellationRequested; n++) try { c = Asks.Dial(door); } catch { Thread.Sleep(300); }
                }
            }
        }
        if (c == null) return No("Triage isn't open on this PC, and it couldn't be opened. Ask the person to open it.");
        using (c)
            try
            {
                c.Write(Encoding.UTF8.GetBytes(o.ToJsonString() + "\n"));
                c.Flush();
                var ms = new MemoryStream(); var buf = new byte[65_536];
                while (true)
                {
                    var n = c.ReadAsync(buf, stop).AsTask().GetAwaiter().GetResult();
                    if (n <= 0) break;
                    ms.Write(buf, 0, n);
                    if (buf[n - 1] == '\n') break;
                }
                return JsonNode.Parse(Encoding.UTF8.GetString(ms.ToArray())) as JsonObject ?? No("Triage didn't answer. Try again in a moment.");
            }
            catch (OperationCanceledException) { return No("Let go"); }
            catch { return No("Triage closed while it was being asked. Try again."); }
    }
    static JsonObject No(string s) => new() { ["ok"] = false, ["error"] = s };
}
