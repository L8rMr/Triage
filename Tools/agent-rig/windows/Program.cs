using System.Text.Json.Nodes;
using Triage;
using Triage.Remote;

// The running Triage, with only the person and the phone made up: its own pipe, its own rules, its own hooks written into
// Claude Code's and Codex's settings, pointing at the real Triage.exe. Files stand in for how long the keyboard has been
// still (idle) and what the phone says (answer).
var root = args[0]; var exe = args[1];
string F(string n) => Path.Combine(root, n);
void L(string s) { lock (args) File.AppendAllText(F("app.log"), $"{DateTime.Now:HH:mm:ss.f} {s}\n"); }
string Read(string n) { for (var i = 0; ; i++) try { return File.ReadAllText(F(n)).Trim(); } catch when (i < 20) { Thread.Sleep(20); } }

AiConnect.UserHome = F("home"); AiConnect.Exe = exe; AiPrefs.Answer = true; AiPrefs.Reply = true;
foreach (var t in AiConnect.All.Where(t => t.Id is "claude" or "codex")) L($"connect {t.Id}: {AiConnect.Connect(t)}");
AiAlerts.Shared.Start();
var s = Asks.Shared;
s.On = () => true; s.AwaySeconds = () => 120; s.Idle = () => double.Parse(Read("idle"));
s.Gone = _ => L("gone");
s.Plain = e => { L($"plain {e.Title} | {e.Message}"); return Task.CompletedTask; };
s.Tell = a =>
{
    L($"told {a.Kind} | {a.Title} | {a.Text.Replace("\n", "⏎")}");
    _ = Task.Run(async () =>
    {
        await Task.Delay(2500);
        var t = Read("answer"); if (t.Length == 0) return;
        try { s.Answer(a.Id, (JsonObject)JsonNode.Parse(t)!); L("answered"); } catch (RemoteError e) { L("refused: " + e.Message); }
        try { s.Answer(a.Id, (JsonObject)JsonNode.Parse(t)!); L("ANSWERED TWICE"); } catch (RemoteError) { L("second answer refused"); }
    });
    return Task.FromResult(true);
};
L("up");
Thread.Sleep(Timeout.Infinite);
