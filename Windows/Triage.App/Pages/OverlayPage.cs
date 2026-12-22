using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Security.Principal;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

/// Game Overlay: what it shows, where it sits, and the shortcuts, with a preview that's the real bar.
public sealed class OverlayPage : PageBase
{
    string? game;           // whose layout is being changed; null: every game's
    int recording;          // the shortcut waiting for its new keys

    public OverlayPage(Shell s) : base(s)
    {
        Focusable = true;
        Loaded += (_, _) => { GameOverlay.Changed += Again; Render(); };
        Unloaded += (_, _) => { GameOverlay.Changed -= Again; if (GameOverlay.Placing) GameOverlay.Place(false); recording = 0; };
        PreviewKeyDown += Record;
    }
    void Again() => Dispatcher.BeginInvoke(RenderKeepingScroll);

    OverlayLayout Now => OverlayLayout.For(game);
    void Change(OverlayLayout l) { l.Save(game); GameOverlay.Refresh(); RenderKeepingScroll(); }

    static readonly GameStats.Now Sample = new("game", 1, new(144, 97, 6.9), 38, 14.2 * 1073741824, 32.0 * 1073741824, new(72, 7.1 * 1073741824, 12.0 * 1073741824, 67, 41), 2_400_000, 180_000);

    static UIElement Row(string title, string sub, UIElement right) => Ui.Row(Ui.V(2, Ui.T(title, 13, FontWeights.Medium), sub.Length > 0 ? Ui.T(sub, 11, color: Look.Secondary, wrap: true) : new StackPanel()), right);
    static UIElement Card(string title, params UIElement[] rows)
    {
        var v = new StackPanel();
        foreach (var r in rows) { if (v.Children.Count > 0) v.Children.Add(new Border { Height = 1, Background = Look.Faint, Margin = new Thickness(0, 10, 0, 10) }); v.Children.Add(r); }
        return Ui.V(8, Ui.Caps(title), Ui.Card(v, 14)).Also(x => x.Margin = new Thickness(0, 18, 0, 0));
    }

