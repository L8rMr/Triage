using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Triage.App;

/// A page, as its parts. Sentence: what was found; without one the page is a place, and its name is the title.
public sealed class PageSpec
{
    public string Name = ""; public string? Sentence, Note;
    public UIElement? Actions, Foot;
    public List<UIElement> Body = new();
    /// The body takes all the room there is and scrolls itself (Files, Disk Map).
    public bool Fill;
    public PageBase? Owner;
}

/// One reading with its bar, the mark where Triage speaks up, and who's behind it.
public sealed record Reading(string Id, string Name, double Fraction, double? Mark, bool Past, bool Warn, string Value, string Of, string Who, string Tip, Action? Open);

/// A share of a whole, for a strip: ticked pieces are filled, the others outlined.
public sealed record Share(string Name, double Size, bool On, string Tip = "");

/// A row in a question: what it is, how much, and what happens to it.
public sealed record QRow(string Name, string Amount = "", string Detail = "", string Icon = "");

/// Something to answer. The answer is the pressed button's id, or null for Escape and "never mind".
public sealed class Question
{
    public string Title = "", Text = "", Icon = "help";
    /// The page or feature asking, for themes whose dialogs have a title bar.
    public string From = "Triage";
    public List<QRow> Rows = new(); public UIElement? Body;
    /// Left to right. The main one is pressed by Return.
    public List<(string id, string label, bool main)> Buttons = new();
    public bool Danger;      // can't be undone
    public double Width = 460;
}

/// What the tray panel is made of. Take the parts you place yourself out of the usual layout with Free. Tabs: Vitals, Connectivity, Sound.
public sealed record TrayParts(FrameworkElement Head, PulseLine Pulse, Func<FrameworkElement> Tabs, FrameworkElement Body, Action Free, Panel Buttons, Action Close);

/// A thing that needs a person: an AI's question, a reading past its mark.
public sealed record Need(string Id, string Icon, string Title, string Detail, string Button, Action Act, Action? Later = null, double Level = 0);

public abstract partial class Skin
{
    // MARK: Small measures for Windows' own controls (Skins/Styles.cs)

    public virtual string MenuShadow => "False";
    /// Line height in menus, drop-downs, and text boxes, for a font whose own is too tall for the theme's rows; NaN for the font's own.
    public virtual double ControlLeading => double.NaN;
    public virtual double KnobWidth => 26;
    /// True: a scrolled page never shows half a row at its foot.
    public virtual bool WholeRows => false;
    /// How big the tray panel says how the PC is.
    public virtual double PanelTitle => 16;
    public virtual double BarWidth => 14;
    public virtual double ThumbInset => 4;
    /// More XAML, if a skin needs a whole template of its own: a Style here replaces the shared one for the same control.
    public virtual string MoreStyles => "";
    /// XAML for Windows' scroll bars, when moving Part.Thumb isn't enough (arrows, a thumb of one size). Null: the usual ones.
    public virtual string? ScrollBars => null;
    /// Setters for the hint inside an empty field, as XAML attributes.
    public virtual string HintLook => "";
    /// How heavy the words in menus and drop-downs are, and the room kept on the left of a menu for a check mark (0: only when there is one).
    public virtual FontWeight MenuWeight => FontWeights.Normal;
    public virtual double MenuMark => 0;
    /// The small picture at the end of a drop-down; "" when its face already has one.
    public virtual string PopupSign => "down";

    // MARK: Pressed things

