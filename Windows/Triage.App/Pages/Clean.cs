using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace Triage.App;

/// Free Up Space: what could go, what's safe already ticked, and one button. A skin with its own way to show it (a drive map) uses
/// what's public here; the clearing is the same everywhere.
public sealed class CleanPage : PageBase
{
    List<CleanTarget> targets = Demo.On ? Demo.Targets() : Cleaner.Targets();
    readonly HashSet<string> measured = new();
    HashSet<string>? checkedIds;
    readonly HashSet<string> expanded = new();
    readonly Dictionary<string, HashSet<string>> partPicks = new();
    string? working;
    bool started;
    /// The last clear that sent your own files to the Recycle Bin, shown until you decide.
    Result? result;

    sealed class Result
    {
        public string? Batch; public List<string> Paths = new(); public long Bytes; public long Deleted;
        public DateTime? Due; public bool Emptying; public int? Emptied;
    }

    public CleanPage(Shell s) : base(s) { Loaded += (_, _) => { if (!started) { started = true; Refresh(); } }; }

    // MARK: What a skin can draw and do

    /// Every group that has something in it (or is still being measured), biggest first, the Recycle Bin last.
    public List<CleanTarget> Groups => targets.Where(t => t.Size > 0 || !Measured(t)).OrderBy(t => t.Id == "trash").ThenByDescending(t => t.Size).ToList();
    public bool Measured(CleanTarget t) => measured.Contains(t.Id);
    public bool AllMeasured => measured.Count >= targets.Count;
    public string? Working => working;
    public bool IsTicked(CleanTarget t) => Picked.Contains(t.Id);
    public bool IsPartly(CleanTarget t) => partPicks.ContainsKey(t.Id);
    /// All that could go, and what's ticked.
    public long Total => targets.Sum(t => t.Size);
    public long PickedBytes => PickedTargets.Sum(Bytes);
    public List<CleanTarget> PickedTargets => targets.Where(t => Picked.Contains(t.Id) && t.Size > 0).ToList();
    public long Bytes(CleanTarget t) => partPicks.TryGetValue(t.Id, out var p) ? t.Parts.Where(x => p.Contains(x.Path)).Sum(x => x.Size) : t.Size;
    /// "Safe to clear", "Your call", "Can't be undone".
    public static string Standing(CleanTarget t) => t.Id == "trash" ? "Can't be undone" : t.Safe ? "Safe to clear" : "Your call";
    public IEnumerable<CleanPart> Chosen(CleanTarget t) => partPicks.TryGetValue(t.Id, out var p) ? t.Parts.Where(x => p.Contains(x.Path)) : t.Parts;
    public bool PartPicked(CleanTarget t, CleanPart p) => Picked.Contains(t.Id) && (!partPicks.TryGetValue(t.Id, out var s) || s.Contains(p.Path));
    public string Headline => working ?? (AllMeasured ? Total > 0 ? $"You could get {Fmt.Gb(Total)} back." : "There's nothing to clear." : "Looking for things that could go.");
    public const string Hint = "Triage ticked what's safe. The rest is your call.";
    public string ButtonText => working ?? (PickedBytes > 0 ? $"Free Up {Fmt.Gb(PickedBytes)}" : "Nothing Ticked");
    public bool CanClear => PickedBytes > 0 && working == null;

    HashSet<string> Picked => checkedIds ?? (Demo.On ? new() { "downloads", "appcache" } : targets.Where(t => t.Safe).Select(t => t.Id).ToHashSet());

    public void Refresh()
    {
        measured.Clear();
        if (Demo.On) { foreach (var t in targets) measured.Add(t.Id); Render(); return; }
        targets = Cleaner.Targets();
        Render();
        foreach (var t in targets)
        {
            var target = t;
            Task.Run(() => Cleaner.Measure(target)).ContinueWith(_ => Dispatcher.BeginInvoke(() => { measured.Add(target.Id); if (AllMeasured) Leftovers.Note(targets); RenderKeepingScroll(); }));
        }
    }

