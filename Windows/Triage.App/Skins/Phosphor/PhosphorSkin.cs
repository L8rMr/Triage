using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using static Triage.App.Glass;

namespace Triage.App;

/// Phosphor: a green character screen from 1987. One green at four strengths, on a strict grid of cells (Glass.cs). Everything has a
/// key, everything can be clicked, and the heart line is the only curve.
[Skin("phosphor")]
public sealed class PhosphorSkin : Skin
{
    Color half, quarter, bold;
    public Color Of(Lit l) => l switch { Lit.Glass => T.Bg, Lit.Quarter => quarter, Lit.Half => half, Lit.Bold => bold, _ => T.Ink };

    protected override void Prepare()
    {
        // two sizes of cell that keep the font's dots square: Regular, and Large from 110%
        (CW, CH) = Look.TextScale >= 1.1 ? (12, 26) : (10, 22);
        Marks();
        T.Line = T.LineUp = T.Track = T.TrackUp = quarter; T.Edge = T.Dim = T.Faint = half; T.WindowEdge = quarter; T.Hover = Tokens.Blend(T.Bg, quarter, 0.35); T.WarnInk = T.Bg;
        T.Pad = 0; T.Row = T.ButtonH = T.FieldH = T.Tab = CH; T.Small = T.Body = T.Title = T.H2 = Em / Look.TextScale; T.H1 = 2 * T.Small; T.Number = 2 * T.Small;
    }
    void Marks() { half = More("half", Color.FromRgb(0x36, 0xA8, 0x64)); quarter = More("quarter", Color.FromRgb(0x1F, 0x6B, 0x40)); bold = More("bold", Color.FromRgb(0xD2, 0xFF, 0xE1)); }

    public override bool TakesColors => false;
    public override bool Animates => false;
    public override WindowShape Shape => new(Round: false);
    public override Color Beat(double bpm) => More("bold", T.Ink);
    public override Color Series(string key) => T.Ink;

    public override IReadOnlyList<Extra> Extras { get; } = new[]
    {
        new Extra("scan", "Scan lines", "The faint rows of a glass screen."), new Extra("glow", "Glow", "The soft light around letters and the heart line."),
    };
    public bool Scan => IsOn("scan") && !SystemParameters.HighContrast;
    public bool Glow => IsOn("glow") && !SystemParameters.HighContrast;

    // MARK: Type: one face, one weight, three sizes. What another theme makes heavy is brighter here

    public override FontFamily Font => Kit.Font("VT323"); public override FontFamily TitleFont => Font; public override FontFamily Mono => Font; public override FontFamily NumberFont => Font;
    public override double Size(double asked) => (asked >= 23 ? 2 : 1) * Em / Look.TextScale;
    public override FontWeight Weight(FontWeight asked) => FontWeights.Normal;
    public override bool Smooth => CW % 10 != 0;
    public override TextFormattingMode Formatting(double dpi) => TextFormattingMode.Display;
    public override double ControlLeading => CH;
    public override TextBlock Text(string text, double asked, FontWeight weight, Brush? color, bool mono, bool wrap)
    {
        var k = asked >= 23 ? 2 : 1;
        return new TextBlock
        {
            Text = text, FontFamily = Font, FontSize = Em * k, LineHeight = CH * k, LineStackingStrategy = LineStackingStrategy.BlockLineHeight, Foreground = color ?? Ink(weight >= FontWeights.SemiBold ? Lit.Bold : Lit.Normal),
            TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, HorizontalAlignment = HorizontalAlignment.Left,
        };
    }

    // MARK: Pictures: only arrows in lists; words do the rest

    public override double IconSize(double asked) => asked >= 32 ? 32 : 16;
    static readonly Dictionary<string, string> arrows = new() { ["down"] = "down", ["up"] = "up", ["forward"] = "right", ["back"] = "left", ["chevron"] = "right", ["chevron.right"] = "right", ["chevron.left"] = "left", ["chevron.down"] = "down" };
    public override FrameworkElement Icon(string symbol, double asked, Brush? brush, bool on = false)
    {
        if (arrows.TryGetValue(symbol, out var a)) return Glass.Sign(a, brush == Look.Secondary || brush == Look.Tertiary ? Lit.Half : Lit.Bold);
        return base.Icon(symbol, asked, brush, on);
    }
    public override FrameworkElement FileIcon(string path, string kind, bool dir, double size)
    {
        if (size >= 32) return new KitIcon(dir ? "folder" : kind switch { "Image" => "picture", "Video" => "video", "Audio" => "music", "PDF document" => "pdf", "Archive" => "archive", "Spreadsheet" => "sheet", "Program" => "installer", _ => "document" }, size >= 64 ? 64 : 32) { Foreground = Ink(Lit.Bold) };
        return dir ? Glass.Sign("right", Lit.Normal).Also(m => m.HorizontalAlignment = HorizontalAlignment.Right) : new Border { Width = CW, Height = CH };
    }
    public override FrameworkElement AppIcon(string? path, string name, double size) => new Border { Width = 0, Height = CH };

    // MARK: The heart line

    public override PulseStyle Pulse(PulseSize size) => new()
    {
        Width = 2, Speed = size switch { PulseSize.Panel => 100, PulseSize.Tiny => 56, _ => 140 }, Gap = size == PulseSize.Panel ? 15 : 20, Old = 0, Flat = true, GlowInk = 0.035, Over = half, Glow = Glow ? 5 : 0, Base = 0.74, Top = 0.08, Fade = 0, Dot = 1.6, Color = _ => bold,
    };

