using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

/// Home: greeting, one calm suggestion line, Heart / Storage / Memory, At a glance, Jump to. Same as the Mac's WorkbenchHome.
public sealed class HomePage : PageBase
{
    List<Suggestion> tips = new();
    DateTime tipsChangedAt = DateTime.MinValue;
    readonly DispatcherTimer tipClock = new() { Interval = TimeSpan.FromSeconds(5) };
    Border? tipHost;

    public HomePage(Shell s) : base(s)
    {
        tipClock.Tick += (_, _) => RefreshTips();
        Loaded += (_, _) => { RefreshTips(true); tipClock.Start(); };
        Unloaded += (_, _) => tipClock.Stop();
    }

    static string Greeting
    {
        get
        {
            var h = DateTime.Now.Hour;
            var part = h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening";
            var first = TriageApplication.Current?.ShotsDir != null ? "Alex" : Platform.FullUserName.Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? Platform.UserName;
            return $"{part}, {first}";
        }
    }

    /// First-run cards: what works now, and the one extra worth setting up. Each can be closed for good.
    UIElement? Nudges()
    {
        if (TriageApplication.Current?.ShotsDir != null) return null;     // not in the website pictures
        var welcome = !Store.Bool("home.welcomeDone");
        var claude = Triage.Remote.AiConnect.Found().FirstOrDefault(t => t.Id == "claude");
        var aiDone = claude != null && Triage.Remote.AiConnect.IsConnected(claude) && Triage.Remote.RemoteServer.Shared.Devices.Count > 0;
        var ai = !Store.Bool("home.aiCardDone") && !aiDone;
        var phone = GetPhone.ShowOnHome();
        if (!welcome && !ai && !phone) return null;
        var cards = new List<UIElement>();
        if (welcome) cards.Add(Nudge("heart.fill", "Triage works now. Turn on extras when you need them.",
            $"Your {Phone.Word}, AI alerts, and opening at sign-in are in Settings whenever you want them. Nothing to set up before you start.",
            "See Settings", () => Shell.Go("settings"), () => { Store.Set("home.welcomeDone", true); Render(); }));
        if (ai) cards.Add(Nudge("iphone", "Get a tap on your phone when Claude Code needs you",
            $"Permission prompts and questions buzz your {Phone.Word} once you've stepped away from this PC.",
            "Set it up", () => AiSetup.Show(Shell), () => { Store.Set("home.aiCardDone", true); Render(); }));
        var grid = cards.Count == 0 ? null : Ui.Grid(300, 14, cards.ToArray()).Also(g => { g.Margin = new Thickness(0, 14, 0, 0); g.MaxWidth = 900; g.HorizontalAlignment = HorizontalAlignment.Left; });
        if (!phone) return grid;
        var card = GetPhone.Card(() => { Store.Set("getPhone.dismissed", true); Render(); }).Also(c => { c.Margin = new Thickness(0, 14, 0, 0); c.MaxWidth = 900; c.HorizontalAlignment = HorizontalAlignment.Left; });
        return grid == null ? (UIElement)card : Ui.V(0, grid, card);
    }

    /// 30, 7 and 1 days before a key's updates run out: a card until it's closed (RenewReminder).
    UIElement? RenewCard()
    {
        if (TriageApplication.Current?.ShotsDir != null) return null;
        var l = License.Shared;
        if (l.ReminderBanner == null || l.UpdatesDaysLeft is not int d) return null;
        var card = Nudge("clock", RenewReminder.Title(d), RenewReminder.Detail(Flavor.IsStore), "Get Updates Forever",
            () => { try { Platform.Open(l.RenewLink); } catch { } }, () => { l.DismissReminder(); Render(); });
        return Ui.Grid(300, 14, new[] { card }).Also(g => { g.Margin = new Thickness(0, 14, 0, 0); g.MaxWidth = 900; g.HorizontalAlignment = HorizontalAlignment.Left; });
    }

