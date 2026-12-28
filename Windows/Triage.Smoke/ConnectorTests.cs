using System.Text;
using System.Text.Json.Nodes;
using Triage.Remote;

namespace Triage;

/// The connector (Settings › AI): the words, the switches, the settings files, asking, and a real conversation through
/// `triage mcp`. The Mac runs the same cases (ConnectorCheck.swift).
public static class ConnectorTests
{
    public static int Run()
    {
        var bad = 0;
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} connector: {what}"); if (!ok) bad++; }
        JsonObject J(string s) => (JsonObject)JsonNode.Parse(s)!;

        // the list
        var all = ConnectorTool.All; var text = new JsonArray(all.Select(t => (JsonNode)t.Shown.DeepClone()).ToArray()).ToJsonString();
        Check(all.Count >= 20 && all.All(t => t.Name.Length > 0 && t.Shown["cat"] == null && t.Shown["inputSchema"] != null) && !text.Contains("{C}") && !text.Contains("{T}"), "every tool is there, with nothing left to fill in");
        Check(all.All(t => t.Cat is "always" or "contents" || ConnectorKind.All.Any(k => k.Id == t.Cat)), "every tool belongs to a switch");
        string? P(string t, string a) => ConnectorTool.Named(t)!.Problem(J(a));
        Check(P("quit_app", "{}") != null && P("quit_app", """{"app":3}""") != null && P("quit_app", """{"app":"Chrome","sudo":true}""") != null && P("quit_app", """{"app":"Chrome","force":1}""") != null && P("quit_app", """{"app":"Chrome","force":true}""") == null, "what a tool takes is checked");
        Check(P("end_process", """{"pid":1}""") != null && P("end_process", """{"pid":1.5}""") != null && P("end_process", """{"pid":40}""") == null && P("container", """{"name":"x","action":"rm"}""") != null, "numbers and choices are checked");
        Check(P("move_to_trash", """{"paths":[]}""") != null && P("move_to_trash", new JsonObject { ["paths"] = new JsonArray(Enumerable.Repeat("/a", 41).Select(x => (JsonNode)x).ToArray()) }.ToJsonString()) != null && P("move_to_trash", """{"paths":["/a"]}""") == null, "lists are checked");

        // the conversation
        var got = new List<string>(); const string k = "io.modelcontextprotocol/";
        var w = new ConnectorWire("9", (c, t, a, _) => { got.Add($"{c}|{t}|{a.Count}"); return t == "network" ? J("""{"ok":false,"error":"off"}""") : J("""{"ok":true,"data":{"x":1}}"""); });
        JsonObject Say(string s) => w.Answer(s) is { } r ? J(r) : new();
        JsonObject Res(JsonObject o) => o["result"] as JsonObject ?? new();
        int Code(JsonObject o) => (o["error"] as JsonObject).Int("code") ?? 0;
        Check(Res(Say("""{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"1999-01-01"}}""")).Str("protocolVersion") == ConnectorWire.Older[0], "a version nobody knows gets the newest of the older ones");
        var hi = Say("""{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"claude-ai","version":"1"}}}""");
        Check(Res(hi).Str("protocolVersion") == "2025-06-18" && Res(hi)["resultType"] == null && hi.Int("id") == 0, "the older hello");
        Check(w.Answer("""{"jsonrpc":"2.0","method":"notifications/initialized"}""") == null && w.Answer("""{"jsonrpc":"2.0","id":5,"result":{}}""") == null, "nothing is said back to a notification");
        Check((Res(Say("""{"jsonrpc":"2.0","id":"a","method":"tools/list"}"""))["tools"] as JsonArray)?.Count == all.Count, "the list is given");
        var c1 = Say("""{"jsonrpc":"2.0","id":"b","method":"tools/call","params":{"name":"overview"}}""");
        Check(Res(c1).Bool("isError") == false && c1.Str("id") == "b" && got[^1] == "claude-ai|overview|0", "a call, with who's asking");
        Check(Res(Say("""{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"network"}}""")).Bool("isError") == true, "a no is told as one");
        Check(Code(Say("""{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"rm"}}""")) == -32602 && Code(Say("""{"jsonrpc":"2.0","id":2,"method":"resources/list"}""")) == -32601, "what isn't there");
        Check(w.Answer("nonsense")!.Contains("-32700") && w.Answer("[]")!.Contains("-32600") && w.Answer("""{"id":1}""")!.Contains("-32600"), "nonsense");
        string Meta(string method, string v, string more = "", bool caps = true) => $$$"""{"jsonrpc":"2.0","id":1,"method":"{{{method}}}","params":{"_meta":{"{{{k}}}protocolVersion":"{{{v}}}","{{{k}}}clientInfo":{"name":"cursor-vscode"}{{{(caps ? $",\"{k}clientCapabilities\":{{}}" : "")}}}}{{{more}}}}}""";
        var d = Res(Say(Meta("server/discover", ConnectorWire.Modern)));
        Check(d.Str("resultType") == "complete" && d["supportedVersions"]![0]!.ToString() == ConnectorWire.Modern && ((d["_meta"] as JsonObject)?[k + "serverInfo"] as JsonObject).Str("name") == "triage", "the newer hello");
        Check(Code(Say(Meta("tools/list", "2031-01-01"))) == -32022 && Code(Say(Meta("tools/list", ConnectorWire.Modern, caps: false))) == -32602, "a newer one still, and one with something missing");
        Say(Meta("tools/call", ConnectorWire.Modern, ""","name":"list_apps","arguments":{"limit":3}"""));
        Check(got[^1] == "cursor-vscode|list_apps|1", "each newer message says who's asking");