    public virtual FrameworkElement Button(string text, Action act, bool main, string? icon, bool small)
    {
        var part = main ? Part.Main : Part.Other;
        UIElement words = Ui.Lbl(text, 13, FontWeights.SemiBold);
        if (icon != null) words = Ui.H(6, Icon(icon, 12, null), words);
        var b = new Press(part, words, act) { Height = HeightOf(part, small), Tag = text, VerticalAlignment = VerticalAlignment.Center };
        if (small) { var p = PadOf(part); b.Padding = new Thickness(p.Left * 0.85, p.Top, p.Right * 0.85, p.Bottom); }
        return b;
    }
    public virtual FrameworkElement Link(string text, Action act) =>
        new Press(Part.Link, Ui.Lbl(text, 13, FontWeights.SemiBold), act) { Height = HeightOf(Part.Link) }.Also(p => p.Changed += s => ((TextBlock)p.Content).TextDecorations = s.Hover ? TextDecorations.Underline : null);
    public virtual FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        var h = HeightOf(Part.Icon);
        return new Press(Part.Icon, Icon(icon, size, null, on), act, tip ?? icon) { Width = h, Height = h, On = on, ToolTip = tip, VerticalAlignment = VerticalAlignment.Center };
    }
    /// One of several (Day | Week). `wide`: equal parts, across all the room there is.
    public virtual FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        Panel p = wide ? new System.Windows.Controls.Primitives.UniformGrid { Rows = 1 } : new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (v, label) in items)
        {
            var on = Equals(v, current); var val = v;
            p.Children.Add(new Press(Part.Choice, Ui.Lbl(label, 13, on ? FontWeights.SemiBold : FontWeights.Medium), () => pick(val)) { On = on, Height = HeightOf(Part.Choice), HorizontalContentAlignment = HorizontalAlignment.Center, Padding = wide ? new Thickness(4, 0, 4, 0) : PadOf(Part.Choice) });
        }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle);
        return new Box(Part.ChoiceFrame, p) { HorizontalAlignment = wide ? HorizontalAlignment.Stretch : HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Height = HeightOf(Part.ChoiceFrame) };
    }
    public virtual FrameworkElement Tick(bool on, bool partial, double size, Action? act, string? name)
    {
        size = HeightOf(Part.Tick);
        if (act == null) return new Box { Part = Part.Tick, On = on, Partial = partial, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new Press(Part.Tick, null, act, name) { On = on, Partial = partial, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
    }
    public virtual FrameworkElement Radio(bool on, Action act, string name) => new Press(Part.Radio, null, act, name) { On = on, Width = HeightOf(Part.Radio), Height = HeightOf(Part.Radio), VerticalAlignment = VerticalAlignment.Center };
    /// A switch; it flips itself, then tells the page.
    public virtual FrameworkElement Switch(bool on, Action<bool> changed, string name)
    {
        var h = HeightOf(Part.Switch); Press p = null!;
        p = new Press(Part.Switch, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = Math.Round(h * 5 / 3), Height = h, VerticalAlignment = VerticalAlignment.Center };
        return p;
    }

    // MARK: Words with a job

    /// A heading over a group ("Last 24 hours").
    public virtual FrameworkElement Heading(string text) => Text(text, 16, FontWeights.SemiBold, null, false, false);
    /// A quiet name for a small group.
    public virtual FrameworkElement Label(string text) => Text(text, 11, FontWeights.Normal, B(T.Dim), false, false);
    public virtual FrameworkElement Tag(string text, string tone)
    {
        var ink = tone switch { "good" => T.Good, "warm" => T.Busy, "warn" => T.Warn, _ => T.Dim };
        return new Box(Part.Tag, Text(text, 11, FontWeights.Normal, B(ink), false, false).Also(t => t.VerticalAlignment = VerticalAlignment.Center)) { Height = HeightOf(Part.Tag), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    }
    public virtual FrameworkElement Badge(int n) => new Box(Part.Badge, new TextBlock { Text = n > 9 ? "9+" : n.ToString(), FontFamily = Font, FontSize = 11, FontWeight = FontWeights.SemiBold, Foreground = InkOf(Part.Badge, default), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center })
        { Height = HeightOf(Part.Badge), MinWidth = HeightOf(Part.Badge), IsHitTestVisible = false };
    /// The big number: "78", then "bpm" over "Calm".
    public virtual FrameworkElement Number(string value, string unit, string word, bool small = false)
    {
        var n = new TextBlock { Text = value, FontFamily = NumberFont, FontSize = (small ? T.Number * 0.8 : T.Number) * Look.TextScale, FontWeight = FontWeights.Medium, Foreground = B(T.Ink), VerticalAlignment = VerticalAlignment.Bottom };
        n.LineHeight = n.FontSize * 0.8; n.LineStackingStrategy = LineStackingStrategy.BlockLineHeight; System.Windows.Documents.Typography.SetNumeralAlignment(n, FontNumeralAlignment.Tabular);
        return Ui.H(10, n, Ui.V(0, Text(unit, 14, FontWeights.Normal, B(T.Dim), false, false), Text(word, 14, FontWeights.SemiBold, null, false, false)).Also(v => v.VerticalAlignment = VerticalAlignment.Bottom)).Also(h => { h.VerticalAlignment = VerticalAlignment.Bottom; foreach (FrameworkElement k in h.Children) k.VerticalAlignment = VerticalAlignment.Bottom; });
    }

    // MARK: A page

    /// How wide a page's content grows before it stops.
    public virtual double PageWidth => 1120;
    public virtual FrameworkElement PageHead(PageSpec p)
    {
        var words = new StackPanel();
        if (p.Sentence != null) words.Children.Add(Text(p.Name, 14, FontWeights.Normal, B(T.Dim), false, false));
        words.Children.Add(Text(p.Sentence ?? p.Name, 28, FontWeights.SemiBold, null, false, true));
        if (p.Note != null) words.Children.Add(Text(p.Note, 13, FontWeights.Normal, B(T.Dim), false, true).Also(t => { t.MaxWidth = 760; t.Margin = new Thickness(0, 2, 0, 0); }));
        var d = new DockPanel { Margin = new Thickness(0, 0, 0, 14) };
        if (p.Actions is FrameworkElement a) { a.VerticalAlignment = p.Sentence != null ? VerticalAlignment.Bottom : VerticalAlignment.Center; a.Margin = new Thickness(16, 0, 0, p.Note != null ? 26 : 2); DockPanel.SetDock(a, Dock.Right); d.Children.Add(a); }
        d.Children.Add(words);
        AutomationProperties.SetHeadingLevel(words, AutomationHeadingLevel.Level1);
        return d;
    }

    public virtual UIElement Page(PageSpec p)
    {
        var pad = T.Pad * Look.Density;
        if (p.Fill)
        {
            var d = new DockPanel { Margin = new Thickness(pad, 18, pad, 20) };
            var h = PageHead(p); DockPanel.SetDock(h, Dock.Top); d.Children.Add(h);
            if (p.Foot is FrameworkElement foot) { DockPanel.SetDock(foot, Dock.Bottom); d.Children.Add(foot); }
            foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); d.Children.Add(b); }
            return d;
        }
        var col = new StackPanel { MaxWidth = PageWidth, HorizontalAlignment = HorizontalAlignment.Stretch, Margin = new Thickness(pad, 18, pad, p.Foot == null ? 28 : 4) };
        col.Children.Add(PageHead(p));
        foreach (var b in p.Body) col.Children.Add(b);
        var s = Ui.Scroller(Left(col));
        if (p.Foot is not FrameworkElement f) return s;
        f.Margin = new Thickness(pad, 0, pad, 0); f.MaxWidth = PageWidth;
        return new FootPanel(s, Left(f));
    }
    static UIElement Left(FrameworkElement e) => new LeftColumn { Child = e };

    /// The end of a list: what's picked, and the main button.
    public virtual FrameworkElement Foot(string title, string note, UIElement? button) =>
        Ui.Row(Ui.V(0, Text(title, 14, FontWeights.SemiBold, null, false, false), Text(note, 11, FontWeights.Normal, B(T.Dim), false, true)), button).Also(r => r.Margin = new Thickness(0, 16, 0, 16));

    /// A titled group. `kids` stand one under another.
    public virtual FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, 22 * Look.Density, 0, 0) };
        if (title.Length > 0) v.Children.Add(Heading(title));
        if (note != null) v.Children.Add(Text(note, 11, FontWeights.Normal, B(T.Dim), false, true).Also(t => t.MaxWidth = 760));
        if (title.Length > 0 || note != null) v.Children.Add(new Border { Height = 8 });
        foreach (var k in kids) if (k != null) v.Children.Add(k);
        return v;
    }
    /// Rows with a line between them.
    public virtual FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel();
        foreach (var r in rows) if (r != null) v.Children.Add(new Border { Child = r, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, v.Children.Count == 0 && r.Uid != "setting" ? 1 : 0, 0, 1) });      // settings start under their heading
        return v;
    }
    /// A setting: its name, a hint, and the control at the end.
    public virtual FrameworkElement Setting(string title, string? hint, UIElement? control)
    {
        var words = Ui.V(1, Text(title, 13, FontWeights.Normal, null, false, true));
        if (!string.IsNullOrEmpty(hint)) words.Children.Add(Text(hint, 11, FontWeights.Normal, B(T.Dim), false, true).Also(t => t.MaxWidth = 560));
        return Ui.Row(words.Also(w => w.VerticalAlignment = VerticalAlignment.Center), (control as FrameworkElement)?.Also(c => c.Margin = new Thickness(20, 0, 0, 0))).Also(r => { r.MinHeight = 46 * Look.Density; r.Margin = new Thickness(0, 5 * Look.Density, 0, 5 * Look.Density); r.Uid = "setting"; });
    }
    /// A thing in a list: a picture, a name, a line about it, and something at the end.
    public virtual FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        var words = Ui.V(0, Text(title, 14, FontWeights.SemiBold, null, false, false));
        if (!string.IsNullOrEmpty(sub)) words.Children.Add(Text(sub, 11, FontWeights.Normal, B(tone switch { "warn" => T.Warn, "warm" => T.Busy, _ => T.Dim }), false, true));
        words.VerticalAlignment = VerticalAlignment.Center;
        var d = new DockPanel { MinHeight = 34 * Look.Density, Margin = new Thickness(0, 7 * Look.Density, 0, 7 * Look.Density) };
        if (icon is FrameworkElement i) { i.Margin = new Thickness(0, 0, 14, 0); i.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(i, Dock.Left); d.Children.Add(i); }
        if (right is FrameworkElement r) { r.Margin = new Thickness(16, 0, 0, 0); r.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words);
        return click == null ? d : new Press(Part.Line, d, click, title);
    }
    /// "Kind   Installer".
    public virtual FrameworkElement Fact(string name, string value)
    {
        var g = new Grid { Margin = new Thickness(0, 2, 0, 2) };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(0.9, GridUnitType.Star), MaxWidth = 190 }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(2, GridUnitType.Star) });
        g.Children.Add(Text(name, 11, FontWeights.Normal, B(T.Dim), false, false)); var v = Text(value, 11, FontWeights.Normal, null, false, true); v.ToolTip = value; Grid.SetColumn(v, 1); g.Children.Add(v);
        return g;
    }

    public virtual FrameworkElement Line(Reading r)
    {
        var g = new Grid { Height = HeightOf(Part.Line) * Look.Density };
        foreach (var w in new[] { new GridLength(92 * Math.Max(1, Look.TextScale)), new GridLength(1, GridUnitType.Star), new GridLength(190 * Math.Max(1, Look.TextScale)), new GridLength(250), new GridLength(16) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(UIElement e, int c, double left = 0) { ((FrameworkElement)e).VerticalAlignment = VerticalAlignment.Center; ((FrameworkElement)e).Margin = new Thickness(left, 0, 0, 0); Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Text(r.Name, 14, FontWeights.Normal, null, false, false), 0);
        Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn }, 1);
        var v = Text("", 14, FontWeights.Normal, null, false, false); v.Inlines.Clear();
        v.Inlines.Add(new System.Windows.Documents.Run(r.Value) { FontWeight = FontWeights.SemiBold }); if (r.Of.Length > 0) v.Inlines.Add(new System.Windows.Documents.Run(" " + r.Of) { Foreground = B(T.Dim) });
        Put(v, 2, 20);
        var who = Text(r.Who, 11, FontWeights.Normal, B(T.Dim), false, false); Put(who, 3, 20);
        if (r.Open != null) Put(Icon("forward", 10, B(T.Faint)), 4);
        // narrow: who's behind it moves into the tooltip
        g.SizeChanged += (_, e) => { var narrow = e.NewSize.Width < 800; g.ColumnDefinitions[3].Width = new GridLength(narrow ? 0 : 250); who.Visibility = narrow ? Visibility.Collapsed : Visibility.Visible; };
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null;
        var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}";
        return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say);
    }

    /// A reading in a narrow place (the tray's panel). `value`: short, like "23 of 36 GB".
    public virtual FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = 30 }; var k = Math.Max(1, Look.TextScale);
        foreach (var w in new[] { new GridLength(78 * k), new GridLength(1, GridUnitType.Star), new GridLength(92 * k) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Text(r.Name, 13, FontWeights.Normal, null, false, false), 0); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, Warn = r.Warn, Margin = new Thickness(12, 0, 12, 0) }, 1);
        Put(Text(value, 13, FontWeights.Normal, B(r.Past ? T.Ink : T.Dim), false, false).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2);
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; AutomationProperties.SetName(g, $"{r.Name}, {value}");
        return r.Open == null ? g : new Press(Part.Line, g, r.Open, $"{r.Name}, {value}");
    }

    /// One of Home's four actions. `narrow`: without its caption.
    public virtual FrameworkElement Act(HomeAction a, bool narrow)
    {
        var d = narrow ? 36.0 : 44; var c = new Border { Width = d, Height = d, CornerRadius = new CornerRadius(Math.Min(d / 2, Corner(Part.Icon))), Background = B(T.Surface), Child = Icon(a.Icon, narrow ? 18 : 22, B(Accent)) };
        var words = Ui.V(0, Text(a.Title, 14, FontWeights.SemiBold, null, false, false), narrow ? null! : Text(a.Caption, 11, FontWeights.Normal, B(T.Dim), false, false)); words.VerticalAlignment = VerticalAlignment.Center; words.Margin = new Thickness(narrow ? 8 : 12, 0, narrow ? 0 : 8, 0);
        var row = new DockPanel(); DockPanel.SetDock(c, Dock.Left); row.Children.Add(c); row.Children.Add(words);
        Press p = null!; p = new Press(Part.Act, row, () => a.Act(p), $"{a.Title}. {a.Caption}") { ToolTip = narrow ? a.Caption : null }; return p;
    }

    public virtual FrameworkElement Strip(IReadOnlyList<Share> parts)
    {
        var g = new Grid { Margin = new Thickness(0, 0, 0, 18) }; g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(28) }); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var sum = Math.Max(1, parts.Sum(p => p.Size));
        foreach (var p in parts.Where(p => p.Size > 0))
        {
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(p.Size / sum, 0.004), GridUnitType.Star), MinWidth = 6 });
            var i = g.ColumnDefinitions.Count - 1;
            var b = new StripPiece(p.On) { Margin = new Thickness(i == 0 ? 0 : 2, 0, 0, 0), ToolTip = p.Tip.Length > 0 ? p.Tip : p.Name }; Grid.SetColumn(b, i); g.Children.Add(b);
            var t = Text(p.Name, 11, FontWeights.Normal, B(T.Dim), false, false).Also(x => x.Margin = new Thickness(i == 0 ? 0 : 2, 6, 4, 0)); Grid.SetColumn(t, i); Grid.SetRow(t, 1); g.Children.Add(t);
            b.SizeChanged += (_, e) => t.Visibility = e.NewSize.Width < 40 ? Visibility.Collapsed : Visibility.Visible;
        }
        return g;
    }
    public virtual void PaintStrip(DrawingContext dc, Rect r, bool on) => Fill(dc, r, on ? Accent : null, on ? null : T.Edge, Math.Min(4, T.Radius), 1.5);

    /// A tool: its picture, name, and what it's for.
    public virtual FrameworkElement Tile(string icon, string title, string note, Action open)
    {
        var d = new DockPanel { Margin = new Thickness(0, 8, 0, 8) };
        var i = Icon(icon, 16, B(Accent)); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 1, 12, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        d.Children.Add(Ui.V(0, Text(title, 13, FontWeights.SemiBold, null, false, false), Text(note, 11, FontWeights.Normal, B(T.Dim), false, true)));
        return new Press(Part.Tile, d, open, $"{title}. {note}");
    }

    public virtual FrameworkElement Card(UIElement child, double pad) => new Box(Part.Card, child) { Padding = new Thickness(pad * Look.Density) };
    /// Nothing here yet: why, and what to do if there's something to do.
    public virtual FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(6, Icon(icon, 16, B(T.Dim)).Also(i => i.HorizontalAlignment = HorizontalAlignment.Left), Heading(title), Text(text, 13, FontWeights.Normal, B(T.Dim), false, true).Also(t => t.MaxWidth = 520));
        if (button is FrameworkElement b) { b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, 8, 0, 0); v.Children.Add(b); }
        return v.Also(x => x.Margin = new Thickness(0, 24, 0, 24));
    }
    /// What went wrong, then what to do. In place, never a pop-up.
    public virtual FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var words = Ui.V(0, Text(what, 13, FontWeights.SemiBold, null, false, true)); if (then.Length > 0) words.Children.Add(Text(then, 11, FontWeights.Normal, B(T.Dim), false, true));
        var d = new DockPanel { Margin = new Thickness(0, 10, 0, 10) }; var i = Icon("warning", 16, B(T.Warn)); i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 1, 12, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        if (button is FrameworkElement b) { b.Margin = new Thickness(16, 0, 0, 0); DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); }
        d.Children.Add(words); return d;
    }
    public virtual FrameworkElement Waiting(string text) => Text(text, 13, FontWeights.Normal, B(T.Dim), false, true).Also(t => t.Margin = new Thickness(0, 16, 0, 16));

    /// Something that needs a person: filled, because it's the one thing on the page that does.
    public virtual FrameworkElement NeedRow(Need n)
    {
        var d = new DockPanel();
        var i = Icon(n.Icon, 24, B(n.Level >= 2 ? T.Warn : Accent)); i.Width = i.Height = 24; i.Margin = new Thickness(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); d.Children.Add(i);
        var buttons = Ui.H(8); if (n.Later != null) buttons.Children.Add(Link("Not Now", n.Later)); buttons.Children.Add(Button(n.Button, n.Act, true, null, false));
        buttons.Margin = new Thickness(16, 0, 0, 0); buttons.VerticalAlignment = VerticalAlignment.Center; DockPanel.SetDock(buttons, Dock.Right); d.Children.Add(buttons);
        d.Children.Add(Ui.V(0, Text(n.Title, 15, FontWeights.SemiBold, null, false, false), Text(n.Detail, 11, FontWeights.Normal, B(T.Dim), false, false)).Also(v => v.VerticalAlignment = VerticalAlignment.Center));
        return new Box(Part.Need, d);
    }

    /// Settings: its sections, and the one that's open. The list stays put while the section scrolls.
    public virtual FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var g = new Grid { MaxWidth = PageWidth, HorizontalAlignment = HorizontalAlignment.Stretch }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(168 * Math.Max(1, Look.TextScale)) }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(32) }); g.ColumnDefinitions.Add(new ColumnDefinition());
        var list = new StackPanel();
        foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(10, Icon(i.Icon, 13, B(on ? Accent : T.Dim), on), Ui.Lbl(i.Title, 13, on ? FontWeights.SemiBold : FontWeights.Normal)), () => pick(i.Id), i.Title) { On = on, Height = HeightOf(Part.Nav), Margin = new Thickness(0, 0, 0, 2) }); }
        g.Children.Add(Ui.Scroller(list));
        var s = Ui.Scroller(new Border { Child = body, Padding = new Thickness(0, 0, 12, 24) }); Grid.SetColumn(s, 2); g.Children.Add(s);
        g.SizeChanged += (_, e) => g.ColumnDefinitions[1].Width = new GridLength(e.NewSize.Width < 720 ? 20 : 32);
        return new LeftColumn { Child = g };
    }

    // MARK: Files

    /// True to set out Files yourself in FilesLayout. FilesSays false: its messages show in the window's own place, not at the foot of the list.
    public virtual bool OwnsFiles => false;
    public virtual bool FilesSays => true;
    public virtual FrameworkElement? FilesLayout(FilesSpec f) => null;
    /// The preview of one picked file. Null for the usual one. Only asked when OwnsFiles.
    public virtual FrameworkElement? FilePreview(PreviewSpec p) => null;
    /// Over a folder: its name, the path (every part can be clicked), and the filter and buttons. `nav`: the folder's own back,
    /// forward, and up, for when two are open; with one the window's arrows do it.
    public virtual FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        var t = Text(title, two ? 20 : 28, FontWeights.SemiBold, two && !active ? B(T.Dim) : null, false, false);
        if (two)
        {
            var top = Ui.Row(Ui.H(4, nav, t), null);
            return Ui.V(4, top, Ui.Row(path, null), tools).Also(v => v.Margin = new Thickness(0, 0, 0, 8));
        }
        var d = new DockPanel { Margin = new Thickness(0, 0, 0, 8) }; ((FrameworkElement)tools).VerticalAlignment = VerticalAlignment.Center; ((FrameworkElement)tools).Margin = new Thickness(16, 0, 0, 0);
        DockPanel.SetDock(tools, Dock.Right); d.Children.Add(tools); d.Children.Add(Ui.V(0, t, path));
        AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1);
        return d;
    }
    /// List or icons, as two small pictures side by side.
    public virtual FrameworkElement Views(string now, Action<string> pick)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var (v, name) in new[] { ("list", "List"), ("icons", "Icons") }) { var val = v; p.Children.Add(new Press(Part.Choice, Icon(v == "list" ? "list" : "grid", 13, null), () => pick(val), name) { On = now == v, Height = HeightOf(Part.Choice), Width = 36, Padding = new Thickness(0), ToolTip = name }); }
        return new Box(Part.ChoiceFrame, p) { Height = HeightOf(Part.ChoiceFrame), VerticalAlignment = VerticalAlignment.Center };
    }

    /// The columns of a folder: key "" is the picture, then "name", "date", "size", and "kind", in this theme's order and words.
    public virtual Col[] FileColumns { get; } = { new("", 34), new("Name", 0, "name"), new("Changed", 120, "date"), new("Size", 88, "size", true), new("Kind", 110, "kind") };
    /// How wide a folder's list has to be to show the Kind column.
    public virtual double KindRoom => 640;
    /// A heading over a file that starts a new group in a sorted folder ("Yesterday"), or null. `before`: the file above it.
    public virtual UIElement? FileGroup(Item? before, Item it, string sort) => null;
    public virtual string FileDate(DateTime d) => FilesPage.Short(d);

    /// Space around the rows of a folder, and around the names of its columns.
    public virtual Thickness ListPad => new(0, 4, 8, 12);
    public virtual Thickness HeadPad => new(0, 0, ListPad.Right, 0);

    // MARK: Tables

    /// A row was picked or let go. True: the skin showed it itself (only the name, say), so the words keep their colors.
    public virtual bool RowPicked(RowBox row, bool on) => false;

    public virtual FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.Frame(cols); g.Height = HeightOf(Part.Head);
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; var on = c.SortKey != null && c.SortKey == sortKey; if (c.Title.Length == 0) continue;
            var words = Ui.H(4, Ui.Lbl(c.Title, 11, on ? FontWeights.SemiBold : FontWeights.Normal));
            if (on) words.Children.Add(Icon(ascending ? "up" : "down", 9, null).Also(x => { x.Width = x.Height = 12; if (ascending) return; }));
            FrameworkElement e = words;
            if (c.SortKey is { } k) e = new Press(Part.Head, words, () => sort(k), $"Sort by {c.Title}") { On = on };
            else foreach (var t in words.Children.OfType<TextBlock>()) t.Foreground = B(T.Dim);
            e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.VerticalAlignment = VerticalAlignment.Center; e.Margin = new Thickness(6, 0, 6, 0);
            Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new Border { Child = g, Padding = new Thickness(PadOf(Part.Row).Left - 6, 0, PadOf(Part.Row).Right - 6, 0), BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1) };
    }
    /// A row of a table. `alt`: every other one, for files.
    public virtual RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var g = Table.Frame(cols);
        for (var i = 0; i < cols.Length && i < cells.Count; i++)
        {
            if (cells[i] is not FrameworkElement e) continue;
            e.Margin = new Thickness(6 + e.Margin.Left, 0, 6, 0); e.VerticalAlignment = VerticalAlignment.Center; if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right;
            Grid.SetColumn(e, i); g.Children.Add(e);
        }
        var p = PadOf(Part.Row);
        return new RowBox { Child = g, On = on, Alt = alt, MinHeight = HeightOf(Part.Row) * Look.Density, Padding = new Thickness(p.Left - 6, 2, p.Right - 6, 2) };
    }

    // MARK: Floating things

    /// What the page behind a question is covered with.
    public virtual Brush Shade => B(T.Shade);
    protected virtual void Float(FrameworkElement e) { if (e is Box) e.Effect = new System.Windows.Media.Effects.DropShadowEffect { Color = Color.FromRgb(T.Shadow.R, T.Shadow.G, T.Shadow.B), Opacity = T.Shadow.A / 255.0, BlurRadius = 48, ShadowDepth = 18, Direction = 270 }; }

    /// A question in the middle of the window. Call `done` with the button's id, or null.
    public virtual FrameworkElement Dialog(Question q, Action<string?> done)
    {
        var v = new StackPanel();
        v.Children.Add(Text(q.Title, 20, FontWeights.SemiBold, null, false, true));
        if (q.Rows.Count > 0) v.Children.Add(new Border { Height = 4 });
        foreach (var r in q.Rows)
            v.Children.Add(new Border { BorderBrush = B(T.LineUp), BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 9, 0, 9), Child = Ui.V(0, Ui.Row(Text(r.Name, 13, FontWeights.SemiBold, null, false, true), r.Amount.Length > 0 ? Text(r.Amount, 13, FontWeights.SemiBold, null, false, false) : null), r.Detail.Length > 0 ? Text(r.Detail, 11, FontWeights.Normal, B(T.Dim), false, true) : null!) });
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 10, 0, 0) });
        if (q.Text.Length > 0) v.Children.Add(Text(q.Text, 13, FontWeights.Normal, q.Rows.Count > 0 || q.Body != null ? null : B(T.Dim), false, true).Also(t => t.Margin = new Thickness(0, q.Rows.Count > 0 || q.Body != null ? 14 : 4, 0, 0)));
        v.Children.Add(DialogButtons(q, done).Also(b => b.Margin = new Thickness(0, 18, 0, 0)));
        var box = new Box(Part.Dialog, new ScrollViewer { Content = v, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false }) { Width = q.Width * Math.Max(1, Math.Min(1.3, Look.TextScale)), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) };
        Float(box);
        return box;
    }
    protected virtual FrameworkElement DialogButtons(Question q, Action<string?> done) =>
        Ui.H(8, q.Buttons.Select(b => (UIElement)Button(b.label, () => done(b.id), b.main, null, false).Also(x => { if (b.main) x.Name = "MainButton"; })).ToArray()).Also(h => h.HorizontalAlignment = HorizontalAlignment.Right);

    /// "3 files are in the Recycle Bin.  Undo"
    public virtual FrameworkElement Toast(string text, string? action, Action act, Action close)
    {
        var row = Ui.H(18, Text(text, 13, FontWeights.Normal, null, false, false));
        if (action != null) row.Children.Add(Link(action, act)); else row.Children.Add(IconButton("close", close, "Close", 10, false));
        var b = new Box(Part.Toast, row) { Height = HeightOf(Part.Toast), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16) };
        Float(b); return b;
    }

    /// The frame of a second window (Help, what's behind a reading). `body` is what's in it. Drag it by anything marked Caption.Drag.
    public virtual UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = 40 };
        var drag = new Border { Background = Brushes.Transparent }; Caption.Drag(drag, w); bar.Children.Add(drag);
        bar.Children.Add(Text(title, 13, FontWeights.SemiBold, null, false, false).Also(t => { t.Margin = new Thickness(20, 0, 60, 0); t.VerticalAlignment = VerticalAlignment.Center; t.IsHitTestVisible = false; }));
        bar.Children.Add(Caption.Button(w, Caption.Do.Close, new Size(46, 32)).Also(b => { b.HorizontalAlignment = HorizontalAlignment.Right; b.VerticalAlignment = VerticalAlignment.Top; }));
        var d = new DockPanel(); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(body);
        return new Border { Background = B(T.Bg), BorderBrush = B(T.WindowEdge), BorderThickness = new Thickness(1), Child = d };
    }
    /// The frame of a panel that floats on the desktop (the tray's, quick search, clipboard history).
    public virtual FrameworkElement PanelFrame(UIElement body)
    {
        var b = new Box(Part.Panel, body) { Margin = new Thickness(14), Padding = new Thickness(0) };
        b.Effect = new System.Windows.Media.Effects.DropShadowEffect { Color = Colors.Black, Opacity = 0.35, BlurRadius = 20, ShadowDepth = 5, Direction = 270 };
        return b;
    }

    /// The whole tray panel, for a theme that arranges it its own way; null for the usual one.
    public virtual FrameworkElement? Tray(TrayParts p) => null;

    // MARK: Charts

    /// The size of the small words on a chart.
    public virtual double ChartWord => Math.Max(12, T.Small - 1);

    public sealed record ChartPen(Color Color, double Width = 1.75, bool Filled = false, bool Dot = false, bool Rounded = true);
    public virtual ChartPen Chart(string key) => new(key == "heart" ? Beat(60) : Series(key), Filled: false, Dot: key == "app");
    public virtual FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) => new Sparkline(values, max, Chart(key)) { Height = height };
    public virtual FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels) => new Area(pts, Chart(key), min, max) { Height = height, XLabels = labels };
    public virtual FrameworkElement BarChart(IReadOnlyList<(string label, double value)> data, string key, double height) => new Bars(data, Chart(key)) { Height = height };
    /// The colors of a map of sizes, biggest first. A few shades that text reads on.
    public virtual Color MapColor(int i, bool folder) => Tokens.Blend(T.Selection, T.Bg, folder ? 0.12 * (i % 4) : 0.55);
    public virtual Color MapInk(int i, bool folder) => T.Ink;
    /// One box of the map. True: the skin drew it, words and all.
    public virtual bool PaintMapBox(DrawingContext dc, Rect r, int i, bool folder, bool hot, string name, string size) => false;
}

