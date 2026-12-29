using Triage.Sweep;

namespace Triage;

/// Secrets Sweep: telling a real key from an example. Every key here is made up. The Mac runs the same cases (SweepCheck.swift).
public static class SweepTests
{
    public static int Run()
    {
        var bad = 0; void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} sweep: {what}"); if (!ok) bad++; }
        // put together here, so nothing that searches this code for keys finds one
        string R(int n, string from = "aB3dE5gH7jK9mN2pQ4rS6tU8vW0xYz1") { var s = ""; for (var i = 0; s.Length < n; i++) s += from[(i * 7 + i / from.Length) % from.Length]; return s; }
        void Is(string what, string text, bool loose = false) { var h = SecretRead.Text(text, loose); Check(h.Count == 1 && h[0].What == what && !h[0].Shown.Contains(h[0].Secret), $"{what}: {(h.Count == 0 ? "nothing" : string.Join(", ", h.Select(x => x.What + " " + x.Shown)))}"); }
        void No(string text, bool loose = false) { var h = SecretRead.Text(text, loose); Check(h.Count == 0, $"not one: {(text.Length > 70 ? text[..70] + "…" : text).Replace("\n", " ⏎ ")}{(h.Count > 0 ? " → " + h[0].What + " " + h[0].Shown : "")}"); }
        Is("Anthropic key", "key = \"sk-" + "ant-api03-" + R(90) + "\""); Is("OpenAI key", "OPENAI_API_KEY=sk-" + "proj-" + R(100), true); Is("GitHub token", "git clone https://x:ghp" + "_" + R(36) + "@github.com/a/b"[..0]); Is("AWS key", "aws_access_key_id = AK" + "IA" + R(16, "ABCDEFGHJKLMNPQRSTUVWXYZ234567"), true);
        Is("Google API key", "const k='AI" + "za" + R(35) + "'"); Is("Stripe key", "sk_" + "live_" + R(24)); Is("Slack token", "xox" + "b-" + R(40)); Is("Slack webhook", "https://hooks.sl" + "ack.com/services/" + R(40)); Is("npm token", "//registry.npmjs.org/:_authToken=np" + "m_" + R(36), true);
        Is("Private key", "-----BEGIN OPENSSH PRIV" + "ATE KEY-----\n" + R(70) + "\n"); Is("Private key", "{\"private_key\": \"-----BEGIN PRIV" + "ATE KEY-----\\n" + R(64) + "\\n\"}"); No("Paste it in, from -----BEGIN PRIV" + "ATE KEY----- to the end.\nThen press Save.\n"); Is("Password in a web address", "DATABASE_URL=postgres://app:hunter22x@db.internal/shop", true); Is("Telegram bot token", "83927465" + ":AA" + R(33));
        Is("Password", "password: \"Tr0ub4dor&3\""); Is("Password", "DB_PASSWORD=correct7horse", true); Is("Key or token", "client_secret = '" + R(32) + "'"); Is("Key or token", "curl -H 'Authorization: Bearer " + R(40) + "' https://x", true); Is("Key or token", "{\"apiKey\": \"" + R(32, "0123456789abcdef") + "\"}");
        No("password: \"\""); No("password = getenv('PASSWORD')"); No("const password = passwordField.value;"); No("API_KEY=your-api-key-here", true); No("api_key: \"${API_KEY}\""); No("SECRET=changeme123", true); No("token: { type: string }", true); No("\"password\": \"password\""); No("passwordPlaceholder: \"Enter 8 letters or more\""); No("api_key = \"xxxxxxxxxxxxxxxxxxxxxxxx1\""); No("tokenUrl: 'https://auth.example.com/v2/token'");
        No("postgres://user:password@localhost/db"); No("postgres://$USER:$PASS@host/db"); No("AK" + "IAIOSFODNN7EXAMPLE"); No("secretName: \"my-app-tls-2024-certificate\""); No("integrity sha512-" + R(80) + "=="); No("access_token: String,"); No("resetPasswordToken = models.CharField(max_length=128)"); No("PASSWORD=op://vault/item/password", true); No("sk-learn is a library, task-runner too"); No("commit " + R(40, "0123456789abcdef")); No("password = config.database.password1", true); No("eventKey: \"ArrowLeft-and-ArrowRight-2\"");
        var two = SecretRead.Text("a\nb\nTOKEN_A='x'\nmy_secret = \"" + R(30) + "\"\nmy_secret = \"" + R(30) + "\"\n", false); Check(two.Count == 1 && two[0].Line == 4, "the line it's on, and once each");
        Check(SecretRead.Hide("ghp" + "_" + R(36)) is var s && s.StartsWith("ghp_••••") && s.Length == 12 && SecretRead.Hide("hunter22") == "••••••••", "what's shown can't be used: " + SecretRead.Hide("ghp" + "_" + R(36)));
        var big = string.Concat(Enumerable.Repeat("const token = require('./token'); let key = map.get(id); // password rules\n", 14000)); var w = System.Diagnostics.Stopwatch.StartNew(); SecretRead.Text(big, false); Check(w.ElapsedMilliseconds < 1500, $"a megabyte of code in {w.ElapsedMilliseconds} ms");