    UIElement Nudge(string symbol, string title, string detail, string button, Action go, Action close)
    {
        var body = Ui.V(6, Ui.T(title, 13, FontWeights.SemiBold, wrap: true), Ui.T(detail, 12, color: Look.Secondary, wrap: true),
            Ui.Btn(button, go, small: true).Also(b => b.HorizontalAlignment = HorizontalAlignment.Left));
        var row = new DockPanel();
        var x = Ui.IconBtn("xmark", close, "Hide this", 10);
        x.VerticalAlignment = VerticalAlignment.Top;
        DockPanel.SetDock(x, Dock.Right);
        row.Children.Add(x);
        var icon = Ui.Icon(symbol, 18, Look.Accent).Also(i => { i.Width = 24; i.VerticalAlignment = VerticalAlignment.Top; i.Margin = new Thickness(0, 0, 12, 0); });
        DockPanel.SetDock(icon, Dock.Left);
        row.Children.Add(icon);
        row.Children.Add(body);
        return Ui.Card(row, 14);
    }

    /// The line changes only when the advice changed AND the last change was 30 s ago, so the page never twitches.
    void RefreshTips(bool force = false)
    {
        var h = Vitals.Heart;
        if (h == null) return;
        var next = Coach.Suggestions(h, Vitals.Snap, Vitals.Apps, Shell).Take(6).ToList();
        if (next.Select(x => x.Id).SequenceEqual(tips.Select(x => x.Id))) return;
        if (!force && (DateTime.Now - tipsChangedAt).TotalSeconds < 30) return;
        tips = next;
        tipsChangedAt = DateTime.Now;
        if (tipHost != null) tipHost.Child = TipLine();
    }

    UIElement TipLine()
    {
        UIElement left, right;
        if (tips.FirstOrDefault() is { } t)
        {
            // the detail gives way to the buttons ("…") instead of running under them
            var line = new DockPanel();
            var head = Ui.H(10, Ui.Icon(t.Symbol, 13, Look.Accent).Also(i => i.Width = 18), Ui.T(t.Title, 13, FontWeights.SemiBold)).Also(h => h.Margin = new Thickness(0, 0, 10, 0));
            DockPanel.SetDock(head, Dock.Left);
            line.Children.Add(head);
            line.Children.Add(Ui.T(t.Detail, 12, color: Look.Secondary).Also(x => { x.TextTrimming = TextTrimming.CharacterEllipsis; x.TextWrapping = TextWrapping.NoWrap; x.VerticalAlignment = VerticalAlignment.Center; x.Margin = new Thickness(0, 0, 10, 0); }));
            left = line;
            var r = Ui.H(8);
            if (t.ActionLabel != null) r.Children.Add(Ui.Btn(t.ActionLabel, () => t.Action?.Invoke(), small: true));
            if (tips.Count > 1)
            {
                var more = Ui.Btn($"+{tips.Count - 1} more", () => { }, small: true);
                var m = new ContextMenu();
                foreach (var o in tips.Skip(1))
                    m.Items.Add(Shell.Menu(o.ActionLabel != null ? $"{o.Title} · {o.ActionLabel}" : o.Title, () => { if (o.Action != null) o.Action(); else Shell.Go("heart"); }));
                m.Items.Add(new Separator());
                m.Items.Add(Shell.Menu("Open Heart", () => Shell.Go("heart")));
                more.Click += (_, _) => { m.PlacementTarget = more; m.IsOpen = true; };
                r.Children.Add(more);
            }
            right = r;
        }
        else
        {
            left = Ui.H(10, Ui.Icon("checkmark.circle", 13, Look.Good).Also(i => i.Width = 18), Ui.T("Nothing to fix right now", 13, color: Look.Secondary));
            right = new Border();
        }
        var row = Ui.Row(left, right);
        row.VerticalAlignment = VerticalAlignment.Center;
        return row;
    }

