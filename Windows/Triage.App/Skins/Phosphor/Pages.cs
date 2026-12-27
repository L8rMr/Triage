using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using static Triage.App.Glass;

namespace Triage.App;

/// The pages Phosphor sets out cell by cell.
static class PhosphorPages
{
    /// Every page starts the same way: clean keys, and a grid the size of the room.
    static Screen Page(Deck d, string reserved, Action<Sheet> draw) => new((cols, rows) =>
    {
        d.Clear(); Me.FreshKeys(reserved); var s = new Sheet(cols, rows); draw(s); (TriageApplication.Current?.Main?.View as Terminal)?.Again(); return s;
    });
    static bool Small => TriageApplication.Current?.Main?.View is Terminal { Small: true };
    static void Redraw(Sheet s) { if (s.Parent is Screen p) p.Again(); }
    /// The headline, with its two lines of explanation beside it. One row when the window is small.
    static int Head(Sheet s, string words, Word[] one, Word[] two)
    {
        if (Small) { s.T(0, 0, Bold(words)); var room = s.Cols - words.Length - 2; if (one.Length > 0 && Len(one) <= room) s.T(words.Length + 2, 0, one); return 1; }
        if (words.Length * 2 + 24 > s.Cols) { s.T(0, 0, Bold(Fit(words, s.Cols))); s.T(0, 1, one); return 2; }
        s.Big(0, 0, words); var c = words.Length * 2 + 4; var left = s.Cols - c; Word[] Cut(Word[] w) => Len(w) <= left ? w : new[] { new Word(Fit(string.Concat(w.Select(x => x.Text)), left), w[0].At) };
        if (one.Length > 0) s.T(c, 0, Cut(one)); if (two.Length > 0) s.T(c, 1, Cut(two)); return 2;
    }
    /// Shares columns out: what each needs, then the rest in proportion.
    static int[] Split(int cols, params int[] need)
    {
        var sum = need.Sum(); var o = need.Select(n => (int)Math.Floor((double)n * cols / sum)).ToArray(); if (cols >= sum) { o = need.ToArray(); var spare = cols - sum; for (var i = 0; spare > 0; i = (i + 1) % o.Length, spare--) o[i]++; } else for (var i = 0; o.Sum() < cols; i++) o[i % o.Length]++;
        return o;
    }

    // MARK: Home

    static List<(string name, long size)>? oldOnes; static DateTime oldAt; static bool looking;
    /// The biggest downloads nobody has opened in 90 days, read in the background now and then.
    static List<(string name, long size)> OldOnes(Action again)
    {
        if (Demo.On) return Demo.Files(Demo.Downloads).Where(f => !f.Dir && f.Modified < Demo.Now.AddDays(-90)).OrderByDescending(f => f.Size).Take(3).Select(f => (Path.GetFileNameWithoutExtension(f.Name), f.Size)).ToList();
        if (!looking && (DateTime.Now - oldAt).TotalMinutes > 5)
        {
            looking = true; oldAt = DateTime.Now;
            Task.Run(() => { try { var cut = DateTime.Now.AddDays(-90); return new DirectoryInfo(Places.Downloads).EnumerateFiles().Where(f => f.LastAccessTime < cut && f.LastWriteTime < cut).OrderByDescending(f => f.Length).Take(3).Select(f => (Path.GetFileNameWithoutExtension(f.Name), f.Length)).ToList(); } catch { return new(); } })
                .ContinueWith(t => Application.Current?.Dispatcher.BeginInvoke(() => { looking = false; oldOnes = t.Result; again(); }));
        }
        return oldOnes ?? new();
    }

    /// 24 columns, one an hour, from the heart's day.
    static List<double> Hours(HomePage.DayFacts d) { var o = new List<double>(); var last = 0.0; for (var i = 0; i < 24; i++) { var l = d.Heart.Where(p => p.at >= i / 24.0 && (p.at < (i + 1) / 24.0 || i == 23)).ToList(); last = l.Count > 0 ? l.Max(p => p.bpm) : 0; o.Add(last); } return o; }

