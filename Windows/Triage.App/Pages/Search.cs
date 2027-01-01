using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Triage.App;

/// Something you can do from the search box.
public sealed record SearchCommand(string Id, string Title, string Subtitle, string Symbol, string[] Keywords, Action Run);

public static class SearchCommands
{
    public static List<SearchCommand> All(Shell shell)
    {
        void Say(string s) => shell.Toast(s);
        var c = new List<SearchCommand>
        {
            new("home", "Home", "Back to the start", "home", new[] { "home", "triage", "open" }, () => shell.Go("home")),
            new("heart", "Heart", "How hard this PC is working", "heart", new[] { "heart", "slow", "why", "performance", "cpu", "memory", "ram", "activity", "hardware", "battery", "temperature" }, () => shell.Go("heart")),
            new("hardware", "Hardware", "What's inside this PC", "hardware", new[] { "hardware", "specs", "processor", "graphics", "inside", "about" }, () => shell.Go("hardware")),
            new("apps", "Apps", "What's running, and Quit", "square.grid.2x2.fill", new[] { "apps", "running", "processes", "task", "manager" }, () => shell.Go("apps")),
            new("files", "Files", "The file manager", "folder.fill", new[] { "files", "explorer", "folder", "browse" }, () => shell.Go("files")),
            new("settings", "Settings", $"Themes, {Phone.Word} access, readings", "gearshape", new[] { "settings", "preferences", "options", "customize" }, () => shell.Go("settings")),
            new("idle", "Quit Idle Apps", "Apps with no window open give their memory back", "memorychip", new[] { "quit", "idle", "free", "memory", "ram" }, () =>
            {
                var idle = Vitals.Apps.Where(a => !a.IsSystem && a.Memory > 150_000_000 && a.Processes.All(p => { try { return Process.GetProcessById(p.Pid).MainWindowHandle == IntPtr.Zero; } catch { return true; } })).ToList();
                foreach (var a in idle) Monitor.Shared.Quit(a);
                Say(idle.Count == 0 ? "No idle apps right now." : $"Quit {ToolPages.Plural(idle.Count, "idle app")}.");
            }),
            new("hidden", "Show or Hide Hidden Files", "Files Windows keeps out of sight", "eye", new[] { "hidden", "dot", "files", "show" }, () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); shell.Go("files"); }),
            new("wifi-on", "Turn Wi-Fi On", "", "wifi", new[] { "wifi", "wi-fi", "on", "internet" }, () => { WiFi.Shared.SetPower(true); Say("Wi-Fi is on."); }),
            new("wifi-off", "Turn Wi-Fi Off", "", "wifi", new[] { "wifi", "wi-fi", "off" }, () => { WiFi.Shared.SetPower(false); Say("Wi-Fi is off."); }),
            new("bt", "Bluetooth Settings", "Pair and turn Bluetooth on or off", "network", new[] { "bluetooth", "airpods", "on", "off" }, () => Platform.Open("ms-settings:bluetooth")),
            new("mute", "Mute or Unmute", "All sound", "speaker.wave.2", new[] { "mute", "unmute", "sound", "silence" }, () => { Mixer.Shared.Refresh(); Mixer.Shared.SetMute(!Mixer.Shared.Muted); Say(Mixer.Shared.Muted ? "The sound is off." : "The sound is on."); }),
            new("recycle", "Empty the Recycle Bin", "", "trash", new[] { "empty", "trash", "recycle", "bin" }, () =>
            {
                if (!Ui.Confirm("Empty the Recycle Bin?", "Everything in it is gone for good. You can't undo this.", "Empty Recycle Bin", danger: true)) return;
                Platform.EmptyRecycleBin(); Say("The Recycle Bin is empty.");
            }),
            new("sleep", "Sleep", "Put the PC to sleep", "power", new[] { "sleep", "suspend" }, Platform.SleepPC),
            new("pair", $"Pair {Phone.A}", $"Remote access from Triage on your {Phone.Word}", "iphone", new[] { "iphone", "phone", "pair", "remote" }, () => shell.Go("settings:iphone")),
            new("ai-alerts", "When an AI Needs You", "A tap on your phone, with Approve and Deny", "iphone", new[] { "iphone", "alerts", "alert", "claude", "codex", "ai", "notify", "ping", "away" }, () => shell.Go("settings:ai")),
        };
        foreach (var t in Tools.All)
            c.Add(new("tool-" + t.Id, t.Title, t.Blurb, t.Id, t.Title.ToLowerInvariant().Split(' ').Append(t.Id).ToArray(), () => shell.Go(Tools.Route(t))));
        foreach (var th in AppTheme.All)
            c.Add(new("theme-" + th.Id, $"Switch to {th.Name}", th.Era, "appearance",
                new[] { "theme", "look", "appearance", "skin" }.Concat(th.Name.ToLowerInvariant().Split(' ')).Append(th.Id).ToArray(), () => Theme.ID = th.Id));
        return c;
    }

    /// 0 Do this, 2 Tools, 3 Settings (files come between, as 1).
    public static int Group(SearchCommand c) => c.Id.StartsWith("theme-") || c.Id is "settings" or "pair" or "ai-alerts" or "bt" ? 3 : c.Id.StartsWith("tool-") || c.Id is "home" or "heart" or "apps" or "files" or "hardware" ? 2 : 0;
    public static readonly string[] Groups = { "Do this", "Files", "Tools", "Settings" };

    /// Which row Return opens: the one called what was typed, else one that starts with it, else the first. Things to do are listed
    /// first, and "apps" must open Apps, not quit them.
    public static int First(IReadOnlyList<string> titles, string typed)
    {
        var q = typed.Trim(); if (q.Length == 0) return 0;
        for (var i = 0; i < titles.Count; i++) if (titles[i].Equals(q, StringComparison.OrdinalIgnoreCase)) return i;
        for (var i = 0; i < titles.Count; i++) if (titles[i].StartsWith(q, StringComparison.OrdinalIgnoreCase)) return i;
        return 0;
    }

    /// Commands whose words cover what was typed. "quit chrome" and "volume 30" are built on the fly.
    public static List<SearchCommand> Match(string raw, Shell shell)
    {
        var q = raw.Trim().ToLowerInvariant();
        if (q.Length < 2) return new();
        var words = q.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var o = new List<SearchCommand>();
        if (Skin.Current.Command(raw.Trim(), shell) is { } own) o.Add(own);
        if (words.Length >= 2 && words[0] is "quit" or "close" or "kill" or "force")
        {
            var name = string.Join(" ", words.Skip(1).Where(w => w != "quit"));
            var force = words[0] is "force" or "kill";
            foreach (var a in Vitals.Apps.Where(a => !a.IsSystem && a.Name.ToLowerInvariant().Contains(name) && a.Name != "Triage").Take(4))
                o.Add(new("quit-" + a.Id, $"{(force ? "Force Quit" : "Quit")} {a.Name}", "Running now", "close", Array.Empty<string>(), () => { Monitor.Shared.Quit(a, force); shell.Toast($"{a.Name} was asked to quit."); }));
        }
        if (words.Length == 2 && words[0] is "volume" or "vol" && int.TryParse(words[1], out var v) && v is >= 0 and <= 100)
            o.Add(new("vol", $"Set the Volume to {v}%", "All sound", "speaker.wave.2", Array.Empty<string>(), () => { Mixer.Shared.SetMaster(v / 100f); shell.Toast($"The volume is {v}%."); }));
        if (words.Length == 2 && words[0] == "theme")
            foreach (var th in AppTheme.All.Where(t => t.Id.StartsWith(words[1]) || t.Name.ToLowerInvariant().StartsWith(words[1])))
                o.Add(new("theme-" + th.Id, $"Switch to {th.Name}", th.Era, "appearance", Array.Empty<string>(), () => Theme.ID = th.Id));
        var scored = All(shell).Select(c =>
        {
            var hay = (c.Title.ToLowerInvariant() + " " + string.Join(" ", c.Keywords)).Split(' ', StringSplitOptions.RemoveEmptyEntries);
            if (!words.All(w => hay.Any(h => h.StartsWith(w)))) return (c, -1);
            var lead = c.Title.ToLowerInvariant().StartsWith(q) ? 2 : c.Keywords.Any(k => k.StartsWith(words[0])) ? 1 : 0;
            return (c, lead);
        }).Where(x => x.Item2 >= 0).OrderByDescending(x => x.Item2).Select(x => x.c);
        o.AddRange(scored.Where(s => o.All(x => x.Id != s.Id)));
        return o.GroupBy(Group).SelectMany(g => g.Take(4)).OrderBy(Group).ToList();
    }
}