        // who, and the switches
        Check(ConnectorStore.Who("claude", "whatever").Name == "Claude Code" && ConnectorStore.Who("", "claude-ai").Id == "claude-desktop" && ConnectorStore.Who("", "Zed").Id == "other:zed" && ConnectorStore.Who("", "").Id == "other", "names");
        Check(!ConnectorStore.Who("", "Claude\u202E\nCode").Name.Any(c => c is '\u202E' or '\n'), "a name can't hide anything");
        var kept = new Dictionary<string, string>(); var key = System.Security.Cryptography.RandomNumberGenerator.GetBytes(32);
        ConnectorStore Open() => new(x => kept.TryGetValue(x, out var v) ? v : null, (x, v) => kept[x] = v, key);
        var s = Open(); var cx = s.Met("codex", "Codex", Time.Now);
        Check(!s.On && cx.Level("look") == "allow" && cx.Level("phone") == "allow" && new[] { "names", "apps", "servers", "tidy", "computer", "nothing" }.All(x => cx.Level(x) == "off") && cx.Folders.Count == 0, "a new one only looks, and the connector starts off");
        s.Turn(true); s.Set("codex", x => { x.Levels = new() { ["apps"] = "allow", ["tidy"] = "allow", ["names"] = "ask" }; x.Folders = new() { "/x" }; });
        var c2 = Open().Client("codex")!;
        Check(c2.Level("apps") == "allow" && c2.Level("tidy") == "ask" && c2.Level("names") == "off" && c2.Folders.SequenceEqual(new[] { "/x" }), "choices are kept, moving files always asks, and a choice that isn't offered counts as off");
        kept[ConnectorStore.DataKey] = """{"On":true,"Clients":[{"Id":"codex","Name":"Codex","Blocked":false,"Levels":{"apps":"allow","servers":"allow"},"Folders":["/"]}]}""";
        var tt = Open();
        Check(tt.Tampered && tt.Client("codex")!.Level("apps") == "off" && tt.Client("codex")!.Folders.Count == 0 && !Open().Tampered, "settings Triage didn't write give nothing but looking");

