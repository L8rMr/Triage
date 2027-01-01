using System;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Threading;

namespace Triage.App;

public sealed partial class DaybookSkin { public override ShellView MakeShell(Shell shell) => new DaybookShell(shell, this); }

/// The cover with its label and the small pulse, the open pages, the tabs that stick out at their edge, and the ribbon that hangs down to
/// the tab you're on.
sealed class DaybookShell : ShellView
{
    readonly DaybookSkin k; readonly StackPanel main = new(), pins = new(); readonly Border last = new(); readonly Grid tabs = new() { Width = 128 }; readonly Ribbon ribbon; readonly Border count = new() { IsHitTestVisible = false, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top };
    readonly TextBlock bpm; readonly Press back, forward, bell; string route = "home"; int alerts = -1; bool low; FrameworkElement? lit;

    public DaybookShell(Shell shell, DaybookSkin skin) : base(shell)
    {
        k = skin; Children.Add(new Box { Part = Part.Side }.Also(b => SetRowSpan(b, 2))); RowDefinitions.Add(new RowDefinition { Height = new GridLength(46) }); RowDefinitions.Add(new RowDefinition()); var cream = Skin.B(k.OnCover);

        // the cover
        var bar = new DockPanel { Background = Brushes.Transparent }; Caption.Drag(bar, shell); TextBlockColor(bar, cream);
        void Put(FrameworkElement e, Dock at, double l = 0, double r = 0) { e.Margin = new Thickness(l, 0, r, 0); if (e.VerticalAlignment == VerticalAlignment.Stretch) e.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(e, at); bar.Children.Add(e); }
        Put(Ui.H(0, DaybookSkin.Cap(shell, Caption.Do.Minimize, 46), DaybookSkin.Cap(shell, Caption.Do.Maximize, 46), DaybookSkin.Cap(shell, Caption.Do.Close, 46)), Dock.Right);
        Put(Bare("M12 21.5a9.5 9.5 0 1 0 0-19 9.5 9.5 0 0 0 0 19zM9.3 9.4a2.8 2.8 0 1 1 4 2.7c-.9.5-1.3 1-1.3 2M12 16.8v.1", () => Help.Show(shell), "Help (F1)"), Dock.Right, 0, 8); bell = Bare("M12 3.5a6 6 0 0 0-6 6v4L4.2 17h15.6L18 13.500v-4a6 6 0 0 0-6-6zM10 20a2.200 2.200 0 0 0 4 0", () => shell.Go("tool:alerts"), "Alerts"); Put(new Grid { Children = { bell, count }, VerticalAlignment = VerticalAlignment.Center }, Dock.Right, 4);
        bpm = k.Say("", 14, c: k.OnCover); bpm.MinWidth = 90 * DaybookSkin.Grow; var line = Ui.Pulse(PulseSize.Tiny); line.Width = 84; line.Height = 26; var heart = new Press(Part.Caption, Ui.H(8, line, bpm), () => shell.Go("heart"), "Heart") { ToolTip = "Open Heart", Height = 32, Padding = new Thickness(6, 0, 4, 0) }; Put(heart, Dock.Right, 6);
        back = Bare("M14.500 5.500L8 12l6.500 6.500", shell.GoBack, "Back (Alt+Left)"); forward = Bare("M9.500 5.500L16 12l-6.500 6.500", () => shell.GoForward(), "Forward (Alt+Right)");
        var who = new Press(Part.Caption, Ui.H(7, new System.Windows.Shapes.Ellipse { Width = 8, Height = 8, Fill = Skin.B(DaybookSkin.C(0xB9CC86)) }, Ui.Lbl(Vitals.Computer, 14, FontWeights.Bold), new Sketch(12, 12, 12, new Sketch.Stroke("M2 4l4 4.200L10 4", 1.5))), null, $"{Vitals.Computer}. This PC, and your phones") { Height = 30, Padding = new Thickness(8, 0, 8, 0) }; who.Click += (_, _) => Nav.Open(who, Nav.Computers(shell));
        Put(back, Dock.Left, 14); Put(forward, Dock.Left); Put(who, Dock.Left, 6, 10);
        // the paper label: a thin frame printed just inside its edge
        Search = new SearchBox(shell) { MaxWidth = 400, VerticalAlignment = VerticalAlignment.Center }; if (Search.Children.OfType<TextBox>().FirstOrDefault() is { } box)
        {
            box.Height = 28; box.MinHeight = 0; box.BorderThickness = new Thickness(0); box.Padding = new Thickness(10, 0, 10, 0); box.Foreground = Skin.B(k.T.Ink); var frame = new Border { BorderThickness = new Thickness(1), BorderBrush = Skin.B(k.T.Line), Margin = new Thickness(3) }; var paper = new Border { Background = Skin.B(k.T.Bg), CornerRadius = new CornerRadius(5), Height = 28, Child = frame }; Search.Children.Insert(0, paper);
            var low = new Border { Background = Skin.B(k.T.Bg), Height = 3, VerticalAlignment = VerticalAlignment.Bottom, CornerRadius = new CornerRadius(0, 0, 5, 5), IsHitTestVisible = false }; Search.Children.Add(low); box.IsKeyboardFocusedChanged += (_, _) => { low.Visibility = box.IsKeyboardFocused ? Visibility.Hidden : Visibility.Visible; };
        }
        bar.Children.Add(Search); Children.Add(bar);

        // the book: at most 700 a page, then the cover shows at the sides
        var body = new Grid(); SetRow(body, 1); body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(0.001, GridUnitType.Star) }); body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1000, GridUnitType.Star), MaxWidth = 1400 }); body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(128) }); body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(0.001, GridUnitType.Star) }); body.Margin = new Thickness(10, 0, 0, 10);
        body.SizeChanged += (_, e) => { var side = Math.Max(0, (e.NewSize.Width - 1528) / 2); body.ColumnDefinitions[0].Width = new GridLength(side); body.ColumnDefinitions[3].Width = new GridLength(side); };
        var under = new Border { Background = Skin.B(k.Under), CornerRadius = new CornerRadius(9), Margin = new Thickness(0, 3, -2, -3), Effect = new DropShadowEffect { BlurRadius = 9, ShadowDepth = 4, Direction = 270, Opacity = 0.35, Color = Colors.Black } }; var ruled = new Border { Background = Skin.B(k.T.Line), CornerRadius = new CornerRadius(9), Margin = new Thickness(0, 3, -0.5, -1.2) }; var page = new Paper(k);
        SetColumn(tabs, 2); body.Children.Add(tabs); foreach (var e in new UIElement[] { under, ruled, page }) { SetColumn(e, 1); body.Children.Add(e); } SetColumn(Host, 1); body.Children.Add(Host); ribbon = new Ribbon(k); SetColumn(ribbon, 1); body.Children.Add(ribbon); Children.Add(body);

        tabs.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); tabs.RowDefinitions.Add(new RowDefinition()); tabs.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); tabs.Children.Add(main); var hold = new ScrollViewer { Content = pins, VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Focusable = false }; SetRow(hold, 1); tabs.Children.Add(hold); SetRow(last, 2); tabs.Children.Add(last); KeyboardNavigation.SetDirectionalNavigation(tabs, KeyboardNavigationMode.Contained);
        SizeChanged += (_, _) => { var now = ActualHeight < 660; if (now != low) { low = now; Tabs(); } Mark(false); if (bpm != null) bpm.Visibility = ActualWidth < 940 && Look.TextScale > 1.1 ? Visibility.Collapsed : Visibility.Visible; }; Loaded += (_, _) => Mark(false);
        KeyDown += (_, e) => { if (e.Key == Key.Escape && !e.Handled && Shell.CanGoBack && Keyboard.FocusedElement is not TextBox) { e.Handled = true; Shell.GoBack(); } };
    }
    static void TextBlockColor(DependencyObject o, Brush b) => System.Windows.Documents.TextElement.SetForeground(o, b);
    static Press Bare(string path, Action act, string tip) => new(Part.Caption, new Sketch(20, 24, 24, new Sketch.Stroke(path, 1.7)), act, tip) { Width = 30, Height = 30, ToolTip = tip };

    // MARK: Paper

    sealed class Paper : FrameworkElement
    {
        readonly DaybookSkin k; public Paper(DaybookSkin k) { this.k = k; IsHitTestVisible = false; }
        protected override void OnRender(DrawingContext dc) { var r = new Rect(RenderSize); dc.DrawRoundedRectangle(Ground.Under(k.T.Bg), null, r, 10, 10); dc.PushClip(new RectangleGeometry(new Rect(6, 6, Math.Max(0, r.Width - 12), Math.Max(0, r.Height - 12)))); dc.DrawRectangle(k.Dots, null, r); dc.Pop(); }
    }
    sealed class Ribbon : FrameworkElement
    {
        public static readonly DependencyProperty LengthProperty = DependencyProperty.Register("Length", typeof(double), typeof(Ribbon), new FrameworkPropertyMetadata(52.0, FrameworkPropertyMetadataOptions.AffectsRender));
        readonly Brush b, shade; public double To = 52;
        public Ribbon(DaybookSkin k)
        {
            Width = 16; HorizontalAlignment = HorizontalAlignment.Right; Margin = new Thickness(0, -5, 12, 0); IsHitTestVisible = false; Color a = k.More("ribbonEdge", DaybookSkin.C(0xB94A19)), c = k.More("ribbon", DaybookSkin.C(0xD9622B)); var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 0) }; foreach (var (x, y) in new[] { (a, 0.0), (c, 0.25), (Tokens.Blend(c, Colors.White, 0.18), 0.55), (c, 0.8), (a, 1) }) g.GradientStops.Add(new GradientStop(x, y)); g.Freeze(); b = g; shade = Skin.B(k.Shade2, 0.22);
        }
        static Geometry Shape(double x, double y, double w, double h) { var g = new StreamGeometry(); using (var o = g.Open()) { o.BeginFigure(new Point(x, y), true, true); o.LineTo(new Point(x + w, y), false, false); o.LineTo(new Point(x + w, h), false, false); o.LineTo(new Point(x + w / 2, h - 7), false, false); o.LineTo(new Point(x, h), false, false); } g.Freeze(); return g; }
        protected override void OnRender(DrawingContext dc) { var h = (double)GetValue(LengthProperty); dc.DrawGeometry(shade, null, Shape(3, 5, 12, h + 1)); dc.DrawGeometry(b, null, Shape(1, 0, 12, h)); }
        public void Go(double to, bool slide) { if (Math.Abs(to - To) < 0.5) return; To = to; if (slide) BeginAnimation(LengthProperty, new DoubleAnimation(to, TimeSpan.FromMilliseconds(220)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } }); else { BeginAnimation(LengthProperty, null); SetValue(LengthProperty, to); } }
    }

    // MARK: Tabs

    static string TapeOf(string id) => id switch { "home" => "Home", "heart" => "Heart", "files" => "Files", "space" or "clean" => "Space", "apps" => "Apps", "hardware" => "Hardware", "tools" or "utilities" => "Tools", "settings" => "Settings", _ => "Pinned" };
    FrameworkElement Tab(NavItem i, bool pin)
    {
        var on = Nav.IsOn(i.Route, route); double h = (pin ? low ? 29 : 32 : low ? 36 : 40) * Math.Min(1.15, DaybookSkin.Grow), w = pin ? 104 : 112; if (on) w += 8; var words = k.Say(i.Title, pin ? 12 : 13, on, line: pin ? 13 : 15, wrap: true); words.MaxHeight = h; words.FontSize = Math.Min(words.FontSize, (pin ? 12 : 13) * 1.12);
        var row = new DockPanel { Margin = new Thickness(on ? 14 : pin ? 9 : 11, 0, 4, 0) }; var icon = k.Icon(i.Icon, pin ? 12 : 14, null); icon.Margin = new Thickness(0, 0, pin ? 6 : 8, 0); DockPanel.SetDock(icon, Dock.Left); row.Children.Add(icon); row.Children.Add(words);
        var fill = on ? k.T.Bg : k.Tab(TapeOf(i.Id)); var round = new CornerRadius(0, 9, 9, 0); var face = new Border { Background = Skin.B(fill), CornerRadius = round, Child = row }; var g = new Grid(); g.Children.Add(new Border { Background = Skin.B(Colors.Black, 0.28), CornerRadius = round, Margin = new Thickness(0, 1.5, -0.5, -1.5) }); g.Children.Add(face);
        if (!on) g.Children.Add(new Border { Width = 7, HorizontalAlignment = HorizontalAlignment.Left, IsHitTestVisible = false, Background = Inner() });
        var p = new Press(Part.Link, g, () => Shell.Go(i.Route), i.Title) { Width = w, Height = h, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(on ? -3 : -1, 0, 0, low ? 3 : 4) };
        if (!on) p.Changed += s => face.Background = Skin.B(s.Hover ? Tokens.Blend(fill, k.T.Bg, 0.35) : fill); else { SetZIndex(p, 3); lit = p; }
        if (Tools.Find(i.Id) != null) p.ContextMenu = new ContextMenu { Items = { Shell.Menu("Unpin", () => { Tools.Pin(i.Id, false); Shell.Rebuild(); }) } }; return p;
    }
    Brush Inner() { var c = k.Shade2; var b = new LinearGradientBrush(Color.FromArgb(110, c.R, c.G, c.B), Color.FromArgb(0, c.R, c.G, c.B), 0); b.Freeze(); return b; }
    void Tabs()
    {
        lit = null; main.Children.Clear(); pins.Children.Clear(); main.Margin = new Thickness(0, low ? 8 : 12, 0, 0); foreach (var i in Nav.Main) main.Children.Add(Tab(i, false)); pins.Margin = new Thickness(0, 6, 0, 0); foreach (var i in Nav.Pinned) pins.Children.Add(Tab(i, true)); last.Child = Tab(Nav.Settings, false); last.Margin = new Thickness(0, 4, 0, 6);
        // a tool that has no tab of its own is under Tools
        if (lit == null && main.Children.Count > 0) lit = main.Children[^1] as FrameworkElement;
    }
    void Mark(bool slide)
    {
        if (lit is not { IsVisible: true, ActualHeight: > 0 } t || !tabs.IsAncestorOf(t)) return; try { ribbon.Go(Math.Clamp(t.TransformToAncestor(tabs).Transform(new Point(0, t.ActualHeight / 2)).Y + 20, 40, Math.Max(40, tabs.ActualHeight)), slide && Skin.Animates); } catch (InvalidOperationException) { }
    }

    public override void Moved(string r)
    {
        route = r; Tabs(); back.IsEnabled = Shell.CanGoBack; forward.IsEnabled = Shell.CanGoForward; back.Opacity = back.IsEnabled ? 1 : 0.4; forward.Opacity = forward.IsEnabled ? 1 : 0.4; Dispatcher.BeginInvoke(DispatcherPriority.Loaded, () => Mark(true)); Beat();
        if (Skin.Animates) Host.BeginAnimation(OpacityProperty, new DoubleAnimation(0.25, 1, TimeSpan.FromMilliseconds(120)) { FillBehavior = FillBehavior.Stop });
    }
    public override void Beat()
    {
        bpm.Inlines.Clear(); bpm.Inlines.Add(new System.Windows.Documents.Run($"{Vitals.Bpm:0}") { FontWeight = FontWeights.Bold }); bpm.Inlines.Add(new System.Windows.Documents.Run($" bpm, {Vitals.Word}"));
        if (Needs.Count != alerts) { alerts = Needs.Count; count.Child = alerts > 0 ? k.Badge(alerts) : null; AutomationProperties.SetName(bell, alerts > 0 ? $"Alerts, {alerts} waiting" : "Alerts"); }
    }
}
