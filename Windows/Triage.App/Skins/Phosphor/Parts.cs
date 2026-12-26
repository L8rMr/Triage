using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using static Triage.App.Glass;

namespace Triage.App;

/// The top of a page: its sentence at double size with the note beside it, or one row under the other when there isn't the room.
public sealed class Headline : Panel
{
    readonly TextBlock big, one; readonly TextBlock? note; readonly FrameworkElement? acts; readonly int len; int mode; double noteWide;
    public Headline(string words, string? about, FrameworkElement? actions)
    {
        len = words.Length; big = Line(2, Bold(words)); one = Me.Text(words, 13, FontWeights.SemiBold, null, false, false); acts = actions;
        note = string.IsNullOrEmpty(about) ? null : Me.Text(about, 13, FontWeights.Normal, null, false, true); if (acts != null) { acts.Margin = default; acts.VerticalAlignment = VerticalAlignment.Top; }
        Children.Add(big); Children.Add(one); if (note != null) Children.Add(note); if (acts != null) Children.Add(acts);
    }
    static bool Small => TriageApplication.Current?.Main?.View is Terminal { Small: true };
    protected override Size MeasureOverride(Size a)
    {
        var w = double.IsInfinity(a.Width) ? 116 * CW : a.Width; var all = new Size(w, 1e5); acts?.Measure(all); var aw = acts?.DesiredSize.Width ?? 0; double bw = len * 2 * CW, left = bw + 4 * CW, room = w - left - (aw > 0 ? aw + 2 * CW : 0);
        big.Measure(all); one.Measure(new Size(Math.Max(0, w - (aw > 0 ? aw + 2 * CW : 0)), CH)); mode = 0;
        if (!Small && room >= (note == null ? -4 * CW : 24 * CW)) { note?.Measure(new Size(room, 1e5)); if (note == null || note.DesiredSize.Height <= 2.5 * CH) mode = 1; noteWide = room; if (mode == 1) return new Size(w, 2 * CH); }
        if (!Small && note != null && bw + (aw > 0 ? aw + 2 * CW : 0) <= w) { note.Measure(all); noteWide = w; mode = 2; return new Size(w, (2 + Math.Ceiling(note.DesiredSize.Height / CH)) * CH); }
        noteWide = w; note?.Measure(all); return new Size(w, Math.Max(Small ? 1 : 2, 1 + Math.Ceiling((note?.DesiredSize.Height ?? 0) / CH)) * CH);
    }
    protected override Size ArrangeOverride(Size f)
    {
        big.Visibility = mode > 0 ? Visibility.Visible : Visibility.Hidden; one.Visibility = mode > 0 ? Visibility.Hidden : Visibility.Visible; var h = note?.DesiredSize.Height ?? 0; var aw = acts?.DesiredSize.Width ?? 0;
        big.Arrange(new Rect(0, 0, big.DesiredSize.Width, 2 * CH)); one.Arrange(new Rect(0, 0, Math.Max(0, f.Width - (aw > 0 ? aw + 2 * CW : 0)), CH));
        note?.Arrange(mode == 1 ? new Rect((len * 2 + 4) * CW, 0, noteWide, h) : new Rect(0, (mode == 2 ? 2 : 1) * CH, noteWide, h));
        acts?.Arrange(new Rect(Math.Max(0, f.Width - aw), 0, aw, Math.Max(CH, acts.DesiredSize.Height)));
        return f;
    }
}

/// A line of a form: its name, the control 27 cells in, and what it does in half-bright, beside it when it's short and under it when it isn't.
public sealed class FormRow : Panel
{
    readonly TextBlock name; readonly TextBlock? hint; readonly FrameworkElement? control; readonly int hintLen; double at; bool beside;
    public FormRow(string title, string? about, FrameworkElement? control)
    {
        name = Me.Text(title, 13, FontWeights.Normal, null, false, true); this.control = control; Children.Add(name); if (control != null) { control.Margin = default; Children.Add(control); }
        if (!string.IsNullOrEmpty(about)) { hint = Me.Text(about, 11, FontWeights.Normal, Ink(Lit.Half), false, true); hintLen = about.Length; Children.Add(hint); }
    }
    protected override Size MeasureOverride(Size a)
    {
        var w = double.IsInfinity(a.Width) ? 80 * CW : a.Width; control?.Measure(new Size(w, 1e5)); var cw = Math.Min(w, control?.DesiredSize.Width ?? 0); at = control == null ? w : Math.Max(Math.Min(27 * CW, w - cw), 0);
        name.Measure(new Size(control == null ? w : Math.Max(8 * CW, at - CW), 1e5)); var h = Math.Max(name.DesiredSize.Height, control?.DesiredSize.Height ?? 0);
        if (control != null && at < 10 * CW) { at = 0; h = name.DesiredSize.Height + control.DesiredSize.Height; }
        var free = w - Math.Max(at + cw + 3 * CW, 49 * CW); beside = hint != null && control != null && at > 0 && hintLen * CW <= free;
        hint?.Measure(new Size(beside ? free : w, 1e5));
        return new Size(w, Math.Ceiling((beside ? Math.Max(h, hint!.DesiredSize.Height) : h + (hint?.DesiredSize.Height ?? 0)) / CH - 0.05) * CH);
    }
    protected override Size ArrangeOverride(Size f)
    {
        var nw = name.DesiredSize.Height; name.Arrange(new Rect(0, 0, control == null || at == 0 ? f.Width : Math.Max(8 * CW, at - CW), nw)); var h = nw;
        if (control != null) { var y = at == 0 ? nw : 0; control.Arrange(new Rect(at, y, Math.Min(f.Width - at, control.HorizontalAlignment == HorizontalAlignment.Stretch && control is Slider or TextBox ? control.DesiredSize.Width : f.Width - at), control.DesiredSize.Height)); h = Math.Max(nw, y + control.DesiredSize.Height); }
        if (hint != null) { if (beside) { var x = Math.Max(at + control!.DesiredSize.Width + 3 * CW, 49 * CW); hint.Arrange(new Rect(x, 0, f.Width - x, hint.DesiredSize.Height)); } else hint.Arrange(new Rect(0, Math.Ceiling(h / CH - 0.05) * CH, f.Width, hint.DesiredSize.Height)); }
        return f;
    }
}