    protected override UIElement Build()
    {
        var col = new StackPanel { MaxWidth = 1400 };
        col.Children.Add(new Live(() =>
        {
            var heart = Vitals.Heart;
            return Ui.V(6,
                Ui.T(DateTime.Now.ToString("dddd, MMMM d", CultureInfo.CurrentCulture), 13, color: Look.Secondary),
                Ui.T(Greeting, 30, FontWeights.Bold),
                Ui.T(heart == null ? " " : heart.Stress >= 0.65 ? $"Your PC is {heart.Status.ToLowerInvariant()}. {heart.Diagnosis}" : "Your PC is running easy." + (tips.Count == 0 ? " Nothing needs you right now." : ""), 14, color: Look.Secondary, wrap: true));
        }, seconds: 10));

        tipHost = Ui.Card(TipLine(), 0);
        tipHost.Padding = new Thickness(12, 0, 12, 0);
        tipHost.Height = 36;
        tipHost.MaxWidth = 900;
        tipHost.HorizontalAlignment = HorizontalAlignment.Left;
        tipHost.CornerRadius = new CornerRadius(Math.Min(10, Look.Radius));
        tipHost.Margin = new Thickness(0, 22, 0, 0);
        col.Children.Add(tipHost);
        if (RenewCard() is { } renew) col.Children.Add(renew);
        if (Nudges() is { } nudges) col.Children.Add(nudges);

        // The three big cards
        var heartPulse = new PulseLine(Vitals.Bpm, Vitals.HeartColor) { Height = 30 };
        var big = new List<(string id, UIElement el)>
        {
            ("heart", new Live(() =>
            {
                var c = Vitals.HeartColor; heartPulse.Bpm = Vitals.Bpm; heartPulse.Color = c;
                if (heartPulse.Parent is Panel p) p.Children.Remove(heartPulse);
                return BigCard("HEART", $"{Math.Round(Vitals.Bpm)} bpm", Look.B(c), Vitals.Heart?.Status ?? "", (Vitals.Heart?.Stress ?? 0) >= 0.45 ? "See why" : "Open", () => Shell.Go("heart"), heartPulse);
            })),
            ("storage", new Live(() =>
            {
                var s = Vitals.Snap;
                var total = Math.Max(s.DiskTotal, 1); var low = (double)s.DiskFree / total < 0.12;
                return BigCard("STORAGE", Fmt.Bytes(s.DiskFree), low ? Look.Heat : Look.Good, $"free of {Fmt.Bytes(total)}", "Free up space", () => Shell.Go("clean"),
                    Ui.Bar(1 - (double)s.DiskFree / total, low ? Look.Heat : Look.Accent, 8).Also(b => b.SetValue(FrameworkElement.MarginProperty, new Thickness(0, 11, 0, 11))));     // as tall as the graphs beside it
            }, seconds: 10)),
            ("memory", new Live(() =>
            {
                var s = Vitals.Snap;
                return BigCard("MEMORY", Fmt.Mem(s.MemUsed), s.MemFraction > 0.85 ? Look.Warn : Look.Mem, $"of {Fmt.Mem(s.MemTotal)} · page file {Fmt.Mem(s.SwapUsed)}", "See apps", () => Shell.Go("apps"),
                    new Sparkline(Vitals.Mem, 100, Look.C(Look.Theme.Mem)) { Height = 30 });
            })),
        };
        // Settings › Appearance › Show on Home
        var cards = Ui.Grid(240, 14, big.Where(x => Shown("home." + x.id)).Select(x => x.el).ToArray());
        cards.Margin = new Thickness(0, 22, 0, 0);
        col.Children.Add(cards);

        if (Shown("home.glance"))
        {
            col.Children.Add(Ui.Caps("At a glance").Also(t => t.Margin = new Thickness(0, 22, 0, 10)));
            col.Children.Add(new Live(Glance, seconds: 15));
        }
        if (Shown("home.jump"))
        {
            col.Children.Add(Ui.Caps("Jump to").Also(t => t.Margin = new Thickness(0, 22, 0, 8)));
            col.Children.Add(Jump());
        }
        return Ui.Scroll(col);
    }

    /// Settings › Appearance › Show and hide: ids that are hidden, comma-separated.
    public static bool Shown(string id) => !(Store.Str("custom.hidden") ?? "").Split(',').Contains(id);

    static UIElement BigCard(string title, string value, Brush color, string note, string cta, Action go, UIElement extra)
    {
        var top = Ui.Row(Ui.Caps(title), Ui.T(cta + " →", 12, FontWeights.SemiBold, Look.Accent));
        var v = Ui.V(8, top, Ui.T(value, 28, FontWeights.Bold, color), extra, Ui.T(note, 12, color: Look.Secondary));
        var c = Ui.Card(v, 16);
        c.Hand(go);
        return c;
    }