    public void Toggle(CleanTarget t)
    {
        if (!t.Safe && t.Id != "trash" && !Picked.Contains(t.Id) && !Pro.Allow("Your call cleanup")) return;
        var s = Picked;
        if (s.Contains(t.Id) && !partPicks.ContainsKey(t.Id)) s.Remove(t.Id); else s.Add(t.Id);
        partPicks.Remove(t.Id);
        checkedIds = s;
        RenderKeepingScroll();
    }

    public void SetParts(CleanTarget t, HashSet<string> set)
    {
        if (!t.Safe && set.Count > 0 && !Pro.Allow("Your call cleanup")) return;
        var s = Picked;
        if (set.Count == 0) { s.Remove(t.Id); partPicks.Remove(t.Id); }
        else if (set.Count == t.Parts.Count) { s.Add(t.Id); partPicks.Remove(t.Id); }
        else { s.Add(t.Id); partPicks[t.Id] = set; }
        checkedIds = s;
        RenderKeepingScroll();
    }
    public void TogglePart(CleanTarget t, CleanPart p)
    {
        var set = partPicks.TryGetValue(t.Id, out var cur) ? new HashSet<string>(cur) : Picked.Contains(t.Id) ? t.Parts.Select(x => x.Path).ToHashSet() : new HashSet<string>();
        if (!set.Remove(p.Path)) set.Add(p.Path);
        SetParts(t, set);
    }
    public void TickAll(bool on) { checkedIds = on ? targets.Where(t => t.Id != "trash" && (t.Safe || Pro.IsUnlocked)).Select(t => t.Id).ToHashSet() : new(); partPicks.Clear(); RenderKeepingScroll(); }

    /// The question before a clear: what goes, group by group, and where. On Windows caches are deleted outright (apps rebuild
    /// them), and your own files go to the Recycle Bin, so it says which is which.
    public Question Ask(List<CleanTarget> list)
    {
        var bytes = list.Sum(Bytes); var bin = list.Where(t => !t.Safe && t.Id != "trash").ToList(); var caches = list.Where(t => t.Safe).ToList(); var trash = list.Any(t => t.Id == "trash");
        string They(List<CleanTarget> l) => l.Count switch { 1 => l[0].Title, 2 => $"{l[0].Title} and {Low(l[1].Title)}", _ => string.Join(", ", l.Take(l.Count - 1).Select((t, i) => i == 0 ? t.Title : Low(t.Title))) + ", and " + Low(l[^1].Title) };
        static string Low(string t) => char.ToLowerInvariant(t[0]) + t[1..];
        var words = new List<string>();
        if (bin.Count > 0) words.Add($"{They(bin)} go to the Recycle Bin, and you can undo it. That space comes back when the Recycle Bin is emptied.");
        if (caches.Count > 0) words.Add($"{They(caches)} {(caches.Count == 1 && !caches[0].Title.EndsWith('s') ? "is" : "are")} deleted now, and your apps make new ones.");
        if (trash) words.Add("What's in the Recycle Bin is gone for good. You can't undo that part.");
        string Detail(CleanTarget t)
        {
            var c = Chosen(t).ToList();
            if (t.Id == "trash") return $"{t.Count} thing{(t.Count == 1 ? "" : "s")} you already threw away.";
            if (t.Safe) return "Your apps make new ones when they need them.";
            var some = c.Count < t.Parts.Count ? $"{c.Count} of {t.Parts.Count} ticked: " : ""; var names = string.Join(", ", c.Take(4).Select(p => p.Name));
            return Demo.On && t.Id == "downloads" ? "31 files you haven't opened in 90 days." : $"{some}{names}{(c.Count > 4 ? $", and {c.Count - 4} more" : "")}";
        }
        return new Question
        {
            Title = $"Free up {Fmt.Gb(bytes)}?", Text = string.Join(" ", words), From = "Free Up Space", Icon = "space", Danger = trash,
            Rows = list.Select(t => new QRow(t.Title, Fmt.Gb(Bytes(t)), Detail(t), t.Id == "trash" ? "trash" : t.Symbol)).ToList(), Buttons = { ("no", "Cancel", false), ("yes", $"Free Up {Fmt.Gb(bytes)}", true) },
        };
    }
    public Question PickedQuestion => Ask(PickedTargets);

    /// The main button.
    public void ClearPicked() => ClearAsking(PickedTargets);