    public static UIElement Home(HomePage h, Deck d) => Page(d, "SVZ", s =>
    {
        var waiting = h.Waiting; var notices = h.Notices(); var small = Small; var rows = d.Rows(); void Go(string r) => h.Shell.Go(r);
        d.Help.Add(("1-8", "Open that item", null)); d.Help.Add(("TAB", small ? "Next" : "Next item", () => rows.Move(1))); d.Help.Add(("RETURN", "Open", null)); if (!small) { d.Help.Add(("!", "Alerts", () => Go("tool:alerts"))); d.Help.Add(("F12", "Another computer", null)); }
        if (d.Inside == "news" && notices.Count == 0) d.Inside = "";
        if (d.Inside == "news")
        {
            var top = Head(s, "Good to know", new[] { Plain("A few things about Triage itself.") }, new[] { Half("Close one, and it stays away.") }); d.Escape = () => { d.Inside = ""; Redraw(s); };
            var v = new StackPanel(); foreach (var n in notices) v.Children.Add(new Border { Child = n, Margin = new Thickness(0, 0, 0, CH) }); s.Put(new BoxPanel(PhosphorSkin.Scrolls(v), pad: new Thickness(2 * CW, CH, 0, CH)), 0, top * CH, s.Cols * CW, (s.Rows - top) * CH); return;
        }
        // the four things to do: three here, and Free Up Space is a page key and the Storage box
        var acts = h.Actions; double c = s.Cols; foreach (var a in acts.Where(a => a.Id != "space").Reverse()) { var key = a.Id == "speed" ? "S" : a.Id == "volume" ? "V" : "Z"; Bracket b = null!; b = new Bracket(key, a.Title, () => a.Act(b), $"{a.Title}. {a.Caption}"); c -= b.Width / CW; s.At(b, c, 0); c -= small ? 1 : 2; }
        var on = $"On for {Vitals.Span(Vitals.Uptime)}."; int r;
        if (small) { var hi = HomePage.Greeting + "."; s.T(0, 0, Bold(Fit(hi, (int)c - 1))); if (hi.Length + Needs.Sentence.Length + 3 < c) s.T(hi.Length + 1, 0, Plain(waiting.Count == 0 ? "All is well." : Needs.Sentence)); r = 1; }
        else { var hi = HomePage.Greeting; if (hi.Length * 2 + 30 > c) hi = hi.Split(',')[0]; s.Big(0, 0, hi); var x = hi.Length * 2 + 4; s.T(x, 0, waiting.Count > 0 ? Bold(Needs.Sentence) : Bold("Nothing needs you.")); s.T(x, 1, Half(waiting.Count > 0 ? "The rest is doing well. " + on : $"{Vitals.Computer} is doing well. " + on)); r = 2; }

        var show = small && s.Rows >= 20 ? 1 : 0; if (!small) d.Turn = 0; if (small) { d.Next = d.Turn == 0 ? () => { d.Turn = 1; d.Cursor = 0; Redraw(s); } : null; d.Prior = d.Turn == 1 ? () => { d.Turn = 0; d.Cursor = 0; Redraw(s); } : null; d.Help.Add(d.Turn == 0 ? ("PgDn", "More", d.Next) : ("PgUp", "Back", d.Prior)); }
        if (d.Turn == 0 || !small)
        {
            var tight = s.Rows - r < (small ? 12 : 17); var take = Math.Max(1, Math.Min(waiting.Count + (notices.Count > 0 ? 1 : 0), small ? 1 : 2)); var box = s.Box(0, r, s.Cols, take + 2, new[] { Half("NEEDS YOU NOW") }, Needs.Count > take ? new[] { Bold($"{Needs.Count}"), Plain(" in Alerts") } : null);
            if (waiting.Count == 0 && notices.Count == 0) s.T(2, r + 1, Plain("Nothing needs you right now. "), Half("When something does, it waits here."));
            var k = 0; foreach (var n in waiting.Take(take))
            {
                var need = n; k++; d.Digits[k] = need.Act; var room = s.Cols - 5 - 17; var title = Fit(n.Title, room); var num = k;
                s.Row(box, r + k, 1, rows, $"{n.Title}. {n.Detail}", need.Act, i => { i.T(2, 0, Bold($"{num}"), Plain("  " + title)); var x = 5 + title.Length + 4; if (n.Detail.Length <= s.Cols - x - 19) i.T(x, 0, Half(n.Detail)); else if (System.Text.RegularExpressions.Regex.Split(n.Detail, @"[.,](?=\s|$)")[0] is { } first && first.Length + 1 <= s.Cols - x - 19) i.T(x, 0, Half(first + ".")); i.TR(s.Cols - 2, 0, Half("["), Bold("RETURN"), Plain(" " + n.Button), Half("]")); }).Also(row => { if (need.Later != null) row.ContextMenu = new ContextMenu { Items = { Shell.Menu(n.Button, need.Act), Shell.Menu("Not Now", need.Later) } }; });
            }
            if (k < take && notices.Count > 0) { var num = ++k; void Read() { d.Inside = "news"; Redraw(s); } d.Digits[num] = Read; s.Row(box, r + num, 1, rows, "Good to know about Triage", Read, i => { i.T(2, 0, Bold($"{num}"), Plain("  Good to know about Triage")); i.TR(s.Cols - 2, 0, Half("["), Bold("RETURN"), Plain(" Read"), Half("]")); }); }
            r += take + 2;
        }
        var snap = Vitals.Snap; var day = HomePage.Day(); Reading cpu = Readings.Processor(null), mem = Readings.Memory(null), heat = Readings.Heat(null), disk = Readings.Storage("Storage", null); var battery = HomePage.Shown("home.battery") ? Readings.Battery(null) : null; var beat = $"{Vitals.Bpm:0}";
        string Pc(double f) => $"{f * 100:0}%"; var top2 = Vitals.RealApps.OrderByDescending(a => a.Memory).Take(2).ToList();

        if (small && d.Turn == 0)
        {
            var hh = Math.Min(s.Rows - r, 9); var box = s.Box(0, r, s.Cols, hh, new[] { Half("YOUR COMPUTER") }); var y = 1; int bx = 15, vx = 22, bw = Math.Max(5, s.Cols - bx - vx - 4);
            void Line(int num, string name, double? f, string value, string? go, bool past = false) { if (y > hh - 2 || num == 0 && hh < 9) return; void Open() { if (go != null) Go(go); } if (num > 0) d.Digits[num] = Open; void Fill(Sheet i) { if (num > 0) i.T(2, 0, Bold($"{num}")); i.T(5, 0, num > 0 || past ? Plain((past ? "! " : "") + name) : Half(name)); if (f is double v) i.Bar(bx, 0, bw, v); i.TR(s.Cols - 2, 0, Bold(value)); } if (num > 0) s.Row(box, r + y, 1, rows, $"{name}, {value}", Open, Fill); else { var i = new Sheet(s.Cols, 1); Fill(i); s.At(i, 0, r + y); } y++; }
            Line(2, "Heart", null, $"{beat} bpm, {Vitals.Word}", "heart"); Line(0, "Processor", cpu.Fraction, cpu.Value, null, cpu.Past); Line(0, "Heat", heat.Fraction, heat.Value, null, heat.Past); if (battery != null) Line(0, "Battery", battery.Fraction, $"{battery.Value}, {char.ToLowerInvariant(battery.Who[0])}{battery.Who[1..]}", null, battery.Past);
            if (HomePage.Shown("home.storage")) Line(3, "Storage", disk.Fraction, $"{disk.Value} {disk.Of}", "clean", disk.Past); if (HomePage.Shown("home.memory")) Line(4, "Memory", mem.Fraction, $"{Fmt.Ram(snap.MemUsed).Replace(" GB", "")} of {Fmt.Ram(snap.MemTotal)} used", "apps", mem.Past);
            if (y <= hh - 2) { s.At(new Press(Part.Link, Glass.Line(1, Bold("PgDn"), Plain(s.Cols >= 80 ? " Screen time, last 24 hours, Downloads, and recent files" : " Screen time, Downloads, and recent files")), d.Next, "More") { Height = CH, Padding = new Thickness(0) }.Lamp(), 2, r + y); s.TR(s.Cols - 2, r + y, Half("Page 1 of 2")); }
            return;
        }

        // the readings
        if (!small)
        {
            var boxes = new List<(int need, Action<int, int> draw)> { (38, (x, w) =>
            {
                s.Open(x, r, w, 6, new[] { Bold("2"), Half(" HEART") }, new[] { Bold(beat), Plain($" bpm, {Vitals.Word}") }, rows, $"Heart, {beat} bpm, {Vitals.Word}", () => Go("heart"), i =>
                {
                    var y = 1; void L(string n, double f, string v, bool past) { if (y > 4) return; i.T(x + 2, y, past ? Bold("! " + n) : Plain(n)); i.Bar(x + 13, y, w - 26, f); i.TR(x + w - 2, y, Bold(v)); y++; }
                    L("Processor", cpu.Fraction, cpu.Value, cpu.Past); if (heat.Value != "Not shared") L("Heat", heat.Fraction, heat.Value, heat.Past); if (battery != null) L("Battery", battery.Fraction, battery.Value, battery.Past); L("Health", HeartPage.Health / 100.0, $"{HeartPage.Health} of 100", false);
                });
            }) };
            d.Digits[2] = () => Go("heart");
            if (HomePage.Shown("home.storage")) { d.Digits[3] = () => Go("clean"); boxes.Add((40, (x, w) => s.Open(x, r, w, 6, new[] { Bold("3"), Half(" STORAGE") }, null, rows, $"Storage, {disk.Value} {disk.Of}", () => Go("clean"), i =>
            {
                i.T(x + 2, 1, Bold(disk.Value), Plain(" " + disk.Of)); i.TR(x + w - 2, 1, disk.Past ? Bold("! low") : Half(Pc(disk.Fraction) + " used")); i.Bar(x + 2, 2, w - 4, disk.Fraction);
                if (Leftovers.Total is double t) { i.T(x + 2, 3, Half("Free Up Space has found")); i.TR(x + w - 2, 3, Bold(Fmt.Gb(t))); } else i.T(x + 2, 3, Half("Free Up Space hasn't looked yet."));
                if (Leftovers.Biggest is { } b) { i.T(x + 2, 4, Half(Fit("Biggest: " + b.name.ToLowerInvariant().Replace("iphone", "iPhone"), w - 12))); i.TR(x + w - 2, 4, Bold(Fmt.Gb(b.size))); }
            }))); }
            if (HomePage.Shown("home.memory")) { void Mem() { Store.Set("apps.sort", "memory"); Go("apps"); } d.Digits[4] = Mem; boxes.Add((38, (x, w) => s.Open(x, r, w, 6, new[] { Bold("4"), Half(" MEMORY") }, null, rows, $"Memory, {mem.Value} {mem.Of}", Mem, i =>
            {
                i.T(x + 2, 1, Bold(mem.Value), Plain(" " + mem.Of)); i.TR(x + w - 2, 1, mem.Past ? Bold("! full") : Half(Pc(mem.Fraction) + " used")); i.Bar(x + 2, 2, w - 4, mem.Fraction);
                foreach (var (a, n) in top2.Select((a, n) => (a, n))) { i.T(x + 2, 3 + n, Half(Fit((n == 0 ? "Most: " : "Then: ") + a.Name, w - 13))); i.TR(x + w - 2, 3 + n, Bold(Fmt.Ram(a.Memory))); }
            }))); }
            var ws = Split(s.Cols, boxes.Select(b => b.need).ToArray()); var at = 0; for (var i = 0; i < boxes.Count; i++) { boxes[i].draw(at, ws[i]); at += ws[i]; } r += 6;
        }

        // the last day, and the files
        var parts = new List<(int need, Action<int, int, int, int> draw)>(); var recent = HomePage.Recent;
        if (HomePage.Shown("home.screentime"))
        {
            d.Digits[5] = d.Digits[6] = () => Go("tool:history");
            parts.Add((28, (x, y, w, hh) => s.Open(x, y, w, hh, new[] { Bold("5"), Half(" SCREEN TIME") }, null, rows, $"Screen time, {Fmt.Span(day.Screen)} in 24 hours", () => Go("tool:history"), i =>
            {
                i.T(x + 2, 1, Bold(Fmt.Span(day.Screen)), Plain(" in 24 hours")); var most = Math.Max(1, day.Apps.Select(a => a.Secs).DefaultIfEmpty(1).Max()); var names = Math.Min(13, day.Apps.Select(a => a.Name.Length).DefaultIfEmpty(5).Max()); var y0 = hh >= 8 ? 3 : 2;
                foreach (var (a, n) in day.Apps.Take(hh - 1 - y0).Select((a, n) => (a, n))) { i.T(x + 2, y0 + n, Fit(a.Name, names)); i.Bar(x + 3 + names, y0 + n, Math.Max(2, w - names - 13), a.Secs / most); i.TR(x + w - 2, y0 + n, Bold(Fmt.Span(a.Secs))); }
            })));
            parts.Add((28, (x, y, w, hh) => s.Open(x, y, w, hh, new[] { Bold("6"), Half(w >= 29 ? " HEART, LAST 24 HOURS" : " HEART, 24 HOURS") }, null, rows, day.Words, () => Go("tool:history"), i =>
            {
                i.T(x + 2, 1, Bold($"{day.Average:0}"), Plain(" average")); i.T(x + 2, 2, Bold($"{day.High:0}"), Plain(" highest" + (day.HighAt is DateTime t ? $", at {t:h:mm tt}" : "")));
                var v = Hours(day); var peak = v.IndexOf(v.Max()); var ch = hh - 5; if (ch < 1) return; i.Chart(x + 2, 3, ch, v, 40, Math.Max(114, day.High + 2), n => n == peak || n == 23);
                var start = Vitals.Now.AddHours(-24); var words = new List<(int c, string t)> { (21, "now") }; var mid = (int)Math.Round((start.Date.AddDays(1) - start).TotalHours); var high = start.AddHours(peak + 0.5).ToString("h tt");
                void Add(int c, string t) { c = Math.Max(0, c); if (words.All(q => c + t.Length < q.c || c > q.c + q.t.Length)) words.Add((c, t)); }
                Add(peak - 1, high); Add(mid - 4, "midnight"); foreach (var (c2, t2) in words) i.T(x + 2 + c2, 3 + ch, Half(t2));
            })));
        }
        if (HomePage.Shown("home.recent"))
        {
            var old = HomePage.OldDownloads; d.Digits[7] = () => Go("tool:tidy"); d.Digits[8] = () => Go("files");
            parts.Add((27, (x, y, w, hh) => s.Open(x, y, w, hh, new[] { Bold("7"), Half(" DOWNLOADS") }, null, rows, "Downloads. Open Tidy Downloads", () => Go("tool:tidy"), i =>
            {
                if (old is not var (count, bytes) || count == 0) { i.T(x + 2, 1, "Nothing old in here."); i.T(x + 2, 2, Half("Files you haven't")); i.T(x + 2, 3, Half("opened in 90 days")); i.T(x + 2, 4, Half("show up here.")); return; }
                i.T(x + 2, 1, Bold(Fmt.Gb(bytes)), Plain(w >= 31 ? " you haven't opened" : " not opened")); i.T(x + 2, 2, $"in 90 days, in {count} file{(count == 1 ? "" : "s")}");
                var l = OldOnes(() => Redraw(s)); if (l.Count == 0) return; var y0 = hh >= 9 ? 4 : 3; i.T(x + 2, y0, Half("The biggest")); foreach (var (f, n) in l.Take(hh - y0 - 2).Select((f, n) => (f, n))) { i.T(x + 2, y0 + 1 + n, Fit(f.name, w - 5 - Fmt.Bytes(f.size).Length)); i.TR(x + w - 2, y0 + 1 + n, Half(Fmt.Bytes(f.size))); }
            })));
            parts.Add((31, (x, y, w, hh) => s.Open(x, y, w, hh, new[] { Bold("8"), Half(" RECENT FILES") }, null, rows, "Recent files", () => Go("files"), i =>
            {
                if (recent.Count == 0) { i.T(x + 2, 1, Bold("None yet.")); i.T(x + 2, 2, Half("Files you open show up")); i.T(x + 2, 3, Half("here.")); return; }
                int today = recent.Take(4).Count(f => f.When.Contains(':')), yest = recent.Take(4).Count(f => f.When == "Yesterday"); i.T(x + 2, 1, Bold($"{today} today, "), Plain($"{yest} yesterday")); var y0 = hh >= 8 ? 3 : 2;
                foreach (var (f, n) in recent.Take(Math.Min(5, hh - 1 - y0)).Select((f, n) => (f, n))) { var file = f; var line = new Sheet(w - 3, 1); line.T(1, 0, Fit(f.Name, w - 5 - f.When.Length)); line.TR(w - 3, 0, Half(f.When)); i.At(new LitRow(line, $"{f.Name}, {f.When}", () => h.OpenRecent(file)) { Width = (w - 2) * CW - 6, Height = CH, ToolTip = Platform.Tilde(f.Path), FocusVisualStyle = null }.Also(q => { q.MouseEnter += (_, _) => q.On = true; q.MouseLeave += (_, _) => q.On = false; }), x + 1, y0 + n); }
            })));
        }
        if (parts.Count == 0) return; var room2 = s.Rows - r;
        if (small) { var half = room2 / 2; for (var i = 0; i < parts.Count; i += 2) { var pair = parts.Skip(i).Take(2).ToList(); var ws = Split(s.Cols, pair.Select(p => p.need).ToArray()); var at = 0; var hh = parts.Count > 2 ? i == 0 ? room2 - half : half : room2; for (var k = 0; k < pair.Count; k++) { pair[k].draw(at, r, ws[k], Math.Min(hh, 9)); at += ws[k]; } r += hh; } }
        else { var ws = Split(s.Cols, parts.Select(p => p.need).ToArray()); var at = 0; var hh = Math.Min(room2, 9 + Math.Max(0, room2 - 9) / 2); for (var i = 0; i < parts.Count; i++) { parts[i].draw(at, r, ws[i], hh); at += ws[i]; } }
    });