/// "100 usd to eur", "$50 in rubles", "€20" (same words and rate source as the Mac).
public static class Currency
{
    static readonly Dictionary<string, string> Names = new()
    {
        ["$"] = "USD", ["usd"] = "USD", ["dollar"] = "USD", ["dollars"] = "USD", ["bucks"] = "USD", ["us$"] = "USD",
        ["€"] = "EUR", ["eur"] = "EUR", ["euro"] = "EUR", ["euros"] = "EUR",
        ["£"] = "GBP", ["gbp"] = "GBP", ["pound"] = "GBP", ["pounds"] = "GBP", ["quid"] = "GBP",
        ["¥"] = "JPY", ["jpy"] = "JPY", ["yen"] = "JPY",
        ["₽"] = "RUB", ["rub"] = "RUB", ["ruble"] = "RUB", ["rubles"] = "RUB", ["roubles"] = "RUB", ["рубль"] = "RUB", ["рублей"] = "RUB", ["руб"] = "RUB",
        ["cad"] = "CAD", ["aud"] = "AUD", ["chf"] = "CHF", ["franc"] = "CHF", ["francs"] = "CHF", ["cny"] = "CNY", ["yuan"] = "CNY", ["rmb"] = "CNY",
        ["inr"] = "INR", ["rupee"] = "INR", ["rupees"] = "INR", ["mxn"] = "MXN", ["peso"] = "MXN", ["pesos"] = "MXN", ["ils"] = "ILS", ["shekel"] = "ILS", ["shekels"] = "ILS",
        ["uah"] = "UAH", ["hryvnia"] = "UAH", ["krw"] = "KRW", ["won"] = "KRW", ["brl"] = "BRL", ["real"] = "BRL", ["try"] = "TRY", ["lira"] = "TRY",
        ["sek"] = "SEK", ["nok"] = "NOK", ["dkk"] = "DKK", ["pln"] = "PLN", ["zloty"] = "PLN", ["hkd"] = "HKD", ["sgd"] = "SGD", ["nzd"] = "NZD", ["kzt"] = "KZT", ["gel"] = "GEL", ["aed"] = "AED",
    };
    static bool fetching;
    static readonly Regex Re = new(@"^([$€£¥₽]|us\$)?\s*(\d+(?:\.\d+)?)\s*([a-zа-я$€£¥₽]+)?\s*(?:to|in|into|as|=|->|→|в)?\s*([a-zа-я$€£¥₽]+)?$");

