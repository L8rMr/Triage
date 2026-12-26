using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class UlmSkin
{
    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), HardwarePage w => Inside(w), ToolsHub t => Hub(t), _ => base.Takeover(page) };

    // MARK: The round keys at the lower right: up to three, and the yellow one is the answer

    internal sealed record Job(string Icon, string Title, Tone Tone, Action<FrameworkElement> Act, string? Short = null, bool Can = true, string? Tip = null);
    internal List<Job> JobsFor(Shell shell, PageBase? page, string route)
    {
        var o = new List<Job>(); Job To(string icon, string title, string to, string? brief = null) => new(icon, title, Tone.Black, _ => shell.Go(to), brief);
        switch (page)
        {
            case HomePage h when h.Waiting.FirstOrDefault() is { } n: if (n.Later != null || Demo.On) o.Add(new("forgotten", "Later", Tone.Black, _ => n.Later?.Invoke())); o.Add(new("forward", n.Button, Tone.Yellow, _ => n.Act())); break;
            case HeartPage: o.Add(To("sensors", "Temperatures", "tool:sensors", "Heat")); o.Add(To("history", "Health History", "tool:history", "History")); break;
            case CleanPage c: o.Add(To("diskmap", "Disk Map", "tool:diskmap")); o.Add(new("search", "Look Again", Tone.Black, _ => c.Refresh(), "Again")); if (c.CanClear) o.Add(new("check", c.ButtonText, Tone.Yellow, _ => c.ClearPicked())); break;
            case HardwarePage w: o.Add(new("clips", "Copy", Tone.Black, _ => { try { Clipboard.SetText(string.Join("\r\n", w.Parts.Concat(w.Wear).Select(p => $"{p.name}: {p.value}"))); shell.Toast("What's inside is copied."); } catch { } })); break;
            case FilesPage { OnPhone: false } f:
                var picked = f.PickedItems; var paths = picked.Select(i => i.Path).ToList(); var drives = f.Active.Dir == "::drives"; if (picked.Count > 0 && !drives) o.Add(new("trash", "Move to Recycle Bin", Tone.Brown, _ => f.Trash(paths), "Recycle")); if (!drives) o.Add(new("add", "New Folder", Tone.Brown, _ => f.NewFolder(f.Active))); if (picked.Count == 1) o.Add(new("forward", "Open", Tone.Yellow, _ => f.Open(f.Active, picked[0]))); break;
        }
        return o;
    }

    // MARK: Groups under an ink line

    FrameworkElement Module(string title, string? key, Action? act, UIElement body)
    {
        var d = new DockPanel { MinHeight = 29 }; if (key != null && act != null) { var b = new RoundKey(this, "forward", key, Tone.Black, act, after: true); ((StackPanel)b.Content).MinHeight = 29; DockPanel.SetDock(b, Dock.Right); d.Children.Add(b); } d.Children.Add(Say(title, 13, true)); return new StackPanel { Children = { Rule(), Gap(d, 0, 5, 0, 7), body } };
    }
    static (int c, int r, int n, double each) Square(double gb)
    {
        var each = gb <= 64 ? 1.0 : Math.Ceiling(gb / 64); var n = Math.Max(1, (int)Math.Round(gb / each)); for (var r = (int)Math.Sqrt(n); r >= 2; r--) if (n % r == 0 && n / r <= 10) return (n / r, r, n, each); var c = (int)Math.Ceiling(Math.Sqrt(n)); return (c, (int)Math.Ceiling(n / (double)c), n, each);
    }
    FrameworkElement Gauge(FrameworkElement holes, string value, string unit, string of, string leg) { holes.VerticalAlignment = VerticalAlignment.Top; var words = Ui.V(0, Say(value, 32, line: 32), Dim(unit).Also(t => t.Margin = new Thickness(0, 6, 0, 0)), Dim(of), Dim(leg, 12, true).Also(t => { t.Margin = new Thickness(0, 14, 0, 0); t.LineHeight = 15 * Look.TextScale; })); words.VerticalAlignment = VerticalAlignment.Bottom; words.Margin = new Thickness(18, 0, 0, 0); var g = Cols(0, -1); At(g, holes, 0); At(g, words, 1); return g; }

    // MARK: Home

    public override UIElement Home(HomePage h) => Roll(new Adapt(narrow =>
    {
        var v = new StackPanel(); var waiting = h.Waiting; var need = waiting.FirstOrDefault(); var modules = new List<FrameworkElement>(); var snap = new Func<SystemSnapshot>(() => Vitals.Snap); View?.Dispatcher.BeginInvoke(() => View?.Keys());
        if (HomePage.Shown("home.storage")) modules.Add(Module("storage", "Free Up Space", () => h.Shell.Go("clean"), new Live(() => { var s = snap(); var total = Math.Max(s.DiskTotal, 1); return Gauge(new Holes(10, 10, s.DiskUsedFraction * 100, 148, up: true), Num(Fmt.Gb(s.DiskFree)), $"{Unit(Fmt.Gb(s.DiskFree))} free", $"of {Fmt.Gb(total)}", $"one hole\nis {(total >= 1e11 ? $"{total / 1e11:0} GB" : $"{total / 1e11:0.#} GB")}"); }, 6)));
        if (HomePage.Shown("home.memory")) modules.Add(Module("memory", "Apps", () => { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); }, new Live(() => { var s = snap(); var all = Fmt.Ram(s.MemTotal); var gb = double.TryParse(Num(all), NumberStyles.Any, CultureInfo.CurrentCulture, out var x) ? x : 16; var (c, r, n, each) = Square(gb); return Gauge(new Holes(c, r, s.MemFraction * n, 148, up: true, n), Num(Fmt.Ram(s.MemUsed)), $"{Unit(Fmt.Ram(s.MemUsed))} used", $"of {all}", $"one hole\nis {each:0} GB"); })));

        // hello, what needs you, and three things to do
        var hi = new StackPanel(); var quick = Quick(h); var hello = Ui.V(0, Say(Vitals.Now.ToString("dddd, MMMM d"), 14, c: T.Dim), Say(HomePage.Greeting, 32, wrap: true).Also(t => AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1)), Say(need == null ? $"{(HeartPage.Sentence.StartsWith("Nothing") ? $"{Vitals.Computer} is on and doing well." : HeartPage.Sentence)} Nothing needs you right now." : h.Sentence, 17, wrap: true));
        if (narrow && Big < 1.2) { quick.VerticalAlignment = VerticalAlignment.Center; var top = new DockPanel(); DockPanel.SetDock(quick, Dock.Right); top.Children.Add(quick); top.Children.Add(hello); hi.Children.Add(top); } else hi.Children.Add(hello); hi.Children.Add(Gap((FrameworkElement)Rule(), 0, 10, 0, 0));
        if (need != null) { hi.Children.Add(Gap(Say(need.Title, 14, true, wrap: true), 0, 10)); hi.Children.Add(Gap(Say(need.Detail, 14, c: T.Dim, wrap: true, line: 18), 0, 2)); foreach (var n in waiting.Skip(1)) hi.Children.Add(Gap(NeedRow(n), 0, 12)); if (Needs.Count > waiting.Count) hi.Children.Add(Link("See All in Alerts", () => h.Shell.Go("tool:alerts")).Also(l => l.HorizontalAlignment = HorizontalAlignment.Left)); }
        hi.Children.Add(new Live(() =>
        {
            // nothing waits: the three readings that have no group of their own. Something waits: only what's past its mark
            var three = new[] { Readings.Processor(() => h.Shell.Go("apps")), Readings.Heat(() => h.Shell.Go("tool:sensors")), Readings.Battery(() => VitalDetail.Show(h.Shell, "battery")) }.OfType<Reading>().Where(r => need == null || r.Past).ToList(); if (three.Count == 0) return new Border(); var g = new Grid { Margin = new Thickness(0, 12, 0, 0) }; for (var i = 0; i < three.Count; i++) { g.ColumnDefinitions.Add(new ColumnDefinition { MaxWidth = 192 * Big }); var r = three[i]; At(g, new Press(Part.Act, Ui.V(0, Say(Low(r.Name), 13, true), Say(Said(r), 13), new Holes(10, 1, r.Fraction * 10, 150) { Margin = new Thickness(0, 8, 0, 0) }), r.Open, Told(r)) { Padding = default, ToolTip = r.Tip.Length > 0 ? r.Tip : null, Margin = new Thickness(0, 0, 16, 0) }, i); } return g;
        }));
        if (!(narrow && Big < 1.2)) hi.Children.Add(Gap(quick, 0, 14)); if (h.Notices() is { Count: > 0 } notes) hi.Children.Add(Gap(Rows(notes), 0, 12));

        var low = Lower(h); if (narrow)
        {
            v.Children.Add(hi); var all = modules.Concat(low).ToList(); var g = Cols(-1, 16, -1); for (var i = 0; i < all.Count; i++) { if (i % 2 == 0) g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); At(g, Gap(all[i], 0, 16), i % 2 * 2, i / 2); } v.Children.Add(g);
        }
        else
        {
            var g = Cols(-1, 16, -1, 16, -1, 16, -1); At(g, hi, 0); Grid.SetColumnSpan(hi, modules.Count switch { 0 => 7, 1 => 5, _ => 3 }); for (var i = 0; i < modules.Count; i++) At(g, modules[i], (modules.Count == 1 ? 6 : 4) + i * 2); v.Children.Add(g);
            if (low.Count > 0) { var b = new Grid { Margin = new Thickness(0, 22, 0, 0) }; for (var i = 0; i < low.Count; i++) { if (i > 0) b.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(16) }); b.ColumnDefinitions.Add(new ColumnDefinition()); At(b, low[i], i * 2); } v.Children.Add(b); }
        }
        if (Slot("home", h) is FrameworkElement extra) v.Children.Add(extra); return v;
    }, 1030 * Big), 22, 8);
    static string Num(string s) => s.Split(' ')[0]; static string Unit(string s) => s.Contains(' ') ? s[(s.IndexOf(' ') + 1)..] : "";
    FrameworkElement Quick(HomePage h)
    {
        var row = new WrapPanel(); foreach (var a in h.Actions.Where(a => a.Id is "speed" or "sleep")) row.Children.Add(Gap((FrameworkElement)Act(a, false), 0, 0, 22)); if (h.Actions.FirstOrDefault(a => a.Id == "volume") is { } vol) row.Children.Add(VolumeKnob(36, false, vol)); return row;
    }
    /// The volume, on a knob, with its number in words.
    FrameworkElement VolumeKnob(double size, bool marks, HomeAction more)
    {
        var m = Mixer.Shared; double Now() => Demo.On ? 0.4 : m.Muted ? 0 : m.Master; var words = Say("", 13); void Say_(double v) => words.Text = !Demo.On && m.Muted ? "Volume, off" : $"Volume {Math.Round(v * 10):0}"; Say_(Now()); Knob knob = null!; knob = new Knob(this, size, Now(), "Volume", x => { if (Demo.On) return; try { if (m.Muted && x > 0) m.SetMute(false); m.SetMaster((float)x); } catch { } Say_(x); }, marks); Press label = null!; label = new Press(Part.Link, words, () => more.Act(label), "Volume, mute, and each app's own") { Height = 32, Padding = new Thickness(11, 0, 0, 0), ToolTip = "Mute, and each app's own" };
        var row = Ui.H(0, new Border { Child = knob, Padding = new Thickness(4) }, label); row.MinWidth = 130 * Big; row.Loaded += (_, _) => { if (Demo.On) return; row.Dispatcher.BeginInvoke(() => { try { m.Refresh(); } catch { } knob.Value = Now(); Say_(Now()); }, System.Windows.Threading.DispatcherPriority.Background); }; return row;
    }
    List<FrameworkElement> Lower(HomePage h)
    {
        var o = new List<FrameworkElement>(); var day = HomePage.Day(); FrameworkElement Fact2(string a, string b, bool last, Action? open) { var r = Ui.Row(Say(a), Dim(b)); var line = new Border { Child = r, Height = 30.5 * Big, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, last ? 0 : 1) }; return open == null ? line : new Press(Part.Line, line, open, $"{a}, {b}") { Padding = default, VerticalContentAlignment = VerticalAlignment.Stretch }; }
        if (HomePage.Shown("home.screentime"))
        {
            var apps = Cols(-1, 0); foreach (var (a, i) in day.Apps.Take(4).Select((a, i) => (a, i))) { apps.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); At(apps, Say(a.Name, 12, line: 19).Also(t => { t.ToolTip = a.Name; t.Margin = new Thickness(0, 0, 6, 0); }), 0, i); At(apps, Dim(Fmt.Span(a.Secs), 12).Also(t => t.LineHeight = 19 * Look.TextScale), 1, i); }
            var g = Cols(134, 12, -1); At(g, new Dial(this, day), 0); At(g, Ui.V(6, Say(day.Screen >= 60 ? Fmt.Span(day.Screen) : "Counting", 20, line: 24), apps).Also(x => x.VerticalAlignment = VerticalAlignment.Center), 2); o.Add(Module("screen time, last 24 hours", null, null, g));
            o.Add(Module("heart, last 24 hours", "Health History", () => h.Shell.Go("tool:history"), Ui.V(8, new DayPaper(this, day, false) { Height = 124 * Math.Min(1.2, Big) }, Dim(day.Heart.Count > 2 ? $"{day.Average:0} on average. {day.High:0}{(day.HighAt is DateTime t ? $" at {t:h:mm tt}" : "")}." : "The line starts now.", wrap: true))));
        }
        if (HomePage.OldDownloads is var (n, bytes)) { var v = new StackPanel(); v.Children.Add(Fact2("not opened in 90 days", n == 0 ? "none" : ToolPages.Plural(n, "file"), false, null)); v.Children.Add(Fact2("room they take", n == 0 ? "none" : Fmt.Gb(bytes), false, null)); v.Children.Add(Fact2("see them all", "Downloads", true, () => h.Shell.Go("place:" + (Demo.On ? Demo.Downloads : Places.Downloads)))); o.Add(Module("downloads", "Tidy Downloads", () => h.Shell.Go("tool:tidy"), v)); }
        if (HomePage.Shown("home.recent"))
        {
            var v = new StackPanel(); var files = HomePage.Recent.Take(4).ToList(); foreach (var (f, i) in files.Select((f, i) => (f, i))) { var d = new DockPanel(); var pic = Ui.FileIcon(f.Path, false, 16); pic.Margin = new Thickness(0, 0, 8, 0); DockPanel.SetDock(pic, Dock.Left); d.Children.Add(pic); var w = Dim(f.When); w.Margin = new Thickness(8, 0, 0, 0); DockPanel.SetDock(w, Dock.Right); d.Children.Add(w); d.Children.Add(Say(f.Name)); v.Children.Add(new Press(Part.Line, new Border { Child = d, Height = 30.5 * Big, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, i == files.Count - 1 ? 0 : 1) }, () => h.OpenRecent(f), $"{f.Name}. Changed {f.When}.") { Padding = default, ToolTip = f.Name }); }
            if (files.Count == 0) v.Children.Add(Dim("Files you open show up here.", wrap: true)); o.Add(Module("recent files", "Files", () => h.Shell.Go("files"), v));
        }
        return o;
    }

    /// Screen time as a time switch: 96 pins, a quarter hour each, noon at the top. Long lit ones were in use; the yellow hand is now.
    sealed class Dial : FrameworkElement
    {
        readonly UlmSkin k; readonly HomePage.DayFacts d; public Dial(UlmSkin k, HomePage.DayFacts d) { this.k = k; this.d = d; Width = Height = 134; VerticalAlignment = VerticalAlignment.Top; AutomationProperties.SetName(this, $"The last 24 hours. Screen time, {Fmt.Span(d.Screen)}."); }
        protected override void OnRender(DrawingContext dc)
        {
            double c = 67, r = 66; dc.DrawEllipse(B(C(0x262421)), k.T.Dark ? P(k.T.Edge) : null, new Point(c, c), r, r); var now = Vitals.Now.TimeOfDay.TotalHours; double A(double t) => (t - 12) * Math.PI / 12; Point On(double a, double q) => new(c + q * Math.Sin(a), c - q * Math.Cos(a));
            for (var q = 0; q < 96; q++) { var t = q / 4.0; var ago = ((now - t - 0.125) % 24 + 24) % 24; var at = 1 - ago / 24; var on = d.Used.Any(u => at >= u.from && at <= u.to); var a = A(t + 0.125); dc.DrawLine(P(on ? C(0xEFEBE1) : C(0x6B6558), on ? 3.2 : 1.4), On(a, on ? r - 13 : r - 9), On(a, r - 4)); }
            foreach (var (t, n) in new[] { (12, "noon"), (18, "6 PM"), (0, "midnight"), (6, "6 AM") }) { var p = On(A(t), r - (t % 12 != 0 ? 30 : 23)); var f = new FormattedText(n, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(k.Font, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal), 11, B(C(0xB3AC9E)), 1.25); dc.DrawText(f, new Point(p.X - f.Width / 2, p.Y - f.Height / 2)); }
            var hand = A(now); dc.DrawLine(P(C(0xF2B705), 2), On(hand, -r * 0.12), On(hand, r - 15)); dc.DrawEllipse(B(C(0xF2B705)), null, new Point(c, c), 4, 4);
        }
    }

    /// The last 24 hours on paper: a smooth line through the real readings that never overshoots, so the peak is where and as high as it was.
    internal sealed class DayPaper : FrameworkElement
    {
        readonly UlmSkin k; readonly HomePage.DayFacts d; readonly bool title; public DayPaper(UlmSkin k, HomePage.DayFacts d, bool title) { this.k = k; this.d = d; this.title = title; IsHitTestVisible = false; AutomationProperties.SetName(this, $"Heart over the last 24 hours. Average {d.Average:0}, highest {d.High:0}."); }
        FormattedText F(string s, bool bold, Color c) => new(s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(k.Font, FontStyles.Normal, bold ? FontWeights.Bold : FontWeights.Normal, FontStretches.Normal), 12 * Math.Min(1.3, Big), B(c), 1.25);
        protected override void OnRender(DrawingContext dc)
        {
            double w = ActualWidth, h = ActualHeight; if (w < 60 || h < 24) return; var dim = C(0x5C574E); var words = h >= 70; var foot = words ? 19 * Math.Min(1.3, Big) : 0; var top = title ? 30 * Math.Min(1.2, Big) : words ? 12 : 6; dc.PushClip(new RectangleGeometry(new Rect(0, 0, w, h), 2, 2)); dc.DrawRectangle(B(k.Paper), null, new Rect(0, 0, w, h));
            double lo = Math.Min(52, d.Heart.Select(p => p.bpm).DefaultIfEmpty(52).Min() - 4), hi = Math.Max(112, d.High); double X(double at) => at * w; double Y(double v) => h - foot - 6 - (v - lo) / (hi - lo) * (h - foot - 6 - top); var now = Vitals.Now; var from = now.AddHours(-24);
            var hour = from.Date.AddHours(Math.Floor(from.Hour / 3.0) * 3 + 3); var said = new List<(double x, string s)>(); for (; hour < now; hour = hour.AddHours(3)) { var x = X((hour - from).TotalHours / 24); var six = hour.Hour % 6 == 0; dc.DrawRectangle(B(k.Grid5), null, new Rect(x, 0, six ? 1 : 0.6, h - foot)); if (six) said.Add((x, hour.Hour switch { 0 => "midnight", 12 => "noon", _ => hour.ToString("h tt") })); } for (var v = 60; v <= hi; v += 20) dc.DrawRectangle(B(k.Grid5), null, new Rect(0, Y(v), w, 0.75));
            if (d.Heart.Count > 2)
            {
                // a point every half hour, and the peak itself
                const int n = 46; var pts = new List<(double x, double y)>(); for (var i = 0; i <= n; i++) { var near = d.Heart.Where(p => Math.Abs(p.at - (double)i / n) <= 0.5 / n + 0.002).ToList(); if (near.Count > 0) pts.Add(((double)i / n, near.Average(p => p.bpm))); } var m = d.Heart.MaxBy(p => p.bpm); pts.RemoveAll(p => Math.Abs(p.x - m.at) < 0.9 / n); pts.Add((m.at, m.bpm)); pts = pts.OrderBy(p => p.x).ToList();
                if (pts.Count > 2) { var q = pts.Count; var s = new double[q - 1]; for (var i = 0; i < q - 1; i++) s[i] = (pts[i + 1].y - pts[i].y) / Math.Max(1e-6, pts[i + 1].x - pts[i].x); var t = new double[q]; t[0] = s[0]; t[q - 1] = s[q - 2]; for (var i = 1; i < q - 1; i++) t[i] = s[i - 1] * s[i] <= 0 ? 0 : 2 * s[i - 1] * s[i] / (s[i - 1] + s[i]); var g = new StreamGeometry(); using (var c = g.Open()) { c.BeginFigure(new Point(X(pts[0].x), Y(pts[0].y)), false, false); for (var i = 0; i < q - 1; i++) { var a = pts[i]; var b = pts[i + 1]; var z = (b.x - a.x) / 3; c.BezierTo(new Point(X(a.x + z), Y(a.y + t[i] * z)), new Point(X(b.x - z), Y(b.y - t[i + 1] * z)), new Point(X(b.x), Y(b.y)), true, true); } } g.Freeze(); var pen = new System.Windows.Media.Pen(B(k.Pen), 1.5) { LineJoin = PenLineJoin.Round }; pen.Freeze(); dc.DrawGeometry(null, pen, g); dc.DrawEllipse(B(k.Pen), null, new Point(X(m.at), Y(m.bpm)), 2.5, 2.5); }
            }
            if (words) { var last = F("now", false, dim); var edge = w - 4 - last.Width; dc.DrawText(last, new Point(edge, h - foot + 1)); var used = 0.0; foreach (var (x, s) in said) { var t = F(s, false, dim); var l = x - t.Width / 2; if (l < used + 4 || l + t.Width > edge - 6) continue; dc.DrawText(t, new Point(l, h - foot + 1)); used = l + t.Width + 6; } }
            if (title) { var a = F("last 24 hours", true, k.Pen); var b = F($"{d.Average:0} average, {d.High:0}{(d.HighAt is DateTime at ? $" at {at:h:mm tt}" : "")}", false, k.Pen); dc.DrawRectangle(B(k.Paper), null, new Rect(4, 4, a.Width + 8, a.Height + 2)); dc.DrawText(a, new Point(8, 5)); if (a.Width + b.Width + 24 < w) { dc.DrawRectangle(B(k.Paper), null, new Rect(w - b.Width - 12, 4, b.Width + 8, b.Height + 2)); dc.DrawText(b, new Point(w - 8 - b.Width, 5)); } }
            dc.Pop(); dc.DrawRoundedRectangle(null, P(Color.FromArgb(110, 0x23, 0x21, 0x1E)), new Rect(0.5, 0.5, w - 1, h - 1), 2, 2);
        }
    }

    // MARK: Heart

    UIElement Heart(HeartPage h) => Roll(new Adapt(narrow =>
    {
        var pulse = Ui.Pulse(PulseSize.Heart); AutomationProperties.SetName(pulse, "Heart"); var paper = Strip5(pulse, 8, true); paper.Height = 196;
        var left = Ui.V(0, Titled("Heart", "One heartbeat for the whole computer. When it works harder, the needle moves right and the beats come closer.", line: false), paper, new Live(() => Ui.Row(Dim("One wide square is a fifth of a second.", 12), Dim($"Health {HeartPage.Health} of 100. {HeartPage.OnFor}.", 12))).Also(x => x.Margin = new Thickness(0, 6, 0, 12)));
        left.Children.Add(new Live(() =>
        {
            var v = new StackPanel(); var apps = Vitals.RealApps.OrderByDescending(a => a.Cpu).ThenByDescending(a => a.Memory).Take(3).ToList();
            foreach (var (a, i) in apps.Select((a, i) => (a, i))) { var app = a; var g = Cols(180 * Big, -1, 100 * Big, 120 * Big, 0); g.Height = 36.5 * Big; At(g, Say(a.Name, 14, true).Also(t => t.ToolTip = a.Name), 0); var how = At(g, Dim(i == 0 && a.Cpu >= 1 ? "working the hardest" : ""), 1); At(g, Say($"{a.Cpu:0}% processor", 13), 2); At(g, Say($"{Fmt.Ram(a.Memory)} memory", 13).Also(t => t.Margin = new Thickness(12, 0, 0, 0)), 3); At(g, new RoundKey(this, "close", "Quit", Tone.Black, () => { if (Demo.On) return; Monitor.Shared.Quit(app); h.Shell.Toast($"Asked {app.Name} to quit"); }, name: $"Quit {a.Name}", after: true), 4).Margin = new Thickness(18, 0, 0, 0); g.SizeChanged += (_, e) => how.Visibility = e.NewSize.Width < 620 * Big ? Visibility.Hidden : Visibility.Visible; v.Children.Add(new Border { Child = g, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 1, 0, i == apps.Count - 1 ? 1 : 0) }); } return v;
        }, 4.5));
        left.Children.Add(new Live(() => { var s = new StackPanel(); if (h.Tips is { Count: > 0 } tips) s.Children.Add(Section("Try this", null, Rows(tips.Select(t => (UIElement?)Item(Icon(t.Symbol, 16, null), t.Title, t.Detail, t.ActionLabel != null ? Button(t.ActionLabel, () => t.Action?.Invoke(), false, null, true) : null, null, "plain"))))); return s; }, 6)); if (Slot("heart.foot", h) is FrameworkElement x) left.Children.Add(x);
        var right = Ui.V(0, Say("what's driving it", 13, true, line: 28), Gap(Say("Press one to see what's behind it.", 14, c: T.Dim, wrap: true), 0, 2, 0, 12), Rule(), new Live(() => Ui.V(0, h.Lines.Select(r => (UIElement)Driver(r)).ToArray())));
        if (narrow) return Ui.V(18, left, right); var g2 = Cols(-1, 16, 272 * Math.Min(1.15, Big)); At(g2, left, 0); At(g2, right, 2); return g2;
    }, 900 * Big), 24);

    // MARK: Free Up Space

    readonly HashSet<string> shown = new();
    UIElement Space(CleanPage c)
    {
        var biggest = Math.Max(1, c.Groups.Select(t => t.Size).DefaultIfEmpty(1).Max()) / 1e9; var worth = biggest <= 14 ? 1.0 : Math.Ceiling(biggest / 14); View?.Dispatcher.BeginInvoke(() => View?.Keys());
        return Roll(new Adapt(narrow =>
        {
            var v = new StackPanel(); v.Children.Add(Titled("Free Up Space", "Press in what you want to free up. Your own files go to the Recycle Bin first, so you can undo it.")); if (c.Done() is FrameworkElement done) v.Children.Add(done); if (c.Total == 0) v.Children.Add(Empty("space", c.Headline, c.AllMeasured ? "Look again after a while." : "", null)); var i = 0;
            foreach (var t in c.Groups)
            {
                if (i++ > 0) v.Children.Add(Rule(T.Line)); var on = c.IsTicked(t); var open = shown.Contains(t.Id); var g = Cols(34, -1, narrow ? 0.001 : 0, 84 * Big, 30); g.MinHeight = 59 * Look.Density; At(g, Tick(on, c.IsPartly(t), 20, () => c.Toggle(t), t.Title), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Ui.V(0, Say(t.Title, 14, true), Say(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Id == "trash" ? "Your call. Emptying it is for good." : t.Detail, 13, c: T.Dim, wrap: true, line: 18)).Also(x => { x.VerticalAlignment = VerticalAlignment.Center; x.Margin = new Thickness(0, 8, 16, 8); }), 1);
                if (!narrow && t.Size > 0) { var n = Math.Max(1, (int)Math.Ceiling(t.Size / 1e9 / worth - 0.02)); At(g, new Border { Width = 200, Child = new Holes(n, 1, t.Size / 1e9 / worth, 16 * (n - 0.34)), VerticalAlignment = VerticalAlignment.Center }, 2); } At(g, Right(Say(c.Measured(t) ? Fmt.Gb(t.Size) : "Counting", c.Measured(t) ? 17 : 13)), 3); if (t.Parts.Count > 0) At(g, Right(new Press(Part.Icon, Icon("down", 10, null).Also(x => { x.RenderTransformOrigin = new Point(0.5, 0.5); x.RenderTransform = new RotateTransform(open ? 180 : 0); }), () => { if (!shown.Remove(t.Id)) shown.Add(t.Id); c.RenderKeepingScroll(); }, $"See what's in {t.Title}") { Width = 24, Height = 24, ToolTip = open ? "Hide what's in it" : "See what's in it" }), 4);
                v.Children.Add(new Press(Part.Line, g, () => c.Toggle(t), $"{t.Title}, {Fmt.Gb(t.Size)}. {t.Detail}") { Padding = default, ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } } }); if (!open) continue;
                v.Children.Add(Gap(Ui.Row(Dim($"{ToolPages.Plural(t.Parts.Count, "thing")}, biggest first", 12), Ui.H(12, Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Link("None", () => c.SetParts(t, new())))), 34, 0, 30, 2)); foreach (var part in t.Parts.Take(300)) { var p = part; var r = Cols(30, 26, -1, 0); r.Height = 28 * Big; At(r, Tick(c.PartPicked(t, p), false, 20, () => c.TogglePart(t, p), p.Name), 0).HorizontalAlignment = HorizontalAlignment.Left; At(r, Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 16), 1).HorizontalAlignment = HorizontalAlignment.Left; At(r, Say(p.Name), 2); At(r, Dim(Fmt.Gb(p.Size)), 3); v.Children.Add(new Press(Part.Line, r, () => c.TogglePart(t, p), $"{p.Name}, {Fmt.Gb(p.Size)}") { Padding = default, Margin = new Thickness(34, 0, 30, 0), ToolTip = p.Path, ContextMenu = new ContextMenu { Items = { Shell.Menu("Show in File Explorer", () => Platform.Reveal(p.Path)) } } }); } if (t.Parts.Count > 300) v.Children.Add(Gap(Dim($"And {t.Parts.Count - 300:N0} smaller things.", 12), 34, 4)); v.Children.Add(new Border { Height = 8 });
            }
            if (i > 0) { v.Children.Add(Rule(T.Line)); if (!narrow) v.Children.Add(Gap(Dim(worth == 1 ? "One hole is 1 GB." : $"One hole is {worth:0} GB.", 12), 0, 8)); } if (Slot("clean.done", c) is FrameworkElement extra) v.Children.Add(extra);
            // honest about when the room comes back: caches now, your own files once the bin is emptied
            var s = Vitals.Snap; var bin = c.PickedTargets.Where(t => !t.Safe && t.Id != "trash").Sum(c.Bytes); var after = s.DiskFree + c.PickedBytes; var side = Module("chosen", null, null, Ui.V(0, Say(Fmt.Gb(c.PickedBytes), 32, line: 32), Gap(Say(c.Working ?? (c.AllMeasured ? $"of {Fmt.Gb(c.Total)} you could free up" : "Still counting"), 14, c: T.Dim, wrap: true), 0, 8), Gap(Say($"{Fmt.Gb(s.DiskFree)} is free now.", 14, c: T.Dim, wrap: true), 0, 14), c.PickedBytes > 0 ? Say($"{Fmt.Gb(after)} is free {(bin > 0 ? "once the Recycle Bin is emptied" : "after this")}.", 14, c: T.Dim, wrap: true) : new Border()));
            if (narrow) return Ui.V(16, v, side); var g2 = Cols(-1, 16, 272 * Math.Min(1.15, Big)); At(g2, v, 0); At(g2, side, 2); return g2;
        }, 900 * Big), 24);
    }

    // MARK: Apps

    UIElement Apps(AppsPage a)
    {
        Live list = null!; list = new Live(() => new Adapt(n => Listed(a, n), 760 * Big)); a.Redraw = () => list.Refresh(); var field = Ui.Field(a.Words, "Find an app", 150 * Math.Min(1.2, Big)); field.TextChanged += (_, _) => a.Words = field.Text; Press more = null!; more = (Press)IconButton("more", () => Nav.Open(more, a.More()), "More", 14, false);
        return Roll(Ui.V(0, Titled("Apps", a.Sentence, Ui.H(12, field, Choice(new List<(string, string)> { ("cpu", "Processor"), ("memory", "Memory") }, a.SortedBy, a.SortBy), more)), list, Gap(Dim("Quit asks an app to close the normal way, so you can save first.", 12, true), 0, 10)), 24);
    }
    UIElement Listed(AppsPage a, bool narrow)
    {
        var w = new[] { 34, -1, narrow ? 0.001 : 170, 100 * Big, 100 * Big, 86 * Big }; var v = new StackPanel(); var h = Cols(w); h.Height = 31 * Big; void Head(string t, string key, int col, bool right) { var on = a.SortedBy == key; var row = Ui.H(6, Ui.Lbl(t, 11, on ? FontWeights.Bold : FontWeights.Normal)); if (on) row.Children.Add(Icon(a.Ascending ? "up" : "down", 9, null).Also(x => x.Width = x.Height = 11)); At(h, new Press(Part.Head, row, () => a.Sort(key), $"Sort by {t}") { On = on, HorizontalAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left }, col); } Head("name", "name", 1, false); if (!narrow) At(h, Dim("processor, 90 seconds", 12), 2); Head("processor", "cpu", 3, true); Head("memory", "memory", 4, true); v.Children.Add(new Border { Child = h, BorderBrush = B(T.Edge), BorderThickness = new Thickness(0, 0, 0, 1) });
        foreach (var x in a.Shown)
        {
            var it = x; var g = Cols(w); g.Height = 40 * Look.Density * Math.Max(1, Big * 0.9); At(g, x.IsSystem ? Icon("computer", 24, null) : AppIcon(x.ExePath, x.Name, 20), 0).HorizontalAlignment = HorizontalAlignment.Left; At(g, Say(x.IsSystem ? "Windows" : x.Name, 13, true), 1).Margin = new Thickness(0, 0, 8, 0);
            if (!narrow) At(g, new Grid { Width = 140, Height = 22, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Children = { new Border { Background = B(Paper), CornerRadius = new CornerRadius(2) }, new Sparkline(x.History, 20, new ChartPen(Pen, 1.25)) { Margin = new Thickness(2, 3, 2, 2) }, new Rim() } }, 2); At(g, Right(Say($"{x.Cpu:0.#}%", 13, x.Cpu > 50)), 3); At(g, Right(Say(Fmt.Ram(x.Memory))), 4); if (!x.IsSystem) At(g, Right(new RoundKey(this, "close", "Quit", Tone.Black, () => a.Quit(it), name: $"Quit {x.Name}", after: true)), 5);
            v.Children.Add(new Border { BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, 1), Child = new Press(Part.Line, g, () => a.Open(it), $"{x.Name}. {Fmt.Ram(x.Memory)} of memory, {x.Cpu:0.#}% of the processor.") { Padding = default, ContextMenu = a.MenuFor(x) } }); if (!a.IsOpen(x)) continue;
            foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60)) { var proc = p; var r = Cols(w); r.MinHeight = 26; At(r, Dim($"{p.Name}, {p.Pid}", 12).Also(t => t.ToolTip = p.Path), 1); At(r, Right(Dim(Fmt.Pct(p.Cpu), 12)), 3); At(r, Right(Dim(Fmt.Ram(p.Memory), 12)), 4); if (!x.IsSystem) At(r, Right(Link("End", () => a.End(it, proc))), 5); v.Children.Add(r); }
        }
        if (a.Shown.Count == 0) v.Children.Add(Empty("apps", "No app is called that.", "Try fewer letters.", null)); return v;
    }

    // MARK: Hardware

    UIElement Inside(HardwarePage w) => Roll(new Adapt(narrow =>
    {
        FrameworkElement Facts(string title, List<(string name, string value)> l) { var v = new StackPanel(); foreach (var (f, i) in l.Select((f, i) => (f, i))) { var g = Cols(150 * Big, -1); g.MinHeight = 28 * Big; At(g, Dim(Low(f.name)), 0); At(g, Say(f.value, wrap: true), 1); v.Children.Add(new Border { Child = g, BorderBrush = B(T.Line), BorderThickness = new Thickness(0, 0, 0, i == l.Count - 1 ? 0 : 1) }); } return Module(title, null, null, v); }
        var parts = new Live(() => Ui.V(20, Facts("what's inside", w.Parts), Facts("how it's held up", w.Wear)), 6); var busy = Module("how hard it's working", null, null, new Live(() => Ui.V(0, w.Lines.Select(r => (UIElement)Driver(r)).ToArray()))); var top = Titled("Hardware", $"{w.Sentence} {HeartPage.OnFor}.", line: false);
        if (narrow) return Ui.V(18, top, busy, parts); var g2 = Cols(-1, 16, -1); At(g2, parts, 0); At(g2, busy, 2); return Ui.V(4, top, g2);
    }, 760 * Big), 24);

    // MARK: Tools: a column for each group

    UIElement Hub(ToolsHub t)
    {
        Live grid = null!; var find = Ui.Field(t.Query, "Find a tool", 180); find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); }; find.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        grid = new Live(() => new Adapt(narrow =>
        {
            var groups = t.Groups; if (groups.Count == 0) return Empty("tools", "No tool is called that.", "Try what you want done: rename, space, internet.", null); FrameworkElement Group(string name, IEnumerable<ToolDef> tools) { var v = new StackPanel(); foreach (var d in tools) v.Children.Add(Tile(d.Symbol, d.Title, d.Blurb, () => t.Open(d)).Also(x => x.ContextMenu = t.MenuFor(d))); return new StackPanel { Children = { Rule(), Gap(Say(Low(name), 13, true), 0, 12, 0, 8), v } }; }
            var cols = groups.Select(g => new StackPanel { Children = { Group(g.group, narrow ? g.tools : g.tools.Take(8)) } }).ToList(); if (!narrow) for (var i = 0; i < groups.Count; i++) if (groups[i].tools.Count > 8) { var spare = cols[Enumerable.Range(0, groups.Count).MinBy(j => groups[j].tools.Count)]; spare.Children.Add(Gap(Group(groups[i].group + ", more", groups[i].tools.Skip(8)), 0, 18)); }
            var across = narrow ? 2 : 4; var grid2 = narrow ? Cols(-1, 16, -1) : Cols(-1, 16, -1, 16, -1, 16, -1); for (var i = 0; i < cols.Count; i++) { if (i % across == 0) grid2.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); At(grid2, cols[i].Also(c => c.Margin = new Thickness(0, i >= across ? 18 : 0, 0, 0)), i % across * 2, i / across); } return grid2;
        }, 980 * Big), onTick: false);
        return Roll(Ui.V(0, Titled("Tools", "Black keys look at something. Brown keys change something. Triage asks before a change that can't be undone.", find, line: false), grid), 24, 8);
    }

    // MARK: Files

    public override bool OwnsFiles => true; public override bool FilesSays => false;
    sealed class PathHead : Grid { public UIElement? Steps; }
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        // the last two folders of the path, in the page's own size; every part can still be pressed
        if (path is ScrollViewer { Content: StackPanel crumbs })
        {
            var parts = crumbs.Children.OfType<TextBlock>().ToList(); foreach (var (c, i) in parts.Select((c, i) => (c, i))) { if (c.Text == "›") c.Text = "/"; c.FontSize = 17 * Look.TextScale; c.LineHeight = 24 * Look.TextScale; var last = i == parts.Count - 1; if (last) { c.Foreground = B(two && !active ? T.Dim : T.Ink); c.Text = title; } if (i < parts.Count - (two ? 1 : 3)) c.Visibility = Visibility.Collapsed; }
        }
        var bar = Ui.H(8); if (tools is StackPanel old)
        {
            // New Folder is on the deck; List, Grid, Two Panes, and Preview are square keys
            var kids = old.Children.Cast<FrameworkElement>().ToList(); old.Children.Clear(); var pair = Ui.H(0); foreach (var e in kids) { switch (e) { case TextBox f when Aid.GetHint(f) == "Filter": Aid.SetSign(f, ""); f.Width = (two ? 100 : 112) * Math.Min(1.2, Big); bar.Children.Add(f); break; case SlabKey s: if (two && s.Tag as string == "Preview") s.IsEnabled = false; s.Margin = new Thickness(pair.Children.Count == 0 ? 0 : -1, 0, 0, 0); if (pair.Children.Count == 0) bar.Children.Add(pair); pair.Children.Add(s); break; case RoundKey { ToolTip: string tip } when tip.StartsWith("New folder ("): break; default: bar.Children.Add(e); break; } }
        }
        else if (tools is FrameworkElement other) { Loose(other); bar.Children.Add(other); }
        foreach (var r in (nav as Panel)?.Children.OfType<RoundKey>() ?? Enumerable.Empty<RoundKey>()) r.Margin = new Thickness(0, 0, 6, 0); var g = new PathHead { Margin = new Thickness(8, 0, 0, 0) }; g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var lead = new DockPanel { MinHeight = 44 }; if (two) { DockPanel.SetDock(nav, Dock.Left); lead.Children.Add(nav); } else g.Steps = nav; lead.Children.Add(path); At(g, lead, 0); bar.VerticalAlignment = VerticalAlignment.Center; At(g, bar, 1); var need = Wide(bar) + 150 * Big; AutomationProperties.SetName(g, title);
        void Fit(double w) { var under = two || w < need; Grid.SetRow(bar, under ? 1 : 0); Grid.SetColumn(bar, under ? 0 : 1); Grid.SetColumnSpan(bar, under ? 2 : 1); Grid.SetColumnSpan(lead, under ? 2 : 1); bar.HorizontalAlignment = under ? HorizontalAlignment.Left : HorizontalAlignment.Right; bar.Margin = new Thickness(under ? 0 : 12, 0, 0, under ? 8 : 0); } Fit(two ? 0 : 9999); g.SizeChanged += (_, e) => { if (e.WidthChanged) Fit(e.NewSize.Width); }; return g;
    }
    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var two = f.Panes.Count > 1; var side = 200 * Math.Min(1.2, Big); var g = Cols(side, 16, -1, 16, 272); g.Margin = new Thickness(Side, 10, Side, 0); View?.Dispatcher.BeginInvoke(() => View?.Picked());
        FrameworkElement? places = null; if (f.Places is ScrollViewer { Content: StackPanel list } roll)
        {
            // two groups, each under its line: yours, and where everything else is
            list.Margin = new Thickness(0, 0, 0, 8); var first = true; foreach (var e in list.Children.Cast<UIElement>().ToList()) { if (e is TextBlock) { var at = list.Children.IndexOf(e); list.Children.RemoveAt(at); if (first) list.Children.Insert(at, Ui.V(0, Gap((FrameworkElement)Rule(), 0, 12), Gap(Say("locations", 13, true), 0, 8, 0, 8))); first = false; } else if (e is Press p) { p.Height = 27 * Big; if (p.On) Lit(p.Content); if (p.Content is DockPanel { Children: [TextBlock note, ..] } && note.Text.EndsWith(" free")) { p.ToolTip = note.Text; note.Visibility = Visibility.Collapsed; } } }
            list.Children.Insert(0, Gap(Say("favorites", 13, true), 0, 8, 0, 8)); var d = new DockPanel(); var steps = new Border { Height = 44 }; if (!two && f.Panes[0].head is PathHead { Steps: { } s }) steps.Child = s; else steps.Child = null; DockPanel.SetDock(steps, Dock.Top); d.Children.Add(steps); var line = Rule(); DockPanel.SetDock(line, Dock.Top); d.Children.Add(line); d.Children.Add(roll); places = At(g, d, 0);
        }
        // a picture that brought its own ink takes the row's
        static void Lit(object? o) { if (o is KitIcon i) i.ClearValue(KitIcon.ForegroundProperty); else if (o is Panel p) foreach (var c in p.Children) Lit(c); }
        var mid = At(g, new Grid(), 2); foreach (var ((head, body), i) in f.Panes.Select((p, i) => (p, i))) { if (i > 0) mid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(16) }); mid.ColumnDefinitions.Add(new ColumnDefinition()); var d = new DockPanel(); DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); var line = Rule(); DockPanel.SetDock(line, Dock.Top); d.Children.Add(line); body.Margin = default; body.AddHandler(ScrollViewer.ScrollChangedEvent, new ScrollChangedEventHandler((_, e) => { if (e.OriginalSource is ScrollViewer { Parent: DockPanel { Children: [Border top, ..] } } s) { var m = new Thickness(0, 0, s.ComputedVerticalScrollBarVisibility == Visibility.Visible ? 18 : 8, 0); if (top.Margin != m) top.Margin = m; } })); d.Children.Add(body); At(mid, d, i * 2); }
        FrameworkElement? look = null; if (f.Preview is { } pre) { pre.Width = double.NaN; pre.Margin = default; pre.Background = B(T.Bg); pre.BorderThickness = default; var d = new DockPanel { Background = B(T.Bg) }; var t = new Border { Height = 44, Child = Say("preview", 13, true) }; DockPanel.SetDock(t, Dock.Top); d.Children.Add(t); var line = Rule(); DockPanel.SetDock(line, Dock.Top); d.Children.Add(line); d.Children.Add(pre); look = At(g, d, 4); }
        void Fit()
        {
            var w = g.ActualWidth; if (w <= 0) return; var noLook = two || look == null || w < 980 * Big; var noPlaces = two && w < 1000 * Big; if (look != null) { look.Visibility = noLook ? Visibility.Collapsed : Visibility.Visible; } if (places != null) places.Visibility = noPlaces ? Visibility.Collapsed : Visibility.Visible;
            g.ColumnDefinitions[0].Width = new GridLength(noPlaces || places == null ? 0 : side); g.ColumnDefinitions[1].Width = new GridLength(noPlaces || places == null ? 0 : 16); g.ColumnDefinitions[3].Width = new GridLength(noLook ? 0 : 16); g.ColumnDefinitions[4].Width = new GridLength(noLook ? 0 : 272 * Math.Min(1.1, Big));
        }
        f.Refit = () => { Fit(); View?.Dispatcher.BeginInvoke(() => View?.Picked()); }; g.SizeChanged += (_, _) => Fit(); return g;
    }
    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        var v = new StackPanel { Margin = new Thickness(0, 12, 0, 12) }; v.Children.Add(new Box(Part.Well, p.Picture) { Height = 150 }); v.Children.Add(Gap(Say(p.Item.Name, 14, true, wrap: true), 0, 12, 0, 6)); FrameworkElement F(string a, string b) { var g = Cols(80 * Big, -1); At(g, Dim(a), 0); At(g, Say(b, wrap: true), 1); g.Margin = new Thickness(0, 1.5, 0, 1.5); return g; }
        v.Children.Add(F("kind", Kinds.Say(p.Item.Kind))); if (p.Item.Size > 0) v.Children.Add(F("size", Fmt.Bytes(p.Item.Size))); v.Children.Add(F("changed", FilesPage.Short(p.Item.Modified))); v.Children.Add(Gap((FrameworkElement)Rule(T.Line), 0, 8, 0, 6)); v.Children.Add(Say("Can I delete this?", 14, true)); v.Children.Add(Gap(Say(p.Verdict, 14, wrap: true, line: 18), 0, 4)); return Ui.Scroller(v);
    }
}