    // MARK: Heart

    /// "You could": advice, when there's any, takes the place of the day.
    static void Tips(Sheet s, HeartPage h, int c, int r, int w, int hh, List<Suggestion> tips)
    {
        s.Box(c, r, w, hh, new[] { Half("TRY THIS") }); var y = r + 1;
        foreach (var t in tips) { var lines = Wrap(t.Detail, w - 4); if (y + 1 + Math.Min(2, lines.Count) > r + hh - 1) break; s.T(c + 2, y, Bold(Fit(t.Title, w - 6 - (t.ActionLabel?.Length ?? 0)))); if (t.ActionLabel != null) { var b = new Bracket(Me.KeyFor(t.ActionLabel), t.ActionLabel, () => t.Action?.Invoke()); s.At(b, c + w - 2 - b.Width / CW, y); } y++; foreach (var l in lines.Take(3)) if (y < r + hh - 1) s.T(c + 2, y++, Half(l)); y++; }
    }
    internal static List<string> Wrap(string text, int n)
    {
        var o = new List<string>(); var line = ""; foreach (var w in text.Split(' ')) { if (line.Length > 0 && line.Length + 1 + w.Length > n) { o.Add(line); line = w; } else line = line.Length == 0 ? w : line + " " + w; } if (line.Length > 0) o.Add(line); return o;
    }

