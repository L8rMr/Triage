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
            new("home", "Home", "Open Triage", "house.fill", new[] { "home", "triage", "open" }, () => shell.Go("home")),
            new("heart", "Heart", "What's slowing your PC down", "heart.fill", new[] { "heart", "slow", "why", "performance", "cpu", "memory", "ram", "activity", "hardware", "battery", "temperature" }, () => shell.Go("heart")),
            new("apps", "Apps", "Everything running, with quit buttons", "square.grid.2x2.fill", new[] { "apps", "running", "processes", "task", "manager" }, () => shell.Go("apps")),
            new("files", "Files", "The file manager", "folder.fill", new[] { "files", "explorer", "folder", "browse" }, () => shell.Go("files")),
            new("settings", "Settings", $"Themes, {Phone.Word} access, readings", "gearshape", new[] { "settings", "preferences", "options", "customize" }, () => shell.Go("settings")),
            new("idle", "Quit idle apps", "Apps with no windows open give their memory back", "memorychip", new[] { "quit", "idle", "free", "memory", "ram" }, () =>
            {
                var idle = Vitals.Apps.Where(a => !a.IsSystem && a.Memory > 150_000_000 && a.Processes.All(p => { try { return Process.GetProcessById(p.Pid).MainWindowHandle == IntPtr.Zero; } catch { return true; } })).ToList();
                foreach (var a in idle) Monitor.Shared.Quit(a);
                Say(idle.Count == 0 ? "No idle apps right now" : $"Quit {idle.Count} idle app{(idle.Count == 1 ? "" : "s")}");
            }),
            new("hidden", "Show or hide hidden files", "Hidden and system files", "eye", new[] { "hidden", "dot", "files", "show" }, () => { Store.Set("files.hidden", !Store.Bool("files.hidden")); shell.Go("files"); }),
            new("wifi-on", "Turn Wi-Fi on", "", "wifi", new[] { "wifi", "wi-fi", "on", "internet" }, () => { WiFi.Shared.SetPower(true); Say("Wi-Fi on"); }),
            new("wifi-off", "Turn Wi-Fi off", "", "wifi", new[] { "wifi", "wi-fi", "off" }, () => { WiFi.Shared.SetPower(false); Say("Wi-Fi off"); }),
            new("bt", "Bluetooth settings", "Pair and turn Bluetooth on or off", "network", new[] { "bluetooth", "airpods", "on", "off" }, () => Platform.Open("ms-settings:bluetooth")),
            new("mute", "Mute or unmute the sound", "Main output", "speaker.wave.2", new[] { "mute", "unmute", "sound", "silence" }, () => { Mixer.Shared.Refresh(); Mixer.Shared.SetMute(!Mixer.Shared.Muted); Say(Mixer.Shared.Muted ? "Muted" : "Sound on"); }),
            new("recycle", "Empty the Recycle Bin", "", "trash", new[] { "empty", "trash", "recycle", "bin" }, () => { Platform.EmptyRecycleBin(); Say("Recycle Bin emptied"); }),
            new("sleep", "Sleep", "Put the PC to sleep", "power", new[] { "sleep", "suspend" }, Platform.SleepPC),
            new("pair", $"Pair {Phone.A}", $"Remote access from Triage on your {Phone.Word}", "iphone", new[] { "iphone", "phone", "pair", "remote" }, () => shell.Go("settings:iphone")),
            new("ai-alerts", $"{Phone.Cap} & AI alerts", $"Settings › {Phone.Section}: Claude Code alerts, Ready for away?", "iphone", new[] { "iphone", "alerts", "alert", "claude", "codex", "ai", "notify", "ping", "away" }, () => shell.Go("settings:iphone")),
        };
        foreach (var t in Tools.All)
            c.Add(new("tool-" + t.Id, t.Title, "Triage tool", "wrench.and.screwdriver", t.Title.ToLowerInvariant().Split(' ').Append(t.Id).ToArray(), () => shell.Go(Tools.Route(t))));
        foreach (var th in AppTheme.All)
            c.Add(new("theme-" + th.Id, $"Switch theme to {th.Name}", th.Era, "paintpalette",
                new[] { "theme", "look", "appearance", "skin" }.Concat(th.Name.ToLowerInvariant().Split(' ')).Append(th.Id).ToArray(), () => Theme.ID = th.Id));
        return c;
    }

    /// Commands whose words cover what was typed. "quit chrome" and "volume 30" are built on the fly.
    public static List<SearchCommand> Match(string raw, Shell shell)
    {
        var q = raw.Trim().ToLowerInvariant();
        if (q.Length < 2) return new();
        var words = q.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var o = new List<SearchCommand>();
        if (words.Length >= 2 && words[0] is "quit" or "close" or "kill" or "force")
        {
            var name = string.Join(" ", words.Skip(1).Where(w => w != "quit"));
            var force = words[0] is "force" or "kill";
            foreach (var a in Vitals.Apps.Where(a => !a.IsSystem && a.Name.ToLowerInvariant().Contains(name) && a.Name != "Triage").Take(4))
                o.Add(new("quit-" + a.Id, $"{(force ? "Force quit" : "Quit")} {a.Name}", "Running now", "xmark", Array.Empty<string>(), () => { Monitor.Shared.Quit(a, force); shell.Toast($"{(force ? "Force quit" : "Quit")} {a.Name}"); }));
        }
        if (words.Length == 2 && words[0] is "volume" or "vol" && int.TryParse(words[1], out var v) && v is >= 0 and <= 100)
            o.Add(new("vol", $"Set volume to {v}%", "Main output", "speaker.wave.2", Array.Empty<string>(), () => { Mixer.Shared.SetMaster(v / 100f); shell.Toast($"Volume {v}%"); }));
        if (words.Length == 2 && words[0] == "theme")
            foreach (var th in AppTheme.All.Where(t => t.Id.StartsWith(words[1]) || t.Name.ToLowerInvariant().StartsWith(words[1])))
                o.Add(new("theme-" + th.Id, $"Switch theme to {th.Name}", th.Era, "paintpalette", Array.Empty<string>(), () => Theme.ID = th.Id));
        var scored = All(shell).Select(c =>
        {
            var hay = (c.Title.ToLowerInvariant() + " " + string.Join(" ", c.Keywords)).Split(' ', StringSplitOptions.RemoveEmptyEntries);
            if (!words.All(w => hay.Any(h => h.StartsWith(w)))) return (c, -1);
            var lead = c.Title.ToLowerInvariant().StartsWith(q) ? 2 : c.Keywords.Any(k => k.StartsWith(words[0])) ? 1 : 0;
            return (c, lead);
        }).Where(x => x.Item2 >= 0).OrderByDescending(x => x.Item2).Select(x => x.c);
        o.AddRange(scored.Where(s => o.All(x => x.Id != s.Id)));
        return o.Take(5).ToList();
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
        var when = mins < 2 ? "just now" : mins < 120 ? $"{mins} min ago" : $"{mins / 60} h ago";
        return (text, $"{r.amount:0.##} {r.from} → {r.to} · 1 {r.from} = {rate:0.0000} {r.to} · rates {when}");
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
    static List<SearchHit> Recents()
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
            if (o.Count >= 30) break;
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

/// The search field: in the header on every page. Typing opens the Search page; Enter runs the top result.
public sealed class SearchBox : Border
{
    readonly TextBox box;
    readonly Shell shell;

    public SearchBox(Shell shell, string placeholder, double size)
    {
        this.shell = shell;
        Background = Look.Card; BorderBrush = Look.Stroke; BorderThickness = new Thickness(1);
        CornerRadius = new CornerRadius(Math.Min(10, Look.Radius + 4));
        Padding = new Thickness(10, 0, 8, 0);
        box = new TextBox
        {
            Text = SearchEngine.Shared.Text, BorderThickness = new Thickness(0), Background = Brushes.Transparent, Foreground = Look.Text,
            FontFamily = Look.Font, FontSize = size * Look.Scale, VerticalContentAlignment = VerticalAlignment.Center, CaretBrush = Look.Accent,
        };
        var hint = Ui.T(placeholder, size, color: Look.Tertiary).Also(t => { t.IsHitTestVisible = false; t.VerticalAlignment = VerticalAlignment.Center; t.Margin = new Thickness(3, 0, 0, 0); });
        hint.Visibility = box.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        box.TextChanged += (_, _) =>
        {
            hint.Visibility = box.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
            if (box.IsKeyboardFocused)
            {
                SearchEngine.Shared.Set(box.Text, shell);
                if (shell.Route != "search") shell.Go("search");
            }
        };
        box.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Enter) { SearchPage.Current?.Activate(); e.Handled = true; }
            else if (e.Key == Key.Down) { SearchPage.Current?.Move(1); e.Handled = true; }
            else if (e.Key == Key.Up) { SearchPage.Current?.Move(-1); e.Handled = true; }
            else if (e.Key == Key.Escape) { box.Text = ""; SearchEngine.Shared.Set("", shell); if (shell.Route == "search") shell.GoBack(); e.Handled = true; }
        };
        var g = new Grid();
        g.Children.Add(hint);
        g.Children.Add(box);
        var d = new DockPanel();
        var icon = Ui.Icon("magnifyingglass", 13, Look.Secondary).Also(i => i.Margin = new Thickness(0, 0, 8, 0));
        DockPanel.SetDock(icon, Dock.Left);
        d.Children.Add(icon);
        d.Children.Add(g);
        Child = d;
    }

    public void FocusBox() { box.Focus(); box.SelectAll(); }
    public void SetText(string t) { box.Text = t; box.CaretIndex = t.Length; box.Focus(); }
}