    public static (double amount, string from, string to)? Parse(string raw)
    {
        var s = raw.ToLowerInvariant().Replace(",", "").Trim();
        var m = Re.Match(s);
        if (!m.Success || !double.TryParse(m.Groups[2].Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var amount)) return null;
        string? N(Group g) => g.Success && Names.TryGetValue(g.Value, out var v) ? v : null;
        var from = N(m.Groups[1]) ?? N(m.Groups[3]);
        if (from == null) return null;
        var toWord = m.Groups[1].Success ? (m.Groups[4].Success ? m.Groups[4] : m.Groups[3]) : m.Groups[4];
        var to = N(toWord) ?? (from == "USD" ? "EUR" : "USD");
        return to == from ? null : (amount, from, to);
    }

    public static (string text, string caption)? Convert((double amount, string from, string to) r, Action then)
    {
        var rates = Store.Load<Dictionary<string, double>>("fx.json");
        var age = Time.Now - Store.Dbl("fx.time", 0);
        if (rates == null || age > 6 * 3600) Refresh(then);
        if (rates == null || !rates.TryGetValue(r.from, out var a) || !rates.TryGetValue(r.to, out var b) || a <= 0) return null;
        var rate = b / a; var value = r.amount * rate;
        var text = value.ToString(value < 1 ? "N4" : "N2", CultureInfo.CurrentCulture) + " " + r.to;
        var mins = (int)(age / 60);
        var when = mins < 2 ? "just now" : mins < 120 ? $"{mins} minutes ago" : $"{mins / 60} hours ago";
        return (text, $"{r.amount:0.##} {r.from} in {r.to}. 1 {r.from} is {rate:0.0000} {r.to}, checked {when}.");
    }

    static void Refresh(Action then)
    {
        if (fetching) return;
        fetching = true;
        Task.Run(async () =>
        {
            try
            {
                using var h = new HttpClient { Timeout = TimeSpan.FromSeconds(8) };
                var j = JsonNode.Parse(await h.GetStringAsync("https://open.er-api.com/v6/latest/USD"))!["rates"]!.AsObject();
                Store.Save("fx.json", j.ToDictionary(kv => kv.Key, kv => kv.Value!.GetValue<double>()));
                Store.Set("fx.time", Time.Now);
                Application.Current.Dispatcher.BeginInvoke(then);
            }
            catch { }
            finally { fetching = false; }
        });
    }
}