/// A row you can point at and click, without the weight of a button (a folder can have thousands).
public sealed class RowBox : Box
{
    public RowBox() { Part = Part.Row; MouseEnter += (_, _) => Hot = true; MouseLeave += (_, _) => Hot = false; }
    // on a strong selection (navy, black) every word in the row changes with it, not just the name
    List<(DependencyObject what, DependencyProperty p, object was)>? before;
    protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e) { base.OnPropertyChanged(e); if (e.Property == OnProperty) Ink(); }
    protected override void OnVisualChildrenChanged(DependencyObject added, DependencyObject removed) { base.OnVisualChildrenChanged(added, removed); if (On) Ink(); }
    void Ink()
    {
        if (before != null) { foreach (var (w, p, v) in before) w.SetValue(p, v); before = null; }
        if (Skin.Current.RowPicked(this, On)) return;
        var t = Skin.Current.T; if (!On || Tokens.Contrast(t.SelectionInk, t.Ink) < 2) return;
        before = new(); var ink = Skin.B(t.SelectionInk);
        void Walk(object? o)
        {
            if (o is TextBlock x) { before!.Add((x, TextBlock.ForegroundProperty, x.Foreground)); x.Foreground = ink; }
            else if (o is KitIcon i) { before!.Add((i, KitIcon.ForegroundProperty, i.Foreground)); i.Foreground = ink; }
            else if (o is Panel p) foreach (var c in p.Children) Walk(c);
            else if (o is Decorator d and not Box) Walk(d.Child);
        }
        Walk(Child);
    }

    public RowBox Does(Action? click, Action? twice = null)
    {
        if (click != null || twice != null) MouseLeftButtonDown += (_, e) => { if (e.ClickCount == 2 && twice != null) twice(); else click?.Invoke(); };
        return this;
    }
}

