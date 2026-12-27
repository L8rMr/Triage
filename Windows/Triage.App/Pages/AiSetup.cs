using System;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Triage.Cloud;
using Triage.Remote;

namespace Triage.App;

/// "Get a tap on your phone when Claude Code needs you": one guided window, four steps. Same as the Mac's AISetupSheet.
public static class AiSetup
{
    /// "Alerts wait until you've been away from this PC for 2 minutes."
    public static string AwayRule => AiPrefs.AwaySeconds == 0 ? "Alerts always go out, even while you're at this PC."
        : $"Alerts wait until you've been away from this PC for {AiPrefs.AwayText(AiPrefs.AwaySeconds)}.";

    /// How long the keyboard and mouse have to be still before you count as away: a few usual times, or your own.
    public static UIElement AwayPicker(Action? changed = null)
    {
        var own = !AiPrefs.AwayChoices.Contains(AiPrefs.AwaySeconds);
        var n = Ui.Field($"{AiPrefs.AwaySeconds}", null, 64); System.Windows.Automation.AutomationProperties.SetName(n, "Seconds away");
        var mine = Ui.H(6, n, Ui.T("seconds", 13, color: Look.Secondary)); mine.Margin = new Thickness(0, 0, 8, 0); mine.Visibility = own ? Visibility.Visible : Visibility.Collapsed;
        void Take() { if (int.TryParse(n.Text.Trim(), out var v) && v != AiPrefs.AwaySeconds) { AiPrefs.AwaySeconds = v; changed?.Invoke(); } n.Text = $"{AiPrefs.AwaySeconds}"; }
        n.LostFocus += (_, _) => Take();
        n.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) Take(); };
        var pick = Ui.Combo(AiPrefs.AwayChoices.Select(s => (s, AiPrefs.AwayText(s))).Append((-1, "Custom…")), own ? -1 : AiPrefs.AwaySeconds, s =>
        {
            mine.Visibility = s < 0 ? Visibility.Visible : Visibility.Collapsed;
            if (s < 0) { n.Text = $"{AiPrefs.AwaySeconds}"; n.Focus(); n.SelectAll(); }
            else if (s != AiPrefs.AwaySeconds) { AiPrefs.AwaySeconds = s; changed?.Invoke(); }
        }, 140, "How long away");
        return Ui.H(0, mine, pick);
    }

    /// "Last from Claude Code: skipped, you were at the PC (12:41 PM)", or null before the first one.
    public static string? LastLine(string name)
    {
        if (AiPrefs.Last(name) is not { } l) return null;
        var i = l.IndexOf(" · ", StringComparison.Ordinal);
        return i < 0 ? $"Last from {name}: {l}" : $"Last from {name}: {l[(i + 3)..].Replace(" — ", ", ")} ({l[..i]})";
    }

    static Window? open;

    public static void Show(Shell shell)
    {
        if (open != null) { open.Activate(); return; }
        var w = Win.Make(shell, "AI alerts", 600, double.NaN, new Border());
        open = w;
        string? said = null;
        void Fill()
        {
            var r = RemoteServer.Shared;
            AiConnect.Exe = Flavor.Exe;
            var claude = AiConnect.Found().FirstOrDefault(t => t.Id == "claude");
            var connected = claude != null && AiConnect.IsConnected(claude);
            var tested = AiAlerts.Shared.Last?.StartsWith("Sent", StringComparison.Ordinal) == true;
            var cloud = CloudKitWeb.Shared.HasToken;

            var v = Ui.V(0,
                Ui.T("Get a tap on your phone when Claude Code needs you", 20, FontWeights.SemiBold, wrap: true),
                Ui.T($"Its questions buzz your {Phone.Word}, so you can step away while it works. Four steps, about a minute.", 13, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(0, 4, 0, 14)),
                Ui.Rows(Step(1, $"Let your {Phone.Word} see this PC", r.Mode != RemoteMode.Off, "Looking is enough for alerts.", Ui.Btn("Turn On", () => { r.Mode = RemoteMode.View; Fill(); })),
                    Step(2, $"Pair your {Phone.Word}", r.Devices.Count > 0, r.Devices.Count == 0 ? $"Open Triage on your {Phone.Word} and pick this PC. Type the 6-digit code this PC shows." : $"Paired with {string.Join(", ", r.Devices.Select(d => d.Name))}.", null),
                    Phone.HasIPhone && CloudKitWeb.Shared.Configured && !cloud ? Ui.Item(Ui.Icon("info", 16, Look.Secondary), "For alerts with the phone app closed", "Sign this PC in to iCloud (Settings, Phone) with the same Apple Account as your iPhone.") : null,
                    Step(3, "Connect Claude Code", connected, claude == null ? "Claude Code isn't on this PC yet. Install it, then come back here." : said ?? "Adds Triage to Claude Code's instructions, and lets it speak up.",
                        claude == null ? null : Ui.Btn("Connect", () =>
                        {
                            if (!System.IO.File.Exists(SettingsPage.CmdFile)) SettingsPage.InstallCommand();
                            said = AiConnect.Connect(claude) ? "Connected." : "Triage couldn't write to Claude Code's settings. Settings, AI has a line to copy instead.";
                            Fill();
                        })),
                    Step(4, "Send a test", tested, AiAlerts.Shared.Last ?? $"Your {Phone.Word} should buzz within a few seconds.", Ui.Btn(tested ? "Send Another" : "Send a Test", async () => { await AiAlerts.Shared.SendTest(); Fill(); })),
                    Ui.Setting("Once you've been away for", $"{AwayRule} {LastLine("Claude Code") ?? "Nothing sent yet"}.", AwayPicker(Fill))),
                Ui.Row(Ui.Link("All AI Settings", () => { w.Close(); shell.Go("settings:ai"); }), Ui.Btn("Done", w.Close, primary: true)).Also(x => x.Margin = new Thickness(0, 16, 0, 0)));
            Win.Set(w, new Border { Child = v, Padding = new Thickness(24, 6, 24, 22) });
        }
        void Changed() => w.Dispatcher.BeginInvoke(Fill);
        RemoteServer.Shared.Changed += Changed;
        AiAlerts.Shared.Changed += Changed;
        AiPrefs.LastChanged += Changed;
        w.Closed += (_, _) => { RemoteServer.Shared.Changed -= Changed; AiAlerts.Shared.Changed -= Changed; AiPrefs.LastChanged -= Changed; open = null; };
        Fill();
        w.Show();
    }

    static UIElement Step(int n, string title, bool done, string detail, UIElement? action)
    {
        var badge = done ? Ui.Icon("check", 18, Look.Good) : Ui.T($"{n}", 16, FontWeights.SemiBold, Look.Accent);
        var box = new Grid { Width = 20, Children = { badge } }; badge.HorizontalAlignment = HorizontalAlignment.Center;
        System.Windows.Automation.AutomationProperties.SetName(box, done ? $"Step {n}, done" : $"Step {n}");
        return Ui.Item(box, title, detail, done && n != 4 ? null : action);
    }
}