    // MARK: At a glance (same six tiles as the Mac)

    UIElement Glance()
    {
        // charts first, in tall tiles; the short facts after them in shorter ones, so no tile sits half empty
        List<UIElement> tiles = new(), facts = new();
        if (Shown("home.screentime")) tiles.Add(ScreenTime());
        if (Shown("home.heartday")) tiles.Add(HeartDay());
        if (Shown("home.hungry")) facts.Add(Hungriest());
        if (Shown("home.computer")) facts.Add(YourPC());
        if (Shown("home.uptime")) facts.Add(UpTime());
        if (Shown("home.battery") && Vitals.Snap.Battery is { } b && (b.Cycles != null || b.Health != null)) facts.Add(Battery(b));
        return Ui.V(14, new UniformGridAuto(300, 14, tiles, fill: true), Ui.Grid(300, 14, facts));
    }

    UIElement ScreenTime()
    {
        var t = AppTime.Shared;
        var today = t.Today;
        var top = t.Top(today, 3);
        var total = today?.Seconds.Values.Sum() ?? 0;
        var maxSecs = Math.Max(top.FirstOrDefault()?.Secs ?? 1, 1);
        var tint = Look.Own(0x7C5CFF, Look.Theme.Mem);
        var v = Ui.V(8, Ui.T(total < 60 ? "Just started" : Fmt.Span(total), 28, FontWeights.Bold));
        if (top.Count == 0) v.Children.Add(Ui.T("Counting the apps you use from now on. Check back in a bit.", 12, color: Look.Secondary, wrap: true));
        foreach (var a in top)
        {
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(26) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(96) });
            g.ColumnDefinitions.Add(new ColumnDefinition());
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(56) });
            g.Children.Add(new System.Windows.Controls.Image { Source = Thumbs.Icon(a.Id, 32), Width = 18, Height = 18 });
            var name = Ui.T(a.Name, 12); Grid.SetColumn(name, 1); g.Children.Add(name);
            var bar = new Border
            {
                Height = 8, CornerRadius = new CornerRadius(4), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center,
                Background = new LinearGradientBrush(tint, Color.FromArgb(115, tint.R, tint.G, tint.B), 0),
            };
            var secs = a.Secs;
            g.SizeChanged += (_, _) => bar.Width = Math.Max(6, g.ColumnDefinitions[2].ActualWidth * secs / maxSecs);
            Grid.SetColumn(bar, 2); g.Children.Add(bar);
            var span = Ui.T(Fmt.Span(a.Secs), 11, color: Look.Secondary, mono: true).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right);
            Grid.SetColumn(span, 3); g.Children.Add(span);
            v.Children.Add(g);
        }
        var week = t.Week;
        if (week.Any(d => d.secs > 0)) v.Children.Add(new Bars(week.Select(d => (d.label, d.secs / 3600)).ToList(), tint) { Height = 54 });
        return Tile.Make("SCREEN TIME TODAY", "clock", tint, v);
    }

    UIElement HeartDay()
    {
        var since = Time.Now - 86_400;
        var pts = HealthLog.Shared.Samples.Where(s => s.T >= since).ToList();
        var color = Vitals.HeartColor;
        var avg = pts.Count == 0 ? Vitals.Bpm : pts.Average(p => p.Bpm);
        var peak = pts.OrderByDescending(p => p.Bpm).FirstOrDefault();
        var calm = pts.Count == 0 ? 0 : (double)pts.Count(p => p.Bpm < 80) / pts.Count;
        var v = Ui.V(8, Ui.H(6, Ui.T($"{Math.Round(avg)}", 28, FontWeights.Bold), Ui.T("bpm average", 12, color: Look.Secondary).Also(x => x.VerticalAlignment = VerticalAlignment.Bottom)));
        if (pts.Count > 2)
            v.Children.Add(new Area(pts.Select(p => (p.T, p.Bpm)).ToList(), color)
            {
                Height = 70,
                XLabels = Enumerable.Range(0, 5).Select(i => DateTimeOffset.FromUnixTimeSeconds((long)(pts[0].T + (pts[^1].T - pts[0].T) * i / 4)).LocalDateTime.ToString("htt", CultureInfo.InvariantCulture).ToLowerInvariant()).ToArray(),
            });
        else v.Children.Add(new PulseLine(Vitals.Bpm, color) { Height = 40 });
        var stats = Ui.H(14, Stat("Calm", $"{(int)(calm * 100)}%"));
        if (peak != null) stats.Children.Add(Stat("Peak", $"{(int)peak.Bpm} at {DateTimeOffset.FromUnixTimeSeconds((long)peak.T).LocalDateTime:t}"));
        v.Children.Add(stats);
        return Tile.Make("HEART, LAST 24 HOURS", "waveform.path.ecg", color, v, () => Shell.Go("heart"));
    }

    UIElement UpTime()
    {
        var up = Platform.Uptime;
        var beats = (long)(up / 60 * Math.Max(Vitals.Bpm, 40));
        var days = up / 86_400;
        var tint = Look.C(days > 7 ? Look.Theme.Heat : Look.Theme.Good);
        var ring = new Grid { Width = 58, Height = 58 };
        ring.Children.Add(new Ring(days / 14, tint));
        ring.Children.Add(Ui.Icon("power", 16, Look.B(tint)));
        var boot = DateTimeOffset.FromUnixTimeSeconds((long)Platform.BootTime).LocalDateTime;
        var v = Ui.V(8,
            Ui.H(16, ring, Ui.V(2, Ui.T(Fmt.Span(up), 28, FontWeights.Bold), Ui.T($"since {boot:MMM d, h:mm tt}", 12, color: Look.Secondary))),
            Ui.T($"≈ {beats:N0} heartbeats since then", 12, FontWeights.Medium, Look.B(tint)),
            Ui.T(days > 7 ? "A restart would clear out the page file and stuck background work." : "Fresh enough. No restart needed.", 11, color: Look.Secondary, wrap: true));
        return Tile.Make("UP AND RUNNING", "power", tint, v, height: Tile.Short);
    }

    UIElement YourPC()
    {
        var tint = Look.Own(0x2FA8FF, Look.Theme.Cpu);
        var s = Vitals.Snap;
        var v = Ui.V(6);
        if (Platform.SetupDate is double d)
        {
            var set = DateTimeOffset.FromUnixTimeSeconds((long)d).LocalDateTime;
            v.Children.Add(Ui.H(6, Ui.T(Age(set), 28, FontWeights.Bold), Ui.T("old", 12, color: Look.Secondary).Also(x => x.VerticalAlignment = VerticalAlignment.Bottom)));
            v.Children.Add(Ui.T($"Set up {set:MMMM d, yyyy}", 12, color: Look.Secondary));
        }
        else v.Children.Add(Ui.T(Platform.Model, 22, FontWeights.Bold));
        v.Children.Add(Fact("cpu", Platform.Chip));
        v.Children.Add(Fact("memorychip", $"{Fmt.Mem(s.MemTotal)} memory · {Environment.ProcessorCount} cores"));
        v.Children.Add(Fact("internaldrive", $"{Fmt.Bytes(s.DiskTotal)} disk · {(int)(s.DiskUsedFraction * 100)}% used"));
        v.Children.Add(Fact("pc", $"{Platform.OSName} · {Platform.Model}"));
        return Tile.Make("YOUR PC", "pc", tint, v, height: Tile.Short);
    }

    static string Age(DateTime since)
    {
        var months = (DateTime.Now.Year - since.Year) * 12 + DateTime.Now.Month - since.Month;
        if (months < 1) return $"{Math.Max(1, (DateTime.Now - since).Days)} days";
        if (months < 24) return $"{months} month{(months == 1 ? "" : "s")}";
        var y = months / 12; var m = months % 12;
        return m >= 6 ? $"{y}½ years" : $"{y} years";
    }

    UIElement Hungriest()
    {
        var since = Time.Now - 7 * 86_400;
        var counts = new Dictionary<string, int>();
        int system = 0, all = 0;
        foreach (var s in HealthLog.Shared.Samples.Where(s => s.T >= since))
        {
            if (string.IsNullOrEmpty(s.Top)) continue;
            all++;
            if (WinFacts.IsSystem(s.Top) || s.Top == "Windows") system++;
            else { var n = s.Top == "VitalOS" ? "Triage" : s.Top; counts[n] = counts.GetValueOrDefault(n) + 1; }
        }
        var ranked = counts.OrderByDescending(k => k.Value).Take(3).ToList();
        var total = Math.Max(all, 1);
        var tint = Look.C(Look.Theme.Heat);
        var apps = Vitals.Apps;
        ImageSource? IconOf(string name) => Thumbs.Icon(apps.FirstOrDefault(a => a.Name == name)?.ExePath, 48);
        var v = Ui.V(6);
        if (ranked.Count > 0)
        {
            var f = ranked[0];
            v.Children.Add(Ui.H(10, new System.Windows.Controls.Image { Source = IconOf(f.Key), Width = 34, Height = 34 },
                Ui.V(0, Ui.T(f.Key, 20, FontWeights.Bold), Ui.T($"busiest app {f.Value * 100 / total}% of the time", 12, color: Look.Secondary))));
            foreach (var h in ranked.Skip(1))
                v.Children.Add(Ui.Row(Ui.H(8, new System.Windows.Controls.Image { Source = IconOf(h.Key), Width = 16, Height = 16 }, Ui.T(h.Key, 12)),
                    Ui.T($"{h.Value * 100 / total}%", 11, color: Look.Secondary, mono: true)));
        }
        else
        {
            v.Children.Add(Ui.T("Nothing yet", 20, FontWeights.Bold));
            v.Children.Add(Ui.T("Triage notes which app works your PC hardest as the week goes on.", 12, color: Look.Secondary, wrap: true));
        }
        if (system > 0)
            v.Children.Add(Ui.H(6, Ui.Icon("pc", 11, Look.Secondary), Ui.T($"Windows itself (indexing, updates, Defender) led {system * 100 / total}% of the time", 11, color: Look.Secondary, wrap: true)));
        return Tile.Make("HUNGRIEST THIS WEEK", "flame", tint, v, () => Shell.Go("apps"), Tile.Short);
    }

    static UIElement Battery(BatteryInfo b)
    {
        var health = b.Health ?? 100;
        var tint = Look.C(health > 85 ? Look.Theme.Good : health > 75 ? Look.Theme.Net : Look.Theme.Heat);
        var v = Ui.V(8, Ui.H(6, Ui.T($"{(int)health}%", 28, FontWeights.Bold), Ui.T("of its original capacity", 12, color: Look.Secondary).Also(x => x.VerticalAlignment = VerticalAlignment.Bottom)));
        if (b.Cycles is int c)
        {
            v.Children.Add(Ui.Bar(Math.Min(1, c / 1000.0), Look.B(tint), 8));
            v.Children.Add(Ui.T($"{c} of about 1,000 charge cycles", 12, color: Look.Secondary));
        }
        v.Children.Add(Ui.T($"{(int)b.Percent}% now · {(b.Charging ? "charging" : b.OnAC ? "plugged in" : "on battery")}", 11, color: Look.Secondary));
        return Tile.Make("BATTERY", "battery.100", tint, v);
    }

    static UIElement Stat(string k, string v) => Ui.V(1, Ui.T(k.ToUpperInvariant(), 9, FontWeights.SemiBold, Look.Tertiary), Ui.T(v, 12, FontWeights.Medium));
    static UIElement Fact(string symbol, string text) => Ui.H(8, Ui.Icon(symbol, 11, Look.Secondary).Also(i => i.Width = 16), Ui.T(text, 12));

    // MARK: Jump to

    UIElement Jump()
    {
        var tiles = new List<UIElement>();
        foreach (var t in Tools.Favorites.Select(Tools.Find).Where(t => t != null))
        {
            var tile = JumpTile(t!.Title, t.Symbol, () => Shell.Go(Tools.Route(t)));
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu($"Open {t.Title}", () => Shell.Go(Tools.Route(t))));
            m.Items.Add(Shell.Menu("Remove from Favorites", () => { Tools.Pin(t.Id, false); Render(); Shell.Rebuild(); }));
            ((FrameworkElement)tile).ContextMenu = m;
            tiles.Add(tile);
        }
        foreach (var (name, path, symbol) in Folders.Favorites.Concat(Folders.Pinned))
        {
            var p = path;
            var tile = (FrameworkElement)JumpTile(name, symbol, () => Shell.Go("place:" + p));
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu("Open", () => Shell.Go("place:" + p)));
            m.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Reveal(p)));
            m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(p)));
            tile.ContextMenu = m;
            tiles.Add(tile);
        }
        return Ui.Grid(120, 12, tiles);
    }

    static UIElement JumpTile(string title, string symbol, Action go)
    {
        var c = Ui.Card(Ui.V(5, Ui.Icon(symbol, 17, Look.Accent), Ui.T(title, 11, FontWeights.Medium).Also(t => t.HorizontalAlignment = HorizontalAlignment.Center))
            .Also(s => s.VerticalAlignment = VerticalAlignment.Center), 8);
        c.Height = 58 * Look.Density;
        c.CornerRadius = new CornerRadius(Math.Min(12, Look.Radius));
        c.Hand(go);
        return c;
    }
}