    void ClearAsking(List<CleanTarget> list)
    {
        if (list.Count == 0 || working != null) return;
        if (list.Any(t => !t.Safe && t.Id != "trash") && !Pro.Allow("Your call cleanup")) return;
        if (Ui.Answer(Ask(list)) != "yes" || Demo.On) return;
        var chosen = list.Where(t => t.Id != "trash").SelectMany(t => Chosen(t).Select(x => (x.Path, t.Safe))).ToList();
        var recycled = chosen.Where(c => !c.Safe).Select(c => c.Path).ToList();
        var bytes = list.Sum(Bytes); var binBytes = list.Where(t => !t.Safe && t.Id != "trash").Sum(Bytes); var trash = list.Any(t => t.Id == "trash");
        working = "Clearing"; Render();
        Work(() =>
        {
            if (trash) Platform.EmptyRecycleBin();      // first, so what this clear moves there can still be put back
            foreach (var (p, safe) in chosen) try { Cleaner.Remove(p, safe); } catch { }
        }, () =>
        {
            working = null; checkedIds = null; partPicks.Clear();
            if (recycled.Count > 0)
            {
                // caches are gone for good; your own files wait in the Recycle Bin, so the disk doesn't get them back yet
                var batch = RecycleKeeper.Remember(recycled, binBytes);
                result = new Result { Batch = batch.Id, Paths = recycled, Bytes = binBytes, Deleted = bytes - binBytes, Due = batch.Due };
            }
            else { result = null; Shell.Toast($"{Fmt.Gb(bytes)} is back on your disk."); }
            Skin.Current.Notice("cleared", bytes, Shell);
            Refresh();
        });
    }
    public void Clear(CleanTarget t) => ClearAsking(new() { t });

    // MARK: After a clear

    /// "6.4 GB is in the Recycle Bin", with Undo, Empty These Now, and Keep for 7 Days. Null when there's nothing to decide.
    public UIElement? Done()
    {
        if (result is not { } r) return null;
        var size = Fmt.Gb(r.Bytes);
        var (head, detail) = r.Emptied is int n ? ($"{size} is back on your disk.", $"Emptied {n} thing{(n == 1 ? "" : "s")} this clear moved. Anything else in your Recycle Bin was left alone.")
            : r.Emptying ? ($"Emptying {size} from the Recycle Bin.", "Only what this clear moved.")
            : r.Due is DateTime due ? ($"{size} is in the Recycle Bin until {due:MMM d}.", "Triage empties just these then, and Undo works until it does. Change this in Settings, Files.")
            : ($"{size} is in the Recycle Bin.", "The space comes back when it's emptied." + (r.Deleted > 0 ? $" {Fmt.Gb(r.Deleted)} of caches is already back." : ""));
        var buttons = Ui.H(8);
        if (r.Emptied == null && !r.Emptying)
        {
            buttons.Children.Add(Ui.Btn("Undo", () => { if (r.Batch != null) RecycleKeeper.Forget(r.Batch); var paths = r.Paths; result = null; Work(() => RecycleBin.Restore(paths), () => { Shell.Toast($"Put {size} back where it was."); Skin.Current.Notice("undone", r.Bytes, Shell); Refresh(); }); }));
            if (r.Due == null)
            {
                if (r.Batch != null) buttons.Children.Add(Ui.Btn("Keep for 7 Days", () => { r.Due = RecycleKeeper.Schedule(r.Batch); Render(); }));
                buttons.Children.Add(Ui.Btn("Empty These Now", () => { r.Emptying = true; Render(); var id = r.Batch; Work(() => id != null ? RecycleKeeper.EmptyNow(id) : RecycleBin.Purge(r.Paths), gone => { r.Emptying = false; r.Emptied = gone; Refresh(); }); }, primary: true));
            }
        }
        else if (r.Emptied != null) buttons.Children.Add(Ui.IconBtn("close", () => { result = null; Render(); }, "Close", 11));
        return new Box(Part.Need, Ui.Item(Ui.Icon(r.Emptied != null ? "ok" : "trash", 18, Look.Accent), head, detail, buttons)).Also(b => { b.Padding = new Thickness(16, 6, 16, 6); b.Margin = new Thickness(0, 0, 0, 16); });
    }

