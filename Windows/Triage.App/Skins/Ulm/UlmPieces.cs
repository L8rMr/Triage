using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace Triage.App;

public sealed partial class UlmSkin
{
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    /// 0: as wide as it needs. Less than 0: a share of the rest.
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }
    static T Gap<T>(T e, double l, double t = 0, double r = 0, double b = 0) where T : FrameworkElement { e.Margin = new Thickness(l, t, r, b); return e; }
    static T Right<T>(T e) where T : FrameworkElement { e.HorizontalAlignment = HorizontalAlignment.Right; return e; }
    static T Loose<T>(T e) where T : FrameworkElement { if (e.Parent is Panel p) p.Children.Remove(e); else if (e.Parent is Decorator d) d.Child = null; else if (e.Parent is ContentControl c) c.Content = null; return e; }
    internal FrameworkElement Rule(Color? c = null) => new Border { Height = 1, Background = B(c ?? T.Ink), SnapsToDevicePixels = true };
    internal static UlmShell? View => TriageApplication.Current?.Main?.View as UlmShell;

    // MARK: Round keys spring back

    /// Black looks, goes, or cancels. Brown changes something. Yellow is the page's answer. Green says yes and red says no, or for good.
    internal enum Tone { Black, Brown, Yellow, Green, Red }
    internal sealed class Dome : Decorator
    {
        readonly UlmSkin k; Tone tone; State s; static readonly Dictionary<Tone, Brush> lights = new();
        public Dome(UlmSkin k, Tone tone, double size, FrameworkElement icon) { this.k = k; this.tone = tone; Width = Height = size; VerticalAlignment = VerticalAlignment.Center; HorizontalAlignment = HorizontalAlignment.Center; icon.HorizontalAlignment = HorizontalAlignment.Center; icon.VerticalAlignment = VerticalAlignment.Center; Child = icon; Ink(); }
        public Tone Tone { get => tone; set { tone = value; Ink(); InvalidateVisual(); } }
        public State State { set { if (s == value) return; s = value; Ink(); RenderTransform = new TranslateTransform(0, s.Down ? 1 : 0); InvalidateVisual(); } }
        void Ink() => System.Windows.Documents.TextElement.SetForeground(this, B(s.Off ? k.T.Dark ? C(0x857E6F) : C(0x7A7365) : tone == Tone.Yellow ? C(0x23211E) : Colors.White));
        static Brush Light(Tone t)
        {
            if (lights.TryGetValue(t, out var b)) return b; var (c1, c2, c3) = t switch { Tone.Brown => (0x7A5D4Bu, 0x5E4536u, 0x463226u), Tone.Yellow => (0xFBCB35u, 0xF2B705u, 0xD79F00u), Tone.Green => (0x3F8C5Au, 0x2E7548u, 0x205735u), Tone.Red => (0xC93E31u, 0xB4291Du, 0x8C1D13u), _ => (0x4A4640u, 0x2B2925u, 0x1C1A17u) };
            var g = new RadialGradientBrush { Center = new Point(0.5, 0.28), GradientOrigin = new Point(0.5, 0.28), RadiusX = 0.88, RadiusY = 0.88 }; g.GradientStops.Add(new GradientStop(C(c1), 0)); g.GradientStops.Add(new GradientStop(C(c2), 0.58)); g.GradientStops.Add(new GradientStop(C(c3), 1)); g.Freeze(); return lights[t] = g;
        }
        protected override void OnRender(DrawingContext dc)
        {
            var r = ActualWidth / 2; var c = new Point(r, r); var big = ActualWidth >= 36; double ring = big ? 2 : 1.5; dc.DrawEllipse(Brushes.Transparent, null, c, r + 3, r + 3);
            if (s.Off) { dc.DrawEllipse(B(k.Recess), P(k.Ring), c, r + 0.5, r + 0.5); return; }
            if (!s.Down) for (var i = 0; i < 3; i++) dc.DrawEllipse(B(C(0x23211E), k.T.Dark ? 0.2 : 0.09), null, new Point(r, r + (big ? 3 : 2)), r + ring + 0.5 + i, r + ring + 0.5 + i);
            dc.DrawEllipse(B(s.Hover && !s.Down ? k.T.Dark ? C(0x4A4640) : Colors.White : k.Recess), P(k.Ring), c, r + ring + 0.5, r + ring + 0.5); dc.DrawEllipse(Light(tone), null, c, r, r); if (s.Down) dc.DrawEllipse(B(Colors.Black, 0.2), null, c, r, r); else if (s.Hover) dc.DrawEllipse(B(Colors.White, 0.12), null, c, r, r);
            if (s.Focus) { dc.DrawEllipse(null, P(k.T.Bg, 3), c, r + 1.5, r + 1.5); dc.DrawEllipse(null, P(k.T.Ink, 2), c, r + 4, r + 4); }
        }
    }
    /// A round key and its label: beside a small one, under a big one.
    internal sealed class RoundKey : Press
    {
        readonly Dome dome; readonly TextBlock? words; readonly StackPanel? row; bool after;
        public RoundKey(UlmSkin k, string icon, string? label, Tone tone, Action? act, double size = 24, string? name = null, bool after = false) : base(Part.Act, null, act, name ?? label ?? icon)
        {
            var pic = k.Icon(icon, 0, null); pic.Width = pic.Height = size >= 40 ? 20 : size >= 28 ? 17 : 14; dome = new Dome(k, tone, size, pic); Padding = default; HorizontalContentAlignment = HorizontalAlignment.Center; VerticalAlignment = VerticalAlignment.Center; Tag = label;
            if (size >= 40) { words = k.Say(label ?? "", 12); words.HorizontalAlignment = HorizontalAlignment.Center; words.Margin = new Thickness(Big > 1.05 ? 6 : 2, 5, Big > 1.05 ? 6 : 2, 0); MinWidth = 88; Content = new StackPanel { Children = { dome, words } }; VerticalAlignment = VerticalAlignment.Top; }
            else if (label == null) { dome.Margin = new Thickness(3); Content = dome; }
            else { words = k.Say(label, 13); row = new StackPanel { Orientation = Orientation.Horizontal, MinHeight = 32 }; Content = row; this.after = !after; After = after; }
            Changed += s => { dome.State = s; if (words != null) words.Foreground = B(s.Off ? k.T.Dim : k.T.Ink); }; dome.State = State;
        }
        public Tone Tone { get => dome.Tone; set => dome.Tone = value; }
        /// The label comes first, for a key at the end of a row.
        public bool After { get => after; set { if (after == value || row == null || words == null) return; after = value; row.Children.Clear(); dome.Margin = value ? new Thickness(0, 0, 3, 0) : new Thickness(3, 0, 0, 0); words.Margin = value ? new Thickness(0, 0, 11, 0) : new Thickness(11, 0, 0, 0); if (value) { row.Children.Add(words); row.Children.Add(dome); } else { row.Children.Add(dome); row.Children.Add(words); } } }
    }
    static void EndOf(UIElement? e) { if (e is RoundKey r) r.After = true; else if (e is Panel p) foreach (UIElement x in p.Children) EndOf(x); }
    static string SignFor(string text)
    {
        bool Has(params string[] w) => w.Any(x => text.StartsWith(x, StringComparison.OrdinalIgnoreCase)); bool In(params string[] w) => w.Any(x => text.Contains(x, StringComparison.OrdinalIgnoreCase));
        return Has("Undo", "Put Back", "Restore") ? "undo" : Has("Quit", "End", "Stop", "Cancel", "Close", "Block", "Deny", "Turn Off", "Not Now", "Never", "Unpair", "Forget") ? "close" : Has("Empty", "Delete", "Clear", "Remove", "Move to", "Recycle", "Uninstall") ? "trash" : Has("Add", "New ", "Pair", "Make a") ? "add" : Has("Copy", "Paste") ? "clips" : Has("Free Up") ? "space" : Has("Look", "Scan", "Search", "Find", "Check") ? "search" : Has("Rename") ? "rename" : Has("Save", "Done", "OK", "Approve", "Allow", "Keep", "Turn On", "Use", "Apply", "Yes", "Start") ? "check" : Has("Test", "Try Again") ? "forward" : In("Folder") ? "folder" : In("Phone") ? "phone" : "forward";
    }
    static Tone ToneFor(string text) => text.StartsWith("Empty") || text.StartsWith("Delete") || text.StartsWith("Force") ? Tone.Red : new[] { "Quit", "End", "Close", "Cancel", "Open", "See", "Look", "Show", "Find", "Search", "Not", "Take", "Try", "Test", "Undo", "Learn", "Go", "Health", "Temp", "Copy", "Stop" }.Any(text.StartsWith) ? Tone.Black : Tone.Brown;
    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) => new RoundKey(this, icon ?? SignFor(text), text, main && ToneFor(text) == Tone.Black && SignFor(text) == "forward" ? Tone.Brown : ToneFor(text), act);
    public override FrameworkElement Link(string text, Action act) { var t = Say(text, 13); t.TextDecorations = TextDecorations.Underline; return new Press(Part.Link, t, act, text) { Height = HeightOf(Part.Link), VerticalAlignment = VerticalAlignment.Center }.Also(p => p.Changed += s => t.Foreground = B(s.Hover ? T.Dim : T.Ink)); }
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        if (icon is "panes" or "preview") return new SlabKey(this, icon == "panes" ? "Two Panes" : "Preview", act, on, 3, 3) { ToolTip = tip };
        // a plain sign where a row of black keys would shout
        if (size <= 11) return new Press(Part.Icon, Icon(icon, size, null), act, tip ?? icon) { Width = 24, Height = 24, On = false, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center };
        return new RoundKey(this, icon, null, icon is "trash" or "add" or "newfolder" ? Tone.Brown : Tone.Black, act, name: tip ?? icon) { ToolTip = tip };
    }

    // MARK: Square keys stay down

    /// The face of a square key; a bank rounds only its two ends, and neighbors share a line.
    internal sealed class Face : Decorator
    {
        readonly UlmSkin k; readonly double l, q, thick; State s; public Face(UlmSkin k, double l, double q, double thick, UIElement child) { this.k = k; this.l = l; this.q = q; this.thick = thick; Child = child; }
        public State State { set { if (s == value) return; s = value; InvalidateVisual(); if (Child != null) Child.RenderTransform = new TranslateTransform(0, s.On || s.Down ? 1 : 0); } }
        protected override void OnRender(DrawingContext dc) => k.Slab(dc, new Rect(RenderSize), l, q, s, thick);
    }
    internal sealed class SlabKey : Press
    {
        public SlabKey(UlmSkin k, string label, Action act, bool on, double l, double q, FrameworkElement? icon = null) : base(Part.Act, null, act, label)
        {
            FrameworkElement inside = icon ?? k.Say(label, 13); if (inside is TextBlock t) t.ClearValue(TextBlock.ForegroundProperty); inside.HorizontalAlignment = HorizontalAlignment.Center; inside.Margin = icon == null ? new Thickness(12, 0, 12, 0) : new Thickness(8, 0, 8, 0); var face = new Face(k, l, q, 1, inside); Content = face; Tag = label; Padding = default; HorizontalContentAlignment = HorizontalAlignment.Stretch; VerticalContentAlignment = VerticalAlignment.Stretch; Height = 28 * Big; VerticalAlignment = VerticalAlignment.Center;
            void Show(State s) { face.State = s; System.Windows.Documents.TextElement.SetForeground(face, B(s.Off ? k.T.Dim : s.On ? k.OnDown : k.T.Ink)); } Changed += Show; On = on; Show(State);
        }
    }
    FrameworkElement Bank(IReadOnlyList<(string label, bool on, Action act)> keys, bool wide = false)
    {
        Panel p = wide ? new UniformGrid { Rows = 1 } : new StackPanel { Orientation = Orientation.Horizontal }; for (var i = 0; i < keys.Count; i++) { var (label, on, act) = keys[i]; p.Children.Add(new SlabKey(this, label, act, on, i == 0 ? 3 : 0, i == keys.Count - 1 ? 3 : 0) { Margin = new Thickness(i == 0 ? 0 : -1, 0, 0, 0) }); }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle); p.HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left; p.VerticalAlignment = VerticalAlignment.Center; return p;
    }
    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false) => Bank(items.Select(i => (i.label, Equals(i.value, current), (Action)(() => pick(i.value)))).ToList(), wide);
    public override FrameworkElement Views(string now, Action<string> pick) => Bank(new[] { ("List", now == "list", (Action)(() => pick("list"))), ("Grid", now == "icons", () => pick("icons")) });
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name) => base.Switch(on, changed, name).Also(s => s.Width = SwitchWide);

    /// One good knob: 280 degrees, ten steps. Drag up and down, turn the wheel, or use the arrows.
    internal sealed class Knob : FrameworkElement
    {
        readonly UlmSkin k; readonly bool marks; readonly Action<double> set; readonly string what; double v; Point from; double was;
        public event Action<double>? Turned;
        public Knob(UlmSkin k, double size, double value, string what, Action<double> set, bool marks = false)
        {
            this.k = k; this.marks = marks; this.set = set; this.what = what; v = Math.Clamp(value, 0, 1); Width = Height = size; Focusable = true; FocusVisualStyle = null; Cursor = Cursors.SizeNS; VerticalAlignment = VerticalAlignment.Center; Name_();
            IsKeyboardFocusedChanged += (_, _) => InvalidateVisual();
        }
        public double Value { get => v; set { v = Math.Clamp(value, 0, 1); Name_(); InvalidateVisual(); } }
        void Name_() => AutomationProperties.SetName(this, $"{what} {Math.Round(v * 10)} of 10");
        void To(double x) { x = Math.Round(Math.Clamp(x, 0, 1) * 10) / 10; if (Math.Abs(x - v) < 0.001) return; Value = x; set(x); Turned?.Invoke(x); }
        protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e) { from = e.GetPosition(this); was = v; CaptureMouse(); Focus(); e.Handled = true; }
        protected override void OnMouseMove(MouseEventArgs e) { if (IsMouseCaptured) { var p = e.GetPosition(this); To(was + (from.Y - p.Y + p.X - from.X) / 140); } }
        protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e) { ReleaseMouseCapture(); e.Handled = true; }
        protected override void OnMouseWheel(MouseWheelEventArgs e) { To(v + Math.Sign(e.Delta) * 0.1); e.Handled = true; }
        protected override void OnKeyDown(KeyEventArgs e) { var d = e.Key switch { Key.Up or Key.Right => 0.1, Key.Down or Key.Left => -0.1, _ => 0.0 }; if (d == 0) return; To(v + d); e.Handled = true; }
        static readonly Brush body = Radial(); static Brush Radial() { var g = new RadialGradientBrush { Center = new Point(0.5, 0.3), GradientOrigin = new Point(0.5, 0.3), RadiusX = 0.8, RadiusY = 0.8 }; g.GradientStops.Add(new GradientStop(C(0x3C3934), 0)); g.GradientStops.Add(new GradientStop(C(0x262421), 0.7)); g.Freeze(); return g; }
        protected override void OnRender(DrawingContext dc)
        {
            double r = ActualWidth / 2; var c = new Point(r, r); Point On(double a, double d) => new(r + Math.Sin(a) * d, r - Math.Cos(a) * d); dc.DrawEllipse(Brushes.Transparent, null, c, r + 3, r + 3);
            if (marks) for (var i = 0; i <= 10; i++) { var t = (-140 + 28 * i) * Math.PI / 180; dc.DrawLine(P(k.T.Ink, i % 5 == 0 ? 2 : 1), On(t, r + 6), On(t, r + 11)); }
            for (var i = 0; i < 3; i++) dc.DrawEllipse(B(C(0x23211E), 0.09), null, new Point(r, r + 3), r + 2.5 + i, r + 2.5 + i); dc.DrawEllipse(B(k.Recess), P(k.Ring), c, r + 2.5, r + 2.5); dc.DrawEllipse(B(C(0x23211E)), null, c, r, r); dc.DrawEllipse(body, P(C(0x57524A)), c, r - Math.Max(3.5, r * 0.18), r - Math.Max(3.5, r * 0.18));
            var a = (-140 + 280 * v) * Math.PI / 180; dc.DrawLine(P(C(0xF6F3EB), 2.5), On(a, r - 2), On(a, r * 0.32)); if (IsKeyboardFocused) dc.DrawEllipse(null, P(k.T.Ink, 2), c, r + 6, r + 6);
        }
    }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Say(Low(text), 13, true);
    public override FrameworkElement Label(string text) => Say(Low(text), 12, c: T.Dim);
    public override FrameworkElement Badge(int n) => new Box(Part.Badge, Say(n > 9 ? "9+" : n.ToString(), 11 / Look.TextScale, true, T.Bg, line: 14 / Look.TextScale).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)) { Height = 18, MinWidth = 18, IsHitTestVisible = false };
    public override FrameworkElement Tag(string text, string tone) => base.Tag(text, tone);
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(8, Say(value, small ? 32 : 56, line: small ? 32 : 44), Ui.V(0, Say(unit, 13, c: T.Dim), Say(Low(word), 13, true)).Also(v => v.VerticalAlignment = VerticalAlignment.Bottom));

    // MARK: A page: its name, one line about it, then groups under ink lines

    public override double PageWidth => 1264;
    internal static double Side => View?.Side ?? 32;
    /// Scrolls between the glass and the keys; the bar takes its room from the margin, so everything stays under the glass's edges.
    internal static ScrollViewer Roll(FrameworkElement content, double top = 0, double bottom = 16)
    {
        var s = Ui.Scroller(content); double pad = Side; void Fit() { var bar = s.ComputedVerticalScrollBarVisibility == Visibility.Visible ? 10 : 0; var m = new Thickness(pad, top, pad - bar - (bar > 0 ? 6 : 0), bottom); if (content.Margin != m) content.Margin = m; s.Margin = new Thickness(0, 0, bar > 0 ? 6 : 0, 0); } content.Margin = new Thickness(pad, top, pad, bottom); s.ScrollChanged += (_, e) => { if (ReferenceEquals(e.OriginalSource, s)) Fit(); }; return s;
    }
    internal FrameworkElement Titled(string title, string? note, UIElement? right = null, bool line = true)
    {
        var words = Ui.V(2, Say(title, 24, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1))); if (note != null) words.Children.Add(Say(note, 14, c: T.Dim, wrap: true));
        var d = new DockPanel { Margin = new Thickness(0, 0, 0, 12) }; if (right is FrameworkElement r) { r.VerticalAlignment = VerticalAlignment.Bottom; r.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); } d.Children.Add(words); return line ? new StackPanel { Children = { d, Rule() } } : d;
    }
    public override FrameworkElement PageHead(PageSpec p)
    {
        var acts = p.Actions as FrameworkElement; var sentence = p.Sentence != null && p.Note != null ? $"{p.Sentence.TrimEnd('.')}. {p.Note}" : p.Sentence ?? p.Note; var head = (FrameworkElement)new Border(); var tool = Tools.All.Any(t => t.Title == p.Name) && p.Name != "Free Up Space";
        // what doesn't fit beside the name goes under it
        var slot = new Adapt(tight => { if (acts != null) Loose(acts); if (!tight || acts == null) return Titled(p.Name, sentence, acts, line: false); acts.HorizontalAlignment = HorizontalAlignment.Left; return Ui.V(0, Titled(p.Name, sentence, null, line: false), acts.Also(a => a.Margin = new Thickness(0, 0, 0, 12))); }, at: Wide(acts) + 360 * Big);
        var v = new StackPanel(); if (tool) v.Children.Add(new RoundKey(this, "back", "Tools", Tone.Black, () => TriageApplication.Current?.Main?.Go("utilities")) { HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, -8, 0, 4) }); v.Children.Add(slot); v.Children.Add(Rule()); return v;
    }
    static double Wide(FrameworkElement? e) { if (e == null) return 0; e.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity)); return e.DesiredSize.Width; }
    public override UIElement Page(PageSpec p)
    {
        var top = Tools.All.Any(t => t.Title == p.Name) ? 16 : 24; var head = PageHead(p); if (p.Name != "Settings") Under(p.Body.FirstOrDefault());
        if (p.Fill)
        {
            var d = new DockPanel { Margin = new Thickness(Side, top, Side, 0) }; DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
            foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); d.Children.Add(b); } return d;
        }
        var col = new StackPanel(); col.Children.Add(head); foreach (var b in p.Body) col.Children.Add(b); var s = Roll(col, top); if (p.Foot is not FrameworkElement end) return s; end.Margin = new Thickness(Side, 0, Side, 0); return new FootPanel(s, end);
    }
    /// The first group stands under the title's own line, so it doesn't draw another.
    static void Under(UIElement? e) { if (e is StackPanel { Children: [Border { Height: 1 } line, ..] } v) { line.Visibility = Visibility.Collapsed; v.Margin = new Thickness(v.Margin.Left, 0, v.Margin.Right, v.Margin.Bottom); } else if (e is FrameworkElement { Margin.Top: < 8 } f) f.Margin = new Thickness(f.Margin.Left, 8, f.Margin.Right, f.Margin.Bottom); }
    /// The end of a list. Its key is the page's answer, so it's the yellow one, at the lower right.
    public override FrameworkElement Foot(string title, string note, UIElement? button)
    {
        void Yellow(UIElement? e) { if (e is RoundKey { Tone: not Tone.Red } r) { r.Tone = Tone.Yellow; r.After = true; } else if (e is Panel p && p.Children.Count > 0) { EndOf(p); Yellow(p.Children[^1]); } } Yellow(button);
        return new StackPanel { Children = { Rule(), Ui.Row(Ui.V(0, Say(title, 14, true), Say(note, 12, c: T.Dim, wrap: true)), button).Also(r => r.Margin = new Thickness(0, 9, 0, 10)) } };
    }
    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 20 * Look.Density, 0, 0) }; if (title.Length > 0) { v.Children.Add(Rule()); v.Children.Add(Gap(Heading(title), 0, 10)); } if (note != null) v.Children.Add(Gap(Say(note, 13, c: T.Dim, wrap: true, line: 18), 0, 2).Also(t => t.MaxWidth = 760)); if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 8 }); foreach (var k in kids) if (k != null) v.Children.Add(k); return v;
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows) { var v = new StackPanel(); foreach (var r in rows) if (r != null) v.Children.Add(new Border { Child = r, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, v.Children.Count == 0 ? 0 : 1, 0, 0) }); return v; }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control) { EndOf(control); var e = base.Setting(title, hint, control); e.MinHeight = 40 * Look.Density; e.Margin = new Thickness(0, 3 * Look.Density, 0, 3 * Look.Density); return e; }
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        EndOf(right); var words = Ui.V(0, Say(title, 13, true)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Say(sub, 13, c: tone == "warn" ? T.Warn : T.Dim, wrap: true, line: 18)); words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 28 * Look.Density, Margin = new Thickness(click == null ? 0 : 8, 6 * Look.Density, click == null ? 0 : 8, 6 * Look.Density) }; if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 12, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); } if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words); return click == null ? d : new Press(Part.Line, d, click, title);
    }
    public override FrameworkElement Fact(string name, string value) { var g = Cols(-1, -2); g.ColumnDefinitions[0].MaxWidth = 176 * Big; g.Margin = new Thickness(0, 2, 0, 2); At(g, Dim(Low(name)), 0).Also(t => { t.VerticalAlignment = VerticalAlignment.Top; t.Margin = new Thickness(0, 0, 8, 0); }); At(g, Say(value, 13, wrap: true), 1).ToolTip = value; return g; }

    // MARK: Readings

    internal static string Said(Reading r) => r.Of.StartsWith("used of") ? $"{r.Value.Split(' ')[0]} {r.Of[5..]}" : r.Id == "disk" ? $"{r.Value} free" : r.Id == "battery" && r.Who.StartsWith("Not plugged") ? $"{r.Value}, not plugged in" : r.Id == "net" ? $"{r.Value} {r.Of}".Trim() : r.Past && r.Of.Length > 0 ? $"{r.Value}, {r.Of}" : r.Value;
    static string Told(Reading r) => $"{r.Name}, {$"{r.Value} {r.Of}".Trim()}. {r.Who}";
    public override FrameworkElement Line(Reading r)
    {
        var g = Cols(110 * Big, 272, 170 * Big, -1, 16); g.Height = HeightOf(Part.Line) * Look.Density; At(g, Say(Low(r.Name), 13, true), 0); At(g, new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, VerticalAlignment = VerticalAlignment.Center }, 1); At(g, Say(Said(r), 13, r.Past), 2).Margin = new Thickness(20, 0, 8, 0); var who = At(g, Dim(r.Who), 3); if (r.Open != null) At(g, Icon("chevron", 10, B(T.Ink)), 4);
        g.SizeChanged += (_, e) => { var tight = e.NewSize.Width < 700 * Big; who.Visibility = tight ? Visibility.Hidden : Visibility.Visible; g.ColumnDefinitions[1].Width = new GridLength(Math.Clamp(e.NewSize.Width - 340 * Big, 110, 272)); }; var tip = r.Tip.Length > 0 ? r.Tip : null; if (r.Open == null) { AutomationProperties.SetName(g, Told(r)); g.ToolTip = tip; return g; } return new Press(Part.Line, g, r.Open, Told(r)) { ToolTip = tip };
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = Cols(72 * Big, 126, -1); g.Height = 26 * Big; At(g, Say(Low(r.Name), 13), 0); At(g, new Holes(10, 1, r.Fraction * 10, 126), 1); At(g, Right(Say(value, 13, r.Past)), 2); g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    /// A reading in a narrow column: its name and number, then twenty holes across.
    FrameworkElement Driver(Reading r)
    {
        var g = Cols(-1, 0, 20); At(g, Say(Low(r.Name), 13, true), 0); At(g, Say(Said(r), 13, r.Past), 1); if (r.Open != null) At(g, Right(Icon("chevron", 9, B(T.Ink)).Also(i => i.Width = i.Height = 12)), 2); var m = new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, Margin = new Thickness(0, 7, 0, 0) }; var v = new StackPanel { Children = { g, m }, Margin = new Thickness(0, 8, 0, 11) }; var line = new Border { Child = v, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1) };
        return new Press(Part.Line, line, r.Open, Told(r)) { Padding = default, ToolTip = r.Tip.Length > 0 ? r.Tip : null };
    }

    public override FrameworkElement Act(HomeAction a, bool narrow) { RoundKey p = null!; p = new RoundKey(this, a.Icon, a.Title, Tone.Brown, () => a.Act(p)) { ToolTip = a.Caption }; return p; }
    public override FrameworkElement Strip(IReadOnlyList<Share> parts) => base.Strip(parts);
    /// Black keys look at something; brown ones change something.
    static readonly HashSet<string> changes = new() { "space", "apps", "uninstall", "browsers", "startup", "tidy", "pdf", "convert", "rename", "autopilot", "sound" };
    public override FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var d = new DockPanel(); var pic = Icon(icon, 0, null); pic.Width = pic.Height = 17; var dome = new Dome(this, changes.Contains(Kit.Name(icon) ?? icon) ? Tone.Brown : Tone.Black, 29, pic) { Margin = new Thickness(3, 0, 13, 0) }; DockPanel.SetDock(dome, Dock.Left); d.Children.Add(dome); d.Children.Add(Ui.V(0, Say(title, 13, true, line: 16), Say(Low(note), 12, c: T.Dim, line: 15)).Also(v => v.VerticalAlignment = VerticalAlignment.Center)); return new Press(Part.Act, d, open, $"{title}. {note}") { Padding = default, Height = 39.5 * Big, ToolTip = note }.Also(p => p.Changed += s => dome.State = s);
    }
    public override FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child);
    /// One sentence where the first row would be. No drawing.
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button) { var v = Ui.V(2, Say(title, 17, wrap: true)); if (text.Length > 0) v.Children.Add(Say(text, 14, c: T.Dim, wrap: true).Also(t => t.MaxWidth = 560)); if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 10, 0, 0); v.Children.Add(b); } v.Margin = new Thickness(0, 16, 0, 16); return v; }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        EndOf(button); var words = Ui.V(0, Say(what, 14, true, wrap: true)); if (then.Length > 0) words.Children.Add(Say(then, 14, wrap: true)); return Ui.Row(words, (button as FrameworkElement)?.Also(b => { b.VerticalAlignment = VerticalAlignment.Center; b.Margin = new Thickness(16, 0, 0, 0); })).Also(r => r.Margin = new Thickness(0, 12, 0, 12));
    }
    public override FrameworkElement NeedRow(Need n)
    {
        var keys = Ui.H(18); if (n.Later != null) keys.Children.Add(new RoundKey(this, "forgotten", "Not Now", Tone.Black, n.Later, after: true)); keys.Children.Add(new RoundKey(this, "forward", n.Button, Tone.Brown, n.Act, after: true)); return new Box(Part.Need, Ui.Row(Ui.V(0, Say(n.Title, 14, true, wrap: true), Say(n.Detail, 14, c: T.Dim, wrap: true)), keys.Also(k => { k.VerticalAlignment = VerticalAlignment.Center; k.Margin = new Thickness(16, 0, 0, 0); })));
    }

    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var list = new StackPanel { Margin = new Thickness(0, 10, 0, 0) }; foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(8, Icon(i.Icon, 13, null), Ui.Lbl(i.Title, 13)), () => pick(i.Id), i.Title) { On = on, Height = HeightOf(Part.Nav) }); } KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained);
        Under(body is Panel { Children.Count: > 0 } all ? all.Children[0] : null); var hold = new Border { Child = body }; var s = Ui.Scroller(new LeftColumn { Child = hold.Also(h => h.MaxWidth = 900) }); hold.Padding = new Thickness(0, 0, 16, 16); var g = Cols(200 * Math.Min(1.2, Big), 32, -1); At(g, Ui.Scroller(list), 0); At(g, s, 2); return g;
    }

    // MARK: Lists

    static Col[] Small(Col[] c) => c.Select(x => x.SortKey == "date" && x.Width < 136 ? x with { Width = 130 } : x).ToArray();
    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        cols = Small(cols); var g = Table.NamesFirst(Table.Frame(cols), cols, 190); g.Height = HeightOf(Part.Head);
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey; var words = Ui.H(6, Ui.Lbl(Low(c.Title), 11, on ? FontWeights.Bold : FontWeights.Normal)); if (on) words.Children.Add(Icon(ascending ? "up" : "down", 9, null).Also(x => { x.Width = x.Height = 11; }));
            FrameworkElement e = words; if (c.SortKey is { } k) e = new Press(Part.Head, words, () => sort(k), $"Sort by {c.Title}") { On = on }; else foreach (var t in words.Children.OfType<TextBlock>()) t.Foreground = B(T.Dim); e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(c.Right ? 6 : i > 0 && cols[i - 1].Width is > 0 and < 45 && c.Width <= 0 ? -cols[i - 1].Width * Big + 6 : 6, 0, 6, 0); Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new Border { Child = g, Padding = new Thickness(2, 0, 2, 0), BorderBrush = B(T.Edge), BorderThickness = new Thickness(0, 0, 0, 1) };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt) { cols = Small(cols); foreach (var c in cells) EndOf(c); return base.TableRow(cols, cells, on, false).Also(r => { Table.NamesFirst((Grid)r.Child, cols, 190); r.Padding = new Thickness(2, 0, 2, 0); }); }
    public override Col[] FileColumns { get; } = { new("", 28), new("Name", 0, "name"), new("Changed", 130, "date"), new("Size", 84, "size", true), new("Kind", 84, "kind") };

    // MARK: Things that float

    /// The plate rises from the deck and covers the keys, so its answer is where the page's answer was. The glass stays live.
    public override FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var born = Environment.TickCount64; void Done(string id) { if (!Demo.On && Environment.TickCount64 - born < 500) return; done(id); }      // a double press can't confirm
        var keys = Ui.H(0); foreach (var b in q.Buttons.OrderBy(b => b.main)) { var id = b.id; var tone = b.main ? q.Danger ? Tone.Red : Tone.Yellow : b.label.StartsWith("Deny") ? Tone.Red : Tone.Black; var key = new RoundKey(this, b.main ? "check" : b.id is "no" or "cancel" || b.label is "Cancel" or "Not Now" ? "close" : SignFor(b.label), b.label, tone, () => Done(id), 44); key.Margin = new Thickness(8, 0, 0, 0); if (q.Danger ? b.id == "no" : b.main) key.Name = "MainButton"; keys.Children.Add(key); }
        var v = new StackPanel(); v.Children.Add(Say(q.Title, 28, wrap: true, line: 32)); v.Children.Add(new Border { Height = 12 });
        if (q.Rows.Count > 0) v.Children.Add(new Adapt(tight =>
        {
            var across = tight || q.Rows.Count == 1 ? 1 : 2; var g = across == 1 ? Cols(-1) : Cols(-1, 16, -1);
            foreach (var (r, i) in q.Rows.Select((r, i) => (r, i))) { if (i % across == 0) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); var line = Cols(r.Amount.Length > 0 ? 90 * Big : 0, -1); line.Margin = new Thickness(0, 10, 0, 14); if (r.Amount.Length > 0) At(line, Say(r.Amount, 20, line: 24).Also(t => t.VerticalAlignment = VerticalAlignment.Top), 0); At(line, Ui.V(0, Say(r.Name, 14, true, wrap: true), r.Detail.Length > 0 ? Say(r.Detail, 14, wrap: true) : new Border()), 1); At(g, new StackPanel { Children = { Rule(), line } }, across == 1 ? 0 : i % 2 * 2, i / across); } return g;
        }, 620 * Big));
        else v.Children.Add(Rule().Also(r => r.Margin = new Thickness(0, 0, 0, 12))); if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 0, 0, 8) }); if (q.Text.Length > 0) v.Children.Add(Say(q.Text, 14, wrap: true).Also(t => t.MaxWidth = 800 * Big));
        var body = new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }; keys.HorizontalAlignment = HorizontalAlignment.Right; keys.VerticalAlignment = VerticalAlignment.Bottom;
        var g2 = new Grid { MaxWidth = 1328 }; g2.ColumnDefinitions.Add(new ColumnDefinition()); g2.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g2.RowDefinitions.Add(new RowDefinition()); g2.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); At(g2, body, 0); At(g2, keys, 1);
        var plate = new Border { Background = B(T.Bg), BorderBrush = B(T.Ink), BorderThickness = new Thickness(0, 1, 0, 0), VerticalAlignment = VerticalAlignment.Bottom, MinHeight = 240, Padding = new Thickness(32, 24, 32, 12), Child = g2 }; var veil = new Border { Background = B(More("veil", C(0xBDB7A9))) }; var all = new Grid { Children = { veil, plate } };
        void Lay()
        {
            if (all.ActualWidth <= 0) return; var side = View != null && Window.GetWindow(all) is Shell ? View.Side : 24; plate.Padding = new Thickness(side, 24, side, side < 32 ? 14 : 18); plate.MaxHeight = Math.Max(200, all.ActualHeight - 24);
            // with little room, the keys go under the words
            var under = all.ActualWidth - Wide(keys) < 560 * Big; Grid.SetColumnSpan(body, under ? 2 : 1); Grid.SetRow(keys, under ? 1 : 0); Grid.SetColumn(keys, under ? 0 : 1); Grid.SetColumnSpan(keys, under ? 2 : 1); body.Margin = new Thickness(0, 0, under ? 0 : 24, under ? 12 : 0);
        }
        all.Loaded += (_, _) => { if (Window.GetWindow(all) is Shell && View is { } s) all.Margin = new Thickness(0, s.GlassEnds, 0, 0); else veil.Background = B(T.Bg); Lay(); if (Animates) { var t = new TranslateTransform(); plate.RenderTransform = t; t.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(plate.ActualHeight, 0, TimeSpan.FromMilliseconds(180)) { EasingFunction = new QuadraticEase { EasingMode = EasingMode.EaseOut } }); } };
        all.SizeChanged += (_, _) => Lay(); return all;
    }
    public override FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(12, Say(text, 12)); row.Children.Add(action != null ? new RoundKey(this, SignFor(action), action, Tone.Black, act) : IconButton("close", close, "Close", 10, false)); return new Border { Background = B(T.Bg), Child = row, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Padding = new Thickness(12, 0, 0, 0), Margin = new Thickness(32, 0, 32, 100) };
    }
    /// A window key: fourteen across, in a target twice that.
    internal Press Cap(Window w, Caption.Do what)
    {
        var path = what switch { Caption.Do.Close => "M2 2L6 6M6 2L2 6", Caption.Do.Minimize => "M1.6 4H6.4", _ => w.WindowState == WindowState.Maximized ? "M2.2 2.2H5.8V5.8H2.2Z" : "M4 1.6V6.4M1.6 4H6.4" }; var ring = new Border { Width = 16, Height = 16, CornerRadius = new CornerRadius(8), Background = B(Recess), BorderBrush = B(T.Edge), BorderThickness = new Thickness(1), Child = new Sketch(8, 8, 8, new Sketch.Stroke(path, 1, T.Dim)) { HorizontalAlignment = HorizontalAlignment.Center } };
        var b = new Press(Part.Act, ring, null, what.ToString()) { Width = 24, Height = 32, Padding = default, HorizontalContentAlignment = HorizontalAlignment.Center, Focusable = false, VerticalAlignment = VerticalAlignment.Center }; Caption.Wire(b, w, what); b.Changed += s => ring.Background = B(s.Down ? T.Line : s.Hover ? T.Surface : Recess); return b;
    }
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 44 }; var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag); bar.Children.Add(Ui.H(8, Mark(20), Say(title, 14, true)).Also(t => { t.Margin = new Thickness(24, 0, 60, 0); t.VerticalAlignment = VerticalAlignment.Center; t.IsHitTestVisible = false; })); bar.Children.Add(Cap(w, Caption.Do.Close).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.Margin = new Thickness(0, 0, 16, 0); }));
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); var line = Rule(); line.Margin = new Thickness(24, 0, 24, 0); DockPanel.SetDock(line, Dock.Top); d.Children.Add(line); d.Children.Add(body); return new Border { Background = B(T.Bg), BorderBrush = B(T.WindowEdge), BorderThickness = new Thickness(1), Child = d };
    }
    static System.Windows.Media.Effects.Effect Cast() { var e = new System.Windows.Media.Effects.DropShadowEffect { Color = C(0x23211E), Opacity = 0.3, BlurRadius = 18, ShadowDepth = 5, Direction = 270 }; e.Freeze(); return e; }
    public override FrameworkElement PanelFrame(UIElement body) => new Grid { Margin = new Thickness(14), Children = { new Border { Background = B(T.Bg), CornerRadius = new CornerRadius(8), Effect = Cast() }, new Box(Part.Panel, body) { Padding = default } } };
    /// The tray's panel, a pocket radio: the glass on top, the bank under it, and two keys at the foot.
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); void Go(Action a) { p.Close(); a(); } var s = Math.Min(1.2, Big); var scale = new Scale(this, true) { Height = 38 * s, Margin = new Thickness(18, 2, 18, 0) }; p.Pulse.Margin = default; p.Pulse.Height = 60; p.Body.Margin = new Thickness(0, 10, 0, 6);
        var head = new Live(() => Ui.Row(Ui.H(7, Say($"{Vitals.Bpm:0}", 36, c: Lit, line: 34), Ui.V(0, Say("bpm", 13, c: LitDim, line: 14), Say(Low(Vitals.Word), 13, true, Lit, line: 14))), Say(Vitals.Computer, 13, c: LitDim).Also(t => t.VerticalAlignment = VerticalAlignment.Center))) { Margin = new Thickness(12, 9, 12, 0) };
        var glass = new Border { Background = B(Glass), BorderBrush = B(GlassEdge), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(4), Child = new StackPanel { Children = { head, scale, new Border { Height = 60, Margin = new Thickness(8, 4, 8, 8), Child = Strip5(p.Pulse, 3, false) } } } };
        var foot = Ui.Row(new RoundKey(this, "space", "Free Up Space", Tone.Black, () => Go(() => TriageApplication.Current.Go("clean"))), new RoundKey(this, "forward", "Open Triage", Tone.Black, () => Go(TriageApplication.Current.ShowMain), after: true)); foot.Margin = new Thickness(0, 7, 0, 0);
        var v = new StackPanel { Width = 300 * Math.Min(1.25, Big), Margin = new Thickness(16, 12, 16, 8), Children = { glass, Gap(p.Tabs(), 0, 14, 0, 0), p.Body, Rule(), foot } }; return PanelFrame(v);
    }
}
