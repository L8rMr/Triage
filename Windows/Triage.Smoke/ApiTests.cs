using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Triage;
using Triage.Remote;

/// What's typed after `triage`, what's printed, and webhooks sent to a real server on this PC. The Mac has the same cases (ApiCheck.swift).
static class ApiTests
{
    public static int Run()
    {
        var bad = 0; void Ok(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} api: {what}"); if (!ok) bad++; }
        var win = OperatingSystem.IsWindows(); var here = win ? @"C:\me\work" : "/me/work"; string P(string s) => win ? @"C:\" + s.Replace('/', '\\') : "/" + s; string J(string s) => P(s).Replace(@"\", @"\\");

        // what's typed
        string Read(params string[] s)
        {
            if (ScriptCli.Tool(s[0]) is not { } t) return "none";
            try { var r = ScriptCli.Read(t, s[1..], here); return new JsonObject(r.Args.OrderBy(x => x.Key, StringComparer.Ordinal).Select(x => KeyValuePair.Create(x.Key, x.Value?.DeepClone()))).ToJsonString(ConnectorWire.Plain) + (r.Json ? " json" : "") + (r.Every is int n ? $" every {n}" : ""); }
            catch (ScriptCli.Wrong e) { return "wrong: " + e.Message.Split('\n')[0]; }
        }
        foreach (var (was, want, what) in new[]
        {
            (Read("overview"), "{}", "nothing after it"),
            (Read("list-apps", "--limit", "5", "--json"), "{\"limit\":5} json", "a number, and json"),
            (Read("list_apps", "--limit=5", "--every", "2"), "{\"limit\":5} every 2", "with an equals sign, and again and again"),
            (Read("quit-app", "Chrome", "--force"), "{\"app\":\"Chrome\",\"force\":true}", "what's needed comes without a name"),
            (Read("quit-app", "--force=false", "Visual Studio Code"), "{\"app\":\"Visual Studio Code\",\"force\":false}", "a switch set to false"),
            (Read("move-files", "a.txt", "../b.txt", P("tmp/x")), $"{{\"paths\":[\"{J("me/work/a.txt")}\",\"{J("me/b.txt")}\"],\"to\":\"{J("tmp/x")}\"}}", "a list leaves room for where it goes, and places are given in full"),
            (Read("move-to-trash", "--", "-odd.txt"), $"{{\"paths\":[\"{J("me/work/-odd.txt")}\"]}}", "a name that starts with a dash"),
            (Read("ask-person", "Ship it?", "Yes", "No"), "{\"options\":[\"Yes\",\"No\"],\"question\":\"Ship it?\"}", "a question and its answers"),
            (Read("control-computer", "volume", "--value", "30"), "{\"action\":\"volume\",\"value\":30}", "one of a few words"),
            (Read("quit-app"), "wrong: quit-app needs app.", "something missing"),
            (Read("overview", "now"), "wrong: overview doesn't take “now”.", "too much"),
            (Read("overview", "--sudo"), "wrong: overview has no --sudo.", "a switch it doesn't have"),
            (Read("list-apps", "--limit", "lots"), "wrong: --limit has to be a whole number.", "not a number"),
            (Read("overview", "--every", "0"), "wrong: --every takes a number of seconds.", "again after no time at all"),
            (Read("check-request"), "none", "the AI's own follow-up isn't a command"), (Read("rm"), "none", "nor is anything else"),
        }) Ok(was == want, "typed: " + what + (was == want ? "" : $" (got {was})"));

        // what's printed
        JsonObject O(string s) => (JsonObject)JsonNode.Parse(s)!;
        Ok(ScriptCli.Show(O("{\"answer\":\"Yes\"}")) == "Yes" && ScriptCli.Show(O("{\"files\":[]}")) == "Nothing", "one thing is just printed, and so is nothing");
        Ok(ScriptCli.Show(O("{\"free_gb\":12.25,\"ok\":true,\"apps\":[{\"name\":\"Safari\",\"memory\":\"1.2 GB\"},{\"name\":\"Xcode\",\"memory\":\"8 GB\",\"pid\":7}],\"disk\":{\"used\":5}}"))
            .Replace("12.3", "12.2") == "Free gb: 12.2\nOk: yes\n\nApps\n  NAME    MEMORY  PID\n  Safari  1.2 GB\n  Xcode   8 GB    7\n\nDisk\n  Used: 5", "a table and a part");

        // the whole command
        string o = "", x = ""; var asks = new List<JsonObject>(); var gate = new object();
        int? Go(string[] a, params string[] r)
        {
            o = x = ""; asks.Clear(); var i = 0;
            return ScriptCli.Run(a, q => { asks.Add((JsonObject)q["connector"]!.DeepClone()); return O(r[i++]); }, s => o += s + "\n", s => { lock (gate) x += s + "\n"; }, 10);
        }
        Ok(Go(new[] { "overview", "--json" }, "{\"ok\":true,\"data\":{\"a\":1}}") == 0 && o == "{\"a\":1}\n" && asks[0].Str("as") == "script" && asks[0].Str("tool") == "overview", "asked as a script, answered as JSON");
        Ok(Go(new[] { "quit-app", "Chrome" }, "{\"ok\":true,\"data\":{\"status\":\"waiting\",\"request_id\":\"req-1\"}}", "{\"ok\":false,\"error\":\"They said no. Don't ask again unless they bring it up.\"}") == 1
            && x == "Waiting for your answer, here or on your phone…\ntriage: You said no.\n" && o == "" && ((JsonObject)asks[^1]["args"]!).Str("id") == "req-1", "waits for you, and a no is a no");
        Ok(Go(new[] { "quit-app" }) == 64 && asks.Count == 0 && Go(new[] { "--background" }) == null && Go(new[] { "tools" }) == 0 && o.Contains("triage quit-app <app>") && !o.Contains("check"), "mistakes go nowhere, and the app's own switches aren't commands");
        Ok(ConnectorTool.All.Where(t => t.Cat != "always").All(t => Go(new[] { ScriptCli.Typed(t.Name), "--help" }) == 0 && o.Contains(t.Shown["title"]!.ToString())), "every one explains itself");

        // the switch
        var kept = new Dictionary<string, string> { [ConnectorStore.DataKey] = "{\"On\":true,\"Clients\":[]}" }; var seal = new byte[32];
        ConnectorStore S(byte[]? k) => new(n => kept.GetValueOrDefault(n), (n, v) => kept[n] = v, k);
        Ok(S(null).On && !S(null).Scripts, "settings from before keep what they had, and scripts start off");
        kept.Clear(); S(seal).TurnScripts(true); var s2 = S(seal); var c = s2.Client("script");
        Ok(s2.Scripts && !s2.On && s2.Lets("script") && !s2.Lets("codex") && c?.Level("look") == "allow" && c.Level("apps") == "off", "scripts have a switch of their own, and only look");
        kept[ConnectorStore.DataKey] = kept[ConnectorStore.DataKey].Replace("\"Seen\":null", "\"Seen\":1"); Ok(!S(seal).Scripts, "and Triage has to have turned it on itself");
        Ok(ConnectorStore.Who("script", "").Id == "script" && ConnectorStore.Who("", "script").Id != "script", "an AI app can't call itself a script");

        // webhooks: addresses
        foreach (var a in new[] { "https://example.com/x", "http://localhost:3000/a", "http://192.168.1.5/x", "http://100.100.1.2/x", "http://box.local/x", "https://hooks.slack.com/services/a/b/c" }) Ok(Webhook.Problem(a) == null, "address: " + a);
        foreach (var a in new[] { "", "example.com", "ftp://example.com", "http://example.com/x", "https://me:pw@example.com/", "http://172.32.0.1/", "http://localhost.example.com/", "file:///etc/hosts" }) Ok(Webhook.Problem(a) != null, "not an address: " + a);
        Ok(Webhook.KindOf("https://hooks.slack.com/services/x") == Webhook.Kinds.Slack && Webhook.KindOf("https://discord.com/api/webhooks/1/x") == Webhook.Kinds.Discord && Webhook.KindOf("https://discord.com/x") == Webhook.Kinds.Plain && Webhook.KindOf("https://hooks.slack.com.evil.example/") == Webhook.Kinds.Plain, "Slack, Discord, and the rest");
        var e = new WebhookEvent("cpu", "Busy <b>", "A & B @everyone", "PC", 1_800_000_000, Id: "i"); string Body(Webhook.Kinds k) => Encoding.UTF8.GetString(e.Body(k));
        Ok(Body(Webhook.Kinds.Slack) == "{\"text\":\"*Busy &lt;b&gt;*\\nA &amp; B @everyone\\nPC\"}", "for Slack");
        Ok(Body(Webhook.Kinds.Discord) == "{\"allowed_mentions\":{\"parse\":[]},\"content\":\"**Busy <b>**\\nA & B @everyone\\nPC\"}", "for Discord, and it can't ring everyone");
        Ok(Body(Webhook.Kinds.Plain) == "{\"at\":1800000000,\"computer\":\"PC\",\"event\":\"alert\",\"id\":\"i\",\"kind\":\"cpu\",\"message\":\"A & B @everyone\",\"os\":\"windows\",\"title\":\"Busy <b>\",\"version\":1}", "for anything else");
        Ok(WebhookEvent.Sign("whk_test", 1_800_000_000, Encoding.UTF8.GetBytes("{\"a\":1}")) == "sha256=135171c04dc2b20c17a15b76f6df2d3a9a6cf8f67c6f5c5828c0b11b1f9f9cf3", "signed the way everyone checks it");
        Ok(Webhooks.Read(204) == "" && Webhooks.Read(503) == null && Webhooks.Read(429) == null && Webhooks.Read(404)?.Length > 0 && Webhooks.Read(302)?.Length > 0, "what an answer means");

        // webhooks: to a real server on this PC: trouble first, then fine; then one that points somewhere else
        var server = new TcpListener(IPAddress.Loopback, 0); server.Start(); var port = ((IPEndPoint)server.LocalEndpoint).Port; var got = new List<string>(); var codes = new Queue<string>(new[] { "503 Busy", "200 OK", "302 Found\r\nLocation: /elsewhere" });
        _ = Task.Run(async () =>
        {
            while (true)
            {
                using var n = await server.AcceptTcpClientAsync(); var st = n.GetStream(); var all = ""; var buf = new byte[65536];
                while (true)
                {
                    var r = await st.ReadAsync(buf); if (r <= 0) break; all += Encoding.UTF8.GetString(buf, 0, r); var cut = all.IndexOf("\r\n\r\n");
                    if (cut >= 0 && all[..cut].Split("\r\n").FirstOrDefault(l => l.StartsWith("content-length:", StringComparison.OrdinalIgnoreCase)) is { } l && Encoding.UTF8.GetByteCount(all[(cut + 4)..]) >= int.Parse(l[15..].Trim())) break;
                }
                string code; lock (got) { got.Add(all); code = codes.Count > 0 ? codes.Dequeue() : "200 OK"; }
                await st.WriteAsync(Encoding.UTF8.GetBytes($"HTTP/1.1 {code}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"));
            }
        });
        int Count() { lock (got) return got.Count; } bool Until(double secs, Func<bool> f) { var end = DateTime.UtcNow.AddSeconds(secs); while (DateTime.UtcNow < end) { if (f()) return true; Thread.Sleep(30); } return f(); }
        byte[]? keep = null; var w = new Webhooks(() => null, b => { keep = b; return true; }) { Waits = new[] { 0.3 } };
        Ok(w.Add("http://example.com") != null && w.All.Count == 0 && w.Add($" http://127.0.0.1:{port}/hook ") == null && w.Add($"http://127.0.0.1:{port}/hook") != null && w.All.Count == 1 && keep != null, "added once, and kept");
        var h = w.All[0]; _ = w.Send(h.Id, new("cpu", "T", "M", "C", DateTimeOffset.UtcNow.ToUnixTimeSeconds()));
        Ok(Until(10, () => Count() == 2 && w.All[0].Last?.StartsWith("Sent") == true), "trouble at first, then it gets there");
        string text; lock (got) text = got.LastOrDefault() ?? ""; var parts = text.Split("\r\n\r\n"); string Head(string n) => parts[0].Split("\r\n").FirstOrDefault(l => l.StartsWith(n + ":", StringComparison.OrdinalIgnoreCase))?[(n.Length + 1)..].Trim() ?? "";
        Ok(parts.Length == 2 && text.StartsWith("POST /hook ") && long.TryParse(Head("X-Triage-Timestamp"), out var ts) && Head("X-Triage-Signature") == WebhookEvent.Sign(h.Secret, ts, Encoding.UTF8.GetBytes(parts[1])), "and the other end can check it");
        var said = w.Test(h.Id).GetAwaiter().GetResult(); Ok(said.Contains("302") && Count() == 3, $"never sent on to somewhere else ({said})");
        w.Turn(h.Id, false); w.Send(h.Id, e).Wait(); Thread.Sleep(300); Ok(Count() == 3, "nothing when it's off");
        w.Remove(h.Id); Ok(w.All.Count == 0 && keep == null, "removed, and its key with it");
        server.Stop();
        return bad;
    }
}