    // MARK: Painting

    public override double Corner(Part p) => 0;
    public override Vector Nudge(Part p, State s) => default;
    public override void Paint(DrawingContext dc, Part part, Rect r, State s)
    {
        if (half == default) Marks();
        var lit = s.Down ? bold : T.Ink; var on = !s.Off && (s.Hover || s.Down || s.Focus); double top = Math.Round((r.Height - CH) / 2) + r.Y;
        void Full(Color c) => dc.DrawRectangle(B(c), null, r);
        switch (part)
        {
            case Part.Page or Part.Window or Part.Code or Part.Well: Full(T.Bg); if (part is Part.Code or Part.Well) Glass.Lines(dc, r, part == Part.Code ? quarter : half); break;
            case Part.Side: Glass.Lines(dc, r, half); break;
            case Part.Card or Part.Need: Glass.Lines(dc, r, half); break;
            case Part.Menu or Part.Tip or Part.Toast or Part.Panel: Full(T.Bg); Glass.Lines(dc, r, T.Ink); break;
            case Part.Dialog: Full(T.Bg); Glass.Lines(dc, r, T.Ink); Glass.Lines(dc, new Rect(r.X + 4, r.Y + 4, Math.Max(0, r.Width - 8), Math.Max(0, r.Height - 8)), T.Ink); break;
            case Part.Main or Part.Other:
                if (on || s.On) Full(s.Partial && !s.Down ? bold : lit);
                if (r.Height < CH - 2) { if (!on) Glass.Lines(dc, r, half); break; }      // a small picture of one
                var edge = on || s.On || s.Partial ? T.Bg : half; Glass.Say(dc, "[", r.X, top, edge); Glass.Say(dc, "]", r.Right - CW, top, edge); break;
            case Part.Tick or Part.Radio:
                if (on) Full(lit); var mark = on || s.Alt ? T.Bg : half;
                Glass.Say(dc, part == Part.Tick ? "[" : "(", r.X, top, mark); Glass.Say(dc, part == Part.Tick ? "]" : ")", r.X + 2 * CW, top, mark);
                if (s.On || s.Partial) Glass.Say(dc, s.Partial && !s.On ? "-" : "X", r.X + CW, top, on || s.Alt ? T.Bg : s.Off ? half : bold); break;
            case Part.Switch:
                double w1 = 4 * CW, x = s.On ? r.X : r.X + w1; dc.DrawRectangle(B(s.Off ? quarter : on ? bold : T.Ink), null, new Rect(x, r.Y, s.On ? w1 : 5 * CW, r.Height));
                Glass.Say(dc, "On", r.X + CW, top, s.On ? T.Bg : half); Glass.Say(dc, "Off", r.X + w1 + CW, top, s.On ? half : T.Bg); break;
            case Part.Field: if (s.Focus) dc.DrawRectangle(B(T.Ink), null, new Rect(r.X, r.Bottom - 2, r.Width, 2)); else dc.DrawRectangle(B(s.Off ? quarter : half), null, new Rect(r.X, r.Bottom - 2, r.Width, 2)); break;
            case Part.Row or Part.Line or Part.Choice or Part.Chip or Part.Caption or Part.CaptionClose or Part.MenuItem or Part.Link or Part.Head or Part.NavChild or Part.Icon:
                if (part == Part.Row && !s.On && !s.Focus && !s.Down) { if (s.Hover) Glass.Sign(dc, "right", r.X, r.Y + (r.Height > CH ? 0 : top - r.Y), bold); break; }
                if (part is Part.Caption or Part.CaptionClose) { if (on) Full(s.Down ? T.Bg : bold); break; }
                if (part == Part.Choice && s.Alt) break;
                if (on || part == Part.Row && s.On) Full(lit); break;
            case Part.Nav:
                if (s.On && !on) Glass.Sign(dc, "right", r.X, top, r.Height < CH - 2 ? T.Bg : bold);
                if (on || s.On && r.Height < CH - 2) Full(lit); break;
            case Part.Act: if (on) Glass.Lines(dc, new Rect(r.X - 4, r.Y - 4, r.Width + 8, r.Height + 8), T.Ink); break;
            case Part.Thumb: dc.DrawRectangle(B(s.Hover || s.Down ? bold : T.Ink), null, r); break;
            case Part.Knob: dc.DrawRectangle(B(T.Bg), null, new Rect(r.X, r.Y + (r.Height - 18) / 2, r.Width, 18)); dc.DrawRectangle(B(s.Off ? half : s.Down ? T.Ink : bold), null, new Rect(r.X + 2, r.Y + (r.Height - 18) / 2, r.Width - 4, 18)); break;
            case Part.Tag or Part.Badge or Part.ChoiceFrame or Part.Tile: break;
        }
    }
    protected override void FocusRing(DrawingContext dc, Part part, Rect r) { }