/// Results: an answer (math or money), Triage actions, then files and folders, with a preview of the selected one.
public sealed class SearchPage : PageBase
{
    public static SearchPage? Current;
    int selected;
    List<(SearchCommand? cmd, SearchHit? hit)> flat = new();
    StackPanel? list;

    public SearchPage(Shell s) : base(s)
    {
        Current = this;
        SearchEngine.Shared.Changed += () => { selected = 0; Render(); };
    }

    public void Move(int d)
    {
        if (flat.Count == 0) return;
        selected = Math.Clamp(selected + d, 0, flat.Count - 1);
        Render();
    }

    public void Activate()
    {
        var e = SearchEngine.Shared;
        if (e.Answer != null && selected == 0 && flat.Count == 0) { Clipboard.SetText(e.Answer); Shell.Toast("Copied " + e.Answer); return; }
        if (flat.Count == 0) return;
        var (cmd, hit) = flat[Math.Clamp(selected, 0, flat.Count - 1)];
        e.Remember(e.Text);
        if (cmd != null) cmd.Run();
        else if (hit != null) Open(hit);
    }

    void Open(SearchHit h)
    {
        if (h.Dir) Shell.Go("place:" + h.Path);
        else Platform.Open(h.Path);
    }

    protected override UIElement Build()
    {
        var e = SearchEngine.Shared;
        flat = e.Commands.Select(c => ((SearchCommand?)c, (SearchHit?)null)).Concat(e.Hits.Select(h => ((SearchCommand?)null, (SearchHit?)h))).ToList();
        var col = new StackPanel();
        col.Children.Add(Ui.PageTitle("Search", "Your whole PC. Type in the box above, use ↑↓ and Enter."));

        // what Triage understood
        var chips = new WrapPanel { Margin = new Thickness(0, 12, 0, 0) };
        var q = e.Parsed;
        void Chip(string s) => chips.Children.Add(Ui.Pill(s, Look.B(Look.AccentRGB, 36), Look.Accent).Also(p => p.Margin = new Thickness(0, 0, 6, 6)));
        foreach (var k in q.Kinds) Chip(k.label);
        if (q.DateLabel != null) Chip($"{q.DateVerb} {q.DateLabel}");
        if (q.SizeLabel != null) Chip(q.SizeLabel);
        if (q.ScopeLabel != null) Chip("in " + q.ScopeLabel);
        foreach (var p in q.Phrases) Chip($"“{p}”");
        if (chips.Children.Count > 0) col.Children.Add(chips);

        if (e.Answer != null)
        {
            var ans = Ui.Card(Ui.V(4,
                Ui.T("= " + e.Answer, 30, FontWeights.Bold, Look.Accent, mono: true),
                Ui.T(e.AnswerCaption ?? "Enter copies the answer", 12, color: Look.Secondary)), 18);
            ans.Margin = new Thickness(0, 14, 0, 0);
            ans.Hand(() => { Clipboard.SetText(e.Answer); Shell.Toast("Copied " + e.Answer); });
            col.Children.Add(ans);
        }

        var body = new Grid { Margin = new Thickness(0, 14, 0, 0) };
        body.ColumnDefinitions.Add(new ColumnDefinition());
        body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(280) });
        list = new StackPanel();
        var i = 0;
        if (e.Commands.Count > 0)
        {
            list.Children.Add(Ui.Caps("Triage actions").Also(t => t.Margin = new Thickness(10, 4, 0, 4)));
            foreach (var c in e.Commands) list.Children.Add(Row(i++, c, null));
        }
        if (e.Hits.Count > 0)
        {
            list.Children.Add(Ui.Caps(string.IsNullOrWhiteSpace(e.Text) ? "Recently used" : $"Files · {e.Hits.Count}{(e.Hits.Count >= 400 ? "+" : "")}").Also(t => t.Margin = new Thickness(10, 10, 0, 4)));
            foreach (var h in e.Hits.Take(200)) list.Children.Add(Row(i++, null, h));
        }
        if (i == 0)
            list.Children.Add(Ui.V(8,
                Ui.T(e.Searching ? "Searching…" : string.IsNullOrWhiteSpace(e.Text) ? "Type to search" : "Nothing found", 15, FontWeights.SemiBold, Look.Secondary),
                Ui.T("Try: “presentations in 2025”, “big videos last month”, “1200 * 12 * 0.0725”, “100 usd to eur”, “quit chrome”, “theme xp”.", 12, color: Look.Tertiary, wrap: true),
                History()).Also(s => s.Margin = new Thickness(10)));
        var scroll = new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        body.Children.Add(Ui.Card(scroll, 6));
        var sel = flat.Count > 0 ? flat[Math.Clamp(selected, 0, flat.Count - 1)] : default;
        var preview = sel.hit != null ? Preview(sel.hit) : new Border();
        Grid.SetColumn(preview, 1);
        preview.Margin = new Thickness(14, 0, 0, 0);
        body.Children.Add(preview);

        var dock = new DockPanel { Margin = new Thickness(28 * Look.Density, 22, 28 * Look.Density, 24) };
        DockPanel.SetDock(col, Dock.Top);
        dock.Children.Add(col);
        dock.Children.Add(body);
        return dock;
    }

    UIElement History()
    {
        var h = SearchEngine.Shared.History;
        if (h.Count == 0) return new Border();
        var w = new WrapPanel();
        foreach (var s in h.Take(8))
        {
            var p = Ui.Pill(s).Also(x => { x.Margin = new Thickness(0, 0, 6, 6); x.Cursor = Cursors.Hand; });
            p.MouseLeftButtonUp += (_, _) => Shell.HeaderSearch?.SetText(s);
            w.Children.Add(p);
        }
        return Ui.V(6, Ui.Caps("Recent searches"), w);
    }

    UIElement Row(int index, SearchCommand? c, SearchHit? h)
    {
        var on = index == selected;
        UIElement icon;
        if (c != null)
            icon = new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(7), Background = Look.Accent, Child = Ui.Icon(c.Symbol, 13, Brushes.White) };
        else
            icon = new System.Windows.Controls.Image { Source = Thumbs.Icon(h!.Path, 32), Width = 26, Height = 26 };
        var sub = c != null ? (c.Subtitle.Length == 0 ? "Triage action · Enter to do it" : c.Subtitle) : Platform.Tilde(Path.GetDirectoryName(h!.Path) ?? "");
        var right = h != null ? Ui.T(Ago(h.Used ?? h.Modified), 10, color: Look.Tertiary) : null;
        var row = Ui.Row(Ui.H(10, icon, Ui.V(1, Ui.T(c?.Title ?? h!.Name, 13, FontWeights.Medium), Ui.T(sub, 10, color: Look.Secondary))), right);
        var b = new Border
        {
            Child = row, Padding = new Thickness(10, 6, 10, 6), CornerRadius = new CornerRadius(9), Cursor = Cursors.Hand,
            Background = on ? Look.B(Look.AccentRGB, 70) : Brushes.Transparent, BorderBrush = on ? Look.B(Look.AccentRGB, 180) : Brushes.Transparent, BorderThickness = new Thickness(1),
        };
        b.MouseLeftButtonDown += (_, ev) =>
        {
            if (ev.ClickCount == 2) { selected = index; Activate(); }
            else { selected = index; Render(); }
        };
        if (h != null)
        {
            var m = new ContextMenu();
            m.Items.Add(Shell.Menu("Open", () => Platform.Open(h.Path)));
            m.Items.Add(Shell.Menu("Show in Triage", () => Shell.Go("place:" + (h.Dir ? h.Path : Path.GetDirectoryName(h.Path)))));
            m.Items.Add(Shell.Menu("Show in Explorer", () => Platform.Reveal(h.Path)));
            m.Items.Add(Shell.Menu("Copy Path", () => Clipboard.SetText(h.Path)));
            b.ContextMenu = m;
        }
        return b;
    }

    static FrameworkElement Preview(SearchHit h)
    {
        var img = new System.Windows.Controls.Image { Height = 160, Stretch = Stretch.Uniform, HorizontalAlignment = HorizontalAlignment.Center };
        Task.Run(() => Thumbs.Get(h.Path, 320)).ContinueWith(t => img.Source = t.Result ?? Thumbs.Icon(h.Path, 96), TaskScheduler.FromCurrentSynchronizationContext());
        var rows = new StackPanel { Margin = new Thickness(0, 8, 0, 0) };
        void Info(string k, string v) => rows.Children.Add(Ui.Row(Ui.T(k, 11, color: Look.Secondary), Ui.T(v, 11)).Also(r => r.Margin = new Thickness(0, 2, 0, 2)));
        Info("Kind", h.Dir ? "Folder" : (Path.GetExtension(h.Path).TrimStart('.').ToUpperInvariant() + " file"));
        if (!h.Dir) Info("Size", Fmt.Bytes(h.Size));
        Info("Modified", DateTimeOffset.FromUnixTimeSeconds((long)h.Modified).LocalDateTime.ToString("g"));
        if (h.Used is double u) Info("Last opened", DateTimeOffset.FromUnixTimeSeconds((long)u).LocalDateTime.ToString("g"));
        return Ui.Card(Ui.V(10, img,
            Ui.T(h.Name, 14, FontWeights.SemiBold, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center),
            Ui.T(Platform.Tilde(Path.GetDirectoryName(h.Path) ?? ""), 11, color: Look.Secondary, wrap: true).Also(t => t.TextAlignment = TextAlignment.Center),
            rows,
            Ui.H(8, Ui.Btn("Open", () => Platform.Open(h.Path), primary: true, small: true), Ui.Btn("Show in Explorer", () => Platform.Reveal(h.Path), small: true))), 14);
    }

    public static string Ago(double unix)
    {
        if (unix <= 0) return "";
        var d = Time.Now - unix;
        return d < 60 ? "just now" : d < 3600 ? $"{(int)(d / 60)} min ago" : d < 86_400 ? $"{(int)(d / 3600)} h ago" : d < 86_400 * 2 ? "yesterday" : d < 86_400 * 30 ? $"{(int)(d / 86_400)} days ago" : DateTimeOffset.FromUnixTimeSeconds((long)unix).LocalDateTime.ToString("MMM d, yyyy");
    }
}