/// The search model the header box and the Search page share (like the Mac's SmartSearch engine).
public sealed class SearchEngine
{
    public static readonly SearchEngine Shared = new();
    public string Text { get; private set; } = "";
    public SmartQuery Parsed { get; private set; } = new();
    public string? Answer, AnswerCaption;
    public List<SearchCommand> Commands = new();
    public List<SearchHit> Hits = new();
    public bool Searching;
    public event Action? Changed;
    CancellationTokenSource? cts;
    readonly DispatcherTimer debounce = new() { Interval = TimeSpan.FromMilliseconds(160) };
    Shell? shell;

    SearchEngine() { debounce.Tick += (_, _) => { debounce.Stop(); Run(); }; }

    public void Set(string text, Shell s) { shell = s; Text = text; debounce.Stop(); debounce.Start(); }

    public List<string> History => Store.Load<List<string>>("search-history.json") ?? new();

    public void Remember(string q)
    {
        if (string.IsNullOrWhiteSpace(q)) return;
        var h = History; h.Remove(q); h.Insert(0, q);
        Store.Save("search-history.json", h.Take(12).ToList());
    }

    public void Run()
    {
        cts?.Cancel();
        var text = Text;
        var q = SmartParser.Parse(text);
        Parsed = q;
        Answer = q.Math != null && Calc.Evaluate(q.Math) is double v ? Format(v) : null;
        AnswerCaption = null;
        if (Answer == null && Currency.Parse(text) is { } fx && Currency.Convert(fx, Run) is { } r) { Answer = r.text; AnswerCaption = r.caption; }
        Commands = shell == null ? new() : SearchCommands.Match(text, shell);
        Hits = new();
        if (AnswerCaption != null) { Searching = false; Changed?.Invoke(); return; }
        var my = cts = new CancellationTokenSource();
        Searching = true;
        Changed?.Invoke();
        Task.Run(() =>
        {
            List<SearchHit> hits;
            try
            {
                hits = string.IsNullOrWhiteSpace(text) ? Recents() : q.HasCriteria ? FileSearch.Run(q, 400, my.Token) : new();
            }
            catch { hits = new(); }
            if (my.IsCancellationRequested) return;
            Application.Current.Dispatcher.BeginInvoke(() => { if (my != cts) return; Hits = hits; Searching = false; Changed?.Invoke(); });
        });
    }

    /// Recently used files (Windows keeps shortcuts to them in Recent).
    internal static List<SearchHit> Recents(int most = 30)
    {
        var dir = Environment.GetFolderPath(Environment.SpecialFolder.Recent);
        var o = new List<SearchHit>();
        foreach (var lnk in new DirectoryInfo(dir).EnumerateFiles("*.lnk").OrderByDescending(f => f.LastWriteTimeUtc).Take(60))
        {
            var target = Shortcut.Target(lnk.FullName);
            if (target == null || !File.Exists(target) && !Directory.Exists(target)) continue;
            var isDir = Directory.Exists(target);
            var fi = new FileInfo(target);
            o.Add(new SearchHit(Path.GetFileName(target), target, isDir ? 0 : fi.Length, new DateTimeOffset(fi.LastWriteTimeUtc).ToUnixTimeSeconds(), new DateTimeOffset(lnk.LastWriteTimeUtc).ToUnixTimeSeconds(), isDir));
            if (o.Count >= most) break;
        }
        return o;
    }

    public static string Format(double v) =>
        Math.Abs(v - Math.Round(v)) < 1e-9 && Math.Abs(v) < 1e15 ? Math.Round(v).ToString("N0", CultureInfo.CurrentCulture) : v.ToString("#,0.########", CultureInfo.CurrentCulture);
}

/// Resolve .lnk files (the Recent folder is full of them).
public static class Shortcut
{
    public static string? Target(string lnk)
    {
        try
        {
            var t = Type.GetTypeFromProgID("WScript.Shell");
            if (t == null) return null;
            dynamic sh = Activator.CreateInstance(t)!;
            var s = sh.CreateShortcut(lnk);
            string p = s.TargetPath;
            return string.IsNullOrEmpty(p) ? null : p;
        }
        catch { return null; }
    }
}

/// The search field, on every page. Results drop below as you type, in groups; Return does the first one.
public sealed class SearchBox : Grid
{
    readonly TextBox box; readonly Shell shell;
    readonly System.Windows.Controls.Primitives.Popup drop; readonly StackPanel list = new();
    readonly List<(RowBox row, Action act)> rows = new(); int at; bool quiet;