sealed class StripPiece : FrameworkElement
{
    readonly bool on; public StripPiece(bool on) { this.on = on; }
    protected override void OnRender(DrawingContext dc) { dc.DrawRectangle(Brushes.Transparent, null, new Rect(RenderSize)); Skin.Current.PaintStrip(dc, new Rect(RenderSize), on); }
}

/// The bar of a reading, a slider, or something underway.
public sealed class Meter : FrameworkElement
{
    static DependencyProperty D(string n) => DependencyProperty.Register(n, typeof(double), typeof(Meter), new FrameworkPropertyMetadata(n == "To" ? 1.0 : 0.0, FrameworkPropertyMetadataOptions.AffectsRender));
    public static readonly DependencyProperty ValueProperty = D("Value"), FromProperty = D("From"), ToProperty = D("To");
    public double Value { get => (double)GetValue(ValueProperty); set => SetValue(ValueProperty, value); }
    public double From { get => (double)GetValue(FromProperty); set => SetValue(FromProperty, value); }
    public double To { get => (double)GetValue(ToProperty); set => SetValue(ToProperty, value); }
    public double Fraction { get => To > From ? (Value - From) / (To - From) : 0; set { From = 0; To = 1; Value = double.IsFinite(value) ? value : 0; } }
    public double? MarkAt; public bool Past, Warn, Raised;
    public bool Live { get; set; }
    public double Inset { get; set; }
    /// Seconds since Triage opened, for a bar that moves.
    public static double Clock => Environment.TickCount64 % 86_400_000 / 1000.0;
    System.Windows.Threading.DispatcherTimer? moving;
    public Meter()
    {
        Height = Skin.Current.MeterHeight; SnapsToDevicePixels = true;
        Loaded += (_, _) =>
        {
            if (!Live || Inset > 0 || !Skin.Current.MeterMoves || Look.ReduceMotion || PulseLine.Still || moving != null) return;
            moving = new() { Interval = TimeSpan.FromMilliseconds(50) }; moving.Tick += (_, _) => { if (IsVisible) InvalidateVisual(); }; moving.Start();
        };
        Unloaded += (_, _) => { moving?.Stop(); moving = null; };
    }
    protected override void OnRender(DrawingContext dc)
    {
        var w = ActualWidth; if (w <= 0) return;
        var f = Inset > 0 ? (Inset + Math.Clamp(Fraction, 0, 1) * (w - 2 * Inset)) / w : Fraction;
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(RenderSize));
        Skin.Current.PaintMeter(dc, new Rect(RenderSize), new Skin.MeterLook(f, MarkAt, Past, Warn, Live, Raised, Inset > 0));
    }
}