/// The ? next to the search box: what you can type, with an example of each that runs when clicked.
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
        ("Change the look", new[] { "theme xp", "theme" }),
        ("Your phone", new[] { "pair a phone", "ai alerts" }),
        ("Power", new[] { "sleep" }),
    };

    public static UIElement Button(Shell shell, SearchBox box)
    {
        var b = Ui.IconBtn("questionmark.circle", () => { }, "What can I type here?", 16);
        b.Margin = new Thickness(0, 0, 8, 0);
        b.VerticalAlignment = VerticalAlignment.Center;
        var pop = new System.Windows.Controls.Primitives.Popup
        {
            PlacementTarget = b, Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom, StaysOpen = false,
            AllowsTransparency = true, PopupAnimation = System.Windows.Controls.Primitives.PopupAnimation.Fade, HorizontalOffset = -300,
        };
        b.Click += (_, _) =>
        {
            var list = new StackPanel { Margin = new Thickness(16) };
            list.Children.Add(Ui.T("Search for files or tasks", 14, FontWeights.SemiBold));
            list.Children.Add(Ui.T("Type any of these. Click one to try it.", 11, color: Look.Secondary).Also(t => t.Margin = new Thickness(0, 2, 0, 10)));
            foreach (var (what, ex) in Topics)
            {
                var row = new WrapPanel { Margin = new Thickness(0, 0, 0, 8) };
                row.Children.Add(Ui.T(what, 12, FontWeights.Medium).Also(t => { t.Width = 150; t.VerticalAlignment = VerticalAlignment.Center; }));
                foreach (var e in ex)
                {
                    var chip = new Border
                    {
                        Background = Look.Bg, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(6),
                        Padding = new Thickness(8, 3, 8, 3), Margin = new Thickness(0, 0, 6, 4), Cursor = System.Windows.Input.Cursors.Hand,
                        Child = Ui.T(e, 12, color: Look.Accent, mono: true),
                    };
                    var text = e;
                    chip.MouseLeftButtonUp += (_, _) => { pop.IsOpen = false; box.SetText(text); SearchEngine.Shared.Set(text, shell); shell.Go("search"); };
                    row.Children.Add(chip);
                }
                list.Children.Add(row);
            }
            pop.Child = new Border
            {
                Background = Look.Card, BorderBrush = Look.Stroke, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(10),
                Width = 520, Child = list,
                Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 18, ShadowDepth = 4, Opacity = 0.25 },
            };
            pop.IsOpen = !pop.IsOpen;
        };
        return b;
    }
}