    /// `keys`: show Ctrl+K at the end. `hint` null: the usual words.
    public SearchBox(Shell shell, string? hint = null, bool keys = true)
    {
        this.shell = shell;
        box = Ui.Field("", hint ?? "Find a file, or say what you want done"); box.HorizontalAlignment = HorizontalAlignment.Stretch; Aid.SetSign(box, "search");
        Children.Add(box);
        if (keys)
        {
            var k = Ui.T("Ctrl+K", 11, color: Look.Secondary); k.HorizontalAlignment = HorizontalAlignment.Right; k.VerticalAlignment = VerticalAlignment.Center; k.Margin = new Thickness(0, 0, 14, 0); k.IsHitTestVisible = false; Children.Add(k);
            var words = Ui.T(Aid.GetHint(box), 13); words.Measure(new Size(double.PositiveInfinity, 100)); var need = words.DesiredSize.Width + 110;
            void Show() => k.Visibility = box.Text.Length > 0 || box.IsKeyboardFocused || ActualWidth > 0 && ActualWidth < need ? Visibility.Collapsed : Visibility.Visible;
            box.TextChanged += (_, _) => Show(); box.GotKeyboardFocus += (_, _) => Show(); box.LostKeyboardFocus += (_, _) => Show(); SizeChanged += (_, _) => Show();
        }
        drop = new() { PlacementTarget = this, Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom, StaysOpen = true, AllowsTransparency = true, VerticalOffset = 4, Focusable = false };
        drop.Child = new Box(Part.Menu, Ui.Scroller(list).Also(x => x.MaxHeight = 560));
        box.TextChanged += (_, _) => { quiet = false; if (box.IsKeyboardFocused) SearchEngine.Shared.Set(box.Text, shell); if (box.Text.Trim().Length == 0) Close(); };
        box.GotKeyboardFocus += (_, _) => { if (box.Text.Trim().Length > 0) Draw(); };
        box.LostKeyboardFocus += (_, _) => { if (!drop.IsMouseOver) Close(); };
        box.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Enter) { if (rows.Count > 0 && drop.IsOpen) rows[at].act(); else if (box.Text.Trim().Length > 0) Everything(); e.Handled = true; }
            else if (e.Key is Key.Down or Key.Up && rows.Count > 0) { if (!drop.IsOpen) { quiet = false; Draw(); e.Handled = true; return; } Pick(Math.Clamp(at + (e.Key == Key.Down ? 1 : -1), 0, rows.Count - 1)); e.Handled = true; }
            else if (e.Key == Key.Escape) { if (box.Text.Length == 0 && shell.Page?.MoveFocus(new TraversalRequest(FocusNavigationDirection.First)) != true) shell.Rest(); box.Text = ""; Close(); e.Handled = true; }
        };
        void Changed() { if (IsLoaded && !quiet && box.IsKeyboardFocused && box.Text.Trim().Length > 0) Draw(); }
        void Away(object? s, EventArgs e) => Close();
        Loaded += (_, _) => { SearchEngine.Shared.Changed += Changed; shell.Deactivated += Away; shell.LocationChanged += Away; };
        Unloaded += (_, _) => { SearchEngine.Shared.Changed -= Changed; shell.Deactivated -= Away; shell.LocationChanged -= Away; Close(); };
    }

    void Close() => drop.IsOpen = false;
    void Everything() { Close(); quiet = true; shell.Go("search"); if (shell.Route == "search") SearchEngine.Shared.Set(box.Text, shell); }
    void Pick(int i) { if (rows.Count == 0) return; rows[Math.Min(at, rows.Count - 1)].row.On = false; at = i; rows[at].row.On = true; rows[at].row.BringIntoView(); }

    void Draw()
    {
        var e = SearchEngine.Shared; list.Children.Clear(); rows.Clear(); at = 0; var named = new List<string>();
        void Row(UIElement icon, string title, string note, Action act)
        {
            var d = new DockPanel(); ((FrameworkElement)icon).Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(icon, Dock.Left); d.Children.Add(icon);
            d.Children.Add(Ui.V(0, Ui.T(title, 13), note.Length > 0 ? Ui.T(note, 11, color: Look.Secondary) : null!).Also(v => v.VerticalAlignment = VerticalAlignment.Center));
            void Do() { Close(); e.Remember(box.Text.Trim()); act(); if (shell.Route != "search") box.Text = ""; }
            var r = new RowBox { Child = d, Padding = new Thickness(10, 6, 10, 6), MinHeight = Skin.Current.HeightOf(Part.Row) }.Does(Do);
            System.Windows.Automation.AutomationProperties.SetName(r, title); rows.Add((r, Do)); named.Add(title); list.Children.Add(r);
        }
        void Head(string t) => list.Children.Add(Ui.Caps(t).Also(x => x.Margin = new Thickness(10, list.Children.Count == 0 ? 4 : 12, 0, 4)));
        if (e.Answer is { } a) Row(Ui.Icon("check", 16, Look.Accent), a, e.AnswerCaption ?? "Return copies the answer", () => { Clipboard.SetText(a); shell.Toast($"Copied {a}."); });
        for (var g = 0; g < SearchCommands.Groups.Length; g++)
        {
            if (g == 1)
            {
                if (e.Hits.Count == 0) continue;
                Head("Files"); foreach (var h in e.Hits.Take(4)) Row(Ui.FileIcon(h.Path, h.Dir), h.Name, Platform.Tilde(Path.GetDirectoryName(h.Path) ?? ""), () => SearchPage.Open(shell, h));
                continue;
            }
            var l = e.Commands.Where(c => SearchCommands.Group(c) == g).ToList(); if (l.Count == 0) continue;
            Head(SearchCommands.Groups[g]); foreach (var c in l) Row(Ui.Icon(c.Symbol, 16, Look.Accent), c.Title, c.Subtitle, c.Run);
        }
        if (rows.Count == 0) list.Children.Add(Ui.T(e.Searching ? "Looking" : "Nothing found. Try fewer words.", 13, color: Look.Secondary).Also(t => t.Margin = new Thickness(10, 8, 10, 8)));
        else if (e.Hits.Count > 4) { list.Children.Add(new Border { Height = 8 }); Row(Ui.Icon("search", 16, Look.Secondary), $"See All {e.Hits.Count:N0} Files", "", Everything); }
        ((FrameworkElement)drop.Child).Width = Math.Max(ActualWidth, 360); drop.IsOpen = true;
        if (rows.Count > 0) Pick(e.Answer != null ? 0 : SearchCommands.First(named, box.Text));
    }

    public void FocusBox() { box.Focus(); box.SelectAll(); }
    public void SetText(string t) { box.Focus(); box.Text = t; box.CaretIndex = t.Length; SearchEngine.Shared.Set(t, shell); }
}