    public override Brush InkOf(Part part, State s)
    {
        if (s.Off) return B(half);
        var on = s.Hover || s.Down || s.Focus;
        return part switch
        {
            Part.Caption or Part.CaptionClose => B(s.Down ? T.Ink : T.Bg), Part.Row or Part.Tile or Part.Act => B(T.Ink), Part.Tip => B(bold),
            Part.Nav => B(on ? T.Bg : s.On ? bold : T.Ink), Part.Head => B(on ? T.Bg : s.On ? bold : half), Part.Main or Part.Other => B(on || s.On ? T.Bg : T.Ink), _ => B(on ? T.Bg : T.Ink),
        };
    }
    public override Thickness PadOf(Part part) => part switch
    {
        Part.Main or Part.Other or Part.MenuItem or Part.Chip => new(CW, 0, CW, 0), Part.Menu => new(4, CH / 2, 4, CH / 2), Part.Nav => new(CW, 0, CW, 0), Part.NavChild => new(3 * CW, 0, CW, 0), Part.Row => new(CW, 0, CW, 0),
        Part.Field => new(0), Part.Tip => new(CW, 4, CW, 6), Part.Toast => new(2 * CW, 0, 2 * CW, 0), Part.Card or Part.Need or Part.Well or Part.Code or Part.Panel => new(CW, CH / 2, CW, CH / 2), Part.Dialog => new(3 * CW, CH, 3 * CW, CH), _ => new(0),
    };
    public override double HeightOf(Part part, bool small = false) => part switch { Part.Toast => 2 * CH, Part.Icon or Part.Badge or Part.Tag => CH, _ => CH };
    public override double KnobWidth => 10; public override double BarWidth => 10; public override double ThumbInset => 3;
    public override double MeterHeight => 18;
    public override void PaintMeter(DrawingContext dc, Rect r, MeterLook m)
    {
        var y = r.Y + Math.Round((r.Height - 14) / 2); Glass.Bar(dc, r.X, y, Math.Round(r.Width / 5) * 5, m.Fraction, m.Past ? bold : T.Ink, quarter);
        if (m.Mark is not double k) return;
        var x = Math.Round((r.X + Math.Clamp(k, 0, 1) * r.Width) / 2) * 2; dc.DrawRectangle(B(T.Bg), null, new Rect(x - 2, y, 6, 14)); dc.DrawRectangle(B(bold), null, new Rect(x, y - 2, 2, 18));
    }
    public override void PaintStrip(DrawingContext dc, Rect r, bool on) { if (on) dc.DrawRectangle(B(T.Ink), null, r); else dc.DrawRectangle(Dots(quarter), null, r); }

    // MARK: Keys. Each button on a page gets a letter of its own, from its words