    protected override UIElement Build()
    {
        var l = Now;
        var col = new StackPanel();
        col.Children.Add(Ui.Row(ToolPages.Title("overlay"), Ui.Btn(GameOverlay.On ? "Hide Overlay" : "Show Overlay", GameOverlay.Toggle, primary: true)));

        if (!FrameWatch.Allowed())
        {
            var pending = Store.Bool("overlay.asked");
            col.Children.Add(Ui.Card(Row(pending ? "Sign out of Windows and back in to see FPS" : "Windows needs your OK to share FPS",
                pending ? "Windows gives the permission the next time you sign in. Everything else on the bar works now."
                        : "Once: Windows asks, then you sign out and back in. It lets your account read performance timing, nothing else. The other stats work without it.",
                Ui.Btn(pending ? "Ask again" : "Set Up", SetUp, small: true)), 14).Also(c => c.Margin = new Thickness(0, 16, 0, 0)));
        }
        else if (GameOverlay.On && FrameWatch.Shared.Problem is { } p) col.Children.Add(Ui.T($"FPS isn't available: {p}.", 12, color: Look.Warn, wrap: true).Also(t => t.Margin = new Thickness(0, 14, 0, 0)));

        // the real bar with made-up numbers, on something as busy as a game
        var bar = new OverlayBar(l); bar.Show(Sample);
        bar.HorizontalAlignment = HorizontalAlignment.Center; bar.VerticalAlignment = VerticalAlignment.Center; bar.Margin = new Thickness(14);
        col.Children.Add(new Border
        {
            Child = new Viewbox { Child = bar, Stretch = Stretch.Uniform, StretchDirection = StretchDirection.DownOnly }, MinHeight = 90, CornerRadius = new CornerRadius(Look.Radius), Margin = new Thickness(0, 16, 0, 0),
            Background = new LinearGradientBrush(new GradientStopCollection { new(Color.FromRgb(0x2B, 0x4C, 0x7E), 0), new(Color.FromRgb(0x8A, 0x5A, 0x44), 0.55), new(Color.FromRgb(0xD9, 0xA0, 0x5B), 1) }, 20),
        });

        var games = OverlayLayout.Games.Take(5).ToList();
        if (games.Count > 0)
        {
            var pick = new List<(string, string)> { ("", "Every game") };
            pick.AddRange(games.Select(g => (g, OverlayLayout.HasOwn(g) ? g + " •" : g)));
            col.Children.Add(Card("Layout for", Row(game == null ? "Every game" : game, game == null ? "Used unless a game has its own. Full-screen games show up here after you've played with the overlay on." : OverlayLayout.HasOwn(game) ? "This game has its own layout." : "Same as every game, until you change something here.",
                Ui.H(8, Ui.Segments(pick, game ?? "", g => { game = g.Length == 0 ? null : g; Render(); }), game != null && OverlayLayout.HasOwn(game) ? Ui.Btn("Use Every Game's", () => { OverlayLayout.Forget(game!); GameOverlay.Refresh(); Render(); }, small: true) : new StackPanel()))));
        }

        var preset = OverlayLayout.Presets.FirstOrDefault(p => p.Stats.SequenceEqual(l.Stats)).Id ?? "";
        var stats = new List<UIElement> { Row("Start from", "Then change anything below.", Ui.Segments(OverlayLayout.Presets.Select(p => (p.Id, p.Name)).ToList(), preset, id => Change(Now with { Stats = OverlayLayout.Presets.First(p => p.Id == id).Stats.ToList() }))) };
        foreach (var id in l.Stats.Concat(OverlayLayout.All.Select(a => a.Id).Where(a => !l.Stats.Contains(a))))
        {
            var i = l.Stats.IndexOf(id); var name = OverlayLayout.All.First(a => a.Id == id).Name; var x = id;
            stats.Add(Ui.Row(Ui.Toggle(name, i >= 0, on => Change(Now.Toggle(x, on))),
                i < 0 ? null : Ui.H(6, Ui.Btn("↑", () => Change(Now.Move(x, -1)), small: true).Also(b => { b.IsEnabled = i > 0; System.Windows.Automation.AutomationProperties.SetName(b, $"Move {name} earlier"); }),
                    Ui.Btn("↓", () => Change(Now.Move(x, 1)), small: true).Also(b => { b.IsEnabled = i < l.Stats.Count - 1; System.Windows.Automation.AutomationProperties.SetName(b, $"Move {name} later"); }))));
        }
        col.Children.Add(Card("Stats", stats.ToArray()));

        col.Children.Add(Card("Look and place",
            Row("Spot", l.Spot == "free" ? "Where you dragged it." : "On whichever screen the game is.", Ui.Segments(OverlayLayout.Spots.ToList(), l.Spot, s => Change(Now with { Spot = s }))),
            Row("Drag it anywhere", GameOverlay.Placing ? "Drag the bar with the mouse, then click Done." : "", Ui.Btn(GameOverlay.Placing ? "Done" : "Drag It", () => GameOverlay.Place(!GameOverlay.Placing), small: true)),
            Row("Size", "", Ui.Segments(new List<(double, string)> { (12, "Small"), (14, "Medium"), (18, "Large"), (24, "Huge") }, l.Size, s => Change(Now with { Size = s }))),
            Row("Background", "", Ui.Segments(new List<(double, string)> { (0, "None"), (0.35, "Light"), (0.6, "Medium"), (0.9, "Solid") }, l.Back, b => Change(Now with { Back = b }))),
            Row("Shape", "", Ui.Segments(new List<(bool, string)> { (false, "One line"), (true, "Stacked") }, l.Stacked, s => Change(Now with { Stacked = s })))));

        col.Children.Add(Card("Shortcuts", Hotkeys.Own.Select(h => Row(h.what, Hotkeys.Failed.Contains(Hotkeys.KeysOf(h.id)) ? "Another app is using these keys. Pick others." : recording == h.id ? "Hold Ctrl, Alt, or Shift and press a key. Esc keeps the old one." : "",
            Ui.H(8, Ui.Toggle("", Hotkeys.IsOn(h.id), on => { Hotkeys.Set(h.id, on); Render(); }).Also(t => System.Windows.Automation.AutomationProperties.SetName(t, h.what)),
                Ui.Btn(recording == h.id ? "Press keys…" : Hotkeys.KeysOf(h.id), () => { recording = recording == h.id ? 0 : h.id; Render(); Focus(); Keyboard.Focus(this); }, small: true)))).ToArray()));

        col.Children.Add(Ui.T("Works in borderless and windowed games. Some older games in true full screen draw over everything, this bar included: use Game Stats in the phone app for those. Triage never touches the game itself.", 11, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(2, 14, 0, 0)));
        return Ui.Scroll(col);
    }

    void Record(object _, KeyEventArgs e)
    {
        if (recording == 0) return;
        e.Handled = true;
        var k = e.Key == Key.System ? e.SystemKey : e.Key;
        if (k is Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt or Key.LeftShift or Key.RightShift or Key.LWin or Key.RWin) return;
        if (k != Key.Escape)
        {
            var keys = Hotkeys.Describe(Keyboard.Modifiers, k);
            if (keys == null) { Shell.Toast("Use Ctrl, Alt, or Shift with a letter, number, or F key"); return; }
            if (!Hotkeys.Change(recording, keys)) Shell.Toast($"{keys} is taken by another app");
        }
        recording = 0;
        Render();
    }

    void SetUp()
    {
        using var me = WindowsIdentity.GetCurrent();
        // by number, not name: the group is called something else in every language
        var script = $"try {{ Add-LocalGroupMember -SID 'S-1-5-32-559' -Member '{me.User!.Value}' -ErrorAction Stop }} catch {{ if ($_.FullyQualifiedErrorId -notlike '*MemberExists*') {{ exit 1 }} }}";
        try
        {
            var p = Process.Start(new ProcessStartInfo("powershell.exe", $"-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand {Convert.ToBase64String(System.Text.Encoding.Unicode.GetBytes(script))}")
                { Verb = "runas", UseShellExecute = true, WindowStyle = ProcessWindowStyle.Hidden });
            Work(() => { p?.WaitForExit(30_000); return p is { HasExited: true, ExitCode: 0 }; }, ok =>
            {
                if (ok) Store.Set("overlay.asked", true);
                Shell.Toast(ok ? "Done. Sign out of Windows and back in, and FPS shows up." : "Windows didn't accept it. Try again in a minute.");
                Render();
            });
        }
        catch (System.ComponentModel.Win32Exception) { Shell.Toast("Windows asked for permission and didn't get it. Click Set Up to try again."); }
    }
}