/// Fills the width up to the child's MaxWidth, and keeps to the left past it.
public sealed class LeftColumn : Decorator
{
    protected override Size MeasureOverride(Size a) { Child?.Measure(a); return Child == null ? new Size() : new Size(double.IsInfinity(a.Width) ? Child.DesiredSize.Width : a.Width, Child.DesiredSize.Height); }
    protected override Size ArrangeOverride(Size f)
    {
        if (Child is FrameworkElement e) e.Arrange(new Rect(0, 0, Math.Min(f.Width, e.MaxWidth + e.Margin.Left + e.Margin.Right), f.Height));
        return f;
    }
}

/// A list with its foot right under it; when the list is too long to fit, the foot stays at the bottom edge and the list scrolls.
public sealed class FootPanel : Panel
{
    public FootPanel(UIElement list, UIElement foot) { Children.Add(list); Children.Add(foot); }
    protected override Size MeasureOverride(Size a)
    {
        Children[1].Measure(new Size(a.Width, double.PositiveInfinity));
        Children[0].Measure(new Size(a.Width, Math.Max(0, a.Height - Children[1].DesiredSize.Height)));
        return new Size(double.IsInfinity(a.Width) ? Children[0].DesiredSize.Width : a.Width, double.IsInfinity(a.Height) ? Children[0].DesiredSize.Height + Children[1].DesiredSize.Height : a.Height);
    }
    protected override Size ArrangeOverride(Size f)
    {
        var foot = Children[1].DesiredSize.Height; var list = Math.Min(Children[0].DesiredSize.Height, Math.Max(0, f.Height - foot));
        Children[0].Arrange(new Rect(0, 0, f.Width, list)); Children[1].Arrange(new Rect(0, list, f.Width, foot));
        return f;
    }
}