        // files
        Check(new[] { "/a/.env", "/a/id_rsa", "/a/AuthKey_X.p8", "/a/my-passwords.txt", "/a/x.pem", "/a/api_token.txt", "/a/x-firebase-adminsdk-1.json", "/a/client_secret.json", "/a/prod.env", @"C:\a\notes.txt:hidden" }.All(ConnectorFiles.Secret), "keys and passwords are never opened");
        Check(new[] { "/a/README.md", "/a/tokenizer.py", "/a/keyboard.swift", @"C:\a\notes.txt" }.All(x => !ConnectorFiles.Secret(x)), "ordinary files are");
        var dir = Path.Combine(Path.GetTempPath(), "connector-" + Guid.NewGuid().ToString("N")[..8]); string inn = Path.Combine(dir, "in"), outn = Path.Combine(dir, "in-not"); Directory.CreateDirectory(inn); Directory.CreateDirectory(outn);
        Check(ConnectorFiles.Inside(Path.Combine(inn, "a.txt"), new[] { inn }) && !ConnectorFiles.Inside(Path.Combine(outn, "a.txt"), new[] { inn }) && !ConnectorFiles.Inside(Path.Combine(inn, "..", "in-not", "a.txt"), new[] { inn }), "inside means inside");
        try { Directory.CreateSymbolicLink(Path.Combine(inn, "way-out"), outn); Check(!ConnectorFiles.Inside(Path.Combine(inn, "way-out", "a.txt"), new[] { inn }), "a link doesn't lead out"); } catch (IOException) { Console.WriteLine("     connector: links can't be made here"); } catch (UnauthorizedAccessException) { Console.WriteLine("     connector: links can't be made here"); }
        Check(ConnectorFiles.Text(Encoding.UTF8.GetBytes("héllo").AsSpan(0, 2))?.Text == "h" && ConnectorFiles.Text(new byte[] { 0, 1, 2 }) == null && ConnectorFiles.Text(new byte[] { 0xFF, 0xFE, 0xFD, 0xFC, 0xFB }) == null, "text is told from the rest, and never cut inside a letter");

        // the apps' settings files
        var f = Path.Combine(dir, "config.json"); var e = ConnectorSetup.Entry("claude-desktop", @"C:\Program Files\Triage\Triage.exe"); JsonObject Read() => J(File.ReadAllText(f)); JsonObject Copy() => (JsonObject)e.DeepClone();
        Check(ConnectorSetup.EditJson(f, "mcpServers", Copy()) && Read()["mcpServers"]!["triage"]!["args"]!.ToJsonString() == """["mcp","--as","claude-desktop"]""", "a new file");
        File.WriteAllText(f, """{"theme":"dark","mcpServers":{"other":{"command":"x"}}}""");
        Check(ConnectorSetup.EditJson(f, "mcpServers", Copy()) && Read().Str("theme") == "dark" && ((JsonObject)Read()["mcpServers"]!).Count == 2 && File.Exists(f + ".before-triage"), "the rest of a file stays, with a copy beside it");
        Check(ConnectorSetup.EditJson(f, "mcpServers", null) && ((JsonObject)Read()["mcpServers"]!).Select(x => x.Key).SequenceEqual(new[] { "other" }), "only our line is taken out");
        File.WriteAllText(f, "{ // mine\n}"); Check(!ConnectorSetup.EditJson(f, "mcpServers", Copy()) && File.ReadAllText(f) == "{ // mine\n}", "a file it can't read is left alone");
        var m = Path.Combine(dir, "config.toml"); const string mine = "model = \"x\"\r\n\r\n[mcp_servers.docs]\r\ncommand = \"y\"\r\n"; File.WriteAllText(m, mine);
        var put = ConnectorSetup.EditToml(m, @"C:\a b\Triage.exe", "codex"); var once = File.ReadAllText(m); var again = ConnectorSetup.EditToml(m, @"C:\a b\Triage.exe", "codex");
        Check(put && again && File.ReadAllText(m) == once && once.Contains(@"command = 'C:\a b\Triage.exe'") && once.StartsWith(mine), "Codex's file, twice over, is the same as once");
        Check(ConnectorSetup.EditToml(m, null, "codex") && File.ReadAllText(m).Trim() == mine.Trim(), "and back out");
        File.WriteAllText(m, "[mcp_servers.triage]\ncommand = \"mine\"\n"); Check(!ConnectorSetup.EditToml(m, @"C:\x", "codex"), "one of their own by that name is left alone");
        Directory.Delete(dir, true);

