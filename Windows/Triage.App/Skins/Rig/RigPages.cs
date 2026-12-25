using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Triage.App;

public sealed partial class RigSkin
{
    static Grid Cols(params double[] w) { var g = new Grid(); foreach (var x in w) g.ColumnDefinitions.Add(new ColumnDefinition { Width = x == 0 ? GridLength.Auto : x < 0 ? new GridLength(-x, GridUnitType.Star) : new GridLength(x) }); return g; }
    static T At<T>(Grid g, T e, int col, int row = 0) where T : UIElement { Grid.SetColumn(e, col); Grid.SetRow(e, row); g.Children.Add(e); return e; }
    /// Equal plates side by side, with the seam between them.
    static FrameworkElement Across(IReadOnlyList<FrameworkElement> kids, int across, double[]? widths = null)
    {
        var g = new Grid(); for (var i = 0; i < across; i++) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(widths?[i] ?? 1, GridUnitType.Star) });
        for (var i = 0; i < kids.Count; i++) { if (i % across == 0) g.RowDefinitions.Add(new RowDefinition()); kids[i].Margin = new Thickness(i % across == 0 ? 0 : 1, i < across ? 0 : 2, i % across == across - 1 ? 0 : 1, 0); At(g, kids[i], i % across, i / across); }
        return new RoundClip(6, g);
    }
    FrameworkElement TitleRow(string title, params UIElement?[] right)
    {
        var row = Ui.H(12); foreach (var r in right) if (r != null) { if (r is FrameworkElement f) f.VerticalAlignment = VerticalAlignment.Center; row.Children.Add(r); }
        var t = Words(title, 28, FontWeights.Bold, wrap: true); t.VerticalAlignment = VerticalAlignment.Center; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); row.Margin = new Thickness(16, 0, 0, 0);
        return Ui.Row(t, row).Also(d => d.MinHeight = 42 * Grow);
    }

    public override UIElement? Takeover(PageBase page) => page switch { HeartPage h => Heart(h), CleanPage c => Space(c), AppsPage a => Apps(a), ToolsHub t => Hub(t), _ => base.Takeover(page) };

    // MARK: Home

    public override UIElement Home(HomePage h)
    {
        RigGame.Look();
        return new Adapt(narrow => HomeOf(h, narrow), 1000);
    }

    UIElement HomeOf(HomePage h, bool narrow)
    {
        var f = new Fill(8);
        f.Add(new Fit(3, v => TitleRow(HomePage.Greeting, h.Actions.Select(a => (UIElement?)Act(a, v)).ToArray()).Also(r => { foreach (var t in ((Panel)r).Children.OfType<TextBlock>()) t.TextWrapping = TextWrapping.NoWrap; })));
        var first = true; foreach (var n in h.Waiting) { f.Add(NeedRow(n, first ? Needs.Sentence : null, narrow)); first = false; }
        if (Needs.Count > h.Waiting.Count) f.Add(Ui.Link("See All in Alerts", () => h.Shell.Go("tool:alerts")).Also(l => l.HorizontalAlignment = HorizontalAlignment.Left));
        if (h.Notices() is { Count: > 0 } notes) f.Add(Rows(notes));
        f.Add(new Giants(this, h, narrow), 1, 320 * Grow);
        f.Add(new Live(() => { RigGame.Look(); return Gauges(h, narrow); }));
        f.Add(Glance(h, narrow), 1);
        return f.Scroller(new Thickness(14, 10, 14, 2));
    }

    public override FrameworkElement Act(HomeAction a, bool narrow) => Act(a, 0);
    /// 0: picture and name. 1: name. 2: picture.
    FrameworkElement Act(HomeAction a, int tight) { Press p = null!; p = new Press(Part.Other, Ui.H(9, tight != 1 ? Icon(a.Icon, 12, null) : null!, tight < 2 ? Ui.Lbl(a.Title, 13, FontWeights.SemiBold) : null!), () => a.Act(p), $"{a.Title}. {a.Caption}") { Height = HeightOf(Part.Other), ToolTip = a.Caption }; return p; }

    /// The game and the heart, side by side; the heart alone when nothing's being played. Everything in it that's giant grows with it.
    sealed class Giants : Grid
    {
        readonly RigSkin k; readonly HomePage h; readonly bool narrow; readonly double least;
        readonly PulseLine pulse = Ui.Pulse(PulseSize.Big); Figures? bpm, fps; TextBlock? word, under, behind; Frames? line; Border? heart; bool? playing, flipped;
        public Giants(RigSkin k, HomePage h, bool narrow)
        {
            this.k = k; this.h = h; this.narrow = narrow; least = (narrow ? 176 : 192) * Grow; MinHeight = least; Build();
            Loaded += (_, _) => { Monitor.Shared.Ticked += Tick; Set(); }; Unloaded += (_, _) => Monitor.Shared.Ticked -= Tick; SizeChanged += (_, _) => Set();
        }
        void Tick() => Dispatcher.BeginInvoke(Set, System.Windows.Threading.DispatcherPriority.Background);

        void Build()
        {
            Children.Clear(); ColumnDefinitions.Clear(); if (pulse.Parent is Panel was) was.Children.Remove(pulse); playing = RigGame.Now != null; flipped = Vitals.Bpm >= 140; var both = playing == true;
            if (both) { ColumnDefinitions.Add(new ColumnDefinition()); Children.Add(Game()); } ColumnDefinitions.Add(new ColumnDefinition());
            var flag = flipped == true; bpm = k.Big("78", 176, flag ? Skin.B(k.Dark) : null); word = Words("", 13, FontWeights.Bold, flag ? Skin.B(k.Dark) : null); under = Words("", 11, ink: Skin.B(flag ? k.FlipDim : k.T.Dim)); pulse.Margin = new Thickness(20, 0, 0, 0); AutomationProperties.SetName(pulse, "Heart");
            heart = k.Plated(new Press(Part.Act, Plate(Ui.Row(Words("Heart", 16, FontWeights.Bold, flag ? Skin.B(k.Dark) : null), word), bpm, "bpm", pulse, under, flag), () => h.Shell.Go("heart"), "Heart. Open it") { HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }, default, both ? new CornerRadius(0, 6, 6, 0) : new CornerRadius(6), flag);
            heart.Margin = new Thickness(both ? 1 : 0, 0, 0, 0); SetColumn(heart, both ? 1 : 0); Children.Add(heart);
        }
        Grid Plate(FrameworkElement head, Figures big, string unit, FrameworkElement chart, TextBlock foot, bool flag = false)
        {
            var g = new Grid { Margin = new Thickness(narrow ? 14 : 16, narrow ? 10 : 12, narrow ? 14 : 16, 10) }; g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(26 * Grow) }); g.RowDefinitions.Add(new RowDefinition()); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(26 * Grow) });
            head.VerticalAlignment = VerticalAlignment.Center; g.Children.Add(head);
            var u = Words(unit, 13, FontWeights.Medium, Skin.B(flag ? k.FlipDim : k.T.Dim)); u.LineHeight = 20 * Look.TextScale; u.VerticalAlignment = VerticalAlignment.Bottom; u.Margin = new Thickness(8, 0, 0, -3);
            var mid = Cols(0, 0, -1); big.VerticalAlignment = VerticalAlignment.Bottom; At(mid, big, 0); At(mid, u, 1); At(mid, chart, 2); SetRow(mid, 1); g.Children.Add(mid); foot.VerticalAlignment = VerticalAlignment.Bottom; SetRow(foot, 2); g.Children.Add(foot);
            return g;
        }
        FrameworkElement Game()
        {
            var n = RigGame.Now!; fps = k.Big($"{n.Fps:0}", 176); line = new Frames { Margin = new Thickness(20, 0, 0, 0) }; behind = Words("", 11, ink: Skin.B(k.T.Dim));
            var sw = Ui.H(12, Words("FPS overlay", 11, ink: Skin.B(k.T.Dim)).Also(t => t.VerticalAlignment = VerticalAlignment.Center), k.Switch(GameOverlay.On || Demo.On, _ => GameOverlay.Toggle(), "FPS overlay"));
            var name = Words(n.Name, 16, FontWeights.Bold); name.Cursor = Cursors.Hand; name.MouseLeftButtonUp += (_, _) => h.Shell.Go("tool:overlay"); name.ToolTip = "Open Game Overlay";
            return k.Plated(Plate(Ui.Row(name, sw), fps, "frames\na second", line, behind), default, new CornerRadius(6, 0, 0, 6)).Also(b => b.Margin = new Thickness(0, 0, 1, 0));
        }
        void Set()
        {
            if (playing != (RigGame.Now != null) || flipped != Vitals.Bpm >= 140) Build();
            var tall = Math.Max(least, ActualHeight) - (narrow ? 72 : 74) * Grow - (Grow - 1) * 0; var size = Math.Clamp((tall) / 0.661, 60, 460) / Look.TextScale;
            foreach (var b in new[] { bpm, fps }) if (b != null) b.Size = size * Look.TextScale;
            bpm!.Text = $"{Vitals.Bpm:0}"; word!.Text = Vitals.Word; under!.Text = $"{HeartPage.Sentence.TrimEnd('.')}. Health {HeartPage.Health} of 100." + (RigGame.Now == null && RigGame.Last is { } last ? $" Last game: {last.name}." : "");
            if (RigGame.Now is not { } g || fps == null) return;
            fps.Text = $"{g.Fps:0}"; line!.Show(g);
            var apps = Vitals.RealApps.Where(a => a.Name != g.Name && a.Memory > 100_000_000).OrderByDescending(a => a.Memory).ToList(); var some = apps.Take(5).Select(a => a.Name).ToList();
            behind!.Text = apps.Count == 0 ? "Nothing else is open." : $"{ToolPages.Plural(some.Count, "app")} behind it, {apps.Take(5).Sum(a => (double)a.Memory) / 1073741824:0.0} GB: {(some.Count > 2 ? string.Join(", ", some.Take(some.Count - 1)) + ", and " + some[^1] : string.Join(" and ", some))}.";
        }
    }

    /// The last minute of frames, with the slowest moment named.
    sealed class Frames : FrameworkElement
    {
        RigGame.Reading? now; public void Show(RigGame.Reading r) { now = r; InvalidateVisual(); }
        protected override void OnRender(DrawingContext dc)
        {
            if (now is not { Minute.Count: > 1 } n || ActualWidth < 60) return; var s = Current; double w = ActualWidth, h = ActualHeight, room = ChartWords.Height + 4;
            var v = n.Minute; double mid = v.OrderBy(x => x).ElementAt(v.Count / 2), hi = Math.Max(v.Max(), mid) + 4, lo = Math.Min(n.Low, mid * 0.82); double Y(double f) => 6 + (hi - f) / Math.Max(1, hi - lo) * (h - room - 12); double X(int i) => i * w / (v.Count - 1);
            var dash = new Pen(B(Color.FromRgb(0x5C, 0x64, 0x6A)), 1.5) { DashStyle = new DashStyle(new[] { 1.4, 3.4 }, 0) }; dc.DrawLine(dash, new Point(0, Y(mid)), new Point(w, Y(mid)));
            var g = new StreamGeometry(); using (var c = g.Open()) for (var i = 0; i < v.Count; i++) if (i == 0) c.BeginFigure(new Point(0, Y(v[0])), false, false); else c.LineTo(new Point(X(i), Y(v[i])), true, true);
            dc.DrawGeometry(null, new Pen(B(s.T.Ink), 3) { LineJoin = PenLineJoin.Round }, g);
            var at = v.IndexOf(v.Min()); var p = new Point(X(at), Y(v[at])); dc.DrawEllipse(B(s.T.Ink), null, p, 5, 5); var wide = 62 * Look.TextScale; var before = p.X > wide + 11; var after = !before && p.X + wide + 11 < w; ChartWords.Draw(dc, $"{n.Low:0} lowest", before ? p.X - 11 : after ? p.X + 11 : w, before || after ? p.Y - ChartWords.Height * 0.62 : p.Y + 6, after ? 0 : 1, B(s.T.Ink), true); if (!before && !after) return;
            ChartWords.Draw(dc, "Last minute", 0, h - ChartWords.Height - 1);
        }
    }

    const string FanPath = "M10 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0zM12.8 8.7C16 8.9 17.5 5.5 15.5 3.2 13.5 1 9.8 2.3 9.6 5.5 9.5 7.3 10.9 8.6 12.8 8.7zM15.3 12.8C15.1 16 18.5 17.5 20.8 15.5 23 13.5 21.7 9.8 18.5 9.6 16.7 9.5 15.4 10.9 15.3 12.8zM11.2 15.3C8 15.1 6.5 18.5 8.5 20.8 10.5 23 14.2 21.7 14.4 18.5 14.5 16.7 13.1 15.4 11.2 15.3zM8.7 11.2C8.9 8 5.5 6.5 3.2 8.5 1 10.5 2.3 14.2 5.5 14.4 7.3 14.5 8.6 13.1 8.7 11.2z";

    UIElement Gauges(HomePage h, bool narrow)
    {
        var o = new List<FrameworkElement>(); var s = Vitals.Snap; var card = RigGame.Card;
        void Put(FrameworkElement icon, string name, string value, string unit, FrameworkElement bar, string sub, bool flag, Action open, string tip) => o.Add(Gauge(icon, name, value, unit, bar, sub, flag, open, tip, narrow));
        Meter Bar(double f, double? mark, bool flag) => new() { Fraction = f, MarkAt = mark, Raised = flag, Past = flag };
        var cpu = Readings.Processor(null); var heat = Vitals.Degrees;
        var hot = heat >= 85; Action temps = () => h.Shell.Go("tool:sensors");
        if (heat is double d) Put(Icon("sensors", 12, null), "Processor", $"{d:0}", d >= 85 ? "°C, hot" : d >= 80 ? "°C, warm" : "°C", Bar(d / 100, 0.85, hot), cpu.Past ? $"{cpu.Value} busy. {cpu.Who}" : $"{cpu.Value} busy", hot, temps, Readings.Heat(null).Tip);
        else Put(Icon("hardware", 12, null), "Processor", $"{s.Cpu:0}", "% busy", Bar(cpu.Fraction, cpu.Mark, cpu.Past), cpu.Who, cpu.Past, () => { Store.Set("apps.sort", "cpu"); h.Shell.Go("apps"); }, cpu.Tip);
        if (card.temp is int gt) Put(Icon("sensors", 12, null), "Graphics", $"{gt}", gt >= 90 ? "°C, hot" : gt >= 83 ? "°C, warm" : "°C", Bar(gt / 100.0, 0.85, gt >= 90), card.load is double gl ? $"{gl:0}% busy" : "", gt >= 90, temps, "The graphics card's own reading.");
        else if (card.load is double load) Put(Icon("processor", 12, null), "Graphics", $"{load:0}", "% busy", Bar(load / 100, null, false), "", false, temps, "The graphics card's own reading.");
        if (card.fan is int fan) Put(new Sketch(18, 24, 24, new Sketch.Stroke(FanPath)), "Fans", $"{fan}", "%", Bar(fan / 100.0, null, false), fan < 45 ? "Quiet" : fan < 75 ? "You can hear them" : "Loud", false, temps, "The graphics card's fan. Windows doesn't share the others.");
        var mem = Readings.Memory(null); if (HomePage.Shown("home.memory")) Put(Icon("memory", 12, null), "Memory", Fmt.Ram(s.MemUsed).Replace(" GB", ""), $"of {Fmt.Ram(s.MemTotal)}", Bar(mem.Fraction, mem.Mark, mem.Past), Vitals.RealApps.MaxBy(a => a.Memory) is { } top ? $"{top.Name}, {Fmt.Ram(top.Memory)}" : "", mem.Past, () => { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); }, mem.Tip);
        var disk = Readings.Storage("Storage", null); var free = Fmt.Gb(s.DiskFree).Split(' ');
        if (HomePage.Shown("home.storage"))
        {
            var games = RigGame.Last is { bytes: > 1e9 } l ? (int)Math.Floor(s.DiskFree / l.bytes) : -1; var each = RigGame.Last is { } g && s.DiskTotal > 0 ? g.bytes / s.DiskTotal : 0;
            Put(Icon("storage", 12, null), "Storage", free[0], $"{free[^1]} free", games > 0 && !disk.Past ? new Slots(disk.Fraction, Math.Min(games, 6), each) { Height = 18 } : Bar(disk.Fraction, disk.Mark, disk.Past), games switch { < 0 => disk.Who, 0 => $"No room for another {RigGame.Last!.Value.name}", 1 => "Room for 1 more game", _ => $"Room for {games} more games" }, disk.Past, () => h.Shell.Go("clean"), RigGame.Last is { bytes: > 1e9 } x ? $"Each outline is a game the size of {x.name}, {Fmt.Gb(x.bytes).Replace(".0 ", " ")}." : disk.Tip);
        }
        if (HomePage.Shown("home.battery") && Readings.Battery(null) is { } b) Put(Icon("battery", 12, null), "Battery", b.Value.TrimEnd('%'), b.Past ? "%, low" : "%", Bar(b.Fraction, b.Mark, b.Past), b.Who, b.Past, () => VitalDetail.Show(h.Shell, "battery"), b.Tip);
        return Across(o, narrow ? Math.Min(3, o.Count) : o.Count);
    }

    FrameworkElement Gauge(FrameworkElement icon, string name, string value, string unit, FrameworkElement bar, string sub, bool flag, Action open, string tip, bool narrow)
    {
        var head = Ui.H(8, icon, Ui.Lbl(name, 13, FontWeights.Bold)); FrameworkElement body; bar.VerticalAlignment = VerticalAlignment.Center;
        if (narrow)
        {
            var g = new Grid { Margin = new Thickness(14, 6, 14, 6), Height = 54 * Grow }; g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(36 * Grow) }); g.RowDefinitions.Add(new RowDefinition()); head.VerticalAlignment = VerticalAlignment.Center; g.Children.Add(head);
            var v = Value(value, unit, 42, flag, 11); v.HorizontalAlignment = HorizontalAlignment.Right; v.VerticalAlignment = VerticalAlignment.Center; g.Children.Add(v); Grid.SetRow(bar, 1); g.Children.Add(bar); body = g;
        }
        else
        {
            var g = new Grid { Margin = new Thickness(16, 10, 16, 9), Height = 107 * Grow }; foreach (var r in new[] { 24.0, 43, 20, 20 }) g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(r * Grow) });
            var v = Value(value, unit, 52, flag); v.VerticalAlignment = VerticalAlignment.Bottom; v.Margin = new Thickness(0, 0, 0, 3); var w = Words(sub, 11, ink: B(flag ? FlipDim : T.Dim)); w.VerticalAlignment = VerticalAlignment.Bottom;
            foreach (var (e, i) in new[] { head, v, bar, w }.Select((e, i) => (e, i))) { Grid.SetRow(e, i); g.Children.Add(e); } body = g;
        }
        return new Press(Part.Tile, body, open, $"{name}, {value} {unit}. {sub}") { Partial = flag, ToolTip = tip.Length > 0 ? tip : null };
    }

    /// What's used, then one outline for each game that still fits, then what's left over.
    sealed class Slots : FrameworkElement
    {
        readonly double used, each; readonly int games; readonly double tall;
        public Slots(double used, int games, double each, double tall = 10) { this.used = used; this.games = games; this.each = each; this.tall = tall; SnapsToDevicePixels = true; }
        protected override void OnRender(DrawingContext dc)
        {
            if (On is not { } s) return; double w = ActualWidth, y = Math.Round((ActualHeight - tall) / 2), x = Math.Round(w * used); if (w < 20) return; dc.DrawRectangle(B(s.Ink), null, new Rect(0, y, x, tall)); x += 2;
            for (var i = 0; i < games; i++)
            {
                var wide = Math.Round(w * each) - 2; if (x + wide > w || wide < 4) break; Fill(dc, new Rect(x, y, wide, tall), null, s.Ink, 0, 1.5);
                if (tall > 30) { var t = new FormattedText($"{i + 1}", System.Globalization.CultureInfo.CurrentUICulture, FlowDirection.LeftToRight, new Typeface(s.Font, FontStyles.Normal, FontWeights.Bold, FontStretches.Normal), 18 * Look.TextScale, B(s.T.Ink), 1.25); if (t.Width < wide) dc.DrawText(t, new Point(x + (wide - t.Width) / 2, y + (tall - t.Height) / 2)); }
                x += wide + 2;
            }
            if (w - x > 1) dc.DrawRectangle(B(s.Empty_), null, new Rect(x, y, w - x, tall));
        }
    }

    // MARK: Home, at a glance

    FrameworkElement Glance(HomePage h, bool narrow)
    {
        var o = new List<FrameworkElement>(); var wide = new List<double>(); var pad = new Thickness(16, 10, 16, 10);
        FrameworkElement Tile(UIElement inside, Action open, string say) => new Press(Part.Tile, new Border { Child = inside, Margin = pad }, open, say) { VerticalContentAlignment = VerticalAlignment.Top };
        if (HomePage.Shown("home.screentime"))
        {
            var d = HomePage.Day(); var stack = new Grid { Height = 10, Margin = new Thickness(0, 8, 0, 5) }; foreach (var (a, i) in d.Apps.Select((a, i) => (a, i))) { stack.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(a.Secs, 1), GridUnitType.Star) }); At(stack, new Border { Background = B(Ink), Margin = new Thickness(i > 0 ? 2 : 0, 0, 0, 0) }, i); }
            o.Add(Tile(Ui.V(0, Words("Screen time, last 24 hours", 13, FontWeights.Bold), Big(Fmt.Span(d.Screen), 38).Also(f => f.Margin = new Thickness(0, 9, 0, 0)), stack, Words(string.Join(", ", d.Apps.Select(a => $"{a.Name}\u00a0{Fmt.Span(a.Secs).Replace(' ', '\u00a0')}".Replace("Visual Studio", "Visual\u00a0Studio"))), 11, ink: B(T.Dim), wrap: true)), () => h.Shell.Go("tool:history"), "Screen time. Open Health History")); wide.Add(1.12);
            var words = Words($"on average, {d.High:0}{(d.HighAt is DateTime at ? $" at {at:h:mm tt}" : "")}", 11, ink: B(T.Dim)); words.VerticalAlignment = VerticalAlignment.Bottom; words.Margin = new Thickness(7, 0, 0, -4);
            o.Add(Tile(Ui.V(0, Words("Heart, last 24 hours", 13, FontWeights.Bold), Ui.H(0, Big($"{d.Average:0}", 38), words).Also(x => x.Margin = new Thickness(0, 9, 0, 0)), new DayLine(d) { Height = 48, Margin = new Thickness(0, 10, 0, 0) }), () => h.Shell.Go("tool:history"), "Heart over the last 24 hours. Open Health History")); wide.Add(1);
        }
        if (HomePage.OldDownloads is var (count, bytes) && count > 0)
        {
            o.Add(new Border { Background = B(Plate), Child = Ui.V(0, Words("Downloads", 13, FontWeights.Bold), Big(Fmt.Gb(bytes), 38).Also(f => f.Margin = new Thickness(0, 9, 0, 0)), Words($"{ToolPages.Plural(count, "file")} not opened in 90 days", 11, ink: B(T.Dim)).Also(t => t.Margin = new Thickness(0, 6, 0, 6)), Button("Tidy Downloads", () => h.Shell.Go("tool:tidy"), false, "tidy", true).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left)).Also(v => v.Margin = pad) }); wide.Add(0.92);
        }
        if (HomePage.Shown("home.recent"))
        {
            var v = new StackPanel { Margin = pad }; v.Children.Add(Words("Recent files", 13, FontWeights.Bold).Also(t => { t.Cursor = Cursors.Hand; t.MouseLeftButtonUp += (_, _) => h.Shell.Go("files"); t.Margin = new Thickness(0, 0, 0, 3); }));
            foreach (var f in HomePage.Recent.Take(4)) { var when = Words(f.When, 11, ink: B(T.Dim)); when.Margin = new Thickness(8, 0, 0, 0); v.Children.Add(new Press(Part.Line, Ui.Row(Words(f.Name, 11), when), () => h.OpenRecent(f), $"{f.Name}, {f.When}") { Height = 24 * Grow, Padding = new Thickness(6, 0, 6, 0), Margin = new Thickness(-6, 0, -6, 0) }); }
            if (HomePage.Recent.Count == 0) v.Children.Add(Words("Files you open show up here.", 11, ink: B(T.Dim), wrap: true)); o.Add(new Border { Background = B(Plate), Child = v }); wide.Add(1.12);
        }
        if (Slot("home", h) is FrameworkElement extra) { o.Add(new Border { Background = B(Plate), Child = extra, Padding = pad }); wide.Add(1); }
        if (o.Count == 0) return new Border();
        var across = narrow ? Math.Min(2, o.Count) : o.Count; return Across(o, across, narrow ? null : wide.ToArray()).Also(g => g.MinHeight = (narrow ? 0 : 150) * Grow);
    }

    /// The heart over 24 hours, in the player's light, with its highest moment marked.
    sealed class DayLine : FrameworkElement
    {
        readonly HomePage.DayFacts d; public DayLine(HomePage.DayFacts d) { this.d = d; }
        protected override void OnRender(DrawingContext dc)
        {
            var p = d.Heart; if (p.Count < 3 || ActualWidth < 40) return; double w = ActualWidth - 4, h = ActualHeight, lo = Math.Min(55, p.Min(x => x.bpm)), hi = Math.Max(115, p.Max(x => x.bpm)); double Y(double b) => h - 3 - (b - lo) / (hi - lo) * (h - 8);
            dc.DrawLine(new Pen(B(Color.FromRgb(0x5C, 0x64, 0x6A)), 1.5) { DashStyle = new DashStyle(new[] { 1.4, 3.4 }, 0) }, new Point(0, Y(d.Average)), new Point(w, Y(d.Average)));
            // half-hour averages: at this size the small wobble is only noise. The highest stays exact
            var top = p.MaxBy(x => x.bpm); var pts = p.GroupBy(x => (int)(x.at * 47.999)).Select(g => g.Contains(top) ? top : (at: g.Average(x => x.at), bpm: g.Average(x => x.bpm))).OrderBy(x => x.at).ToList(); var line = new StreamGeometry();
            using (var c = line.Open()) for (var i = 0; i < pts.Count; i++)
                { var q = new Point(pts[i].at * w, Y(pts[i].bpm)); if (i == 0 || pts[i].at - pts[i - 1].at > 0.08) { c.BeginFigure(q, false, false); continue; } var b = new Point(pts[i - 1].at * w, Y(pts[i - 1].bpm)); var m = (b.X + q.X) / 2; c.BezierTo(new Point(m, b.Y), new Point(m, q.Y), q, true, true); }
            dc.DrawGeometry(null, new Pen(B(Current.T.Accent), 3) { LineJoin = PenLineJoin.Round, StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, line); dc.DrawEllipse(B(Current.T.Ink), null, new Point(top.at * w, Y(top.bpm)), 4.5, 4.5);
        }
    }

    // MARK: Heart

    UIElement Heart(HeartPage h)
    {
        var f = new Fill(8);
        f.Add(new Live(() => TitleRow($"{Vitals.Word}. {HeartPage.Sentence}", Button("Health History", () => h.Shell.Go("tool:history"), false, "history", false), Button("Temperatures", () => h.Shell.Go("tool:sensors"), false, "sensors", false))));
        var trace = Ui.Pulse(PulseSize.Heart); var top = Cols(270 * Grow, -1); top.MinHeight = 214 * Grow;
        At(top, new Live(() =>
        {
            var flag = Vitals.Bpm >= 140; var g = new Grid { MinHeight = 200 * Grow }; g.Children.Add(Words("Heart", 16, FontWeights.Bold, flag ? B(Dark) : null)); g.Children.Add(Value($"{Vitals.Bpm:0}", "bpm", 210 / Math.Max(1, Look.TextScale * 0.92), flag).Also(v => { v.VerticalAlignment = VerticalAlignment.Center; v.Margin = new Thickness(0, 6, 0, 0); }));
            g.Children.Add(Words($"Health {HeartPage.Health} of 100", 11, ink: flag ? B(Dark) : null).Also(t => t.VerticalAlignment = VerticalAlignment.Bottom)); return Plated(g, new Thickness(16, 12, 12, 13), new CornerRadius(6, 0, 0, 6), flag);
        }) { VerticalContentAlignment = VerticalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch }, 0);
        At(top, Plated(trace, new Thickness(0, 14, 0, 14), new CornerRadius(0, 6, 6, 0)).Also(p => { p.Margin = new Thickness(2, 0, 0, 0); p.ToolTip = HeartPage.About; }), 1); f.Add(top, 1, 420);
        f.Add(new Live(() =>
        {
            var d = new Deck(); var day = HomePage.Day(); var (low, high) = HeartPage.Lately90;
            d.Add(HeadPlate("What the heart is made of", $"{low} to {high} bpm in the last 90 seconds. {day.Average:0} on average over 24 hours, highest {day.High:0}{(day.HighAt is DateTime at ? $" at {at:h:mm tt}" : "")}."));
            foreach (var r in h.Lines)
            {
                (string, Action)? b = r.Id switch { "cpu" => ("See in Apps", () => { Store.Set("apps.sort", "cpu"); h.Shell.Go("apps"); }), "mem" => ("See in Apps", () => { Store.Set("apps.sort", "memory"); h.Shell.Go("apps"); }), "hot" => ("Temperatures and Fans", () => h.Shell.Go("tool:sensors")), "disk" => ("Free Up Space", () => h.Shell.Go("clean")), _ => ("What’s using it", () => VitalDetail.Show(h.Shell, "battery")) };
                d.Add(Plated(Line(r, b), default, flag: r.Past));
            }
            if (Slot("heart.foot", h) is FrameworkElement x) d.Add(Plated(x, new Thickness(14, 8, 14, 8))); return d.Round();
        }));
        f.Add(new Live(() =>
        {
            var tips = h.Tips; if (tips.Count == 0) return new Border();
            return Section("Try this", null, Rows(tips.Select(t => (UIElement?)Ui.Item(Icon(t.Symbol, 16, null), t.Title, t.Detail, t.ActionLabel != null ? Ui.Btn(t.ActionLabel, () => t.Action?.Invoke()) : null)))).Also(s => s.Margin = default);
        }, seconds: 6));
        return f.Scroller(new Thickness(14, 10, 14, 2));
    }

    // MARK: Free Up Space

    readonly HashSet<string> shown = new();

    UIElement Space(CleanPage c)
    {
        var f = new Fill(8); var s = Vitals.Snap; var picked = Fmt.Gb(c.PickedBytes).Split(' ');
        f.Add(TitleRow(c.Headline, Button("Disk Map", () => c.Shell.Go("tool:diskmap"), false, "diskmap", false), Button(c.ButtonText, c.ClearPicked, true, null, false).Also(b => b.IsEnabled = c.CanClear)));
        if (c.Done() is FrameworkElement done) f.Add(done.Also(d => { d.Margin = default; TextElement_(d); }));
        var top = Cols(300 * Grow, -1); top.MinHeight = 176;
        var left = new Grid(); left.Children.Add(Words("Ticked", 16, FontWeights.Bold)); left.Children.Add(Value(picked[0], picked[^1], picked[0].Length > 4 ? 120 : 176).Also(v => { v.VerticalAlignment = VerticalAlignment.Bottom; v.Margin = new Thickness(0, 34, 0, 0); })); At(top, Plated(left, new Thickness(16, 12, 12, 10), new CornerRadius(6, 0, 0, 6)), 0);
        var fits = RigGame.Last is { bytes: > 1e9 } g ? (int)Math.Floor(s.DiskFree / g.bytes) : -1; var after = RigGame.Last is { bytes: > 1e9 } g2 ? (int)Math.Floor((s.DiskFree + c.Total) / g2.bytes) : -1;
        var right = new Grid(); right.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); right.RowDefinitions.Add(new RowDefinition()); right.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        right.Children.Add(Ui.Row(Words("Storage", 16, FontWeights.Bold), Words($"{Fmt.Gb(s.DiskFree)} free of {Fmt.Gb(s.DiskTotal)}", 11, ink: B(T.Dim)).Also(t => t.VerticalAlignment = VerticalAlignment.Center)));
        right.Children.Add(new Slots(s.DiskUsedFraction, Math.Clamp(fits, 0, 12), fits > 0 ? RigGame.Last!.Value.bytes / Math.Max(1, s.DiskTotal) : 0, 44) { Height = 44 }.Also(x => Grid.SetRow(x, 1)));
        var say = fits < 0 ? "Pale is what's used. Play a game with Triage open, and this shows how many more like it would fit." : $"Each outlined block is one game the size of {RigGame.Last!.Value.name}, {Fmt.Gb(RigGame.Last.Value.bytes).Replace(".0 ", " ")}. {(fits == 0 ? "There's no room for another." : $"There's room for {fits} more.")}{(after > fits ? $" Clear everything here, and {(after - fits == 1 ? "one more fits" : $"{after - fits} more fit")}." : "")}";
        right.Children.Add(Words(say, 13, wrap: true).Also(t => Grid.SetRow(t, 2))); At(top, Plated(right, new Thickness(16, 12, 16, 12), new CornerRadius(0, 6, 6, 0)).Also(p => p.Margin = new Thickness(2, 0, 0, 0)), 1); f.Add(top);
        var rows = new Deck(); var most = Math.Max(1, c.Groups.Select(t => t.Size).DefaultIfEmpty(1).Max()); foreach (var t in c.Groups) { rows.Add(SpaceRow(c, t, most)); if (shown.Contains(t.Id) && t.Parts.Count > 0) rows.Add(PartsOf(c, t)); }
        if (rows.Children.Count > 0) f.Add(rows.Round()); if (Slot("clean.done", c) is FrameworkElement extra) f.Add(extra);
        return f.Scroller(new Thickness(14, 10, 14, 2));
    }
    void TextElement_(FrameworkElement d) { if (d is Box { Child: Panel p }) Flip(p); }
    /// Words and icons drawn for a dark plate, on a pale one.
    void Flip(Panel p) { foreach (UIElement e in p.Children) { if (e is TextBlock t) t.Foreground = B((t.Foreground as SolidColorBrush)?.Color == T.Dim ? FlipDim : Dark); else if (e is KitIcon i) i.Foreground = B(Dark); else if (e is Panel q) Flip(q); else if (e is Press { Part: Part.Main or Part.Icon } b) b.Partial = true; } }

    FrameworkElement SpaceRow(CleanPage c, CleanTarget t, double most)
    {
        var on = c.IsTicked(t); var m = c.Measured(t); var g = Cols(40, 40, -1.05, -1.2, 150 * Grow, 34); g.MinHeight = 84 * Look.Density;
        void Mid(FrameworkElement e, int col) { e.VerticalAlignment = VerticalAlignment.Center; At(g, e, col); }
        Mid(Tick(on, c.IsPartly(t), 24, () => c.Toggle(t), t.Title).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left), 0); Mid(Icon(t.Symbol, 20, null).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left), 1);
        Mid(Ui.V(2, Words(t.Title, 16, FontWeights.Bold), Words(c.IsPartly(t) ? $"{c.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(c.Bytes(t))}" : t.Detail, 11, ink: B(T.Dim), wrap: true)).Also(v => { v.Margin = new Thickness(0, 8, 20, 8); v.ToolTip = CleanPage.Standing(t); }), 2);
        var bar = Cols(-Math.Max(0.01, t.Size / most), -Math.Max(0.0001, 1 - t.Size / most)); At(bar, on ? new Border { Height = 10, Background = B(Ink) } : new Border { Height = 10, BorderBrush = B(Rim), BorderThickness = new Thickness(1.5) }, 0); if (m) Mid(bar, 3);
        var size = Fmt.Gb(t.Size).Split(' '); Mid(!m ? Words("Counting", 13, ink: B(T.Dim)) : Value(size[0], size[^1], 44), 4); ((FrameworkElement)g.Children[^1]).HorizontalAlignment = HorizontalAlignment.Right;
        void Open() { if (!shown.Remove(t.Id)) shown.Add(t.Id); c.RenderKeepingScroll(); }
        if (t.Parts.Count > 0) Mid(Bare(shown.Contains(t.Id) ? "up" : "down", Open, shown.Contains(t.Id) ? "Hide what's in it" : "See what's in it", 9).Also(b => { b.Width = 28; b.HorizontalAlignment = HorizontalAlignment.Right; }), 5);
        var p = new Border { Uid = "plate", Child = g, Padding = new Thickness(14, 0, 14, 0), Background = B(on ? Raise : Plate), Cursor = Cursors.Hand }; p.MouseLeftButtonUp += (_, e) => { e.Handled = true; c.Toggle(t); };
        p.ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => c.Clear(t)), Shell.Menu("Look Again", c.Refresh) } }; if (t.Parts.Count > 0) p.ContextMenu.Items.Insert(0, Shell.Menu(shown.Contains(t.Id) ? "Hide What's in It" : "See What's in It", Open));
        return p;
    }
    FrameworkElement PartsOf(CleanPage c, CleanTarget t)
    {
        var v = new StackPanel { Margin = new Thickness(40, 6, 0, 10) };
        v.Children.Add(Ui.Row(Words($"{ToolPages.Plural(t.Parts.Count, "thing")}, biggest first", 11, ink: B(T.Dim)).Also(x => x.VerticalAlignment = VerticalAlignment.Center), Ui.H(4, Ui.Link("All", () => c.SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Ui.Link("None", () => c.SetParts(t, new())))));
        foreach (var part in t.Parts.Take(300))
        {
            var p = part; var row = Cols(38, 34, -1, 100 * Grow, 40); row.MinHeight = 38; void Mid(FrameworkElement e, int col, bool end = false) { e.VerticalAlignment = VerticalAlignment.Center; if (col != 2) e.HorizontalAlignment = end ? HorizontalAlignment.Right : HorizontalAlignment.Left; At(row, e, col); }
            Mid(Tick(c.PartPicked(t, p), false, 24, () => c.TogglePart(t, p), p.Name), 0); Mid(Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 20), 1); Mid(Words(p.Name).Also(x => x.ToolTip = p.Path), 2); Mid(Words(Fmt.Gb(p.Size), 13, FontWeights.SemiBold), 3, true); Mid(Bare("send", () => Platform.Reveal(p.Path), "Show in File Explorer", 11), 4, true); v.Children.Add(row);
        }
        if (t.Parts.Count > 300) v.Children.Add(Words($"And {t.Parts.Count - 300:N0} smaller things, {Fmt.Gb(t.Parts.Skip(300).Sum(x => x.Size))}.", 11, ink: B(T.Dim)));
        return Plated(v, new Thickness(14, 0, 14, 0));
    }

    // MARK: Apps

    public override FrameworkElement AppIcon(string? path, string name, double size)
    {
        if (Thumbs.Icon(path, size > 24 ? 48 : 32) is { } own) return new Image { Source = own, Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        var tone = new[] { C(0x3F6C7E), C(0x6D5BA8), C(0xB4683A), C(0x4F7F57), C(0x7A4A6B), C(0x3D7A6C) }[name.Aggregate(5, (n, c) => (n * 31 + c) % 9973) % 6];
        return new Border { Width = size, Height = size, CornerRadius = new CornerRadius(size * 0.15), Background = B(tone), VerticalAlignment = VerticalAlignment.Center, Child = new Figures(name.Length > 0 ? name[..1].ToUpperInvariant() : "?", size * 0.62, NumberFont, FontWeights.ExtraBold, B(T.Ink), 0.655) { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center } };
    }

    UIElement Apps(AppsPage a)
    {
        Live list = null!; var field = Ui.Field(a.Filter, "Find an app", 200); Aid.SetSign(field, "search"); field.TextChanged += (_, _) => { a.Filter = field.Text; list.Refresh(); };
        Press more = null!; more = new Press(Part.Other, Icon("more", 12, null), () => Nav.Open(more, a.More(() => list.Refresh())), "More") { Height = 36, ToolTip = "More" };
        list = new Live(() => new Adapt(n => AppRows(a, n), 940));
        var head = TitleRow(a.Sentence, field, Choice(new List<(string, string)> { ("cpu", "By processor"), ("memory", "By memory") }, a.SortedBy, a.SortBy), more); head.Margin = new Thickness(0, 0, 0, 8);
        return Ui.Scroller(new LeftColumn { Child = new StackPanel { MaxWidth = PageWidth, Margin = new Thickness(14, 10, 14, 14), Children = { head, list } } });
    }
    UIElement AppRows(AppsPage a, bool narrow)
    {
        double[] w = narrow ? new[] { 54, -1, 90 * Grow, 0.001, 0.001, 104 * Grow, 98 * Grow } : new[] { 54, -1.2, 90 * Grow, 178, -1, 104 * Grow, 98 * Grow }; var d = new Deck(); var all = a.Shown; var most = Math.Max(1.0, all.Select(x => (double)x.Memory).DefaultIfEmpty(1).Max()); var spent = HomePage.Day().Apps;
        FrameworkElement Head(string t, string key, bool right)
        {
            var on = a.SortedBy == key; var words = Ui.H(6, Ui.Lbl(t, 11, on ? FontWeights.Bold : FontWeights.Normal)); if (on) words.Children.Add(Icon("down", 9, null).Also(i => i.Width = i.Height = 12));
            return new Press(Part.Head, words, () => a.Sort(key), $"Sort by {t}") { On = on, HorizontalAlignment = right ? HorizontalAlignment.Right : HorizontalAlignment.Left, Height = 32 * Grow };
        }
        var h = Cols(w); At(h, Head("App", "name", false), 1); At(h, Head("Processor", "cpu", true), 2); if (!narrow) { At(h, Words("Last 90 seconds", 11, ink: B(T.Dim)).Also(t => { t.Margin = new Thickness(28, 0, 0, 0); t.VerticalAlignment = VerticalAlignment.Center; }), 3); At(h, Head("Memory", "memory", false).Also(x => x.Margin = new Thickness(18, 0, 0, 0)), 4); } else At(h, Head("Memory", "memory", true), 5); d.Add(Plated(h, new Thickness(14, 2, 14, 2)));
        foreach (var x in all)
        {
            var app = x; var sys = x.IsSystem; var g = Cols(w); g.MinHeight = 68 * Look.Density; void Mid(FrameworkElement e, int col, bool right = false) { e.VerticalAlignment = VerticalAlignment.Center; if (right) e.HorizontalAlignment = HorizontalAlignment.Right; At(g, e, col); }
            Mid(sys ? Icon("lock", 20, B(T.Dim)).Also(i => i.Margin = new Thickness(8, 0, 0, 0)) : AppIcon(x.ExePath, x.Name, 38), 0); g.Children[0].SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Left);
            var time = spent.FirstOrDefault(s => s.Name == x.Name); var sub = time != null ? $"{Fmt.Span(time.Secs)} in the last 24 hours" : ToolPages.Plural(x.Processes.Count, "process").Replace("processs", "processes");
            Mid(sys ? Words("Windows, and small things it runs", 13, ink: B(T.Dim)) : Ui.V(-1, Words(x.Name, 13, FontWeights.Bold), Words(sub, 11, ink: B(T.Dim))), 1); Mid(Big($"{x.Cpu:0}%", 34, sys ? B(T.Dim) : null), 2, true);
            if (!narrow) { if (!sys) Mid(Ui.Spark(x.History, Math.Max(20, x.History.DefaultIfEmpty(0).Max() * 1.2), "app", 30).Also(s => { s.HorizontalAlignment = HorizontalAlignment.Stretch; s.Margin = new Thickness(28, 0, 0, 0); }), 3); var bar = Cols(-Math.Max(0.004, x.Memory / most), -Math.Max(0.0001, 1 - x.Memory / most)); At(bar, new Border { Height = 10, Background = B(sys ? Empty_ : Ink) }, 0); bar.Margin = new Thickness(18, 0, 0, 0); Mid(bar, 4); }
            Mid(Words(Fmt.Ram(x.Memory), 16, FontWeights.Bold, sys ? B(T.Dim) : null), 5, true); if (!sys) Mid(new Press(Part.Other, Ui.Lbl("Quit", 13, FontWeights.SemiBold), () => a.Quit(app), $"Quit {x.Name}") { Height = 32 * Grow, Width = 84 * Grow, Padding = default }, 6, true);
            var row = Plated(new Press(Part.Line, g, () => a.Open(app), $"{x.Name}, {x.Cpu:0}% of the processor, {Fmt.Ram(x.Memory)}. {(a.IsOpen(x) ? "Hide" : "Show")} its processes"), default); row.ContextMenu = a.MenuFor(x); d.Add(row); if (!a.IsOpen(x)) continue;
            var v = new StackPanel { Margin = new Thickness(0, 6, 0, 8) };
            foreach (var p in x.Processes.OrderByDescending(p => p.Cpu).ThenByDescending(p => p.Memory).Take(60))
            {
                var proc = p; var r = Cols(w); r.MinHeight = 32; void M(FrameworkElement e, int col, bool right) { e.VerticalAlignment = VerticalAlignment.Center; if (right) e.HorizontalAlignment = HorizontalAlignment.Right; At(r, e, col); }
                M(Words($"{p.Name}, {p.Pid}", 11, ink: B(T.Dim)).Also(t => t.ToolTip = p.Path), 1, false); M(Words(Fmt.Pct(p.Cpu), 11, ink: B(T.Dim)), 2, true); M(Words(Fmt.Ram(p.Memory), 11, ink: B(T.Dim)), 5, true); if (!sys) M(Ui.Link("End", () => a.End(app, proc)).Also(l => l.Height = 28), 6, true); v.Children.Add(r);
            }
            d.Add(Plated(v, new Thickness(14, 0, 14, 0)));
        }
        return d.Round();
    }

    // MARK: Tools

    UIElement Hub(ToolsHub t)
    {
        Live grid = null!; var find = Ui.Field(t.Query, "Find a tool", 260); Aid.SetSign(find, "search"); find.TextChanged += (_, _) => { t.Query = find.Text; grid.Refresh(); };
        find.KeyDown += (_, e) => { if (e.Key == Key.Enter && t.Groups.FirstOrDefault().tools is { Count: > 0 } l) t.Open(l[0]); };
        grid = new Live(() => new Adapt(n => Columns(t, n), 1000), onTick: false) { VerticalContentAlignment = VerticalAlignment.Stretch }; var f = new Fill(8); f.Add(TitleRow("Tools", find)); f.Add(grid, 1); return f.Scroller(new Thickness(14, 10, 14, 2));
    }
    UIElement Columns(ToolsHub t, bool narrow)
    {
        var groups = t.Groups; if (groups.Count == 0) return Empty("tools", "No tool by that name", "Try what you want done: rename, space, internet.", null).Also(e => e.VerticalAlignment = VerticalAlignment.Top);
        string Now(ToolDef d) => d.Id switch { "clean" when Leftovers.Total is double b and > 5e8 => $"{Fmt.Gb(b)} could go", "tidy" when HomePage.OldDownloads is var (n, _) && n > 0 => ToolPages.Plural(n, "old file"), "overlay" when GameOverlay.On => "On now", "sensors" when Vitals.Degrees is double c => $"{c:0} °C", _ => d.Blurb };
        FrameworkElement Column((string group, List<ToolDef> tools) g)
        {
            var v = new StackPanel(); v.Children.Add(Words(g.group, 16, FontWeights.Bold).Also(x => { x.Margin = new Thickness(16, 12, 16, 8); AutomationProperties.SetHeadingLevel(x, AutomationHeadingLevel.Level2); }));
            foreach (var d in g.tools) v.Children.Add(new Border { BorderBrush = B(Seam), BorderThickness = new Thickness(0, 2, 0, 0), Child = Tile(d.Symbol, d.Title, Now(d), () => t.Open(d)).Also(x => x.ContextMenu = t.MenuFor(d)) }); return new Border { Background = B(Plate), Child = v };
        }
        return Across(groups.Select(Column).ToList(), narrow ? 2 : Math.Max(groups.Count, query(t) ? 4 : groups.Count));
        static bool query(ToolsHub t) => t.Query.Length > 0;
    }

    // MARK: Settings

    public override FrameworkElement Tabs(IReadOnlyList<NavItem> items, string now, Action<string> pick, UIElement body)
    {
        section = items.FirstOrDefault(i => i.Id == now)?.Title; var g = Cols(190 * Grow, -1); g.MaxWidth = PageWidth; var list = new StackPanel { Margin = new Thickness(0, 6, 0, 6) };
        foreach (var i in items) { var on = i.Id == now; list.Children.Add(new Press(Part.Nav, Ui.H(11, Icon(i.Icon, 15, null), Ui.Lbl(i.Title, 13, on ? FontWeights.Bold : FontWeights.Normal)), () => pick(i.Id), i.Title) { On = on, Height = 44 * Grow }); }
        KeyboardNavigation.SetDirectionalNavigation(list, KeyboardNavigationMode.Contained); At(g, new Box(Part.Side, Ui.Scroller(list)) { Padding = default }, 0);
        if (body is Panel { Children.Count: > 0 } p && p.Children[0] is FrameworkElement first) first.Margin = default;
        At(g, new RoundClip(6, Ui.Scroller(new Border { Child = body, Padding = new Thickness(0, 0, 0, 12) })) { Margin = new Thickness(8, 0, 0, 0) }, 1); return new LeftColumn { Child = g };
    }

    public override UIElement? Slot(string where, PageBase? page) => where != "appearance" ? base.Slot(where, page) : Ui.V(0, Section("Your light", "One color, picked by you. It marks the heart, and where you are.", LightPicker()),
        Section("", null, Rows(new UIElement?[] { Setting("Button hints", "What the bottom line of the window shows. A controller works everywhere in Triage: move with the pad, open with the south button.", Choice(new List<(string, string)> { ("last", "What I used last"), ("pad", "Controller"), ("keys", "Keyboard") }, Store.Str("rig.hints") ?? "last", v => { Store.Set("rig.hints", v); if (v != "last") RigShell.Used(v); Look.Reload(); })) })));

    UIElement LightPicker()
    {
        var now = Store.Str("rig.light") ?? "FFC04A"; void Pick(string v) { Store.Set("rig.light", v); Look.Reload(); }
        var row = new System.Windows.Controls.Primitives.UniformGrid { Rows = 1, Margin = new Thickness(0, 12, 0, 0) };
        void Swatch(string name, Brush? fill, bool on, Action act, string? icon = null)
        {
            var chip = new Border { Width = 58, Height = 44, CornerRadius = new CornerRadius(5), Background = fill, BorderBrush = fill == null ? B(Rim) : null, BorderThickness = new Thickness(fill == null ? 2 : 0), Child = on ? Icon("check", 22, B(fill == null ? T.Ink : Dark)) : icon != null ? Icon(icon, 16, null) : null };
            var ring = new Border { Child = chip, BorderThickness = new Thickness(3), BorderBrush = on ? B(T.Accent) : Brushes.Transparent, CornerRadius = new CornerRadius(10), Padding = new Thickness(3), HorizontalAlignment = HorizontalAlignment.Center };
            row.Children.Add(new Press(Part.Act, Ui.V(3, ring, Words(name, 11, on ? FontWeights.Bold : FontWeights.Normal, on ? null : B(T.Dim)).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center)), act, $"{name}{(on ? ", on now" : "")}"));
        }
        foreach (var (name, c) in Lights) { var hex = $"{c.R:X2}{c.G:X2}{c.B:X2}"; Swatch(name, B(c), now == hex, () => Pick(hex)); }
        var own = now != "windows" && Lights.All(l => $"{l.color.R:X2}{l.color.G:X2}{l.color.B:X2}" != now); Swatch("Your own", own ? B(T.Accent) : null, own, () => { if (Ask.Text("Your own light", "A color, as six letters and numbers (FF8800 is orange)", own ? now : "", "Use It")?.Trim().TrimStart('#').ToUpperInvariant() is { Length: 6 } v && Kit.Hex("#" + v) != null) Pick(v); }, "add");
        return Ui.V(0, Ui.Row(Words("Where it comes from", 13, FontWeights.Bold).Also(t => t.VerticalAlignment = VerticalAlignment.Center), Choice(new List<(bool, string)> { (false, "I pick it"), (true, "Same as Windows") }, now == "windows", w => Pick(w ? "windows" : "FFC04A"))), new Desk { Height = 150, Margin = new Thickness(0, 12, 0, 0) }, row);
    }

    /// The player's own desk: keyboard, mouse, and case, in the light they picked.
    sealed class Desk : FrameworkElement
    {
        protected override void OnRender(DrawingContext dc)
        {
            if (On is not { } s) return; var lit = s.T.Accent; var k = ActualHeight / 172; dc.PushTransform(new TranslateTransform((ActualWidth - 752 * k) / 2, 0)); dc.PushTransform(new ScaleTransform(k, k)); Color black = C(0x191C1F), gray = C(0x8C9499);
            Fill(dc, new Rect(8, 8, 444, 144), s.Raise, radius: 8); Fill(dc, new Rect(8, 150, 444, 7), lit, radius: 3.5);
            var rows = new[] { Enumerable.Repeat(1.0, 14).Append(1.6), Enumerable.Repeat(1.0, 12).Prepend(1.5).Append(2.1), Enumerable.Repeat(1.0, 11).Prepend(1.8).Append(2.9), Enumerable.Repeat(1.0, 10).Prepend(2.4).Append(3.4), new[] { 1.5, 1.2, 1.2, 6.4, 1.2, 1.2, 1.5, 1.4 } }; var y = 20.0;
            foreach (var (row, r) in rows.Select((x, i) => (x.ToList(), i)))
            {
                var x = 20.0; var unit = (420 - 5.0 * (row.Count - 1)) / row.Sum();
                for (var c = 0; c < row.Count; c++) { var w = unit * row[c]; var hot = (r, c) is (1, 2) or (2, 1) or (2, 2) or (2, 3); Fill(dc, new Rect(x, y, w, 20), hot ? lit : black, hot ? lit : Tokens.Blend(black, lit, 0.75), 3, 1.5); x += w + 5; }
                y += 25;
            }
            Fill(dc, new Rect(490, 30, 60, 104), s.Raise, radius: 30); dc.DrawLine(P(black, 2), new Point(520, 30), new Point(520, 66)); Fill(dc, new Rect(516, 42, 8, 18), lit, radius: 4); var round = new Pen(B(lit), 4) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }; dc.DrawGeometry(null, round, Geometry.Parse("M494 104a26 26 0 0 0 52 0"));
            Fill(dc, new Rect(610, 2, 134, 162), s.Raise, radius: 8); Fill(dc, new Rect(636, 12, 82, 142), C(0x22262A), radius: 5);
            foreach (var cy in new[] { 48.0, 114 })
            {
                dc.DrawEllipse(B(black), P(lit, 5), new Point(677, cy), 25, 25); var blade = new Pen(B(gray), 5) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
                for (var a = 0; a < 360; a += 60) { dc.PushTransform(new RotateTransform(a, 677, cy)); dc.DrawGeometry(null, blade, Geometry.Parse(FormattableString.Invariant($"M677 {cy}q5 -13 -3 -19"))); dc.Pop(); } dc.DrawEllipse(B(gray), null, new Point(677, cy), 5, 5);
            }
            dc.DrawLine(new Pen(B(lit), 5) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, new Point(622, 16), new Point(622, 150)); dc.DrawEllipse(B(lit), null, new Point(731, 20), 4, 4); dc.DrawLine(new Pen(B(black), 4) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, new Point(731, 34), new Point(731, 62)); dc.Pop(); dc.Pop();
        }
    }

    // MARK: Files

    public override bool OwnsFiles => true;
    public override bool FilesSays => false;
    public override FrameworkElement PaneHead(string title, UIElement path, UIElement nav, UIElement tools, bool two, bool active)
    {
        // the arrows are bare; the rest are buttons, and the two that aren't obvious say what they are when there's room
        if (tools is Panel all) foreach (var b in all.Children.OfType<Press>()) b.Partial = false;
        if (nav is Panel np) foreach (var b in np.Children.OfType<Press>()) b.Partial = true;
        var named = new List<(Press b, FrameworkElement icon, string word)>(); if (tools is Panel tp) foreach (var b in tp.Children.OfType<Press>()) { var word = b.ToolTip as string is { } s ? s.StartsWith("New folder") ? "New Folder" : s == "Two panes" ? "Two panes" : null : null; if (word != null && b.Content is FrameworkElement i) named.Add((b, i, word)); }
        var t = Words(title, two ? 16 : 28, FontWeights.Bold, two && !active ? B(T.Dim) : null); t.VerticalAlignment = VerticalAlignment.Center; AutomationProperties.SetHeadingLevel(t, AutomationHeadingLevel.Level1); ((FrameworkElement)path).VerticalAlignment = VerticalAlignment.Center;
        if (two) return Ui.V(4, Ui.H(6, nav, t), tools).Also(v => v.Margin = new Thickness(12, 6, 12, 6));
        var d = new DockPanel { Height = 42 * Grow }; ((FrameworkElement)tools).VerticalAlignment = VerticalAlignment.Center; ((FrameworkElement)tools).Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(tools, Dock.Right); d.Children.Add(tools); DockPanel.SetDock(nav, Dock.Left); d.Children.Add(nav); t.Margin = new Thickness(8, 0, 14, 0); DockPanel.SetDock(t, Dock.Left); d.Children.Add(t); d.Children.Add(path);
        var roomy = false; d.SizeChanged += (_, e) =>
        {
            var now = e.NewSize.Width > 1080 * Grow; if (now == roomy) return; roomy = now;
            foreach (var (b, i, w) in named) { b.Content = null; if (i.Parent is Panel was) was.Children.Remove(i); b.Content = now ? Ui.H(9, i, Ui.Lbl(w, 13, FontWeights.SemiBold)) : i; b.Width = now ? double.NaN : 36; b.Padding = now ? new Thickness(12, 0, 12, 0) : default; }
        };
        return d;
    }

    public override FrameworkElement? FilesLayout(FilesSpec f)
    {
        var two = f.Panes.Count > 1; var g = new Grid { Margin = new Thickness(14, 10, 14, 2) }; g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); g.RowDefinitions.Add(new RowDefinition()); if (!two) { f.Panes[0].head.Margin = new Thickness(0, 0, 0, 8); g.Children.Add(f.Panes[0].head); }
        var deck = Cols(182 * Grow, -1, 0); if (f.Places is ScrollViewer { Content: StackPanel list }) Quiet(list); if (f.Places != null) At(deck, new Border { Background = B(Plate), Child = f.Places }, 0);
        var middle = new Grid(); for (var i = 0; i < f.Panes.Count; i++)
        {
            middle.ColumnDefinitions.Add(new ColumnDefinition()); var (head, body) = f.Panes[i]; var d = new DockPanel(); if (two) { DockPanel.SetDock(head, Dock.Top); d.Children.Add(head); } d.Children.Add(body); At(middle, new Border { Background = B(Plate), Child = d, Margin = new Thickness(2, 0, 0, 0) }, i);
        }
        At(deck, middle, 1); if (f.Preview is { } p)
        {
            p.Width = 316 * Math.Min(1.15, Grow); p.Background = B(Plate); p.Margin = new Thickness(2, 0, 0, 0); At(deck, p, 2);
            void Fit() { var narrow = deck.ActualWidth is > 0 and < 1010; Grid.SetColumn(p, narrow ? 1 : 2); p.HorizontalAlignment = HorizontalAlignment.Right; p.Visibility = two && deck.ActualWidth < 1300 * Grow || narrow && !f.Picked() ? Visibility.Collapsed : Visibility.Visible; } f.Refit = Fit; deck.SizeChanged += (_, _) => Fit(); Fit();
        }
        var clip = new RoundClip(6, deck); Grid.SetRow(clip, 1); g.Children.Add(clip); return g;
    }

    /// The folders, with a seam where the groups part instead of a name over each, and how much is free in the tooltip.
    static void Quiet(StackPanel list)
    {
        list.Margin = new Thickness(0, 6, 0, 6);
        for (var i = 0; i < list.Children.Count; i++)
        {
            if (list.Children[i] is TextBlock) { list.Children.RemoveAt(i); list.Children.Insert(i, new Border { Height = 2, Background = Look.Bg, Margin = new Thickness(0, 4, 0, 4) }); }
            else if (list.Children[i] is Press { Content: DockPanel { Children.Count: > 1 } row } p && row.Children[0] is TextBlock note) { p.ToolTip = note.Text; note.Visibility = Visibility.Collapsed; }
        }
    }

    public override FrameworkElement? FilePreview(PreviewSpec p)
    {
        var d = new DockPanel { LastChildFill = false }; void Top(FrameworkElement e) { DockPanel.SetDock(e, Dock.Top); d.Children.Add(e); }
        if (p.Picture is Border { Child: KitIcon } pic) pic.Child = Kit.Name("folder") is { } && p.Item.Dir ? Icon("folder", 72, null) : ((KitIcon)FileIcon(p.Item.Path, p.Item.Kind, false, 72)).Also(i => i.Foreground = B(T.Ink));
        Top(new Border { Height = 128, Background = B(Raise), Child = p.Picture, Padding = new Thickness(0, 6, 0, 6) }); var size = Fmt.Bytes(p.Item.Size).Split(' ');
        Top(Words(p.Item.Name, 16, FontWeights.Bold, wrap: true).Also(t => { t.Margin = new Thickness(16, 14, 16, 8); t.MaxHeight = 72; }));
        var when = Words($"Changed {FilesPage.Short(p.Item.Modified)}", 11, ink: B(T.Dim)); when.VerticalAlignment = VerticalAlignment.Bottom; Top(Ui.Row(p.Item.Dir ? Words(p.Item.Size > 0 ? Fmt.Bytes(p.Item.Size) : "Folder", 16, FontWeights.Bold) : Value(size[0], size[^1], 48), when).Also(r => r.Margin = new Thickness(16, 0, 16, 16)));
        Top(new Box(Part.Well, Ui.V(2, Words("Can I delete this?", 13, FontWeights.Bold), Words(p.Verdict, 13, wrap: true))) { Margin = new Thickness(16, 0, 16, 0) });
        FrameworkElement B2(string t, Action act, bool main = false, string? icon = null) { var b = Button(t, act, main, icon, false); b.HorizontalAlignment = HorizontalAlignment.Stretch; return b; }
        var g = Cols(-1, 8, -1); g.Margin = new Thickness(16, 14, 16, 16); foreach (var _ in new int[3]) g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(44 * Grow) }); FrameworkElement more = null!; more = B2("More", () => Nav.Open(more, p.Menu()), false, "more");
        At(g, B2("Open", p.Open, true), 0); At(g, B2("Rename", p.Rename), 2); At(g, B2("Copy", p.Copy), 0, 1); At(g, more, 2, 1); if (p.Level != "Don't touch") { var bin = At(g, B2("Move to Recycle Bin", p.Trash, false, "trash"), 0, 2); Grid.SetColumnSpan(bin, 3); }
        DockPanel.SetDock(g, Dock.Bottom); d.Children.Add(g); return d;
    }
}