/// The folders the sidebar and Jump To know about (Windows' own favorites, plus folders you pin).
public static class Folders
{
    public static List<(string name, string path, string symbol)> Favorites
    {
        get
        {
            var l = new List<(string, string, string)>
            {
                ("Home", Places.Home, "house"), ("Desktop", Places.Desktop, "laptopcomputer"), ("Documents", Places.Documents, "doc"),
                ("Downloads", Places.Downloads, "arrow.down.circle"), ("Pictures", Places.Pictures, "photo"),
            };
            if (Directory.Exists(Places.Music)) l.Add(("Music", Places.Music, "music.note"));
            if (Directory.Exists(Places.Videos)) l.Add(("Videos", Places.Videos, "film"));
            return l.Where(x => Directory.Exists(x.Item2)).ToList();
        }
    }

    public static List<(string name, string path, string symbol)> Pinned =>
        (Store.Load<List<string>>("pinned-folders.json") ?? new()).Where(Directory.Exists).Select(p => (Name(p), p, Symbol(p))).ToList();

    public static void Pin(string path, bool on)
    {
        var l = Store.Load<List<string>>("pinned-folders.json") ?? new();
        l.RemoveAll(x => string.Equals(x, path, StringComparison.OrdinalIgnoreCase));
        if (on) l.Add(path);
        Store.Save("pinned-folders.json", l);
    }