        // what's said
        var apps = new List<D> { new() { ["id"] = "a", ["name"] = "Google Chrome" }, new() { ["id"] = "b", ["name"] = "Code" }, new() { ["id"] = "c", ["name"] = "Codex" } };
        string? Pick(string n) { try { return ConnectorShape.Pick(n, apps)["id"]?.ToString(); } catch (RemoteError) { return null; } }
        Check(Pick("code") == "b" && Pick("chrome") == "a" && Pick("cod") == null && Pick("zzz") == null && Pick("o") == null, "an app is only picked when there's no doubt");
        Check(ConnectorShape.Size(1_500_000_000.0) == "1.5 GB" && ConnectorShape.Mem(3_221_225_472.0) == "3.0 GB" && ConnectorShape.Size(12L) == "12 bytes" && ConnectorShape.Size(250e9) == "250 GB", "sizes");
        var l = Enumerable.Range(0, 600).Select(i => (1_800_000_000.0 + i * 60, i == 333 ? 97.0 : 5.0, 50.0, (string?)(i < 400 ? "Edge" : "Excel"))).ToList(); var h = ConnectorShape.History(l, 1_800_000_000, 1_800_036_000); var line = (List<D>)h["timeline"]!;
        Check((double)((D)h["busiest_moment"]!)["processor_percent"]! == 97 && line.Count <= 48 && line.Any(x => (double)x["processor_percent"]! == 97), "a spike isn't averaged away");
        Check(ConnectorShape.History(new(), 0, 1).ContainsKey("note") && ConnectorShape.Date("2026-12-28T03:00") != null && ConnectorShape.Date("3 AM") == null, "times");

        // asking: a yes, a no, and nobody
        var asks = new Asks { Beat = TimeSpan.FromMilliseconds(50) }; asks.Idle = () => 0; asks.AwaySeconds = () => 30; asks.On = () => true;
        var shown = new List<string>(); var hidden = new List<string>(); var phone = 0;
        asks.Show = a => shown.Add(a.Id); asks.Hide = hidden.Add; asks.Tell = _ => { phone++; return Task.FromResult(true); };
        Ask Q(string t = "Quit Chrome") => new(Ask.NewId("permission", t, false), "Claude", "permission", "t", t, "", new(), false, false, Connector.Session_);
        var q1 = Q(); _ = Task.Run(async () => { await Task.Delay(300); asks.Answer(q1.Id, J("""{"answer":"allow","at":"pc"}""")); });
        Check(asks.Hold(q1, TimeSpan.FromSeconds(5)).Result.Str("answer") == "allow" && shown.SequenceEqual(new[] { q1.Id }) && hidden.SequenceEqual(new[] { q1.Id }) && phone == 0, "asked here at once, and not on the phone while you're here");
        asks.Idle = () => 100; Check(asks.Hold(Q(), TimeSpan.FromSeconds(1)).Result == null && phone == 1 && hidden.Count == 2 && asks.Here.Count == 0, "away: the phone too, and no answer is a no");
        var late = false; try { asks.Answer(q1.Id, J("""{"answer":"allow"}""")); } catch (RemoteError) { late = true; } Check(late, "an answer that comes late changes nothing");

        Check(Ask.From_(Q().Json())!.Session == "" && (bool)Q().Wire()["connector"]!, "a request from anywhere else can't pass for one of these");

