using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using static Triage.App.SavePointSkin;

namespace Triage.App;

public sealed partial class SavePointSkin { public override ShellView MakeShell(Shell shell) => new SavePointShell(shell, this); }

/// The one hand. It goes to whatever the pointer rests on or the keyboard is at, and never keeps anyone waiting: the choice is made when you press.
sealed class Hand : Grid
{
    readonly Image hand = Sprite("art/hand.png", 40, 28); readonly TranslateTransform at = new(-100, -100); FrameworkElement? target; Point was;
    /// What the hand points at now, for the window that explains it.
    public event Action<FrameworkElement?>? Moved;
    public FrameworkElement? Target => target is { IsVisible: true } ? target : null;
    public Hand(UIElement inside, bool dialog = false)
    {
        Children.Add(inside); hand.HorizontalAlignment = HorizontalAlignment.Left; hand.VerticalAlignment = VerticalAlignment.Top; hand.RenderTransform = at; hand.Visibility = Visibility.Hidden; Children.Add(hand); SetZIndex(hand, 9);
        PreviewMouseMove += (_, e) => { if (Of(e.OriginalSource) is { } t) Point(t); }; GotKeyboardFocus += (_, e) => { if (Of(e.NewFocus) is { } t && (dialog || InputManager.Current.MostRecentInputDevice is KeyboardDevice)) Point(t); };
        LayoutUpdated += (_, _) => Follow(false);
    }
    static FrameworkElement? Of(object? o)
    {
        for (var d = o as DependencyObject; d != null; d = d is Visual ? VisualTreeHelper.GetParent(d) : LogicalTreeHelper.GetParent(d))
        { if (d is Press { Part: not (Part.Caption or Part.CaptionClose or Part.Choice or Part.Switch or Part.Tick or Part.Head), IsEnabled: true } p) return p; if (d is RowBox r) return r; if (d is Hand) return null; }
        return null;
    }
    public void Point(FrameworkElement? t) { if (ReferenceEquals(t, target)) return; target = t; Follow(true); Moved?.Invoke(t); }
    void Follow(bool slide)
    {
        if (target is not { IsVisible: true } t || !IsAncestorOf(t)) { if (hand.Visibility != Visibility.Hidden) hand.Visibility = Visibility.Hidden; return; }
        try
        {
            var p = t.TransformToAncestor(this).Transform(new Point(0, t.ActualHeight / 2)); var to = new Point(Math.Max(-4, Math.Round((p.X - 34) / 2) * 2), Math.Round((p.Y - 12) / 2) * 2); if (to == was && hand.Visibility == Visibility.Visible) return;
            var from = was; was = to; var seen = hand.Visibility == Visibility.Visible; hand.Visibility = Visibility.Visible;
            if (slide && seen && Skin.Current.Animates) { DoubleAnimation Go(double a, double b) => new(a, b, TimeSpan.FromMilliseconds(67)); at.BeginAnimation(TranslateTransform.XProperty, Go(from.X, to.X)); at.BeginAnimation(TranslateTransform.YProperty, Go(from.Y, to.Y)); }
            else { at.BeginAnimation(TranslateTransform.XProperty, null); at.BeginAnimation(TranslateTransform.YProperty, null); at.X = to.X; at.Y = to.Y; }
        }
        catch (InvalidOperationException) { hand.Visibility = Visibility.Hidden; }
    }
}

/// Whole tiles, edge to edge: who, the menu, the save point, and the clock on the left; find, the page, and the message on the right.
sealed class SavePointShell : ShellView
{
    readonly SavePointSkin k; readonly Hand hand; readonly StackPanel menu = new(); readonly Border save = new(), clock = new(), extra = new(), count = new(), pic = new(); readonly TextBlock line1 = Say("", null, false), line2 = Say("", Blue, false); readonly RowDefinition saveRow = new(), clockRow = new(), messageRow = new(); readonly TextBlock bpm = Name(""), unit = Say("bpm", Blue), word = Say("");
    readonly Press bell; string route = "home", drawn = ""; int alerts = -1; bool? lit; string moved = ""; string? told; DispatcherTimer? quiet; bool small;

