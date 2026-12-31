using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using Triage.Remote;

namespace Triage.App;

/// Settings, AI: Triage from a script, and its alerts at an address of yours.
public static class ApiSettings
{
    static bool open; static string? said, sending; static string typed = "";
    static readonly List<Webhook> demo = new() { new() { Id = "a", Url = "https://hooks.slack.com/services/made/up/k3Qz", Last = "Sent at 9:41 AM" }, new() { Id = "b", Url = "https://home.example.com/api/webhook/7f2c" } };

    public static IEnumerable<UIElement?> Build(SettingsPage page, Action again, Func<string, string, UIElement> command)
    {
        var store = Demo.On ? Demo.Connector : ConnectorStore.Shared; var on = store.Scripts;
        var rows = new List<UIElement?>
        {
            Ui.Setting("Let scripts use Triage", on ? "Looking is on. Anything that changes this PC is off until you turn it on under Permissions." : "Off: the triage command can only send you alerts.",
                Ui.H(8, on ? Ui.Btn(open ? "Done" : "Permissions", () => { open = !open; again(); }) : null!, Ui.Toggle("", on, v => { store.TurnScripts(v); again(); }, "Let scripts use Triage"))),
        };
        if (on && open && store.Client(ConnectorStore.Script) is { } c) rows.AddRange(ConnectorSettings.Permissions(store, c, again));
        rows.Add(command("How this PC is doing, for a program to read", "triage overview --json"));
        rows.Add(command("Everything it can do", "triage tools"));
        rows.Add(Ui.Setting("Any program you run can use this command", "So keep changes on “Ask me” unless you need them to happen without you.", null));
        yield return Ui.Section("Scripts", "Use Triage from PowerShell, a script, or anything that can run a command.", Ui.Rows(rows));

        var hooks = Webhooks.Shared; var list = new List<UIElement?>();
        foreach (var h in Demo.On ? demo : hooks.All)
        {
            var test = Ui.Btn(sending == h.Id ? "Sending…" : "Test", async () => { if (sending != null || Demo.On) return; sending = h.Id; again(); await hooks.Test(h.Id); sending = null; again(); });
            var key = Webhook.KindOf(h.Url) != Webhook.Kinds.Plain ? null : Ui.Btn("Copy Key", () => { try { Clipboard.SetText(h.Secret); page.Shell.Toast("Copied. X-Triage-Signature is an HMAC-SHA256 of the timestamp, a dot, and the body."); } catch { page.Shell.Toast("Another app is using the clipboard. Try again."); } });
            list.Add(Ui.Setting(h.Name, h.Tail + (h.Last is { } l ? ". " + l : ". Nothing sent yet"),
                Ui.H(8, test, key!, Ui.Btn("Remove", () => { if (!Demo.On) hooks.Remove(h.Id); again(); }), Ui.Toggle("", h.On, v => { if (!Demo.On) hooks.Turn(h.Id, v); }, $"Send alerts to {h.Name}"))));
        }
        var box = Ui.Field(typed, "https://hooks.slack.com/…", 320); box.TextChanged += (_, _) => typed = box.Text;
        void Add() { if (Demo.On || typed.Trim().Length == 0) return; said = hooks.Add(typed); if (said == null) typed = ""; again(); }
        box.KeyDown += (_, e) => { if (e.Key == Key.Enter) { e.Handled = true; Add(); } };
        list.Add(Ui.Setting("Add an address", said ?? "Slack and Discord call it a webhook URL.", Ui.H(8, box, Ui.Btn("Add", Add))));
        list.Add(Ui.Setting("Where it goes", "Straight from this PC to that address: the alert's words, this PC's name, and the time.", null));
        yield return Ui.Section("Webhooks", "Sends the alerts you've turned on, and Agent Guard's, to Slack, Discord, or an address of your own.", Ui.Rows(list));
    }
}