    public static UIElement Heart(HeartPage h, Deck d) => Page(d, "QHTWK", s =>
    {
        void Go(string r) => h.Shell.Go(r); var lines = h.Lines; var tips = h.Tips; var small = Small; var apps = Vitals.RealApps.OrderByDescending(a => a.Memory).Take(5).ToList(); var rows = d.Rows(); d.Cursor = Math.Clamp(d.Cursor, 0, Math.Max(0, apps.Count - 1));
        void Quit() { if (apps.Count == 0 || Demo.On) return; var a = apps[Math.Clamp(d.Cursor, 0, apps.Count - 1)]; Monitor.Shared.Quit(a); h.Shell.Toast($"Asked {a.Name} to quit"); }
        d.Letters["Q"] = Quit; d.Letters["H"] = () => Go("tool:history"); d.Letters["T"] = () => Go("tool:sensors"); d.Letters["W"] = () => Go("hardware");
        d.Help.Add(($"1-{lines.Count}", "What's behind it", null)); d.Help.Add(("ud", "Next app", null)); d.Help.Add(("Q", "Quit the lit app", Quit)); d.Help.Add(("H", "Health History", d.Letters["H"])); d.Help.Add(("T", "Temperatures", d.Letters["T"])); d.Help.Add(("W", "Hardware", d.Letters["W"]));
        var r = Head(s, $"{Vitals.Word}, {Vitals.Bpm:0} bpm", new[] { Plain($"One heartbeat for the whole computer. {HeartPage.Sentence}") }, new[] { Half($"Health {HeartPage.Health} of 100. {HeartPage.OnFor}.") });
        if (small && s.Cols < 90) { var health = $"Health {HeartPage.Health} of 100"; var said = $"{Vitals.Word}, {Vitals.Bpm:0} bpm".Length + 2 + $"One heartbeat for the whole computer. {HeartPage.Sentence}".Length; if (said > s.Cols || said + 2 + health.Length <= s.Cols) s.TR(s.Cols, 0, Half(health)); }
        var left = small ? s.Cols : s.Cols / 2; var tall = s.Rows - r;
        int each = small ? 1 : tall >= 18 ? 3 : 2, dh = small ? lines.Count + 2 : tall; var box = s.Box(0, r, left, dh, new[] { Half("WHAT'S DRIVING IT") }); var y = r + (each == 3 ? 2 : 1);
        foreach (var (l, i) in lines.Select((l, i) => (l, i)))
        {
            void Open() => l.Open?.Invoke(); d.Digits[i + 1] = Open; var value = l.Id == "mem" || l.Id == "disk" ? $"{l.Fraction * 100:0}%{(l.Id == "disk" ? " full" : "")}" : l.Value; var who = l.Who.EndsWith(" is using the most") ? "Mostly " + l.Who[..^18] : l.Who;
            var note = l.Id == "mem" ? $"{Fmt.Ram(Vitals.Snap.MemUsed).Replace(" GB", "")} of {Fmt.Ram(Vitals.Snap.MemTotal)}. {(l.Who.Split(" is using the most")[0] is { Length: > 0 } n ? "Mostly " + n : "")}" : l.Id == "disk" ? $"{l.Value} {l.Of}" : who;
            var row = s.Row(box, y, small ? 1 : 2, null, $"{l.Name}, {value}. {note}", Open, p => { p.T(2, 0, Bold($"{i + 1}"), Plain($" {(l.Past ? "!" : "")}{l.Name}")); if (small) { var bw = Math.Max(6, s.Cols - 15 - 12 - 34); p.Bar(15, 0, bw, l.Fraction, mark: l.Mark); p.TR(15 + bw + 11, 0, Bold(value)); p.T(15 + bw + 13, 0, Half(note.Length <= s.Cols - bw - 30 ? note : Fit(note.Split(". ")[0], s.Cols - bw - 30))); } else { p.Bar(15, 0, left - 29, l.Fraction, mark: l.Mark); p.TR(left - 3, 0, Bold(value)); p.T(15, 1, Half(Fit(note, left - 18))); } });
            row.ToolTip = l.Tip; row.MouseEnter += (_, _) => row.On = true; row.MouseLeave += (_, _) => row.On = false; y += each;
        }
        int ax = small ? 0 : left, aw = small ? s.Cols : s.Cols - left, ay = small ? r + dh : r, ah = Math.Min(apps.Count, small ? Math.Max(1, s.Rows - ay - 3) : 5) + 3; if (small && ay + 4 > s.Rows) return;
        var ab = s.Box(ax, ay, aw, ah, new[] { Half("BUSIEST APPS") }, new[] { Bold("F4"), Plain(" See all") }); var end = ax + aw - 2; s.T(ax + 2, ay + 1, Half("App")); s.TR(end - 35, ay + 1, Half("Processor")); s.T(end - 32, ay + 1, Half("Last minute")); s.TR(end - 11, ay + 1, Bold("Memory")); s.Sign(end - 10, ay + 1, "down", Lit.Bold);
        foreach (var (a, i) in apps.Take(ah - 3).Select((a, i) => (a, i)))
        {
            var app = a; s.Row(ab, ay + 2 + i, 1, rows, $"{a.Name}, {a.Cpu:0.0}%, {Fmt.Ram(a.Memory)}", () => VitalDetail.Show(h.Shell, "mem"), p =>
            {
                p.T(ax + 2, 0, Fit(a.Name, aw - 44)); p.TR(end - 35, 0, Plain($"{a.Cpu:0.0}%")); var v = Bucket(a.History, 11); p.Chart(end - 32, 0.05, 0.86, v, 0, Math.Max(10, v.Max())); p.TR(end - 11, 0, Bold(Fmt.Ram(a.Memory)));
                var b = new Bracket(i == Math.Clamp(d.Cursor, 0, 99) ? "Q" : "", "Quit", () => { d.Cursor = i; Quit(); }, $"Quit {app.Name}"); if (i != d.Cursor) b.NoKey(true); p.At(b, end - b.Width / CW, 0);
            });
        }
        if (small) return; var cy = ay + ah; var chh = s.Rows - cy; if (chh < 6) return;
        if (tips.Count > 0) { Tips(s, h, left, cy, aw, chh, tips); return; }
        var day = HomePage.Day(); s.Box(left, cy, aw, chh, new[] { Half("HEART, LAST 24 HOURS") }, day.HighAt is DateTime t ? new[] { Plain("highest "), Bold($"{day.High:0}"), Plain($" at {t:h:mm tt}") } : null);
        var hours = Hours(day); var known = hours.Where(x => x > 0).ToList(); int plot = chh - 5, col = left + 7, by = cy + 2; var peak = hours.IndexOf(hours.Max()); double hi = Math.Max(115, day.High + 3); double Px(double b) => (by + plot) * CH - Math.Round(plot * CH * (b - 40) / (hi - 40) / 2) * 2;
        var step = aw >= 58 ? 2 : 1; foreach (var g in new[] { 100, 70 }) { s.Mark(col * CW, Px(g), 24 * step * CW, 2, (dc, m) => dc.DrawRectangle(Ink(Lit.Quarter), null, new Rect(0, 0, m.Width, 2))); s.Put(Line(1, Half($"{g}")), (left + 2) * CW, Px(g) - 2); }
        s.Mark(col * CW, (by + plot) * CH, 24 * step * CW, 2, (dc, m) => dc.DrawRectangle(Ink(Lit.Quarter), null, new Rect(0, 0, m.Width, 2))); s.T(left + 2, by + plot, Half("40")); s.Put(Line(1, Half("Busy")), (col + 24 * step - 4) * CW, Px(100) - CH);
        s.Chart(col, by, plot, hours, 40, hi, i => i == peak || i == 23, step); var start = Vitals.Now.AddHours(-24); var free = col - 1.0;
        foreach (var at in new[] { 0, 6, 12, 18 }) { var words = start.AddHours(at + 0.5).ToString("h tt"); if (col + at * step > free && step == 2) { s.T(col + at * step, by + plot, Half(words)); free = col + at * step + words.Length; } } s.TR(col + 24 * step, by + plot, Half("now"));
        s.T(left + 2, by + plot + 1, Plain("Calm for "), Bold($"{known.Count(x => x < 100)}"), Plain($" of the last {known.Count} hours. "), Bold($"{day.Average:0}"), Plain(" bpm on average."));
    });
    static List<double> Bucket(IReadOnlyList<double> v, int n) => v.Count == 0 ? Enumerable.Repeat(0.0, n).ToList() : Enumerable.Range(0, n).Select(i => { int a = i * v.Count / n, b = Math.Max(a + 1, (i + 1) * v.Count / n); return v.Skip(a).Take(b - a).DefaultIfEmpty(0).Max(); }).ToList();

    // MARK: Free Up Space