/// Every result: an answer (math or money), things to do, then files and folders, with the picked one beside them.
public sealed class SearchPage : PageBase
{
    int selected;
    List<(SearchCommand? cmd, SearchHit? hit)> flat = new();

    public SearchPage(Shell s) : base(s)
    {
        SearchEngine.Shared.Changed += () => { selected = 0; if (IsLoaded) Render(); };
        Focusable = true; FocusVisualStyle = null;
        KeyDown += (_, e) =>
        {
            if (e.Key is Key.Down or Key.Up && flat.Count > 0) { selected = Math.Clamp(selected + (e.Key == Key.Down ? 1 : -1), 0, flat.Count - 1); RenderKeepingScroll(); e.Handled = true; }
            else if (e.Key == Key.Enter && flat.Count > 0 && e.OriginalSource is not Press) { Activate(); e.Handled = true; }
        };
    }

    void Activate()
    {
        if (flat.Count == 0) return;
        var (cmd, hit) = flat[Math.Clamp(selected, 0, flat.Count - 1)];
        SearchEngine.Shared.Remember(SearchEngine.Shared.Text);
        if (cmd != null) cmd.Run(); else if (hit != null) Open(Shell, hit);
    }

    public static void Open(Shell shell, SearchHit h) { if (h.Dir) shell.Go("place:" + h.Path); else Platform.Open(h.Path); }