    // MARK: The page

    protected override UIElement Build()
    {
        var groups = Groups; var body = new List<UIElement?> { Done() };
        if (Total > 0) body.Add(Ui.Strip(groups.Where(t => t.Size > 0).Select(t => new Share(t.Title, t.Size, IsTicked(t), $"{t.Title}, {Fmt.Gb(t.Size)}")).ToList()));
        body.Add(Ui.Rows(groups.SelectMany(Group)));
        body.Add(Skin.Current.Slot("clean.done", this));
        var foot = Ui.Foot($"{Fmt.Gb(PickedBytes)} ticked", $"{Fmt.Gb(Vitals.Snap.DiskFree)} is free now.", Ui.Btn(ButtonText, ClearPicked, primary: true).Also(b => b.IsEnabled = CanClear));
        return Ui.Page("Free Up Space", Headline, Hint, null, body, foot);
    }

    IEnumerable<UIElement> Group(CleanTarget t)
    {
        var on = IsTicked(t); var m = Measured(t); var open = expanded.Contains(t.Id);
        var sub = partPicks.TryGetValue(t.Id, out var pp) ? $"{pp.Count} of {t.Parts.Count} ticked, {Fmt.Gb(Bytes(t))}" : t.Detail;
        void Flip() { if (t.Parts.Count == 0) return; if (!expanded.Add(t.Id)) expanded.Remove(t.Id); RenderKeepingScroll(); }
        var g = new Grid { MinHeight = 62 * Look.Density };
        foreach (var w in new[] { new GridLength(34), new GridLength(1, GridUnitType.Star), new GridLength(130 * Math.Max(1, Look.TextScale)), new GridLength(90 * Math.Max(1, Look.TextScale)), new GridLength(40) }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });
        void Put(FrameworkElement e, int c) { if (e.VerticalAlignment == VerticalAlignment.Stretch) e.VerticalAlignment = VerticalAlignment.Center; Grid.SetColumn(e, c); g.Children.Add(e); }
        Put(Ui.Tick(on, IsPartly(t), 18, () => Toggle(t), t.Title).Also(x => x.HorizontalAlignment = HorizontalAlignment.Left), 0);
        Put(Ui.V(0, Ui.T(t.Title, 14, FontWeights.SemiBold), Ui.T(sub, 11, color: Look.Secondary, wrap: true)).Also(v => { v.VerticalAlignment = VerticalAlignment.Center; v.Margin = new Thickness(0, 8, 16, 8); if (t.Parts.Count > 0) { v.Background = System.Windows.Media.Brushes.Transparent; v.Hand(Flip); } }), 1);
        Put(Ui.T(Standing(t), 11, color: Look.Secondary), 2);
        Put(Ui.T(!m ? "Counting" : t.Size == 0 ? "Empty" : Fmt.Gb(t.Size), 14, FontWeights.SemiBold, m ? null : Look.Secondary).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right), 3);
        if (t.Parts.Count > 0) Put(Ui.IconBtn(open ? "up" : "down", Flip, open ? "Hide what's in it" : "See what's in it", 11).Also(x => x.HorizontalAlignment = HorizontalAlignment.Right), 4);
        var menu = new ContextMenu();
        menu.Items.Add(Shell.Menu(t.Id == "trash" ? "Empty the Recycle Bin…" : "Clear Only This…", () => Clear(t)));
        menu.Items.Add(Shell.Menu("Look Again", Refresh));
        g.ContextMenu = menu;
        yield return g;
        if (!open || t.Parts.Count == 0) yield break;
        var v = new StackPanel { Margin = new Thickness(34, 4, 0, 12) };
        v.Children.Add(Ui.Row(Ui.T($"{t.Parts.Count} thing{(t.Parts.Count == 1 ? "" : "s")}, biggest first", 11, color: Look.Secondary).Also(x => x.VerticalAlignment = VerticalAlignment.Center), Ui.H(4, Ui.Link("All", () => SetParts(t, t.Parts.Select(p => p.Path).ToHashSet())), Ui.Link("None", () => SetParts(t, new())))));
        foreach (var p in t.Parts.Take(300))
        {
            var part = p; var row = new DockPanel { MinHeight = 30, Background = System.Windows.Media.Brushes.Transparent };
            var tick = Ui.Tick(PartPicked(t, p), false, 16, () => TogglePart(t, part), p.Name); tick.Margin = new Thickness(0, 0, 12, 0); DockPanel.SetDock(tick, Dock.Left); row.Children.Add(tick);
            var show = Ui.IconBtn("send", () => Platform.Reveal(part.Path), "Show in File Explorer", 11); DockPanel.SetDock(show, Dock.Right); row.Children.Add(show);
            var size = Ui.T(Fmt.Gb(p.Size), 12, color: Look.Secondary); size.VerticalAlignment = VerticalAlignment.Center; size.Margin = new Thickness(12, 0, 8, 0); DockPanel.SetDock(size, Dock.Right); row.Children.Add(size);
            var icon = Ui.FileIcon(p.Path, System.IO.Directory.Exists(p.Path), 18); icon.Margin = new Thickness(0, 0, 10, 0); DockPanel.SetDock(icon, Dock.Left); row.Children.Add(icon);
            row.Children.Add(Ui.T(p.Name, 13).Also(x => { x.ToolTip = p.Path; x.VerticalAlignment = VerticalAlignment.Center; }));
            v.Children.Add(row);
        }
        if (t.Parts.Count > 300) v.Children.Add(Ui.Note($"And {t.Parts.Count - 300:N0} smaller things, {Fmt.Gb(t.Parts.Skip(300).Sum(x => x.Size))}."));
        yield return v;
    }
}