    public static string Name(string p)
    {
        if (p == "::drives") return "This PC";
        var n = Path.GetFileName(p.TrimEnd('\\'));
        if (string.IsNullOrEmpty(n)) { try { var d = new DriveInfo(p); return string.IsNullOrEmpty(d.VolumeLabel) ? $"Local Disk ({p.TrimEnd('\\')})" : $"{d.VolumeLabel} ({p.TrimEnd('\\')})"; } catch { return p; } }
        return string.Equals(p, Places.Home, StringComparison.OrdinalIgnoreCase) ? Platform.UserName : n;
    }

    public static string Symbol(string p)
    {
        var n = Path.GetFileName(p.TrimEnd('\\')).ToLowerInvariant();
        if (p.Length <= 3) return "internaldrive";
        return n switch { "onedrive" or "icloud drive" or "icloudrive" or "dropbox" or "google drive" => "icloud.fill", "downloads" => "arrow.down.circle", "pictures" => "photo", "music" => "music.note", "videos" => "film", "desktop" => "laptopcomputer", "documents" => "doc", _ => "folder" };
    }

    /// Cloud drives and other disks you could add to the sidebar.
    public static List<string> Suggestions
    {
        get
        {
            var l = new List<string>();
            foreach (var n in new[] { "OneDrive", "iCloudDrive", "Dropbox", "Google Drive", "Box" })
            {
                var p = Path.Combine(Places.Home, n);
                if (Directory.Exists(p)) l.Add(p);
            }
            var od = Environment.GetEnvironmentVariable("OneDrive");
            if (!string.IsNullOrEmpty(od) && Directory.Exists(od) && !l.Contains(od, StringComparer.OrdinalIgnoreCase)) l.Add(od);
            foreach (var d in DriveInfo.GetDrives().Where(d => d.IsReady && d.Name != Path.GetPathRoot(Places.Home))) l.Add(d.Name);
            return l;
        }
    }
}
