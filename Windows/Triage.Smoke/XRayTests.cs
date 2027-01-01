using System.Diagnostics;
using Triage;
using Triage.XRay;

/// Process X-Ray: the words for every kind of process, and (on Windows) a real one, all the way through.
static class XRayTests
{
    public static int Run()
    {
        var bad = 0; void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "BAD ")} x-ray: {what}"); if (!ok) bad++; }
        const double now = 1_800_000_000; Scan S(string path, string by = "signed", string who = "Someone") => new() { Pid = 9, Name = path[(path.LastIndexOf('\\') + 1)..], Path = path, By = new(by, who), Started = now - 720 };
        var a = S(@"C:\Program Files\nodejs\node.exe"); a.From.Add(new(5, "claude.exe", now - 900)); Check(XRaySay.Headline(a, now) == "claude.exe started node.exe 12 minutes ago." && XRaySay.Notes(a).Count == 0, XRaySay.Headline(a, now));
        a.From[0] = new(5, "", 0, true); Check(XRaySay.Headline(a, now) == "node.exe started 12 minutes ago.", "one whose parent has finished"); a.Services.Add("DNS Client"); Check(XRaySay.Headline(a, now) == "Windows runs node.exe for DNS Client.", "a service");
        Check(XRaySay.Ago(5) == "just now" && XRaySay.Ago(61) == "1 minute ago" && XRaySay.Ago(7300) == "2 hours ago" && XRaySay.Ago(90000) == "1 day ago", "how long ago");
        bool N(Scan s, string has) => XRaySay.Notes(s).Any(n => n.Contains(has));
        Check(N(S(@"C:\Users\Alex\AppData\Roaming\svchost.exe"), "like a part of Windows") && !N(S(@"C:\Windows\System32\svchost.exe", "system"), "like a part") && !N(S(@"C:\Windows\explorer.exe", "system"), "like a part"), "a name borrowed from Windows");
        Check(N(S(@"C:\Users\Alex\Downloads\tool.exe"), "Downloads") && N(S(@"C:\Users\Alex\AppData\Local\Temp\x\a.exe"), "temporary") && !N(S(@"C:\Users\Alex\AppData\Local\Programs\Code\Code.exe"), "runs from"), "where programs don't live"); Check(N(S(@"C:\a.exe", "broken"), "changed after"), "changed since it was signed");
        var u = S(@"C:\Tools\a.exe", "unsigned"); Check(XRaySay.Notes(u).Count == 0, "not signed says nothing by itself"); u.Admin = true; Check(N(u, "administrator"), "but does with administrator"); u.Admin = false; u.StartsBy.Add("x"); Check(N(u, "starts by itself"), "or when it starts by itself");
        var p = S(@"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe", "system"); p.Command = "powershell -NoP -enc " + new string('Q', 60); Check(N(p, "scrambled"), "a scrambled command"); p.Command = "powershell -Encoding utf8 -File a.ps1"; Check(!N(p, "scrambled"), "and not an ordinary one");
        var l = S(@"C:\a\a.exe"); l.Inside.Add(new(@"C:\Users\A\AppData\Local\Temp\x.dll", new("unsigned"))); l.Ports.Add((3000, true)); Check(N(l, "loaded inside") && N(l, "port 3000"), "something odd inside it, and a port open to everyone");
        Check(XRaySay.CouldBe(10, 11) && !XRaySay.CouldBe(12, 11) && !XRaySay.CouldBe(0, 11), "a number used again isn't the parent"); l.Command = "a.exe --x"; Check(XRaySay.Text(l, now).Contains("Command: a.exe --x") && XRaySay.Text(l, now).Contains("Worth a look: "), "as text");
        if (!OperatingSystem.IsWindows()) { Check(XRayer.Read(1) == null, "nothing to read here"); Console.WriteLine(bad == 0 ? "x-ray: all good" : $"x-ray: {bad} bad"); return bad; }

        var key = "ghp" + "_" + string.Concat(Enumerable.Range(0, 36).Select(i => "aB3dE5gH7jK9"[i * 7 % 12]));
        var dir = Path.Combine(Path.GetTempPath(), "triage-xray-" + Guid.NewGuid().ToString("N")[..8]); Directory.CreateDirectory(dir);
        var sys = Environment.SystemDirectory; var child = Process.Start(new ProcessStartInfo(Path.Combine(sys, "cmd.exe"), $"/d /c \"set T={key}& ping -n 40 127.0.0.1 >nul\"") { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = dir })!;
        try
        {
            Thread.Sleep(1500); var w = Stopwatch.StartNew(); var c = XRayer.Read(child.Id)!; Console.WriteLine($"     {w.ElapsedMilliseconds} ms; {c.Path} | {c.By} | {c.Command} | {c.Folder} | {c.User} {c.Admin} | from {string.Join(" < ", c.From.Select(k => k.Gone ? "gone" : k.Name))} | kids {string.Join(", ", c.Kids.Select(k => k.Name))} | {c.Modules} modules, {c.Inside.Count} from elsewhere");
            Check(c.Path.EndsWith("cmd.exe", StringComparison.OrdinalIgnoreCase) && c.By.Kind == "system", "a part of Windows, signed in Windows' own list: " + c.By); Check(c.Command.Contains("ping") && !c.Command.Contains(key), "the command, with the key in it hidden"); Check(c.Folder.Equals(dir, StringComparison.OrdinalIgnoreCase), "the folder it works in: " + c.Folder);
            Check(c.From.Count > 0 && c.From[0].Pid == Environment.ProcessId, "started by this test"); Check(c.Kids.Any(k => k.Name.Equals("ping.exe", StringComparison.OrdinalIgnoreCase)), "and it started ping"); Check(c.User.Length > 0 && c.Modules > 3 && c.Hash.Length == 64 && Math.Abs(c.Started - Time.Now) < 60, "who, what's inside, its fingerprint, and when");
            Check(c.Admin == new System.Security.Principal.WindowsPrincipal(System.Security.Principal.WindowsIdentity.GetCurrent()).IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator), "as administrator, or not: " + c.Admin);
            Check(XRaySay.Headline(c, Time.Now).EndsWith("just now."), XRaySay.Headline(c, Time.Now));
            // one nobody signed, and one that was changed afterwards
            var mine = Path.Combine(dir, "mine.exe"); File.WriteAllBytes(mine, File.ReadAllBytes(Environment.ProcessPath!).Length > 0 ? new byte[] { 0x4D, 0x5A, 1, 2, 3 } : Array.Empty<byte>()); Check(XRayer.Made(mine).Kind == "unsigned", "not signed: " + XRayer.Made(mine));
            var net = Path.Combine(Path.GetDirectoryName(typeof(object).Assembly.Location)!, "coreclr.dll"); var m = XRayer.Made(net); Check(m.Kind is "system" or "signed" && m.Who.Length > 0, "signed inside the file: " + m);
            var hurt = Path.Combine(dir, "hurt.dll"); var b = File.ReadAllBytes(net); b[b.Length / 3] ^= 0xFF; File.WriteAllBytes(hurt, b); Check(XRayer.Made(hurt).Kind == "broken", "changed since it was signed: " + XRayer.Made(hurt));
            var ls = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0); ls.Start(); var port = ((System.Net.IPEndPoint)ls.LocalEndpoint).Port; var me = XRayer.Read(Environment.ProcessId)!; ls.Stop(); Check(me.Ports.Any(x => x.port == port && !x.everyone), "a port only for this PC");
            var svc = XRayer.Everyone().Where(x => x.Value.name.Equals("svchost.exe", StringComparison.OrdinalIgnoreCase)).Take(12).Select(x => XRayer.Read(x.Key)).FirstOrDefault(x => x?.Services.Count > 0); Check(svc != null, "a service: " + (svc == null ? "none" : XRaySay.Headline(svc, Time.Now) + " " + string.Join(", ", svc.Services))); Check(XRayer.Read(999_999) == null, "one that isn't there");
        }
        finally { try { child.Kill(true); } catch { } try { Directory.Delete(dir, true); } catch { } }
        Console.WriteLine(bad == 0 ? "x-ray: all good" : $"x-ray: {bad} bad"); return bad;
    }
}