/// What Free Up Space sent to the Recycle Bin, so the space can come back: empty just those now, or 7 days later,
/// while Undo still works in between. The rest of the Recycle Bin is never touched.
public static class RecycleKeeper
{
    public sealed class Batch
    {
        public string Id { get; set; } = Guid.NewGuid().ToString("N");
        public List<string> Originals { get; set; } = new();
        public long Bytes { get; set; }
        public DateTime At { get; set; }
        public DateTime? Due { get; set; }
    }

    const string BatchFile = "recycle-batches.json";
    public const int KeepDays = 7;
    static readonly object gate = new();
    static System.Threading.Timer? timer;

    /// Settings › Files: every clear empties itself 7 days later.
    public static bool AutoEmpty { get => Store.Bool("clean.autoEmpty"); set => Store.Set("clean.autoEmpty", value); }

    static List<Batch> All { get { lock (gate) return Store.Load<List<Batch>>(BatchFile) ?? new(); } }
    static void Save(List<Batch> l) { lock (gate) Store.Save(BatchFile, l.TakeLast(200).ToList()); }

    public static Batch Remember(List<string> originals, long bytes)
    {
        var b = new Batch { Originals = originals, Bytes = bytes, At = DateTime.Now, Due = AutoEmpty ? DateTime.Now.AddDays(KeepDays) : null };
        var l = All; l.Add(b); Save(l);
        return b;
    }

    public static DateTime Schedule(string id)
    {
        var due = DateTime.Now.AddDays(KeepDays);
        var l = All;
        foreach (var b in l.Where(b => b.Id == id)) b.Due = due;
        Save(l);
        return due;
    }

    public static void Forget(string id) => Save(All.Where(b => b.Id != id).ToList());

    /// Deletes this batch from the Recycle Bin for good; returns how many items went.
    public static int EmptyNow(string id)
    {
        var b = All.FirstOrDefault(x => x.Id == id);
        Forget(id);
        return b == null ? 0 : RecycleBin.Purge(b.Originals);
    }

    /// Empties batches that are due. Runs at start and every hour.
    public static void Sweep()
    {
        var now = DateTime.Now;
        var l = All;
        var due = l.Where(b => b.Due is DateTime d && d <= now).ToList();
        if (due.Count == 0) return;
        foreach (var b in due) RecycleBin.Purge(b.Originals);
        Save(l.Where(b => !due.Contains(b)).ToList());
    }

    public static void Start() => timer = new System.Threading.Timer(_ => { try { Sweep(); } catch { } }, null, TimeSpan.FromSeconds(30), TimeSpan.FromHours(1));
}