    readonly Dictionary<string, string> letters = new();
    /// Kept for Undo, and for what a page's own keys do.
    readonly HashSet<char> taken = new() { 'U' };
    internal void FreshKeys(string reserved = "") { letters.Clear(); taken.Clear(); foreach (var c in "U" + reserved) taken.Add(c); }
    internal string KeyFor(string words)
    {
        if (letters.TryGetValue(words, out var k)) return k;
        foreach (var c in words.ToUpperInvariant()) if (c is >= 'A' and <= 'Z' && taken.Add(c)) return letters[words] = c.ToString();
        return letters[words] = "";
    }
    /// A letter typed: the button in `root` that has it.
    internal static bool Type(DependencyObject root, string letter)
    {
        var b = Ui.Find<Bracket>(root, x => x.Key == letter && x.IsVisible && x.IsEnabled); if (b == null) return false;
        b.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent, b)); return true;
    }
    /// The letter a key press types, or null when it isn't a plain letter or somebody is writing.
    internal static string? LetterOf(KeyEventArgs e) => (Keyboard.Modifiers & (ModifierKeys.Control | ModifierKeys.Alt)) == 0 && e.Key is >= Key.A and <= Key.Z && Keyboard.FocusedElement is not (TextBoxBase or PasswordBox or ComboBox or MenuItem) ? e.Key.ToString() : null;

    // MARK: Pressed things

    public override FrameworkElement Button(string text, Action act, bool main, string? icon, bool small) { text = text.TrimEnd('…'); return new Bracket(KeyFor(text), text, act, text) { Tag = text }; }
    public override FrameworkElement Link(string text, Action act) => new Press(Part.Link, Ui.Lbl(text), act, text) { Height = CH, Padding = new Thickness(4, 0, 4, 0) }.Also(p => p.Changed += s => ((TextBlock)p.Content).TextDecorations = s.Hover ? null : TextDecorations.Underline).Also(p => ((TextBlock)p.Content).TextDecorations = TextDecorations.Underline);
    public override FrameworkElement IconButton(string icon, Action act, string? tip, double size, bool on)
    {
        var words = icon switch
        {
            "close" => "X", "more" => "More", "add" => "New Folder", "panes" => on ? "Panes: two" : "Panes: one", "preview" => on ? "Preview: on" : "Preview: off", "back" or "arrowleft" => "Back", "forward" => "Forward", "up" => tip?.StartsWith("Up") == true ? "Up" : "Less", "down" => "More",
            "trash" => "Remove", "folder" => "Choose", "send" => "Show", "dupes" => "Copy", "alerts" => "Alerts", "help" => "Help", _ => Short(tip ?? icon),
        };
        if (icon == "add" && tip?.StartsWith("New folder") != true) words = Short(tip ?? "Add");
        var key = icon == "close" ? "" : KeyFor(words); var b = new Bracket(key, words, act, tip ?? words) { ToolTip = tip }; return b;
    }
    static string Short(string tip) { var i = tip.IndexOf(" ("); return i > 0 ? tip[..i] : tip; }

    public override FrameworkElement Choice<V>(IList<(V value, string label)> items, V current, Action<V> pick, bool wide = false)
    {
        Panel p = wide ? new UniformGrid { Rows = 1, Height = 2 * CH } : new StackPanel { Orientation = Orientation.Horizontal, Height = CH };
        foreach (var (v, label) in items)
        {
            var on = Equals(v, current); var val = v;
            if (wide)
            {
                var words = Glass.Line(1, Plain(label)); words.HorizontalAlignment = HorizontalAlignment.Center; words.VerticalAlignment = VerticalAlignment.Center;
                var k = new Press(Part.Tile, null, () => pick(val), label) { On = on, HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch, Margin = new Thickness(p.Children.Count == 0 ? 0 : 1, 0, 1, 0) }; var frame = new Border { BorderThickness = new Thickness(2), Child = words };
                void Show(State s) { var l = s.On || s.Hover || s.Down || s.Focus; frame.BorderBrush = Ink(Lit.Normal); frame.Background = l ? Ink(s.Down ? Lit.Bold : Lit.Normal) : null; Light(words, l); }
                k.Content = frame; k.Changed += Show; Show(k.State); p.Children.Add(k); continue;
            }
            var c = new Press(Part.Choice, Glass.Line(1, Half("("), Bold(on ? "X" : " "), Half(") "), Plain(label)), () => pick(val), label) { On = on, Height = CH, Padding = new Thickness(0), Margin = new Thickness(p.Children.Count == 0 ? 0 : 3 * CW, 0, 0, 0) };
            p.Children.Add(c.Lamp());
        }
        KeyboardNavigation.SetDirectionalNavigation(p, KeyboardNavigationMode.Cycle);
        p.VerticalAlignment = VerticalAlignment.Center; if (!wide) p.HorizontalAlignment = HorizontalAlignment.Left;
        return p;
    }
    public override FrameworkElement Tick(bool on, bool partial, double size, Action? act, string? name) => act == null ? new Box { Part = Part.Tick, On = on, Partial = partial, Width = 3 * CW, Height = CH, VerticalAlignment = VerticalAlignment.Center }
        : new Press(Part.Tick, null, act, name) { On = on, Partial = partial, Width = 3 * CW, Height = CH, VerticalAlignment = VerticalAlignment.Center };
    public override FrameworkElement Radio(bool on, Action act, string name) => new Press(Part.Radio, null, act, name) { On = on, Width = 3 * CW, Height = CH, VerticalAlignment = VerticalAlignment.Center };
    public override FrameworkElement Switch(bool on, Action<bool> changed, string name)
    {
        Press p = null!; p = new Press(Part.Switch, null, () => { p.On = !p.On; changed(p.On); }, name) { On = on, Width = 9 * CW, Height = CH, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
        return new Border { Child = p, Padding = new Thickness(CW, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };      // a blank column between it and the words before it
    }

    // MARK: Words with a job

    public override FrameworkElement Heading(string text) => Text(text, 13, FontWeights.SemiBold, null, false, false);
    public override FrameworkElement Label(string text) => Text(text, 11, FontWeights.Normal, B(half), false, false);
    public override FrameworkElement Tag(string text, string tone) => Text(tone is "warn" or "warm" ? "! " + text : text, 13, FontWeights.SemiBold, null, false, false).Also(t => t.VerticalAlignment = VerticalAlignment.Center);
    public override FrameworkElement Badge(int n) => Glass.Line(1, Bold($"! {n}"));
    public override FrameworkElement Number(string value, string unit, string word, bool small = false) => Ui.H(CW, Glass.Line(2, Bold(value)), Ui.V(0, Glass.Line(1, Bold(word)), Glass.Line(1, Half(unit))));

    // MARK: A page: its headline across the top, and one box

    public override double PageWidth => double.PositiveInfinity;
    public override FrameworkElement PageHead(PageSpec p) => new Headline(p.Sentence ?? p.Name, p.Note ?? (p.Name == "Settings" ? "Changes happen right away. There is nothing to save." : null), p.Actions as FrameworkElement).Also(h => AutomationProperties.SetHeadingLevel(h, AutomationHeadingLevel.Level1));
    /// Marks contents that bring their own boxes.
    internal const string Boxed = "boxed";
    public override UIElement Page(PageSpec p)
    {
        var d = new DockPanel(); var head = PageHead(p); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head);
        if (p.Body.Count == 1 && p.Body[0].Uid == Boxed) { d.Children.Add(p.Body[0]); return d; }
        var inside = new DockPanel();
        if (p.Foot is FrameworkElement f) { DockPanel.SetDock(f, Dock.Bottom); inside.Children.Add(f); }
        if (p.Fill) foreach (var (b, i) in p.Body.Select((b, i) => (b, i))) { if (i < p.Body.Count - 1) DockPanel.SetDock(b, Dock.Top); inside.Children.Add(b); }
        else { var col = new StackPanel { Margin = new Thickness(0, 0, CW, 0) }; foreach (var b in p.Body) col.Children.Add(b); inside.Children.Add(Scrolls(col)); }
        d.Children.Add(new BoxPanel(inside, p.Sentence != null ? new[] { Half(p.Name.ToUpperInvariant()) } : null, pad: new Thickness(2 * CW, CH, 0, CH)) { VerticalAlignment = VerticalAlignment.Stretch });
        return d;
    }
    /// Its bar rides on the box's own line: the bright part of the line is where you are.
    internal static ScrollViewer Scrolls(UIElement e) => Ui.Scroller(e).Also(s => s.Margin = new Thickness(0, 0, -4, 0));

    public override FrameworkElement Foot(string title, string note, UIElement? button)
    {
        var words = Text("", 13, FontWeights.Normal, null, false, false); words.Inlines.Clear(); words.Inlines.Add(new Run(title) { Foreground = B(bold) }); words.Inlines.Add(new Run("   " + note) { Foreground = B(half) }); words.VerticalAlignment = VerticalAlignment.Center;
        return Ui.V(0, Rule(), Ui.Row(words, button).Also(r => r.Margin = new Thickness(0, 0, 2 * CW, 0)));
    }
    internal static FrameworkElement Rule(Lit l = Lit.Quarter) => new Border { Height = CH, Child = new Border { Height = 2, Background = Ink(l), VerticalAlignment = VerticalAlignment.Center }, IsHitTestVisible = false };

    public override FrameworkElement Section(string title, string? note, params UIElement?[] kids)
    {
        var v = new StackPanel { Margin = new Thickness(0, CH, 0, 0) };
        if (title.Length > 0) { var d = new DockPanel(); var t = Glass.Line(1, Half(title.ToUpperInvariant() + " ")); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t); d.Children.Add(Rule()); v.Children.Add(d); }
        if (note != null) v.Children.Add(Text(note, 11, FontWeights.Normal, B(half), false, true).Also(t => t.MaxWidth = 90 * CW));
        if ((note != null || kids.Any(k => k?.Uid == "setting")) && kids.FirstOrDefault(k => k != null) is not StackPanel { Margin.Top: > 0 }) v.Children.Add(new Border { Height = CH });
        foreach (var k in kids) if (k != null) v.Children.Add(k);
        return v;
    }
    public override FrameworkElement Rows(IEnumerable<UIElement?> rows)
    {
        var v = new StackPanel(); var l = rows.Where(r => r != null).ToList(); if (l.Any(r => r!.Uid == "setting")) v.Margin = new Thickness(0, CH, 0, 0);
        foreach (var r in l) { if (r is Border { Child: null } b) b.Height = 0; v.Children.Add(r); }
        return v;
    }
    public override FrameworkElement Setting(string title, string? hint, UIElement? control) => new FormRow(title, hint, control as FrameworkElement) { Uid = "setting", Margin = new Thickness(0, 0, 0, Look.Density < 1 ? 0 : CH) };
    public override FrameworkElement Item(UIElement? icon, string title, string? sub, UIElement? right, Action? click, string tone)
    {
        foreach (var b in Brackets(right)) b.NoKey();
        var words = Ui.V(0, Text(tone == "warn" ? "! " + title : title, 13, FontWeights.Normal, tone is "warn" or "warm" ? B(bold) : null, false, false)); if (!string.IsNullOrEmpty(sub)) words.Children.Add(Text(sub, 11, FontWeights.Normal, B(half), false, true));
        var d = new DockPanel(); if (right is FrameworkElement r) { r.Margin = new Thickness(2 * CW, 0, CW, 0); r.VerticalAlignment = VerticalAlignment.Top; DockPanel.SetDock(r, Dock.Right); d.Children.Add(r); }
        d.Children.Add(words);
        return click == null ? d : new Press(Part.Line, d, click, title).Lamp();
    }
    internal static IEnumerable<Bracket> Brackets(object? o) => o switch { Bracket b => new[] { b }, Panel p => p.Children.Cast<object>().SelectMany(Brackets), Decorator d => Brackets(d.Child), _ => Enumerable.Empty<Bracket>() };

    public override FrameworkElement Fact(string name, string value)
    {
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MaxWidth = 24 * CW }); g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1.6, GridUnitType.Star) });
        g.Children.Add(Text(name, 11, FontWeights.Normal, B(half), false, false)); var v = Text(value, 11, FontWeights.Normal, null, false, true); v.ToolTip = value; Grid.SetColumn(v, 1); g.Children.Add(v); return g;
    }
    public override FrameworkElement Line(Reading r)
    {
        var g = new Grid { Height = CH };
        foreach (var w in new[] { new GridLength(12 * CW), new GridLength(1, GridUnitType.Star), new GridLength(25 * CW), new GridLength(38 * CW) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Glass.Line(1, r.Past ? Bold("! " + r.Name) : Plain(r.Name)), 0); Put(new Meter { Fraction = r.Fraction, MarkAt = r.Mark, Past = r.Past, VerticalAlignment = VerticalAlignment.Center }, 1);
        Put(Glass.Line(1, Bold(r.Value), Plain(r.Of.Length > 0 ? " " + r.Of : "")).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2); var who = Glass.Line(1, Half(r.Who)).Also(t => { t.Margin = new Thickness(3 * CW, 0, 0, 0); t.TextTrimming = TextTrimming.CharacterEllipsis; }); Put(who, 3);
        g.SizeChanged += (_, e) => { var narrow = e.NewSize.Width < 92 * CW; g.ColumnDefinitions[3].Width = new GridLength(narrow ? 0 : 38 * CW); who.Visibility = narrow ? Visibility.Collapsed : Visibility.Visible; };
        g.ToolTip = r.Tip.Length > 0 ? r.Tip : null; var say = $"{r.Name}, {r.Value} {r.Of}. {r.Who}. {r.Tip}";
        return r.Open == null ? g.Also(x => AutomationProperties.SetName(x, say)) : new Press(Part.Line, g, r.Open, say).Lamp();
    }
    public override FrameworkElement SmallLine(Reading r, string value)
    {
        var g = new Grid { Height = CH }; foreach (var w in new[] { new GridLength(11 * CW), new GridLength(1, GridUnitType.Star), new GridLength(12 * CW) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Glass.Line(1, Plain(r.Name)), 0); Put(new Meter { Fraction = r.Fraction, Past = r.Past, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, CW, 0) }, 1); Put(Glass.Line(1, Bold(value)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Right), 2);
        AutomationProperties.SetName(g, $"{r.Name}, {value}"); return g;
    }
    public override FrameworkElement Tile(string icon, string title, string note, Action open) => new Press(Part.Line, Ui.V(0, Glass.Line(1, Plain(title)), Glass.Line(1, Half(note))), open, $"{title}. {note}").Lamp();
    public override FrameworkElement Act(HomeAction a, bool narrow) { Bracket b = null!; return b = new Bracket(KeyFor(a.Title), a.Title, () => a.Act(b), $"{a.Title}. {a.Caption}"); }
    public override FrameworkElement Empty(string icon, string title, string text, UIElement? button)
    {
        var v = Ui.V(0, Text(title, 13, FontWeights.SemiBold, null, false, true)); if (text.Length > 0) v.Children.Add(Text(text, 13, FontWeights.Normal, B(half), false, true).Also(t => t.MaxWidth = 80 * CW));
        if (button is FrameworkElement b) { b.Margin = new Thickness(0, CH, 0, 0); b.HorizontalAlignment = HorizontalAlignment.Left; v.Children.Add(b); }
        return v.Also(x => x.Margin = new Thickness(0, CH, 0, CH));
    }
    public override FrameworkElement Trouble(string what, string then, UIElement? button)
    {
        var v = Ui.V(0, Text("! " + what, 13, FontWeights.SemiBold, null, false, true)); if (then.Length > 0) v.Children.Add(Text(then, 13, FontWeights.Normal, null, false, true).Also(t => t.Margin = new Thickness(2 * CW, 0, 0, 0)));
        var d = new DockPanel(); if (button is FrameworkElement b) { b.VerticalAlignment = VerticalAlignment.Top; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); } d.Children.Add(v); return d;
    }
    public override FrameworkElement Waiting(string text) => Text(text, 13, FontWeights.Normal, B(half), false, true);
    public override FrameworkElement Card(UIElement child, double pad) => new Border { Child = child, Margin = new Thickness(0, 0, 0, CH) };
    public override FrameworkElement NeedRow(Need n) => Item(null, n.Title, n.Detail, Ui.H(2 * CW, n.Later != null ? Link("Not Now", n.Later) : null!, Button(n.Button, n.Act, true, null, false)), null, "warm");

    /// Settings: the sections in their own box, by number, and the one that's open.
    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        var list = new StackPanel(); list.Children.Add(new Border { Height = CH }); var n = 0;
        foreach (var i in items)
        {
            var on = i.Id == now; var id = i.Id; n++; deck.Digits[n] = () => pick(id);
            list.Children.Add(new Press(Part.Nav, Glass.Line(1, Bold($" {n}  "), on ? Bold(i.Title) : Plain(i.Title)), () => pick(id), i.Title) { On = on, Height = CH, HorizontalContentAlignment = HorizontalAlignment.Stretch }.Lamp());
        }
        deck.Help.Clear(); deck.Help.Add(($"1-{n}", "Go to that section", null)); deck.Help.Add(("TAB", "Next line", null)); deck.Help.Add(("SPACE", "Change", null)); deck.Help.Add(("PgDn", "More", null));
        var g = new Grid { Uid = Boxed }; g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.ColumnDefinitions.Add(new ColumnDefinition());
        var wide = CW * 24; var left = new BoxPanel(Ui.Scroller(list), new[] { Half("SECTIONS") }, pad: new Thickness(CW, CH, CW, CH)) { Width = wide, VerticalAlignment = VerticalAlignment.Stretch }; g.Children.Add(left);
        var right = new BoxPanel(Scrolls(new Border { Child = body, Padding = new Thickness(0, 0, 2 * CW, CH) }), new[] { Bold((items.FirstOrDefault(i => i.Id == now)?.Title ?? "").ToUpperInvariant()) }, at: Lit.Normal, pad: new Thickness(4 * CW, CH, 0, CH)) { Margin = new Thickness(8, 0, 0, 0) }; Grid.SetColumn(right, 1); g.Children.Add(right);
        g.SizeChanged += (_, e) => left.Width = e.NewSize.Width < 100 * CW ? 18 * CW : e.NewSize.Width >= 110 * CW ? 28 * CW : 24 * CW;
        return g;
    }

    // MARK: Files

    public override bool OwnsFiles => true; public override bool FilesSays => false; public override bool FolderNav => false;
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        if (tools is Panel t) { foreach (FrameworkElement k in t.Children) k.Margin = new Thickness(t.Children.IndexOf(k) == 0 ? 0 : 2 * CW, 0, 0, 0); if (t.Children.Count > 1 && t.Children[0] is TextBox f) { Aid.SetSign(f, ""); f.Width = 14 * CW; } }
        return new PaneTop(title, path, nav, tools, two, active);
    }
    public override FrameworkElement Views(string now, Action<string> pick) => new Bracket(KeyFor("View"), now == "icons" ? "View: icons" : now == "columns" ? "View: columns" : "View: list", () => pick(now == "list" ? "icons" : "list"), "List or icons");
    public override FrameworkElement? FilesLayout(FilesSpec f) => PhosphorPages.Files(f, deck);

    public override FrameworkElement TableHead(Col[] cols, string sortKey, bool ascending, Action<string> sort)
    {
        var g = Table.NamesFirst(Table.Frame(cols), cols, Cells(20)); g.Height = CH;
        for (var i = 0; i < cols.Length; i++)
        {
            var c = cols[i]; if (c.Title.Length == 0) continue; var on = c.SortKey != null && c.SortKey == sortKey;
            var words = Ui.H(CW, Ui.Lbl(c.Title)); if (on) words.Children.Add(Glass.Sign(ascending ? "up" : "down", Lit.Bold));
            FrameworkElement e = c.SortKey is { } k ? new Press(Part.Head, words, () => sort(k), $"Sort by {c.Title}") { On = on, Padding = new Thickness(0) } : words; if (c.SortKey == null) ((TextBlock)words.Children[0]).Foreground = B(half);
            e.HorizontalAlignment = c.Right ? HorizontalAlignment.Right : HorizontalAlignment.Left; e.Margin = c.Right ? new Thickness(0, 0, CW, 0) : new Thickness(0); Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new StackPanel { Children = { new Border { Child = g, Padding = new Thickness(Inset, 0, CW, 0) }, Rule() } };
    }
    public override RowBox TableRow(Col[] cols, IList<UIElement?> cells, bool on, bool alt)
    {
        var g = Table.NamesFirst(Table.Frame(cols), cols, Cells(20));
        for (var i = 0; i < cols.Length && i < cells.Count; i++)
        {
            if (cells[i] is not FrameworkElement e) continue;
            foreach (var b in Brackets(e)) b.NoKey(true);
            e.Margin = cols[i].Right ? new Thickness(0, 0, CW, 0) : new Thickness(0); e.VerticalAlignment = VerticalAlignment.Top; if (cols[i].Right) e.HorizontalAlignment = HorizontalAlignment.Right; Grid.SetColumn(e, i); g.Children.Add(e);
        }
        return new RowBox { Child = g, On = on, MinHeight = CH, Padding = new Thickness(Inset, 0, CW, 0), Cursor = Cursors.Arrow };
    }
    /// In Files the lit row runs from line to line of its box.
    double Inset => deck.Wide ? 2 * CW - 4 : CW;

    // MARK: Floating things

    public override Brush Shade => Brushes.Transparent;
    protected override void Float(FrameworkElement e) { }
    public override FrameworkElement Dialog(Question q, Action<string?> done) => PhosphorPages.Dialog(q, done);
    public override FrameworkElement Toast(string text, string? action, Action act, Action close) => new Box(Part.Toast, Ui.H(2 * CW, Glass.Line(1, Bold(text)), action != null ? Button(action, act, false, null, false) : null!)) { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16), Height = 2 * CH };
    public override UIElement WindowFrame(Window w, string title, UIElement body)
    {
        var bar = new Grid { Height = CH, Background = Ink(Lit.Normal), Margin = new Thickness(CW, CH / 2, CW, CH / 2) }; Caption.Drag(bar, w);
        bar.Children.Add(Glass.Line(1, new Word(" TRIAGE  " + title, Lit.Glass)));
        var x = new Press(Part.CaptionClose, Glass.Line(1, new Word("[X]", Lit.Glass))) { Width = 3 * CW, Height = CH, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 0, CW, 0), Focusable = false }; Caption.Wire(x, w, Caption.Do.Close); bar.Children.Add(x);
        var d = new DockPanel(); d.SetValue(TextBlock.LineHeightProperty, CH); d.SetValue(TextBlock.LineStackingStrategyProperty, LineStackingStrategy.BlockLineHeight); DockPanel.SetDock(bar, Dock.Top); d.Children.Add(bar); d.Children.Add(body);
        w.PreviewKeyDown -= WindowKeys; w.PreviewKeyDown += WindowKeys;
        return new Grid { Children = { new Border { Background = B(T.Bg), BorderBrush = B(quarter), BorderThickness = new Thickness(2), Child = d }, Scanner() } };
    }
    static void WindowKeys(object s, KeyEventArgs e) { if (LetterOf(e) is { } l && Type((Window)s, l)) e.Handled = true; }
    public override FrameworkElement PanelFrame(UIElement body)
    {
        if (body is StackPanel { Width: >= 300 and < 430 } p) { p.Width = 40 * CW; p.Margin = new Thickness(0, CH / 2, 0, 0); }
        var g = new Grid { Margin = new Thickness(14), Children = { new Border { Background = Ink(Lit.Glass) }, new BoxPanel(body, new[] { Bold("TRIAGE") }, at: Lit.Normal, pad: new Thickness(4, CH, 4, CH)) { Hug = true }, Scanner() } }; g.SetValue(TextBlock.LineHeightProperty, CH); g.SetValue(TextBlock.LineStackingStrategyProperty, LineStackingStrategy.BlockLineHeight);
        g.PreviewKeyDown += (_, e) => { if (LetterOf(e) is { } l && Type(g, l)) e.Handled = true; };
        return new Border { Child = g };
    }

    /// The tray's panel: the heart line with its number beside it, then the one of three that's open.
    public override FrameworkElement? Tray(TrayParts p)
    {
        p.Free(); if (p.Buttons.Parent is Panel old) old.Children.Remove(p.Buttons); FreshKeys(); var v = new StackPanel { Width = 40 * CW, Margin = new Thickness(2 * CW - 4, 0, 2 * CW - 4, 0) }; p.Head.Margin = p.Pulse.Margin = p.Body.Margin = default; p.Pulse.Height = 3 * CH;
        var top = new Grid(); top.ColumnDefinitions.Add(new ColumnDefinition()); top.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(10 * CW) }); top.Children.Add(p.Pulse);
        var beat = new Live(() => Ui.V(0, Glass.Line(1, Bold($"{Vitals.Bpm:0}"), Plain(" bpm")), Glass.Line(1, Half(Vitals.Word)))) { Margin = new Thickness(CW, CH, 0, 0) }; Grid.SetColumn(beat, 1); top.Children.Add(beat); v.Children.Add(top);
        v.Children.Add(new Live(() => Glass.Line(1, Needs.Count > 0 && !Demo.On ? Bold(Needs.Sentence) : Plain($"{Vitals.Computer} is on and doing well.")))); v.Children.Add(Rule(Lit.Half)); v.Children.Add(p.Tabs()); v.Children.Add(new Border { Height = CH / 2 }); v.Children.Add(p.Body); v.Children.Add(Rule(Lit.Half)); p.Buttons.Margin = default; v.Children.Add(p.Buttons);
        return PanelFrame(new Border { Child = v });      // in a box of its own, so it keeps the blank columns at its sides
    }

    // MARK: Files' columns, in cells

    static double Cells(double n) => n * CW / Math.Max(1, Look.TextScale);
    public override Col[] FileColumns => new Col[] { new("", Cells(2)), new("Name", 0, "name"), new("Changed", Cells(12), "date"), new("Size", Cells(9), "size", true), new("Kind", Cells(12), "kind") };
    public override bool WholeRows => true;

    static ImageBrush? rows; static double rowsAt;
    /// The dark gap between a glass screen's rows, over everything: one unit clear, one unit shaded.
    internal FrameworkElement Scanner(double dpi = 1)
    {
        if (!Scan) return new Border { IsHitTestVisible = false, Visibility = Visibility.Collapsed };
        if (rows == null || rowsAt != dpi)
        {
            var px = new byte[8]; var c = More("scanLine", Color.FromArgb(0x33, 3, 10, 6)); px[4] = c.B; px[5] = c.G; px[6] = c.R; px[7] = c.A;
            var b = BitmapSource.Create(1, 2, 96, 96, PixelFormats.Bgra32, null, px, 4); b.Freeze(); var step = Math.Max(1, Math.Round(dpi)) / dpi;
            rows = new ImageBrush(b) { TileMode = TileMode.Tile, Viewport = new Rect(0, 0, 8, step * 2), ViewportUnits = BrushMappingMode.Absolute, Stretch = Stretch.Fill }; RenderOptions.SetBitmapScalingMode(rows, BitmapScalingMode.NearestNeighbor); rows.Freeze(); rowsAt = dpi;
        }
        return new Border { Background = rows, IsHitTestVisible = false, SnapsToDevicePixels = true };
    }

    // MARK: Charts are columns

    public override FrameworkElement Spark(IReadOnlyList<double> values, double max, string key, double height) => new Columns(values, 0, max > 0 ? max : Math.Max(1, values.DefaultIfEmpty(0).Max() * 1.1), null) { Height = Math.Max(CH, Math.Round(height / CH) * CH) };
    public override FrameworkElement AreaChart(IReadOnlyList<(double t, double v)> pts, string key, double? min, double? max, double height, string[]? labels) => new Columns(pts.Select(p => p.v).ToList(), min ?? Math.Max(0, pts.Select(p => p.v).DefaultIfEmpty(0).Min() * 0.8), max ?? pts.Select(p => p.v).DefaultIfEmpty(1).Max() * 1.05, labels) { Height = Math.Max(3, Math.Round(height / CH)) * CH };
    public override FrameworkElement BarChart(IReadOnlyList<(string label, double value)> data, string key, double height)
    {
        var g = new Grid { Height = Math.Max(3, Math.Round(height / CH)) * CH }; var top = Math.Max(1e-9, data.Select(d => d.value).DefaultIfEmpty(1).Max());
        foreach (var (d, i) in data.Select((d, i) => (d, i)))
        {
            g.ColumnDefinitions.Add(new ColumnDefinition()); var bar = new Etch((dc, m) => { var h = Math.Round((m.ActualHeight - CH) * d.value / top / 2) * 2; dc.DrawRectangle(Ink(d.value >= top ? Lit.Bold : Lit.Normal), null, new Rect(1, m.ActualHeight - CH - h, Math.Max(2, Math.Min(m.ActualWidth - 2, 6 * CW)), h)); });
            var t = Glass.Line(1, Half(d.label)); t.VerticalAlignment = VerticalAlignment.Bottom; Grid.SetColumn(bar, i); Grid.SetColumn(t, i); g.Children.Add(bar); g.Children.Add(t);
        }
        return g;
    }
    public override Color MapColor(int i, bool folder) => folder ? Tokens.Blend(T.Bg, quarter, i % 2 == 0 ? 0.55 : 0.3) : T.Bg;
    public override Color MapInk(int i, bool folder) => T.Ink;

    // MARK: Pages of its own

    internal Deck deck = new(); readonly System.Runtime.CompilerServices.ConditionalWeakTable<PageBase, Deck> decks = new();
    public override ShellView MakeShell(Shell shell) => new Terminal(shell);
    public override UIElement Home(HomePage h) => PhosphorPages.Home(h, deck);
    /// Each page keeps the row it was on; its keys are set again as it's drawn.
    internal Deck Shown(PageBase page) { if (!decks.TryGetValue(page, out var d)) decks.Add(page, d = new Deck()); return deck = d; }
    public override UIElement? Takeover(PageBase page)
    {
        var d = Shown(page); d.Clear(); FreshKeys(page is FilesPage ? "DRC" : "");
        return page switch { CleanPage c => PhosphorPages.Space(c, d), HeartPage h => PhosphorPages.Heart(h, d), ToolsHub t => PhosphorPages.Tools(t, d), AppsPage a => PhosphorPages.Apps(a, d), HardwarePage w => PhosphorPages.Hardware(w, d), _ => base.Takeover(page) };
    }
}