    public SavePointShell(Shell shell, SavePointSkin skin) : base(shell)
    {
        k = skin; Background = Skin.B(Black); var all = new Grid { Background = Skin.B(Black) }; all.RowDefinitions.Add(new RowDefinition { Height = new GridLength(32) }); all.RowDefinitions.Add(new RowDefinition()); var bar = TitleBar(shell, "Triage", true); all.Children.Add(bar);
        var body = new Grid(); body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(304) }); body.ColumnDefinitions.Add(new ColumnDefinition()); SetRow(body, 1); all.Children.Add(body);

        var left = new Grid(); left.RowDefinitions.Add(new RowDefinition { Height = new GridLength(64) }); left.RowDefinitions.Add(new RowDefinition()); left.RowDefinitions.Add(saveRow); left.RowDefinitions.Add(clockRow); body.Children.Add(left);
        var who = new Press(Part.Nav, Ui.Row(Ui.H(4, k.Icon("computer", 14, null), Ui.Lbl(Vitals.Computer, 16)), k.Icon("down", 9, null)), null, $"{Vitals.Computer}. This PC, and your phones") { Height = 32, Margin = new Thickness(-6, -2, -6, -2) }; who.Click += (_, _) => Nav.Open(who, Nav.Computers(shell)); left.Children.Add(new Pane16(who));
        var m = new Pane16(new ScrollViewer { Content = menu, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }, new Thickness(0, 2, 0, 0)); KeyboardNavigation.SetDirectionalNavigation(menu, KeyboardNavigationMode.Contained); SetRow(m, 1); left.Children.Add(m);
        var s = new Pane16(save); SetRow(s, 2); left.Children.Add(s); var c = new Pane16(clock); SetRow(c, 3); left.Children.Add(c);

        var right = new Grid(); right.RowDefinitions.Add(new RowDefinition { Height = new GridLength(64) }); right.RowDefinitions.Add(new RowDefinition()); right.RowDefinitions.Add(messageRow); SetColumn(right, 1); body.Children.Add(right);
        var pulse = Ui.Pulse(PulseSize.Tiny); pulse.ClipToBounds = true; pulse.Width = 96; pulse.Height = 26; pulse.HorizontalAlignment = HorizontalAlignment.Right; pulse.VerticalAlignment = VerticalAlignment.Top;
        bell = Bar("alerts", "Alerts", () => shell.Go("tool:alerts")); var help = Bar("help", "Help", () => Help.Show(shell), "Help (F1)");
        var rest = new StackPanel { Orientation = Orientation.Horizontal, Children = { new Grid { Children = { bell }, VerticalAlignment = VerticalAlignment.Center }, count, help } }; count.VerticalAlignment = VerticalAlignment.Center; count.Margin = new Thickness(-2, 0, 8, 0); count.IsHitTestVisible = false;
        var heart = new Press(Part.Link, Ui.H(6, new Box { Part = Part.Well, Width = 100, Height = 30 }, bpm, unit, word), () => shell.Go("heart"), "Heart") { ToolTip = "Open Heart", Padding = default, Height = 32, Margin = new Thickness(16, -2, 14, -2) }; foreach (var t in new[] { bpm, unit, word }) t.VerticalAlignment = VerticalAlignment.Center; bpm.Margin = new Thickness(4, -4, 0, 0);
        Search = new SearchBox(shell, keys: true) { MaxWidth = 420 }; if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box) { box.Height = 30; box.MinHeight = 0; Aid.SetSign(box, "search"); }
        var top = new DockPanel(); DockPanel.SetDock(rest, Dock.Right); top.Children.Add(rest); DockPanel.SetDock(heart, Dock.Right); top.Children.Add(heart); top.Children.Add(Search); Search.HorizontalAlignment = HorizontalAlignment.Stretch;
        var topPane = new Pane16(top); right.Children.Add(topPane);
        // the little heart line lies over its well, wherever that lands
        topPane.Over.Children.Add(pulse); heart.LayoutUpdated += (_, _) => { if (!heart.IsVisible) return; try { var x = heart.TransformToAncestor(topPane).Transform(new Point()).X - topPane.Over.Margin.Left + 2; if (pulse.HorizontalAlignment != HorizontalAlignment.Left || Math.Abs(pulse.Margin.Left - x) > 0.5) { pulse.HorizontalAlignment = HorizontalAlignment.Left; pulse.Margin = new Thickness(x, 2, 0, 0); } } catch (InvalidOperationException) { } };
        SetRow(Host, 1); right.Children.Add(Host);
        var say = new DockPanel(); DockPanel.SetDock(extra, Dock.Right); extra.VerticalAlignment = VerticalAlignment.Center; extra.Margin = new Thickness(12, 0, 0, 0); say.Children.Add(extra); DockPanel.SetDock(pic, Dock.Left); pic.Margin = new Thickness(0, 0, 12, 0); say.Children.Add(pic); say.Children.Add(Ui.V(0, line1, line2).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); AutomationProperties.SetLiveSetting(line1, AutomationLiveSetting.Polite); var talk = new Pane16(say); SetRow(talk, 2); right.Children.Add(talk);

        hand = new Hand(all); hand.Moved += t => { if (told == null) Explain(t); }; Children.Add(hand);
        // whole dots at every scaling: 2 real pixels at 125%, 3 at 150% and 175%
        var dpi = VisualTreeHelper.GetDpi(shell).DpiScaleX; var fit = Math.Max(1, Math.Floor(2 * dpi + 0.01)) / (2 * dpi); if (Math.Abs(fit - 1) > 0.001) LayoutTransform = new ScaleTransform(fit, fit);
        SizeChanged += (_, _) => Fold(); Loaded += (_, _) => Fold(); Fold(); KeyDown += (_, e) => { if (e.Key == Key.Escape && !e.Handled && shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; shell.GoBack(); } };
    }
    readonly List<Words> labels = new();
    Press Bar(string icon, string text, Action act, string? tip = null) { var w = new Words(text, false); labels.Add(w); return new Press(Part.Link, Ui.H(4, k.Icon(icon, 14, null), w), act, text) { Padding = new Thickness(2, 0, 2, 0), Height = 32, ToolTip = tip ?? text, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, -2, 0, -2) }.Also(p => p.Changed += s => p.Foreground = Skin.B(s.Hover || s.Focus ? Gold : Ivory)); }

    /// A small window: the clock and the message fold away, and notes appear beside the pointer instead.
    void Fold()
    {
        var w = ActualWidth > 0 ? ActualWidth : Shell.Width; var h = ActualHeight > 0 ? ActualHeight : Shell.Height; small = w < 1000 || h < 660; saveRow.Height = new GridLength(K > 1 ? (small ? 102 : 172) : small ? 96 : 134); clockRow.Height = new GridLength(small || K > 1 && h < 900 ? 0 : K > 1 ? 102 : 80); messageRow.Height = new GridLength(small ? 0 : K > 1 ? 136 : 80); line2.TextWrapping = K > 1 ? TextWrapping.Wrap : TextWrapping.NoWrap; line2.MaxHeight = K > 1 ? 66 : 22; drawn = ""; Menu(); foreach (var l in labels) l.Visibility = w < 1040 ? Visibility.Collapsed : Visibility.Visible;
        if (Search?.Children.OfType<TextBox>().FirstOrDefault() is { } box) Aid.SetHint(box, w < 1000 ? "Find" : K > 1 && w < 1500 ? "Find a file" : "Find a file, or say what you want done"); lit = null; Save();
    }

    void Menu()
    {
        var key = route + string.Join(",", Nav.Main.Concat(Nav.Pinned).Select(i => i.Id)); if (key == drawn) return; drawn = key; menu.Children.Clear();
        FrameworkElement Row(NavItem i)
        {
            var on = Nav.IsOn(i.Route, route); var b = new Press(Part.Nav, Ui.H(6, k.Icon(i.Icon, 14, null), on ? new Words(i.Title, true) : Ui.Lbl(i.Title, 16)), () => Shell.Go(i.Route), i.Title) { On = on, Height = small || K > 1 ? 30 : 32, ToolTip = null }; b.Tag = About(i.Id);
            if (Tools.Find(i.Id) != null) b.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } }; return b;
        }
        void Cut() => menu.Children.Add(Line2(4, 4).Also(l => l.Margin = new Thickness(6, small || K > 1 ? 1 : 6, 6, small || K > 1 ? 1 : 6))); foreach (var i in Nav.Main) menu.Children.Add(Row(i)); if (Nav.Pinned.Count > 0) { Cut(); foreach (var i in Nav.Pinned) menu.Children.Add(Row(i)); } Cut(); menu.Children.Add(Row(Nav.Settings));
    }

    // MARK: The save point

    void Save()
    {
        var on = Shell.CanUndo; if (on == lit) return; lit = on; var words = Ui.V(-2, Say("Save point", Gold), Say(on ? moved.Length > 0 ? moved : "Can be undone" : "Nothing to undo", on ? Ivory : Blue, true).Also(t => { t.MaxHeight = (small ? 22 : 44) * K; if (small) t.TextWrapping = TextWrapping.NoWrap; }).Also(t => t.ToolTip = on && moved.Length > 0 ? moved : null)); var undo = k.Plate("Undo", Shell.Undo, false, on ? "undo" : null, !small, 34); undo.IsEnabled = on; undo.HorizontalAlignment = HorizontalAlignment.Stretch;
        var d = new DockPanel(); var lamp = Sprite(on ? "art/lantern.png" : "art/lantern-off.png", 32, 32); lamp.VerticalAlignment = VerticalAlignment.Top; lamp.Margin = new Thickness(-2, 0, 6, 0); DockPanel.SetDock(lamp, Dock.Left); d.Children.Add(lamp);
        if (small) { DockPanel.SetDock(undo, Dock.Right); undo.VerticalAlignment = VerticalAlignment.Center; undo.Padding = new Thickness(8, 0, 8, 0); d.Children.Add(undo); } else { DockPanel.SetDock(undo, Dock.Bottom); d.Children.Add(undo); } d.Children.Add(words); save.Child = d;
    }
    void Clock()
    {
        var n = Vitals.Now; var d = Cols(0, 0, -1); var c = k.Icon("forgotten", 14, null); c.Margin = new Thickness(-2, 0, 6, 0); At(d, c, 0); var v = Ui.V(-10, K > 1 ? Name(n.ToString("h:mm tt")) : Ui.Row(Name(n.ToString("h:mm tt")), Say(n.ToString("ddd, MMM d"), Blue).Also(t => t.VerticalAlignment = VerticalAlignment.Center)), Say(K > 1 ? n.ToString("ddd, MMM d") : $"On for {Vitals.Span(Vitals.Uptime)}", Blue)); v.VerticalAlignment = VerticalAlignment.Center; SetColumn(v, 1); SetColumnSpan(v, 2); d.Children.Add(v); clock.Child = d;
    }

    // MARK: The message window

    static string About(string id) => id switch
    {
        "home" => "How the whole party is doing.", "heart" => "One heartbeat for the whole computer, and what's driving it.", "files" => "Your folders. Everything you do here can be undone.", "space" or "clean" => "Tick what can go, and see it all before anything moves.", "apps" => "Who's running, what each one takes, and Quit.", "hardware" => "What's inside this PC, and how it has held up.", "tools" or "utilities" => "Every tool, in four groups.", "settings" => "Themes, your phone, alerts, and the rest.",
        "tidy" => "Sorts Downloads into folders. You can undo it.", "clipboard" => "Things you copied, newest first.", "pdf" => "Sign, fill in, and rearrange a PDF.", _ => Tools.Find(id)?.Blurb ?? "",
    };
    void Explain(FrameworkElement? t)
    {
        if (t is Press p)
        {
            var name = AutomationProperties.GetName(p); if (name.Length == 0) name = p.Tag as string ?? ""; var cut = name.IndexOf(". "); var more = p.Part == Part.Nav && p.Tag is string about ? about : p.ToolTip as string ?? (cut > 0 ? name[(cut + 2)..] : ""); if (cut > 0) name = name[..cut];
            if (name.Length > 0 && more.Length > 0 && more != name) { Tell(null, name.TrimEnd('.') + ".", more); return; }
        }
        Default();
    }
    void Default()
    {
        var id = Nav.All.Append(Nav.Settings).FirstOrDefault(i => Nav.IsOn(i.Route, route) && i.Route == route.Split(':')[0] || i.Id == "files" && Nav.IsFiles(route))?.Id ?? (route.StartsWith("tool:") ? route[5..] : "home"); var title = Nav.TitleOf(route);
        if (id == "home" && Needs.Count > 0) { Tell("ai", $"Review: see what {(Needs.Now[0].Id.StartsWith("ask:") ? Needs.Now[0].Title.Split(" wants")[0] + " wants to do" : "needs a look")}.", "Nothing happens until you answer."); return; }
        if (id == "files" && Shell.Page is FilesPage f) { Tell("folder", f.Summary, "Move to Recycle Bin: it stays there until the bin is emptied, and Undo puts it back."); return; }
        Tell(Nav.All.FirstOrDefault(i => i.Id == id)?.Icon ?? id, $"{title}: {char.ToLowerInvariant((About(id) + " ")[0])}{(About(id) + " ")[1..]}".Trim(), id switch { "heart" or "home" or "hardware" => "The white mark on a gauge is where Triage speaks up.", "space" => "Your own files go to the Recycle Bin first, and you can undo that.", "apps" => "Quit asks an app to close the normal way, so it can offer to save your work.", "tools" => "Right-click a tool to pin it to the menu. Every tool is also in Find.", "settings" => "Your files, tools, and settings are the same in every theme.", _ => "Right-click it in Tools to pin it to the menu." });
    }
    void Tell(string? icon, string a, string b) { if (icon != null) pic.Child = k.Icon(icon, 14, null); line1.Text = a; line2.Text = b; line1.ToolTip = a; line2.ToolTip = b; }

    public override bool Message(string text, string? action, Action? act)
    {
        if (small) { if (act != null) { moved = text; lit = null; Save(); } return false; }
        if (act != null) { moved = text; lit = null; Save(); } told = text; Tell(text.Contains("Recycle Bin") ? "trash" : "ok", text, act != null ? "Undo is in the save point window, or press Ctrl+Z." : ""); quiet?.Stop(); quiet = new DispatcherTimer { Interval = TimeSpan.FromSeconds(Demo.On ? 0.4 : 8) }; quiet.Tick += (_, _) => { quiet!.Stop(); told = null; Default(); }; quiet.Start(); return true;
    }

    public override void Moved(string r)
    {
        route = r; Menu(); extra.Child = K > 1 && Shell.Page is HomePage && ActualWidth < 1300 ? null : k.Beside(Shell.Page); told = null; hand.Point(null); Default(); Clock(); Beat();
        if (Demo.On) Dispatcher.BeginInvoke(DispatcherPriority.ContextIdle, () => { if (Ui.Find<Press>(Host, p => p.Uid == "hand") is { } p) hand.Point(p); else if (Ui.Find<RowBox>(Host, b => b.On) is { } row) hand.Point(row); });
    }
    public override void Beat()
    {
        bpm.Text = $"{Vitals.Bpm:0}"; word.Text = Vitals.Word; word.Foreground = Skin.B(k.Beat(Vitals.Bpm)); word.Visibility = Vitals.Word.Length > 5 && ActualWidth < 1100 ? Visibility.Collapsed : Visibility.Visible; Save(); Clock(); if (Nav.IsFiles(route) && told == null && hand.Target == null) Default();
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? k.Badge(alerts) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : new GridLength(-x, GridUnitType.Star) }); return g; }
    static void At(Grid g, UIElement e, int col) { SetColumn(e, col); g.Children.Add(e); }
}