/// Attached helps: the hint in an empty text box.
public sealed class Aid : DependencyObject
{
    public static readonly DependencyProperty HintProperty = DependencyProperty.RegisterAttached("Hint", typeof(string), typeof(Aid), new PropertyMetadata(""));
    public static string GetHint(DependencyObject o) => (string)o.GetValue(HintProperty);
    public static void SetHint(DependencyObject o, string v) => o.SetValue(HintProperty, v);
    /// A small picture at the start of a field ("filter").
    public static readonly DependencyProperty SignProperty = DependencyProperty.RegisterAttached("Sign", typeof(string), typeof(Aid), new PropertyMetadata(""));
    public static string GetSign(DependencyObject o) => (string)o.GetValue(SignProperty);
    public static void SetSign(DependencyObject o, string v) => o.SetValue(SignProperty, v);
    /// The magnifying glass, in themes that draw a box around it. In the others the shell draws that box, so a field in a page keeps its plain frame.
    public static void SetFind(DependencyObject o) { if (Skin.Current.Id is "vitalos" or "classic" or "win11" or "aqua" or "apple" or "slumber" or "mac1bit" or "gnome") SetSign(o, "search"); }
}

/// Builds itself again when its width crosses a line (the design's narrow layout), not on every pixel.
public sealed class Adapt : Decorator
{
    readonly Func<bool, UIElement> build; readonly double at; bool? narrow;
    public Adapt(Func<bool, UIElement> build, double at = 860) { this.build = build; this.at = at; }
    protected override Size MeasureOverride(Size a)
    {
        // once narrow it stays narrow until there's clearly room: a scroll bar coming and going would otherwise switch it back and
        // forth for good, building the page again each time, and the window stops answering
        var n = !double.IsInfinity(a.Width) && a.Width <= at + (narrow == true ? 24 : 0);
        if (narrow != n || Child == null) { narrow = n; Child = build(n); }
        return base.MeasureOverride(a);
    }
}