/// Over the files: where you are on the first row, what you can press on the second.
public sealed class PaneTop : DockPanel
{
    public readonly string Title; public readonly bool Active;
    public PaneTop(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        Title = title; Active = active; LastChildFill = false; Height = 2 * CH;
        var top = new DockPanel { Height = CH }; if (two) { SetDock(nav, Dock.Right); foreach (var b in PhosphorSkin.Brackets(nav)) b.Margin = new Thickness(2 * CW, 0, 0, 0); top.Children.Add(nav); }
        Say = Line(1, Half("")); SetDock(Say, Dock.Right); Say.Margin = new Thickness(2 * CW, 0, 0, 0); top.Children.Add(Say); top.Children.Add(path); SetDock(top, Dock.Top); Children.Add(top);
        // the last part of the path is where you are
        if (path is ScrollViewer { Content: Panel p } && p.Children.OfType<TextBlock>().LastOrDefault() is { } last) last.Foreground = Ink(Lit.Bold);
        SetDock(tools, Dock.Top); Children.Add(tools); ((FrameworkElement)tools).HorizontalAlignment = HorizontalAlignment.Left;
        // in a small window they stand closer, so More isn't cut off
        SizeChanged += (_, e) => { if (two || tools is not Panel t) return; var tight = e.NewSize.Width < 94 * CW; foreach (FrameworkElement k in t.Children) { if (k is TextBox f) f.Width = (tight ? 9 : 14) * CW; else k.Margin = new Thickness((tight ? 1 : 2) * CW, 0, 0, 0); } };
    }
    public readonly TextBlock Say;
}

/// Values over time, as columns a cell wide. The highest and the last are brighter.
public sealed class Columns : FrameworkElement
{
    readonly IReadOnlyList<double> v; readonly double lo, hi; readonly string[]? labels;
    public Columns(IReadOnlyList<double> values, double lo, double hi, string[]? labels) { v = values; this.lo = lo; this.hi = hi <= lo ? lo + 1 : hi; this.labels = labels; SnapsToDevicePixels = true; RenderOptions.SetEdgeMode(this, EdgeMode.Aliased); }
    protected override void OnRender(DrawingContext dc)
    {
        var tall = ActualHeight - (labels != null ? CH : 0); var n = (int)(ActualWidth / CW); if (v.Count == 0 || n < 1 || tall < 4) return; n = Math.Min(n, Math.Max(v.Count, 1)); var wide = Math.Max(1, Math.Floor(ActualWidth / CW / n)) * CW;
        var got = Enumerable.Range(0, n).Select(i => { int a = i * v.Count / n, b = Math.Max(a + 1, (i + 1) * v.Count / n); return v.Skip(a).Take(b - a).Max(); }).ToList(); var top = got.Max();
        for (var i = 0; i < n; i++) { var h = Math.Max(2, Math.Round(tall * Math.Clamp((got[i] - lo) / (hi - lo), 0, 1) / 2) * 2); dc.DrawRectangle(Ink(labels != null && (got[i] >= top || i == n - 1) ? Lit.Bold : Lit.Normal), null, new Rect(i * wide + 1, tall - h, wide - 2, h)); }
        if (labels == null) return; dc.DrawRectangle(Ink(Lit.Quarter), null, new Rect(0, tall, n * wide, 2));
        for (var i = 0; i < labels.Length; i++) { var k = labels.Length == 1 ? 0 : i / (double)(labels.Length - 1); Say(dc, labels[i], Math.Round((n * wide / CW - labels[i].Length) * k) * CW, tall, Me.Of(Lit.Half)); }
    }
}