        // where: a made-up home, with a real Git project in it when git is here
        var den = Path.Combine(Path.GetTempPath(), "triage-sweep-" + Guid.NewGuid().ToString("N")[..8]); var key = new byte[32];
        try
        {
            void Put(string p, string t) { var f = Path.Combine(den, p.Replace('/', Path.DirectorySeparatorChar)); Directory.CreateDirectory(Path.GetDirectoryName(f)!); File.WriteAllText(f, t); }
            string gh = "ghp" + "_" + R(36), oa = "sk-" + "proj-" + R(60), an = "sk-" + "ant-api03-" + R(70), st = "sk_" + "live_" + R(30);
            Put("shop/src/pay.ts", "const k = \"" + st + "\"\n"); Put("shop/.env", "OPENAI_API_KEY=" + oa + "\nDB_PASSWORD=hunter22x\n"); Put("shop/tests/a.test.ts", "password: \"Tr0ub4dor&3\""); Put("shop/node_modules/x/i.js", "'" + an + "'"); Put("shop/logo.png", gh); Put("shop/.env.example", "A_SECRET=" + R(30));
            Put(".zsh_history", "ls\n: 1:0;export OPENAI_API_KEY=" + oa + "\ncd shop\n"); Put("Downloads/note.txt", "password: Tr0ub4dor&3"); Put("Downloads/config.json", "{\"k\":\"" + an + "\"}");
            Put(".claude/projects/-shop/11.jsonl", "{\"type\":\"user\",\"timestamp\":\"2026-12-28T10:00:00Z\",\"cwd\":\"/shop\",\"message\":{\"role\":\"user\",\"content\":\"use " + st + "\"}}\n{\"type\":\"assistant\",\"cwd\":\"/shop\",\"message\":{\"content\":[]}}\n");
            var shop = Path.Combine(den, "shop"); bool Git(string a) { try { var p = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("git", "-C \"" + shop + "\" " + a) { RedirectStandardOutput = true, RedirectStandardError = true })!; p.WaitForExit(20000); return p.ExitCode == 0; } catch { return false; } }
            var git = Git("init -q") && Git("add src/pay.ts tests"); if (git) { Git("remote add origin https://me:" + gh + "@github.com/me/shop"); Check(SecretSweep.Tracked(shop) is { Count: 2 } t && t.Contains("src/pay.ts"), "what Git keeps"); Git("update-index --index-version 4"); Check(SecretSweep.Tracked(shop) is { Count: 2 } t4 && t4.Contains("tests/a.test.ts"), "and in its shorter kind of list"); }
            var sw = new SecretSweep(den, key); sw.Project(shop, default); sw.Yours(default); sw.Agents(0, default); var all = sw.Finds; SecretFind? F(string v) => all.FirstOrDefault(f => f.Print == sw.Print(v));
            Check(F(st) is { } a1 && a1.Level == (git ? "high" : "mid") && a1.Places.Any(p => p.Where == "agent") && a1.Fix.Contains("stripe"), "a key in the code, which an agent was given too: " + string.Join(", ", F(st)?.Places.Select(p => p.Where) ?? new string[0]));
            Check(F(oa) is { Level: "mid", Places.Count: 2 } o && o.Places.Any(p => p.Where == "history" && p.Line == 2), "one key in two places is one find"); Check(!git || F(gh) is { Level: "high" } g && g.Places[0].Where == "remote", "a key in the project's Git address");
            Check(F(an) is { } d && d.Places.Count == 1 && d.Places[0].Where == "download", "Downloads, and never node_modules"); Check(F("Tr0ub4dor&3") == null && F("hunter22x") is { Level: "low" } && F(R(30)) == null, "made-up ones in tests and examples don't count");
            Check(all[0].Level == (git ? "high" : "mid") && !System.Text.Json.JsonSerializer.Serialize(all).Contains(oa[12..40]), "the worst first, and never the secret itself");
            var hist = Path.Combine(den, ".zsh_history"); Check(sw.Clear(hist, sw.Print(oa)) == 1 && File.ReadAllText(hist) == "ls\ncd shop\n" && sw.Clear(Path.Combine(shop, ".env"), sw.Print(oa)) == null && F(oa)!.Places.Count == 1, "taken out of the history, and only from a history");
            Check(new SecretSweep(den, System.Security.Cryptography.RandomNumberGenerator.GetBytes(32)).Print(oa) != sw.Print(oa), "a print means nothing on another PC");
            var kept = Path.Combine(den, "kept.json"); var store = new SweepStore(kept, den, key); store.Folder(shop, true); store.Look().Wait(60000); var first = store.Shown.Count; store.Leave(sw.Print(st));
            Check(!store.Busy && first >= 3 && store.Last.Files > 3 && store.Shown.Count == first - 1 && !File.ReadAllText(kept).Contains(st[8..28]) && new SweepStore(kept, den, key).Shown.Count == first - 1, $"start to finish: {first} found, one left, and remembered without the secrets");
        }
        finally { try { foreach (var f in Directory.EnumerateFiles(den, "*", SearchOption.AllDirectories)) File.SetAttributes(f, FileAttributes.Normal); Directory.Delete(den, true); } catch { } }
        return bad;
    }
}
