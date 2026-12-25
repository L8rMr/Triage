using Triage.Remote;

namespace Triage;

/// An agent stopped just after you left. The Mac runs the same cases (--ask-check).
public static class LaterTests
{
    public static int Run()
    {
        var bad = 0;
        void Check(bool ok, string what) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} ask: {what}"); if (!ok) bad++; }
        Ask A(string kind, string title, string text) => new(Ask.NewId(kind, text, false), "Codex", kind, title, text, "shop", new(), false, true);
        Ask r = A("reply", "Codex is done", "All done"), p = A("permission", "Codex wants to run", "npm test");
        var l = new AskLater();
        List<AskLater.Entry> Due(double t, double idle, bool holding = false) => l.Due(t, idle, 120, (_, _) => holding);
        l.Add(r, 1000, "PC"); Check(Due(1060, 70).Count == 0 && l.Count == 1, "a minute after you left, not yet");
        var d = Due(1110, 120); Check(d.Count == 1 && d[0].Title == "Codex is done" && Due(1200, 210).Count == 0, "two minutes after, once");
        Check(l.Told("Codex", 1130, 140) && !l.Told("Codex", 1130, 5) && !l.Told("Claude Code", 1130, 140), "\"still waiting\" right after isn't a second ping");
        l.Add(r, 1000, "PC"); Check(Due(1100, 80).Count == 0 && Due(1140, 120).Count == 1, "finished, and you left 20 seconds later");
        l.Add(r, 1000, "PC"); Check(Due(1100, 5).Count == 0 && l.Count == 0, "still using the PC: you've seen it");
        l.Add(p, 1000, "PC"); Check(Due(1100, 90).Count == 0 && l.Count == 0, "answered at the desk, then left: nothing");
        l.Add(p, 1000, "PC"); l.Add(r, 1050, "PC"); l.Add("Codex", "x", "y", 1051); d = Due(1180, 200);
        Check(d.Count == 1 && d[0].Title == "Codex is done", "only the newest from one agent, and the one that says most");
        l.Add("Codex", "x", "y", 1000); l.Add(p, 1001, "PC"); d = Due(1130, 200);
        Check(d.Count == 1 && d[0].Message == "Waiting at the PC: npm test", "a question says it's waiting at the PC");
        l.Add(p, 1000, "PC"); Check(Due(1130, 200, true).Count == 0 && l.Count == 0, "already asking through the phone: no second buzz");
        l.Add(r, 1000, "PC"); Check(Due(4700, 3800).Count == 0, "an hour old isn't news");
        var s = new Asks { On = () => true, Idle = () => 5 }; var missed = 0; s.Missed = _ => missed++;
        s.Wait(r, default).Wait(); s.On = () => false; s.Wait(p, default).Wait(); s.On = () => true; s.Idle = () => 600; s.Wait(p, default).Wait();
        Check(missed == 3, "what couldn't be asked is passed on, not dropped");
        // two conversations with the same agent
        Ask Said(string id) => AskFormat.Read("Codex", new System.Text.Json.Nodes.JsonObject { ["hook_event_name"] = "Stop", ["last_assistant_message"] = $"Done in {id}", ["cwd"] = "/me/shop", ["session_id"] = id })!;
        l.Add(Said("one"), 1000, "PC"); l.Add(Said("two"), 1001, "PC"); d = l.Due(1130, 200, 120, (_, c) => c == "one");
        Check(d.Count == 1 && d[0].Message == "Done in two" && Ask.From_(Said("one").Json())!.Session == "one", "one conversation waiting on the phone doesn't silence another");
        double idle = 600; var t = new Asks { On = () => true, Idle = () => idle, Tell = _ => Task.FromResult(true) }; var w = t.Wait(Said("one"), default); Thread.Sleep(300);
        Check(t.Holding("Codex", "one") && !t.Holding("Codex", "two") && t.Holding("Codex") && !t.Holding("Claude Code"), "and it knows which one is waiting"); idle = 1; w.Wait();
        Check(Ancestry.Shared("\"C:\\x\\codex.exe\" app-server --listen") && Ancestry.Shared("/x/codex app-server") && !Ancestry.Shared("codex exec \"fix app-server\""), "the server every Codex window shares belongs to none of them");
        // Claude Code in the Claude desktop app or VS Code is somebody; a script isn't
        Func<string, string?> Env(string entry, string? attended = null) => k => k == "CLAUDE_CODE_ENTRYPOINT" ? entry : k == "CLAUDE_CODE_SESSION_ATTENDED" ? attended : null;
        Check(new[] { "claude-desktop", "claude-desktop-3p", "claude-vscode" }.All(e => !AskFormat.Unattended("Claude Code", Env(e, "0"), "")) && !AskFormat.Unattended("Claude Code", Env("cli"), "")
            && AskFormat.Unattended("Claude Code", Env("sdk-cli"), "") && AskFormat.Unattended("Claude Code", Env("sdk-ts"), "") && AskFormat.Unattended("Claude Code", Env("cli", "0"), ""), "Claude Code in a window is somebody, a script isn't");
        var hook = new System.Text.Json.Nodes.JsonObject { ["hook_event_name"] = "PermissionRequest", ["tool_name"] = "Bash", ["tool_input"] = new System.Text.Json.Nodes.JsonObject { ["command"] = "npm test" } };
        Check(AskFormat.Read("Claude Code", hook, true)!.Blocks && !AskFormat.Read("Claude Code", hook)!.Blocks, "in a window it's only held while you're away");
        var said = AskFormat.Read("Claude Code", new System.Text.Json.Nodes.JsonObject { ["hook_event_name"] = "PermissionRequest", ["tool_name"] = "Bash", ["tool_input"] = new System.Text.Json.Nodes.JsonObject { ["command"] = "npm test", ["description"] = "Run the tests" } })!;
        Check(said.About == "Run the tests" && Ask.From_(said.Json())!.About == "Run the tests" && AskFormat.Read("Claude Code", hook)!.About == "", "the agent's own words go along, when it gave some");
        return bad;
    }
}