    public static UIElement Space(CleanPage p, Deck d) => Page(d, "F", s =>
    {
        var groups = p.Groups; var small = Small; var bytes = p.PickedBytes; var trash = p.PickedTargets.Any(t => t.Id == "trash"); var done = p.Done(); void Again() => Redraw(s);
        var one = trash ? Plain("What's in the Recycle Bin goes for good. It has no Undo.") : Plain("Your files go to the Recycle Bin, and you can undo it."); var two = Half("That space comes back when the Recycle Bin is emptied.");
        var say = p.Working ?? (!p.AllMeasured ? "Looking around" : bytes > 0 ? $"{Fmt.Gb(bytes)} ready to free up" : p.Total > 0 ? $"{Fmt.Gb(p.Total)} could go" : "Nothing to clear"); var r = Head(s, say, new[] { one }, new[] { two });
        void Free() => p.ClearPicked(); d.Letters["F"] = () => { if (p.CanClear) Free(); };

        // what's inside one group
        if (d.Inside.Length > 0 && groups.FirstOrDefault(g => g.Id == d.Inside) is { } open && open.Parts.Count > 0)
        {
            d.Escape = () => { d.Inside = ""; d.Turn = 0; d.Cursor = groups.IndexOf(open); Again(); }; var room = s.Rows - r - 4; var turns = (open.Parts.Count + room - 1) / room; d.Turn = Math.Clamp(d.Turn, 0, turns - 1); var from = d.Turn * room;
            var inner = s.Box(0, r, s.Cols, s.Rows - r, new[] { Bold(Fit(open.Title.ToUpperInvariant(), 40)) }, new[] { Half($"{from + 1}-{Math.Min(from + room, open.Parts.Count)} of {open.Parts.Count}") }, Lit.Normal); s.T(2, r + 1, Half("Tick")); s.T(7, r + 1, Half("Name")); s.TR(s.Cols - 4, r + 1, Bold("Size")); s.Sign(s.Cols - 3, r + 1, "down", Lit.Bold); s.Rule(inner, r + 2);
            var list = d.Rows(); void All(bool yes) => p.SetParts(open, yes ? open.Parts.Select(x => x.Path).ToHashSet() : new()); d.Letters["A"] = () => All(true); d.Letters["N"] = () => All(false); d.Letters["S"] = () => { var i = from + list.Index; if (i < open.Parts.Count) Platform.Reveal(open.Parts[i].Path); };
            foreach (var (part, i) in open.Parts.Skip(from).Take(room).Select((x, i) => (x, i))) { var it = part; void Flip() { d.Cursor = i; p.TogglePart(open, it); } s.Row(inner, r + 3 + i, 1, list, $"{it.Name}, {Fmt.Gb(it.Size)}, {(p.PartPicked(open, it) ? "ticked" : "not ticked")}", Flip, q => { q.T(2, 0, Half("["), Bold(p.PartPicked(open, it) ? "X" : " "), Half("]")); q.T(7, 0, Fit(it.Name, s.Cols - 24)); q.TR(s.Cols - 4, 0, Bold(Fmt.Gb(it.Size))); }, Flip).ToolTip = it.Path; }
            if (d.Turn < turns - 1) d.Next = () => { d.Turn++; d.Cursor = 0; Again(); }; if (d.Turn > 0) d.Prior = () => { d.Turn--; d.Cursor = 0; Again(); };
            d.Help.Add(("ud", "Move", null)); d.Help.Add(("SPACE", "Tick", null)); d.Help.Add(("A", "All", d.Letters["A"])); d.Help.Add(("N", "None", d.Letters["N"])); d.Help.Add(("S", "Show in File Explorer", d.Letters["S"])); if (turns > 1) d.Help.Add(("PgDn", "More", d.Next)); return;
        }
        d.Inside = "";
        var foot = small ? done != null ? 5 : 3 : 5; var gap = !small && s.Rows - r - foot > 13 ? 0 : 0; var hh = s.Rows - r - foot; var per = Math.Max(1, (hh - (small ? 3 : 5)) / 2); var last = !small && per * 2 + 5 <= hh; var turnsAll = Math.Max(1, (groups.Count + per - 1) / per); d.Turn = Math.Clamp(d.Turn, 0, turnsAll - 1); var start = d.Turn * per;
        hh = Math.Min(hh, Math.Min(per, Math.Max(1, groups.Count)) * 2 + (small ? 3 : 5)); int what = s.Cols >= 110 ? s.Cols / 2 : s.Cols >= 80 ? s.Cols / 2 + 2 : 0;
        var box = s.Box(0, r, s.Cols, hh, new[] { Half("WHAT CAN GO") }, turnsAll > 1 ? new[] { Bold(Fmt.Gb(p.Total)), Plain(" in all"), Half($", {start + 1}-{Math.Min(groups.Count, start + per)} of {groups.Count}") } : new[] { Bold(Fmt.Gb(p.Total)), Plain(" in all") }); var y = r + 1; int name = small ? 9 : 12, size = s.Cols - 4, items = s.Cols - 16;
        s.T(2, y, Half("Tick")); s.T(name, y, Half("Group")); if (what > 0) s.T(what, y, Half("What happens to it")); s.TR(items, y, Half("Items")); s.TR(size, y, Bold("Size")); s.Sign(size + 1, y, "down", Lit.Bold); y++; if (!small) s.Rule(box, y++);
        var rows = d.Rows();
        if (groups.Count == 0) { s.T(2, y, Bold(p.AllMeasured ? "There's nothing to clear." : "Looking for things that could go.")); s.T(2, y + 1, Half("Caches, old downloads, and old backups show up here.")); }
        foreach (var (t, i) in groups.Skip(start).Take(per).Select((t, i) => (t, i)))
        {
            var g = t; var on = p.IsTicked(t); var m = p.Measured(t); void Flip() { d.Cursor = i; p.Toggle(g); } void Look() { if (g.Parts.Count == 0) { Flip(); return; } d.Inside = g.Id; d.Turn = 0; d.Cursor = 0; Again(); } d.Digits[start + i + 1] = () => { d.Cursor = i; Again(); };
            var fates = t.Id == "trash" ? new[] { "Gone for good. This has no Undo", "Gone for good. No Undo", "Gone for good" } : t.Safe ? new[] { "Deleted now. Apps make it again", "Deleted now" } : t.Id == "backups" ? new[] { "Goes to the Recycle Bin. Look first", "Goes to the Recycle Bin", "To the Recycle Bin" } : new[] { "Goes to the Recycle Bin", "To the Recycle Bin" }; var fate = fates.FirstOrDefault(x => x.Length <= items - 6 - what) ?? fates[^1]; var note = p.IsPartly(t) ? $"{p.Chosen(t).Count()} of {t.Parts.Count} ticked, {Fmt.Gb(p.Bytes(t))}" : t.Detail; var wide = s.Cols - name - 4;
            var row = s.Row(box, y, 2, rows, $"{t.Title}, {Fmt.Gb(t.Size)}, {(on ? "ticked" : "not ticked")}. {t.Detail} {fate}", Look, q =>
            {
                q.T(2, 0, Bold($"{start + i + 1}")); q.T(4, 0, Half("["), Bold(p.IsPartly(g) ? "-" : on ? "X" : " "), Half("]")); q.At(new Press(Part.Tile, null, Flip, $"Tick {g.Title}") { Width = 3 * CW, Height = CH, Focusable = false }, 4, 0); q.T(name, 0, Bold(Fit(t.Title, (what > 0 ? what : items - 6) - name - 1))); q.T(name, 1, Half(Fit(note, wide)));
                if (what > 0) q.T(what, 0, Fit(fate, items - 6 - what)); if (t.Count > 0) q.TR(items, 0, Plain($"{t.Count:N0}")); q.TR(size, 0, m ? Bold(Fmt.Gb(t.Size)) : Half("Counting"));
            }, Flip);
            row.ContextMenu = new ContextMenu { Items = { Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => p.Clear(g)), Shell.Menu("Look Again", p.Refresh) } }; y += 2;
        }
        if (!small && y <= r + hh - 2) { void Map() => p.Shell.Go("tool:diskmap"); var n = groups.Count + 1; d.Digits[n] = Map; s.At(new Press(Part.Link, Line(1, Bold($"{n}"), Plain(" See everything else on this disk in Disk Map")), Map, "Disk Map") { Height = CH, Padding = new Thickness(0) }.Lamp(), 2, y); }
        if (d.Turn < turnsAll - 1) d.Next = () => { d.Turn++; d.Cursor = 0; Again(); }; if (d.Turn > 0) d.Prior = () => { d.Turn--; d.Cursor = 0; Again(); };
        d.Help.Add(("ud", "Move", null)); d.Help.Add(("SPACE", "Tick", null)); if (!small) d.Help.Add(($"1-{groups.Count + 1}", "Go to that line", null)); d.Help.Add(("RETURN", "See what's inside", null)); if (turnsAll > 1) d.Help.Add(("PgDn", "More", d.Next)); if (p.CanClear) d.Help.Add(("F", $"Free up {Fmt.Gb(bytes)}", Free));

        var top = r + hh + (s.Rows - r - hh - foot >= 1 ? 1 : 0); if (!small && done == null) top = s.Rows - foot; var snap = Vitals.Snap; var button = new Bracket("F", p.Working ?? (bytes > 0 ? $"Free Up {Fmt.Gb(bytes)}" : "Nothing ticked"), Free) { IsEnabled = p.CanClear };
        if (done != null) { s.Put(new BoxPanel(done is Box { Child: UIElement inside } b2 ? Take(b2, inside) : done, new[] { Bold("DONE") }, at: Lit.Normal), 0, top * CH, s.Cols * CW, 5 * CH); return; }
        if (small) { var f = s.Box(0, top, s.Cols, 3); s.At(button, 2, top + 1); var free = $"{Fmt.Gb(snap.DiskFree)} free now"; s.TR(s.Cols - 2, top + 1, Bold(Fmt.Gb(snap.DiskFree)), Plain(" free now")); return; }
        s.Box(0, top, s.Cols, 5, new[] { Half($"YOUR DISK, {Fmt.Gb(snap.DiskTotal)}") }); var total = Math.Max(1.0, snap.DiskTotal); double used = snap.DiskUsedFraction, later = Math.Max(0, used - bytes / total); var bw = s.Cols - 12 - 22;
        s.T(2, top + 1, Half("Now")); s.Bar(12, top + 1, bw, used); s.TR(s.Cols - 3, top + 1, Bold(Fmt.Gb(snap.DiskFree)), Plain(" free")); s.T(2, top + 2, Half("Later")); s.Bar(12, top + 2, bw, later, Lit.Bold); s.TR(s.Cols - 3, top + 2, Bold(Fmt.Gb(snap.DiskFree + bytes)), Plain(" free"));
        s.At(button, 12, top + 3); s.T(12 + button.Width / CW + 3, top + 3, Half("Asks you once more first.")); s.TR(s.Cols - 3, top + 3, Half("Later means once the Recycle Bin is emptied."));
    });
    static UIElement Take(Box from, UIElement inside) { from.Child = null!; return inside; }

    // MARK: Tools

    static readonly Dictionary<string, string> blurbs = new()
    {
        ["clean"] = "See what can go", ["diskmap"] = "What's the biggest", ["duplicates"] = "Same file twice", ["forgotten"] = "Big and unopened", ["uninstaller"] = "Remove whole apps", ["browsers"] = "Cache and cookies", ["apps"] = "What's running", ["startup"] = "What opens by itself", ["network"] = "Who's online", ["ports"] = "What's listening",
        ["tidy"] = "Sort or clear old ones", ["pdf"] = "Sign, fill, and merge", ["converter"] = "Change a file's type", ["rename"] = "Rename many at once", ["autopilot"] = "Sorts files for you", ["clipboard"] = "Everything you copied", ["hardware"] = "What's inside it", ["diskhealth"] = "Is the disk all right?", ["sensors"] = "How hot, how fast", ["history"] = "How it has been", ["crashes"] = "What quit by surprise",
        ["privacy"] = "Who used them", ["wifi"] = "Signal and speed", ["sound"] = "Volume for each app", ["overlay"] = "Frames a second", ["alerts"] = "What to tell you about",
    };
    public static UIElement Tools(ToolsHub p, Deck d) => Page(d, "P", s =>
    {
        p.Query = ""; var groups = p.Groups; var small = Small; var count = groups.Sum(g => g.tools.Count); var all = groups.SelectMany(g => g.tools).ToList();
        var r = Head(s, "Tools", new[] { Plain($"{count} tools in four groups. Type a number, or click one.") }, new[] { Half("Nothing here changes a file until you say so.") }); var rows = d.Rows();
        void Pin() { var t = all[Math.Clamp(d.Cursor, 0, all.Count - 1)]; if (Triage.App.Tools.Find(t.Id) == null || t.Id == "clean") return; var on = Triage.App.Tools.Favorites.Contains(t.Id); Triage.App.Tools.Pin(t.Id, !on); p.Shell.Rebuild(); p.Shell.Toast(on ? $"{t.Title} is off the row below." : $"{t.Title} is pinned."); }
        d.Letters["P"] = Pin; d.Help.Add(($"1-{count}", "Type its number", null)); d.Help.Add(("ud", "Move", null)); d.Help.Add(("RETURN", "Open", null)); d.Help.Add(("P", "Pin the lit one", Pin));
        var n = 0; var numbers = all.ToDictionary(t => t.Id, _ => ++n); foreach (var t in all) { var tool = t; d.Digits[numbers[t.Id]] = () => p.Open(tool); }
        void Group(int c, int top, int w, string title, IEnumerable<ToolDef> tools, int each)
        {
            var l = tools.ToList(); var box = s.Box(c, top, w, l.Count * each + 2, new[] { Half(title.ToUpperInvariant()) }); if (each == 1 && box.Title is { } name) name.Background = Ink(Lit.Glass);      // in a small window it stands on the line of the box above
            foreach (var (t, i) in l.Select((t, i) => (t, i))) { var tool = t; s.Row(box, top + 1 + i * each, each, rows, $"{t.Title}. {t.Blurb}", () => p.Open(tool), q => { q.TR(c + 4, 0, Bold($"{numbers[t.Id]}")); q.T(c + 5, 0, Fit(t.Title, w - 6)); if (each == 2) q.T(c + 5, 1, Half(Fit(blurbs.GetValueOrDefault(t.Id, t.Blurb), w - 6))); }).Also(x => { x.ContextMenu = p.MenuFor(tool); if (each == 1) x.ToolTip = t.Blurb; }); }
        }
        var tall = s.Rows - r; var g = groups; if (g.Count < 4) return; var ws = Split(s.Cols, 1, 1, 1, 1);
        if (!small && tall >= 18) { int x1 = ws[0], x2 = x1 + ws[1], x3 = x2 + ws[2]; Group(0, r, ws[0], g[0].group, g[0].tools, 2); Group(x1, r, ws[1], g[1].group, g[1].tools, 2); Group(x2, r, ws[2], g[2].group, g[2].tools, 2); Group(x3, r, ws[3], g[3].group, g[3].tools.Take(8), 2); var more = g[3].tools.Skip(8).ToList(); if (more.Count > 0) Group(x1, r + g[1].tools.Count * 2 + 4, ws[1], g[3].group + ", more", more, 2); return; }
        var three = Split(s.Cols, 1, 1, 1); Group(0, r, three[0], g[0].group, g[0].tools, 1); Group(three[0], r, three[1], g[1].group, g[1].tools, 1); Group(three[0], r + g[1].tools.Count + 1, three[1], g[2].group, g[2].tools, 1); Group(three[0] + three[1], r, three[2], g[3].group, g[3].tools, 1);
    });

    // MARK: Apps

    public static UIElement Apps(AppsPage p, Deck d) => Page(d, "QFSMK", s =>
    {
        var small = Small; var shown = p.Shown; var busy = Vitals.RealApps.MaxBy(a => a.Cpu); var snap = Vitals.Snap; void Again() => Redraw(s); p.Redraw = Again;
        var r = Head(s, small ? p.Sentence : $"{shown.Count(a => !a.IsSystem)} apps are open", new[] { Plain(small ? "" : p.Sentence) }, new[] { Half($"{Fmt.Ram(snap.MemUsed)} of {Fmt.Ram(snap.MemTotal)} in use. Quit asks an app to close the normal way.") });
        // the rows: apps, and the processes of the ones that are open
        var lines = new List<(AppUsage app, ProcUsage? proc)>(); foreach (var a in shown) { lines.Add((a, null)); if (p.IsOpen(a)) lines.AddRange(a.Processes.OrderByDescending(x => x.Cpu).ThenByDescending(x => x.Memory).Take(60).Select(x => (a, (ProcUsage?)x))); }
        var room = Math.Max(1, s.Rows - r - 5); var turns = Math.Max(1, (lines.Count + room - 1) / room); d.Turn = Math.Clamp(d.Turn, 0, turns - 1); var from = d.Turn * room; var rows = d.Rows();
        var box = s.Box(0, r, s.Cols, s.Rows - r, new[] { Bold(p.Load switch { "busy" => "BUSY ONES", "heavy" => "ONES USING LOTS OF MEMORY", _ => "WHAT'S RUNNING" }) }, new[] { Half(lines.Count == 0 ? "none" : $"{from + 1}-{Math.Min(lines.Count, from + room)} of {lines.Count}") }, Lit.Normal);
        // the filter sits in the last row, where it doesn't move
        if (!d.Fields.TryGetValue("filter", out var field)) { d.Fields["filter"] = field = Ui.Field(p.Words, "Name of an app"); field.TextChanged += (_, _) => { d.Turn = 0; d.Cursor = 0; p.Words = field.Text; }; }
        if (field.Parent is Panel was) was.Children.Remove(field);
        var last = s.Rows - 2; s.T(2, last, Bold("F"), Half(" Filter ")); s.Put(field, 11 * CW, last * CH, 24 * CW, CH); d.Letters["F"] = () => field.Focus();
        FrameworkElement more = null!; more = new Bracket("M", p.Load == "all" ? "Show: all" : "Show: some", () => Nav.Open(more, p.More())); s.At(more, 38, last); if (!small) s.TR(s.Cols - 2, last, Half("SPACE shows an app's processes."));
        int end = s.Cols - 2, mem = end - 11, spark = mem - 26, cpu = small ? mem - 12 : spark - 4, name = 2;
        void Top(int right, string title, string key) { var on = p.SortedBy == key; var h = new Press(Part.Head, Line(1, on ? Bold(title) : Half(title)), () => p.Sort(key), $"Sort by {title}") { Height = CH, Padding = new Thickness(0) }.Lamp(); s.At(h, right < 0 ? -right : right - title.Length, r + 1); if (on) s.Sign(right < 0 ? -right + title.Length + 1 : right + 1, r + 1, "down", Lit.Bold); }
        Top(-name, "App", "name"); Top(cpu, "Processor", "cpu"); Top(mem, "Memory", "memory"); if (!small) s.T(spark, r + 1, Half("Last minute")); s.Rule(box, r + 2);
        void Sort() => p.Sort(p.SortedBy switch { "memory" => "cpu", "cpu" => "name", _ => "memory" }); (AppUsage app, ProcUsage? proc)? Lit_() => lines.Count == 0 ? null : lines[Math.Clamp(from + d.Cursor, 0, lines.Count - 1)];
        void Quit() { if (Lit_() is not { } l || l.app.IsSystem) return; if (l.proc != null) p.End(l.app, l.proc); else p.Quit(l.app); } d.Letters["Q"] = Quit; d.Letters["S"] = Sort;
        foreach (var ((a, proc), i) in lines.Skip(from).Take(room).Select((l, i) => (l, i)))
        {
            void Flip() { d.Cursor = i; p.Open(a); } var label = proc != null ? $"   {proc.Name}, {proc.Pid}" : a.IsSystem ? "Windows" : a.Name; double c = proc?.Cpu ?? a.Cpu; var b = proc?.Memory ?? a.Memory;
            var row = s.Row(box, r + 3 + i, 1, rows, $"{label.Trim()}, {c:0.0}%, {Fmt.Ram(b)}", Flip, q =>
            {
                q.T(name, 0, proc == null ? c > 50 ? Bold("! " + label) : Plain(Fit(label, cpu - 14)) : Half(Fit(label, cpu - 14))); q.TR(cpu, 0, proc == null ? Plain($"{c:0.0}%") : Half($"{c:0.0}%")); q.TR(mem, 0, proc == null ? Bold(Fmt.Ram(b)) : Half(Fmt.Ram(b)));
                if (!small && proc == null) { var v = Bucket(a.History, 14); q.Chart(spark, 0.05, 0.86, v, 0, Math.Max(12, v.Max())); }
                if (a.IsSystem) return; var word = proc != null ? "End" : "Quit"; var k = new Bracket("Q", word, () => { d.Cursor = i; Quit(); }, $"{word} {label.Trim()}"); if (i != d.Cursor) k.NoKey(true); q.At(k, end - k.Width / CW, 0);
            }, Flip); row.ContextMenu = p.MenuFor(a);
        }
        if (lines.Count == 0) { s.T(2, r + 3, Bold("No app by that name is running.")); s.T(2, r + 4, Half("Try fewer letters.")); }
        if (d.Turn < turns - 1) d.Next = () => { d.Turn++; d.Cursor = 0; Again(); }; if (d.Turn > 0) d.Prior = () => { d.Turn--; d.Cursor = 0; Again(); };
        d.Help.Add(("ud", "Move", null)); d.Help.Add(("Q", "Quit the lit app", Quit)); d.Help.Add(("SPACE", "Its processes", null)); d.Help.Add(("S", $"Sort: {(p.SortedBy == "cpu" ? "processor" : p.SortedBy)}", Sort)); d.Help.Add(("F", "Filter", d.Letters["F"])); if (turns > 1) d.Help.Add(("PgDn", "More", d.Next));
    });

    // MARK: Hardware

    public static UIElement Hardware(HardwarePage p, Deck d) => Page(d, "TDN", s =>
    {
        var small = Small; var lines = p.Lines; var net = Vitals.Snap; var rows = d.Rows(); void Net() => NetDetail.Show(p.Shell); d.Letters["T"] = () => p.Shell.Go("tool:sensors"); d.Letters["D"] = () => p.Shell.Go("tool:diskhealth"); d.Letters["N"] = Net;
        lines.Add(new Reading("net", "Network", Math.Min(1, (net.NetIn + net.NetOut) / 12_500_000), null, false, false, Fmt.Rate(net.NetIn), "coming in", $"{Fmt.Rate(net.NetOut)} going out", "The bar is full at 100 megabits a second.", Net));
        var r = Head(s, "Hardware", new[] { Plain(p.Sentence) }, new[] { Half($"{HeartPage.OnFor}. {HeartPage.Since}.") }); var facts = p.Parts; var wear = p.Wear; var tall = s.Rows - r;
        var gap = !small && tall >= lines.Count + 2 + Math.Max(facts.Count, wear.Count) + 2 + 2 ? 1 : 0; var show = small ? Math.Min(lines.Count, tall - 2) : lines.Count; var bh = show + 2 + gap; var box = s.Box(0, r, s.Cols, bh, new[] { Half("HOW HARD IT'S WORKING") });
        foreach (var (l, i) in lines.Take(show).Select((l, i) => (l, i)))
        {
            d.Digits[i + 1] = () => l.Open?.Invoke(); var whoW = small ? 0 : 42; var who = l.Who.Split(" is using the most") is { Length: 2 } m ? "Mostly " + m[0] : l.Who; int bar = 16, vx = s.Cols - 2 - whoW - 2, bw = Math.Max(5, vx - 24 - bar);
            s.Row(box, r + 1 + i, 1, rows, $"{l.Name}, {l.Value} {l.Of}. {l.Who}", () => l.Open?.Invoke(), q => { q.T(2, 0, Bold($"{i + 1}"), Plain($" {(l.Past ? "! " : "")}{l.Name}")); q.Bar(bar, 0, bw, l.Fraction, mark: l.Mark); q.TR(vx, 0, Bold(l.Value), Plain(l.Of.Length > 0 ? " " + l.Of : "")); if (!small) q.T(vx + 3, 0, Half(Fit(who, whoW - 3))); }).ToolTip = l.Tip;
        }
        d.Help.Add(($"1-{show}", "What's behind it", null)); d.Help.Add(("T", "Temperatures and Fans", d.Letters["T"])); d.Help.Add(("D", "Drive Health", d.Letters["D"])); d.Help.Add(("N", "Network", Net));
        r += bh; tall = s.Rows - r; if (tall < 4) return; var left = small ? s.Cols : s.Cols / 2;
        void Facts(int c, int w, string title, List<(string name, string value)> l) { var n = Math.Min(l.Count, tall - 2); s.Box(c, r, w, tall, new[] { Half(title) }); foreach (var (f, i) in l.Take(n).Select((f, i) => (f, i))) { s.T(c + 2, r + 1 + i, Half(f.name)); var x = small ? 16 : Math.Max(14, l.Max(q => q.name.Length) + 2); s.T(c + 2 + x, r + 1 + i, Fit(f.value, w - x - 4)); } }
        Facts(0, left, "WHAT'S INSIDE", facts); if (!small) Facts(left, s.Cols - left, "HOW IT'S HELD UP", wear);
    });

    // MARK: Files, from the page's own pieces

    public static FrameworkElement Files(FilesSpec f, Deck d)
    {
        d.Wide = true; var shell = TriageApplication.Current?.Main; var view = shell?.View as Terminal; var page = shell?.Page as FilesPage; var two = f.Panes.Count > 1;
        var g = new Grid(); g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(2 * CH) }); g.RowDefinitions.Add(new RowDefinition()); foreach (var _ in new int[3]) g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); g.ColumnDefinitions[1].Width = new GridLength(1, GridUnitType.Star);
        var tops = f.Panes.Select(p => p.head as PaneTop).ToList(); var head = tops.FirstOrDefault(t => t?.Active == true) ?? tops[0]; if (head != null) { Grid.SetColumnSpan(head, 3); g.Children.Add(head); }

        // the folders, by name alone, with a mark at the one that's open
        FrameworkElement? places = null;
        if (f.Places is ScrollViewer { Content: Panel list } sv)
        {
            list.Margin = default;
            foreach (FrameworkElement e in list.Children)
            {
                if (e is TextBlock t) { t.Margin = new Thickness(CW, CH, 0, 0); if (t.Text == "This PC") t.Text = "Locations"; else if (t.Text == "Network") t.Visibility = Visibility.Collapsed; continue; }
                if (e is not Press b) continue; b.Lamp();
                Panel? Named(object? o) => o is Spaced q ? q : o is DockPanel k ? k.Children.OfType<Spaced>().FirstOrDefault() : null;
                if (b.Content is DockPanel dp && dp.Children.OfType<TextBlock>().FirstOrDefault() is { } room) { room.Text = room.Text.Replace(" free", ""); room.Margin = new Thickness(CW, 0, 0, 0); }
                if (Named(b.Content) is { } row && row.Children.Count > 1) { row.Children.RemoveAt(0); ((FrameworkElement)row.Children[0]).Margin = default; }
                if (b.Content is Spaced add) { b.Content = Line(1, Half("+ Add Folder")); }
            }
            places = new BoxPanel(sv, new[] { Half("FOLDERS") }, pad: new Thickness(CW, CH, CW, CH)); Grid.SetRow(places, 1); g.Children.Add(places); sv.HorizontalAlignment = HorizontalAlignment.Stretch;
        }
        var middle = new Grid { Margin = new Thickness(8, 0, 0, 0) }; Grid.SetRow(middle, 1); Grid.SetColumn(middle, 1); g.Children.Add(middle);
        for (var i = 0; i < f.Panes.Count; i++)
        {
            middle.ColumnDefinitions.Add(new ColumnDefinition()); var on = !two || tops[i]?.Active == true; var name = (tops[i]?.Title ?? "Files").ToUpperInvariant();
            var b = new BoxPanel(f.Panes[i].list, new[] { on ? Bold(name) : Half(name) }, at: on ? Lit.Normal : Lit.Half, pad: new Thickness(4, CH, 4, CH)) { Margin = new Thickness(i > 0 ? 8 : 0, 0, 0, 0) }; Grid.SetColumn(b, i); middle.Children.Add(b);
        }
        BoxPanel? seen = null; if (f.Preview is { } pre) { seen = new BoxPanel(pre, new[] { Half("PREVIEW") }, pad: new Thickness(2 * CW, CH, 0, CH)) { Margin = new Thickness(8, 0, 0, 0) }; Grid.SetRow(seen, 1); Grid.SetColumn(seen, 2); g.Children.Add(seen); }

        // the preview's pieces, on the grid
        void Dress()
        {
            if (f.Preview?.Child is not ScrollViewer { Content: StackPanel v } scroll) return; v.Margin = new Thickness(0, 0, CW, 0); scroll.Margin = new Thickness(0, 0, -4, 0);
            foreach (FrameworkElement e in v.Children)
                switch (e)
                {
                    case Box w: w.Height = 5 * CH - 8; w.Margin = new Thickness(0, 6, CW, 2); break;
                    case Border { Height: < 3 } l: l.Height = 2; l.Margin = new Thickness(0, CH / 2 - 1, 0, CH / 2 - 1); break;
                    case Bracket b: b.HorizontalAlignment = HorizontalAlignment.Left; b.Margin = new Thickness(0, CH, 0, 0); break;
                    default: e.Margin = default; e.HorizontalAlignment = e is TextBlock ? HorizontalAlignment.Left : e.HorizontalAlignment; break;
                }
        }
        void Say() { if (head?.Say is { } t && page != null) { t.Inlines.Clear(); t.Text = page.Summary; t.Foreground = Ink(Lit.Half); } }
        void Keys()
        {
            var some = f.Picked(); d.Help.Clear(); d.Help.Add(("ud", "Move", null)); d.Letters.Remove("D"); d.Letters.Remove("R"); d.Letters.Remove("C");
            if (some && view != null) { d.Letters["D"] = () => view.PassOn(Key.Delete); d.Letters["R"] = () => view.PassOn(Key.F2); d.Letters["C"] = () => { if (page?.Active.Selected.FirstOrDefault() is { } x) Advisor.Show(shell!, x); }; d.Help.Add(("SPACE", "Look", () => view.PassOn(Key.Space))); d.Help.Add(("RETURN", "Open", () => view.PassOn(Key.Enter))); d.Help.Add(("D", "Recycle", d.Letters["D"])); d.Help.Add(("R", "Rename", d.Letters["R"])); d.Help.Add(("C", "Can I delete this?", d.Letters["C"])); }
            else d.Help.Add(("PgDn", "More", null)); view?.Again();
        }
        void Fit_() { var w = g.ActualWidth / CW; if (places != null) places.Width = (w < 92 ? 18 : w < 112 ? 22 : 25) * CW; if (seen != null) { seen.Visibility = w < 104 || two ? Visibility.Collapsed : Visibility.Visible; seen.Width = Math.Round(Math.Min(38, w * 0.27)) * CW; } }
        g.SizeChanged += (_, _) => Fit_(); f.Refit = () => { Dress(); Say(); Keys(); }; Dress(); Say(); Keys();
        return g;
    }

    // MARK: A question

    /// "Free Up 9.5 GB", in the middle of a sentence.
    static string Plainly(string s) => string.Join(" ", s.Split(' ').Select(w => w.Length > 1 && char.IsUpper(w[0]) && w.Skip(1).All(char.IsLower) ? char.ToLowerInvariant(w[0]) + w[1..] : w)).Replace("recycle bin", "Recycle Bin").Replace("windows", "Windows");

    /// Double lines, the safe answer lit, and a key for each. RETURN picks the lit one, and ESC goes back.
    public static FrameworkElement Dialog(Question q, Action<string?> done)
    {
        static bool Writes(object? o) => o switch { TextBox or PasswordBox => true, Panel p => p.Children.Cast<object>().Any(Writes), Decorator b => Writes(b.Child), _ => false };
        var asks = q.Buttons.Any(b => b.id == "no") && q.Buttons.Any(b => b.id == "yes"); var writes = asks && Writes(q.Body); var v = new StackPanel { Margin = new Thickness(0, CH, 0, 0) }; var longer = q.Title.Length > 44;
        if (longer) v.Children.Add(Me.Text(q.Title, 13, FontWeights.SemiBold, null, false, true).Also(t => t.Margin = new Thickness(0, 0, 0, CH)));
        foreach (var r in q.Rows)
        {
            var g = new Grid { Margin = new Thickness(2 * CW, 0, 2 * CW, 0) }; foreach (var w in new[] { new GridLength(1, GridUnitType.Auto), new GridLength(1, GridUnitType.Star), new GridLength(1, GridUnitType.Auto) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
            var n = Me.Text(r.Name, 13, FontWeights.SemiBold, null, false, true); n.MinWidth = r.Detail.Length > 0 ? 18 * CW : 0; g.Children.Add(n);
            if (r.Detail.Length > 0) { var t = Me.Text(r.Detail, 13, FontWeights.Normal, Ink(Lit.Half), false, true); t.Margin = new Thickness(CW, 0, 2 * CW, 0); Grid.SetColumn(t, 1); g.Children.Add(t); } if (r.Amount.Length > 0) { var t = Line(1, Bold(r.Amount)); Grid.SetColumn(t, 2); g.Children.Add(t); }
            v.Children.Add(g);
        }
        if (q.Rows.Count > 0) v.Children.Add(new Border { Height = CH });
        if (q.Body != null) v.Children.Add(new Border { Child = q.Body, Margin = new Thickness(0, 0, 0, CH) });
        if (q.Text.Length > 0) v.Children.Add(Me.Text(q.Text, 13, FontWeights.Normal, null, false, true).Also(t => t.Margin = new Thickness(0, 0, 0, CH)));
        if (q.Danger) v.Children.Add(Me.Text("This is for good. It has no Undo.", 13, FontWeights.SemiBold, null, false, true).Also(t => t.Margin = new Thickness(0, 0, 0, CH)));

        var keys = new List<(string key, string what, Action? act)>(); var taken = new HashSet<char>(); var row = new WrapPanel { Margin = new Thickness(2 * CW, 0, 0, 0) }; var buttons = new List<Bracket>();
        var order = asks && !writes ? q.Buttons.OrderBy(b => b.id == "yes" ? 0 : 1).ToList() : q.Buttons; var safe = writes ? "yes" : asks ? "no" : q.Buttons.FirstOrDefault(b => !b.main).id ?? q.Buttons.FirstOrDefault().id;
        foreach (var (id, label, main) in order)
        {
            var words = asks && !writes ? id == "yes" ? "Yes, " + Plainly(label.TrimEnd('…')) : "No, go back" : label; var key = writes ? id == "yes" ? "RETURN" : "ESC" : ""; if (key.Length == 0) foreach (var c in words.ToUpperInvariant()) if (c is >= 'A' and <= 'Z' && taken.Add(c)) { key = c.ToString(); break; }
            var b = new Bracket(key, words, () => done(id)) { Margin = new Thickness(0, 0, 4 * CW, 0) }; if (id == safe) { b.Name = "MainButton"; b.Hot = !writes; } b.GotKeyboardFocus += (_, _) => { foreach (var x in buttons) x.Hot = x == b; }; buttons.Add(b); row.Children.Add(b); keys.Add((key, words, () => done(id)));
        }
        v.Children.Add(row); if (!writes) { if (q.Buttons.Count > 1) keys.Add(("lr", "Move", null)); keys.Add(("RETURN", "Pick the lit one", null)); keys.Add(("ESC", "Go back", () => done(null))); }
        var box = new BoxPanel(Ui.Scroller(v), longer ? new[] { Half(q.From.ToUpperInvariant()) } : new[] { Bold(q.Title.ToUpperInvariant()) }, at: Lit.Normal, twice: true, pad: new Thickness(4 * CW, CH, 4 * CW, 2 * CH)) { MaxWidth = Math.Max(q.Width + 220, 520), VerticalAlignment = VerticalAlignment.Center };
        // one blank column of glass around it, so it stands clear of the page
        var hold = new Border { Background = Ink(Lit.Glass), Padding = new Thickness(CW, 0, CW, 0), Child = box, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(20) };
        var whole = new Grid { Children = { hold, new Border { IsHitTestVisible = false } } };
        whole.PreviewKeyDown += (_, e) =>
        {
            if (!writes && PhosphorSkin.LetterOf(e) is { } l && buttons.FirstOrDefault(b => b.Key == l) is { } hit) { e.Handled = true; hit.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Primitives.ButtonBase.ClickEvent, hit)); }
            if (e.Key is Key.Left or Key.Right && buttons.FindIndex(b => b.IsKeyboardFocused) is >= 0 and var at) { e.Handled = true; buttons[Math.Clamp(at + (e.Key == Key.Right ? 1 : -1), 0, buttons.Count - 1)].Focus(); }
        };
        whole.SetValue(TextBlock.LineHeightProperty, CH); whole.SetValue(TextBlock.LineStackingStrategyProperty, LineStackingStrategy.BlockLineHeight);
        Terminal? on = null; whole.Loaded += (_, _) => { if (Window.GetWindow(whole) is null or Shell && TriageApplication.Current?.Main?.View is Terminal t) { on = t; t.Ask(keys); } }; whole.Unloaded += (_, _) => on?.Ask(null);
        AutomationProperties.SetName(whole, q.Title); return whole;
    }
}
