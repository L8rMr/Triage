using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using Triage;
using Triage.Remote;

/// Pocket Terminal: the switch, the key, and (on Windows) real shells on a real console. The Mac has the same cases (TerminalCheck.swift).
static class TerminalTests
{
    sealed class NoLink : IPhoneLink
    {
        public string Peer => "test"; public IPAddress? Address => null; public bool Framed => false; public string? Why => null; public int Limit { get; set; }
        public Task<byte[]?> ReceiveAsync(CancellationToken ct) => Task.FromResult<byte[]?>(null); public Task SendAsync(byte[] data) => Task.CompletedTask; public void Close() { }
    }
    public static int Run()
    {
        var bad = 0; void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} terminal: {what}"); if (!ok) bad++; }
        const string me = "check-phone"; Session New(string id) => new(new NoLink(), RemoteServer.Shared) { DeviceID = id }; var s = New(me); var kept = TermAccess.All;
        (Dictionary<string, object?> D, string? No) Ask(object a, Session? who = null)
        {
            var j = (JsonObject)JsonNode.Parse(System.Text.Json.JsonSerializer.Serialize(a))!;
            try { var t = PocketTerminal.Shared.Handle(j, who ?? s); return t.Wait(25_000) ? (t.Result, null) : (new(), "no answer"); } catch (AggregateException e) { return (new(), e.InnerException!.Message); }
        }
        // the switch, and the key
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256); using var other = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        static string Pub(ECDsa k) { var q = k.ExportParameters(false).Q; return Convert.ToBase64String(new byte[] { 4 }.Concat(q.X!).Concat(q.Y!).ToArray()); }
        object Answer(ECDsa k, Dictionary<string, object?> q, string? phone = null) => new { @do = "unlock", sig = Convert.ToBase64String(k.SignData(TermAccess.Says(phone ?? me, (string)q["nonce"]!), HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence)) };
        TermAccess.Set(me, false);
        Check(Ask(new { @do = "state" }).D["on"] is false && Ask(new { @do = "open" }).No?.Contains("off for this phone") == true && Ask(new { @do = "ask", key = Pub(key) }).No != null, "off until it's turned on here");
        TermAccess.Set(me, true);
        Check(Ask(new { @do = "state" }).D["on"] is true && TermAccess.Waiting(me) && Ask(new { @do = "open" }).No == "Terminal is locked" && Ask(new { @do = "home" }).No == "Terminal is locked", "on, and locked");
        Check(Ask(new { @do = "ask", key = "AAAA" }).No != null && TermAccess.Waiting(me), "a key that isn't one");
        var q = Ask(new { @do = "ask", key = Pub(key) }).D; Check(q.ContainsKey("nonce") && !TermAccess.Waiting(me), "the first key is the phone's");
        Check(Ask(new { @do = "ask", key = Pub(other) }).No?.Contains("changed") == true, "another key isn't"); Check(Ask(Answer(other, q)).No != null && !s.Term.Open, "signed with the wrong key"); Check(Ask(Answer(key, q)).No == "Try again", "one question, one try");
        q = Ask(new { @do = "ask", key = Pub(key) }).D; Check(Ask(Answer(key, q, "another")).No != null, "signed for another phone");
        q = Ask(new { @do = "ask", key = Pub(key) }).D; var right = Answer(key, q); var home = Ask(right); Check(home.No == null && s.Term.Open && ((List<D>)home.D["shells"]!).Count >= 2, $"and the right one: {home.No}"); Check(Ask(right).No != null, "an old answer is no good again");
        Check(Ask(new { @do = "home" }, New(me)).No == "Terminal is locked", "each connection asks for itself"); s.Term.Good = DateTime.UtcNow.AddSeconds(-601); Check(Ask(new { @do = "home" }).No == "Terminal is locked", "ten quiet minutes lock it"); s.Term.Good = DateTime.UtcNow;

        // Docker's words
        var c = PocketTerminal.ContainersFrom("ab12\tweb\tnginx:1\tUp 2 hours\tshop\r\ncd34\told job\tbusybox\tExited (0) 3 days ago\t\r\n");
        Check(c.Count == 2 && c[0]["running"] is true && (string?)c[0]["project"] == "shop" && c[1]["running"] is false && (string?)c[1]["name"] == "old job", "containers");
        var p = PocketTerminal.ProjectsFrom("WARN something\n[{\"Name\":\"shop\",\"Status\":\"running(2)\",\"ConfigFiles\":\"C:\\\\a\\\\docker-compose.yml,C:\\\\a\\\\more.yml\"}]"); Check(p.Count == 1 && ((List<string>)p[0]["files"]!).SequenceEqual(new[] { @"C:\a\docker-compose.yml", @"C:\a\more.yml" }) && PocketTerminal.ProjectsFrom("oops").Count == 0, "Compose projects");

        if (OperatingSystem.IsWindows())
            foreach (var shell in new[] { "powershell", "cmd" })
            {
                var t = Ask(new { @do = "open", kind = "shell", shell, cols = 100, rows = 30 }); var id = t.D.TryGetValue("id", out var v) ? (string)v! : ""; Check(id != "", $"{shell} opens: {t.No}"); if (id == "") continue;
                long at = 0; var all = new StringBuilder(); int? code = null;
                bool Hear(string want, double secs = 20)
                {
                    var until = DateTime.UtcNow.AddSeconds(secs);
                    while (DateTime.UtcNow < until)
                    {
                        var r = Ask(new { @do = "read", id, from = at, wait = 1.0 }); if (r.No != null) return false;
                        at = Convert.ToInt64(r.D["to"]); var text = Encoding.UTF8.GetString(Convert.FromBase64String((string)r.D["data"]!)); all.Append(text); if (text.Contains("\x1b[c")) Type("\x1b[?1;2c"); if (text.Contains("\x1b[6n")) Type("\x1b[1;1R");
                        if (all.ToString().Contains(want)) return true; if (r.D.TryGetValue("code", out var e)) { code = Convert.ToInt32(e); return false; }
                    }
                    return false;
                }
                void Type(string w) => Ask(new { @do = "write", id, data = Convert.ToBase64String(Encoding.UTF8.GetBytes(w)) });
                Hear(">"); var ps = shell == "powershell";
                Type(ps ? "'a' + (40+2) + 'b'\r" : "set /a x=40+2 >nul & call echo a%x%b\r"); Check(Hear("a42b"), $"{shell} answers");
                all.Clear(); Type(ps ? "\"$($Host.UI.RawUI.WindowSize.Width)x\" + 'wide'; $PWD.Path\r" : "mode con & cd\r"); Check(Hear(ps ? "100xwide" : "100") && Hear(Platform.Home), $"{shell}: the right size, at home"); if (ps) Hear("PS ", 3);
                all.Clear(); Ask(new { @do = "size", id, cols = 44, rows = 20 }); Thread.Sleep(500); Type(ps ? "\"$($Host.UI.RawUI.WindowSize.Width)x\" + 'thin'\r" : "mode con\r"); Check(Hear(ps ? "44xthin" : "44"), $"{shell} turns with the phone"); Ask(new { @do = "size", id, cols = 100, rows = 30 }); Thread.Sleep(500);
                all.Clear(); Type("ping -n 60 127.0.0.1\r"); Hear("TTL", 15); var then = DateTime.UtcNow; Type("\x03"); Thread.Sleep(500); Type(ps ? "'back' + 3\r" : "echo back3\r"); Check(Hear("back3", 10) && (DateTime.UtcNow - then).TotalSeconds < 12, $"{shell}: Control-C reaches what's running");
                all.Clear(); Type("ping -n 300 127.0.0.1\r"); Check(Hear("TTL", 15), "something runs in it"); var before = System.Diagnostics.Process.GetProcessesByName("PING").Length; Ask(new { @do = "close", id });
                var after = before; for (var i = 0; i < 50 && (after = System.Diagnostics.Process.GetProcessesByName("PING").Length) >= before; i++) Thread.Sleep(100); Check(before > 0 && after < before, $"closing takes that along ({before}, then {after})"); Check(Ask(new { @do = "read", id, from = 0 }).No != null, "and it's gone");
                // how it ended, and a flood
                at = 0; all.Clear(); code = null; id = (string)Ask(new { @do = "open", kind = "shell", shell = "cmd", cols = 100, rows = 30 }).D["id"]!; Hear(">"); all.Clear(); Type("for /l %i in (1,1,20000) do @echo line %i\r"); Check(Hear("line 20000", 90), "a flood ends"); Type("exit 7\r"); Hear("never said", 10); Check(code == 7, $"how it ended: {code}"); Ask(new { @do = "close", id });
                var two = New("other"); TermAccess.Set("other", true); two.Term.Good = DateTime.UtcNow; at = 0; id = (string)Ask(new { @do = "open", kind = "shell", shell = "cmd" }).D["id"]!; Check(Ask(new { @do = "read", id, from = 0 }, two).No != null && ((List<D>)Ask(new { @do = "home" }, two).D["terminals"]!).Count == 0, "one phone can't see another's"); TermAccess.Set("other", false);
                TermAccess.Set(me, false); Check(PocketTerminal.Shared.Running == 0, "turning it off ends them"); TermAccess.Set(me, true); q = Ask(new { @do = "ask", key = Pub(key) }).D; Ask(Answer(key, q));
            }
        TermAccess.All = kept; PocketTerminal.Shared.End();
        return bad;
    }
}
