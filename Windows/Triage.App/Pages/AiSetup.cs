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
    /// "Real pings wait until you've been away from this PC for 2 minutes."
    public static string AwayRule => AiPrefs.AwaySeconds == 0 ? "Real pings always go out, even while you're at this PC."
        : $"Real pings wait until you've been away from this PC for {AiPrefs.AwayText(AiPrefs.AwaySeconds)}.";

    /// How long the keyboard and mouse have to be still before you count as away: a few usual times, or your own.
    public static UIElement AwayPicker(Action? changed = null)
    {
        var pick = new ComboBox { Width = 130, FontSize = 12 };
        var own = !AiPrefs.AwayChoices.Contains(AiPrefs.AwaySeconds);
        foreach (var s in AiPrefs.AwayChoices) pick.Items.Add(new ComboBoxItem { Content = AiPrefs.AwayText(s), Tag = s, IsSelected = !own && AiPrefs.AwaySeconds == s });
        pick.Items.Add(new ComboBoxItem { Content = "Custom…", Tag = -1, IsSelected = own });
        System.Windows.Automation.AutomationProperties.SetName(pick, "How long away");
        var n = new TextBox { Text = $"{AiPrefs.AwaySeconds}", Width = 56, FontSize = 12, Padding = new Thickness(6, 4, 6, 4), TextAlignment = TextAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
        System.Windows.Automation.AutomationProperties.SetName(n, "Seconds away");
        var mine = Ui.H(6, n, Ui.T("seconds", 12, color: Look.Secondary)); mine.Margin = new Thickness(0, 0, 8, 0); mine.Visibility = own ? Visibility.Visible : Visibility.Collapsed;
        void Take() { if (int.TryParse(n.Text.Trim(), out var v) && v != AiPrefs.AwaySeconds) { AiPrefs.AwaySeconds = v; changed?.Invoke(); } n.Text = $"{AiPrefs.AwaySeconds}"; }
        n.LostFocus += (_, _) => Take();
        n.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) Take(); };
        pick.SelectionChanged += (_, _) =>
        {
            if (pick.SelectedItem is not ComboBoxItem { Tag: int s }) return;
            mine.Visibility = s < 0 ? Visibility.Visible : Visibility.Collapsed;
            if (s < 0) { n.Text = $"{AiPrefs.AwaySeconds}"; n.Focus(); n.SelectAll(); }
            else if (s != AiPrefs.AwaySeconds) { AiPrefs.AwaySeconds = s; changed?.Invoke(); }
        };
        return Ui.H(0, mine, pick);
    }

    /// "Last ping from Claude Code: skipped — you were at the PC (12:41 PM)", or null before the first one.
    public static string? LastLine(string name)
    {
        if (AiPrefs.Last(name) is not { } l) return null;
        var i = l.IndexOf(" · ", StringComparison.Ordinal);
        return i < 0 ? $"Last ping from {name}: {l}" : $"Last ping from {name}: {l[(i + 3)..]} ({l[..i]})";
    }

    static Window? open;

    public static void Show(Shell shell)
    {
        if (open != null) { open.Activate(); return; }
        var w = new Window
        {
            Owner = shell, Title = "AI alerts", Width = 600, SizeToContent = SizeToContent.Height, ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterOwner, Background = Look.Bg, FontFamily = Look.Font, Foreground = Look.Text,
        };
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

            var v = Ui.V(14,
                Ui.H(12, Ui.Icon("iphone", 24, Look.Accent), Ui.V(2,
                    Ui.T("Get a tap on your phone when Claude Code needs you", 18, FontWeights.Bold, wrap: true).Also(t => t.MaxWidth = 500),
                    Ui.T($"Permission prompts and questions buzz your {Phone.Word}, so you can step away while it works. Four steps, about a minute.", 12, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 500))),
                Step(1, $"Turn on {Phone.Word} access", r.Mode != RemoteMode.Off, $"Lets your paired {Phone.Word} connect to this PC. View only is enough for alerts.",
                    Ui.Btn("Turn on", () => { r.Mode = RemoteMode.View; Fill(); }, small: true)),
                Phone.HasIPhone && CloudKitWeb.Shared.Configured ? Ui.H(8, Ui.Icon(cloud ? "checkmark.circle" : "network", 13, cloud ? Look.Good : Look.Secondary),
                    Ui.T("To get alerts with the phone app closed, sign this PC in to iCloud (Settings › iPhone) with the same Apple Account as your iPhone.", 11, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 470))
                    .Also(x => x.Margin = new Thickness(40, -6, 0, 0)) : null,
                Step(2, $"Pair your {Phone.Word}", r.Devices.Count > 0,
                    r.Devices.Count == 0 ? $"Open Triage on your {Phone.Word} and pick this PC. Type the 6-digit code this PC shows." : $"Paired with {string.Join(", ", r.Devices.Select(d => d.Name))}.", null),
                Step(3, "Connect Claude Code", connected,
                    claude == null ? "Claude Code isn't on this PC yet. Install it, then come back here." : said ?? "Adds Triage to Claude Code's instructions and turns on its notification hook.",
                    claude == null ? null : Ui.Btn("Connect", () =>
                    {
                        if (!System.IO.File.Exists(SettingsPage.CmdFile)) SettingsPage.InstallCommand();
                        said = AiConnect.Connect(claude) ? "Connected." : $"Couldn't write to Claude Code's settings. Settings › {Phone.Section} has a line to copy instead.";
                        Fill();
                    }, small: true)),
                Step(4, "Send a test", tested, AiAlerts.Shared.Last ?? $"Your {Phone.Word} should buzz within a few seconds.",
                    Ui.Btn(tested ? "Send another" : "Send a test", async () => { await AiAlerts.Shared.SendTest(); Fill(); }, small: true)),
                RuleBox(Fill),
                Ui.Row(Ui.Btn("All AI alert settings", () => { w.Close(); shell.Go("settings:iphone"); }, small: true),
                    Ui.Btn("Done", w.Close, primary: true, small: true)));
            w.Content = new Border { Child = v, Padding = new Thickness(24) };
        }
        void Changed() => w.Dispatcher.BeginInvoke(Fill);
        RemoteServer.Shared.Changed += Changed;
        AiAlerts.Shared.Changed += Changed;
        AiPrefs.LastChanged += Changed;
        w.Closed += (_, _) => { RemoteServer.Shared.Changed -= Changed; AiAlerts.Shared.Changed -= Changed; AiPrefs.LastChanged -= Changed; open = null; };
        Fill();
        w.Show();
    }

    /// The away rule said out loud, the picker to change it, and the last real ping.
    static UIElement RuleBox(Action refill)
    {
        var away = AwayPicker(refill);
        var line = LastLine("Claude Code") ?? "Last ping from Claude Code: none yet";
        var dot = new System.Windows.Shapes.Ellipse { Width = 7, Height = 7, VerticalAlignment = VerticalAlignment.Center,
            Fill = line.Contains("skipped") || line.Contains("not sent") ? Look.Heat : line.Contains(": sent") ? Look.Good : Look.Secondary };
        return Ui.Card(Ui.V(8,
            Ui.T(AwayRule + (AiPrefs.AwaySeconds == 0 ? "" : " Change this ↓"), 12, FontWeights.SemiBold, wrap: true),
            away,
            Ui.H(8, dot, Ui.T(line, 12, color: Look.Secondary, wrap: true))), 12);
    }

    static UIElement Step(int n, string title, bool done, string detail, UIElement? action)
    {
        var badge = new Border
        {
            Width = 28, Height = 28, CornerRadius = new CornerRadius(14), Background = done ? Look.Good : Look.Faint, VerticalAlignment = VerticalAlignment.Top,
            Child = done ? Ui.Icon("checkmark.circle", 13, Brushes.White).Also(i => { i.HorizontalAlignment = HorizontalAlignment.Center; i.VerticalAlignment = VerticalAlignment.Center; })
                         : Ui.T(n.ToString(), 13, FontWeights.Bold, Look.Accent).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.VerticalAlignment = VerticalAlignment.Center; }),
        };
        System.Windows.Automation.AutomationProperties.SetName(badge, done ? $"Step {n}, done" : $"Step {n}");
        var text = Ui.V(2, Ui.T(title, 14, FontWeights.SemiBold), Ui.T(detail, 12, color: Look.Secondary, wrap: true).Also(t => t.MaxWidth = 400));
        return Ui.Row(Ui.H(12, badge, text), done ? null : action);
    }
}
