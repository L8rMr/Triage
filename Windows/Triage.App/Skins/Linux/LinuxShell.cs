using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class LinuxSkin { public override ShellView MakeShell(Shell shell) => new LinuxShell(shell, this); }

/// A split window: the sidebar with its own header bar, every place, and the heartbeat at its foot; then the page under a header bar with
/// its name in the middle. Files brings its own header bar, because its buttons belong there.
sealed class LinuxShell : ShellView
{
    readonly LinuxSkin k; readonly StackPanel list = new() { Margin = new Thickness(6, 6, 6, 6) }; readonly Grid header = new() { Height = 47 }, page = new(); readonly Border beat, under, find; readonly TextBlock title, bpm, word; readonly Press back; readonly ColumnDefinition side;
    string route = "home", drawn = ""; int alerts = -1; bool seeking;
    public double SideWide => side.Width.Value;
    /// The page has a bar along the bottom, so a message goes over it.
    public bool HasFoot => Ui.Find<FrameworkElement>(Host, e => e.Tag as string == "foot") != null;

    public LinuxShell(Shell shell, LinuxSkin skin) : base(shell)
    {
        k = skin; Background = Ground.Under(k.T.Bg); side = new ColumnDefinition { Width = new GridLength(Math.Round(232 * Math.Min(1.25, LinuxSkin.Big))) }; ColumnDefinitions.Add(side); ColumnDefinitions.Add(new ColumnDefinition());

        // the sidebar: search, the name with the computer under it, and one menu
        var bar = new Grid { Height = 47, Background = Brushes.Transparent }; Caption.Drag(bar, shell); var look = Ui.IconBtn("search", Seek, "Search (Ctrl+K)"); look.HorizontalAlignment = HorizontalAlignment.Left; look.Margin = new Thickness(7, 0, 0, 0); bar.Children.Add(look);
        Press menu = null!; menu = (Press)Ui.IconBtn("list", () => Nav.Open(menu, Menu()), "Main menu"); menu.Content = new Sketch(16, 16, 16, new Sketch.Stroke("M2.5 4H13.5M2.5 8H13.5M2.5 12H13.5", 2, k.T.Ink)); menu.HorizontalAlignment = HorizontalAlignment.Right; menu.Margin = new Thickness(0, 0, 7, 0); bar.Children.Add(menu);
        var name = k.Small(Vitals.Computer); name.MaxWidth = 110 * LinuxSkin.Big; var under2 = Ui.H(4, name, k.Icon("down", 9, Skin.B(k.T.Dim)).Also(i => i.Width = i.Height = 10)); under2.HorizontalAlignment = HorizontalAlignment.Center; var two = Ui.V(-1, k.Say("Triage", 14.67, true).Also(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.LineHeight = 18 * Math.Min(1.2, Look.TextScale); }), under2); Press who = null!; who = new Press(Part.Link, two, () => Nav.Open(who, Nav.Computers(shell)), $"{Vitals.Computer}. This PC, and your phones") { Height = 40, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }; bar.Children.Add(who);
        bpm = k.Say("", 14.67, true); word = k.Dim(""); var says = new DockPanel { Margin = new Thickness(17, 7, 16, 0) }; var go = k.Go(); DockPanel.SetDock(go, Dock.Right); says.Children.Add(go); says.Children.Add(Ui.H(8, bpm, word)); var pulse = new Press(Part.Act, new StackPanel { Children = { says, k.Trace(Ui.Pulse(PulseSize.Rule), 54) } }, () => shell.Go("heart"), "Heart") { Padding = default, VerticalContentAlignment = VerticalAlignment.Stretch, ToolTip = "Open Heart" };
        beat = new Border { Child = pulse, BorderBrush = Skin.B(k.Between), BorderThickness = new Thickness(0, 1, 0, 0) }; pulse.Changed += s => beat.Background = Skin.B(s.Hover ? k.HoverC : Colors.Transparent);
        KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained); var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); DockPanel.SetDock(beat, Dock.Bottom); d.Children.Add(beat); d.Children.Add(new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }); Children.Add(new Border { Background = Skin.B(k.T.Sidebar), BorderBrush = Skin.B(k.T.Line), BorderThickness = new Thickness(0, 0, 1, 0), Child = d });

        // the page and its header bar
        page.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); page.RowDefinitions.Add(new RowDefinition()); SetColumn(page, 1); Children.Add(page); header.Background = Brushes.Transparent; Caption.Drag(header, shell); title = k.Say("", 14.67, true); title.HorizontalAlignment = HorizontalAlignment.Center; title.Margin = new Thickness(120, 0, 120, 0); title.IsHitTestVisible = false; header.Children.Add(title);
        back = (Press)Ui.IconBtn("back", () => { if (shell.CanGoBack) shell.GoBack(); else shell.Go("utilities"); }, "Back (Alt+Left)"); back.HorizontalAlignment = HorizontalAlignment.Left; back.Margin = new Thickness(7, 0, 0, 0); header.Children.Add(back); under = new Border { Height = 1, Background = Skin.B(k.T.Line), VerticalAlignment = VerticalAlignment.Bottom, Visibility = Visibility.Collapsed }; header.Children.Add(under); page.Children.Add(header); SetRow(Host, 1); page.Children.Add(Host);
        // a line under the bar once something has gone beneath it
        Host.AddHandler(ScrollViewer.ScrollChangedEvent, new ScrollChangedEventHandler((_, e) => { if (e.OriginalSource is ScrollViewer s && s.ActualWidth > Host.ActualWidth * 0.6) under.Visibility = s.VerticalOffset > 1 ? Visibility.Visible : Visibility.Collapsed; }));
        Search = new SearchBox(shell) { VerticalAlignment = VerticalAlignment.Center, MaxWidth = 460 }; find = new Border { Child = Search, Height = 47, VerticalAlignment = VerticalAlignment.Top, Background = Skin.B(k.T.Bg), Margin = new Thickness(0, 0, 118, 0), Padding = new Thickness(118, 0, 0, 0), Visibility = Visibility.Collapsed }; Caption.Drag(find, shell); SetRowSpan(find, 2); page.Children.Add(find); find.IsKeyboardFocusWithinChanged += (_, _) => Dispatcher.BeginInvoke(() => { if (seeking && !find.IsKeyboardFocusWithin && route != "search") { seeking = false; Bars(); } });
        var caps = Ui.H(0, k.Cap(shell, Caption.Do.Minimize), k.Cap(shell, Caption.Do.Maximize), k.Cap(shell, Caption.Do.Close)); caps.HorizontalAlignment = HorizontalAlignment.Right; caps.VerticalAlignment = VerticalAlignment.Top; caps.Margin = new Thickness(0, 0, 5, 0); SetRowSpan(caps, 2); page.Children.Add(caps);
        SizeChanged += (_, e) => { if (e.HeightChanged) Rows(); }; KeyDown += (_, e) => { if (e.Key == Key.Escape && !e.Handled && Shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; Shell.GoBack(); } };
    }

    // MARK: Search takes the title's place

    void Seek() { seeking = true; Bars(); Dispatcher.BeginInvoke(() => Search?.FocusBox(), System.Windows.Threading.DispatcherPriority.Input); }
    public override bool Typed(KeyEventArgs e) { if ((Keyboard.Modifiers & ModifierKeys.Control) != 0 && e.Key is Key.K or Key.F && (Keyboard.Modifiers & ModifierKeys.Control) != 0) { Seek(); return true; } return false; }
    void Bars() { var on = seeking || route == "search"; find.Visibility = on ? Visibility.Visible : Visibility.Collapsed; title.Visibility = on ? Visibility.Hidden : Visibility.Visible; }
    /// Files draws the header bar itself.
    public void Covered() => Dispatcher.BeginInvoke(() => header.Visibility = Nav.IsFiles(route) && Ui.Find<Grid>(Host, g => g.Tag as string == "files") != null ? Visibility.Collapsed : Visibility.Visible, System.Windows.Threading.DispatcherPriority.Loaded);

    ContextMenu Menu()
    {
        var m = new ContextMenu(); void Add(string t, Action a, string keys = "") => m.Items.Add(Shell.Menu(t, a, keys));
        Add("Speed Up", () => { Store.Set("apps.sort", "cpu"); Shell.Go("apps"); }); Add("Volume", () => Shell.Go("tool:sound")); Add("Sleep", () => { if (!Demo.On) Platform.SleepPC(); }); m.Items.Add(new Separator()); Add("Settings", () => Shell.Go("settings"), "Ctrl+,"); Add("Help", () => Help.Show(Shell), "F1"); m.Items.Add(new Separator()); Add("About This PC", () => Shell.Go("hardware")); return m;
    }

    // MARK: Places

    double rowAt;
    void Rows()
    {
        // shorter rows in a short window, so all of them and the heartbeat fit
        var h = ActualHeight / LinuxSkin.Big; var tall = (h is > 0 and < 640 ? 29 : h is > 0 and < 700 ? 32 : 36) * LinuxSkin.Big; var key = $"{route}|{tall}|{alerts}|{string.Join(",", Nav.Main.Select(i => i.Id))}|{string.Join(",", Nav.Pinned.Select(i => i.Id))}"; if (key == drawn) return; drawn = key; rowAt = tall; var small = tall < 34 * LinuxSkin.Big; list.Children.Clear();
        Press Row(string icon, string text, bool on, Action go, UIElement? end = null) { var d = new DockPanel(); if (end != null) { DockPanel.SetDock(end, Dock.Right); d.Children.Add(end); } d.Children.Add(Ui.H(12, k.Icon(icon, 14, null), Ui.Lbl(text))); return new Press(Part.Nav, d, go, text) { On = on, Height = rowAt, Margin = new Thickness(0, 0, 0, small ? 1 : 2) }; }
        foreach (var i in Nav.Main) list.Children.Add(Row(i.Icon, i.Title, Nav.IsOn(i.Route, route), () => Shell.Go(i.Route)));
        if (Nav.Pinned.Count > 0) { list.Children.Add(k.Small("Pinned", bold: true).Also(t => { t.Margin = new Thickness(12, small ? 6 : 12, 0, small ? 3 : 7); })); foreach (var i in Nav.Pinned) list.Children.Add(Row(i.Icon, i.Title, Nav.IsOn(i.Route, route), () => Shell.Go(i.Route)).Also(p => p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } })); }
        list.Children.Add(new Border { Height = 1, Background = Skin.B(k.Between), Margin = new Thickness(6, small ? 3 : 6, 6, small ? 4 : 7) });
        list.Children.Add(Row("alerts", "Alerts", route == "tool:alerts", () => Shell.Go("tool:alerts"), alerts > 0 ? k.Badge(alerts) : null).Also(p => AutomationProperties.SetName(p, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"))); list.Children.Add(Row("help", "Help", false, () => Help.Show(Shell))); list.Children.Add(Row("settings", "Settings", Nav.IsOn("settings", route), () => Shell.Go("settings")));
    }

    public override void Moved(string r)
    {
        route = r; if (r != "search") seeking = false; title.Text = Nav.TitleOf(r); var tool = r.StartsWith("tool:") && r != "tool:alerts" && Nav.Pinned.All(p => p.Route != r) || r is "slow" or "search" || r.StartsWith("pro:"); back.Visibility = tool ? Visibility.Visible : Visibility.Collapsed; under.Visibility = Visibility.Collapsed; beat.Visibility = r is "home" or "heart" ? Visibility.Collapsed : Visibility.Visible; Rows(); Bars(); Beat(); if (!Nav.IsFiles(r)) header.Visibility = Visibility.Visible; else Covered(); Dispatcher.BeginInvoke(k.Settle, System.Windows.Threading.DispatcherPriority.Loaded);
    }
    public override void Beat()
    {
        bpm.Text = $"{Vitals.Bpm:0} bpm"; word.Text = Vitals.Word; word.Foreground = Skin.B(BpmWord.Level(Vitals.Bpm) >= 2 ? k.T.Busy : k.T.Dim); AutomationProperties.SetName((UIElement)beat.Child, $"Heart, {Vitals.Bpm:0} beats per minute, {Vitals.Word.ToLowerInvariant()}. Opens Heart."); if (Needs.Count != alerts) { alerts = Needs.Count; Rows(); }
    }
}