    protected override UIElement Build()
    {
        var e = SearchEngine.Shared; var empty = string.IsNullOrWhiteSpace(e.Text);
        flat = e.Commands.Select(c => ((SearchCommand?)c, (SearchHit?)null)).Concat(e.Hits.Take(200).Select(h => ((SearchCommand?)null, (SearchHit?)h))).ToList();

        // what Triage understood
        var q = e.Parsed; var got = q.Kinds.Select(k => k.label).Concat(new[] { q.DateLabel != null ? $"{q.DateVerb} {q.DateLabel}" : null, q.SizeLabel, q.ScopeLabel != null ? "in " + q.ScopeLabel : null }.OfType<string>()).Concat(q.Phrases.Select(p => $"“{p}”")).ToList();
        var body = new List<UIElement?>();
        if (e.Answer is { } a) body.Add(Ui.Item(Ui.Icon("check", 16, Look.Accent), a, e.AnswerCaption, Ui.Btn("Copy", () => { Clipboard.SetText(a); Shell.Toast($"Copied {a}."); })));

        var list = new StackPanel { Margin = new Thickness(0, 0, 12, 0) }; var i = 0;
        if (e.Commands.Count > 0) { list.Children.Add(Ui.Head("Do this").Also(h => h.Margin = new Thickness(10, 4, 0, 6))); foreach (var c in e.Commands) list.Children.Add(Row(i++, c, null)); }
        if (e.Hits.Count > 0) { list.Children.Add(Ui.Head(empty ? "Used lately" : "Files").Also(h => h.Margin = new Thickness(10, i > 0 ? 18 : 4, 0, 6))); foreach (var h in e.Hits.Take(200)) list.Children.Add(Row(i++, null, h)); }
        if (i == 0) list.Children.Add(Ui.V(16, Ui.Empty("search", e.Searching ? "Looking." : empty ? "What are you looking for?" : "Nothing found.", "Try “presentations in 2025”, “big videos last month”, “1200 * 12 * 0.0725”, “100 usd to eur”, or “quit chrome”."), History()));
        var g = new Grid(); g.ColumnDefinitions.Add(new ColumnDefinition()); g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.Children.Add(Ui.Scroller(list));
        if (flat.Count > 0 && flat[Math.Clamp(selected, 0, flat.Count - 1)].hit is { } sel) { var p = Preview(sel); Grid.SetColumn(p, 1); g.Children.Add(p); g.SizeChanged += (_, s) => p.Visibility = s.NewSize.Width < 720 ? Visibility.Collapsed : Visibility.Visible; }
        body.Add(g);
        return Ui.Page("Search", empty ? null : e.Searching ? $"Looking for “{e.Text.Trim()}”." : e.Hits.Count == 0 && e.Commands.Count == 0 && e.Answer == null ? $"Nothing found for “{e.Text.Trim()}”." : e.Hits.Count == 0 ? "Here's what you can do." : $"{e.Hits.Count:N0}{(e.Hits.Count >= 400 ? " or more" : "")} {(e.Hits.Count == 1 ? "file" : "files")} for “{e.Text.Trim()}”.",
            got.Count > 0 ? "Looking at " + string.Join(", ", got) + "." : "Your whole PC.", null, body, fill: true);
    }

    UIElement History()
    {
        var h = SearchEngine.Shared.History;
        if (h.Count == 0) return new Border();
        var w = new WrapPanel();
        foreach (var s in h.Take(8)) w.Children.Add(new Press(Part.Chip, Ui.Lbl(s), () => Shell.HeaderSearch?.SetText(s), s) { Height = Skin.Current.HeightOf(Part.Chip), Margin = new Thickness(0, 0, 8, 8) });
        return Ui.V(8, Ui.Caps("Searched before"), w);
    }

