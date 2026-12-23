using System.IO.Pipes; using System.Text; using System.Text.Json.Nodes; using Triage; using Triage.Remote;
Asks.Door = "triage.askrig";
if (args.Length > 0 && args[0] == "ask")
{   // what the agent runs
    var ppid = File.ReadAllText("/proc/self/stat").Split(' ')[3]; var parent = File.ReadAllText($"/proc/{ppid}/cmdline").Replace('\0', ' ');
    return Asks.Cli(args, Console.In.ReadToEnd, Console.Out, parent);
}
// the app: files stand in for the person at the computer (idle) and the phone (answer)
string F(string n) => "/tmp/askrig/" + n; void L(string s) { lock (args) File.AppendAllText(F("app.log"), $"{DateTime.Now:HH:mm:ss.f} {s}\n"); }
var S = Asks.Shared; S.On = () => true; S.AwaySeconds = () => 120; S.Idle = () => double.Parse(File.ReadAllText(F("idle")));
S.Gone = id => L("gone");
S.Tell = a => { L($"told {a.Kind} short={a.Short} | {a.Title} | {a.Text.Replace("\n", "⏎")} | {string.Join("/", a.Choices.SelectMany(c => c.Options))}");
    _ = Task.Run(async () => { await Task.Delay(2500); var t = File.ReadAllText(F("answer")).Trim(); if (t.Length == 0) return;
        try { S.Answer(a.Id, (JsonObject)JsonNode.Parse(t)!); L("answered"); } catch (RemoteError e) { L("refused: " + e.Message); }
        try { S.Answer(a.Id, (JsonObject)JsonNode.Parse(t)!); L("ANSWERED TWICE"); } catch (RemoteError) { L("second answer refused"); } });
    return Task.FromResult(true); };
L("up");
while (true) { var p = new NamedPipeServerStream(Asks.Door, PipeDirection.InOut, 20, PipeTransmissionMode.Byte, PipeOptions.Asynchronous); await p.WaitForConnectionAsync();
    _ = Task.Run(async () => { using (p) try { var ms = new MemoryStream(); var b = new byte[4096]; while (true) { var n = await p.ReadAsync(b); if (n <= 0) break; ms.Write(b, 0, n); if (Array.IndexOf(b, (byte)'\n', 0, n) >= 0) break; }
        if (Ask.From_(JsonNode.Parse(Encoding.UTF8.GetString(ms.ToArray()))?["ask"]) is { } a) await Asks.Serve(p, a); } catch (Exception e) { L("serve: " + e.GetType().Name); } }); }