        // the rules, end to end: a real file, moved only after a yes
        asks.Idle = () => 0; var pro = true; var mineStore = new ConnectorStore(_ => null, (_, _) => { }, null); var con = new Connector(() => mineStore, () => pro, asks) { Patience = TimeSpan.FromSeconds(1) };
        string Do(string tool, string a, string who = "claude") { var o = con.Run((who, who), tool, J(a)); return o["ok"] is true ? "ok " + JsonNode.Parse(Json.Bytes(o["data"]!))!.ToJsonString() : "no " + o["error"]; }
        Check(Do("overview", "{}").Contains("turned off"), "off until it's turned on"); mineStore.Turn(true);
        pro = false; Check(Do("overview", "{}").Contains("full version"), "part of the full version"); pro = true;
        Check(Do("overview", "{}").StartsWith("ok") && Do("move_to_trash", """{"paths":["C:\\x"]}""").Contains("Turned off for"), "a new one looks, and nothing more");
        string home = Path.Combine(Platform.Home, "connector-smoke-" + Guid.NewGuid().ToString("N")[..6]), to = Path.Combine(home, "to"), file = Path.Combine(home, "a.txt"); Directory.CreateDirectory(to); File.WriteAllText(file, "hello");
        try
        {
            mineStore.Set("claude", x => { x.Levels["tidy"] = "allow"; x.Folders.Add(home); });
            var args = new JsonObject { ["paths"] = new JsonArray(file), ["to"] = to }.ToJsonString();
            asks.Show = a => Task.Run(() => asks.Answer(a.Id, J("""{"answer":"deny","message":"not that","at":"pc"}"""))); var no = Do("move_files", args);
            Check(no.Contains("They said no") && no.Contains("not that") && File.Exists(file), "a no: nothing moves, even with moving set to allow"); Check(Do("move_files", args).Contains("a few minutes ago"), "and it isn't asked again");
            asks.Show = _ => { }; var wait = Do("rename_file", new JsonObject { ["path"] = file, ["name"] = "b.txt" }.ToJsonString()); var id = J(wait[3..]).Str("request_id") ?? "";
            Check(id.StartsWith("req-") && File.Exists(file) && Do("check_request", $$"""{"id":"{{id}}"}""", "codex").StartsWith("no"), "nobody there: something to look at later, and only by the one that asked");
            asks.Answer(asks.Here.Single().Id, J("""{"answer":"allow","at":"pc"}""")); Thread.Sleep(600);
            Check(Do("check_request", $$"""{"id":"{{id}}"}""").StartsWith("ok") && File.Exists(Path.Combine(home, "b.txt")), "a late yes does it");
            asks.Show = a => Task.Run(() => { mineStore.Set("claude", x => x.Blocked = true); asks.Answer(a.Id, J("""{"answer":"allow","at":"pc"}""")); });
            Check(Do("make_folder", new JsonObject { ["in"] = home, ["name"] = "n" }.ToJsonString()).StartsWith("no") && !Directory.Exists(Path.Combine(home, "n")) && Do("overview", "{}").Contains("cut off"), "cut off while it waited: the yes no longer counts");
            mineStore.Set("claude", x => x.Blocked = false); var read = new JsonObject { ["path"] = Path.Combine(home, "b.txt") }.ToJsonString(); Check(Do("read_file", read).Contains("hello") && Do("read_file", read, "codex").StartsWith("no"), "reading: only in a folder picked for that app");
        }
        finally { try { Directory.Delete(home, true); } catch { } }

        // a real conversation: `triage mcp`'s own code, over the real local door
        var input = new MemoryStream(Encoding.UTF8.GetBytes("""{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"claude-ai"}}}""" + "\n" + """{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"overview","arguments":{}}}""" + "\n"));
        var said = new MemoryStream(); if (OperatingSystem.IsWindows()) { ConnectorCli.Run(Array.Empty<string>(), input, said, AiAlerts.PipeName, () => { }); var back = Encoding.UTF8.GetString(said.ToArray()); Check(back.Contains("turned off") && back.Split('\n').Length == 3, "through the real door, and off to begin with"); }
        return bad;
    }
}