    UIElement Row(int index, SearchCommand? c, SearchHit? h)
    {
        var d = new DockPanel(); var icon = c != null ? Ui.Icon(c.Symbol, 16, Look.Accent) : Ui.FileIcon(h!.Path, h.Dir); icon.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(icon, Dock.Left); d.Children.Add(icon);
        if (h != null) { var t = Ui.T(Ago(h.Used ?? h.Modified), 11, color: Look.Secondary); t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(t, Dock.Right); d.Children.Add(t); }
        d.Children.Add(Ui.V(0, Ui.T(c?.Title ?? h!.Name, 13), Ui.T(c?.Subtitle ?? Platform.Tilde(Path.GetDirectoryName(h!.Path) ?? ""), 11, color: Look.Secondary)));
        var b = new RowBox { Child = d, Padding = new Thickness(10, 6, 10, 6), On = index == selected };
        b.Does(() => { selected = index; if (c != null) Activate(); else RenderKeepingScroll(); Focus(); }, () => { selected = index; Activate(); });
        if (h != null)
        {
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu("Open", () => Platform.Open(h.Path)));
            m.Items.Add(Shell.Menu("Show in Files", () => Shell.Go("place:" + (h.Dir ? h.Path : Path.GetDirectoryName(h.Path)))));
            m.Items.Add(Shell.Menu("Show in File Explorer", () => Platform.Reveal(h.Path)));
            m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(h.Path)));
            b.ContextMenu = m;
        }
        return b;
    }

    static FrameworkElement Preview(SearchHit h)
    {
        var pic = new Border { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Child = Ui.FileIcon(h.Path, h.Dir, 96) };
        Task.Run(() => Thumbs.Get(h.Path, 320)).ContinueWith(t => { if (t.Result != null) pic.Child = new Image { Source = t.Result, MaxHeight = 140, Stretch = Stretch.Uniform }; }, TaskScheduler.FromCurrentSynchronizationContext());
        string When(double t) => DateTimeOffset.FromUnixTimeSeconds((long)t).LocalDateTime.ToString("MMMM d, yyyy");
        var v = Ui.V(4, new Box(Part.Well, pic) { Height = 164, Margin = new Thickness(0, 0, 0, 12) }, Ui.T(h.Name, 16, FontWeights.SemiBold, wrap: true), Ui.T(Platform.Tilde(Path.GetDirectoryName(h.Path) ?? ""), 11, color: Look.Secondary, wrap: true).Also(t => t.Margin = new Thickness(0, 0, 0, 8)),
            Ui.Fact("Kind", h.Dir ? "Folder" : Kinds.Say(Pane.KindOf(h.Path))), h.Dir ? null! : Ui.Fact("Size", Fmt.Bytes(h.Size)), Ui.Fact("Changed", When(h.Modified)), h.Used is double u ? Ui.Fact("Opened", When(u)) : null!,
            Ui.H(8, Ui.Btn("Open", () => Platform.Open(h.Path), primary: true), Ui.Btn("Show in File Explorer", () => Platform.Reveal(h.Path))).Also(x => x.Margin = new Thickness(0, 14, 0, 0)));
        v.Width = 280; v.Margin = new Thickness(12, 0, 0, 0); v.VerticalAlignment = VerticalAlignment.Top;
        return v;
    }

    public static string Ago(double unix)
    {
        if (unix <= 0) return "";
        var d = Time.Now - unix;
        return d < 60 ? "just now" : d < 3600 ? $"{ToolPages.Plural((int)(d / 60), "minute")} ago" : d < 86_400 ? $"{ToolPages.Plural((int)(d / 3600), "hour")} ago" : d < 86_400 * 2 ? "yesterday" : d < 86_400 * 30 ? $"{(int)(d / 86_400)} days ago" : DateTimeOffset.FromUnixTimeSeconds((long)unix).LocalDateTime.ToString("MMM d, yyyy");
    }
}

/// What you can type in the search box, with examples that run when clicked. Part of Help.
public static class SearchHelp
{
    public static readonly (string what, string[] examples)[] Topics =
    {
        ("Find files", new[] { "presentations in 2025", "big videos last month", "invoice pdf" }),
        ("Do the math", new[] { "1200 * 12 * 0.0725", "(450 + 120) / 3" }),
        ("Convert money", new[] { "100 usd to eur", "$50 in rubles" }),
        ("Quit apps", new[] { "quit chrome", "quit idle apps" }),
        ("Sound", new[] { "volume 30", "mute" }),
        ("Wi-Fi and Bluetooth", new[] { "wifi off", "bluetooth" }),
        ("Clean up", new[] { "free up space", "empty the recycle bin", "duplicates" }),
        ("Open a tool or page", new[] { "disk map", "startup items", "pdf editor", "settings" }),
        ("Change the look", new[] { "theme ulm", "theme" }),
        ("Your phone", new[] { "pair a phone", "ai alerts" }),
        ("Power", new[] { "sleep" }),
    };

    public static UIElement List(Shell shell, Action close)
    {
        var v = new StackPanel();
        foreach (var (what, ex) in Topics)
        {
            var row = new WrapPanel { Margin = new Thickness(0, 0, 0, 4) };
            row.Children.Add(Ui.T(what, 13).Also(t => { t.Width = 150 * Math.Max(1, Look.TextScale); t.VerticalAlignment = VerticalAlignment.Center; }));
            foreach (var e in ex) { var text = e; row.Children.Add(new Press(Part.Chip, Ui.Lbl(e), () => { close(); if (shell.HeaderSearch is { } b) b.SetText(text); else { SearchEngine.Shared.Set(text, shell); shell.Go("search"); } }, e) { Height = Skin.Current.HeightOf(Part.Chip), Margin = new Thickness(0, 0, 8, 6) }); }
            v.Children.Add(row);
        }
        return v;
    }
}
